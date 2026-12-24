# Android Native App & Multi-User Cloud Sync Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a dedicated native Android Flutter app (`app/mobile/`) for Listening and Reading with account+password registration/login, upgrade the Alibaba Cloud FastAPI backend (`app/cloud/`) to multi-user SQLite with bidirectional LWW sync and demo seeding, and update the Windows desktop app (`app/lib/`) to share the same account login and bidirectional sync.

**Architecture:** Three coordinated deliverables in `d:\English-learn\app`: (1) `cloud/` upgraded to a single-process FastAPI + SQLite (`cloud.db`) multi-user server with per-user file isolation, shared read-only demo listening episode, 1-article registration seeding, and LWW reading/listening merge endpoints; (2) `mobile/` created as an independent Android-only Flutter app with per-user `sqflite` storage, bundled offline dictionary (`offline_dict.sqlite.gz`), content-addressed local audio cache, pure-Dart on-device URL article fetcher, and true lock-screen background playback via `audio_service` + `just_audio`; (3) Windows desktop `lib/` cloud sync module upgraded to username/password login, account-binding guard, bidirectional reading/listening sync, and post-backup-restore reconciliation.

**Tech Stack:** Python 3.14 + FastAPI + Uvicorn + stdlib `sqlite3`/`hashlib.scrypt` (`app/cloud/`); Flutter 3.50 + Android SDK 36 + `just_audio` + `audio_service` + `audio_session` + `sqflite` + `flutter_secure_storage` + `html` + `provider` (`app/mobile/`); Flutter Windows + Drift + `dart:io` `HttpClient` (`app/lib/`).

**Spec:** [2026-12-24-android-app-and-multiuser-cloud-design.md](file:///d:/English-learn/app/docs/superpowers/specs/2026-12-24-android-app-and-multiuser-cloud-design.md)

## Global Constraints

- Target server is Ubuntu 26.04.1 LTS (Python 3.14.4, 2 vCPU / 2 GiB RAM + 2 GiB Swap, 40 GiB ESSD, pay-by-traffic 5 Mbps, no GPU); Python dependencies must stay pure-Python or prebuilt wheels (no C compilation on 3.14), no external DB servers.
- Passwords must be stored only as salted `hashlib.scrypt` hashes; session bearer tokens stored server-side only as SHA-256 hashes and client-side only in OS secure storage (Android Keystore / Windows Credential Manager).
- Android app targets Android only (`applicationId: com.englishlearn.mobile`, app name `English Learn`), no Exam Practice (`practice`) UI, default server URL `http://47.93.63.138:8765` (editable), cleartext HTTP allowed for IP deployment, signed with persistent external keystore `d:\English-learn\android-keystore\english-learn-release.jks` (`android/key.properties` gitignored).
- New registered accounts automatically receive exactly **1 curated English sample reading article** (owned by user) and see **1 shared read-only public demo listening episode** (`demo-welcome`, exempt from quota, non-deletable by users, per-user progress tracked independently).
- Mobile URL article import must run strictly on-device in Dart (`package:html`), consuming zero ECS traffic and exposing zero server SSRF surface.
- Android audio playback must support true background & lock-screen playback with notification media controls (play/pause/prev sentence/next sentence) and local offline audio caching.
- Existing Windows desktop build (`win32`, `window_manager`, `media_kit_libs_windows_audio`) and all existing desktop tests must remain intact and passing.
- Shell scripts in `cloud/deploy/` must use LF line endings.

## Review Focus

1. **Cross-user access & shared demo deletion**: User B requesting/deleting User A's episode or attempting `DELETE /api/episodes/demo-welcome` must return `404`/`403` without leaking metadata or touching disk files (tested in Task 2).
2. **Tombstone resurrection under stale offline sync**: Soft-deleting an article/word/annotation at `T2` followed by an offline client syncing an older copy from `T1 < T2` must preserve `deletedAt` and propagate deletion back to the stale client (tested in Task 2 and Task 4).
3. **Account switching isolation on Android & Desktop**: Switching accounts on Android must open a separate `mobile_local_<userId>.db` with zero leaked records; switching accounts on Desktop when `boundUserId` differs must block silent merge until explicit confirmation (tested in Task 3 and Task 7).
4. **Partial or corrupted audio cache download**: A truncated or SHA-256-mismatched download on Android must remove the temp file and never leave a broken cached file behind (tested in Task 4).
5. **Quota auto-pruning & global free-disk floor**: Uploading a backup near a regular user's 300 MB quota must prune oldest rolling backups before rejecting, and hitting the quota or `< 3 GiB` free-disk floor must return `413`/`507` without corrupting existing `latest.zip` or SQLite state (tested in Task 2).

---

### Task 1: Multi-User Cloud SQLite Store, Auth, Quota Config & Demo Seed Assets

**Files:**
- Modify: `d:\English-learn\app\cloud\server\config.py`
- Modify: `d:\English-learn\app\cloud\server\auth.py`
- Create: `d:\English-learn\app\cloud\server\db.py`
- Create: `d:\English-learn\app\cloud\server\seed_data.py`
- Create: `d:\English-learn\app\cloud\demo\demo-welcome\meta.json`
- Create: `d:\English-learn\app\cloud\demo\demo-welcome\subtitles.json`
- Create: `d:\English-learn\app\cloud\demo\demo-welcome\audio.mp3` (synthesized clear 25–35s spoken English clip matching `subtitles.json`)
- Test: `d:\English-learn\app\cloud\tests\test_db_and_auth.py`

**Interfaces:**
- Consumes: Python stdlib `sqlite3`, `hashlib.scrypt`, `secrets`, `hmac`; existing `cloud/server/config.py` & `auth.py`.
- Produces:
  - `CloudSettings` fields: `data_dir`, `shared_demo_dir`, `allow_register` (`True`), `invite_code` (`""`), `max_users` (`50`), `min_free_disk_mb` (`3072`), `admin_users` (`frozenset[str]`), `user_quota_bytes` (`300 * 1024 * 1024`), `admin_quota_bytes` (`5 * 1024 * 1024 * 1024`), `user_max_backups` (`3`), `admin_max_backups` (`10`), `max_backup_bytes`, `max_episode_bytes`, `host`, `port`, `legacy_token` (optional, used only by CLI migration).
  - `hash_password(password: str) -> str`, `verify_password(password: str, stored_hash: str) -> bool`, `generate_session_token() -> tuple[str, str]` (returns `(raw_token, sha256_hex)`), `hash_session_token(raw_token: str) -> str`, `extract_bearer_token(header: str | None) -> str | None`, `SlidingRateLimiter(max_attempts: int, window_seconds: int)`.
  - `CloudDatabase(db_path: Path)` with methods: `create_user(...) -> dict`, `authenticate_user(username, password) -> dict | None`, `get_user(user_id) -> dict | None`, `get_user_by_username(username) -> dict | None`, `count_users() -> int`, `set_user_role_and_quota(user_id, role, quota_bytes, max_backups) -> dict`, `create_session(user_id, device_name, ttl_seconds) -> dict`, `resolve_session(raw_token) -> dict | None`, `revoke_session(raw_token) -> None`, `change_password(user_id, old_password, new_password, keep_token_hash) -> dict`, `sync_reading(user_id, payload) -> dict`, `sync_listening(user_id, payload) -> dict`, `upsert_episode(user_id, meta) -> dict`, `list_episodes(user_id) -> list[dict]`, `get_episode(user_id, episode_id) -> dict | None`, `soft_delete_episode(user_id, episode_id) -> bool`.
  - `build_sample_article_for_user(now_iso: str) -> dict` in `seed_data.py`.

- [ ] **Step 1: Write failing tests in `cloud/tests/test_db_and_auth.py`**
  - `test_password_scrypt_roundtrip_and_wrong_password_rejected`: verifies `hash_password` / `verify_password` with distinct random salts.
  - `test_register_seeds_one_sample_article_and_respects_admin_and_max_users`: registers normal user (role `user`, 300 MB quota, 3 backups, exactly 1 seeded sample article in `user_articles`), duplicate username (case-insensitive) raises conflict, admin user in `admin_users` gets `admin` role + 5 GiB quota + 10 backups.
  - `test_session_lifecycle_and_change_password_revokes_other_sessions`: creates 2 sessions, verifies `resolve_session`, changes password keeping current session, verifies other session is revoked and old password fails.
  - `test_lww_reading_sync_merges_and_preserves_tombstones`: upserts article/word/annotation/progress, verifies newer `updatedAt` wins, older stale record cannot resurrect a newer `deletedAt` tombstone, `completedAt` is preserved, and `since` cursor filters returned rows.
  - `test_lww_listening_sync_monotonic_max_reached_and_completed`: merges two listening progress payloads, verifying `maxReachedIndex` and `listenedSeconds` take max, `completed` is ORed, and `positionMs` follows newer `updatedAt`.

- [ ] **Step 2: Run failing tests**
  - Run: `d:\English-learn\app\cloud\.venv\Scripts\python.exe -m pytest d:\English-learn\app\cloud\tests\test_db_and_auth.py -v`
  - Expected: FAIL (`ImportError` / missing `db.py` and functions).

- [ ] **Step 3: Implement `config.py`, `auth.py`, `seed_data.py`, `db.py`, and generate `cloud/demo/demo-welcome/`**
  - Update `config.py` with multi-user settings & defaults from spec.
  - Update `auth.py` with `hashlib.scrypt` password helpers, SHA-256 session token helpers, and `SlidingRateLimiter`.
  - Create `seed_data.py` loading 1 curated English article (from `assets/reading/samples/science-sleep.md` content embedded cleanly as a constant so `cloud/` stays self-contained on ECS).
  - Create `db.py` implementing WAL-mode SQLite schema and all user/session/sync/episode methods with thread-safe connection management.
  - Generate `cloud/demo/demo-welcome/audio.mp3` (clear spoken English welcome/learning clip ~25–30s via Windows SAPI / PowerShell speech synthesis converted or WAV/MP3) alongside `meta.json` and matching bilingual `subtitles.json` (6–8 sentences with exact `start`/`end`/`en`/`zh`).

- [ ] **Step 4: Run tests and verify pass**
  - Run: `d:\English-learn\app\cloud\.venv\Scripts\python.exe -m pytest d:\English-learn\app\cloud\tests\test_db_and_auth.py -v`
  - Expected: All tests PASS.

- [ ] **Step 5: Commit Task 1**
  - `git -C d:\English-learn\app add cloud/server/config.py cloud/server/auth.py cloud/server/db.py cloud/server/seed_data.py cloud/demo/ cloud/tests/test_db_and_auth.py`
  - `git -C d:\English-learn\app commit -m "feat(cloud): add multi-user SQLite store, scrypt auth, LWW sync engine, and demo seed assets"`

---

### Task 2: Multi-User Cloud FastAPI Routes, Per-User Storage/Quota, Migration CLI & Deployment Scripts

**Files:**
- Modify: `d:\English-learn\app\cloud\server\storage.py`
- Modify: `d:\English-learn\app\cloud\server\app.py`
- Modify: `d:\English-learn\app\cloud\main.py`
- Modify: `d:\English-learn\app\cloud\deploy\install.sh` (LF endings)
- Create: `d:\English-learn\app\cloud\deploy\migrate_v1.py`
- Modify: `d:\English-learn\app\cloud\static\index.html`
- Modify: `d:\English-learn\app\cloud\static\app.js`
- Modify: `d:\English-learn\app\cloud\tests\test_api_backup_and_review.py`
- Modify: `d:\English-learn\app\cloud\tests\test_api_episodes_and_web.py`
- Modify: `d:\English-learn\app\cloud\tests\test_storage_and_auth.py`

**Interfaces:**
- Consumes: `CloudSettings`, `CloudDatabase`, `SlidingRateLimiter`, `extract_bearer_token` from Task 1.
- Produces:
  - HTTP API contract (JSON, Bearer `Authorization: Bearer <token>` or `el_cloud_session` cookie):
    - `GET /api/health` -> `{status, version, allowRegister, inviteCodeRequired}`
    - `POST /api/auth/register` -> `{user, accessToken, expiresAt}`
    - `POST /api/auth/login` -> `{user, accessToken, expiresAt}`
    - `POST /api/auth/logout`, `GET /api/auth/me`, `POST /api/auth/change-password`
    - `POST /api/sync/reading` -> `{articles, progress, annotations, savedWords, aiCache, serverTime}`
    - `POST /api/sync/listening` -> `{progress, serverTime}`
    - `GET /api/episodes` -> `{episodes: [...]} ` (includes `demo-welcome` with `isDemo: true`)
    - `POST /api/episodes/{id}` (multipart `audio`, `subtitles`, `meta`), `GET /api/episodes/{id}`, `GET /api/episodes/{id}/audio` (`Range` + `ETag`), `DELETE /api/episodes/{id}` (`403` for `demo-*`)
    - `POST /api/backup` (multipart `file` -> validates ZIP, auto-prunes old backups, enforces quota + free disk floor, saves per-user backup, and LWW-merges `reading.json` & `state/listening_progress.json` into SQLite), `GET /api/backup/latest`
    - `GET /api/status` -> `{user, backup, episodeCount, storageUsageBytes, storageQuotaBytes, articleCount, savedWordCount}`
  - CLI: `python3 /opt/english-learn-cloud/deploy/migrate_v1.py --data-dir /opt/english-learn-cloud/data --username <owner> --grant-admin`

- [ ] **Step 1: Write failing API & migration tests covering all endpoints and Review Focus items 1, 2, 5**
  - Update `test_api_backup_and_review.py`: test `/api/health`, `/api/auth/register` (with invite code & max users & rate limit), `/api/auth/login`, `/api/auth/me`, `/api/auth/change-password`, `/api/sync/reading` (including Review Focus #2 stale-sync tombstone preservation), `/api/sync/listening`, `/api/backup` LWW merge preserving mobile-added articles/words, and Review Focus #5 (auto-pruning older rolling backups near quota, `413` on quota exceeded, `507` on low free disk without corrupting `latest.zip`).
  - Update `test_api_episodes_and_web.py`: test shared read-only `demo-welcome` visible to newly registered users with `isDemo: true`, `ETag` + `Range` 206/416 streaming, Review Focus #1 (User B gets `404` on User A's episode and `403` on `DELETE /api/episodes/demo-welcome`), and per-user episode quota enforcement.
  - Update `test_storage_and_auth.py`: test `migrate_v1.py` safely moving legacy `backups/` & `episodes/` into a named user's directory and granting admin quota without touching other users.

- [ ] **Step 2: Run tests to verify failure**
  - Run: `d:\English-learn\app\cloud\.venv\Scripts\python.exe -m pytest d:\English-learn\app\cloud\tests -v`
  - Expected: FAIL on new multi-user endpoints and storage APIs.

- [ ] **Step 3: Implement refactored `storage.py`, `app.py`, `main.py`, `migrate_v1.py`, `install.sh`, and minimal web auth update (`static/`)**
  - Refactor `CloudStorage` to scope file I/O per `user_id` (`users/<user_id>/backups/`, `users/<user_id>/episodes/`), read shared demo from `shared_demo_dir`, compute `audioSha256`, prune history before quota check, and check `shutil.disk_usage(data_dir).free >= min_free_disk_mb * 1024 * 1024`.
  - Update `main.py` so server no longer aborts when legacy `ENGLISH_LEARN_CLOUD_TOKEN` is absent.
  - Wire all routes in `app.py`, keeping legacy `/api/review/*` reading directly from the logged-in user's SQLite tables + backup snapshot so the fallback web UI works seamlessly after switching to username/password login + register tabs.
  - Update `install.sh` (LF verified!) to copy `demo/` into `${INSTALL_DIR}/data/shared_demo/`, append any missing v2 `.env` variables without clobbering existing `.env`, and verify `/api/health`.

- [ ] **Step 4: Run full Python test suite and verify LF line endings**
  - Run: `d:\English-learn\app\cloud\.venv\Scripts\python.exe -m pytest d:\English-learn\app\cloud\tests -v`
  - Expected: All tests PASS, zero failures; `install.sh` verified LF.

- [ ] **Step 5: Commit Task 2**
  - `git -C d:\English-learn\app add cloud/`
  - `git -C d:\English-learn\app commit -m "feat(cloud): add multi-user API routes, quota protection, demo episode, and v1 migration tool"`

---

### Task 3: Scaffold Standalone Android Flutter Project (`app/mobile/`), Signing Config, Models & Per-User SQLite Store

**Files:**
- Create: `d:\English-learn\app\mobile\` (scaffolded via `flutter create --platforms=android --org com.englishlearn --project-name english_learn_mobile`)
- Create: `d:\English-learn\android-keystore\english-learn-release.jks` (outside Git) & `d:\English-learn\app\mobile\android\key.properties` (gitignored)
- Modify: `d:\English-learn\app\.gitignore` (ignore `mobile/android/key.properties`, `mobile/android/**/*.jks`, `mobile/android/**/*.keystore`, `mobile/build/`)
- Modify: `d:\English-learn\app\mobile\pubspec.yaml`
- Modify: `d:\English-learn\app\mobile\android\app\build.gradle.kts` (or `build.gradle`), `AndroidManifest.xml`, `MainActivity.kt`
- Create: `d:\English-learn\app\mobile\assets\dictionary\offline_dict.sqlite.gz` (copied from `app/assets/dictionary/`) & `app/mobile/assets/brand/app_mark.png`
- Create: `d:\English-learn\app\mobile\lib\models\models.dart`
- Create: `d:\English-learn\app\mobile\lib\data\mobile_local_store.dart`
- Test: `d:\English-learn\app\mobile\test\mobile_local_store_test.dart`

**Interfaces:**
- Consumes: Flutter 3.50, Android SDK 36, `sqflite`, `sqflite_common_ffi` (dev_dependency for Windows unit tests), `path`, `uuid`.
- Produces:
  - Models: `MobileUser`, `AuthSession`, `MobileReadingArticle`, `MobileReadingProgress`, `MobileReadingAnnotation`, `MobileSavedWord`, `MobileAiCacheEntry`, `MobileListeningEpisode`, `MobileSubtitleItem`, `MobileEpisodeProgress`.
  - `MobileLocalStore(Database db)`: `openForUser(String baseDir, String userId)`, `close()`, `listArticles({String? query})`, `upsertArticle(MobileReadingArticle)`, `softDeleteArticle(String id, String deletedAt)`, `getProgress(String articleId)`, `upsertProgress(MobileReadingProgress)`, `listAnnotations(String articleId)`, `upsertAnnotation(MobileReadingAnnotation)`, `softDeleteAnnotation(String id, String deletedAt)`, `listSavedWords({String? sourceType, String? query})`, `upsertSavedWord(MobileSavedWord)`, `softDeleteSavedWord(String id, String deletedAt)`, `listAiCacheForArticle(String articleId)`, `listEpisodes()`, `upsertEpisodes(List<MobileListeningEpisode>)`, `getEpisodeSubtitles(String episodeId)`, `saveEpisodeSubtitles(String episodeId, List<MobileSubtitleItem>)`, `getEpisodeProgress(String episodeId)`, `upsertEpisodeProgress(MobileEpisodeProgress)`, `getSyncCursor(String key)`, `setSyncCursor(String key, String value)`, `exportDirtyReadingPayload(String? since)`, `applyRemoteReadingSync(Map<String, dynamic> response)`, `exportListeningProgressPayload()`, `applyRemoteListeningSync(Map<String, dynamic> response)`.

- [ ] **Step 1: Scaffold `app/mobile/`, configure Android manifest/AudioServiceActivity, dependencies, and persistent release keystore**
  - Run `flutter create --platforms=android --org com.englishlearn --project-name english_learn_mobile d:\English-learn\app\mobile`.
  - Generate `d:\English-learn\android-keystore\english-learn-release.jks` via `keytool` (if not already present), create gitignored `mobile/android/key.properties`, wire `signingConfigs.release` in Gradle (falling back cleanly if `key.properties` absent in CI), set `applicationId = "com.englishlearn.mobile"`, `android:label="English Learn"`, `usesCleartextTraffic="true"`, permissions (`INTERNET`, `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `POST_NOTIFICATIONS`), `AudioService` + `MediaButtonReceiver`, and `MainActivity : AudioServiceActivity()`.
  - Configure `pubspec.yaml` with `just_audio`, `audio_service`, `audio_session`, `sqflite`, `path_provider`, `path`, `flutter_secure_storage`, `html`, `provider`, `uuid`, `crypto` (and `sqflite_common_ffi` in `dev_dependencies`), and register `offline_dict.sqlite.gz` + `app_mark.png`.

- [ ] **Step 2: Write failing tests in `mobile/test/mobile_local_store_test.dart`**
  - `test_per_user_database_isolation` (Review Focus #3): open store for `user-a`, insert article + word; close and open store for `user-b`; verify `user-b` has 0 articles and 0 words; reopen `user-a` and verify records remain intact.
  - `test_lww_apply_remote_sync_preserves_newer_local_and_tombstones`: verifies local newer edits win, remote newer `deletedAt` hides item from `listArticles`/`listSavedWords`, and sync cursor persists.
  - `test_listening_progress_roundtrip_and_episode_subtitles_storage`: saves episode + subtitles + starred indices and reads them back accurately.

- [ ] **Step 3: Run test to verify failure**
  - Run: `cd d:\English-learn\app\mobile ; flutter test test/mobile_local_store_test.dart`
  - Expected: FAIL (`mobile_local_store.dart` missing).

- [ ] **Step 4: Implement `models.dart` and `mobile_local_store.dart`**
  - Implement immutable models matching the cloud JSON schema verbatim, and `MobileLocalStore` backed by `sqflite` (`mobile_local_<userId>.db`).

- [ ] **Step 5: Run tests & `flutter analyze` and commit**
  - Run: `cd d:\English-learn\app\mobile ; flutter analyze ; flutter test test/mobile_local_store_test.dart`
  - Expected: 0 analyze issues, all tests PASS.
  - Commit: `feat(mobile): scaffold Android app, signing config, models, and per-user SQLite store`

---

### Task 4: Android Cloud Client, Audio Cache, Offline Dictionary, Local URL Fetcher & Sync Coordinator

**Files:**
- Create: `d:\English-learn\app\mobile\lib\services\mobile_cloud_client.dart`
- Create: `d:\English-learn\app\mobile\lib\services\mobile_audio_cache.dart`
- Create: `d:\English-learn\app\mobile\lib\services\mobile_offline_dictionary.dart`
- Create: `d:\English-learn\app\mobile\lib\services\mobile_url_article_fetcher.dart`
- Create: `d:\English-learn\app\mobile\lib\services\mobile_auth_store.dart`
- Create: `d:\English-learn\app\mobile\lib\services\mobile_sync_coordinator.dart`
- Test: `d:\English-learn\app\mobile\test\mobile_services_test.dart`

**Interfaces:**
- Consumes: `MobileLocalStore` and models from Task 3; cloud HTTP endpoints from Task 2.
- Produces:
  - `MobileCloudClient`: `checkHealth(serverUrl)`, `register(...)`, `login(...)`, `logout(...)`, `fetchMe(...)`, `changePassword(...)`, `fetchStatus(...)`, `syncReading(...)`, `syncListening(...)`, `listEpisodes(...)`, `fetchEpisodeDetail(...)`, `deleteEpisode(...)`, `downloadEpisodeAudio(..., onProgress)`.
  - `MobileAudioCache(Directory cacheRoot)`: `getCachedFile(episodeId, sha256, ext) -> File?`, `ensureCached(episode, downloadFn, {onProgress}) -> Future<File>`, `totalCacheBytes() -> Future<int>`, `clearAll() -> Future<void>`, `deleteForEpisode(episodeId) -> Future<void>`.
  - `MobileOfflineDictionary`: `ensureReady()`, `lookup(String rawWord) -> Future<MobileDictionaryEntry?>`.
  - `MobileUrlArticleFetcher`: `fetchArticle(String rawUrl) -> Future<FetchedMobileArticle>`, `extractArticleFromHtml(String htmlText, Uri sourceUri) -> FetchedMobileArticle` (pure function testable without network).
  - `MobileSyncCoordinator`: `syncAll() -> Future<SyncSummary>` (runs reading sync + listening progress sync + episodes list refresh, handles 401 session expiry cleanly).

- [ ] **Step 1: Write failing tests in `mobile/test/mobile_services_test.dart`**
  - `test_cloud_client_auth_and_sync_against_local_http_server`: tests register, login, syncReading, syncListening, listEpisodes against `HttpServer.bind(loopbackIPv4, 0)`.
  - `test_audio_cache_verifies_sha256_and_cleans_corrupt_download` (Review Focus #4): verifies valid download is cached and reused without hitting network a second time, while a truncated/mismatched SHA-256 download throws and leaves zero temp/corrupt files in cache dir.
  - `test_url_fetcher_extracts_title_paragraphs_and_strips_nav_script`: feeds realistic HTML with `<article>`, `<script>`, `<nav>`, `<p>` into `extractArticleFromHtml` and verifies clean title, paragraphs, and word count.
  - `test_sync_coordinator_propagates_tombstones_and_merges_remote_changes` (Review Focus #2): verifies local soft delete is sent to server and remote updates are persisted in `MobileLocalStore`.
  - `test_offline_dictionary_lookup_lemma_and_inflection`: tests lookup against a miniature SQLite test dict DB (covering exact match and `-ed`/`-ing`/`-s` inflection fallback).

- [ ] **Step 2: Run tests to verify failure**
  - Run: `cd d:\English-learn\app\mobile ; flutter test test/mobile_services_test.dart`
  - Expected: FAIL (files missing).

- [ ] **Step 3: Implement the 6 services**
  - `mobile_audio_cache.dart`: downloads into `.part` temp file, computes SHA-256 while streaming, verifies exact match when `audioSha256` is non-empty, atomically renames to `<episodeId>_<sha8>.<ext>`, deletes `.part` on any error.
  - `mobile_offline_dictionary.dart`: decompresses `assets/dictionary/offline_dict.sqlite.gz` with built-in `gzip.decode` in `Isolate.run` once into `<appSupportDir>/offline_dict.sqlite`, opens read-only via `sqflite`, parses ECDICT phonetics/exam tags/word forms/examples cleanly.
  - `mobile_url_article_fetcher.dart`: ports desktop's clean `package:html` readability heuristics (preferring `<article>`/`<main>`, stripping scripts/styles/nav/footer, friendly HTTP 403/404/429 messages).

- [ ] **Step 4: Run tests & `flutter analyze` and commit**
  - Run: `cd d:\English-learn\app\mobile ; flutter analyze ; flutter test`
  - Expected: 0 issues, all tests PASS.
  - Commit: `feat(mobile): add cloud client, verified audio cache, offline dictionary, URL fetcher, and sync coordinator`

---

### Task 5: Android Background Audio Handler (`audio_service` + `just_audio`) & Listening Screens

**Files:**
- Create: `d:\English-learn\app\mobile\lib\services\listening_audio_handler.dart`
- Create: `d:\English-learn\app\mobile\lib\state\mobile_app_state.dart`
- Create: `d:\English-learn\app\mobile\lib\widgets\word_lookup_sheet.dart`
- Create: `d:\English-learn\app\mobile\lib\widgets\mini_player_bar.dart`
- Create: `d:\English-learn\app\mobile\lib\screens\listening_tab.dart`
- Create: `d:\English-learn\app\mobile\lib\screens\listening_player_screen.dart`
- Test: `d:\English-learn\app\mobile\test\listening_ui_test.dart`

**Interfaces:**
- Consumes: `MobileLocalStore`, `MobileCloudClient`, `MobileAudioCache`, `MobileOfflineDictionary`, `MobileSyncCoordinator` from Tasks 3–4.
- Produces:
  - `ListeningAudioHandler` (`BaseAudioHandler` with `SeekHandler`): `loadEpisode(MobileListeningEpisode episode, File localAudioFile, List<MobileSubtitleItem> subtitles, MobileEpisodeProgress initialProgress)`, `play()`, `pause()`, `seek(Duration)`, `skipToNext()` (jumps to next subtitle), `skipToPrevious()` (jumps to previous subtitle), `jumpToSentence(int index)`, `setSpeed(double speed)`, `toggleSingleLoop()`, `toggleStar(int index)`, reactive streams/notifiers for active sentence, loop, speed, playback state, and debounced persistence to `MobileLocalStore`.
  - `MobileAppState` (`ChangeNotifier`): auth session, active store, sync state, listening episodes, reading articles, saved words, audio handler reference.
  - `WordLookupSheet`: reusable bottom sheet shared by Listening subtitles and Reading articles for instant offline dictionary lookup + one-tap save to vocabulary book.

- [ ] **Step 1: Write failing tests in `mobile/test/listening_ui_test.dart`**
  - `test_listening_tab_renders_demo_badge_and_cached_status`: verifies `demo-welcome` shows "公共示例" badge, progress percentage, and cache badge.
  - `test_listening_player_modes_loop_star_and_hide_delete_for_demo`: verifies switching `双语 / 纯英 / 盲听`, starred-only toggle, single-sentence loop toggle, word tap opening `WordLookupSheet`, and that delete action is hidden for `isDemo == true` episodes.
  - `test_subtitle_index_resolution_and_sentence_loop_logic`: unit-tests active sentence binary/linear lookup and sentence-loop boundary rewind without requiring Android ExoPlayer runtime.

- [ ] **Step 2: Run tests to verify failure**
  - Run: `cd d:\English-learn\app\mobile ; flutter test test/listening_ui_test.dart`
  - Expected: FAIL (files missing).

- [ ] **Step 3: Implement `listening_audio_handler.dart`, `mobile_app_state.dart`, `word_lookup_sheet.dart`, `mini_player_bar.dart`, `listening_tab.dart`, `listening_player_screen.dart`**
  - Configure `audio_session` for `AudioSessionConfiguration.speech()` (pauses cleanly on phone calls / audio focus loss).
  - Map Android lock-screen/notification `MediaControl.skipToPrevious` / `MediaControl.skipToNext` to previous/next subtitle sentence, and update `mediaItem` title/artist/duration so lock-screen displays episode title and series.
  - On first playback on Android 13+, request `POST_NOTIFICATIONS` gracefully if needed (without blocking playback if denied).

- [ ] **Step 4: Run tests & `flutter analyze` and commit**
  - Run: `cd d:\English-learn\app\mobile ; flutter analyze ; flutter test`
  - Expected: 0 issues, all tests PASS.
  - Commit: `feat(mobile): add background audio handler, lock-screen controls, and listening player UI`

---

### Task 6: Android Auth Flow, Reading Tab + Reader + Paste/URL Import, Vocab Tab, Profile Tab & Signed Release APK

**Files:**
- Create: `d:\English-learn\app\mobile\lib\screens\auth_screen.dart`
- Create: `d:\English-learn\app\mobile\lib\screens\reading_tab.dart`
- Create: `d:\English-learn\app\mobile\lib\screens\import_article_sheet.dart`
- Create: `d:\English-learn\app\mobile\lib\screens\article_reader_screen.dart`
- Create: `d:\English-learn\app\mobile\lib\screens\vocab_tab.dart`
- Create: `d:\English-learn\app\mobile\lib\screens\profile_tab.dart`
- Create: `d:\English-learn\app\mobile\lib\screens\mobile_shell_screen.dart`
- Modify: `d:\English-learn\app\mobile\lib\main.dart`
- Test: `d:\English-learn\app\mobile\test\reading_auth_vocab_ui_test.dart`

**Interfaces:**
- Consumes: `MobileAppState`, `WordLookupSheet`, `MiniPlayerBar`, `ListeningTab`, `MobileUrlArticleFetcher`, `MobileOfflineDictionary` from Tasks 4–5.
- Produces: Complete runnable Android application + signed release artifact `d:\English-learn\app\mobile\build\app\outputs\flutter-apk\app-release.apk` (also copied to `d:\English-learn\EnglishLearn-Android.apk` for easy phone transfer).

- [ ] **Step 1: Write failing widget tests in `mobile/test/reading_auth_vocab_ui_test.dart`**
  - `test_auth_screen_login_register_toggle_and_collapsible_server_url`: verifies default URL `http://47.93.63.138:8765`, login/register mode switch, password length validation, and invite code field visibility controlled by `/api/health`.
  - `test_import_article_sheet_paste_text_and_url_preview`: verifies Tab 1 paste-text saves a new article and Tab 2 paste-URL invokes injected fetcher, shows editable preview, and saves on confirm.
  - `test_article_reader_tap_word_theme_switch_and_highlight_note`: verifies tapping a word opens `WordLookupSheet`, saving adds to vocab, switching Light/Sepia/Dark theme works, and adding a paragraph annotation persists.
  - `test_vocab_tab_flashcard_flip_and_source_filter`: verifies filtering All/Reading/Listening, flashcard tap-to-reveal definition & sentence, and soft delete.
  - `test_profile_tab_shows_account_sync_and_cache_clear`: verifies user display, sync trigger, and audio cache clearing.

- [ ] **Step 2: Run tests to verify failure**
  - Run: `cd d:\English-learn\app\mobile ; flutter test test/reading_auth_vocab_ui_test.dart`
  - Expected: FAIL (screens missing).

- [ ] **Step 3: Implement all screens and wire `mobile/lib/main.dart`**
  - Material 3 mobile-first theme (light/sepia/dark reader surfaces, clear Chinese copy, accessible touch targets ≥ 48dp, safe-area padding).
  - Shell holds 4-tab `NavigationBar` (**听力 / 阅读 / 生词 / 我的**) with persistent `MiniPlayerBar` docked right above the nav bar whenever an episode is loaded.

- [ ] **Step 4: Run `flutter analyze`, full mobile test suite, and build signed Release APK**
  - Run: `cd d:\English-learn\app\mobile ; flutter analyze ; flutter test --timeout=30s ; flutter build apk --release`
  - Expected: 0 analyze issues, all mobile tests PASS, `Built build\app\outputs\flutter-apk\app-release.apk` succeeds with release keystore signing!

- [ ] **Step 5: Commit Task 6**
  - Verify `git -C d:\English-learn\app status --short` contains NO `.jks`, NO `key.properties`, NO `build/` outputs.
  - Commit: `feat(mobile): add auth, reading reader with paste/URL import, vocab flashcards, and profile screens`

---

### Task 7: Windows Desktop Account Auth, Bidirectional Sync, Account-Switch Guard & Backup-Restore Reconciliation

**Files:**
- Modify: `d:\English-learn\app\lib\services\cloud_sync_store.dart`
- Modify: `d:\English-learn\app\lib\services\cloud_sync_service.dart`
- Create: `d:\English-learn\app\lib\services\desktop_sync_coordinator.dart`
- Modify: `d:\English-learn\app\lib\widgets\cloud_sync_card.dart`
- Modify: `d:\English-learn\app\lib\screens\profile_view.dart`
- Modify: `d:\English-learn\app\lib\screens\study_screen.dart`
- Modify: `d:\English-learn\app\test\cloud_sync_store_test.dart`
- Modify: `d:\English-learn\app\test\cloud_sync_service_test.dart`
- Create: `d:\English-learn\app\test\desktop_sync_coordinator_test.dart`
- Modify: `d:\English-learn\app\test\cloud_sync_ui_test.dart`

**Interfaces:**
- Consumes: Multi-user cloud endpoints from Task 2; existing `ReadingRepository`, `ListeningProgressService`, `AppBackupService`, `SecretStore`.
- Produces:
  - `CloudSyncSettings` extended with `userId`, `username`, `displayName`, `boundUserId`, `lastReadingSyncAt`, `lastListeningSyncAt`.
  - `CloudSyncService`: `register(...)`, `login(...)`, `logout(...)`, `fetchMe(...)`, `syncReading(...)`, `syncListening(...)` alongside existing `fetchStatus`, `uploadBackup`, `downloadLatestBackup`, `listEpisodes`, `pushEpisode`, `deleteEpisode`.
  - `DesktopSyncCoordinator`: `syncNow({bool allowAccountRebind = false}) -> Future<DesktopSyncResult>` (throws `AccountSwitchConfirmationRequired` if `boundUserId != null && boundUserId != currentUserId && !allowAccountRebind`), `reconcileAfterBackupRestore() -> Future<DesktopSyncResult>` (pulls latest cloud reading/listening state with `since = null` and zero local tombstones so mobile changes survive desktop backup restore).

- [ ] **Step 1: Write failing tests for desktop auth, bidirectional sync, account-switch guard, and backup-restore reconciliation**
  - Update `cloud_sync_store_test.dart` & `cloud_sync_service_test.dart` for account login/register, `boundUserId`, `/api/sync/reading`, `/api/sync/listening`.
  - Create `desktop_sync_coordinator_test.dart`:
    - `test_bidirectional_sync_merges_mobile_articles_and_words_into_desktop_reading_repo`
    - `test_account_switch_blocks_silent_merge_until_confirmed` (Review Focus #3)
    - `test_reconcile_after_backup_restore_keeps_newer_mobile_records_without_false_tombstones`
  - Update `cloud_sync_ui_test.dart`: test login/register toggle, logged-in account badge, bidirectional sync button, and account-switch confirmation dialog.

- [ ] **Step 2: Run tests to verify failure**
  - Run: `cd d:\English-learn\app ; flutter test --timeout=30s test/cloud_sync_store_test.dart test/cloud_sync_service_test.dart test/desktop_sync_coordinator_test.dart test/cloud_sync_ui_test.dart`
  - Expected: FAIL on new methods and widgets.

- [ ] **Step 3: Implement desktop store, service, coordinator, and UI updates**
  - Keep `ReadingRepository` untouched in schema; track desktop-side deletions of saved words/annotations in lightweight `cloud_sync_tombstones.json` (comparing against last synced IDs) and clear tombstones on `reconcileAfterBackupRestore()` so post-restore pull merges cleanly.
  - Wire `DesktopSyncCoordinator` into `ProfileView` -> `CloudSyncCard`.

- [ ] **Step 4: Run `flutter analyze`, full affected desktop tests, rebuild Windows release & commit**
  - Run: `cd d:\English-learn\app ; flutter analyze ; flutter test --timeout=30s test/cloud_sync_store_test.dart test/cloud_sync_service_test.dart test/desktop_sync_coordinator_test.dart test/cloud_sync_ui_test.dart test/app_backup_service_test.dart test/study_screen_test.dart test/shell_test.dart test/ui_accessibility_test.dart`
  - Expected: 0 analyze issues, all tests PASS.
  - Commit: `feat(sync): upgrade desktop cloud sync to multi-user auth and bidirectional reading/listening merge`
  - Push all commits to `origin main`, rebuild Windows release into `d:\English-learn\BiliSub Studio`, and provide the 2-line ECS upgrade + `migrate_v1.py` command and APK path to the user!
