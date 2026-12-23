# Personal Cloud Sync & Mobile Review Web Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build and test a lightweight FastAPI personal cloud service (`app/cloud/`) with mobile review web UI and integrate one-click cloud backup/restore + episode push into the `English-learn` Flutter desktop app.

**Architecture:** PC remains the primary source of truth. The desktop app uploads `AppBackupService` `.zip` snapshots and selected listening episodes to a single-process FastAPI service on the user's Ubuntu ECS (port `8765`, systemd + venv). The server authenticates requests via Bearer token or signed `HttpOnly` cookie, atomically retains backup history and extracted JSON snapshots, streams episode audio with HTTP `Range`, and serves a zero-build mobile review web app directly from those snapshots.

**Tech Stack:** Python 3.11+ (FastAPI, Uvicorn, python-multipart, pytest, httpx), vanilla HTML/CSS/ES6 JS, Flutter/Dart 3.14 (`dart:io` `HttpClient`, `crypto`, `flutter_secure_storage`).

**Spec:** `docs/superpowers/specs/2026-12-23-cloud-sync-mobile-review-design.md`

## Global Constraints

- Python 3.11+ compatible; minimal server dependencies (`fastapi`, `uvicorn[standard]`, `python-multipart`).
- Zero new `pubspec.yaml` dependencies in Flutter app; reuse `dart:io`, `crypto`, `JsonStateFile`, `SecretStore`, and `AppBackupService`.
- Backup ZIP format stays `english-learn-full-backup` v1 (`maxArchiveBytes = 150 MiB`, per-entry `100 MiB`).
- Never store cloud tokens in `config.json` or `cloud_sync.json`; never commit `.env`, `cloud/.venv/`, or `cloud/data/`.
- Desktop HTTP calls to the user's personal cloud server default to `DIRECT` (bypass overseas download proxy).
- All pytest tests, `flutter analyze`, and Flutter tests must pass.

## Review Focus

- **ZIP path traversal / oversized archive upload:** Uploading a ZIP containing `../evil.txt` or missing/invalid `manifest.json` must be rejected with HTTP `400` without touching existing `latest.zip` or `snapshot/` (tested in Task 1 & Task 2).
- **Empty cloud state (before first backup):** Calling `/api/status`, `/api/backup/latest`, `/api/review/overview`, `/api/review/vocabulary`, and `/api/review/wrong-book` before any backup is uploaded must return clean empty JSON (or `404` for `/api/backup/latest`), never `500` (tested in Task 2).
- **Unauthenticated & brute-force access:** Missing/wrong Bearer token or tampered session cookie must return `401` on every protected endpoint (including audio streaming); repeated failed logins must trigger HTTP `429` (tested in Task 2).
- **Audio HTTP `Range` seeking & invalid ranges:** Mobile `<audio>` sends `Range: bytes=0-1023` and mid-file byte ranges; server must return `206 Partial Content` with exact `Content-Range` and `Accept-Ranges: bytes`, and `416` on out-of-bounds ranges (tested in Task 3).
- **Desktop sync resilience & token security:** Saving cloud settings must keep the token only in `SecretStore` (never in `cloud_sync.json`), normalize URLs cleanly, reject non-`http`/`https` schemes, and show clear errors on `401` or network failure without corrupting local state (tested in Task 5 & Task 6).

---

### Task 1: Cloud Service Config, Auth & Atomic Storage Core

**Files:**
- Create: `app/cloud/requirements.txt`
- Create: `app/cloud/requirements-dev.txt`
- Create: `app/cloud/server/__init__.py`
- Create: `app/cloud/server/config.py`
- Create: `app/cloud/server/auth.py`
- Create: `app/cloud/server/storage.py`
- Modify: `app/.gitignore` (add `/cloud/.venv/`, `/cloud/data/`, `/cloud/.env`, `/cloud/**/__pycache__/`)
- Test: `app/cloud/tests/__init__.py`
- Test: `app/cloud/tests/test_storage_and_auth.py`

**Interfaces:**
- Produces:
  - `CloudSettings.from_env() -> CloudSettings` (`token: str`, `data_dir: Path`, `max_backups: int`, `max_backup_bytes: int`, `max_episode_bytes: int`)
  - `verify_bearer_token(header: str | None, expected_token: str) -> bool`
  - `create_session_cookie(token: str, now: int | None = None, ttl_seconds: int = 2592000) -> str`
  - `verify_session_cookie(cookie: str | None, token: str, now: int | None = None) -> bool`
  - `LoginRateLimiter(max_failures: int = 10, window_seconds: int = 300)` with `is_blocked(key: str) -> bool`, `record_failure(key: str) -> None`, `reset(key: str) -> None`
  - `CloudStorage(data_dir: Path, max_backups: int = 10, max_backup_bytes: int = 150*1024*1024, max_episode_bytes: int = 200*1024*1024)` with:
    - `save_backup(zip_bytes: bytes) -> dict`
    - `get_latest_backup_meta() -> dict | None`
    - `get_latest_backup_path() -> Path | None`
    - `read_overview() -> dict`
    - `read_vocabulary(query: str = "", source_type: str = "all") -> dict`
    - `read_wrong_book(status: str = "active", exam_type: str = "all") -> dict`
    - `save_episode(episode_id: str, meta: dict, sentences: list[dict], audio_filename: str, audio_bytes: bytes) -> dict`
    - `list_episodes() -> list[dict]`
    - `get_episode(episode_id: str) -> dict | None`
    - `get_episode_audio_path(episode_id: str) -> tuple[Path, str] | None`
    - `delete_episode(episode_id: str) -> bool`
    - `storage_usage_bytes() -> int`

- [ ] **Step 1: Update `.gitignore` and create `requirements.txt` / `requirements-dev.txt`**

Add `/cloud/.venv/`, `/cloud/data/`, `/cloud/.env` to `app/.gitignore`. Pin minimal runtime deps in `app/cloud/requirements.txt` (`fastapi>=0.115.0,<1.0.0`, `uvicorn[standard]>=0.32.0,<1.0.0`, `python-multipart>=0.0.12,<1.0.0`) and test deps in `app/cloud/requirements-dev.txt` (`pytest>=8.0.0`, `httpx>=0.27.0`).

- [ ] **Step 2: Write failing unit tests in `app/cloud/tests/test_storage_and_auth.py`**

Tests covering:
- `test_session_cookie_roundtrip_and_tamper_rejection`
- `test_login_rate_limiter_blocks_after_threshold_and_resets`
- `test_save_backup_validates_extracts_and_prunes_history` (saves 4 backups with `max_backups=2`, asserts `latest_meta` counts, extracted `snapshot/reading.json`, and only 2 history files remain)
- `test_save_backup_rejects_path_traversal_and_invalid_manifest_without_corrupting_latest` (Review Focus)
- `test_review_queries_handle_empty_state_and_filter_saved_words_and_wrong_book` (verifies `savedWords` search/source filter, `annotations`, `wrongBook` joined with `aiExplanations` by `questionKey`, `check_ins.json` v2 and legacy list)
- `test_episode_save_list_get_delete_and_reject_invalid_id`

- [ ] **Step 3: Run pytest to verify failure**

Run: `pytest app/cloud/tests/test_storage_and_auth.py -v`
Expected: FAIL (`ModuleNotFoundError`)

- [ ] **Step 4: Implement `config.py`, `auth.py`, and `storage.py`**

Implement constant-time HMAC auth, sliding-window rate limiter, atomic ZIP validation/extraction with `os.replace`, episode ID regex validation (`^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$`), and review data readers matching `ReadingBackupDocument`, `PracticeBackupDocument`, `CheckInStore`, and `ListeningProgressService` schemas.

- [ ] **Step 5: Run pytest to verify pass**

Run: `pytest app/cloud/tests/test_storage_and_auth.py -v`
Expected: PASS

---

### Task 2: Cloud FastAPI Application, Auth Routes, Backup & Review Endpoints

**Files:**
- Create: `app/cloud/server/app.py`
- Create: `app/cloud/main.py`
- Test: `app/cloud/tests/test_api_backup_and_review.py`

**Interfaces:**
- Consumes: `CloudSettings`, `CloudStorage`, `verify_bearer_token`, `create_session_cookie`, `verify_session_cookie`, `LoginRateLimiter` from Task 1.
- Produces:
  - `create_app(settings: CloudSettings | None = None) -> FastAPI`
  - Endpoints:
    - `GET /api/health`
    - `POST /api/auth/login`, `POST /api/auth/logout`, `GET /api/auth/me`
    - `GET /api/status`
    - `POST /api/backup`, `GET /api/backup/latest`
    - `GET /api/review/overview`, `GET /api/review/vocabulary`, `GET /api/review/wrong-book`

- [ ] **Step 1: Write failing API tests in `app/cloud/tests/test_api_backup_and_review.py`**

Tests using FastAPI `TestClient`:
- `test_health_is_public_while_protected_routes_require_auth` (Review Focus)
- `test_cookie_login_logout_and_rate_limit_429` (Review Focus)
- `test_empty_cloud_status_and_review_endpoints_return_clean_empty_state` (Review Focus)
- `test_backup_upload_download_roundtrip_and_review_endpoints_populate` (uploads valid ZIP via Bearer token, downloads `/api/backup/latest` verifying identical bytes & `X-Backup-Sha256`, verifies `/api/review/overview`, `/api/review/vocabulary`, `/api/review/wrong-book`)
- `test_invalid_backup_upload_returns_400_preserving_previous_backup` (Review Focus)

- [ ] **Step 2: Run pytest to verify failure**

Run: `pytest app/cloud/tests/test_api_backup_and_review.py -v`
Expected: FAIL

- [ ] **Step 3: Implement `app/cloud/server/app.py` and `app/cloud/main.py`**

Implement `create_app`, dependency `require_auth`, backup raw/multipart upload handling with size enforcement, review routes, and Uvicorn entrypoint `app/cloud/main.py`.

- [ ] **Step 4: Run pytest to verify pass**

Run: `pytest app/cloud/tests/test_api_backup_and_review.py -v`
Expected: PASS

---

### Task 3: Episode Push API, HTTP Range Audio Streaming & Mobile Review Web UI

**Files:**
- Modify: `app/cloud/server/app.py` (add episode routes + static web serving)
- Create: `app/cloud/static/index.html`
- Create: `app/cloud/static/styles.css`
- Create: `app/cloud/static/app.js`
- Test: `app/cloud/tests/test_api_episodes_and_web.py`

**Interfaces:**
- Consumes: `CloudStorage` episode methods and `require_auth` from Tasks 1–2.
- Produces:
  - `GET /api/episodes`
  - `POST /api/episodes/{episode_id}` (multipart fields: `meta`, `sentences`, `audio`)
  - `GET /api/episodes/{episode_id}`
  - `GET /api/episodes/{episode_id}/audio` (supports `Range: bytes=start-end`, returns `206` with `Content-Range`, `Accept-Ranges: bytes`, `416` on invalid range)
  - `DELETE /api/episodes/{episode_id}`
  - `GET /` (serves mobile review SPA `index.html`) and `/static/*`

- [ ] **Step 1: Write failing tests in `app/cloud/tests/test_api_episodes_and_web.py`**

Tests covering:
- `test_episode_push_list_detail_and_delete_flow`
- `test_episode_audio_requires_auth_and_supports_http_range_seeking` (Review Focus: `401` without auth, `200` full, `206` partial `bytes=0-9` and `bytes=10-19`, `416` out-of-range)
- `test_episode_push_rejects_invalid_id_and_unsupported_audio_ext`
- `test_web_root_and_static_assets_serve_correctly`

- [ ] **Step 2: Run pytest to verify failure**

Run: `pytest app/cloud/tests/test_api_episodes_and_web.py -v`
Expected: FAIL

- [ ] **Step 3: Implement episode routes & HTTP Range audio streaming in `app/cloud/server/app.py`**

Implement clean Range parser supporting `bytes=start-end`, `bytes=start-`, and `bytes=-suffix`, streaming in chunks without loading large audio files into memory.

- [ ] **Step 4: Build responsive Mobile Review Web UI (`index.html`, `styles.css`, `app.js`)**

Implement clean mobile-first UI (matching English-learn warm editorial aesthetic, light/dark toggle):
- Token login screen when `/api/auth/me` returns `401`.
- Bottom tab navigation (4 tabs):
  1. **概览**：打卡天数/近 28 天打卡格、累计精听时长、生词数、待复习错题数、上次同步时间与云端占用空间。
  2. **生词**：搜索框 + 来源筛选（全部/精听/阅读/练习）+ **闪卡遮义模式**（点击单卡展开音标/释义/例句/笔记）+ 短语笔记子视图。
  3. **错题**：待复习/已掌握筛选 + 展示题号/科目标签/错次/上次作答/个人笔记 + 展开安全转义的 AI 讲解 Markdown。
  4. **精听**：已推送列表（显示时长、句数、体积、删除按钮）+ 内置同步播放器（逐句高亮跟随、点击句子跳转、单句循环、英文/中英/盲听模式、0.75x–1.5x 倍速、难句筛选）。

- [ ] **Step 5: Run full cloud pytest suite**

Run: `pytest app/cloud/tests -v`
Expected: ALL PASS

---

### Task 4: Ubuntu Server Deployment Scripts & Documentation

**Files:**
- Create: `app/cloud/deploy/install.sh`
- Create: `app/cloud/deploy/english-learn-cloud.service`
- Create: `app/cloud/deploy/README.md`

**Interfaces:**
- Produces: Idempotent install/upgrade script for Ubuntu 26.04 (`/opt/english-learn-cloud`, Python `.venv`, Aliyun PyPI mirror with fallback, auto-generated `ENGLISH_LEARN_CLOUD_TOKEN` in `.env` with `chmod 600`, systemd unit with `MemoryMax=512M` and port `8765`).

- [ ] **Step 1: Create `english-learn-cloud.service`, `install.sh`, and `deploy/README.md`**

Ensure `install.sh` uses `set -euo pipefail`, preserves existing `.env` token on re-runs (upgrade-safe), prints the masked/full one-time setup info clearly on first install, and verifies `http://127.0.0.1:8765/api/health`.

- [ ] **Step 2: Validate shell script syntax & review unit file**

Verify LF line endings in `install.sh` and `english-learn-cloud.service` (critical because developing on Windows!).

---

### Task 5: Flutter Desktop Cloud Sync Store & HTTP Service

**Files:**
- Modify: `app/lib/services/secret_store.dart` (add `const cloudSyncTokenSecretKey = 'cloud-sync-token';`)
- Create: `app/lib/services/cloud_sync_store.dart`
- Create: `app/lib/services/cloud_sync_service.dart`
- Test: `app/test/cloud_sync_store_test.dart`
- Test: `app/test/cloud_sync_service_test.dart`

**Interfaces:**
- Consumes: `SecretStore`, `JsonStateFile`, `AppPaths`, `Episode`, `Sentence`.
- Produces:
  - `CloudSyncSettings` (`serverUrl`, `hasToken`, `lastBackupAt`, `lastBackupSha256`, `lastBackupSizeBytes`)
  - `CloudSyncStore({String? baseDir, SecretStore? secretStore})` with `load()`, `save({required String serverUrl, String? token, bool clearToken = false})`, `readToken()`, `recordBackupSuccess({required DateTime syncedAt, required String sha256, required int sizeBytes})`
  - `normalizeCloudServerUrl(String raw) -> String` (validates `http://` or `https://`, strips trailing `/`, throws `FormatException` otherwise)
  - `deriveCloudEpisodeId(String series, String folder) -> String` (`ep-<12-hex-sha1>`)
  - `CloudSyncService({HttpClient Function()? httpClientFactory})` with:
    - `testConnection({required String serverUrl, required String token}) -> Future<CloudStatus>`
    - `uploadBackup({required String serverUrl, required String token, required Uint8List zipBytes}) -> Future<CloudBackupMeta>`
    - `downloadLatestBackup({required String serverUrl, required String token}) -> Future<Uint8List>`
    - `listEpisodes({required String serverUrl, required String token}) -> Future<List<CloudEpisodeSummary>>`
    - `pushEpisode({required String serverUrl, required String token, required Episode episode, required List<Sentence> sentences, Set<int> starredIndices = const {}}) -> Future<CloudEpisodeSummary>`
    - `deleteEpisode({required String serverUrl, required String token, required String episodeId}) -> Future<void>`

- [ ] **Step 1: Write failing unit tests in `app/test/cloud_sync_store_test.dart` and `app/test/cloud_sync_service_test.dart`**

Tests covering:
- Token stays only in `SecretStore`, never written to `cloud_sync.json` (Review Focus)
- URL validation rejects `ftp://`, empty, missing host; normalizes trailing `/` (Review Focus)
- `deriveCloudEpisodeId` produces stable ASCII ID matching `^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$` for Chinese/special characters
- Local `HttpServer` loopback tests for `testConnection`, `uploadBackup`, `downloadLatestBackup`, `pushEpisode` (multipart verification), `deleteEpisode`, and `401` / error propagation (Review Focus)

- [ ] **Step 2: Run Flutter tests to verify failure**

Run: `flutter test test/cloud_sync_store_test.dart test/cloud_sync_service_test.dart`
Expected: FAIL

- [ ] **Step 3: Implement `secret_store.dart` constant, `cloud_sync_store.dart`, and `cloud_sync_service.dart`**

Configure `HttpClient` with `findProxy = (_) => 'DIRECT'` by default so user's overseas proxy never breaks domestic ECS sync; use streaming/multipart body builder for episode uploads and clear Chinese `CloudSyncException` messages.

- [ ] **Step 4: Run Flutter tests to verify pass**

Run: `flutter test test/cloud_sync_store_test.dart test/cloud_sync_service_test.dart`
Expected: PASS

---

### Task 6: Flutter Desktop UI Integration (Profile Cloud Sync Card + Study Push Button)

**Files:**
- Create: `app/lib/widgets/cloud_sync_card.dart`
- Modify: `app/lib/screens/profile_view.dart` (mount `CloudSyncCard` wired to existing `AppBackupService` / `ReadingController` / `PracticeController` / `PodcastController`)
- Modify: `app/lib/widgets/study/study_header.dart` (add optional `pushingCloud`, `onPushCloud` action button)
- Modify: `app/lib/screens/study_screen.dart` (wire `onPushCloud` using `CloudSyncStore` + `CloudSyncService`)
- Test: `app/test/cloud_sync_ui_test.dart`

**Interfaces:**
- Consumes: `CloudSyncStore`, `CloudSyncService`, `AppBackupService`, `StudyHeader`.
- Produces: User-facing Cloud Sync card in `ProfileView` and "推送手机" action button in `StudyHeader` / `StudyScreen`.

- [ ] **Step 1: Write failing widget tests in `app/test/cloud_sync_ui_test.dart`**

Tests covering:
- `CloudSyncCard` saves server URL & token, invokes test connection, triggers upload backup and restore backup (confirming danger dialog before restore)
- `StudyHeader` renders "推送手机" button when `onPushCloud != null` and disables with loading indicator while `pushingCloud == true`

- [ ] **Step 2: Run widget test to verify failure**

Run: `flutter test test/cloud_sync_ui_test.dart`
Expected: FAIL

- [ ] **Step 3: Implement `cloud_sync_card.dart`, wire into `profile_view.dart`, `study_header.dart`, and `study_screen.dart`**

Match existing `SettingsCard` / `SoftActionButton` / `AppButton` design system and theme tokens (`AppColors`), with clean accessibility labels and tooltips.

- [ ] **Step 4: Run verification suite (`flutter analyze` + Flutter tests + Python pytest)**

Run:
- `pytest app/cloud/tests -v`
- `flutter analyze`
- `flutter test`
Expected: Zero analysis issues, all tests pass.
