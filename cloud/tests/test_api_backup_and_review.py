from __future__ import annotations

import io
import json
import sys
import zipfile
from pathlib import Path

from fastapi.testclient import TestClient

CLOUD_ROOT = Path(__file__).resolve().parent.parent
if str(CLOUD_ROOT) not in sys.path:
    sys.path.insert(0, str(CLOUD_ROOT))

from server.app import create_app
from server.config import CloudSettings


def _make_backup_zip(
    *,
    reading: dict | None = None,
    listening_progress: dict | None = None,
    extra_bytes: bytes = b"",
) -> bytes:
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", compression=zipfile.ZIP_STORED) as zf:
        zf.writestr(
            "manifest.json",
            json.dumps(
                {
                    "format": "english-learn-full-backup",
                    "version": 1,
                    "exportedAt": "2026-12-24T04:00:00Z",
                }
            ),
        )
        zf.writestr(
            "reading.json",
            json.dumps(
                reading
                or {
                    "articles": [
                        {
                            "id": "desktop-art-1",
                            "title": "Desktop Article",
                            "content": "Hello from desktop.",
                            "sourceType": "manual",
                            "wordCount": 3,
                            "createdAt": "2026-12-24T01:00:00Z",
                            "updatedAt": "2026-12-24T01:00:00Z",
                            "deletedAt": None,
                        }
                    ],
                    "progress": [],
                    "annotations": [],
                    "savedWords": [
                        {
                            "id": "desktop-word-1",
                            "articleId": "desktop-art-1",
                            "sourceType": "reading",
                            "lemma": "coherent",
                            "definition": "logical and consistent",
                            "createdAt": "2026-12-24T01:00:00Z",
                            "updatedAt": "2026-12-24T01:00:00Z",
                        }
                    ],
                    "aiCache": [],
                    "dailyStats": [],
                }
            ),
        )
        zf.writestr(
            "state/listening_progress.json",
            json.dumps(
                listening_progress
                or {
                    "episodes": {
                        "demo-welcome": {
                            "positionMs": 5000,
                            "durationMs": 44000,
                            "activeSentenceIndex": 1,
                            "totalSentences": 7,
                            "maxReachedIndex": 2,
                            "starredIndices": [1],
                            "listenedSeconds": 25,
                            "completed": False,
                            "lastStudiedAt": "2026-12-24T01:00:00Z",
                            "updatedAt": "2026-12-24T01:00:00Z",
                        }
                    }
                }
            ),
        )
        zf.writestr(
            "state/check_ins.json",
            json.dumps({"days": {"2026-12-23": ["reading"], "2026-12-24": ["listening"]}}),
        )
        zf.writestr("practice.json", json.dumps({"attempts": [], "wrongBook": [], "aiExplanations": []}))
        if extra_bytes:
            zf.writestr("padding.bin", extra_bytes)
    return buf.getvalue()


def test_health_register_login_me_change_password_and_invite_code(tmp_path: Path) -> None:
    cfg = CloudSettings(
        data_dir=tmp_path,
        invite_code="SECRET-2026",
        max_users=2,
        min_free_disk_mb=0,
    )
    app = create_app(cfg)
    client = TestClient(app)

    h = client.get("/api/health")
    assert h.status_code == 200
    body = h.json()
    assert body["status"] == "ok"
    assert body["version"] == "2.0.0"
    assert body["allowRegister"] is True
    assert body["inviteCodeRequired"] is True

    # Missing/wrong invite code rejected
    bad = client.post(
        "/api/auth/register",
        json={"username": "alice", "password": "password123", "inviteCode": "WRONG"},
    )
    assert bad.status_code == 403

    # Valid registration succeeds and seeds 1 sample article
    reg = client.post(
        "/api/auth/register",
        json={
            "username": "alice",
            "password": "password123",
            "displayName": "Alice",
            "inviteCode": "SECRET-2026",
            "deviceName": "Pixel",
        },
    )
    assert reg.status_code == 201
    token1 = reg.json()["accessToken"]
    assert reg.json()["user"]["username"] == "alice"

    me = client.get("/api/auth/me", headers={"Authorization": f"Bearer {token1}"})
    assert me.status_code == 200
    assert me.json()["user"]["username"] == "alice"

    # Second login creates a second session
    login = client.post(
        "/api/auth/login",
        json={"username": "alice", "password": "password123", "deviceName": "PC"},
    )
    assert login.status_code == 200
    token2 = login.json()["accessToken"]

    # Change password using token1 revokes token2
    cp = client.post(
        "/api/auth/change-password",
        headers={"Authorization": f"Bearer {token1}"},
        json={"oldPassword": "password123", "newPassword": "newpassword456"},
    )
    assert cp.status_code == 200
    assert client.get("/api/auth/me", headers={"Authorization": f"Bearer {token1}"}).status_code == 200
    assert client.get("/api/auth/me", headers={"Authorization": f"Bearer {token2}"}).status_code == 401

    # Logout revokes token1
    lo = client.post("/api/auth/logout", headers={"Authorization": f"Bearer {token1}"})
    assert lo.status_code == 200
    assert client.get("/api/auth/me", headers={"Authorization": f"Bearer {token1}"}).status_code == 401


def test_sync_reading_and_listening_and_backup_lww_merge_preserves_mobile_additions(tmp_path: Path) -> None:
    cfg = CloudSettings(data_dir=tmp_path, min_free_disk_mb=0)
    app = create_app(cfg)
    client = TestClient(app)

    reg = client.post("/api/auth/register", json={"username": "student1", "password": "password123"})
    assert reg.status_code == 201
    headers = {"Authorization": f"Bearer {reg.json()['accessToken']}"}

    # Mobile adds a new article and soft-deletes a word at T2
    sync1 = client.post(
        "/api/sync/reading",
        headers=headers,
        json={
            "since": None,
            "articles": [
                {
                    "id": "mobile-art-1",
                    "title": "Mobile Imported",
                    "content": "Imported on Android phone.",
                    "sourceType": "url",
                    "wordCount": 4,
                    "createdAt": "2026-12-24T03:00:00Z",
                    "updatedAt": "2026-12-24T03:00:00Z",
                }
            ],
            "savedWords": [
                {
                    "id": "desktop-word-1",
                    "articleId": "desktop-art-1",
                    "sourceType": "reading",
                    "lemma": "coherent",
                    "definition": "logical",
                    "createdAt": "2026-12-24T01:00:00Z",
                    "updatedAt": "2026-12-24T03:00:00Z",
                    "deletedAt": "2026-12-24T03:00:00Z",
                }
            ],
        },
    )
    assert sync1.status_code == 200
    art_ids = {a["id"] for a in sync1.json()["articles"]}
    assert "sample-science-sleep" in art_ids
    assert "mobile-art-1" in art_ids

    # Desktop uploads older full backup (T1 = 01:00) — MUST NOT wipe mobile-art-1 or resurrect desktop-word-1!
    zip_bytes = _make_backup_zip()
    up = client.post(
        "/api/backup",
        headers=headers,
        files={"file": ("backup.zip", zip_bytes, "application/zip")},
    )
    assert up.status_code == 200

    # Sync reading again: desktop-art-1 was merged in, mobile-art-1 is preserved, desktop-word-1 stays deleted!
    sync2 = client.post("/api/sync/reading", headers=headers, json={"since": None})
    assert sync2.status_code == 200
    arts_by_id = {a["id"]: a for a in sync2.json()["articles"]}
    assert "desktop-art-1" in arts_by_id
    assert "mobile-art-1" in arts_by_id
    words_by_id = {w["id"]: w for w in sync2.json()["savedWords"]}
    assert words_by_id["desktop-word-1"]["deletedAt"] == "2026-12-24T03:00:00Z"

    # Listening progress from backup was merged into SQLite too
    lsync = client.post("/api/sync/listening", headers=headers, json={"since": None})
    assert lsync.status_code == 200
    assert any(p["episodeId"] == "demo-welcome" and p["positionMs"] == 5000 for p in lsync.json()["progress"])

    # Backup download returns the exact uploaded bytes
    dl = client.get("/api/backup/latest", headers=headers)
    assert dl.status_code == 200
    assert dl.content == zip_bytes

    # Status reports user + counts + quota
    st = client.get("/api/status", headers=headers)
    assert st.status_code == 200
    st_json = st.json()
    assert st_json["user"]["username"] == "student1"
    assert st_json["articleCount"] == 3  # sample + mobile + desktop
    assert st_json["savedWordCount"] == 0  # desktop-word-1 is soft-deleted
    assert st_json["storageQuotaBytes"] == cfg.user_quota_bytes


def test_backup_quota_auto_pruning_and_disk_floor_protection(tmp_path: Path, monkeypatch) -> None:
    # Small user quota: 120 KB, max_backups=3
    cfg = CloudSettings(
        data_dir=tmp_path,
        user_quota_bytes=120 * 1024,
        user_max_backups=3,
        min_free_disk_mb=0,
    )
    app = create_app(cfg)
    client = TestClient(app)
    reg = client.post("/api/auth/register", json={"username": "quotaguy", "password": "password123"})
    headers = {"Authorization": f"Bearer {reg.json()['accessToken']}"}

    # Upload 3 backups of ~30 KB each (~30KB latest + history). Auto-pruning should allow 3rd upload smoothly
    b1 = _make_backup_zip(extra_bytes=b"A" * (30 * 1024))
    b2 = _make_backup_zip(extra_bytes=b"B" * (30 * 1024))
    b3 = _make_backup_zip(extra_bytes=b"C" * (30 * 1024))
    assert client.post("/api/backup", headers=headers, files={"file": ("b1.zip", b1, "application/zip")}).status_code == 200
    assert client.post("/api/backup", headers=headers, files={"file": ("b2.zip", b2, "application/zip")}).status_code == 200
    r3 = client.post("/api/backup", headers=headers, files={"file": ("b3.zip", b3, "application/zip")})
    assert r3.status_code == 200
    assert client.get("/api/backup/latest", headers=headers).content == b3

    # Upload one huge backup exceeding total quota -> 413, and latest.zip remains intact (b3)
    huge = _make_backup_zip(extra_bytes=b"X" * (140 * 1024))
    r_huge = client.post("/api/backup", headers=headers, files={"file": ("huge.zip", huge, "application/zip")})
    assert r_huge.status_code == 413
    assert client.get("/api/backup/latest", headers=headers).content == b3

    # Simulate low free disk space (< min_free_disk_mb) -> 507 and latest.zip stays intact
    cfg_low = CloudSettings(data_dir=tmp_path, min_free_disk_mb=3072)
    app_low = create_app(cfg_low)
    monkeypatch.setattr(
        "shutil.disk_usage",
        lambda _path: (40 * 1024**3, 39 * 1024**3, 512 * 1024**2),  # only 512 MB free
    )
    client_low = TestClient(app_low)
    login = client_low.post("/api/auth/login", json={"username": "quotaguy", "password": "password123"})
    headers_low = {"Authorization": f"Bearer {login.json()['accessToken']}"}
    r_disk = client_low.post("/api/backup", headers=headers_low, files={"file": ("b1.zip", b1, "application/zip")})
    assert r_disk.status_code == 507
    assert client_low.get("/api/backup/latest", headers=headers_low).content == b3
