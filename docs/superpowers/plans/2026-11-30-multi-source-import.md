# 听力精听多来源导入与网络设置 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Upgrade "听力精听" across `D:\BiliSub` (Python) and `D:\English-learn\app` (Flutter) to import mainstream media/news links (Douyin, YouTube, Bilibili, BBC/CNN/etc., including pasted share text and short links), configure proxy + CN-direct bypass + browser/`cookies.txt` cookies in Settings, and directly import local audio/video files.

**Architecture:** `D:\BiliSub\core\fetch.py` gains unified source resolution (`resolve_source`), shared `yt-dlp` network/cookie option building (`build_ydl_opts` used by both `probe` and `download_audio`), local media probing/audio extraction via `ffprobe`/`ffmpeg`, cross-platform series/episode naming with collision safety, and Chinese error translation with credential redaction. `D:\English-learn\app` adds a `DownloadSettingsStore` reading/writing `download` (plus syncing legacy `cookies_from_browser`) in `D:\BiliSub\config.json`, wires the Composer `+` local picker and conditional Bilibili page field, updates `PipelineService` error precedence, and adds a「下载与网络」card in `SettingsView`.

**Tech Stack:** Python 3.13 (`D:\BiliSub\.venv`), `yt-dlp 2026.10.26`, `ffmpeg`/`ffprobe`, `unittest`; Flutter 3 / Dart (`material_ui`, `provider`, `file_selector`, `path`, `flutter_test`).

**Spec:** [2026-11-30-multi-source-import-design.md](file:///d:/English-learn/app/docs/superpowers/specs/2026-11-30-multi-source-import-design.md)

## Global Constraints

- Do not add new third-party dependencies to `D:\English-learn\app\pubspec.yaml` or `D:\BiliSub\.venv`; Python tests use stdlib `unittest`.
- Keep backward compatibility with existing `D:\BiliSub\output` folders, `D:\BiliSub\config.json` keys (`ai_models`, `whisper`, `deepseek`, `paths`, `cookies_from_browser`), and CLI `python main.py <url> [-p PAGE] [--skip-translate] [--phone] [--no-open] [--model MODEL]`.
- Keep stdout `[1/5]` .. `[5/5]` step log prefixes unchanged so Flutter progress tracking continues working.
- Never write raw video containers (`.mp4`, `.mkv`, `.mov`, `.webm`, `.avi`, `.flv`, `.m4v`, `.ts`) into `output/` as final `audio.*` or embed videos into `手机版.html`; always extract audio to `audio.m4a` via `ffmpeg`.
- Never route local files through `yt-dlp` or network proxy.
- Never expose proxy credentials (`user:pass`) or cookie contents in logs, error text, or UI view models.
- All `D:\BiliSub\config.json` writes must read the full JSON map, update only owned keys, and write atomically.

## Review Focus

1. **Windows 路径带双引号与中文/空格**：粘贴 `"D:\英语 材料\clip 01.mp4"` 时必须剥离成对引号并识别为本地文件，不得误判为网络链接（Task 1 & Task 4 测试覆盖）。
2. **抖音/B 站分享口令混杂中文标点**：如 `4.82 复制打开抖音... https://v.douyin.com/iRNBho6u/，打开查看`，抽链必须剔除尾部中文标点且正确展开重定向并改写为 `https://www.douyin.com/video/<id>`（Task 1 测试覆盖）。
3. **带密码代理在保存与报错时的凭据保护**：保存 `http://alice:secret@127.0.0.1:7890` 后，界面只回显 `http://127.0.0.1:7890` + `hasProxyAuth=true`；仅切换开关再保存不得清空原密码；Python 日志与报错必须把 `alice:secret` 脱敏为 `***`（Task 1 & Task 3 测试覆盖）。
4. **抖音/新闻站下载出含视频流的 `.mp4`**：无独立纯音轨的站点下载出 MP4 视频时，后端必须用 `ffmpeg` 提取为 `audio.m4a` 并删除临时视频文件（Task 2 测试覆盖）。
5. **同名不同内容的本地文件或网络视频防覆盖**：两次导入不同路径但同名为 `news.mp4` 的文件、或不同 URL 但同标题的视频时，必须追加 ` (2)` 后缀而不是覆盖或误复用旧缓存（Task 2 测试覆盖）。

## File Structure

- **Backend (`D:\BiliSub`)**:
  - Modify: `core/fetch.py` — source resolution, URL extraction/normalization, proxy/cookie `yt-dlp` options, audio extraction helper, local probe/prepare, cross-platform `out_dir_for` / `resolve_output_dir`, error translation & credential redaction.
  - Modify: `main.py` — load `download` config, dispatch local vs URL in `run_pipeline`, add `--series`, print translated `[失败]` message via `format_fetch_error`.
  - Create: `tests/__init__.py`, `tests/test_fetch.py`, `tests/test_local_and_pipeline.py`.
- **Frontend (`D:\English-learn\app`)**:
  - Modify: `lib/models.dart` — `ProxyMode`, `CookieMode`, `DownloadSettings`.
  - Create: `lib/services/download_settings_store.dart` — `DownloadSettingsStore` & `BiliSubDownloadSettingsStore`.
  - Modify: `lib/services/pipeline_service.dart` — prefer stdout `[失败] ` over raw stderr on failure.
  - Modify: `lib/state/app_state.dart` — inject `DownloadSettingsStore`, load/save `downloadSettings`, `openNetworkSettings()`, `startTask` with `isLocal`, `taskIsLocal`.
  - Modify: `lib/widgets/composer.dart` — real local file picker state pill, local path paste detection, conditional Bilibili `_PageField`, updated copy.
  - Modify: `lib/screens/home_view.dart` — updated multi-source copy.
  - Modify: `lib/widgets/dialogs.dart` — updated help dialog copy.
  - Modify: `lib/widgets/task_panel.dart` — `提取` step label + `本地文件` badge when `taskIsLocal`, `配置代理 / Cookie` failure action button.
  - Modify: `lib/screens/settings_view.dart` — `下载与网络` `SettingsCard` in `基础设置`.
  - Create: `test/download_settings_store_test.dart`, `test/pipeline_service_test.dart`, `test/composer_test.dart`, `test/settings_view_test.dart`.
  - Modify: `test/shell_test.dart` — update outdated placeholder tooltip expectation (`选择本地文件（即将支持）` -> `导入本地音视频`).

---

### Task 1: Backend Source Resolution, Proxy/Cookie Options & Error Translation

**Files:**
- Modify: `D:\BiliSub\core\fetch.py`
- Create: `D:\BiliSub\tests\__init__.py`
- Create: `D:\BiliSub\tests\test_fetch.py`

**Interfaces:**
- Consumes: `config.json` dict (`download` and legacy `cookies_from_browser`)
- Produces in `core.fetch`:
  - `CN_DIRECT_DOMAINS: tuple[str, ...]`
  - `load_download_config(cfg: dict) -> dict` (keys: `proxy_mode`, `proxy_url`, `bypass_cn_direct`, `cookie_mode`, `cookie_browser`, `cookie_file`)
  - `SourceSpec` dataclass (`kind: Literal["url", "local"]`, `raw: str`, `url: str = ""`, `local_path: Path | None = None`, `is_bilibili: bool = False`)
  - `extract_url(text: str) -> str | None`
  - `is_cn_direct_host(url: str) -> bool`
  - `resolve_proxy(url: str, download_cfg: dict) -> str | None`
  - `resolve_source(raw: str, page: int | None = None, download_cfg: dict | None = None, *, redirect_resolver: Callable[[str, str | None], str] | None = None) -> SourceSpec`
  - `build_ydl_opts(url: str, download_cfg: dict | None, *, for_download: bool = False, out_dir: Path | None = None) -> dict`
  - `sanitize_sensitive_text(text: str) -> str`
  - `format_fetch_error(exc: Exception) -> str`

- [ ] **Step 1: Write failing unit tests in `D:\BiliSub\tests\test_fetch.py`**

Create `D:\BiliSub\tests\__init__.py` (empty) and `D:\BiliSub\tests\test_fetch.py` covering:
- `test_load_download_config_defaults_and_legacy_fallback`: empty cfg -> `proxy_mode="system"`, `bypass_cn_direct=True`, `cookie_mode="none"`; legacy `{"cookies_from_browser": "firefox"}` -> `cookie_mode="browser"`, `cookie_browser="firefox"`.
- `test_resolve_source_local_file_with_windows_quotes_and_spaces`: create temp file `"clip 01.mp4"` in a temp dir with Chinese/space in path, pass `f'"{path}"'` -> returns `SourceSpec(kind="local", local_path=path.resolve())`; non-existent `r"D:\definitely_missing_xyz\a.mp4"` raises `FileNotFoundError` mentioning `找不到本地文件`.
- `test_extract_url_from_douyin_and_bilibili_share_text`:
  - `'4.82 复制打开抖音，看看【BBC新闻】 https://v.douyin.com/iRNBho6u/，打开查看'` -> `'https://v.douyin.com/iRNBho6u/'`
  - `'【英语播客】 https://b23.tv/abc123）'` -> `'https://b23.tv/abc123'`
- `test_resolve_source_douyin_short_link_and_modal_id`:
  - short link `https://v.douyin.com/iRNBho6u/` with stub `redirect_resolver` returning `'https://www.iesdouyin.com/share/video/7123456789012345678/?region=CN'` -> `spec.url == 'https://www.douyin.com/video/7123456789012345678'`
  - `'https://www.douyin.com/discover?modal_id=7123456789012345678'` -> `'https://www.douyin.com/video/7123456789012345678'`
  - `'https://www.douyin.com/note/7123456789012345678'` -> `'https://www.douyin.com/video/7123456789012345678'`
- `test_resolve_source_bilibili_bv_and_b23_with_page`:
  - bare `'BV1xx411c7mD'` with `page=3` -> `'https://www.bilibili.com/video/BV1xx411c7mD?p=3'`, `is_bilibili=True`
  - `'https://b23.tv/xyz'` with stub redirect to `'https://www.bilibili.com/video/BV1xx411c7mD'` and `page=2` -> `'https://www.bilibili.com/video/BV1xx411c7mD?p=2'`, `is_bilibili=True`
- `test_resolve_source_youtube_and_news_preserved`:
  - `'https://www.youtube.com/watch?v=dQw4w9WgXcQ'` with `page=4` -> URL unchanged, `is_bilibili=False`
  - `'https://www.bbc.com/news/videos/c123456789'` -> unchanged, `is_bilibili=False`
- `test_proxy_matrix_and_cn_direct_bypass`:
  - `proxy_mode="custom"`, `proxy_url="http://127.0.0.1:7890"`, `bypass_cn_direct=True`: YouTube -> `"http://127.0.0.1:7890"`; Bilibili & Douyin -> `""` (explicit direct).
  - Same with `bypass_cn_direct=False`: Douyin -> `"http://127.0.0.1:7890"`.
  - `proxy_mode="none"`: YouTube -> `""`.
  - `proxy_mode="system"`, `bypass_cn_direct=True`: Douyin -> `""`.
- `test_build_ydl_opts_cookies_and_missing_cookie_file`:
  - `cookie_mode="browser"`, `cookie_browser="firefox"` -> `opts["cookiesfrombrowser"] == ("firefox",)` for both `for_download=False` and `for_download=True`.
  - `cookie_mode="file"` with existing temp `cookies.txt` -> `opts["cookiefile"] == str(cookie_path)`.
  - `cookie_mode="file"` with missing path -> raises `FileNotFoundError` mentioning `cookies.txt`.
- `test_sanitize_sensitive_text_and_format_fetch_error`:
  - `sanitize_sensitive_text("ProxyError http://alice:secret@127.0.0.1:7890 failed")` does not contain `"secret"` or `"alice"` and contains `"http://***@127.0.0.1:7890"`.
  - Verify `format_fetch_error` maps all 6 error types: Chrome DPAPI (`app-bound`), Douyin `Fresh cookies` / `s_v_web_id`, YouTube `Sign in to confirm you're not a bot`, `ProxyError` with credentials (redacted!), `timed out`, `DRM protected`, `Unsupported URL`.

- [ ] **Step 2: Run unit tests to confirm failure**

Run: `D:\BiliSub\.venv\Scripts\python.exe -m unittest discover -s D:\BiliSub\tests -v`
Expected: FAIL (`ImportError` / missing functions in `core.fetch`).

- [ ] **Step 3: Implement Task 1 interfaces in `D:\BiliSub\core\fetch.py`**

Implement:
- `CN_DIRECT_DOMAINS` matching the spec's exact 21 domestic domains (match exact host or `.domain` suffix).
- `load_download_config(cfg)` with default `proxy_mode="system"`, `bypass_cn_direct=True`, `cookie_mode="none"`, `cookie_browser="edge"`, and legacy `cookies_from_browser` fallback.
- `extract_url(text)` stripping trailing CJK punctuation/brackets `，。！？；、）】》"'` and supporting bare `BV[0-9A-Za-z]{10}`.
- `_looks_like_local_path(text)` detecting Windows drive paths (`^[A-Za-z]:[\\/]`) and UNC paths (`^\\\\`), so missing local paths raise `FileNotFoundError(f"找不到本地文件：{cleaned}")` instead of falling through to `yt-dlp`.
- `_expand_redirect(url, proxy)` using `urllib.request` with `ProxyHandler` (`{}` when `proxy == ""`, `{"http": proxy, "https": proxy}` when `proxy` set, default handler when `proxy is None`), mobile/desktop UA, 15s timeout.
- `_normalize_douyin_url(url)` extracting 15–22 digit ID from `/video/`, `/share/video/`, `/note/`, `modal_id=`, `vid=` and rewriting to `https://www.douyin.com/video/{id}`.
- `build_ydl_opts(...)` setting `proxy`, `cookiesfrombrowser` / `cookiefile`, `ffmpeg_location` (when `shutil.which("ffmpeg")` found), `noplaylist: True`, `quiet: True`, `no_warnings: True`, plus download options (`format: "bestaudio[ext=m4a]/bestaudio/best"`, `outtmpl`, `retries: 3`, `socket_timeout: 30`) when `for_download=True`.
- `sanitize_sensitive_text` redacting `(?:https?|socks5h?)://[^/\s@]+@` to `<scheme>://***@`.
- `format_fetch_error` mapping all 6 error classes cleanly in Chinese with redacted detail suffix.

- [ ] **Step 4: Run unit tests to verify Task 1 passes**

Run: `D:\BiliSub\.venv\Scripts\python.exe -m unittest discover -s D:\BiliSub\tests -v`
Expected: All tests in `test_fetch.py` PASS.

---

### Task 2: Backend Local Media Import, Audio Extraction, Directory Naming & Pipeline Integration

**Files:**
- Modify: `D:\BiliSub\core\fetch.py`
- Modify: `D:\BiliSub\main.py`
- Create: `D:\BiliSub\tests\test_local_and_pipeline.py`

**Interfaces:**
- Consumes: Task 1's `SourceSpec`, `load_download_config`, `resolve_source`, `build_ydl_opts`, `format_fetch_error`
- Produces:
  - In `core.fetch`:
    - `AUDIO_DIRECT_EXTS: frozenset[str]` (`{".m4a", ".mp3", ".aac", ".ogg", ".opus", ".wav", ".flac"}`)
    - `VIDEO_CONTAINER_EXTS: frozenset[str]` (`{".mp4", ".mkv", ".mov", ".webm", ".avi", ".flv", ".m4v", ".ts"}`)
    - `probe(url: str, download_cfg: dict | None = None) -> dict` (adds `source_type`, `platform`, `channel`, `uploader`, `url`)
    - `download_audio(url: str, out_dir: Path, cookies_browser: str = "", download_cfg: dict | None = None) -> tuple[Path, str, float]`
    - `probe_local(file_path: Path, series: str | None = None) -> dict`
    - `prepare_local_audio(file_path: Path, out_dir: Path, meta: dict) -> tuple[Path, str, float]`
    - `ensure_audio_file(media_path: Path, out_dir: Path) -> Path` (extracts audio to `out_dir/audio.m4a` via `ffmpeg` when input is a video container or non-web audio, deletes temp video file)
    - `out_dir_for(meta: dict, output_root: Path) -> Path`
    - `resolve_output_dir(meta: dict, output_root: Path) -> Path` (checks `meta.json` for collision and appends ` (2)`, ` (3)` when different source)
  - In `main.py`:
    - `run_pipeline(url: str, cfg: dict, page: int | None = None, skip_translate: bool = False, log: Callable[[str], None] = print, phone: bool = False, series: str | None = None) -> Path`
    - CLI `--series` optional flag; `[失败] <format_fetch_error(e)>` output on error.

- [ ] **Step 1: Write failing tests in `D:\BiliSub\tests\test_local_and_pipeline.py`**

Tests to include (using real `ffmpeg` to generate 1-second tiny silent sine-wave `.wav` and `.mp4` with video+audio stream in `tempfile.TemporaryDirectory`):
- `test_out_dir_for_bilibili_preserves_legacy_layout`: Bilibili meta with `main="英语播客 | 副标题"`, `part="EP01"` -> `output_root / "英语播客" / "EP01"`.
- `test_out_dir_for_youtube_douyin_news_and_local`:
  - YouTube with `channel="BBC Learning English"`, `title="How to Learn"` -> `output_root / "YouTube · BBC Learning English" / "How to Learn"`.
  - Douyin with `uploader="英语兔"`, `title="每日一句"` -> `output_root / "抖音 · 英语兔" / "每日一句"`.
  - BBC news with `extractor_key="BBC"`, `channel=""`, `title="Global Markets"` -> `output_root / "BBC" / "Global Markets"`.
  - Local file with `series="本地导入"`, `title="my_clip"` -> `output_root / "本地导入" / "my_clip"`.
- `test_resolve_output_dir_collision_safety_local_and_url`:
  - Local file A writes `meta.json` in `output/本地导入/news`; importing different local file B also named `news.mp4` returns `output/本地导入/news (2)`; re-importing identical file A reuses `output/本地导入/news`.
  - Network video A writes `meta.json` with `url="https://example.com/1"` in `output/BBC/Report`; network video B with same title and `url="https://example.com/2"` returns `output/BBC/Report (2)`; same URL reuses `output/BBC/Report`.
- `test_probe_local_and_prepare_local_audio_for_wav_and_mp4`:
  - Generate 1s `.wav` via `ffmpeg`: `probe_local` returns `duration > 0.5`; `prepare_local_audio` copies to `out_dir/audio.wav` and writes `meta.json` (`source_type="local"`, `source_path`, `source_size`, `source_mtime`).
  - Generate 1s `.mp4` (video + audio) via `ffmpeg`: `probe_local` succeeds; `prepare_local_audio` produces `out_dir/audio.m4a` (NOT `.mp4`), verified via `ffprobe` to have an audio stream and zero video streams.
  - Generate 1s video-only `.mp4` (no audio stream) via `ffmpeg`: `probe_local` raises `RuntimeError` containing `不包含音轨`.
- `test_ensure_audio_file_extracts_audio_from_downloaded_video_container`:
  - Place generated `.mp4` at `out_dir/audio.mp4` -> `ensure_audio_file(out_dir / "audio.mp4", out_dir)` returns `out_dir/audio.m4a`, `audio.mp4` is removed, `audio.m4a` has audio and no video stream.
- `test_probe_passes_download_cfg_cookies_and_proxy`:
  - Mock `yt_dlp.YoutubeDL` and call `fetch.probe("https://www.youtube.com/watch?v=abc", download_cfg)` -> assert `opts["proxy"]` and `opts["cookiesfrombrowser"]` are passed to `YoutubeDL`.
- `test_main_pipeline_dispatches_local_source_without_yt_dlp`:
  - Patch `transcribe.transcribe`, `segment.build_sentences`, `render.render_html`, `render.write_srt`, `align.envelope`; run `main.run_pipeline(str(wav_path), cfg, skip_translate=True, log=logs.append)` -> assert logs contain `[1/5] 读取本地媒体信息` and `[2/5] 提取音频` and output `index.html` exists without touching `yt_dlp`.

- [ ] **Step 2: Run tests to verify failure**

Run: `D:\BiliSub\.venv\Scripts\python.exe -m unittest discover -s D:\BiliSub\tests -v`
Expected: FAIL (`AttributeError` / missing functions).

- [ ] **Step 3: Implement Task 2 in `D:\BiliSub\core\fetch.py` and `D:\BiliSub\main.py`**

In `D:\BiliSub\core\fetch.py`:
- Update `probe(url, download_cfg=None)` to use `build_ydl_opts(url, download_cfg, for_download=False)` and return `source_type` (`"bilibili"` vs `"web"`), `platform` (mapped from `extractor_key` / domain via `_platform_label`), `channel`, `uploader`, `url`, `title`, `main`, `part`, `duration`, `id`.
- Update `download_audio(url, out_dir, cookies_browser="", download_cfg=None)` to build opts via `build_ydl_opts` (if `download_cfg is None` and `cookies_browser` given, honor `cookies_browser` for backward compatibility), call `ensure_audio_file` after download so video containers (e.g. Douyin `.mp4`) become `audio.m4a`, and write `meta.json` (`source_type`, `url`, `title`, `duration`).
- Implement `probe_local(file_path, series=None)` using `ffprobe` (checking audio stream existence via `-select_streams a -show_entries stream=codec_type` and duration via `-show_entries format=duration`), falling back to `av.open`.
- Implement `prepare_local_audio(file_path, out_dir, meta)` with cache reuse check (`source_path`, `source_size`, `source_mtime`), direct copy for `AUDIO_DIRECT_EXTS` (when no video stream), and `ffmpeg -y -i <src> -vn -c:a aac -b:a 128k -movflags +faststart <out_dir>/audio.m4a` otherwise.
- Implement `out_dir_for` (keeping Bilibili unchanged; UGC `{platform} · {author}`; News `{platform}`; Local `series or "本地导入"`) and `resolve_output_dir` (checking `meta.json` to reuse on match or append ` (2)` on conflict).

In `D:\BiliSub\main.py`:
- Update `run_pipeline` to read `download_cfg = fetch.load_download_config(cfg)`, call `spec = fetch.resolve_source(url, page, download_cfg)`, branch on `spec.kind == "local"` vs `"url"` with `[1/5]` / `[2/5]` logs, use `fetch.resolve_output_dir(meta, Path(cfg["paths"]["output_dir"]))`.
- Add `--series` CLI arg and pass it to `run_pipeline`.
- In `main()` `except Exception as e:`, print `f"\n[失败] {fetch.format_fetch_error(e)}"`.

- [ ] **Step 4: Run all Python unit tests**

Run: `D:\BiliSub\.venv\Scripts\python.exe -m unittest discover -s D:\BiliSub\tests -v`
Expected: All tests in `test_fetch.py` and `test_local_and_pipeline.py` PASS.

---

### Task 3: Flutter Download Settings Model, Store, PipelineService Error Priority & AppState

**Files:**
- Modify: `D:\English-learn\app\lib\models.dart`
- Create: `D:\English-learn\app\lib\services\download_settings_store.dart`
- Modify: `D:\English-learn\app\lib\services\pipeline_service.dart`
- Modify: `D:\English-learn\app\lib\state\app_state.dart`
- Create: `D:\English-learn\app\test\download_settings_store_test.dart`
- Create: `D:\English-learn\app\test\pipeline_service_test.dart`

**Interfaces:**
- Produces in `lib/models.dart`:
  - `enum ProxyMode { none, system, custom }`
  - `enum CookieMode { none, browser, file }`
  - `const List<String> supportedCookieBrowsers = ['edge', 'chrome', 'firefox', 'brave'];`
  - `class DownloadSettings` (`proxyMode`, `proxyUrl`, `hasProxyAuth`, `bypassCnDirect`, `cookieMode`, `cookieBrowser`, `cookieFile`, `copyWith`)
- Produces in `lib/services/download_settings_store.dart`:
  - `abstract class DownloadSettingsStore { Future<DownloadSettings> load(); Future<DownloadSettings> save(DownloadSettings settings); }`
  - `class DownloadSettingsStoreException implements Exception`
  - `class BiliSubDownloadSettingsStore implements DownloadSettingsStore`
- Produces in `lib/services/pipeline_service.dart`:
  - Static testable helper `PipelineService.extractFailureMessage({required List<String> stdoutTail, required List<String> stderrTail, required int exitCode})` prioritizing last stdout `[失败] ` line over `stderrTail.last`.
- Produces in `lib/state/app_state.dart`:
  - Constructor optional `DownloadSettingsStore? downloadSettingsStore`
  - Fields: `DownloadSettings downloadSettings`, `bool downloadSettingsLoading`, `String? downloadSettingsError`, `bool taskIsLocal`
  - Methods: `Future<String?> saveDownloadSettings(DownloadSettings next)`, `void openNetworkSettings()`, `Future<void> startTask({required String url, int? page, bool isLocal = false})`

- [ ] **Step 1: Write failing tests in `test/download_settings_store_test.dart` and `test/pipeline_service_test.dart`**

In `test/download_settings_store_test.dart`:
- `test('缺少 download 字段时使用默认值并兼容旧 cookies_from_browser')`: verify defaults (`proxyMode: ProxyMode.system`, `bypassCnDirect: true`, `cookieMode: CookieMode.none`) and legacy `cookies_from_browser: 'firefox'` -> `cookieMode: CookieMode.browser`, `cookieBrowser: 'firefox'`.
- `test('保存代理与 Cookie 配置并保留其他字段且同步旧字段')`: save custom proxy + browser cookie -> assert `config.json` preserves `ai_models`/`deepseek`/`custom_flag`, sets `cookies_from_browser: 'chrome'`; switching to `CookieMode.file` sets `cookies_from_browser: ''`.
- `test('带账号密码的代理地址不在模型中回显且同主机再保存时保留凭据')`:
  - save `proxyUrl: 'http://alice:secret@127.0.0.1:7890'` -> returned `DownloadSettings.proxyUrl == 'http://127.0.0.1:7890'`, `hasProxyAuth == true`; raw `config.json` still holds `'http://alice:secret@127.0.0.1:7890'`.
  - re-save with `bypassCnDirect: false` and the displayed `'http://127.0.0.1:7890'` -> raw `config.json` STILL preserves `'http://alice:secret@127.0.0.1:7890'`, `hasProxyAuth == true`.
  - re-save with changed port `'http://127.0.0.1:7891'` -> raw `config.json` stores `'http://127.0.0.1:7891'`, `hasProxyAuth == false`.
- `test('校验非法代理地址和空 Cookie 文件路径')`: throws `DownloadSettingsStoreException` for `proxyMode: custom` with empty/invalid scheme (`ftp://...`), and for `cookieMode: file` with empty path.

In `test/pipeline_service_test.dart`:
- `test('优先提取 stdout 中的 [失败] 中文提示而非原始 stderr')`: given `stdoutTail: ['[1/5] 解析视频信息 ...', '[失败] 代理连接失败，请检查设置']` and `stderrTail: ['ERROR: Unable to download webpage']`, `extractFailureMessage` returns `'代理连接失败，请检查设置'`.
- `test('无 [失败] 行时回退 stderr 末尾')`: returns `stderrTail.last`.

- [ ] **Step 2: Run new Flutter tests to confirm failure**

Run: `flutter test test/download_settings_store_test.dart test/pipeline_service_test.dart` (in `D:\English-learn\app`)
Expected: FAIL (missing symbols/files).

- [ ] **Step 3: Implement `DownloadSettings`, `BiliSubDownloadSettingsStore`, `PipelineService` error priority, and `AppState` wiring**

- Add `ProxyMode`, `CookieMode`, `supportedCookieBrowsers`, `DownloadSettings` to `lib/models.dart`.
- Implement `BiliSubDownloadSettingsStore` in `lib/services/download_settings_store.dart` mirroring `BiliSubAiModelStore`'s atomic temp-file write and key preservation, with URI validation (`http`, `https`, `socks5`, `socks5h`) and `userInfo` stripping/preservation logic per spec §5.3 A.
- Update `PipelineService.run` to call `PipelineService.extractFailureMessage(...)` prioritizing last `[失败] ` line in `stdoutTail`.
- Update `AppState` in `lib/state/app_state.dart` to accept optional `DownloadSettingsStore`, load it in `init()`, expose `saveDownloadSettings`, `openNetworkSettings()`, and track `taskIsLocal` in `startTask` / `dismissTask` (passing `page: isLocal ? null : page`).

- [ ] **Step 4: Run Flutter unit tests**

Run: `flutter test test/download_settings_store_test.dart test/pipeline_service_test.dart` (in `D:\English-learn\app`)
Expected: PASS.

---

### Task 4: Flutter Composer, HomeView, TaskPanel & Help Dialog Multi-Source Upgrade

**Files:**
- Modify: `D:\English-learn\app\lib\widgets\composer.dart`
- Modify: `D:\English-learn\app\lib\screens\home_view.dart`
- Modify: `D:\English-learn\app\lib\widgets\task_panel.dart`
- Modify: `D:\English-learn\app\lib\widgets\dialogs.dart`
- Create: `D:\English-learn\app\test\composer_test.dart`
- Modify: `D:\English-learn\app\test\shell_test.dart`

**Interfaces:**
- Consumes: Task 3's `AppState.startTask({url, page, isLocal})`, `AppState.taskIsLocal`, `AppState.openNetworkSettings()`
- Produces:
  - Helper functions in `lib/widgets/composer.dart`:
    - `bool isBilibiliInput(String text)` (matches `bilibili.com`, `b23.tv`, `BV[0-9A-Za-z]{10}`)
    - `bool looksLikeLocalMediaPath(String text)` (strips matching quotes, detects Windows drive/UNC path)
  - `ComposerArea({super.key, this.onPickLocalFile})` (optional `Future<XFile?> Function()?` for testability, defaulting to `openFile(acceptedTypeGroups: const [_mediaTypes])`)
  - Keys: `ValueKey('composer-local-file-chip')`, `ValueKey('composer-local-file-clear')`, `ValueKey('composer-pick-file-button')`, `ValueKey('task-open-network-settings')`

- [ ] **Step 1: Write failing widget tests in `test/composer_test.dart`**

Tests to include:
- `test('识别 B 站链接与本地路径')`:
  - `isBilibiliInput` returns `true` for `bilibili.com/video/BV...`, `b23.tv/abc`, bare `BV1xx411c7mD`; `false` for YouTube, Douyin, BBC, local paths.
  - `looksLikeLocalMediaPath` returns `true` for `r'"D:\英语 材料\clip 01.mp4"'` and `r'C:\audio.mp3'`; `false` for `https://youtube.com/...`.
- `testWidgets('仅 B 站链接显示分P框，YouTube/抖音链接隐藏分P框')`:
  - Pump `ComposerArea` with test `AppState`.
  - Initially (empty input): `find.byKey(ValueKey('page-number-field'))` finds nothing.
  - Enter YouTube URL -> `page-number-field` still hidden.
  - Enter Douyin share text -> `page-number-field` still hidden.
  - Enter Bilibili URL with `?p=3` -> `page-number-field` appears with text `'3'`.
- `testWidgets('选择本地文件后展示文件胶囊并可清除，点击开始生成触发本地任务')`:
  - Pump `ComposerArea(onPickLocalFile: () async => XFile(r'D:\Videos\bbc_clip.mp4'))`.
  - Tap `composer-pick-file-button` -> `composer-local-file-chip` displays `bbc_clip.mp4`, `开始生成` button becomes enabled.
  - Tap `composer-local-file-clear` -> chip disappears.
  - Pick again and tap `开始生成` -> verify `state.taskUrl == r'D:\Videos\bbc_clip.mp4'`, `state.taskIsLocal == true`, `state.taskPage == null`.
- `testWidgets('TaskPanel 在本地任务显示提取标签，在代理/Cookie失败时显示网络设置按钮')`:
  - Set `state.phase = TaskPhase.running`, `state.taskIsLocal = true` -> verify `find.text('提取')` and `find.text('本地文件')` exist (`find.text('下载')` does not).
  - Set `state.phase = TaskPhase.failure`, `state.taskError = '代理连接失败，请检查设置'` -> verify `find.byKey(ValueKey('task-open-network-settings'))` exists and tapping it switches `state.view` to `AppView.settings`.

- [ ] **Step 2: Run `test/composer_test.dart` to confirm failure**

Run: `flutter test test/composer_test.dart` (in `D:\English-learn\app`)
Expected: FAIL.

- [ ] **Step 3: Update `composer.dart`, `home_view.dart`, `task_panel.dart`, `dialogs.dart`, and `shell_test.dart`**

- `lib/widgets/composer.dart`:
  - Add `isBilibiliInput` and `looksLikeLocalMediaPath`.
  - Update `_Composer`: store `XFile? _localFile`; picking a file sets `_localFile`, clears URL text, and shows removable pill (`composer-local-file-chip` + `composer-local-file-clear`); typing text clears `_localFile`.
  - Update `+` button tooltip to `'导入本地音视频'` (`Key('composer-pick-file-button')`).
  - Show `_PageField` only when `_localFile == null && isBilibiliInput(_controller.text)`.
  - In `_send()`: if `_localFile != null`, call `startTask(url: _localFile!.path, isLocal: true)`; else if `looksLikeLocalMediaPath(_controller.text)`, strip surrounding quotes and call `startTask(url: cleaned, isLocal: true)`; else call `startTask(url: _controller.text, page: isBilibiliInput(_controller.text) ? _page : null)`.
  - Update hint text to `'粘贴视频链接 / 分享文案，或点左下角「+」选择本地音视频…'`.
- `lib/screens/home_view.dart`: update subtitle and `_FlowGuide` step 01 copy to reflect multi-platform links + local media.
- `lib/widgets/dialogs.dart`: update step 1 help copy to mention Douyin/YouTube/Bilibili/news links, local import, and proxy/Cookie settings.
- `lib/widgets/task_panel.dart`:
  - Use `['解析', app.taskIsLocal ? '提取' : '下载', '转写', '切句', '翻译']`.
  - Show `本地文件` pill in header when `app.taskIsLocal`.
  - In `TaskPhase.failure` footer, when `(app.taskError ?? '').contains('代理') || (app.taskError ?? '').toLowerCase().contains('cookie')`, show `TextButton` (`ValueKey('task-open-network-settings')`, label `'网络设置'`) calling `app.openNetworkSettings()`.
  - Preserve `isLocal: app.taskIsLocal` on retry / restart buttons.
- `test/shell_test.dart`: update line 315 tooltip expectation from `'选择本地文件（即将支持）'` to `'导入本地音视频'`.

- [ ] **Step 4: Run `composer_test.dart` and `shell_test.dart`**

Run: `flutter test test/composer_test.dart test/shell_test.dart` (in `D:\English-learn\app`)
Expected: PASS.

---

### Task 5: Flutter SettingsView「下载与网络」Card

**Files:**
- Modify: `D:\English-learn\app\lib\screens\settings_view.dart`
- Create: `D:\English-learn\app\test\settings_view_test.dart`

**Interfaces:**
- Consumes: Task 3's `DownloadSettings`, `ProxyMode`, `CookieMode`, `supportedCookieBrowsers`, `AppState.downloadSettings`, `AppState.saveDownloadSettings(...)`
- Produces:
  - `SettingsView({super.key, this.onPickCookieFile})` (optional `Future<XFile?> Function()?` for testability, defaulting to `openFile` with `.txt` `XTypeGroup`)
  - Keys in `SettingsView`:
    - `ValueKey('network-proxy-mode-none')`, `ValueKey('network-proxy-mode-system')`, `ValueKey('network-proxy-mode-custom')`
    - `ValueKey('network-proxy-url-field')`, `ValueKey('network-proxy-save')`
    - `ValueKey('network-bypass-cn-switch')`
    - `ValueKey('network-cookie-mode-none')`, `ValueKey('network-cookie-mode-browser')`, `ValueKey('network-cookie-mode-file')`
    - `ValueKey('network-cookie-browser-edge')`, `...chrome`, `...firefox`, `...brave`
    - `ValueKey('network-cookie-file-pick')`, `ValueKey('network-cookie-file-clear')`

- [ ] **Step 1: Write failing widget tests in `test/settings_view_test.dart`**

Tests to include (using an in-memory fake `DownloadSettingsStore`):
- `testWidgets('在基础设置中展示下载与网络卡片并支持切换代理模式与国内直连')`:
  - Pump `SettingsView` with `AppState` (default `ProxyMode.system`, `bypassCnDirect: true`).
  - Verify `'下载与网络'` card renders.
  - Tap `network-proxy-mode-custom` -> `network-proxy-url-field` appears; enter `'http://127.0.0.1:7890'`, tap `network-proxy-save` -> fake store saved `ProxyMode.custom` and `'http://127.0.0.1:7890'`.
  - Toggle `network-bypass-cn-switch` -> fake store saved `bypassCnDirect: false`.
  - Tap `network-proxy-mode-none` -> `network-bypass-cn-switch` hides and fake store saved `ProxyMode.none`.
- `testWidgets('带凭据的代理显示已保存代理认证提示')`:
  - Seed `downloadSettings` with `proxyMode: ProxyMode.custom`, `proxyUrl: 'http://127.0.0.1:7890'`, `hasProxyAuth: true` -> verify text `'已保存代理认证'` is rendered.
- `testWidgets('支持切换浏览器 Cookie 与选择 cookies.txt 文件')`:
  - Tap `network-cookie-mode-browser`, tap `network-cookie-browser-firefox` -> fake store saved `CookieMode.browser`, `cookieBrowser: 'firefox'`, and Windows Chrome/Edge hint text is visible.
  - Pump `SettingsView(onPickCookieFile: () async => XFile(r'D:\cookies.txt'))`, tap `network-cookie-mode-file`, tap `network-cookie-file-pick` -> fake store saved `CookieMode.file`, `cookieFile: r'D:\cookies.txt'`.

- [ ] **Step 2: Run `test/settings_view_test.dart` to confirm failure**

Run: `flutter test test/settings_view_test.dart` (in `D:\English-learn\app`)
Expected: FAIL.

- [ ] **Step 3: Implement `_NetworkDownloadControls` card in `lib/screens/settings_view.dart`**

Insert `SettingsCard(icon: Icons.public, title: '下载与网络', description: '配置代理与浏览器 Cookie，用于 YouTube、抖音及海外新闻站点下载；设置写入 config.json。', child: _NetworkDownloadControls(...))` inside `_baseBody(AppState app)` directly beneath the `AI 模型` card, matching existing `_ModeSelector`, `_SpeedChip`, and `_ToggleRow` visual language. Show inline error text or SnackBar when `saveDownloadSettings` returns a validation error.

- [ ] **Step 4: Run `test/settings_view_test.dart`**

Run: `flutter test test/settings_view_test.dart` (in `D:\English-learn\app`)
Expected: PASS.

---

### Task 6: Cross-Stack Regression Verification & Local Media Smoke Check

**Files:**
- Verify all modified files across `D:\BiliSub` and `D:\English-learn\app`

- [ ] **Step 1: Run full Python test suite**

Run: `D:\BiliSub\.venv\Scripts\python.exe -m unittest discover -s D:\BiliSub\tests -v`
Expected: 100% PASS, 0 failures/errors.

- [ ] **Step 2: Run Flutter static analysis**

Run: `flutter analyze` (in `D:\English-learn\app`)
Expected: `No issues found!`

- [ ] **Step 3: Run full Flutter test suite**

Run: `flutter test` (in `D:\English-learn\app`)
Expected: All tests PASS, 0 failures.

- [ ] **Step 4: Run CLI smoke check for `main.py --help` and real `config.json` round-trip safety**

Run: `D:\BiliSub\.venv\Scripts\python.exe D:\BiliSub\main.py --help`
Expected: Exits 0, displays `--series` and existing options intact; verify real `D:\BiliSub\config.json` is valid JSON and untouched during tests.
