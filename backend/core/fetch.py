"""从主流媒体/新闻站点（yt-dlp 支持）或本地音视频提取音频。"""
from __future__ import annotations

import atexit
import ctypes
import importlib.util
import ipaddress
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable, Literal

from core.io_utils import atomic_write_json

AUDIO_DIRECT_EXTS: frozenset[str] = frozenset(
    {".m4a", ".mp3", ".aac", ".ogg", ".opus", ".wav", ".flac"}
)
VIDEO_CONTAINER_EXTS: frozenset[str] = frozenset(
    {".mp4", ".mkv", ".mov", ".webm", ".avi", ".flv", ".m4v", ".ts"}
)

# (域名集合, yt-dlp extractor_key 精确/前缀集合, 显示平台名)
_PLATFORM_RULES: tuple[tuple[tuple[str, ...], tuple[str, ...], str], ...] = (
    (("youtube.com", "youtu.be"), ("youtube",), "YouTube"),
    (("douyin.com", "iesdouyin.com"), ("douyin",), "抖音"),
    (("bilibili.com", "b23.tv", "bilibili.tv"), ("bilibili", "biliintl"), "B站"),
    (("bbc.com", "bbc.co.uk"), ("bbc",), "BBC"),
    (("cnn.com",), ("cnn",), "CNN"),
    (("reuters.com",), ("reuters",), "Reuters"),
    (("npr.org",), ("npr",), "NPR"),
    (("nytimes.com",), ("nytimes",), "NYTimes"),
    (("theguardian.com",), ("theguardian",), "The Guardian"),
    (("dw.com",), ("dw",), "DW"),
    (("aljazeera.com",), ("aljazeera",), "Al Jazeera"),
    (("cnbc.com",), ("cnbc",), "CNBC"),
    (("bloomberg.com",), ("bloomberg",), "Bloomberg"),
    (("abcnews.go.com",), ("abcnews",), "ABC News"),
    (("cbsnews.com",), ("cbsnews",), "CBS News"),
    (("nbcnews.com",), ("nbcnews",), "NBC News"),
    (("foxnews.com", "foxsports.com"), ("foxnews", "fox9", "foxsports"), "Fox News"),
    (("ted.com",), ("ted",), "TED"),
    (("twitter.com", "x.com"), ("twitter",), "X"),
    (("xiaohongshu.com", "xhslink.com"), ("xiaohongshu",), "小红书"),
    (("weibo.com", "weibo.cn"), ("weibo",), "微博"),
    (("tiktok.com",), ("tiktok",), "TikTok"),
    (("ixigua.com",), ("ixigua",), "西瓜视频"),
    (("toutiao.com",), ("toutiao",), "今日头条"),
)

_NEWS_PLATFORMS: frozenset[str] = frozenset(
    {
        "BBC",
        "CNN",
        "Reuters",
        "NPR",
        "NYTimes",
        "The Guardian",
        "DW",
        "Al Jazeera",
        "CNBC",
        "Bloomberg",
        "ABC News",
        "CBS News",
        "NBC News",
        "Fox News",
        "TED",
    }
)

CN_DIRECT_DOMAINS: tuple[str, ...] = (
    "bilibili.com",
    "b23.tv",
    "douyin.com",
    "iesdouyin.com",
    "xiaohongshu.com",
    "xhslink.com",
    "weibo.com",
    "weibo.cn",
    "ixigua.com",
    "toutiao.com",
    "youku.com",
    "iqiyi.com",
    "qq.com",
    "163.com",
    "acfun.cn",
    "cctv.com",
    "cntv.cn",
    "thepaper.cn",
    "guancha.cn",
    "xinhuanet.com",
    "people.com.cn",
    "deepseek.com",
    "iciba.com",
    "youdao.com",
    "dict.cn",
)

_URL_RE = re.compile(r"https?://[^\s<>'\"\u3000\u4e00-\u9fff]+")
_BV_RE = re.compile(r"(BV[0-9A-Za-z]{10})")
_TRAILING_PUNCT = "，。！？；、）】》”’」』〕〉：～\"'.,!?;)]}>"
_LOCAL_PATH_RE = re.compile(r"^(?:[A-Za-z]:[\\/]|\\\\)")
_SENSITIVE_PROXY_RE = re.compile(
    r"((?:https?|socks(?:4a?|5h?)?)://)([^/\s@]+)@", re.IGNORECASE
)
_SENSITIVE_BEARER_RE = re.compile(
    r"(Bearer\s+)[A-Za-z0-9._~+/=-]{6,}", re.IGNORECASE
)
_SENSITIVE_API_KEY_RE = re.compile(r"\bsk-[A-Za-z0-9_-]{8,}")
_SENSITIVE_QUERY_SECRET_RE = re.compile(
    r"([?&](?:api[_-]?key|access[_-]?token|token)=)[^&\s]+", re.IGNORECASE
)
_MERGED_COOKIE_PID_RE = re.compile(r"^bilisub_merged_cookies_(\d+)_.*\.txt$")
_DOUYIN_ID_PATTERNS = (
    re.compile(r"/(?:share/)?(?:video|note)/(\d{15,22})"),
    re.compile(r"[?&](?:modal_id|vid)=(\d{15,22})"),
)


class _SanitizingYdlLogger:
    """过滤 yt-dlp 输出中的代理凭据，仅透传脱敏后的错误行。"""

    def debug(self, msg: str) -> None:
        return None

    def info(self, msg: str) -> None:
        return None

    def warning(self, msg: str) -> None:
        return None

    def error(self, msg: str) -> None:
        clean = sanitize_sensitive_text(msg)
        try:
            print(clean, file=sys.stderr)
        except Exception:  # noqa: BLE001
            pass


@dataclass(frozen=True)
class SourceSpec:
    kind: Literal["url", "local"]
    raw: str
    url: str = ""
    local_path: Path | None = None
    is_bilibili: bool = False


def load_download_config(cfg: dict | None) -> dict:
    """从 config.json 读取下载与网络配置，并兼容旧版 cookies_from_browser 字段。"""
    cfg = cfg or {}
    raw_dl = cfg.get("download")
    dl = raw_dl if isinstance(raw_dl, dict) else {}

    proxy_mode = str(dl.get("proxy_mode") or "system").strip().lower()
    if proxy_mode not in ("none", "system", "custom"):
        proxy_mode = "system"

    proxy_url = str(
        os.environ.get("ENGLISH_LEARN_PROXY_URL") or dl.get("proxy_url") or ""
    ).strip()
    bypass_cn_direct = dl.get("bypass_cn_direct")
    if not isinstance(bypass_cn_direct, bool):
        bypass_cn_direct = True

    legacy_browser = str(cfg.get("cookies_from_browser") or "").strip().lower()
    if "cookie_mode" in dl and str(dl.get("cookie_mode") or "").strip():
        cookie_mode = str(dl.get("cookie_mode")).strip().lower()
    elif legacy_browser:
        cookie_mode = "browser"
    else:
        cookie_mode = "none"
    if cookie_mode not in ("none", "browser", "file"):
        cookie_mode = "none"

    cookie_browser = str(
        dl.get("cookie_browser") or legacy_browser or "edge"
    ).strip().lower()
    raw_files = dl.get("cookie_files")
    cookie_files: list[str] = []
    if isinstance(raw_files, list):
        for item in raw_files:
            val = str(item or "").strip()
            if val and val not in cookie_files:
                cookie_files.append(val)
    single_file = str(dl.get("cookie_file") or "").strip()
    if single_file and single_file not in cookie_files:
        cookie_files.insert(0, single_file)
    cookie_file = cookie_files[0] if cookie_files else ""

    return {
        "proxy_mode": proxy_mode,
        "proxy_url": proxy_url,
        "bypass_cn_direct": bypass_cn_direct,
        "cookie_mode": cookie_mode,
        "cookie_browser": cookie_browser,
        "cookie_file": cookie_file,
        "cookie_files": cookie_files,
    }


def _strip_matching_quotes(text: str) -> str:
    cleaned = text.strip()
    if len(cleaned) >= 2 and cleaned[0] == cleaned[-1] and cleaned[0] in ('"', "'"):
        cleaned = cleaned[1:-1].strip()
    return cleaned


def _looks_like_local_path(text: str) -> bool:
    return bool(_LOCAL_PATH_RE.match(text))


def extract_url(text: str) -> str | None:
    """从整段分享文案中提取首个 http(s) 链接，或裸 B 站 BV 号。"""
    raw = (text or "").strip()
    if not raw:
        return None
    m = _URL_RE.search(raw)
    if m:
        url = m.group(0).rstrip(_TRAILING_PUNCT)
        return url or None
    bv = _BV_RE.search(raw)
    if bv:
        return f"https://www.bilibili.com/video/{bv.group(1)}"
    return None


def _host_of(url: str) -> str:
    try:
        return (urllib.parse.urlparse(url).hostname or "").lower()
    except Exception:  # noqa: BLE001
        return ""


def _host_matches(host: str, domains: tuple[str, ...]) -> bool:
    if not host:
        return False
    return any(host == d or host.endswith(f".{d}") for d in domains)


def is_local_host(url: str) -> bool:
    host = _host_of(url)
    return host in ("localhost", "127.0.0.1", "::1") or host.endswith(".localhost")


def is_socks_proxy(proxy: str | None) -> bool:
    low = (proxy or "").strip().lower()
    return low.startswith(("socks4://", "socks4a://", "socks5://", "socks5h://"))


def _has_pysocks() -> bool:
    return importlib.util.find_spec("socks") is not None


@dataclass(frozen=True)
class HttpPostResponse:
    status_code: int
    text: str
    headers: dict[str, str] = field(default_factory=dict)

    def json(self) -> object:
        return json.loads(self.text)


_HTTP_SESSION_LOCAL = threading.local()


def _get_pooled_session(*, trust_env: bool):
    import requests
    from requests.adapters import HTTPAdapter

    attr = "session_env" if trust_env else "session_direct"
    sess = getattr(_HTTP_SESSION_LOCAL, attr, None)
    if sess is None:
        sess = requests.Session()
        sess.trust_env = trust_env
        adapter = HTTPAdapter(pool_connections=16, pool_maxsize=32)
        sess.mount("http://", adapter)
        sess.mount("https://", adapter)
        setattr(_HTTP_SESSION_LOCAL, attr, sess)
    return sess


def http_post_json(
    url: str,
    payload: dict,
    *,
    headers: dict[str, str] | None = None,
    download_cfg: dict | None = None,
    timeout: int | float = 60,
) -> HttpPostResponse:
    """按 resolve_proxy 规则发送 JSON POST；支持直连、本地地址绕过代理以及无 PySocks 时的 SOCKS5 回退。"""
    req_headers = {"Content-Type": "application/json", **(headers or {})}
    proxy = resolve_proxy(url, download_cfg)

    if is_socks_proxy(proxy) and not _has_pysocks():
        from yt_dlp import YoutubeDL
        from yt_dlp.networking.common import Request
        from yt_dlp.networking.exceptions import HTTPError as YdlHttpError

        body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        ydl = YoutubeDL(
            {
                "proxy": proxy,
                "quiet": True,
                "no_warnings": True,
                "socket_timeout": timeout,
                "logger": _SanitizingYdlLogger(),
            }
        )
        try:
            resp_headers: dict[str, str] = {}
            try:
                resp = ydl.urlopen(Request(url, data=body, headers=req_headers))
                try:
                    status = int(getattr(resp, "status", 200) or 200)
                    raw = resp.read()
                    resp_headers = {
                        str(k).lower(): str(v) for k, v in (getattr(resp, "headers", None) or {}).items()
                    }
                finally:
                    resp.close()
            except YdlHttpError as e:
                status = int(getattr(e, "status", 500) or 500)
                try:
                    err_resp = getattr(e, "response", None)
                    raw = err_resp.read() if err_resp is not None else b""
                    if err_resp is not None and getattr(err_resp, "headers", None):
                        resp_headers = {
                            str(k).lower(): str(v) for k, v in err_resp.headers.items()
                        }
                except Exception:  # noqa: BLE001
                    raw = b""
                finally:
                    try:
                        e.close()
                    except Exception:  # noqa: BLE001
                        pass
            return HttpPostResponse(
                status_code=status,
                text=raw.decode("utf-8", errors="replace"),
                headers=resp_headers,
            )
        finally:
            ydl.close()

    session = _get_pooled_session(trust_env=(proxy != ""))
    proxies: dict[str, str | None] | None = None
    if proxy == "":
        proxies = {"http": None, "https": None}
    elif proxy:
        proxies = {"http": proxy, "https": proxy}

    resp = session.post(
        url,
        headers=req_headers,
        json=payload,
        proxies=proxies,  # type: ignore[arg-type]
        timeout=timeout,
    )
    resp_headers = {str(k).lower(): str(v) for k, v in (resp.headers or {}).items()}
    return HttpPostResponse(
        status_code=resp.status_code,
        text=resp.text,
        headers=resp_headers,
    )


def is_cn_direct_host(url: str) -> bool:
    return _host_matches(_host_of(url), CN_DIRECT_DOMAINS)


def resolve_proxy(url: str, download_cfg: dict | None) -> str | None:
    """返回传给 yt-dlp/urllib 的代理地址。
    - 返回 "" 表示显式禁用代理（直连）；
    - 返回 "http://..." 等字符串表示使用该代理；
    - 返回 None 表示遵循系统/环境默认代理。
    """
    if is_local_host(url):
        return ""
    cfg = load_download_config({"download": download_cfg}) if download_cfg and "download" not in download_cfg else load_download_config(download_cfg)
    mode = cfg["proxy_mode"]
    if mode == "none":
        return ""
    if cfg["bypass_cn_direct"] and is_cn_direct_host(url):
        return ""
    if mode == "custom":
        return cfg["proxy_url"] or None
    # system 模式：若系统代理已配置则交给 urllib/yt-dlp 自动读取
    proxies = urllib.request.getproxies()
    sys_proxy = proxies.get("https") or proxies.get("http") or proxies.get("all")
    return sys_proxy or None


def _is_non_public_ip(ip: ipaddress.IPv4Address | ipaddress.IPv6Address) -> bool:
    if isinstance(ip, ipaddress.IPv6Address) and ip.ipv4_mapped is not None:
        ip = ip.ipv4_mapped
    return (
        ip.is_private
        or ip.is_loopback
        or ip.is_link_local
        or ip.is_multicast
        or ip.is_reserved
        or ip.is_unspecified
    )


def validate_public_http_url(
    url: str,
    *,
    label: str = "链接",
    check_dns: bool = False,
) -> str:
    """校验外部 HTTP(S) 地址，拒绝 file:// 等非 HTTP 协议与本机/内网地址（防 SSRF）。"""
    cleaned = (url or "").strip()
    parsed = urllib.parse.urlparse(cleaned)
    if parsed.scheme.lower() not in ("http", "https") or not parsed.netloc:
        raise ValueError(f"{label}必须是有效的 http:// 或 https:// 地址。")
    host = (parsed.hostname or "").strip().lower().rstrip(".")
    if not host:
        raise ValueError(f"{label}缺少有效主机名。")
    if (
        host == "localhost"
        or host.endswith(".localhost")
        or host.endswith(".local")
        or host.endswith(".internal")
    ):
        raise ValueError(f"{label}不允许访问本机或内网地址（{host}）。")

    try:
        ip = ipaddress.ip_address(host)
    except ValueError:
        ip = None
    if ip is not None:
        if _is_non_public_ip(ip):
            raise ValueError(f"{label}不允许访问本机或内网地址（{host}）。")
        return cleaned

    if check_dns:
        try:
            infos = socket.getaddrinfo(host, None)
        except OSError:
            infos = []
        for info in infos:
            sockaddr = info[4]
            raw_ip = sockaddr[0] if sockaddr else ""
            if not raw_ip:
                continue
            try:
                resolved_ip = ipaddress.ip_address(raw_ip.split("%", 1)[0])
            except ValueError:
                continue
            if _is_non_public_ip(resolved_ip):
                raise ValueError(f"{label}解析到了受限的本机或内网地址（{host}）。")
    return cleaned


class _SafeRedirectHandler(urllib.request.HTTPRedirectHandler):
    def __init__(self, *, check_dns: bool, max_redirects: int = 5) -> None:
        super().__init__()
        self._check_dns = check_dns
        self._max_redirects = max_redirects
        self._hops = 0

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        self._hops += 1
        if self._hops > self._max_redirects:
            raise ValueError("短链重定向次数过多，已中止。")
        resolved = urllib.parse.urljoin(req.full_url, newurl)
        validate_public_http_url(resolved, label="重定向链接", check_dns=self._check_dns)
        return super().redirect_request(req, fp, code, msg, headers, resolved)


def _expand_redirect(url: str, proxy: str | None) -> str:
    """跟随短链重定向，返回最终落地 URL；失败或重定向目标不安全时回退原 URL。"""
    check_dns = not bool(proxy)
    try:
        safe_url = validate_public_http_url(url, label="短链地址", check_dns=check_dns)
    except ValueError:
        return url

    handlers: list[urllib.request.BaseHandler] = [
        _SafeRedirectHandler(check_dns=check_dns)
    ]
    if proxy == "":
        handlers.append(urllib.request.ProxyHandler({}))
    elif proxy:
        handlers.append(urllib.request.ProxyHandler({"http": proxy, "https": proxy}))
    opener = urllib.request.build_opener(*handlers)
    req = urllib.request.Request(
        safe_url,
        headers={
            "User-Agent": (
                "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
                "AppleWebKit/537.36 (KHTML, like Gecko) "
                "Chrome/130.0.0.0 Safari/537.36"
            )
        },
    )
    try:
        with opener.open(req, timeout=15) as resp:
            final_url = resp.geturl() or safe_url
            validate_public_http_url(final_url, label="落地链接", check_dns=False)
            return final_url
    except urllib.error.HTTPError as e:
        final_url = e.geturl() or safe_url
        try:
            validate_public_http_url(final_url, label="落地链接", check_dns=False)
            return final_url
        except ValueError:
            return safe_url
    except Exception:  # noqa: BLE001
        return safe_url


def _normalize_douyin_url(url: str) -> str | None:
    host = _host_of(url)
    if not _host_matches(host, ("douyin.com", "iesdouyin.com")):
        return None
    for pat in _DOUYIN_ID_PATTERNS:
        m = pat.search(url)
        if m:
            return f"https://www.douyin.com/video/{m.group(1)}"
    return None


def normalize_url(url: str, page: int | None = None) -> str:
    """把各种形态的 B 站链接统一成带分P的规范形式。"""
    url = url.strip()
    m = _BV_RE.search(url)
    if not m:
        return url
    bvid = m.group(1)
    pm = re.search(r"[?&]p=(\d+)", url)
    p = page or (int(pm.group(1)) if pm else 1)
    return f"https://www.bilibili.com/video/{bvid}?p={p}"


def resolve_source(
    raw: str,
    page: int | None = None,
    download_cfg: dict | None = None,
    *,
    redirect_resolver: Callable[[str, str | None], str] | None = None,
) -> SourceSpec:
    """将用户输入（本地路径、分享文案或网络链接）解析为统一 SourceSpec。"""
    cleaned = _strip_matching_quotes(raw or "")
    if not cleaned:
        raise ValueError("输入内容为空，请粘贴视频链接或选择本地音视频文件。")

    candidate_path = Path(cleaned)
    try:
        is_file = candidate_path.is_file()
    except OSError:
        is_file = False
    if is_file:
        return SourceSpec(kind="local", raw=raw, local_path=candidate_path.resolve())
    if _looks_like_local_path(cleaned):
        raise FileNotFoundError(f"找不到本地文件：{cleaned}")

    url = extract_url(cleaned) or cleaned
    host = _host_of(url)
    resolver = redirect_resolver or _expand_redirect

    if _host_matches(host, ("v.douyin.com", "b23.tv")):
        proxy = resolve_proxy(url, download_cfg)
        url = resolver(url, proxy)
        host = _host_of(url)

    douyin = _normalize_douyin_url(url)
    if douyin:
        proxy = resolve_proxy(douyin, download_cfg)
        safe = validate_public_http_url(douyin, label="视频链接", check_dns=not bool(proxy))
        return SourceSpec(kind="url", raw=raw, url=safe, is_bilibili=False)

    if _BV_RE.search(url) or _host_matches(host, ("bilibili.com", "b23.tv")):
        normalized = normalize_url(url, page)
        proxy = resolve_proxy(normalized, download_cfg)
        safe = validate_public_http_url(normalized, label="视频链接", check_dns=not bool(proxy))
        return SourceSpec(kind="url", raw=raw, url=safe, is_bilibili=True)

    proxy = resolve_proxy(url, download_cfg)
    safe = validate_public_http_url(url, label="视频链接", check_dns=not bool(proxy))
    return SourceSpec(kind="url", raw=raw, url=safe, is_bilibili=False)


def _prepare_cookie_file(cookie_files: list[str]) -> str:
    """校验一个或多个 Netscape cookies.txt，若多个则自动合并为临时文件供 yt-dlp 使用。"""
    cleaned = [str(p).strip() for p in cookie_files if str(p).strip()]
    if not cleaned:
        raise FileNotFoundError(
            "找不到配置的 cookies.txt 文件：（未填写）。请在「设置 → 下载与网络」中选择文件。"
        )
    missing = [p for p in cleaned if not Path(p).is_file()]
    if missing:
        raise FileNotFoundError(
            f"找不到配置的 cookies.txt 文件：{missing[0]}。"
            "请在「设置 → 下载与网络」中重新选择文件。"
        )
    if len(cleaned) == 1:
        return cleaned[0]

    lines = ["# Netscape HTTP Cookie File", "# Merged by BiliSub"]
    seen_rows: set[str] = set()
    for path_str in cleaned:
        raw_text = Path(path_str).read_text(encoding="utf-8", errors="replace")
        for raw_line in raw_text.splitlines():
            line = raw_line.strip("\r\n")
            stripped = line.strip()
            if not stripped:
                continue
            if stripped.startswith("#") and not stripped.startswith("#HttpOnly_"):
                continue
            if line not in seen_rows:
                seen_rows.add(line)
                lines.append(line)

    cleanup_stale_temp_cookie_files()
    fd, tmp_name = tempfile.mkstemp(
        prefix=f"bilisub_merged_cookies_{os.getpid()}_",
        suffix=".txt",
    )
    merged = Path(tmp_name)
    try:
        try:
            os.chmod(merged, 0o600)
        except OSError:
            pass
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as fh:
            fh.write("\n".join(lines) + "\n")
    except Exception:
        try:
            merged.unlink(missing_ok=True)
        except OSError:
            pass
        raise
    _register_temp_cookie_file(merged)
    return str(merged)


_TEMP_COOKIE_FILES: set[Path] = set()
_TEMP_COOKIE_LOCK = threading.Lock()


def _is_pid_alive(target_pid: int) -> bool:
    if target_pid <= 0:
        return False
    if target_pid == os.getpid():
        return True
    if os.name == "nt":
        PROCESS_QUERY_LIMITED_INFORMATION = 0x1000
        STILL_ACTIVE = 259
        kernel32 = ctypes.windll.kernel32
        handle = kernel32.OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, int(target_pid))
        if not handle:
            return False
        try:
            exit_code = ctypes.c_ulong(0)
            if not kernel32.GetExitCodeProcess(handle, ctypes.byref(exit_code)):
                return False
            return exit_code.value == STILL_ACTIVE
        finally:
            kernel32.CloseHandle(handle)
    try:
        os.kill(target_pid, 0)
        return True
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    except OSError:
        return False


def cleanup_stale_temp_cookie_files(
    temp_dir: Path | None = None,
    *,
    max_age_seconds: float = 3600.0,
) -> int:
    """清理被 taskkill /F 强杀等异常退出后遗留在临时目录的明文合并 Cookie 文件。"""
    base = temp_dir or Path(tempfile.gettempdir())
    if not base.exists():
        return 0
    now = time.time()
    removed = 0
    with _TEMP_COOKIE_LOCK:
        active = {p.resolve() for p in _TEMP_COOKIE_FILES}
    try:
        entries = list(base.glob("bilisub_merged_cookies_*.txt"))
    except OSError:
        return 0
    for path in entries:
        try:
            if path.resolve() in active:
                continue
        except OSError:
            pass
        should_remove = False
        match = _MERGED_COOKIE_PID_RE.match(path.name)
        if match:
            owner_pid = int(match.group(1))
            if owner_pid != os.getpid() and not _is_pid_alive(owner_pid):
                should_remove = True
        else:
            try:
                if now - path.stat().st_mtime >= max_age_seconds:
                    should_remove = True
            except OSError:
                continue
        if should_remove:
            try:
                path.unlink(missing_ok=True)
                removed += 1
            except OSError:
                pass
    return removed


def _register_temp_cookie_file(path: Path) -> None:
    with _TEMP_COOKIE_LOCK:
        _TEMP_COOKIE_FILES.add(path)


def cleanup_ydl_opts(opts: dict | None) -> None:
    """清理 build_ydl_opts 生成的临时合并 Cookie 文件，不影响用户原始 cookies.txt。"""
    if not isinstance(opts, dict):
        return
    raw = opts.get("cookiefile")
    if not raw:
        return
    path = Path(str(raw))
    with _TEMP_COOKIE_LOCK:
        if path not in _TEMP_COOKIE_FILES:
            return
        _TEMP_COOKIE_FILES.discard(path)
    try:
        path.unlink(missing_ok=True)
    except OSError:
        pass


def _cleanup_all_temp_cookie_files() -> None:
    with _TEMP_COOKIE_LOCK:
        paths = list(_TEMP_COOKIE_FILES)
        _TEMP_COOKIE_FILES.clear()
    for path in paths:
        try:
            path.unlink(missing_ok=True)
        except OSError:
            pass


atexit.register(_cleanup_all_temp_cookie_files)


def build_ydl_opts(
    url: str,
    download_cfg: dict | None,
    *,
    for_download: bool = False,
    out_dir: Path | None = None,
) -> dict:
    """构造 probe 与 download_audio 共用的 yt-dlp 选项。"""
    cfg = load_download_config({"download": download_cfg}) if download_cfg and "download" not in download_cfg else load_download_config(download_cfg)

    opts: dict = {
        "quiet": True,
        "no_warnings": True,
        "noplaylist": True,
        "retries": 3,
        "socket_timeout": 30,
        "logger": _SanitizingYdlLogger(),
    }
    if for_download:
        if out_dir is None:
            raise ValueError("下载模式下必须指定 out_dir")
        opts["format"] = "bestaudio[ext=m4a]/bestaudio/best"
        opts["outtmpl"] = str(out_dir / "audio.%(ext)s")
        opts["noprogress"] = True
        opts["concurrent_fragment_downloads"] = 4
    else:
        opts["skip_download"] = True

    proxy = resolve_proxy(url, cfg)
    if proxy is not None:
        opts["proxy"] = proxy

    cookie_mode = cfg["cookie_mode"]
    if cookie_mode == "browser" and cfg["cookie_browser"]:
        opts["cookiesfrombrowser"] = (cfg["cookie_browser"],)
    elif cookie_mode == "file":
        opts["cookiefile"] = _prepare_cookie_file(cfg.get("cookie_files") or [])

    ffmpeg_bin = shutil.which("ffmpeg")
    if ffmpeg_bin:
        opts["ffmpeg_location"] = str(Path(ffmpeg_bin).parent)

    js_runtimes: dict[str, dict[str, str]] = {}
    for rt in ("deno", "node", "bun", "quickjs"):
        rt_bin = shutil.which(rt)
        if rt_bin:
            js_runtimes[rt] = {"path": rt_bin}
    if js_runtimes:
        opts["js_runtimes"] = js_runtimes
        opts["remote_components"] = {"ejs:github"}

    return opts


def sanitize_sensitive_text(text: str) -> str:
    """隐藏代理凭据、Bearer Token、API Key 与敏感 URL 参数，防止泄露到日志或错误提示。"""
    cleaned = _SENSITIVE_PROXY_RE.sub(r"\1***@", str(text or ""))
    cleaned = _SENSITIVE_BEARER_RE.sub(r"\1***", cleaned)
    cleaned = _SENSITIVE_API_KEY_RE.sub("sk-***", cleaned)
    cleaned = _SENSITIVE_QUERY_SECRET_RE.sub(r"\1***", cleaned)
    return cleaned


_ALREADY_FRIENDLY_PREFIXES = (
    "找不到本地文件：",
    "找不到配置的 cookies.txt",
    "该文件不包含音轨",
    "媒体文件不包含音轨",
    "无法读取媒体文件信息",
    "需要 ffmpeg 提取视频音轨",
    "ffmpeg 提取音轨失败",
    "输入内容为空",
)


def format_fetch_error(exc: Exception) -> str:
    """将底层 yt-dlp / 网络 / 媒体异常翻译为清晰的中文排错提示。"""
    raw = " ".join(sanitize_sensitive_text(str(exc)).split()).strip()
    if any(raw.startswith(prefix) for prefix in _ALREADY_FRIENDLY_PREFIXES):
        return raw
    low = raw.lower()

    if any(
        k in low
        for k in (
            "could not find",
            "cookies database",
        )
    ) and "cookie" in low and "could not copy" not in low:
        return (
            "本机未找到该浏览器的 Cookie 数据（可能未安装或从未打开过该浏览器）。"
            "请在「设置 → 下载与网络」中改用已安装的浏览器，或导入浏览器插件导出的 cookies.txt 文件。"
        )

    if any(
        k in low
        for k in (
            "dpapi",
            "app-bound",
            "could not copy chrome cookie",
            "could not copy edge cookie",
            "could not copy brave cookie",
            "failed to decrypt",
        )
    ):
        return (
            "无法直接读取该浏览器的 Cookie（Windows 新版 Chrome/Edge 启用了加密保护）。"
            "请在「设置 → 下载与网络」中改用 Firefox，或导入浏览器插件导出的 cookies.txt 文件。"
            f"（原始信息：{raw[:180]}）"
        )

    if "[douyin]" in low and any(
        k in low
        for k in (
            "fresh cookies",
            "s_v_web_id",
            "403",
            "web detail json",
            "cookies are needed",
        )
    ):
        return (
            "抖音网页接口当前触发了反爬限制（HTTP 403），即使导入 Cookie 也可能无法直接提取。"
            "建议先在浏览器或手机端保存视频，再点输入框左下角「+」使用本地音视频导入。"
        )

    if any(
        k in low
        for k in (
            "fresh cookies",
            "s_v_web_id",
            "sign in to confirm",
            "not a bot",
            "login required",
            "cookies are needed",
            "use --cookies",
        )
    ):
        return (
            "该站点需要有效的浏览器 Cookie 才能解析（如抖音风控或 YouTube 登录校验）。"
            "请在「设置 → 下载与网络」中配置浏览器 Cookie 或导入 cookies.txt。"
            f"（原始信息：{raw[:180]}）"
        )

    if any(
        k in low
        for k in (
            "proxyerror",
            "unable to connect to proxy",
            "cannot connect to proxy",
            "connect to proxy",
            "proxy authentication",
            "sockshttp",
            "socksconnection",
            "unknown username or invalid password",
            "all offered authentication methods",
            "general socks server failure",
            "tunnel connection failed",
            "socks",
        )
    ):
        return (
            "代理连接失败，请检查「设置 → 下载与网络」中的代理地址是否正确、"
            "本地代理软件是否已启动。"
            f"（原始信息：{raw[:180]}）"
        )

    if any(
        k in low
        for k in (
            "timed out",
            "winerror 10060",
            "winerror 10061",
            "getaddrinfo failed",
            "connectionreseterror",
            "connection refused",
            "remotedisconnected",
        )
    ):
        return (
            "网络连接失败或超时。若访问海外站点（如 YouTube、BBC 等），"
            "请在「设置 → 下载与网络」中开启或配置代理。"
            f"（原始信息：{raw[:180]}）"
        )

    if any(k in low for k in ("drm protected", "is drm", "widevine", "playready")):
        return (
            "该视频受 DRM 版权加密保护，无法通过链接直接抓取，请通过本地音视频导入。"
        )

    if "requested format is not available" in low:
        if "[youtube]" in low:
            return (
                "未能获取到 YouTube 可用音轨（常见原因：导入的 YouTube cookies.txt 已被浏览器轮换失效，"
                "或当前代理节点被限流）。建议用浏览器无痕窗口登录 YouTube 导出新的 cookies.txt 并关闭无痕窗口，"
                "或切换代理节点后重试。"
            )
        return (
            "未找到可用的音视频流格式，可能受地区/登录限制或站点改版影响，请更新 Cookie 或稍后重试。"
        )

    if "unsupported url" in low:
        return (
            "暂不支持直接解析此网页链接。如果是嵌入视频的新闻页，"
            "可尝试复制视频原始链接，或下载后使用本地音视频导入。"
        )

    return raw or exc.__class__.__name__


def split_title(raw: str) -> tuple[str, str]:
    """yt-dlp 对多P视频返回 '主标题 p01 分P名'，拆成 (主标题, 分P名)。"""
    raw = (raw or "").strip()
    m = re.match(r"^(.*?)\s+p(\d{2})\s+(.*)$", raw)
    if m:
        return m.group(1).strip(), m.group(3).strip()
    return raw, ""


def core_title(s: str, limit: int = 30) -> str:
    """取标题里最核心的一段做目录名，避免被长副标题污染。"""
    s = re.split(r"[|｜]", s or "")[0].strip()
    for ch in "【】[]":
        s = s.replace(ch, "")
    s = s.strip(" ·-—_")
    if len(s) > limit:
        s = s[:limit].rstrip() + "…"
    return s or "untitled"


_WINDOWS_RESERVED_NAMES = {
    "CON",
    "PRN",
    "AUX",
    "NUL",
    *(f"COM{i}" for i in range(1, 10)),
    *(f"LPT{i}" for i in range(1, 10)),
}


def safe_name(s: str, limit: int = 80) -> str:
    s = re.sub(r'[\x00-\x1f\\/:*?"<>|]', "_", s or "")
    s = re.sub(r"\s+", " ", s).strip(" .")
    s = (s or "untitled")[:limit].rstrip(" .")
    if not s:
        s = "untitled"
    stem = s.split(".", 1)[0].upper()
    if stem in _WINDOWS_RESERVED_NAMES:
        s = f"_{s}"[:limit]
    return s


def _extractor_matches(key: str, prefixes: tuple[str, ...]) -> bool:
    if not key:
        return False
    base = key.split(":", 1)[0]
    return any(base == p or base.startswith(f"{p}_") or base.startswith(f"{p}video") or base.startswith(f"{p}article") or base.startswith(f"{p}talk") or base.startswith(f"{p}embed") or base.startswith(f"{p}podcast") or base.startswith(f"{p}playlist") or base.startswith(f"{p}series") or base.startswith(f"{p}user") for p in prefixes)


def _platform_label(extractor_key: str, url: str) -> str:
    key = (extractor_key or "").strip().lower()
    host = _host_of(url)
    for domains, key_prefixes, label in _PLATFORM_RULES:
        if _host_matches(host, domains) or _extractor_matches(key, key_prefixes):
            return label
    if host.startswith("www."):
        host = host[4:]
    return host or "网页视频"


def _probe_media_info(path: Path) -> tuple[float, bool, bool, str | None]:
    """单次 ffprobe 探测媒体时长、音/视频轨及首个音轨编码，避免重复启动子进程。"""
    ffprobe = shutil.which("ffprobe")
    if ffprobe:
        try:
            res = subprocess.run(
                [
                    ffprobe,
                    "-v",
                    "error",
                    "-show_entries",
                    "format=duration:stream=codec_type,codec_name",
                    "-of",
                    "json",
                    str(path),
                ],
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=30,
            )
            if res.returncode == 0 and res.stdout.strip():
                data = json.loads(res.stdout)
                fmt = data.get("format") or {}
                dur = float(fmt.get("duration") or 0.0)
                streams = data.get("streams") or []
                has_audio = False
                has_video = False
                audio_codec: str | None = None
                for s in streams:
                    ctype = str(s.get("codec_type") or "").lower()
                    if ctype == "audio":
                        has_audio = True
                        if audio_codec is None and s.get("codec_name"):
                            audio_codec = str(s["codec_name"]).strip().lower()
                    elif ctype == "video":
                        has_video = True
                return dur, has_audio, has_video, audio_codec
        except Exception:  # noqa: BLE001
            pass

    try:
        import av

        with av.open(str(path)) as container:
            dur = float(container.duration / 1_000_000) if container.duration else 0.0
            has_audio = len(container.streams.audio) > 0
            has_video = len(container.streams.video) > 0
            audio_codec = None
            if has_audio:
                codec = getattr(container.streams.audio[0].codec_context, "name", None)
                if codec:
                    audio_codec = str(codec).strip().lower()
            return dur, has_audio, has_video, audio_codec
    except Exception as e:  # noqa: BLE001
        raise RuntimeError(f"无法读取媒体文件信息（请确认文件未损坏）：{e}") from e


def _probe_media_streams(path: Path) -> tuple[float, bool, bool]:
    dur, has_audio, has_video, _ = _probe_media_info(path)
    return dur, has_audio, has_video


def _probe_audio_codec(path: Path) -> str | None:
    """探测媒体文件首个音轨的编码格式（如 aac / mp3 / opus），失败返回 None。"""
    try:
        _, _, _, audio_codec = _probe_media_info(path)
        return audio_codec
    except Exception:  # noqa: BLE001
        return None


def _extract_audio_with_ffmpeg(
    src: Path, dst: Path, *, audio_codec: str | None = None
) -> Path:
    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        raise RuntimeError(
            "需要 ffmpeg 提取视频音轨，但本机未找到 ffmpeg。请安装 ffmpeg 并加入 PATH。"
        )
    tmp_dst = dst.with_name(f"{dst.stem}.converting{dst.suffix}")
    codec = (
        audio_codec
        if audio_codec is not None
        else (_probe_audio_codec(src) if dst.suffix.lower() == ".m4a" else None)
    )
    try:
        # 若源视频音轨本身已是 AAC，直接无损流拷贝到 m4a（秒级完成且零二次压缩损耗），
        # 失败时再平滑回退到重新编码，兼容 ADTS/畸形时间戳等容器。
        if codec == "aac":
            copy_cmd = [
                ffmpeg,
                "-y",
                "-hide_banner",
                "-loglevel",
                "error",
                "-i",
                str(src),
                "-vn",
                "-map",
                "0:a:0",
                "-c:a",
                "copy",
                "-movflags",
                "+faststart",
                str(tmp_dst),
            ]
            copy_res = subprocess.run(
                copy_cmd,
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=300,
            )
            if copy_res.returncode == 0 and tmp_dst.is_file() and tmp_dst.stat().st_size > 0:
                tmp_dst.replace(dst)
                return dst
            if tmp_dst.exists():
                try:
                    tmp_dst.unlink()
                except OSError:
                    pass

        res = subprocess.run(
            [
                ffmpeg,
                "-y",
                "-hide_banner",
                "-loglevel",
                "error",
                "-i",
                str(src),
                "-vn",
                "-map",
                "0:a:0",
                "-c:a",
                "aac",
                "-b:a",
                "128k",
                "-movflags",
                "+faststart",
                str(tmp_dst),
            ],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=600,
        )
        if res.returncode != 0 or not tmp_dst.is_file():
            err = (res.stderr or "").strip()
            raise RuntimeError(f"ffmpeg 提取音轨失败：{err[:200] or '未知错误'}")
        tmp_dst.replace(dst)
        return dst
    finally:
        if tmp_dst.exists():
            try:
                tmp_dst.unlink()
            except OSError:
                pass


def trim_audio(
    audio_path: Path,
    out_dir: Path,
    start: float | None = None,
    end: float | None = None,
) -> tuple[Path, float]:
    """按秒裁剪音频到 out_dir/audio.*，返回裁剪后的路径与时长。"""
    src = Path(audio_path)
    out_dir = Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    if start is None and end is None:
        duration, _, _ = _probe_media_streams(src)
        return src, duration

    start_s = max(0.0, float(start or 0.0))
    end_s = float(end) if end is not None else None
    if end_s is not None and end_s <= start_s:
        raise ValueError("片段结束时间必须晚于开始时间。")

    source_duration, has_audio, _ = _probe_media_streams(src)
    if not has_audio:
        raise RuntimeError("媒体文件不包含音轨，无法用于听力精听。")
    if source_duration > 0:
        if start_s >= source_duration:
            raise ValueError(
                f"片段开始时间 {_format_clip_seconds(start_s)} 超出音频时长 "
                f"{_format_clip_seconds(source_duration)}。"
            )
        if end_s is not None and end_s > source_duration + 0.5:
            raise ValueError(
                f"片段结束时间 {_format_clip_seconds(end_s)} 超出音频时长 "
                f"{_format_clip_seconds(source_duration)}。"
            )
        end_s = min(end_s, source_duration) if end_s is not None else source_duration
        if start_s <= 0.05 and end_s >= source_duration - 0.05:
            return src, source_duration

    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        raise RuntimeError(
            "需要 ffmpeg 裁剪音频片段，但本机未找到 ffmpeg。请安装 ffmpeg 并加入 PATH。"
        )

    target = out_dir / "audio.m4a"
    if src.suffix.lower() == ".m4a":
        target = src
    tmp_dst = out_dir / "audio.trimming.m4a"
    cmd = [
        ffmpeg,
        "-y",
        "-hide_banner",
        "-loglevel",
        "error",
        "-ss",
        f"{start_s:.3f}",
        "-i",
        str(src),
    ]
    if end_s is not None:
        cmd.extend(["-t", f"{max(0.001, end_s - start_s):.3f}"])
    cmd.extend(
        [
            "-vn",
            "-c:a",
            "aac",
            "-b:a",
            "128k",
            "-movflags",
            "+faststart",
            str(tmp_dst),
        ]
    )
    try:
        res = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=600,
        )
        if res.returncode != 0 or not tmp_dst.is_file():
            err = (res.stderr or "").strip()
            raise RuntimeError(f"ffmpeg 裁剪音频失败：{err[:200] or '未知错误'}")
        tmp_dst.replace(target)
    finally:
        if tmp_dst.exists():
            try:
                tmp_dst.unlink()
            except OSError:
                pass

    for candidate in out_dir.glob("audio.*"):
        if candidate == target or not candidate.is_file():
            continue
        if any(marker in candidate.name.lower() for marker in _TEMP_AUDIO_MARKERS):
            continue
        try:
            candidate.unlink()
        except OSError:
            pass

    duration, has_audio, _ = _probe_media_streams(target)
    if not has_audio:
        raise RuntimeError("裁剪后的音频不包含音轨，无法用于听力精听。")
    return target, duration


def ensure_audio_file(media_path: Path, out_dir: Path) -> Path:
    """确保输出目录中保留的是轻量纯音频文件；若是视频容器或非 Web 音频则提取为 audio.m4a。"""
    media_path = Path(media_path)
    ext = media_path.suffix.lower()
    needs_extract = ext in VIDEO_CONTAINER_EXTS or ext not in AUDIO_DIRECT_EXTS
    probed_codec: str | None = None
    if not needs_extract:
        try:
            _, has_audio, has_video, probed_codec = _probe_media_info(media_path)
            if has_video:
                needs_extract = True
            elif not has_audio:
                raise RuntimeError("媒体文件不包含音轨，无法用于听力精听。")
        except RuntimeError:
            raise
        except Exception:  # noqa: BLE001
            pass

    if not needs_extract:
        return media_path

    target = Path(out_dir) / "audio.m4a"
    extracted = _extract_audio_with_ffmpeg(
        media_path, target, audio_codec=probed_codec
    )
    if media_path.resolve() != extracted.resolve() and media_path.exists():
        try:
            media_path.unlink()
        except OSError:
            pass
    return extracted


def probe(url: str, download_cfg: dict | None = None) -> dict:
    """不下载，只取标题、来源和时长。"""
    import yt_dlp

    proxy = resolve_proxy(url, download_cfg)
    url = validate_public_http_url(url, label="视频链接", check_dns=not bool(proxy))
    opts = build_ydl_opts(url, download_cfg, for_download=False)
    try:
        with yt_dlp.YoutubeDL(opts) as ydl:
            info = ydl.extract_info(url, download=False) or {}
    finally:
        cleanup_ydl_opts(opts)

    extractor_key = str(info.get("extractor_key") or info.get("extractor") or "")
    platform = _platform_label(extractor_key, url)
    is_bili = platform == "B站" or _host_matches(_host_of(url), ("bilibili.com", "b23.tv"))
    raw_title = str(info.get("title") or "").strip()
    if is_bili:
        main, part = split_title(raw_title)
    else:
        main, part = raw_title, ""

    return {
        "source_type": "bilibili" if is_bili else "web",
        "platform": platform,
        "channel": str(info.get("channel") or "").strip(),
        "uploader": str(info.get("uploader") or "").strip(),
        "url": url,
        "title": f"{main} - {part}" if part else main,
        "main": main,
        "part": part,
        "duration": float(info.get("duration") or 0.0),
        "id": str(info.get("id") or ""),
    }


def probe_local(file_path: Path, series: str | None = None) -> dict:
    """探测本地音频/视频文件的时长与音轨信息。"""
    path = Path(file_path).resolve()
    if not path.is_file():
        raise FileNotFoundError(f"找不到本地文件：{path}")
    duration, has_audio, has_video = _probe_media_streams(path)
    if not has_audio:
        raise RuntimeError("该文件不包含音轨，无法用于听力精听。")
    stat = path.stat()
    title = path.stem or path.name
    return {
        "source_type": "local",
        "series": (series or "").strip() or "本地导入",
        "title": title,
        "main": title,
        "part": "",
        "duration": duration,
        "has_video": has_video,
        "source_path": str(path),
        "source_size": stat.st_size,
        "source_mtime": stat.st_mtime,
    }


def _format_clip_seconds(value: float | None) -> str:
    if value is None:
        return "尾"
    total = max(0, int(float(value)))
    minutes, seconds = divmod(total, 60)
    return f"{minutes:02d}:{seconds:02d}"


def _clip_suffix(meta: dict) -> str:
    start = meta.get("clip_start")
    end = meta.get("clip_end")
    if start is None and end is None:
        return ""
    return f"（片段 {_format_clip_seconds(start)}-{_format_clip_seconds(end)}）"


def _leaf_with_clip(leaf: str, meta: dict, limit: int = 60) -> str:
    suffix = _clip_suffix(meta)
    if not suffix:
        return safe_name(leaf, limit)
    safe_suffix = safe_name(suffix, limit)
    base_limit = max(1, limit - len(safe_suffix))
    return f"{safe_name(leaf, base_limit)}{safe_suffix}"


def out_dir_for(meta: dict, output_root: Path) -> Path:
    """按来源决定 output/<系列>/<单集> 目录。"""
    source_type = meta.get("source_type")
    if source_type == "local":
        series = str(meta.get("series") or "本地导入").strip() or "本地导入"
        leaf = str(meta.get("title") or meta.get("main") or "untitled")
        return (
            Path(output_root)
            / safe_name(series, 40)
            / _leaf_with_clip(leaf, meta, 60)
        )

    if source_type == "podcast":
        series = str(meta.get("series") or "播客").strip() or "播客"
        leaf = str(meta.get("title") or meta.get("main") or "untitled")
        return (
            Path(output_root)
            / safe_name(series, 40)
            / _leaf_with_clip(leaf, meta, 60)
        )

    if source_type == "web":
        custom_series = str(meta.get("series") or "").strip()
        if custom_series:
            series = custom_series
        else:
            platform = str(meta.get("platform") or "网页视频").strip() or "网页视频"
            author = str(meta.get("channel") or meta.get("uploader") or "").strip()
            if (
                author
                and platform not in _NEWS_PLATFORMS
                and author.lower() != platform.lower()
            ):
                series = f"{platform} · {author}"
            else:
                series = platform
        leaf = core_title(str(meta.get("title") or meta.get("main") or ""), limit=50)
        return (
            Path(output_root)
            / safe_name(series, 40)
            / _leaf_with_clip(leaf, meta, 60)
        )

    # B 站及未标记 source_type 的旧调用：未显式指定 series 时保持完全一致的旧目录结构
    custom_series = str(meta.get("series") or "").strip()
    group = custom_series or core_title(meta.get("main", ""))
    leaf = meta.get("part") or meta.get("main") or group
    return (
        Path(output_root)
        / safe_name(group, 40)
        / _leaf_with_clip(leaf, meta, 60)
    )


_TEMP_AUDIO_MARKERS = (".part", ".ytdl", ".tmp", ".converting", ".trimming")
_READY_MEDIA_EXTS = AUDIO_DIRECT_EXTS | VIDEO_CONTAINER_EXTS


def _find_ready_audio(out_dir: Path) -> Path | None:
    """只返回已完整落盘的 audio.* 文件，忽略 .part / .ytdl / .converting 等残留文件。"""
    for candidate in sorted(Path(out_dir).glob("audio.*")):
        if not candidate.is_file():
            continue
        lower_name = candidate.name.lower()
        if any(marker in lower_name for marker in _TEMP_AUDIO_MARKERS):
            continue
        if candidate.suffix.lower() not in _READY_MEDIA_EXTS:
            continue
        return candidate
    return None


def _cleanup_stale_audio_temps(out_dir: Path) -> None:
    for candidate in Path(out_dir).glob("audio.*"):
        lower_name = candidate.name.lower()
        if any(marker in lower_name for marker in _TEMP_AUDIO_MARKERS):
            try:
                candidate.unlink()
            except OSError:
                pass


def _clip_bounds(meta: dict) -> tuple[float | None, float | None]:
    start = meta.get("clip_start")
    end = meta.get("clip_end")
    if start is None and end is None:
        return None, None
    return (
        float(start) if start is not None else 0.0,
        float(end) if end is not None else None,
    )


def _meta_matches_source(existing: dict, meta: dict) -> bool:
    if not existing:
        return False
    if _clip_bounds(existing) != _clip_bounds(meta):
        return False
    src_type = meta.get("source_type")
    if src_type == "local":
        return (
            existing.get("source_type") == "local"
            and bool(existing.get("source_path"))
            and existing.get("source_path") == meta.get("source_path")
            and existing.get("source_size") == meta.get("source_size")
            and existing.get("source_mtime") == meta.get("source_mtime")
        )
    if src_type == "podcast":
        guid = str(meta.get("guid") or "").strip()
        existing_guid = str(existing.get("guid") or "").strip()
        if guid and existing_guid and guid == existing_guid:
            return True
        url = str(meta.get("url") or "").strip()
        existing_url = str(existing.get("url") or "").strip()
        return bool(url and existing_url and url == existing_url)
    url = meta.get("url")
    existing_url = existing.get("url")
    if url and existing_url:
        return str(existing_url) == str(url)
    return False


def resolve_output_dir(meta: dict, output_root: Path) -> Path:
    """生成输出目录；若目标目录非空且不属于同一来源，则追加序号避免覆盖。"""
    base = out_dir_for(meta, output_root)
    candidate = base
    idx = 2
    while candidate.exists():
        if not any(candidate.iterdir()):
            return candidate
        existing = _read_meta(candidate)
        if _meta_matches_source(existing, meta):
            return candidate
        candidate = base.with_name(f"{base.name} ({idx})")
        idx += 1
    return candidate


def _attach_pending_clip_meta(record: dict, source_meta: dict | None) -> dict:
    """在音频下载/复制阶段保留目标剪辑区间并标记尚未裁剪，防止失败重试生成重复 (2) 目录。"""
    if not isinstance(source_meta, dict):
        return record
    clip_start, clip_end = _clip_bounds(source_meta)
    if clip_start is None and clip_end is None:
        return record
    record["clip_start"] = clip_start
    record["clip_end"] = clip_end
    record["clip_trimmed"] = False
    return record


def _atomic_copy_audio(src: Path, dst: Path) -> Path:
    """将本地音频原子复制到目标路径，避免中途中断留下残缺 audio.* 污染缓存。"""
    part = dst.with_name(f"{dst.name}.part")
    try:
        with src.open("rb") as in_fh, part.open("wb") as out_fh:
            shutil.copyfileobj(in_fh, out_fh, length=1024 * 1024)
            out_fh.flush()
            os.fsync(out_fh.fileno())
        try:
            shutil.copystat(src, part)
        except OSError:
            pass
        os.replace(part, dst)
        return dst
    except Exception:
        try:
            part.unlink(missing_ok=True)
        except OSError:
            pass
        raise


def prepare_local_audio(
    file_path: Path, out_dir: Path, meta: dict
) -> tuple[Path, str, float]:
    """将本地音视频准备为 out_dir/audio.*，纯音频原子复制，视频提取为 audio.m4a。"""
    src = Path(file_path).resolve()
    out_dir = Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    ready = _find_ready_audio(out_dir)
    if ready is not None and _meta_matches_source(_read_meta(out_dir), meta):
        cached = _read_meta(out_dir)
        return (
            ready,
            str(cached.get("title") or meta.get("title") or out_dir.name),
            float(cached.get("duration") or meta.get("duration") or 0.0),
        )

    _cleanup_stale_audio_temps(out_dir)
    ext = src.suffix.lower()
    has_video = bool(meta.get("has_video"))
    if ext in AUDIO_DIRECT_EXTS and not has_video:
        dst = out_dir / f"audio{ext}"
        audio_path = _atomic_copy_audio(src, dst)
    else:
        audio_path = _extract_audio_with_ffmpeg(src, out_dir / "audio.m4a")

    title = str(meta.get("title") or src.stem or out_dir.name)
    duration = float(meta.get("duration") or 0.0)
    _write_meta(
        out_dir,
        _attach_pending_clip_meta(
            {
                "source_type": "local",
                "source_path": str(src),
                "source_size": meta.get("source_size", src.stat().st_size),
                "source_mtime": meta.get("source_mtime", src.stat().st_mtime),
                "title": title,
                "duration": duration,
            },
            meta,
        ),
    )
    return audio_path, title, duration


def download_audio(
    url: str,
    out_dir: Path,
    cookies_browser: str = "",
    download_cfg: dict | None = None,
    expected_meta: dict | None = None,
) -> tuple[Path, str, float]:
    """下载音轨到 out_dir/audio.*，返回 (音频路径, 标题, 时长秒)。已存在则跳过。"""
    out_dir = Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    ready = _find_ready_audio(out_dir)
    existing_meta = _read_meta(out_dir)
    cache_ok = False
    if ready is not None and existing_meta:
        if expected_meta is not None:
            cache_ok = _meta_matches_source(existing_meta, expected_meta)
        else:
            existing_url = existing_meta.get("url")
            cache_ok = not existing_url or str(existing_url) == str(url)
    if cache_ok and ready is not None:
        audio = ensure_audio_file(ready, out_dir)
        return (
            audio,
            str(existing_meta.get("title") or out_dir.name),
            float(existing_meta.get("duration") or 0.0),
        )

    _cleanup_stale_audio_temps(out_dir)
    import yt_dlp

    effective_cfg = download_cfg
    if effective_cfg is None and cookies_browser:
        effective_cfg = load_download_config({"cookies_from_browser": cookies_browser})

    proxy = resolve_proxy(url, effective_cfg)
    url = validate_public_http_url(url, label="视频链接", check_dns=not bool(proxy))
    opts = build_ydl_opts(url, effective_cfg, for_download=True, out_dir=out_dir)
    try:
        with yt_dlp.YoutubeDL(opts) as ydl:
            info = ydl.extract_info(url, download=True) or {}
    finally:
        cleanup_ydl_opts(opts)

    downloaded = _find_ready_audio(out_dir)
    if downloaded is None:
        raise RuntimeError("音频下载失败：目录下没有生成有效的 audio.* 文件")

    audio = ensure_audio_file(downloaded, out_dir)

    extractor_key = str(info.get("extractor_key") or info.get("extractor") or "")
    platform = _platform_label(extractor_key, url)
    is_bili = platform == "B站" or _host_matches(_host_of(url), ("bilibili.com", "b23.tv"))
    raw_title = str(info.get("title") or out_dir.name).strip()
    if is_bili:
        main, part = split_title(raw_title)
        title = f"{main} - {part}" if part else main
    else:
        title = raw_title
    duration = float(info.get("duration") or 0.0)

    _write_meta(
        out_dir,
        _attach_pending_clip_meta(
            {
                "source_type": "bilibili" if is_bili else "web",
                "platform": platform,
                "title": title,
                "duration": duration,
                "url": url,
            },
            expected_meta,
        ),
    )
    return audio, title, duration


def _meta_path(out_dir: Path) -> Path:
    return out_dir / "meta.json"


def _write_meta(out_dir: Path, data: dict) -> None:
    atomic_write_json(_meta_path(out_dir), data, indent=2)


def _read_meta(out_dir: Path) -> dict:
    p = _meta_path(out_dir)
    if not p.exists():
        return {}
    try:
        return json.loads(p.read_text(encoding="utf-8"))
    except Exception:
        return {}


_RSS_URL_HINT_RE = re.compile(
    r"(\.rss($|\?)|\.xml($|\?)|/rss(/|\?|$)|/feed(/|\?|$)|/podcast(/|\?|\.php|$)|^https?://(?:feeds?|rss)\.)",
    re.IGNORECASE,
)


def _looks_like_podcast_feed_url(url: str) -> bool:
    if not url:
        return False
    low = url.lower()
    if "podcasts.apple.com/" in low:
        return True
    host = _host_of(url)
    if _host_matches(host, ("bilibili.com", "b23.tv", "youtube.com", "youtu.be", "douyin.com", "iesdouyin.com")):
        return False
    return bool(_RSS_URL_HINT_RE.search(url))


def list_episodes(
    raw: str,
    download_cfg: dict | None = None,
    *,
    redirect_resolver: Callable[[str, str | None], str] | None = None,
    http_get: Callable | None = None,
    ydl_factory: Callable[[dict], object] | None = None,
) -> dict:
    """正式生成前探测多集列表；单集/本地文件快速返回 1 条（不触发额外弹窗）。"""
    from core import podcast

    cleaned = _strip_matching_quotes(raw or "")
    if not cleaned:
        raise ValueError("输入内容为空，请粘贴视频链接或选择本地音视频文件。")

    candidate_path = Path(cleaned)
    try:
        is_file = candidate_path.is_file()
    except OSError:
        is_file = False
    if is_file:
        resolved = candidate_path.resolve()
        return {
            "ok": True,
            "kind": "local",
            "title": resolved.stem or resolved.name,
            "default_index": 1,
            "episodes": [
                {
                    "index": 1,
                    "title": resolved.stem or resolved.name,
                    "duration_seconds": 0.0,
                    "url": str(resolved),
                    "page": None,
                    "audio_url": "",
                    "series": "本地导入",
                    "guid": "",
                    "feed_url": "",
                    "is_direct_audio": False,
                }
            ],
        }
    if _looks_like_local_path(cleaned):
        raise FileNotFoundError(f"找不到本地文件：{cleaned}")

    url = extract_url(cleaned) or cleaned

    if podcast.is_direct_audio_url(url):
        single = podcast._single_audio_feed(url)
        ep = single["episodes"][0]
        return {
            "ok": True,
            "kind": "direct_audio",
            "title": single["title"],
            "default_index": 1,
            "episodes": [
                {
                    "index": 1,
                    "title": ep["title"],
                    "duration_seconds": float(ep.get("duration_seconds") or 0.0),
                    "url": ep["audio_url"],
                    "page": None,
                    "audio_url": ep["audio_url"],
                    "series": single["title"],
                    "guid": ep["guid"],
                    "feed_url": "",
                    "is_direct_audio": True,
                }
            ],
        }

    if _looks_like_podcast_feed_url(url):
        feed = podcast.resolve_podcast_input(
            url, download_cfg=download_cfg, http_get=http_get
        )
        show_title = str(feed.get("title") or "播客").strip() or "播客"
        feed_url = str(feed.get("feed_url") or "").strip()
        items = []
        for idx, ep in enumerate(feed.get("episodes") or [], start=1):
            items.append(
                {
                    "index": idx,
                    "title": str(ep.get("title") or f"第 {idx} 集"),
                    "duration_seconds": float(ep.get("duration_seconds") or 0.0),
                    "url": str(ep.get("audio_url") or ""),
                    "page": None,
                    "audio_url": str(ep.get("audio_url") or ""),
                    "series": show_title,
                    "guid": str(ep.get("guid") or ""),
                    "feed_url": feed_url,
                    "is_direct_audio": True,
                }
            )
        return {
            "ok": True,
            "kind": feed.get("kind") or "podcast",
            "title": show_title,
            "default_index": 1,
            "episodes": items,
        }

    host = _host_of(url)
    resolver = redirect_resolver or _expand_redirect
    if _host_matches(host, ("b23.tv",)):
        proxy = resolve_proxy(url, download_cfg)
        url = resolver(url, proxy)
        host = _host_of(url)

    bv_match = _BV_RE.search(url)
    if bv_match or _host_matches(host, ("bilibili.com",)):
        bvid = bv_match.group(1) if bv_match else ""
        if bvid:
            pm = re.search(r"[?&]p=(\d+)", url)
            default_page = int(pm.group(1)) if pm else 1
            api_url = f"https://api.bilibili.com/x/player/pagelist?bvid={bvid}"
            getter = http_get or podcast._http_get
            with getter(
                api_url, download_cfg=download_cfg, timeout=15, stream=False
            ) as resp:
                try:
                    payload = json.loads(resp.content.decode("utf-8", errors="replace"))
                except json.JSONDecodeError as e:
                    raise ValueError("B 站分集接口返回格式异常，请稍后重试或检查网络。") from e
            pages = payload.get("data") if isinstance(payload, dict) else None
            if isinstance(pages, list) and pages:
                episodes = []
                for idx, entry in enumerate(pages, start=1):
                    p_num = int(entry.get("page") or idx)
                    p_title = str(entry.get("part") or f"第 {p_num} 集").strip()
                    p_dur = float(entry.get("duration") or 0.0)
                    episodes.append(
                        {
                            "index": p_num,
                            "title": p_title,
                            "duration_seconds": p_dur,
                            "url": f"https://www.bilibili.com/video/{bvid}?p={p_num}",
                            "page": p_num,
                            "audio_url": "",
                            "series": "",
                            "guid": "",
                            "feed_url": "",
                            "is_direct_audio": False,
                        }
                    )
                clamped_default = (
                    default_page
                    if 1 <= default_page <= len(episodes)
                    else 1
                )
                return {
                    "ok": True,
                    "kind": "bilibili",
                    "title": f"B站视频 {bvid}",
                    "default_index": clamped_default,
                    "episodes": episodes,
                }

    # 仅在明显带播放列表参数（list=）时做 flat 探测，避免给普通单视频增加耗时。
    parsed_qs = urllib.parse.parse_qs(urllib.parse.urlparse(url).query)
    if "list" in parsed_qs:
        import yt_dlp

        proxy = resolve_proxy(url, download_cfg)
        url = validate_public_http_url(url, label="播放列表链接", check_dns=not bool(proxy))
        opts = build_ydl_opts(url, download_cfg, for_download=False)
        opts["extract_flat"] = "in_playlist"
        opts["noplaylist"] = False
        factory = ydl_factory or yt_dlp.YoutubeDL
        try:
            with factory(opts) as ydl:  # type: ignore[operator]
                info = ydl.extract_info(url, download=False) or {}
        finally:
            cleanup_ydl_opts(opts)
        entries = info.get("entries") if isinstance(info, dict) else None
        if isinstance(entries, list) and len(entries) > 1:
            episodes = []
            for idx, item in enumerate(entries, start=1):
                if not isinstance(item, dict):
                    continue
                entry_url = str(item.get("webpage_url") or item.get("url") or "").strip()
                if entry_url and not entry_url.startswith(("http://", "https://")):
                    lower_host = (host or "").lower()
                    if (
                        "youtube" in lower_host
                        or lower_host == "youtu.be"
                        or lower_host.endswith(".youtu.be")
                    ) and "/" not in entry_url:
                        entry_url = f"https://www.youtube.com/watch?v={entry_url}"
                    else:
                        entry_url = urllib.parse.urljoin(url, entry_url)
                if not entry_url:
                    continue
                episodes.append(
                    {
                        "index": len(episodes) + 1,
                        "title": str(item.get("title") or f"第 {idx} 集").strip(),
                        "duration_seconds": float(item.get("duration") or 0.0),
                        "url": entry_url,
                        "page": None,
                        "audio_url": "",
                        "series": "",
                        "guid": "",
                        "feed_url": "",
                        "is_direct_audio": False,
                    }
                )
            if len(episodes) > 1:
                return {
                    "ok": True,
                    "kind": "playlist",
                    "title": str(info.get("title") or "播放列表").strip(),
                    "default_index": 1,
                    "episodes": episodes,
                }

    return {
        "ok": True,
        "kind": "single",
        "title": "",
        "default_index": 1,
        "episodes": [
            {
                "index": 1,
                "title": "",
                "duration_seconds": 0.0,
                "url": url,
                "page": None,
                "audio_url": "",
                "series": "",
                "guid": "",
                "feed_url": "",
                "is_direct_audio": False,
            }
        ],
    }
