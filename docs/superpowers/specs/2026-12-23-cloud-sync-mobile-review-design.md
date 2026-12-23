# Personal Cloud Sync & Mobile Review Web Design

**Date:** 2026-12-23  
**Scope:** Single-user personal cloud service (`app/cloud/`) + Flutter desktop integration (`app/lib/`) for `English-learn`  
**Target Server:** Alibaba Cloud ECS (Beijing, 2 vCPU / 2 GiB RAM + 2 GiB Swap / 40 GiB disk, Ubuntu 26.04, Python 3.14, port `8765`)

---

## 1. Intent & Why

The user wants to run `English-learn` online for **single-user personal study** and as a **university portfolio project** on their already-purchased 2 vCPU / 2 GiB Beijing ECS, without incurring ongoing GPU or high bandwidth costs:

- Protect local study data (`reading.sqlite`, `practice.sqlite`, `listening_progress.json`, `check_ins.json`, etc.) with one-click cloud backup and cross-PC restore.
- Review accumulated vocabulary, wrong-book questions + AI explanations, check-in progress, and selected listening episodes from a phone browser while away from the PC.
- Keep Whisper `large-v3` transcription and overseas `yt-dlp` fetching on the user's PC so the 2 GiB server stays lightweight (~50–70 MB RSS).

## 2. Goals, Non-Goals & Anti-Goals

### Goals
1. **Lightweight Cloud Service (`app/cloud/`)**: Single-process FastAPI + Uvicorn service running in a Python virtualenv managed by `systemd` on port `8765`, consuming `< 100 MB` RAM at rest.
2. **Secure Single-User Auth**: Single strong `ENGLISH_LEARN_CLOUD_TOKEN` verified in constant time; desktop uses `Authorization: Bearer <token>`, mobile browser signs in to receive a signed `HttpOnly` cookie; login rate-limiting prevents brute force; no data or audio is publicly readable.
3. **Full Backup Snapshot Sync**: Reuse `AppBackupService` `.zip` format (`english-learn-full-backup` v1) verbatim for upload, history retention (default latest 10 backups), latest download/restore, and automatic atomic JSON extraction for mobile web review.
4. **Selective Listening Episode Push**: Push selected PC episodes (`audio` + bilingual `sentences` + `meta`) to the cloud, serve audio with HTTP `Range` (`206 Partial Content`) seeking support, and allow deleting old episodes from cloud storage to manage the 40 GiB disk.
5. **Mobile-Friendly Review Web App**: Zero-build-step responsive static HTML/CSS/JS served directly by FastAPI with 4 views: Overview (check-ins & stats), Vocabulary (search, source filter, flashcard mask toggle, annotations/notes), Wrong Book (status/exam filter + safe Markdown AI explanations), and Listening Player (bilingual sync, sentence loop, speed, blind/en/bilingual modes, episode delete).
6. **Desktop Integration**: Add a "云端同步" card in `ProfileView` (server URL + `SecretStore` token + test/upload/restore) and a "推送手机" button in `StudyHeader` / `StudyScreen`.
7. **One-Command Ubuntu Deployment**: Provide `app/cloud/deploy/install.sh` and `english-learn-cloud.service` using domestic PyPI mirrors with fallback.

### Non-Goals
- Multi-user registration, OAuth, billing, or public multi-tenant hosting.
- Running Whisper ASR or `yt-dlp` on the 2 GiB ECS.
- Two-way database merge (editing SQLite rows on mobile and merging back to PC).

### Anti-Goals
- Never leak the cloud token into plaintext `config.json`, `cloud_sync.json`, logs, or client UI after saving.
- Never allow unauthenticated access to `/api/backup*`, `/api/review/*`, `/api/episodes*`, or audio files.
- Never corrupt the latest cloud backup or episode directory on an interrupted upload (atomic write-and-swap only).
- Never route Beijing ECS requests through the user's overseas `yt-dlp` proxy by default (direct connection avoids breakage and proxy traffic waste).

## 3. Approaches Considered

| Approach | Summary | Trade-offs | Decision |
| :--- | :--- | :--- | :--- |
| **Approach 1: PC-Primary Snapshot Sync + Mobile Review Web (Selected)** | PC uploads existing `AppBackupService` `.zip` snapshots and selected listening episodes; single-process FastAPI serves backup API + static mobile review UI directly from extracted JSON snapshots. | Zero dual-write conflict complexity; no extra DB daemon on 2 GiB RAM; reuses existing verified backup pipeline; mobile is review/playback-only. | **Selected** — best fit for single-user reliability, 2 GiB memory budget, and clean architecture. |
| **Approach 2: Full Bidirectional Multi-Device Sync** | Separate server DB (PostgreSQL/SQLite) mirroring every table with row-level conflict resolution so mobile edits sync back to PC. | Supports mobile mutations, but multiplies schema maintenance, migration risk, and merge bugs for minimal single-user gain. | Rejected — excessive complexity for personal use. |

## 4. Architecture & Interfaces

### 4.1 Cloud Service (`app/cloud/`)
- `app/cloud/server/`:
  - `config.py`: Env-driven settings (`ENGLISH_LEARN_CLOUD_TOKEN`, `ENGLISH_LEARN_CLOUD_DATA_DIR`, `ENGLISH_LEARN_CLOUD_MAX_BACKUPS=10`, `ENGLISH_LEARN_CLOUD_MAX_BACKUP_MB=150`, `ENGLISH_LEARN_CLOUD_MAX_EPISODE_MB=200`).
  - `auth.py`: Constant-time Bearer verification, HMAC-SHA256 signed `HttpOnly` session cookie (`el_cloud_session`, 30-day TTL), per-IP sliding-window login rate limiter (`10` failures / `300s` -> `429`).
  - `storage.py`:
    - Safe ZIP validation (no `..` or absolute paths, max 100 MB per entry, max 200 MB uncompressed, `manifest.json` must have `format == "english-learn-full-backup"`).
    - Atomic backup storage (`backups/history/`, `backups/latest.zip`, `backups/latest_meta.json`, history pruning to `max_backups`) and atomic snapshot extraction (`snapshot/`).
    - Episode storage (`episodes/<episode_id>/meta.json`, `sentences.json`, `audio.<ext>`) with strict ID validation (`^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$`), atomic replacement, and disk-usage accounting.
    - Review query helpers reading extracted snapshot JSON (`overview`, `vocabulary`, `wrong-book`) gracefully handling missing/empty snapshots.
  - `app.py`: FastAPI application wiring health, auth, status, backup upload/download, review APIs, episode CRUD + HTTP `Range` audio streaming, and static mobile web routes (`/` and `/static/*`).
- `app/cloud/static/`:
  - `index.html`, `styles.css`, `app.js`: Responsive mobile-first review web UI with token login screen, dark/light theme support, flashcard self-test, safe Markdown renderer (HTML-escaped, no raw HTML injection), and synchronized bilingual audio player.
- `app/cloud/deploy/`:
  - `install.sh`, `english-learn-cloud.service`, `README.md`.

### 4.2 Flutter Desktop Integration (`app/lib/`)
- `lib/services/secret_store.dart`: Add `const cloudSyncTokenSecretKey = 'cloud-sync-token';`.
- `lib/services/cloud_sync_store.dart`: Persists `CloudSyncSettings` (`serverUrl`, `lastBackupAt`, `lastBackupSha256`) in `cloud_sync.json` via `JsonStateFile`; reads/writes token via `SecretStore`. Validates `http://` or `https://` URLs and normalizes trailing `/`.
- `lib/services/cloud_sync_service.dart`: Direct-connection `dart:io` `HttpClient` wrapper (`findProxy = (_) => 'DIRECT'`) with timeouts and clear Chinese error messages:
  - `testConnection`, `uploadBackup`, `downloadLatestBackup`, `listEpisodes`, `pushEpisode`, `deleteEpisode`.
  - Deterministic `deriveCloudEpisodeId(String series, String folder)` producing `ep-<12-hex-sha1>` so arbitrary Unicode titles always yield valid, stable IDs.
- `lib/widgets/cloud_sync_card.dart` + `lib/screens/profile_view.dart`: Cloud sync card in ProfileView (URL input, masked token input, save & test, upload backup, restore latest backup with danger confirmation dialog, status summary).
- `lib/widgets/study/study_header.dart` + `lib/screens/study_screen.dart`: "推送手机" button in StudyHeader to upload the active episode (`audio` + `sentences` + `meta` + `starredIndices`) to the configured cloud server with progress state and feedback snackbar.

## 5. Global Constraints

- **Python compatibility:** Python 3.11+ (verified locally on Python 3.13, deployed on Ubuntu 26.04 Python 3.14).
- **Flutter/Dart compatibility:** Dart `^3.14.0`, zero new `pubspec.yaml` dependencies (uses built-in `dart:io`, `crypto`, `path`, existing `flutter_secure_storage`).
- **Backup format compatibility:** Must remain 100% compatible with `AppBackupService` (`format == "english-learn-full-backup"`, `version == 1`, `maxArchiveBytes == 150 MiB`).
- **Security & Git hygiene:** Never commit `.env`, real tokens, or personal data; add `cloud/.venv/`, `cloud/data/`, `cloud/.env` to `.gitignore`.
- **Verification gate:** All Python `pytest` tests, `flutter analyze`, and Flutter unit/widget tests must pass before completion.
