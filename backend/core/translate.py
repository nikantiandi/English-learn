"""调用 DeepSeek 把英文句子批量译成中文。

关键不是"翻对"，而是"翻得像人说的话"——播客里满是填充词和省略句，
直译出来的中文会失去可读性，也就失去了辅助理解的价值。
"""
from __future__ import annotations

import email.utils
import json
import re
import time
import urllib.parse
from pathlib import Path

import requests

from core import fetch
from core.io_utils import atomic_write_json

SYSTEM = "你是专业的英中翻译，为中文母语的英语听力学习者制作双语对照材料。"

PROMPT_TMPL = """下面是一段英文播客的逐句转写，口语化，含填充词、省略、重复和语气词。

请逐句译成中文。要求：
1. 意译优先，译成自然的中文口语，避免书面语和翻译腔
2. 保留说话人的语气、情绪和幽默感
3. you know / I mean / like / kind of 这类填充词弱化或省略，不要译成"你知道的""我是说"
4. 人名、品牌、专有名词保留原文
5. 严格逐句对应，每行格式为「序号. 译文」
6. 只输出译文行，不要标题、解释、空行、Markdown 符号

{context}待译：
{body}"""

_FATAL_HTTP_STATUSES = {400, 401, 402, 403, 404, 422}


class FatalTranslationError(RuntimeError):
    """认证、配额或接口配置类致命错误，不应继续重试或写入空译文。"""


class _RetryableTranslationError(RuntimeError):
    def __init__(self, message: str, *, retry_after: float | None = None) -> None:
        super().__init__(message)
        self.retry_after = retry_after


def _parse_retry_after(headers: object) -> float | None:
    if not headers or not hasattr(headers, "get"):
        return None
    raw = headers.get("retry-after") or headers.get("Retry-After")
    if not raw:
        return None
    text = str(raw).strip()
    if not text:
        return None
    try:
        secs = float(text)
        return max(0.0, min(60.0, secs))
    except ValueError:
        pass
    try:
        dt = email.utils.parsedate_to_datetime(text)
        delay = dt.timestamp() - time.time()
        return max(0.0, min(60.0, delay))
    except Exception:  # noqa: BLE001
        return None


def _endpoint_url(base_url: str) -> str:
    base = str(base_url or "").strip().rstrip("/")
    if not base:
        raise FatalTranslationError("未配置翻译接口地址（base_url）。")
    parsed = urllib.parse.urlparse(base)
    scheme = parsed.scheme.lower()
    if scheme not in ("http", "https") or not parsed.netloc:
        raise FatalTranslationError("翻译接口地址必须以 http:// 或 https:// 开头。")
    if scheme != "https" and not fetch.is_local_host(base):
        raise FatalTranslationError("非本机翻译接口必须使用 HTTPS 地址，禁止明文传输 API Key。")
    if base.endswith("/chat/completions"):
        return base
    return base + "/chat/completions"


def _call(prompt: str, cfg: dict, download_cfg: dict | None = None) -> str:
    headers = {"Content-Type": "application/json"}
    api_key = str(cfg.get("api_key") or "").strip()
    if api_key:
        headers["Authorization"] = f"Bearer {api_key}"
    endpoint = _endpoint_url(cfg.get("base_url", ""))
    body = {
        "model": cfg["model"],
        "messages": [
            {"role": "system", "content": SYSTEM},
            {"role": "user", "content": prompt},
        ],
        "temperature": float(cfg.get("temperature", 0.4)),
        "max_tokens": 4000,
    }
    if download_cfg is not None:
        r = fetch.http_post_json(
            endpoint,
            body,
            headers=headers,
            download_cfg=download_cfg,
            timeout=180,
        )
    else:
        r = requests.post(
            endpoint,
            headers=headers,
            json=body,
            timeout=180,
        )
    if r.status_code in _FATAL_HTTP_STATUSES:
        detail = fetch.sanitize_sensitive_text(r.text[:300])
        if r.status_code in (401, 403):
            raise FatalTranslationError(
                f"翻译接口鉴权失败（HTTP {r.status_code}），请检查 API Key 或模型权限：{detail}"
            )
        raise FatalTranslationError(f"翻译接口配置或请求错误（HTTP {r.status_code}）：{detail}")
    if r.status_code != 200:
        retry_after = _parse_retry_after(getattr(r, "headers", None))
        raise _RetryableTranslationError(
            f"HTTP {r.status_code}: {fetch.sanitize_sensitive_text(r.text[:300])}",
            retry_after=retry_after,
        )
    try:
        payload = r.json()
        choices = payload.get("choices") if isinstance(payload, dict) else None
        if not isinstance(choices, list) or not choices:
            raise RuntimeError("翻译接口返回格式异常：缺少 choices")
        msg = choices[0].get("message") if isinstance(choices[0], dict) else None
        content = msg.get("content") if isinstance(msg, dict) else None
    except RuntimeError:
        raise
    except Exception as e:  # noqa: BLE001
        raise RuntimeError(f"翻译接口返回 JSON 解析失败：{e}") from e
    if not isinstance(content, str) or not content.strip():
        raise RuntimeError("翻译接口返回内容为空")
    return content


def _parse(text: str, n: int) -> list[str] | None:
    got: dict[int, str] = {}
    for line in text.splitlines():
        line = line.strip().lstrip("-*•· ").strip()
        m = re.match(r"^(\d+)\s*[.、)．:：]\s*(.+)$", line)
        if m:
            i = int(m.group(1))
            if 1 <= i <= n:
                got[i] = m.group(2).strip()
    if len(got) == n:
        return [got[i] for i in range(1, n + 1)]
    return None


def _translate_batch(
    batch: list[dict],
    prev: list[str],
    cfg: dict,
    download_cfg: dict | None = None,
    *,
    depth: int = 0,
) -> list[str]:
    body = "\n".join(f"{j + 1}. {s['text']}" for j, s in enumerate(batch))
    ctx = ""
    if prev:
        ctx = "上文（仅供理解语境，不必翻译）：\n" + "\n".join(f"· {p}" for p in prev) + "\n\n"
    prompt = PROMPT_TMPL.format(context=ctx, body=body)

    max_attempts = 3 if depth == 0 else 2
    for attempt in range(max_attempts):
        try:
            raw = _call(prompt, cfg, download_cfg=download_cfg)
            parsed = _parse(raw, len(batch))
            if parsed:
                return parsed
            if len(batch) > 1 and depth < 4:
                mid = len(batch) // 2
                print(f"\n    [拆分] 批次返回 {len(batch)} 句不完整，拆成两半重试")
                left = _translate_batch(
                    batch[:mid], prev, cfg, download_cfg=download_cfg, depth=depth + 1
                )
                right = _translate_batch(
                    batch[mid:],
                    prev + [s["text"] for s in batch[:mid]],
                    cfg,
                    download_cfg=download_cfg,
                    depth=depth + 1,
                )
                return left + right
        except FatalTranslationError:
            raise
        except _RetryableTranslationError as e:
            delay = max(float(2 * (attempt + 1)), float(e.retry_after or 0.0))
            print(f"\n    [重试 {attempt + 1}/{max_attempts}] {fetch.sanitize_sensitive_text(str(e))}")
            time.sleep(delay)
        except Exception as e:  # noqa: BLE001
            print(f"\n    [重试 {attempt + 1}/{max_attempts}] {fetch.sanitize_sensitive_text(str(e))}")
            time.sleep(2 * (attempt + 1))

    out: list[str] = []
    for s in batch:
        try:
            raw = _call(
                PROMPT_TMPL.format(context="", body=f"1. {s['text']}"),
                cfg,
                download_cfg=download_cfg,
            )
            p = _parse(raw, 1)
            out.append(p[0] if p else "")
        except FatalTranslationError:
            raise
        except Exception:  # noqa: BLE001
            out.append("")
    return out


def _translation_signature(cfg: dict) -> dict[str, str]:
    base_url = str(cfg.get("base_url") or "").strip()
    return {
        "model": str(cfg.get("model") or "").strip(),
        "base_url": _endpoint_url(base_url) if base_url else "",
    }


def _meta_path_for(cache_path: Path) -> Path:
    return cache_path.with_name(f"{cache_path.stem}.meta.json")


def _read_translation_meta(cache_path: Path) -> dict[str, str] | None:
    meta_path = _meta_path_for(cache_path)
    if not meta_path.exists():
        return None
    try:
        parsed = json.loads(meta_path.read_text(encoding="utf-8"))
    except Exception:  # noqa: BLE001
        return None
    if not isinstance(parsed, dict):
        return None
    return {
        "model": str(parsed.get("model") or "").strip(),
        "base_url": str(parsed.get("base_url") or "").strip(),
    }


def _write_translation_cache(
    cache_path: Path, sentences: list[dict], signature: dict[str, str]
) -> None:
    atomic_write_json(cache_path, sentences, indent=1)
    atomic_write_json(_meta_path_for(cache_path), signature, indent=1)


def translate(
    sentences: list[dict],
    cfg: dict,
    cache_path: Path,
    download_cfg: dict | None = None,
    *,
    resume: bool = False,
) -> list[dict]:
    current_sig = _translation_signature(cfg)
    cached_by_text: dict[str, str] = {}
    if cache_path.exists():
        try:
            cached = json.loads(cache_path.read_text(encoding="utf-8"))
        except Exception:  # noqa: BLE001
            cached = None
        cached_sig = _read_translation_meta(cache_path)
        sig_mismatch = cached_sig is not None and (
            cached_sig.get("model", "") != current_sig["model"]
            or cached_sig.get("base_url", "") != current_sig["base_url"]
        )
        all_non_empty = (
            isinstance(cached, list)
            and bool(cached)
            and all(
                isinstance(item, dict) and str(item.get("zh") or "").strip()
                for item in cached
            )
        )
        legacy_full_cache_stale = (
            cached_sig is None
            and not resume
            and all_non_empty
            and bool(current_sig["model"])
        )
        if sig_mismatch:
            old_model = cached_sig.get("model") or "未知"
            new_model = current_sig["model"] or "未知"
            print(f"  [缓存] 翻译模型已变更（{old_model} -> {new_model}），重新翻译")
        elif legacy_full_cache_stale:
            print("  [缓存] 旧版译文缓存缺少模型信息，重新翻译")
        else:
            # 只在句子内容完全一致且全部已有非空译文时整体复用；否则仅复用已有非空译文并补译空句。
            if (
                isinstance(cached, list)
                and cached
                and len(cached) == len(sentences)
                and all(
                    isinstance(b, dict)
                    and a.get("text") == b.get("text")
                    and str(b.get("zh") or "").strip()
                    for a, b in zip(sentences, cached)
                )
            ):
                for s, c in zip(sentences, cached):
                    s["zh"] = str(c.get("zh") or "").strip()
                _write_translation_cache(cache_path, sentences, current_sig)
                print("  [缓存] 复用已有译文")
                return sentences
            if isinstance(cached, list):
                for c in cached:
                    if isinstance(c, dict):
                        t = str(c.get("text", "")).strip()
                        zh = str(c.get("zh", "")).strip()
                        if t and zh:
                            cached_by_text.setdefault(t, zh)

    reused = 0
    pending: list[int] = []
    for idx, s in enumerate(sentences):
        t = str(s.get("text", "")).strip()
        if t in cached_by_text:
            s["zh"] = cached_by_text[t]
            reused += 1
        else:
            s["zh"] = ""
            pending.append(idx)

    if reused and not pending:
        _write_translation_cache(cache_path, sentences, current_sig)
        print(f"  [缓存] 按句复用全部 {reused} 条译文")
        return sentences
    if reused:
        print(f"  [缓存] 复用 {reused} 条未变译文，补译 {len(pending)} 条")

    bs = max(1, int(cfg.get("batch_size", 15)))
    total = len(pending)
    done = 0
    translated_new = 0
    while done < total:
        idx_batch = pending[done : done + bs]
        batch = [sentences[i] for i in idx_batch]
        first_idx = idx_batch[0]
        prev = [s["text"] for s in sentences[max(0, first_idx - 2) : first_idx]]
        zh = _translate_batch(batch, prev, cfg, download_cfg=download_cfg)
        for s, t in zip(batch, zh):
            cleaned = str(t or "").strip()
            s["zh"] = cleaned
            if cleaned:
                translated_new += 1
        done += len(batch)
        _write_translation_cache(cache_path, sentences, current_sig)
        print(f"\r    翻译 {done}/{total}", end="", flush=True)
    if total:
        print()

    if total > 0 and translated_new == 0:
        raise RuntimeError("翻译全部失败（未获得任何有效译文），请检查 API Key、网络或代理设置。")

    _write_translation_cache(cache_path, sentences, current_sig)
    missing = sum(1 for s in sentences if not str(s.get("zh") or "").strip())
    if missing:
        print(f"  [注意] 有 {missing} 句未获得译文，下次重试将自动补译")
    return sentences
