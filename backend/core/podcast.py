"""播客搜索、RSS/Atom 解析、Apple Podcasts 链接解析与纯音频直链下载。"""
from __future__ import annotations

import email.utils
import html
import json
import re
import time
import urllib.parse
import xml.etree.ElementTree as ET
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable, Iterator

import requests

from core import fetch

USER_AGENT = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
    "AppleWebKit/537.36 (KHTML, like Gecko) "
    "Chrome/130.0.0.0 Safari/537.36 BiliSubStudio/1.0"
)

_ITUNES_NS = "http://www.itunes.com/dtds/podcast-1.0.dtd"
_MEDIA_NS = "http://search.yahoo.com/mrss/"
_ATOM_NS = "http://www.w3.org/2005/Atom"

_APPLE_PODCAST_ID_RE = re.compile(
    r"podcasts\.apple\.com/[^?\s]*/id(\d+)", re.IGNORECASE
)
_HTML_TAG_RE = re.compile(r"<[^>]+>")
_CDATA_RE = re.compile(r"<!\[CDATA\[(.*?)\]\]>", re.DOTALL)
_FEED_ITEM_START_RE = re.compile(r"<(?:item|entry)(?:\s|>)", re.IGNORECASE)
_IMAGE_BLOCK_RE = re.compile(r"<image\b[^>]*>.*?</image>", re.IGNORECASE | re.DOTALL)
_HEADER_DESC_PATTERNS = (
    re.compile(r"<itunes:summary\b[^>]*>(.*?)</itunes:summary>", re.IGNORECASE | re.DOTALL),
    re.compile(r"<description\b[^>]*>(.*?)</description>", re.IGNORECASE | re.DOTALL),
    re.compile(r"<itunes:subtitle\b[^>]*>(.*?)</itunes:subtitle>", re.IGNORECASE | re.DOTALL),
    re.compile(r"<subtitle\b[^>]*>(.*?)</subtitle>", re.IGNORECASE | re.DOTALL),
)
_WHITESPACE_RE = re.compile(r"\s+")
_ISO_DATE_RE = re.compile(r"^(\d{4}-\d{2}-\d{2})")
_CJK_RE = re.compile(r"[\u4e00-\u9fff\u3400-\u4dbf]")
_NON_LATIN_SCRIPT_RE = re.compile(
    r"[\u3040-\u30ff\uff65-\uff9f"  # Japanese Hiragana/Katakana
    r"\u4e00-\u9fff\u3400-\u4dbf"  # CJK ideographs
    r"\uac00-\ud7af\u1100-\u11ff"  # Korean Hangul
    r"\u0400-\u04ff"  # Cyrillic
    r"\u0600-\u06ff"  # Arabic
    r"\u0590-\u05ff"  # Hebrew
    r"\u0900-\u097f"  # Devanagari
    r"\u0e00-\u0e7f"  # Thai
    r"\u0370-\u03ff]"  # Greek
)
_WORD_RE = re.compile(r"[a-zA-Z0-9]+")
_LATIN_WORD_RE = re.compile(r"[a-zA-ZÀ-ÿ]+")
_NON_ENGLISH_STOPWORDS: frozenset[str] = frozenset(
    {
        # Spanish / Portuguese
        "el", "los", "las", "del", "para", "con", "una", "por", "como", "sobre",
        "todos", "salud", "ciencia", "noticias", "español", "espanol", "médicos",
        "mais", "você", "voce", "não", "nao", "com", "uma", "dos", "das",
        # French
        "les", "des", "pour", "avec", "dans", "une", "sur", "tout", "français",
        "francais", "actualités", "santé",
        # German
        "der", "die", "das", "und", "mit", "für", "fur", "nicht", "über", "uber",
        "von", "ein", "eine", "gesundheit", "medizin", "wissen",
        # Italian
        "gli", "della", "degli", "nella", "che", "sono", "alla", "italiano",
    }
)
_EN_QUERY_STOPWORDS: frozenset[str] = frozenset(
    {
        "a", "an", "the", "of", "in", "on", "at", "to", "for", "and", "or",
        "with", "by", "from", "about", "into", "is", "are", "how", "what",
        "why", "podcast", "podcasts", "show", "english",
    }
)


def is_english_text(text: str | None) -> bool:
    """判断标题/简介是否为英文内容，排除日/中/韩/俄/阿及明显西法德意葡语内容。"""
    raw = (text or "").strip()
    if not raw:
        return False
    if _NON_LATIN_SCRIPT_RE.search(raw):
        return False
    ascii_letters = sum(1 for ch in raw if ("a" <= ch <= "z") or ("A" <= ch <= "Z"))
    if ascii_letters < 2:
        return False

    words = [w.lower() for w in _LATIN_WORD_RE.findall(raw)]
    if not words:
        return False
    non_en_hits = sum(1 for w in words if w in _NON_ENGLISH_STOPWORDS)
    if non_en_hits >= 2:
        return False
    accented_chars = sum(1 for ch in raw if ord(ch) > 127 and ch.isalpha())
    if accented_chars >= 2 and non_en_hits >= 1:
        return False
    if len(words) >= 3 and (accented_chars / max(1, ascii_letters + accented_chars)) > 0.15:
        return False
    return True


def _contains_chinese(text: str) -> bool:
    return bool(_CJK_RE.search(text or ""))


def _llm_endpoint_url(base_url: str) -> str:
    base = str(base_url or "").strip().rstrip("/")
    if base.endswith("/chat/completions"):
        return base
    return f"{base}/chat/completions"


def _validate_http_url(
    url: str,
    *,
    label: str = "链接",
    check_dns: bool = False,
) -> str:
    return fetch.validate_public_http_url(url, label=label, check_dns=check_dns)


def _is_http_url(url: str) -> bool:
    try:
        fetch.validate_public_http_url(url, check_dns=False)
        return True
    except ValueError:
        return False


def translate_query_to_english(
    query: str,
    llm_cfg: dict | None = None,
    download_cfg: dict | None = None,
) -> list[str]:
    """若输入含中文，调用已配置的 OpenAI 兼容模型转为 1~2 个精准英文播客搜索词。"""
    cleaned = (query or "").strip()
    if not cleaned:
        return []
    if not _contains_chinese(cleaned):
        return [cleaned]

    cfg = llm_cfg or {}
    base_url = str(cfg.get("base_url") or "").strip().rstrip("/")
    api_key = str(cfg.get("api_key") or "").strip()
    model = str(cfg.get("model") or "deepseek-chat").strip()
    is_local = fetch.is_local_host(base_url)
    if not base_url or (not api_key and not is_local):
        raise ValueError(
            "播客库仅支持英文节目，请直接输入英文关键词（或在「设置 → AI 模型」中配置模型以支持中文自动翻译搜索）。"
        )
    parsed_llm = urllib.parse.urlparse(base_url)
    if parsed_llm.scheme.lower() not in ("http", "https") or not parsed_llm.netloc:
        raise ValueError("AI 模型接口地址无效。")
    if parsed_llm.scheme.lower() != "https" and not is_local:
        raise ValueError("非本机 AI 模型接口必须使用 HTTPS 地址。")

    headers = {"Content-Type": "application/json"}
    if api_key:
        headers["Authorization"] = f"Bearer {api_key}"

    try:
        resp = fetch.http_post_json(
            _llm_endpoint_url(base_url),
            {
                "model": model,
                "messages": [
                    {
                        "role": "system",
                        "content": (
                            "Convert the user's Chinese topic into 1 to 2 concise English "
                            "podcast search keywords (for example: '血管' -> 'vascular, blood vessel'; "
                            "'睡眠' -> 'sleep science, sleep'; '人工智能' -> 'artificial intelligence'). "
                            "Output ONLY comma-separated ASCII English keywords, no explanations, no numbering, no quotes."
                        ),
                    },
                    {"role": "user", "content": cleaned},
                ],
                "temperature": 0.2,
                "max_tokens": 60,
            },
            headers=headers,
            download_cfg=download_cfg,
            timeout=10,
        )
        if resp.status_code != 200:
            raise RuntimeError(f"HTTP {resp.status_code}")
        payload = resp.json()
        choices = payload.get("choices") if isinstance(payload, dict) else None
        msg = choices[0].get("message") if isinstance(choices, list) and choices and isinstance(choices[0], dict) else None
        content = str((msg.get("content") if isinstance(msg, dict) else "") or "").strip()
    except Exception as e:  # noqa: BLE001
        raise ValueError(
            "无法自动将中文关键词转为英文，请直接输入英文关键词搜索（例如 science、health、vascular）。"
        ) from e

    terms: list[str] = []
    for part in re.split(r"[,，\n;/]+", content):
        candidate = re.sub(r'^[\d.\-*•\s"\'「」【】]+|["\'「」【】.\s]+$', "", part).strip()
        if candidate and is_english_text(candidate):
            low = candidate.lower()
            if not any(t.lower() == low for t in terms):
                terms.append(candidate)
        if len(terms) >= 2:
            break

    if not terms:
        raise ValueError(
            "未能将中文关键词转换为有效英文词，请直接输入英文关键词搜索。"
        )
    return terms


def _extract_llm_cfg(llm_cfg: dict | None) -> tuple[str, str, str] | None:
    cfg = llm_cfg or {}
    base_url = str(cfg.get("base_url") or "").strip().rstrip("/")
    api_key = str(cfg.get("api_key") or "").strip()
    model = str(cfg.get("model") or "deepseek-chat").strip()
    is_local = fetch.is_local_host(base_url)
    if not base_url or (not api_key and not is_local):
        return None
    parsed = urllib.parse.urlparse(base_url)
    if parsed.scheme.lower() not in ("http", "https") or not parsed.netloc:
        return None
    if parsed.scheme.lower() != "https" and not is_local:
        return None
    return base_url, api_key, model


def translate_titles_to_chinese(
    titles: list[str],
    llm_cfg: dict | None = None,
    download_cfg: dict | None = None,
) -> dict[str, str]:
    """批量将英文播客/单集标题翻译为简洁中文；未配置模型或失败时安全返回空映射。"""
    unique_titles: list[str] = []
    seen: set[str] = set()
    for raw in titles:
        t = (raw or "").strip()
        if t and t not in seen and not _contains_chinese(t):
            seen.add(t)
            unique_titles.append(t)
    if not unique_titles:
        return {}

    conn = _extract_llm_cfg(llm_cfg)
    if conn is None:
        return {}
    base_url, api_key, model = conn

    headers = {"Content-Type": "application/json"}
    if api_key:
        headers["Authorization"] = f"Bearer {api_key}"

    numbered = "\n".join(f"{i + 1}. {t}" for i, t in enumerate(unique_titles))
    try:
        resp = fetch.http_post_json(
            _llm_endpoint_url(base_url),
            {
                "model": model,
                "messages": [
                    {
                        "role": "system",
                        "content": (
                            "Translate each numbered English podcast show or episode title into concise, "
                            "natural Simplified Chinese. Return ONLY a JSON array of strings in the exact "
                            "same order and length, with no markdown fences or extra text."
                        ),
                    },
                    {"role": "user", "content": numbered},
                ],
                "temperature": 0.2,
                "max_tokens": min(2048, max(256, len(unique_titles) * 48)),
            },
            headers=headers,
            download_cfg=download_cfg,
            timeout=12,
        )
        if resp.status_code != 200:
            return {}
        payload = resp.json()
        choices = payload.get("choices") if isinstance(payload, dict) else None
        msg = choices[0].get("message") if isinstance(choices, list) and choices and isinstance(choices[0], dict) else None
        content = str((msg.get("content") if isinstance(msg, dict) else "") or "").strip()
    except Exception:  # noqa: BLE001
        return {}

    cleaned = re.sub(r"^```(?:json)?\s*|\s*```$", "", content, flags=re.IGNORECASE).strip()
    translated: list[str] = []
    try:
        parsed = json.loads(cleaned)
        if isinstance(parsed, list):
            translated = [str(item or "").strip() for item in parsed]
    except Exception:  # noqa: BLE001
        for line in cleaned.splitlines():
            m = re.match(r"^\s*\d+[.)、:\s]+(.+?)\s*$", line)
            if m:
                translated.append(m.group(1).strip())

    result: dict[str, str] = {}
    for orig, zh in zip(unique_titles, translated):
        if zh and _contains_chinese(zh):
            result[orig] = zh
    return result


def _query_tokens(terms: list[str]) -> tuple[list[str], list[str]]:
    phrases = [t.strip().lower() for t in terms if t.strip()]
    tokens: list[str] = []
    for phrase in phrases:
        for w in _WORD_RE.findall(phrase):
            if len(w) >= 2 and w not in _EN_QUERY_STOPWORDS and w not in tokens:
                tokens.append(w)
    if not tokens:
        for phrase in phrases:
            for w in _WORD_RE.findall(phrase):
                if w not in tokens:
                    tokens.append(w)
    return phrases, tokens


def _token_hits(text: str, tokens: list[str]) -> int:
    if not text or not tokens:
        return 0
    low = text.lower()
    words = set(_WORD_RE.findall(low))
    hits = 0
    for tok in tokens:
        if tok in words or any(w.startswith(tok) for w in words if len(tok) >= 4):
            hits += 1
    return hits


def _relevance_score(
    phrases: list[str],
    tokens: list[str],
    *,
    primary: str,
    secondary: str = "",
    tertiary: str = "",
) -> int:
    score = 0
    p_low = (primary or "").lower()
    s_low = (secondary or "").lower()
    for phrase in phrases:
        if phrase and phrase in p_low:
            score += 18
        elif phrase and phrase in s_low:
            score += 8
    score += _token_hits(primary, tokens) * 10
    score += _token_hits(secondary, tokens) * 4
    score += _token_hits(tertiary, tokens) * 3
    return score

_CONTENT_TYPE_EXT_MAP: dict[str, str] = {
    "audio/mpeg": ".mp3",
    "audio/mp3": ".mp3",
    "audio/mp4": ".m4a",
    "audio/x-m4a": ".m4a",
    "audio/m4a": ".m4a",
    "audio/aac": ".aac",
    "audio/ogg": ".ogg",
    "audio/opus": ".opus",
    "audio/wav": ".wav",
    "audio/x-wav": ".wav",
    "audio/flac": ".flac",
}


@dataclass
class _HttpResponse:
    url: str
    status_code: int
    headers: dict[str, str]
    content: bytes = b""
    _iter_chunks_fn: Callable[[int], Iterator[bytes]] | None = None
    _close_fn: Callable[[], None] | None = None

    def iter_chunks(self, chunk_size: int = 65536) -> Iterator[bytes]:
        if self._iter_chunks_fn is not None:
            yield from self._iter_chunks_fn(chunk_size)
        elif self.content:
            yield self.content

    def close(self) -> None:
        if self._close_fn is not None:
            try:
                self._close_fn()
            except Exception:  # noqa: BLE001
                pass

    def __enter__(self) -> _HttpResponse:
        return self

    def __exit__(self, exc_type, exc, tb) -> None:
        self.close()


def _is_socks_proxy(proxy: str | None) -> bool:
    if not proxy:
        return False
    low = proxy.strip().lower()
    return low.startswith(("socks4://", "socks4a://", "socks5://", "socks5h://"))


def _requests_supports_socks() -> bool:
    try:
        import socks  # noqa: F401
    except Exception:  # noqa: BLE001
        return False
    return True


_MAX_HTTP_REDIRECTS = 5
_MAX_NON_STREAM_BODY_BYTES = 20 * 1024 * 1024


def _install_safe_ydl_redirects(ydl: object) -> None:
    """在 yt-dlp UrllibRH 跟随重定向前逐跳校验目标 URL，防止 SOCKS 路径 SSRF。"""
    director = getattr(ydl, "_request_director", None)
    handlers = getattr(director, "handlers", None)
    if not isinstance(handlers, dict):
        return
    try:
        from yt_dlp.networking._urllib import RedirectHandler as YdlRedirectHandler
    except Exception:  # noqa: BLE001
        return

    class _SafeYdlRedirectHandler(YdlRedirectHandler):
        def __init__(self) -> None:
            super().__init__()
            self._hops = 0

        def redirect_request(self, req, fp, code, msg, headers, newurl):
            self._hops += 1
            if self._hops > _MAX_HTTP_REDIRECTS:
                raise ValueError("外部链接重定向次数过多，已中止。")
            resolved = urllib.parse.urljoin(req.full_url, newurl)
            _validate_http_url(resolved, label="重定向链接", check_dns=False)
            return super().redirect_request(req, fp, code, msg, headers, resolved)

    for rh in handlers.values():
        orig_create = getattr(rh, "_create_instance", None)
        if not callable(orig_create) or getattr(orig_create, "_bili_safe_redir", False):
            continue

        def _make_wrapped(fn):
            def _wrapped(*args, **kwargs):
                opener = fn(*args, **kwargs)
                if hasattr(opener, "handlers"):
                    new_handlers = []
                    replaced = False
                    for h in opener.handlers:
                        if isinstance(h, YdlRedirectHandler):
                            new_handlers.append(_SafeYdlRedirectHandler())
                            replaced = True
                        else:
                            new_handlers.append(h)
                    if replaced:
                        opener.handlers = new_handlers
                        for mapping in (
                            getattr(opener, "handle_error", None),
                            getattr(opener, "handle_open", None),
                        ):
                            if isinstance(mapping, dict):
                                for key, lst in mapping.items():
                                    mapping[key] = [
                                        _SafeYdlRedirectHandler()
                                        if isinstance(item, YdlRedirectHandler)
                                        else item
                                        for item in lst
                                    ]
                return opener

            _wrapped._bili_safe_redir = True  # type: ignore[attr-defined]
            return _wrapped

        rh._create_instance = _make_wrapped(orig_create)


def _http_get(
    url: str,
    download_cfg: dict | None = None,
    *,
    timeout: int = 20,
    stream: bool = False,
    headers: dict[str, str] | None = None,
    max_bytes: int = _MAX_NON_STREAM_BODY_BYTES,
) -> _HttpResponse:
    """复用 fetch.resolve_proxy 执行 HTTP GET；SOCKS5 代理自动走 yt_dlp 网络层。"""
    proxy = fetch.resolve_proxy(url, download_cfg)
    check_dns = not bool(proxy)
    url = _validate_http_url(url, label="请求链接", check_dns=check_dns)
    req_headers = {"User-Agent": USER_AGENT, **(headers or {})}

    if _is_socks_proxy(proxy) and not _requests_supports_socks():
        from yt_dlp import YoutubeDL
        from yt_dlp.networking.common import Request
        from yt_dlp.networking.exceptions import HTTPError as YdlHttpError

        ydl = YoutubeDL(
            {
                "proxy": proxy,
                "quiet": True,
                "no_warnings": True,
                "socket_timeout": timeout,
                "logger": fetch._SanitizingYdlLogger(),
            }
        )
        _install_safe_ydl_redirects(ydl)
        try:
            resp = ydl.urlopen(Request(url, headers=req_headers))
        except YdlHttpError as e:
            try:
                e.close()
            except Exception:  # noqa: BLE001
                pass
            ydl.close()
            raise RuntimeError(f"HTTP {e.status}：无法访问该外部链接。") from e
        except Exception:
            ydl.close()
            raise

        resp_headers = {str(k).lower(): str(v) for k, v in (resp.headers or {}).items()}
        final_url = str(getattr(resp, "url", None) or url)
        try:
            _validate_http_url(final_url, label="重定向链接", check_dns=False)
        except ValueError:
            resp.close()
            ydl.close()
            raise
        status = int(getattr(resp, "status", 200) or 200)
        if status >= 400:
            resp.close()
            ydl.close()
            raise RuntimeError(f"HTTP {status}：无法访问该外部链接。")

        if stream:

            def _gen(chunk_size: int) -> Iterator[bytes]:
                while True:
                    chunk = resp.read(chunk_size)
                    if not chunk:
                        break
                    yield chunk

            def _close() -> None:
                try:
                    resp.close()
                finally:
                    ydl.close()

            return _HttpResponse(
                url=final_url,
                status_code=status,
                headers=resp_headers,
                _iter_chunks_fn=_gen,
                _close_fn=_close,
            )

        try:
            body = resp.read(max_bytes + 1)
            if len(body) > max_bytes:
                raise RuntimeError("外部响应内容超过大小限制，已中止读取。")
        finally:
            resp.close()
            ydl.close()
        return _HttpResponse(
            url=final_url,
            status_code=status,
            headers=resp_headers,
            content=body,
        )

    session = fetch._get_pooled_session(trust_env=(proxy != ""))
    proxies: dict[str, str | None] | None = None
    if proxy == "":
        proxies = {"http": None, "https": None}
    elif proxy:
        proxies = {"http": proxy, "https": proxy}

    current_url = url
    resp = None
    try:
        for hop in range(_MAX_HTTP_REDIRECTS + 1):
            try:
                resp = session.get(
                    current_url,
                    headers=req_headers,
                    proxies=proxies,  # type: ignore[arg-type]
                    timeout=timeout,
                    allow_redirects=False,
                    stream=True,
                )
            except requests.exceptions.ContentDecodingError:
                retry_headers = {**req_headers, "Accept-Encoding": "identity"}
                resp = session.get(
                    current_url,
                    headers=retry_headers,
                    proxies=proxies,  # type: ignore[arg-type]
                    timeout=timeout,
                    allow_redirects=False,
                    stream=True,
                )
            if resp.status_code in (301, 302, 303, 307, 308):
                location = (resp.headers.get("Location") or "").strip()
                resp.close()
                if not location:
                    raise RuntimeError("外部链接返回了无效的重定向响应。")
                if hop == _MAX_HTTP_REDIRECTS:
                    raise RuntimeError("外部链接重定向次数过多，已中止。")
                current_url = _validate_http_url(
                    urllib.parse.urljoin(current_url, location),
                    label="重定向链接",
                    check_dns=check_dns,
                )
                continue
            break
    except Exception:
        if resp is not None:
            resp.close()
        raise

    assert resp is not None
    if resp.status_code >= 400:
        status = resp.status_code
        resp.close()
        raise RuntimeError(f"HTTP {status}：无法访问该外部链接。")

    resp_headers = {str(k).lower(): str(v) for k, v in resp.headers.items()}
    final_url = str(resp.url or current_url)
    if stream:

        def _req_gen(chunk_size: int) -> Iterator[bytes]:
            for chunk in resp.iter_content(chunk_size=chunk_size):
                if chunk:
                    yield chunk

        def _req_close() -> None:
            resp.close()

        return _HttpResponse(
            url=final_url,
            status_code=resp.status_code,
            headers=resp_headers,
            _iter_chunks_fn=_req_gen,
            _close_fn=_req_close,
        )

    try:
        chunks: list[bytes] = []
        total = 0
        for chunk in resp.iter_content(chunk_size=64 * 1024):
            if not chunk:
                continue
            total += len(chunk)
            if total > max_bytes:
                raise RuntimeError("外部响应内容超过大小限制，已中止读取。")
            chunks.append(chunk)
        body = b"".join(chunks)
    finally:
        resp.close()
    return _HttpResponse(
        url=final_url,
        status_code=resp.status_code,
        headers=resp_headers,
        content=body,
    )


def _strip_html(raw: str | None, limit: int = 240) -> str:
    if not raw:
        return ""
    text = _CDATA_RE.sub(r"\1", str(raw))
    text = html.unescape(text)
    text = _HTML_TAG_RE.sub(" ", text)
    text = html.unescape(text)
    text = _WHITESPACE_RE.sub(" ", text).strip()
    if limit > 0 and len(text) > limit:
        cut = text[:limit]
        if text[limit].isalnum():
            last_space = cut.rfind(" ")
            if last_space >= int(limit * 0.7):
                cut = cut[:last_space]
        text = cut.rstrip(" ,;:-—–") + "…"
    return text


def _pick_best_description(
    *candidates: str,
    title: str = "",
    limit: int = 200,
) -> str:
    """从多个候选简介字段中挑选最完整、非重复标题的一条并规范截断。"""
    norm_title = _WHITESPACE_RE.sub(" ", (title or "")).strip().lower()
    cleaned: list[str] = []
    for raw in candidates:
        text = _strip_html(raw, limit=0)
        if not text:
            continue
        if norm_title and text.lower() == norm_title:
            continue
        cleaned.append(text)
    if not cleaned:
        return ""
    # 在主候选字段间优先选择信息更完整者，避免 2-3 个词的短标语覆盖完整简介。
    best = max(cleaned[:2], key=len) if len(cleaned) >= 2 else cleaned[0]
    if len(best) < 24 and len(cleaned) > 2:
        best = max(cleaned, key=len)
    return _strip_html(best, limit=limit)


def _extract_feed_header_description(
    raw_text: str | None,
    *,
    title: str = "",
    limit: int = 200,
) -> str:
    """仅从 RSS/Atom 头部（第一个 <item>/<entry> 之前）提取节目简要概述。"""
    cleaned = (raw_text or "").lstrip("\ufeff \t\r\n")
    if not cleaned:
        return ""
    low_head = cleaned[:300].lower()
    if "<html" in low_head or "<!doctype html" in low_head:
        return ""
    match_item = _FEED_ITEM_START_RE.search(cleaned)
    header = cleaned[: match_item.start()] if match_item else cleaned
    header = _IMAGE_BLOCK_RE.sub(" ", header)
    candidates: list[str] = []
    for pat in _HEADER_DESC_PATTERNS:
        m = pat.search(header)
        if m:
            candidates.append(m.group(1))
    return _pick_best_description(*candidates, title=title, limit=limit)


def _fetch_feed_brief_description(
    feed_url: str,
    download_cfg: dict | None = None,
    *,
    title: str = "",
    timeout: int = 4,
    max_bytes: int = 32768,
    http_get: Callable[..., _HttpResponse] | None = None,
) -> str:
    """流式仅拉取 RSS 头部最多 32KB 提取节目概述；任何网络或解析失败均安全返回空串。"""
    url = (feed_url or "").strip()
    if not url:
        return ""
    getter = http_get or _http_get
    started = time.monotonic()
    try:
        with getter(url, download_cfg=download_cfg, timeout=timeout, stream=True) as resp:
            ctype = _get_header(resp.headers, "content-type").split(";", 1)[0].strip().lower()
            if ctype.startswith("audio/") or ctype == "text/html":
                return ""
            buf = bytearray()
            for chunk in resp.iter_chunks(4096):
                if not chunk:
                    continue
                buf.extend(chunk)
                low_buf = bytes(buf).lower()
                if (
                    len(buf) >= max_bytes
                    or b"<item" in low_buf
                    or b"<entry" in low_buf
                    or (time.monotonic() - started) > timeout
                ):
                    break
            text = bytes(buf).decode("utf-8", errors="replace")
            return _extract_feed_header_description(text, title=title, limit=200)
    except (OSError, RuntimeError, ValueError, requests.RequestException):
        return ""


def parse_duration_seconds(raw: str | int | float | None) -> float:
    if raw is None:
        return 0.0
    if isinstance(raw, (int, float)):
        return float(raw) if raw > 0 else 0.0
    text = str(raw).strip()
    if not text:
        return 0.0
    if ":" in text:
        parts = text.split(":")
        try:
            nums = [float(p) for p in parts]
        except ValueError:
            return 0.0
        if len(nums) == 2:
            return max(0.0, nums[0] * 60 + nums[1])
        if len(nums) == 3:
            return max(0.0, nums[0] * 3600 + nums[1] * 60 + nums[2])
        return 0.0
    try:
        val = float(text)
        return val if val > 0 else 0.0
    except ValueError:
        return 0.0


def _parse_pub_date(raw: str | None) -> str:
    text = (raw or "").strip()
    if not text:
        return ""
    m = _ISO_DATE_RE.match(text)
    if m:
        return m.group(1)
    try:
        dt = email.utils.parsedate_to_datetime(text)
        return dt.strftime("%Y-%m-%d")
    except Exception:  # noqa: BLE001
        return ""


def _local_name(tag: str) -> str:
    if "}" in tag:
        return tag.rsplit("}", 1)[1].lower()
    return tag.lower()


def _child_text(elem: ET.Element, *names: str) -> str:
    for name in names:
        node = elem.find(name)
        if node is not None and node.text and node.text.strip():
            return node.text.strip()
    wanted = {n.lower() for n in names}
    for child in elem:
        if _local_name(child.tag) in wanted and child.text and child.text.strip():
            return child.text.strip()
    return ""


def extract_apple_podcast_id(url: str) -> str | None:
    m = _APPLE_PODCAST_ID_RE.search(url or "")
    return m.group(1) if m else None


def is_direct_audio_url(url: str) -> bool:
    try:
        parsed = urllib.parse.urlparse((url or "").strip())
    except Exception:  # noqa: BLE001
        return False
    if parsed.scheme.lower() not in ("http", "https"):
        return False
    path_lower = parsed.path.lower()
    return any(path_lower.endswith(ext) for ext in fetch.AUDIO_DIRECT_EXTS)


def _find_child(elem: ET.Element, name: str) -> ET.Element | None:
    target = name.lower()
    for child in elem:
        if _local_name(child.tag) == target:
            return child
    return None


def _iter_children(elem: ET.Element, name: str) -> list[ET.Element]:
    target = name.lower()
    return [child for child in elem if _local_name(child.tag) == target]


def _extract_rss_audio_url(item: ET.Element) -> str:
    for enc in _iter_children(item, "enclosure"):
        u = (enc.attrib.get("url") or "").strip()
        ctype = (enc.attrib.get("type") or "").strip().lower()
        if u and _is_http_url(u) and (ctype.startswith("audio/") or is_direct_audio_url(u) or not ctype):
            return u
    for child in item:
        lname = _local_name(child.tag)
        if lname in ("enclosure", "content"):
            u = (child.attrib.get("url") or child.attrib.get("href") or "").strip()
            ctype = (child.attrib.get("type") or "").strip().lower()
            if u and _is_http_url(u) and (ctype.startswith("audio/") or is_direct_audio_url(u)):
                return u
    return ""


def _extract_atom_audio_url(entry: ET.Element) -> str:
    for child in entry:
        if _local_name(child.tag) != "link":
            continue
        href = (child.attrib.get("href") or "").strip()
        rel = (child.attrib.get("rel") or "").strip().lower()
        ctype = (child.attrib.get("type") or "").strip().lower()
        if not href or not _is_http_url(href):
            continue
        if rel == "enclosure" and (
            ctype.startswith("audio/") or is_direct_audio_url(href) or not ctype
        ):
            return href
        if ctype.startswith("audio/"):
            return href
    return ""


_UNSAFE_XML_DECL_RE = re.compile(r"<!\s*(?:doctype|entity)\b", re.IGNORECASE)
_UNSAFE_XML_DECL_BYTES_RE = re.compile(rb"<!\s*(?:doctype|entity)\b", re.IGNORECASE)


class _UnsafeXmlScanner:
    """流式扫描 XML 字节块，跳过 CDATA 后拒绝 DOCTYPE / ENTITY 声明。"""

    def __init__(self) -> None:
        self._in_cdata = False
        self._tail = b""

    def check(self, chunk: bytes) -> None:
        data = self._tail + chunk
        pos = 0
        outside_parts: list[bytes] = []
        keep_from = len(data)
        while pos < len(data):
            if self._in_cdata:
                end = data.find(b"]]>", pos)
                if end == -1:
                    keep_from = max(pos, len(data) - 3)
                    break
                self._in_cdata = False
                pos = end + 3
            else:
                start = data.find(b"<![CDATA[", pos)
                if start == -1:
                    safe_end = max(pos, len(data) - 32)
                    outside_parts.append(data[pos:])
                    keep_from = safe_end
                    break
                outside_parts.append(data[pos:start])
                self._in_cdata = True
                pos = start + 9
        outside = b"".join(outside_parts)
        if _UNSAFE_XML_DECL_BYTES_RE.search(outside):
            raise ValueError("订阅源包含不受支持的 XML DOCTYPE/ENTITY 声明，已拒绝解析。")
        self._tail = data[keep_from:]


def _parse_rss_item(item: ET.Element, index: int) -> dict | None:
    audio_url = _extract_rss_audio_url(item)
    if not audio_url:
        return None
    ep_title = _child_text(item, "title") or f"第 {index} 集"
    guid = _child_text(item, "guid") or audio_url
    pub = _parse_pub_date(_child_text(item, "pubDate"))
    dur = parse_duration_seconds(
        _child_text(item, f"{{{_ITUNES_NS}}}duration", "duration")
    )
    summary = _strip_html(
        _child_text(
            item,
            f"{{{_ITUNES_NS}}}summary",
            f"{{{_ITUNES_NS}}}subtitle",
            "description",
        ),
        limit=400,
    )
    return {
        "index": index,
        "guid": guid,
        "title": ep_title,
        "audio_url": audio_url,
        "published_at": pub,
        "duration_seconds": dur,
        "summary": summary,
    }


def _parse_atom_entry(entry: ET.Element, index: int) -> dict | None:
    audio_url = _extract_atom_audio_url(entry)
    if not audio_url:
        return None
    ep_title = (
        _child_text(entry, f"{{{_ATOM_NS}}}title", "title")
        or f"第 {index} 集"
    )
    guid = _child_text(entry, f"{{{_ATOM_NS}}}id", "id") or audio_url
    pub = _parse_pub_date(
        _child_text(
            entry,
            f"{{{_ATOM_NS}}}published",
            f"{{{_ATOM_NS}}}updated",
            "published",
            "updated",
        )
    )
    dur = parse_duration_seconds(
        _child_text(entry, f"{{{_ITUNES_NS}}}duration", "duration")
    )
    summary = _strip_html(
        _child_text(
            entry,
            f"{{{_ATOM_NS}}}summary",
            f"{{{_ATOM_NS}}}content",
            "summary",
            "content",
        ),
        limit=400,
    )
    return {
        "index": index,
        "guid": guid,
        "title": ep_title,
        "audio_url": audio_url,
        "published_at": pub,
        "duration_seconds": dur,
        "summary": summary,
    }


def _extract_rss_channel_meta(channel: ET.Element) -> dict:
    title = _child_text(channel, "title") or "未命名播客"
    author = _child_text(channel, f"{{{_ITUNES_NS}}}author", "author", "managingEditor")
    language = _child_text(channel, "language").lower()
    description = _pick_best_description(
        _child_text(channel, f"{{{_ITUNES_NS}}}summary"),
        _child_text(channel, "description"),
        _child_text(channel, f"{{{_ITUNES_NS}}}subtitle"),
        title=title,
        limit=1200,
    )
    artwork_url = ""
    itunes_img = channel.find(f"{{{_ITUNES_NS}}}image")
    if itunes_img is not None:
        artwork_url = (itunes_img.attrib.get("href") or "").strip()
    if not artwork_url:
        img = _find_child(channel, "image")
        if img is not None:
            artwork_url = _child_text(img, "url")
    return {
        "title": title,
        "author": author,
        "language": language,
        "description": description,
        "artwork_url": artwork_url,
    }


def _extract_atom_feed_meta(root: ET.Element) -> dict:
    title = _child_text(root, f"{{{_ATOM_NS}}}title", "title") or "未命名播客"
    language = (
        root.attrib.get("{http://www.w3.org/XML/1998/namespace}lang") or ""
    ).strip().lower()
    author = ""
    for child in root:
        if _local_name(child.tag) == "author":
            author = _child_text(child, f"{{{_ATOM_NS}}}name", "name")
            if author:
                break
    description = _pick_best_description(
        _child_text(root, f"{{{_ATOM_NS}}}subtitle", "subtitle"),
        _child_text(root, f"{{{_ITUNES_NS}}}summary"),
        title=title,
        limit=1200,
    )
    artwork_url = _child_text(root, f"{{{_ATOM_NS}}}logo", "logo", "icon")
    return {
        "title": title,
        "author": author,
        "language": language,
        "description": description,
        "artwork_url": artwork_url,
    }


def _parse_feed_stream(
    chunks: Iterator[bytes],
    feed_url: str,
    *,
    limit: int = 80,
    max_xml_bytes: int = 16 * 1024 * 1024,
) -> dict:
    """流式解析 RSS 2.0 / Atom 字节流；收齐前 limit 个可用音频单集后立即停止读取。"""
    parser = ET.XMLPullParser(events=("start", "end"))
    scanner = _UnsafeXmlScanner()
    stack: list[ET.Element] = []
    root_elem: ET.Element | None = None
    root_name = ""
    channel_elem: ET.Element | None = None
    episodes: list[dict] = []
    total_bytes = 0
    head_checked = False
    head_buf = bytearray()
    stopped_early = False

    def _drain() -> None:
        nonlocal root_elem, root_name, channel_elem, stopped_early
        for event, elem in parser.read_events():
            if event == "start":
                if root_elem is None:
                    root_elem = elem
                    root_name = _local_name(elem.tag)
                    if root_name == "channel":
                        channel_elem = elem
                elif (
                    channel_elem is None
                    and len(stack) == 1
                    and _local_name(elem.tag) == "channel"
                ):
                    channel_elem = elem
                stack.append(elem)
            else:
                if stack:
                    stack.pop()
                parent = stack[-1] if stack else None
                lname = _local_name(elem.tag)
                if channel_elem is not None and parent is channel_elem and lname == "item":
                    ep = _parse_rss_item(elem, len(episodes) + 1)
                    if ep is not None:
                        episodes.append(ep)
                    try:
                        channel_elem.remove(elem)
                    except ValueError:
                        pass
                    elem.clear()
                    if (
                        len(episodes) >= limit
                        and _child_text(channel_elem, "title")
                    ):
                        stopped_early = True
                        return
                elif (
                    root_name == "feed"
                    and root_elem is not None
                    and parent is root_elem
                    and lname == "entry"
                ):
                    ep = _parse_atom_entry(elem, len(episodes) + 1)
                    if ep is not None:
                        episodes.append(ep)
                    try:
                        root_elem.remove(elem)
                    except ValueError:
                        pass
                    elem.clear()
                    if (
                        len(episodes) >= limit
                        and _child_text(root_elem, f"{{{_ATOM_NS}}}title", "title")
                    ):
                        stopped_early = True
                        return

    try:
        for chunk in chunks:
            if not chunk:
                continue
            total_bytes += len(chunk)
            if total_bytes > max_xml_bytes:
                raise ValueError("订阅源体积过大，不是有效的 RSS 文本文件。")
            if not head_checked:
                head_buf.extend(chunk)
                stripped = bytes(head_buf).lstrip(b"\xef\xbb\xbf \t\r\n")
                if not stripped:
                    continue
                low_head = stripped[:300].lower()
                if b"<html" in low_head or b"<!doctype html" in low_head:
                    raise ValueError(
                        "该链接返回的是普通网页而非 RSS 订阅源，请粘贴有效的 RSS 或 Apple Podcasts 链接。"
                    )
                if len(stripped) < 16:
                    continue
                head_checked = True
                feed_bytes = bytes(head_buf)
                head_buf.clear()
                scanner.check(feed_bytes)
                parser.feed(feed_bytes)
            else:
                scanner.check(chunk)
                parser.feed(chunk)
            _drain()
            if stopped_early:
                break
        if not head_checked:
            stripped = bytes(head_buf).lstrip(b"\xef\xbb\xbf \t\r\n")
            if not stripped:
                raise ValueError("该链接未返回有效的 RSS / 播客订阅内容。")
            low_head = stripped[:300].lower()
            if b"<html" in low_head or b"<!doctype html" in low_head:
                raise ValueError(
                    "该链接返回的是普通网页而非 RSS 订阅源，请粘贴有效的 RSS 或 Apple Podcasts 链接。"
                )
            scanner.check(bytes(head_buf))
            parser.feed(bytes(head_buf))
            _drain()
        if not stopped_early:
            parser.close()
            _drain()
    except ET.ParseError as e:
        raise ValueError(
            "该链接不是有效的 RSS / Atom XML 订阅源，无法解析单集列表。"
        ) from e

    if root_elem is None:
        raise ValueError("该链接未返回有效的 RSS / 播客订阅内容。")

    if root_name == "rss" or channel_elem is not None:
        channel = channel_elem if root_name == "rss" else (channel_elem or root_elem)
        if channel is None:
            raise ValueError("该链接不是有效的 RSS 播客源（缺少 channel 节点）。")
        meta = _extract_rss_channel_meta(channel)
    elif root_name == "feed":
        meta = _extract_atom_feed_meta(root_elem)
    else:
        raise ValueError("该链接不是有效的 RSS / Atom 播客订阅源。")

    if not episodes:
        raise ValueError("该订阅源中没有找到可用音频单集。")

    return {
        "kind": "podcast",
        **meta,
        "feed_url": feed_url,
        "episodes": episodes,
    }


def parse_feed_xml(xml_text: str, feed_url: str, *, limit: int = 80) -> dict:
    """解析 RSS 2.0 或 Atom XML 为统一播客结构。"""
    cleaned = (xml_text or "").lstrip("\ufeff \t\r\n")
    if not cleaned:
        raise ValueError("该链接未返回有效的 RSS / 播客订阅内容。")
    without_cdata = _CDATA_RE.sub("", cleaned)
    low_head = without_cdata[:300].lower()
    if "<html" in low_head or "<!doctype html" in low_head:
        raise ValueError("该链接返回的是普通网页而非 RSS 订阅源，请粘贴有效的 RSS 或 Apple Podcasts 链接。")
    if _UNSAFE_XML_DECL_RE.search(without_cdata):
        raise ValueError("订阅源包含不受支持的 XML DOCTYPE/ENTITY 声明，已拒绝解析。")

    try:
        root = ET.fromstring(cleaned)
    except ET.ParseError as e:
        raise ValueError(
            "该链接不是有效的 RSS / Atom XML 订阅源，无法解析单集列表。"
        ) from e

    root_name = _local_name(root.tag)
    episodes: list[dict] = []
    channel_node = _find_child(root, "channel")

    if root_name == "rss" or channel_node is not None:
        channel = channel_node if root_name == "rss" else (channel_node or root)
        if channel is None:
            raise ValueError("该链接不是有效的 RSS 播客源（缺少 channel 节点）。")
        meta = _extract_rss_channel_meta(channel)
        for item in _iter_children(channel, "item"):
            ep = _parse_rss_item(item, len(episodes) + 1)
            if ep is None:
                continue
            episodes.append(ep)
            if len(episodes) >= limit:
                break
    elif root_name == "feed":
        meta = _extract_atom_feed_meta(root)
        for child in root:
            if _local_name(child.tag) != "entry":
                continue
            ep = _parse_atom_entry(child, len(episodes) + 1)
            if ep is None:
                continue
            episodes.append(ep)
            if len(episodes) >= limit:
                break
    else:
        raise ValueError("该链接不是有效的 RSS / Atom 播客订阅源。")

    if not episodes:
        raise ValueError("该订阅源中没有找到可用音频单集。")

    return {
        "kind": "podcast",
        **meta,
        "feed_url": feed_url,
        "episodes": episodes,
    }


def _get_header(headers: dict[str, str], name: str) -> str:
    target = name.lower()
    if target in headers:
        return headers[target]
    for k, v in headers.items():
        if k.lower() == target:
            return v
    return ""


def _search_itunes_entity(
    term: str,
    entity: str,
    download_cfg: dict | None,
    *,
    limit: int = 25,
    http_get: Callable[..., _HttpResponse] | None = None,
) -> list[dict]:
    url = (
        "https://itunes.apple.com/search?"
        + urllib.parse.urlencode(
            {
                "media": "podcast",
                "entity": entity,
                "country": "US",
                "lang": "en_us",
                "limit": max(1, min(int(limit), 50)),
                "term": term,
            }
        )
    )
    getter = http_get or _http_get
    with getter(url, download_cfg=download_cfg, timeout=20, stream=False) as resp:
        try:
            data = json.loads(resp.content.decode("utf-8", errors="replace"))
        except json.JSONDecodeError as e:
            raise ValueError("播客搜索接口返回格式异常，请检查网络或代理设置。") from e
    raw_results = data.get("results")
    return raw_results if isinstance(raw_results, list) else []


def search_podcast_catalog(
    query: str,
    download_cfg: dict | None = None,
    *,
    llm_cfg: dict | None = None,
    limit: int = 20,
    episode_limit: int = 15,
    enrich_descriptions: bool = True,
    translate_titles: bool = True,
    http_get: Callable[..., _HttpResponse] | None = None,
    translator: Callable[[str, dict | None], list[str]] | None = None,
    title_translator: Callable[[list[str], dict | None], dict[str, str]] | None = None,
) -> dict:
    """仅检索英文播客节目与相关英文单集；中文输入自动转为英文关键词再按相关性重排。"""
    raw_query = (query or "").strip()
    if not raw_query:
        return {
            "query": "",
            "translated_terms": [],
            "results": [],
            "episodes": [],
        }

    is_cn = _contains_chinese(raw_query)
    if is_cn:
        if translator is not None:
            search_terms = translator(raw_query, llm_cfg)
        else:
            search_terms = translate_query_to_english(
                raw_query, llm_cfg, download_cfg=download_cfg
            )
        translated_terms = list(search_terms)
    else:
        search_terms = [raw_query]
        translated_terms = []

    phrases, tokens = _query_tokens(search_terms)

    show_by_feed: dict[str, tuple[int, int, dict]] = {}
    ep_by_key: dict[str, tuple[int, str, dict]] = {}
    episode_summary_by_feed: dict[str, str] = {}

    search_jobs = [
        (term, entity)
        for term in search_terms
        for entity in ("podcast", "podcastEpisode")
    ]
    raw_by_job: dict[tuple[str, str], list[dict]] = {}
    if search_jobs:
        with ThreadPoolExecutor(max_workers=min(8, len(search_jobs))) as pool:
            future_map = {
                pool.submit(
                    _search_itunes_entity,
                    term,
                    entity,
                    download_cfg,
                    limit=25,
                    http_get=http_get,
                ): (term, entity)
                for term, entity in search_jobs
            }
            for future, job in future_map.items():
                raw_by_job[job] = future.result()

    for term in search_terms:
        raw_shows = raw_by_job[(term, "podcast")]
        for item in raw_shows:
            if not isinstance(item, dict):
                continue
            feed_url = str(item.get("feedUrl") or "").strip()
            if not feed_url:
                continue
            title = str(
                item.get("collectionName") or item.get("trackName") or ""
            ).strip()
            author = str(item.get("artistName") or "").strip()
            if not is_english_text(title):
                continue
            if author and _NON_LATIN_SCRIPT_RE.search(author):
                continue
            genres = " ".join(
                str(g) for g in (item.get("genres") or []) if isinstance(g, str)
            )
            primary_genre = str(item.get("primaryGenreName") or "").strip()
            score = _relevance_score(
                phrases,
                tokens,
                primary=title,
                secondary=f"{primary_genre} {genres}",
                tertiary=author,
            )
            if score <= 0:
                continue
            track_count = int(item.get("trackCount") or 0)
            entry = {
                "title": title,
                "author": author,
                "feed_url": feed_url,
                "artwork_url": str(
                    item.get("artworkUrl600") or item.get("artworkUrl100") or ""
                ).strip(),
                "genre": primary_genre,
                "track_count": track_count,
                "description": "",
            }
            prev = show_by_feed.get(feed_url)
            if prev is None or (score, track_count) > (prev[0], prev[1]):
                show_by_feed[feed_url] = (score, track_count, entry)

        raw_episodes = raw_by_job[(term, "podcastEpisode")]
        for item in raw_episodes:
            if not isinstance(item, dict):
                continue
            audio_url = str(item.get("episodeUrl") or "").strip()
            if not audio_url:
                continue
            ep_title = str(item.get("trackName") or "").strip()
            show_title = str(item.get("collectionName") or "").strip()
            if not is_english_text(ep_title):
                continue
            if show_title and _NON_LATIN_SCRIPT_RE.search(show_title):
                continue
            summary = _strip_html(
                str(
                    item.get("shortDescription")
                    or item.get("description")
                    or ""
                )
            )
            if summary and _NON_LATIN_SCRIPT_RE.search(summary[:120]):
                continue
            ep_feed_url = str(item.get("feedUrl") or "").strip()
            if ep_feed_url and summary and ep_feed_url not in episode_summary_by_feed:
                episode_summary_by_feed[ep_feed_url] = _strip_html(summary, limit=180)
            score = _relevance_score(
                phrases,
                tokens,
                primary=ep_title,
                secondary=summary,
                tertiary=show_title,
            )
            if score <= 0:
                continue
            guid = str(item.get("episodeGuid") or audio_url).strip()
            pub_date = _parse_pub_date(str(item.get("releaseDate") or ""))
            dur_ms = float(item.get("trackTimeMillis") or 0.0)
            ep_artwork = str(
                item.get("artworkUrl600")
                or item.get("artworkUrl160")
                or item.get("artworkUrl60")
                or ""
            ).strip()
            if not ep_artwork and ep_feed_url in show_by_feed:
                ep_artwork = str(show_by_feed[ep_feed_url][2].get("artwork_url") or "")
            ep_entry = {
                "index": 0,
                "guid": guid,
                "title": ep_title,
                "audio_url": audio_url,
                "artwork_url": ep_artwork,
                "published_at": pub_date,
                "duration_seconds": round(dur_ms / 1000.0, 1) if dur_ms > 0 else 0.0,
                "summary": summary,
                "show_title": show_title or "英文播客",
                "feed_url": ep_feed_url,
            }
            dedup_key = guid or audio_url
            prev_ep = ep_by_key.get(dedup_key)
            if prev_ep is None or (score, pub_date) > (prev_ep[0], prev_ep[1]):
                ep_by_key[dedup_key] = (score, pub_date, ep_entry)

    sorted_shows = [
        item[2]
        for item in sorted(
            show_by_feed.values(), key=lambda x: (-x[0], -x[1])
        )[:limit]
    ]
    sorted_episodes = [
        {**item[2], "index": idx}
        for idx, item in enumerate(
            sorted(
                ep_by_key.values(), key=lambda x: (x[0], x[1]), reverse=True
            )[:episode_limit],
            start=1,
        )
    ]

    payload = {
        "query": raw_query,
        "translated_terms": translated_terms,
        "results": sorted_shows,
        "episodes": sorted_episodes,
    }
    if enrich_descriptions or translate_titles:
        return enrich_podcast_catalog(
            payload,
            download_cfg=download_cfg,
            llm_cfg=llm_cfg,
            enrich_descriptions=enrich_descriptions,
            translate_titles=translate_titles,
            http_get=http_get,
            title_translator=title_translator,
            episode_summary_by_feed=episode_summary_by_feed,
        )
    return payload


def enrich_podcast_catalog(
    payload: dict,
    download_cfg: dict | None = None,
    *,
    llm_cfg: dict | None = None,
    enrich_descriptions: bool = True,
    translate_titles: bool = True,
    http_get: Callable[..., _HttpResponse] | None = None,
    title_translator: Callable[[list[str], dict | None], dict[str, str]] | None = None,
    episode_summary_by_feed: dict[str, str] | None = None,
) -> dict:
    """为已返回的搜索结果补充 RSS 简介与中文译名，可独立执行以不阻塞首屏。"""
    if not isinstance(payload, dict):
        raise ValueError("播客搜索结果格式异常。")

    results = [
        dict(item)
        for item in (payload.get("results") or [])
        if isinstance(item, dict)
    ]
    episodes = [
        dict(item)
        for item in (payload.get("episodes") or [])
        if isinstance(item, dict)
    ]

    summary_by_feed = dict(episode_summary_by_feed or {})
    for item in episodes:
        feed_url = str(item.get("feed_url") or item.get("feedUrl") or "").strip()
        summary = _strip_html(str(item.get("summary") or ""), limit=180)
        if feed_url and summary and feed_url not in summary_by_feed:
            summary_by_feed[feed_url] = summary

    all_titles = [
        str(item.get("title") or "").strip()
        for item in [*results, *episodes]
        if str(item.get("title") or "").strip()
    ]
    def _translate_titles_safe() -> dict[str, str]:
        if not translate_titles or not all_titles:
            return {}
        try:
            if title_translator is not None:
                return title_translator(all_titles, llm_cfg) or {}
            return (
                translate_titles_to_chinese(
                    all_titles, llm_cfg, download_cfg=download_cfg
                )
                or {}
            )
        except Exception:  # noqa: BLE001
            return {}

    title_zh_map: dict[str, str] = {}
    if enrich_descriptions or translate_titles:
        max_workers = min(12, max(2, len(results))) if results else 2
        with ThreadPoolExecutor(max_workers=max_workers) as pool:
            title_future = (
                pool.submit(_translate_titles_safe)
                if translate_titles and all_titles
                else None
            )
            future_map = {}
            if enrich_descriptions:
                for show in results:
                    feed_url = str(
                        show.get("feed_url") or show.get("feedUrl") or ""
                    ).strip()
                    if not feed_url:
                        continue
                    future_map[
                        pool.submit(
                            _fetch_feed_brief_description,
                            feed_url,
                            download_cfg,
                            title=str(show.get("title") or ""),
                            timeout=4,
                            http_get=http_get,
                        )
                    ] = (show, feed_url)

            for future, (show, feed_url) in future_map.items():
                try:
                    description = future.result()
                except Exception:  # noqa: BLE001
                    description = ""
                show["description"] = (
                    description
                    or summary_by_feed.get(feed_url, "")
                    or str(show.get("description") or "")
                )

            if title_future is not None:
                title_zh_map = title_future.result()

    if translate_titles:
        for item in [*results, *episodes]:
            title = str(item.get("title") or "").strip()
            translated = str(title_zh_map.get(title) or "").strip()
            existing = str(
                item.get("title_zh") or item.get("titleZh") or ""
            ).strip()
            item["title_zh"] = translated or existing
            if "titleZh" in item:
                item["titleZh"] = translated or existing

    return {**payload, "results": results, "episodes": episodes}


def search_podcasts(
    query: str,
    download_cfg: dict | None = None,
    *,
    limit: int = 20,
    http_get: Callable[..., _HttpResponse] | None = None,
) -> list[dict]:
    term = (query or "").strip()
    if not term:
        return []
    raw_shows = _search_itunes_entity(
        term, "podcast", download_cfg, limit=max(25, limit), http_get=http_get
    )
    results: list[dict] = []
    for item in raw_shows:
        if not isinstance(item, dict):
            continue
        feed_url = str(item.get("feedUrl") or "").strip()
        if not feed_url:
            continue
        title = str(
            item.get("collectionName") or item.get("trackName") or ""
        ).strip()
        author = str(item.get("artistName") or "").strip()
        if not is_english_text(title):
            continue
        if author and _NON_LATIN_SCRIPT_RE.search(author):
            continue
        results.append(
            {
                "title": title,
                "author": author,
                "feed_url": feed_url,
                "artwork_url": str(
                    item.get("artworkUrl600") or item.get("artworkUrl100") or ""
                ).strip(),
                "genre": str(item.get("primaryGenreName") or "").strip(),
                "track_count": int(item.get("trackCount") or 0),
            }
        )
        if len(results) >= limit:
            break
    return results


def fetch_feed(
    feed_url: str,
    download_cfg: dict | None = None,
    *,
    limit: int = 80,
    etag: str | None = None,
    last_modified: str | None = None,
    http_get: Callable[..., _HttpResponse] | None = None,
) -> dict:
    url = (feed_url or "").strip()
    if not url:
        raise ValueError("订阅链接不能为空。")
    url = _validate_http_url(url, label="订阅链接")
    getter = http_get or _http_get
    cond_headers: dict[str, str] = {}
    if etag and etag.strip():
        cond_headers["If-None-Match"] = etag.strip()
    if last_modified and last_modified.strip():
        cond_headers["If-Modified-Since"] = last_modified.strip()
    req_kwargs: dict = {"download_cfg": download_cfg, "timeout": 20, "stream": True}
    if cond_headers:
        req_kwargs["headers"] = cond_headers
    with getter(url, **req_kwargs) as resp:
        if resp.status_code == 304:
            return {
                "not_modified": True,
                "etag": _get_header(resp.headers, "etag") or (etag or "").strip(),
                "last_modified": (
                    _get_header(resp.headers, "last-modified")
                    or (last_modified or "").strip()
                ),
            }
        ctype = _get_header(resp.headers, "content-type").split(";", 1)[0].strip().lower()
        if ctype.startswith("audio/"):
            return _single_audio_feed(resp.url or url)
        parsed = _parse_feed_stream(
            resp.iter_chunks(65536),
            resp.url or url,
            limit=limit,
        )
        resp_etag = _get_header(resp.headers, "etag").strip()
        resp_last_mod = _get_header(resp.headers, "last-modified").strip()
        if resp_etag:
            parsed["etag"] = resp_etag
        if resp_last_mod:
            parsed["last_modified"] = resp_last_mod
        return parsed


def _single_audio_feed(audio_url: str) -> dict:
    parsed = urllib.parse.urlparse(audio_url)
    stem = Path(urllib.parse.unquote(parsed.path)).stem.strip() or "音频直链"
    return {
        "kind": "single_audio",
        "title": stem,
        "author": parsed.hostname or "",
        "description": "",
        "artwork_url": "",
        "feed_url": "",
        "episodes": [
            {
                "index": 1,
                "guid": audio_url,
                "title": stem,
                "audio_url": audio_url,
                "published_at": "",
                "duration_seconds": 0.0,
                "summary": "",
            }
        ],
    }


def resolve_podcast_input(
    raw: str,
    download_cfg: dict | None = None,
    *,
    limit: int = 80,
    etag: str | None = None,
    last_modified: str | None = None,
    http_get: Callable[..., _HttpResponse] | None = None,
) -> dict:
    """解析 Apple Podcasts 链接、纯音频直链或 RSS/Atom 订阅地址。"""
    cleaned = fetch.extract_url(raw or "") or (raw or "").strip()
    if not cleaned:
        raise ValueError("请输入有效的播客或 RSS 链接。")

    if is_direct_audio_url(cleaned):
        return _single_audio_feed(cleaned)

    apple_id = extract_apple_podcast_id(cleaned)
    getter = http_get or _http_get
    if apple_id:
        lookup_url = f"https://itunes.apple.com/lookup?id={apple_id}"
        with getter(
            lookup_url, download_cfg=download_cfg, timeout=20, stream=False
        ) as resp:
            try:
                payload = json.loads(resp.content.decode("utf-8", errors="replace"))
            except json.JSONDecodeError as e:
                raise ValueError("Apple Podcasts 解析接口返回格式异常，请检查网络或代理设置。") from e
        feed_url = ""
        for entry in payload.get("results") or []:
            if isinstance(entry, dict) and entry.get("feedUrl"):
                feed_url = str(entry["feedUrl"]).strip()
                break
        if not feed_url:
            raise ValueError("未能从该 Apple Podcasts 链接查到对应的 RSS 订阅源。")
        return fetch_feed(
            feed_url,
            download_cfg=download_cfg,
            limit=limit,
            etag=etag,
            last_modified=last_modified,
            http_get=getter,
        )

    return fetch_feed(
        cleaned,
        download_cfg=download_cfg,
        limit=limit,
        etag=etag,
        last_modified=last_modified,
        http_get=getter,
    )


def _infer_audio_extension(url: str, content_type: str | None = None) -> str:
    try:
        path = urllib.parse.urlparse(url or "").path.lower()
        for ext in fetch.AUDIO_DIRECT_EXTS:
            if path.endswith(ext):
                return ext
    except Exception:  # noqa: BLE001
        pass
    ctype = (content_type or "").split(";", 1)[0].strip().lower()
    if ctype in _CONTENT_TYPE_EXT_MAP:
        return _CONTENT_TYPE_EXT_MAP[ctype]
    return ".mp3"


MAX_DIRECT_AUDIO_BYTES = 500 * 1024 * 1024


def download_direct_audio(
    audio_url: str,
    out_dir: Path,
    meta: dict,
    download_cfg: dict | None = None,
    *,
    http_get: Callable[..., _HttpResponse] | None = None,
    max_bytes: int = MAX_DIRECT_AUDIO_BYTES,
) -> tuple[Path, str, float]:
    """流式下载纯音频直链到 out_dir/audio.<ext>，写入 meta.json，已匹配缓存则跳过。"""
    audio_url = _validate_http_url(audio_url, label="音频链接")
    out_dir = Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    series = str(meta.get("series") or "播客").strip() or "播客"
    title = str(meta.get("title") or out_dir.name).strip() or out_dir.name
    feed_url = str(meta.get("feed_url") or "").strip()
    guid = str(meta.get("guid") or "").strip()

    probe_meta = {
        "source_type": "podcast",
        "url": audio_url,
        "guid": guid,
    }
    if meta.get("clip_start") is not None:
        probe_meta["clip_start"] = meta["clip_start"]
    if meta.get("clip_end") is not None:
        probe_meta["clip_end"] = meta["clip_end"]
    ready = fetch._find_ready_audio(out_dir)
    existing_meta = fetch._read_meta(out_dir)
    if ready is not None and fetch._meta_matches_source(existing_meta, probe_meta):
        audio = fetch.ensure_audio_file(ready, out_dir)
        return (
            audio,
            str(existing_meta.get("title") or title),
            float(existing_meta.get("duration") or meta.get("duration") or 0.0),
        )

    fetch._cleanup_stale_audio_temps(out_dir)
    getter = http_get or _http_get
    part_path: Path | None = None
    try:
        with getter(
            audio_url, download_cfg=download_cfg, timeout=60, stream=True
        ) as resp:
            ext = _infer_audio_extension(
                resp.url or audio_url,
                _get_header(resp.headers, "content-type"),
            )
            dst = out_dir / f"audio{ext}"
            part_path = out_dir / f"audio{ext}.part"
            total_bytes = 0
            with part_path.open("wb") as fh:
                for chunk in resp.iter_chunks(65536):
                    if not chunk:
                        continue
                    total_bytes += len(chunk)
                    if max_bytes > 0 and total_bytes > max_bytes:
                        raise RuntimeError(
                            f"音频文件超过大小限制（{max_bytes // (1024 * 1024)} MB），已中止下载。"
                        )
                    fh.write(chunk)
            if total_bytes <= 0:
                raise RuntimeError("下载到的音频文件为空，请检查链接或稍后重试。")
            part_path.replace(dst)
            part_path = None
    finally:
        if part_path is not None and part_path.exists():
            try:
                part_path.unlink()
            except OSError:
                pass

    duration, has_audio, _ = fetch._probe_media_streams(dst)
    if not has_audio:
        try:
            dst.unlink()
        except OSError:
            pass
        raise RuntimeError("该文件不包含音轨，无法用于听力精听。")

    audio = fetch.ensure_audio_file(dst, out_dir)
    fetch._write_meta(
        out_dir,
        fetch._attach_pending_clip_meta(
            {
                "source_type": "podcast",
                "platform": "播客",
                "series": series,
                "title": title,
                "duration": float(duration or meta.get("duration") or 0.0),
                "url": audio_url,
                "feed_url": feed_url,
                "guid": guid or audio_url,
            },
            meta,
        ),
    )
    return audio, title, float(duration or meta.get("duration") or 0.0)

