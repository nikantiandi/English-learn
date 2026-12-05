# 听力精听内置音频发现与分集选择 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a unified in-app English podcast/RSS discovery, preview, subscription, and direct-audio generation experience to 「听力精听」, plus pre-generation episode selection for multi-episode sources (skipping the prompt automatically for single-episode sources).

**Architecture:** All external network requests (iTunes Podcast Search, Apple Podcasts lookup, RSS/Atom parsing, multi-episode probing, and direct audio streaming download) live in `D:\BiliSub` Python modules so they reuse `D:\BiliSub\config.json` proxy rules (including SOCKS5 via bundled `yt_dlp` transport) without exposing proxy credentials to Flutter or adding dependencies. The Flutter desktop app (`D:\English-learn\app`) provides a dual-tab `HomeView` (default「发现音频」+「链接 / 本地导入」), local subscription storage, race-safe `PodcastController`, `media_kit`-backed online preview bar, `meta.json`-based duplicate-episode detection, and a pre-generation `EpisodePickerDialog`.

**Tech Stack:** Python 3 (`D:\BiliSub\.venv`, `requests`, `xml.etree.ElementTree`, `yt_dlp`, `ffmpeg`/`ffprobe`, `unittest`), Flutter / Dart 3.14 (`D:\English-learn\app`, `provider`, `media_kit`, `path`, `file_selector`, `flutter_test`).

**Spec:** [2026-12-01-podcast-audio-discovery-design.md](file:///d:/English-learn/app/docs/superpowers/specs/2026-12-01-podcast-audio-discovery-design.md)

## Global Constraints

- **Platform & environments:** Windows desktop; Python venv at `D:\BiliSub\.venv\Scripts\python.exe`; Flutter app at `D:\English-learn\app`.
- **Zero new dependencies:** Do not add packages to `D:\English-learn\app\pubspec.yaml` or install new pip packages into `D:\BiliSub\.venv` (use stdlib `xml.etree.ElementTree`, installed `requests`, and bundled `yt_dlp` for SOCKS5).
- **Backward compatibility:** Preserve `python main.py <url> [-p N]` CLI, `[1/5]`~`[5/5]` stdout step protocol, existing `D:\BiliSub\output/<系列>/<单集>` layout, `D:\BiliSub\config.json` schema, and existing `composer_test.dart` auto-fill behavior (`?p=3` fills `page-number-field`).
- **Single-task generation unchanged:** Keep single active generation task (`AppState.phase`); do not introduce multi-episode queuing.
- **Credential & error hygiene:** Never expose proxy `user:pass@` credentials in Flutter models, stdout JSON, or stderr logs; sanitize via `fetch.sanitize_sensitive_text`.
- **Non-blocking degradation:** Failed artwork loads fall back to a local styled tile; failed online preview shows a gentle bar message without blocking 「生成精听」; preview playback stops automatically when switching tabs/views, entering `StudyScreen`, or starting a generation task.
- **Persistence location:** Store user subscriptions in `%APPDATA%\English-learn\podcast_subscriptions.json` (same directory as `preferences.json`).

## Review Focus

1. **Non-XML / HTML error page or zero-audio RSS pasted into discovery or URL importer** — must return a clear Chinese error (never raw XML `ParseError` or an empty broken episode list). *(Pinned in Task 1)*
2. **Podcast CDN enclosure URLs with redirects, query strings, or extensionless paths** (e.g. `.../download?id=123`) — must infer extension from URL path and `Content-Type` (default `.mp3`), follow redirects, clean up `.part` on failure, and normalize via `ensure_audio_file()`. *(Pinned in Task 2)*
3. **SOCKS5 proxy with `user:pass@` credentials across discovery, feed fetch, episode probe, and direct download** — must route through `yt_dlp` transport without `PySocks` and redact `user:pass@` in all error outputs. *(Pinned in Task 1 & Task 2)*
4. **Async race when switching shows quickly & audio overlap when leaving discovery** — stale responses from show A must not overwrite show B, and preview playback must stop on tab switch / entering `StudyScreen` / starting generation. *(Pinned in Task 5 & Task 7)*
5. **Pre-generation probe failure vs unsupported single-video URL in 「链接 / 本地导入」** — real network/proxy/cookie errors surface immediately with Chinese guidance without re-running `main.py`, while unsupported/single-video pages fall through straight to normal generation without blocking or showing an empty picker. *(Pinned in Task 2 & Task 7)*

---

## File Map

| Repo | Action | File | Responsibility |
|------|--------|------|----------------|
| `D:\BiliSub` | Create | `core/podcast.py` | Proxy-aware HTTP/SOCKS5 transport, iTunes Search/Lookup, RSS/Atom XML parser, direct audio downloader, podcast input resolver |
| `D:\BiliSub` | Modify | `core/fetch.py` | Support `source_type == "podcast"` in `out_dir_for`/`_meta_matches_source`, add `list_episodes()` unified multi-episode probe |
| `D:\BiliSub` | Modify | `main.py` | Add `--podcast-search`, `--podcast-feed`, `--list-episodes`, `--direct-audio`, `--title`, `--feed-url`, `--guid` flags and direct-audio pipeline path |
| `D:\BiliSub` | Create | `tests/test_podcast.py` | Unit & local-HTTP integration tests for `core/podcast.py`, `list_episodes`, and CLI JSON subcommands |
| `D:\English-learn\app` | Modify | `lib/models.dart`, `lib/services/library_service.dart` | Add optional `Episode.sourceUrl` / `sourceGuid` populated best-effort from `meta.json` |
| `D:\English-learn\app` | Modify | `lib/services/pipeline_service.dart`, `lib/state/app_state.dart` | Pass direct-audio CLI flags, expose `findGeneratedEpisode()` |
| `D:\English-learn\app` | Create | `lib/podcast/podcast_models.dart`, `podcast_catalog.dart`, `podcast_subscription_store.dart`, `podcast_service.dart` | Podcast/probe data models, 11 curated feeds, JSON subscription store, Python CLI bridge with 10-min feed cache |
| `D:\English-learn\app` | Create | `lib/podcast/podcast_controller.dart` | Discovery/search/subscription state, race-safe feed loader, `PreviewAudioPlayer` abstraction + `media_kit` implementation |
| `D:\English-learn\app` | Create | `lib/podcast/presentation/podcast_discover_view.dart`, `podcast_episodes_view.dart`, `podcast_preview_bar.dart` | Discovery grid/search/categories, unified episode picker screen, floating audio preview bar |
| `D:\English-learn\app` | Create | `lib/widgets/episode_picker_dialog.dart` | Pre-generation modal dialog for multi-episode links |
| `D:\English-learn\app` | Modify | `lib/main.dart`, `lib/screens/home_view.dart`, `lib/screens/shell_screen.dart`, `lib/widgets/composer.dart` | Wire `PodcastController`, dual-tab `HomeView`, `TaskPanel` return flow, Composer pre-generation probe & manual-edit tracking, preview-stop lifecycle |

---

### Task 1: Python `core/podcast.py` — Transport, iTunes Search & RSS/Atom Parser

**Files:**
- Create: `D:\BiliSub\core\podcast.py`
- Test: `D:\BiliSub\tests\test_podcast.py`

**Interfaces:**
- Consumes: `core.fetch.resolve_proxy(url: str, download_cfg: dict | None) -> str | None`, `core.fetch.format_fetch_error(exc: Exception) -> str`, `core.fetch.sanitize_sensitive_text(text: str) -> str`, `core.fetch.AUDIO_DIRECT_EXTS`
- Produces in `core.podcast`:
  - `parse_duration_seconds(raw: str | int | float | None) -> float`
  - `parse_feed_xml(xml_text: str, feed_url: str, *, limit: int = 80) -> dict` returning `{"kind": "podcast", "title": str, "author": str, "description": str, "artwork_url": str, "feed_url": str, "episodes": list[dict]}` where each episode has `index`, `guid`, `title`, `audio_url`, `published_at`, `duration_seconds`, `summary`
  - `extract_apple_podcast_id(url: str) -> str | None`
  - `is_direct_audio_url(url: str) -> bool`
  - `search_podcasts(query: str, download_cfg: dict | None = None, *, limit: int = 20, http_get=None) -> list[dict]`
  - `fetch_feed(feed_url: str, download_cfg: dict | None = None, *, limit: int = 80, http_get=None) -> dict`
  - `resolve_podcast_input(raw: str, download_cfg: dict | None = None, *, limit: int = 80, http_get=None) -> dict`

- [ ] **Step 1: Write failing tests in `D:\BiliSub\tests\test_podcast.py`**

```python
class TestPodcastParsingAndSearch(unittest.TestCase):
    def test_parse_rss2_and_itunes_namespaces(self) -> None:
        # RSS 2.0 with <itunes:duration>06:12</itunes:duration>, 01:02:03, 95,
        # HTML in <description>, and an item missing audio enclosure (must be skipped).
        data = podcast.parse_feed_xml(RSS_SAMPLE, "https://example.com/feed.rss")
        self.assertEqual(data["title"], "6 Minute English")
        self.assertEqual(data["author"], "BBC Radio")
        self.assertEqual(data["artwork_url"], "https://example.com/cover.jpg")
        self.assertEqual(len(data["episodes"]), 2)
        self.assertEqual(data["episodes"][0]["index"], 1)
        self.assertEqual(data["episodes"][0]["duration_seconds"], 372.0)
        self.assertEqual(data["episodes"][0]["published_at"], "2026-11-28")
        self.assertNotIn("<p>", data["episodes"][0]["summary"])

    def test_parse_atom_feed(self) -> None:
        data = podcast.parse_feed_xml(ATOM_SAMPLE, "https://example.com/atom.xml")
        self.assertEqual(data["title"], "Atom Show")
        self.assertEqual(len(data["episodes"]), 1)
        self.assertEqual(data["episodes"][0]["audio_url"], "https://cdn.example.com/ep1.m4a")

    def test_parse_rejects_html_or_zero_audio_feed(self) -> None:
        with self.assertRaises(ValueError) as ctx1:
            podcast.parse_feed_xml("<html><body>404 Not Found</body></html>", "https://example.com/page")
        self.assertIn("RSS", str(ctx1.exception))
        with self.assertRaises(ValueError) as ctx2:
            podcast.parse_feed_xml("<rss><channel><title>No Audio</title><item><title>A</title></item></channel></rss>", "https://example.com/empty.rss")
        self.assertIn("没有找到可用音频", str(ctx2.exception))

    def test_apple_podcast_url_and_direct_audio_detection(self) -> None:
        self.assertEqual(
            podcast.extract_apple_podcast_id("https://podcasts.apple.com/us/podcast/6-minute-english/id262026989"),
            "262026989",
        )
        self.assertTrue(podcast.is_direct_audio_url("https://cdn.example.com/ep1.mp3?token=abc"))
        self.assertFalse(podcast.is_direct_audio_url("https://podcasts.files.bbci.co.uk/p02pc9tn.rss"))

    def test_search_podcasts_filters_items_without_feed_url(self) -> None:
        fake_json = {"results": [
            {"collectionName": "BBC 6Min", "artistName": "BBC", "feedUrl": "https://x/a.rss", "artworkUrl600": "https://x/a.jpg", "primaryGenreName": "Education", "trackCount": 100},
            {"collectionName": "No Feed", "artistName": "X"},
        ]}
        results = podcast.search_podcasts("bbc", http_get=fake_get_json(fake_json))
        self.assertEqual(len(results), 1)
        self.assertEqual(results[0]["feed_url"], "https://x/a.rss")

    def test_socks5_transport_selection_and_credential_sanitization(self) -> None:
        # Verify _is_socks_proxy detects socks5:// and socks5h://,
        # and errors containing socks5://user:secret@127.0.0.1:1080 are sanitized via fetch.format_fetch_error.
        self.assertTrue(podcast._is_socks_proxy("socks5://user:secret@127.0.0.1:1080"))
        self.assertTrue(podcast._is_socks_proxy("socks5h://127.0.0.1:1080"))
        self.assertFalse(podcast._is_socks_proxy("http://127.0.0.1:7890"))
```

- [ ] **Step 2: Run test to verify it fails**

Run: `& "D:\BiliSub\.venv\Scripts\python.exe" -m unittest tests.test_podcast -v` (in `D:\BiliSub`)
Expected: FAIL with `ModuleNotFoundError: No module named 'core.podcast'`

- [ ] **Step 3: Implement `D:\BiliSub\core\podcast.py`**

Implement the produced signatures above using:
- `_HttpResponse` lightweight dataclass (`url`, `status_code`, `headers`, `content`/`iter_chunks`) wrapping either `requests.Session.get` (when proxy is `None`, `""`, or `http://`/`https://`; with `session.trust_env = False` when `proxy == ""`) or `yt_dlp.YoutubeDL({'proxy': proxy, 'quiet': True, 'no_warnings': True, 'socket_timeout': timeout}).urlopen(Request(url, headers=...))` when `_is_socks_proxy(proxy)` is True.
- `xml.etree.ElementTree.fromstring` with namespace-tolerant tag lookup (handling RSS 2.0 `<channel>/<item>`, Atom `<feed>/<entry>`, `itunes:*` namespace, `<media:content>`), HTML tag stripping + `html.unescape` + 240-char truncation for summaries, and `email.utils.parsedate_to_datetime` / ISO fallback for `published_at`.
- `resolve_podcast_input` handling: Apple Podcasts URL → iTunes lookup `https://itunes.apple.com/lookup?id={id}` → `fetch_feed`; direct audio URL → `{"kind": "single_audio", "title": ..., "feed_url": "", "episodes": [single item]}`; otherwise `fetch_feed`.

- [ ] **Step 4: Run test to verify it passes**

Run: `& "D:\BiliSub\.venv\Scripts\python.exe" -m unittest tests.test_podcast -v` (in `D:\BiliSub`)
Expected: PASS (all tests in `TestPodcastParsingAndSearch`)

---

### Task 2: Python Direct Audio Download, `list_episodes` Probe & `main.py` CLI Extensions

**Files:**
- Modify: `D:\BiliSub\core\podcast.py`
- Modify: `D:\BiliSub\core\fetch.py:798-875` (extend `out_dir_for` & `_meta_matches_source`, add `list_episodes`)
- Modify: `D:\BiliSub\main.py:58-226` (add CLI flags & direct-audio branch)
- Test: `D:\BiliSub\tests\test_podcast.py`

**Interfaces:**
- Consumes: Task 1 `core.podcast` functions, `core.fetch._probe_media_streams`, `core.fetch.ensure_audio_file`, `core.fetch.resolve_output_dir`, `core.fetch.resolve_source`
- Produces:
  - `core.podcast.download_direct_audio(audio_url: str, out_dir: Path, meta: dict, download_cfg: dict | None = None, *, http_get=None) -> tuple[Path, str, float]`
  - `core.fetch.list_episodes(raw: str, download_cfg: dict | None = None, *, redirect_resolver=None, http_get=None, ydl_factory=None) -> dict` returning `{"ok": True, "kind": str, "title": str, "default_index": int, "episodes": list[dict]}` where each item has `index`, `title`, `duration_seconds`, `url`, `page`, `audio_url`, `series`, `guid`, `feed_url`, `is_direct_audio`
  - `main.py` CLI subcommands printing single-line UTF-8 JSON to stdout:
    - `python main.py --podcast-search "<query>"` → `{"ok": true, "results": [...]}`
    - `python main.py --podcast-feed "<url>"` → `{"ok": true, "feed": {...}}`
    - `python main.py --list-episodes "<url>"` → `{"ok": true, "kind": ..., "title": ..., "default_index": ..., "episodes": [...]}`
    - Errors on any JSON subcommand: print `{"ok": false, "error": "<sanitized Chinese message>"}` and exit 1
  - `main.py` generation flags: `--direct-audio`, `--title TITLE`, `--series SERIES`, `--feed-url URL`, `--guid GUID`

- [ ] **Step 1: Write failing tests in `D:\BiliSub\tests\test_podcast.py`**

```python
class TestDirectDownloadAndEpisodeProbe(unittest.TestCase):
    def test_download_direct_audio_extensionless_query_url_and_cache_reuse(self) -> None:
        # Spin up a local http.server serving a real tiny ffmpeg-generated mp3 at /download?id=42
        # with Content-Type: audio/mpeg and a 302 redirect from /redirect -> /download?id=42.
        # Verify:
        # 1. File saved as out_dir/audio.mp3 (no .part leftover), duration > 0.
        # 2. meta.json has source_type="podcast", series, title, url, feed_url, guid.
        # 3. Calling download_direct_audio again hits cache without requesting HTTP server again.

    def test_download_direct_audio_cleans_part_file_on_error(self) -> None:
        # Simulate mid-stream RuntimeError; assert no *.part remains in out_dir.

    def test_out_dir_for_podcast_uses_series_and_title(self) -> None:
        out = fetch.out_dir_for({"source_type": "podcast", "series": "6 Minute English", "title": "Why do we procrastinate?"}, Path("/out"))
        self.assertEqual(out, Path("/out") / "6 Minute English" / "Why do we procrastinate_")

    def test_list_episodes_local_and_single_and_bilibili_multip_and_rss(self) -> None:
        # 1. Local existing file -> kind="local", len(episodes)==1.
        # 2. Bilibili URL with 3 parts (mocked pagelist JSON) + ?p=2 -> len(episodes)==3, default_index=2, page=1..3.
        # 3. Bilibili URL with 1 part -> len(episodes)==1.
        # 4. RSS feed URL with 2 episodes -> kind="podcast", len(episodes)==2, is_direct_audio=True.
        # 5. Ordinary YouTube single video URL (no list= param) -> len(episodes)==1 without invoking yt-dlp.
        # 6. Network/proxy error containing user:pass@ -> raises/formats sanitized Chinese message.
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `& "D:\BiliSub\.venv\Scripts\python.exe" -m unittest tests.test_podcast -v` (in `D:\BiliSub`)
Expected: FAIL with `AttributeError` (`download_direct_audio` / `list_episodes` not defined)

- [ ] **Step 3: Implement `download_direct_audio`, `list_episodes`, `out_dir_for` podcast branch, and `main.py` CLI**

Key details:
- In `download_direct_audio`: infer extension from URL path (`AUDIO_DIRECT_EXTS`) else `Content-Type` map (`audio/mpeg` → `.mp3`, `audio/mp4`/`audio/x-m4a`/`audio/aac` → `.m4a`, `audio/ogg` → `.ogg`, `audio/opus` → `.opus`, `audio/wav` → `.wav`, `audio/flac` → `.flac`, fallback `.mp3`). Write to `audio<ext>.part`, replace atomically to `audio<ext>`, cleanup `.part` in `except`, run `_probe_media_streams` + `ensure_audio_file`, write `meta.json` (`source_type: "podcast"`, `platform: "播客"`, `series`, `title`, `duration`, `url`, `feed_url`, `guid`).
- In `fetch._meta_matches_source`: when `source_type == "podcast"`, match by non-empty `guid` or `url`.
- In `fetch.list_episodes`:
  1. Local file → 1 episode (`kind: "local"`).
  2. Apple Podcasts URL / RSS-like URL (`.rss`, `.xml`, `/feed`, `/podcast`, `feeds.`) or direct audio URL → call `podcast.resolve_podcast_input` (if `single_audio` → 1 episode; if `podcast` → map all episodes with `is_direct_audio: True`).
  3. Bilibili (`bilibili.com`, `b23.tv`, `BV...`): expand `b23.tv` if needed, extract `bvid` and optional `?p=k`, call `https://api.bilibili.com/x/player/pagelist?bvid={bvid}` via `podcast._http_get` (respecting `bypass_cn_direct`), map `data` list to `episodes` (`index`, `page`, `title`, `duration_seconds`, `url: https://www.bilibili.com/video/{bvid}?p={i}`) and `default_index = k or 1`.
  4. Playlist URL containing `list=` query param: run `yt_dlp` with `extract_flat: "in_playlist"`, `noplaylist: False` to list entries.
  5. Any other URL: return single-episode placeholder (`len == 1`) immediately so single videos suffer zero extra probe latency.
- In `main.py`: add CLI args (`--podcast-search`, `--podcast-feed`, `--list-episodes`, `--direct-audio`, `--title`, `--feed-url`, `--guid`). For `--direct-audio` in `run_pipeline`: log `[1/5] 读取播客单集信息 ...`, resolve output dir with `source_type="podcast"`, log `[2/5] 下载音频 ...`, call `podcast.download_direct_audio(...)`, then continue unmodified `[3/5]`~`[5/5]`.

- [ ] **Step 4: Run full Python test suite**

Run: `& "D:\BiliSub\.venv\Scripts\python.exe" -m unittest discover -s tests -v` (in `D:\BiliSub`)
Expected: PASS (all existing `test_fetch.py`, `test_local_and_pipeline.py`, and new `test_podcast.py` tests pass)

---

### Task 3: Flutter `Episode` Metadata Matching & `PipelineService` / `AppState` Direct-Audio Wiring

**Files:**
- Modify: `D:\English-learn\app\lib\models.dart:69-92`
- Modify: `D:\English-learn\app\lib\services\library_service.dart:60-96`
- Modify: `D:\English-learn\app\lib\services\pipeline_service.dart:43-74`
- Modify: `D:\English-learn\app\lib\state\app_state.dart:116-128,1028-1130`
- Modify: `D:\English-learn\app\lib\widgets\task_panel.dart:337-376`
- Test: `D:\English-learn\app\test\library_service_test.dart`, `D:\English-learn\app\test\pipeline_service_test.dart`

**Interfaces:**
- Produces:
  - `Episode` optional fields: `final String? sourceUrl; final String? sourceGuid;`
  - `PipelineService.run({required String url, required bool skipTranslate, required bool phone, int? page, bool directAudio = false, String? title, String? series, String? feedUrl, String? guid, required void Function(String line, bool isError) onLog})`
  - `AppState.startTask({required String url, int? page, bool isLocal = false, bool directAudio = false, String? title, String? series, String? feedUrl, String? guid})`
  - `AppState.retryTask()` (re-invokes `startTask` with the stored `taskUrl`, `taskPage`, `taskIsLocal`, `taskDirectAudio`, `taskTitle`, `taskSeries`, `taskFeedUrl`, `taskGuid`)
  - `AppState.findGeneratedEpisode({String? sourceUrl, String? sourceGuid}) -> Episode?`

- [ ] **Step 1: Write failing tests in `library_service_test.dart` and `pipeline_service_test.dart`**

Add tests asserting:
- `LibraryService.scan()` populates `episode.sourceUrl` and `episode.sourceGuid` when `meta.json` contains `url` and `guid`, and leaves them `null` when `meta.json` is absent or malformed JSON.
- `PipelineService.buildArgs(...)` (static helper extracted for unit testing) includes `--direct-audio`, `--title`, `--series`, `--feed-url`, `--guid` when supplied and omits them when null/false, keeping existing args identical.
- `AppState.findGeneratedEpisode(sourceGuid: 'g1')` and `findGeneratedEpisode(sourceUrl: 'https://a/ep.mp3')` return the matching `Episode` or `null`.

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test test/library_service_test.dart test/pipeline_service_test.dart` (in `D:\English-learn\app`)
Expected: FAIL (compile error: `sourceUrl` / `sourceGuid` / `buildArgs` not defined)

- [ ] **Step 3: Implement changes in `models.dart`, `library_service.dart`, `pipeline_service.dart`, `app_state.dart`**

- In `LibraryService._build`: best-effort read `p.join(dir.path, 'meta.json')`, decode JSON map, read trimmed non-empty `url` and `guid`.
- In `PipelineService`: extract `static List<String> buildArgs(...)` and call it from `run(...)`.
- In `AppState`: store `taskDirectAudio`, `taskTitle`, `taskSeries`, `taskFeedUrl`, `taskGuid` so `TaskPanel` retry button re-submits the exact same direct-audio metadata; clear them in `dismissTask()`. Add `findGeneratedEpisode({String? sourceUrl, String? sourceGuid})`.

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test test/library_service_test.dart test/pipeline_service_test.dart` (in `D:\English-learn\app`)
Expected: PASS

---

### Task 4: Flutter Podcast Data Layer — Models, Curated Catalog, Subscription Store & Service Bridge

**Files:**
- Create: `D:\English-learn\app\lib\podcast\podcast_models.dart`
- Create: `D:\English-learn\app\lib\podcast\podcast_catalog.dart`
- Create: `D:\English-learn\app\lib\podcast\podcast_subscription_store.dart`
- Create: `D:\English-learn\app\lib\podcast\podcast_service.dart`
- Test: `D:\English-learn\app\test\podcast\podcast_subscription_store_test.dart`
- Test: `D:\English-learn\app\test\podcast\podcast_service_test.dart`

**Interfaces:**
- Produces:
  - `enum PodcastCategory { all, subscribed, learning, daily, news, techCulture }` with `.label`
  - `class PodcastShow` (`id`, `title`, `author`, `feedUrl`, `artworkUrl`, `category`, `levelTag`, `description`, `isCurated`, `toJson`/`fromJson`)
  - `class PodcastEpisode` (`index`, `guid`, `title`, `audioUrl`, `publishedAt`, `durationSeconds`, `summary`, `showTitle`, `feedUrl`)
  - `class PodcastFeedResult` (`kind`, `show`, `episodes`) where `kind` is `'podcast'` or `'single_audio'`
  - `class ProbeEpisodeItem` (`index`, `title`, `durationSeconds`, `url`, `page`, `audioUrl`, `series`, `guid`, `feedUrl`, `isDirectAudio`)
  - `class ProbeEpisodesResult` (`kind`, `title`, `defaultIndex`, `episodes`)
  - `const List<PodcastShow> curatedPodcastShows` (exact 11 shows & RSS URLs from Spec Section 5.1)
  - `abstract class PodcastSubscriptionStore` + `FilePodcastSubscriptionStore({String? baseDir})` (`load()`, `save(List<PodcastShow>)`)
  - `abstract class PodcastService`:
    - `Future<List<PodcastShow>> searchPodcasts(String query)`
    - `Future<PodcastFeedResult> fetchFeed(String url, {bool forceRefresh = false})`
    - `Future<ProbeEpisodesResult> listEpisodes(String url)`
  - `BiliSubPodcastService({required String bilisubRoot, String? pythonExeOverride, Duration cacheTtl = const Duration(minutes: 10), ProcessRunner? processRunner})`

- [ ] **Step 1: Write failing tests in `test/podcast/podcast_subscription_store_test.dart` and `test/podcast/podcast_service_test.dart`**

Assert:
- `curatedPodcastShows` contains all 11 spec shows with valid `https://` `feedUrl`s across all 4 content categories.
- `FilePodcastSubscriptionStore` saves to `<baseDir>/podcast_subscriptions.json`, reloads identical `PodcastShow` list, and returns empty list on missing/corrupt JSON without throwing.
- `BiliSubPodcastService` (with injected fake `ProcessRunner`):
  - Parses `--podcast-search`, `--podcast-feed`, `--list-episodes` JSON outputs;
  - Caches `fetchFeed` results within `cacheTtl` and bypasses cache when `forceRefresh: true`;
  - Throws `PodcastServiceException` with the backend's Chinese `error` message when `{"ok": false, "error": "..."}` is returned.

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test test/podcast/podcast_subscription_store_test.dart test/podcast/podcast_service_test.dart` (in `D:\English-learn\app`)
Expected: FAIL (missing files)

- [ ] **Step 3: Implement the 4 files in `lib/podcast/`**

- Use exact curated list from Spec 5.1 in `podcast_catalog.dart`.
- In `BiliSubPodcastService`, invoke `pythonExe` with `['-u', 'main.py', flag, input]` and env `PYTHONIOENCODING=utf-8`, `PYTHONUTF8=1`, `workingDirectory: bilisubRoot`, with 25-second timeout. Parse the last JSON line from stdout (tolerant of any stray library notices).

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test test/podcast/podcast_subscription_store_test.dart test/podcast/podcast_service_test.dart` (in `D:\English-learn\app`)
Expected: PASS

---

### Task 5: Flutter `PodcastController` — Discovery State, Race-Safe Feed Loader & Online Audio Preview

**Files:**
- Create: `D:\English-learn\app\lib\podcast\podcast_controller.dart`
- Modify: `D:\English-learn\app\lib\main.dart:103-135`
- Test: `D:\English-learn\app\test\podcast\podcast_controller_test.dart`

**Interfaces:**
- Consumes: Task 4 `PodcastService`, `PodcastSubscriptionStore`, `PodcastShow`, `PodcastEpisode`, `curatedPodcastShows`
- Produces:
  - `abstract class PreviewAudioPlayer` (`Stream<bool> get playingStream`, `Stream<Duration> get positionStream`, `Stream<Duration> get durationStream`, `Stream<bool> get bufferingStream`, `Stream<String> get errorStream`, `Future<void> open(String url, {String? httpProxy})`, `Future<void> play()`, `Future<void> pause()`, `Future<void> seek(Duration position)`, `Future<void> stop()`, `Future<void> dispose()`)
  - `MediaKitPreviewAudioPlayer implements PreviewAudioPlayer` (wraps `media_kit.Player`, sets `http-proxy` property via `NativePlayer` when `httpProxy` is non-empty)
  - `class PodcastController extends ChangeNotifier`:
    - State: `selectedCategory`, `searchQuery`, `searchResults`, `searching`, `searchError`, `subscriptions`, `activeShow`, `activeEpisodes`, `feedLoading`, `feedError`, `previewEpisode`, `previewPlaying`, `previewBuffering`, `previewPosition`, `previewDuration`, `previewError`
    - Methods: `init()`, `setCategory(PodcastCategory)`, `List<PodcastShow> get visibleShows`, `bool isSubscribed(String feedUrl)`, `Future<void> toggleSubscription(PodcastShow show)`, `Future<void> search(String query)`, `void clearSearch()`, `Future<PodcastEpisode?> openShow(PodcastShow show, {bool forceRefresh = false})`, `Future<PodcastEpisode?> resolveExternalUrl(String url)` (returns the single `PodcastEpisode` when the resolved source has only 1 episode / `single_audio` so UI starts generation immediately without asking; otherwise opens the show's episode picker and returns `null`), `void closeShow()`, `Future<void> togglePreview(PodcastEpisode ep, {String? httpProxy})`, `Future<void> seekPreview(Duration pos)`, `Future<void> skipPreviewBy(Duration delta)`, `Future<void> stopPreview()`

- [ ] **Step 1: Write failing tests in `test/podcast/podcast_controller_test.dart`**

Assert:
- `visibleShows` merges curated shows + custom subscriptions without duplicate `feedUrl`s and filters accurately by category including `PodcastCategory.subscribed`.
- `toggleSubscription` adds/removes and persists via fake `PodcastSubscriptionStore`.
- **Race safety**: calling `openShow(showA)` (slow `Completer`) followed by `openShow(showB)` (fast) keeps `activeShow == showB` and ignores `showA`'s late completion.
- `resolveExternalUrl`: returns single `PodcastEpisode` when `fetchFeed` returns `single_audio` or 1 episode; opens `activeShow` + `activeEpisodes` and returns `null` when >1 episodes.
- Preview lifecycle: `togglePreview` opens and plays via fake `PreviewAudioPlayer`, toggling the same episode pauses/resumes, `stopPreview()` clears `previewEpisode` and stops player, player error populates `previewError` without throwing.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/podcast/podcast_controller_test.dart` (in `D:\English-learn\app`)
Expected: FAIL (missing `podcast_controller.dart`)

- [ ] **Step 3: Implement `podcast_controller.dart` and register `PodcastController` in `lib/main.dart`**

- Maintain `_feedRequestSeq` integer incremented on every `openShow`/`resolveExternalUrl`/`closeShow`; discard results when `seq != _feedRequestSeq`.
- In `MediaKitPreviewAudioPlayer.open`, if `httpProxy != null && httpProxy.isNotEmpty`, attempt `(player.platform as NativePlayer).setProperty('http-proxy', httpProxy)` inside try/catch before opening `Media(url)`.
- Register `ChangeNotifierProvider(create: (_) => PodcastController(service: BiliSubPodcastService(bilisubRoot: config.bilisubRoot))..init())` in `BiliSubApp`.

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/podcast/podcast_controller_test.dart` (in `D:\English-learn\app`)
Expected: PASS

---

### Task 6: Flutter Discovery, Unified Episode Picker & Online Preview Bar UI

**Files:**
- Create: `D:\English-learn\app\lib\podcast\presentation\podcast_discover_view.dart`
- Create: `D:\English-learn\app\lib\podcast\presentation\podcast_episodes_view.dart`
- Create: `D:\English-learn\app\lib\podcast\presentation\podcast_preview_bar.dart`
- Test: `D:\English-learn\app\test\podcast\podcast_discover_view_test.dart`
- Test: `D:\English-learn\app\test\podcast\podcast_episodes_view_test.dart`

**Interfaces:**
- Consumes: Task 5 `PodcastController`, Task 3 `AppState.findGeneratedEpisode` & `AppState.startTask`, `AppColors`
- Produces:
  - `PodcastDiscoverView({required ValueChanged<PodcastEpisode> onGenerateEpisode})` — switches automatically between catalog/search grid and `PodcastEpisodesView` when `controller.activeShow != null`, and overlays `PodcastPreviewBar` at bottom when `controller.previewEpisode != null`.
  - `PodcastEpisodesView({required ValueChanged<PodcastEpisode> onGenerateEpisode})`
  - `PodcastPreviewBar()`

- [ ] **Step 1: Write failing widget tests in `test/podcast/podcast_discover_view_test.dart` and `test/podcast/podcast_episodes_view_test.dart`**

Assert:
- `PodcastDiscoverView`: renders curated cards and category chips (`全部`, `我的订阅`, `英语学习`, `每日新闻`, `科技人文`, `日常对话`), filters on chip tap, switches button label to `解析链接` when input starts with `http://` or `https://`, invokes `onGenerateEpisode` directly without opening episode view when external link resolves to 1 episode / `single_audio`, gracefully renders fallback tile when artwork fails.
- `PodcastEpisodesView`: renders episode title/date/duration/summary, filters episodes by local keyword input, displays `已生成 · 去精听` when `AppState.findGeneratedEpisode` matches and opens that `Episode` on tap, displays `生成精听` otherwise and calls `onGenerateEpisode(episode)` on tap, displays `PodcastPreviewBar` when `试听` is tapped and closes it on `×`.

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test test/podcast/podcast_discover_view_test.dart test/podcast/podcast_episodes_view_test.dart` (in `D:\English-learn\app`)
Expected: FAIL (missing presentation widgets)

- [ ] **Step 3: Implement the 3 presentation widgets matching `AppColors` warm cream + sage-green design system**

- Responsive 2~3 column grid via `LayoutBuilder` (`width >= 960 ? 3 : 2` columns).
- Show cards use `Image.network(artworkUrl, errorBuilder: ...)` falling back to a sage-green rounded icon tile with show initials.
- `PodcastEpisodesView` includes `← 返回发现`, show header, `订阅 / 已订阅` button, `刷新` button (`forceRefresh: true`), local keyword filter box, and error state with `重试` + `网络设置` button (calling `app.openNetworkSettings()`).
- `PodcastPreviewBar` renders play/pause, `-10s` / `+10s`, seekable `Slider`, elapsed/total time, `previewError` inline hint when present, and close button (`stopPreview`).

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test test/podcast/podcast_discover_view_test.dart test/podcast/podcast_episodes_view_test.dart` (in `D:\English-learn\app`)
Expected: PASS

---

### Task 7: Pre-Generation `EpisodePickerDialog`, Dual-Tab `HomeView` & Preview-Stop Lifecycle

**Files:**
- Create: `D:\English-learn\app\lib\widgets\episode_picker_dialog.dart`
- Modify: `D:\English-learn\app\lib\widgets\composer.dart:43-290`
- Modify: `D:\English-learn\app\lib\screens\home_view.dart:1-90`
- Modify: `D:\English-learn\app\lib\screens\shell_screen.dart:65-85` (stop preview when leaving `AppView.home`)
- Test: `D:\English-learn\app\test\episode_picker_dialog_test.dart`
- Test: `D:\English-learn\app\test\composer_test.dart`
- Test: `D:\English-learn\app\test\home_view_test.dart` (create)

**Interfaces:**
- Consumes: Task 4 `PodcastService.listEpisodes`, Task 5 `PodcastController`, Task 6 `PodcastDiscoverView`, Task 3 `AppState.startTask` & `findGeneratedEpisode`
- Produces:
  - `Future<ProbeEpisodeItem?> showEpisodePickerDialog(BuildContext context, {required ProbeEpisodesResult result, required AppState app})`
  - `ComposerArea({this.onPickLocalFile, this.onListEpisodes})` (optional probe override for deterministic widget tests; defaults to `context.read<PodcastService>()` / `PodcastController.service`)
  - `HomeView` dual-tab header (`发现音频` default Tab 0, `链接 / 本地导入` Tab 1) using `_PracticeHeader`-style pill + right-side lightweight tab switcher

- [ ] **Step 1: Write failing tests in `test/episode_picker_dialog_test.dart`, `test/composer_test.dart`, and `test/home_view_test.dart`**

Assert:
- `episode_picker_dialog_test.dart`: renders total count, pre-selects `defaultIndex` (e.g. 第 3 集), filters list by keyword or episode number, marks already-generated episodes with `已生成`, returns selected `ProbeEpisodeItem` on `开始生成第 X 集` and `null` on `取消`.
- `composer_test.dart` (keep all existing tests passing + add new cases):
  - Single-episode URL (`listEpisodes` returns 1 item) → no dialog, starts task immediately.
  - Multi-episode Bilibili URL with `?p=3` (not manually edited) → auto-fills `3`, probes on tap `开始生成`, opens `EpisodePickerDialog` with 第 3 集 pre-selected, starts task with chosen episode (`page: 2` when user switches to 第 2 集).
  - Multi-episode Bilibili URL where user manually edited page field to `5` → skips probe and dialog, starts task with `page: 5`.
  - Probe returning network/cookie error → surfaces friendly Chinese error SnackBar/banner without starting `startTask`.
  - Probe returning empty episodes (unsupported flat listing) → falls through straight to `startTask`.
- `home_view_test.dart`:
  - Defaults to `发现音频` tab; switching to `链接 / 本地导入` stops active preview and shows `ComposerArea`;
  - Clicking `生成精听` on a podcast episode stops preview, calls `AppState.startTask(directAudio: true, ...)`, and displays `TaskPanel`; dismissing `TaskPanel` returns to the podcast episodes view at the same show.

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test test/episode_picker_dialog_test.dart test/composer_test.dart test/home_view_test.dart` (in `D:\English-learn\app`)
Expected: FAIL

- [ ] **Step 3: Implement `episode_picker_dialog.dart`, update `composer.dart`, `home_view.dart`, `shell_screen.dart`**

Key details:
- In `_ComposerState`: keep existing `_lastAutoPage` auto-fill logic intact; compute `_pageManuallyEdited => _pageController.text.trim().isNotEmpty && _pageController.text.trim() != _lastAutoPage`. On `_send()` for non-local, non-manual-page URLs: set `_probing = true`, call `listEpisodes(url)`, reset `_probing = false`. If `episodes.length > 1`, await `showEpisodePickerDialog(...)`; if cancelled return; if selected and `isDirectAudio`, call `app.startTask(url: item.audioUrl, directAudio: true, title: item.title, series: item.series, feedUrl: item.feedUrl, guid: item.guid)`, else call `app.startTask(url: item.url, page: item.page)`. If `episodes.length <= 1`, start task directly without dialog.
- In `HomeView`: top bar mirrors `_PracticeHeader` (`听力精听 · 音频发现` / `听力精听 · 本地生成`) + right-side tabs (`发现音频`, `链接 / 本地导入`). When `app.phase != TaskPhase.idle` on Tab 0, show `TaskPanel` centered/prominently; once dismissed (`TaskPhase.idle`), Tab 0 resumes showing `PodcastDiscoverView` (preserving `PodcastController.activeShow`).
- Stop preview (`podcastController.stopPreview()`) whenever: switching tabs in `HomeView`, leaving `AppView.home` in `ShellScreen` (including opening `StudyScreen`), or starting any generation task.
- Make sure any existing widget tests (`shell_test.dart`, `widget_test.dart`, etc.) provide `PodcastController` in their test harness if they mount `HomeView`/`ShellScreen`, or make `HomeView` read `PodcastController` cleanly (`context.read<PodcastController?>()` fallback when mounted standalone in legacy tests).

- [ ] **Step 4: Run full verification across BOTH repositories**

Run in `D:\BiliSub`:
- `& "D:\BiliSub\.venv\Scripts\python.exe" -m unittest discover -s tests -v`
Run in `D:\English-learn\app`:
- `flutter analyze`
- `flutter test`
Expected: 0 analyzer issues, 100% Python and Flutter tests PASS.
