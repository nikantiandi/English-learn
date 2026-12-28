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
        allow_register=True,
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
    cfg = CloudSettings(data_dir=tmp_path, allow_register=True, min_free_disk_mb=0)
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
        allow_register=True,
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


def test_review_fixes_streaming_limits_winpath_filtering_xff_and_uncompressed_disk_floor(
    tmp_path: Path,
    monkeypatch,
) -> None:
    # Issue #1: small limits verify streaming chunk cutoff returns 413 cleanly
    cfg = CloudSettings(
        data_dir=tmp_path,
        allow_register=True,
        max_backup_bytes=64 * 1024,
        max_episode_bytes=32 * 1024,
        min_free_disk_mb=0,
    )
    app = create_app(cfg)
    client = TestClient(app)

    reg = client.post("/api/auth/register", json={"username": "secuser", "password": "password123"})
    assert reg.status_code == 201
    headers = {"Authorization": f"Bearer {reg.json()['accessToken']}"}

    # Oversized backup (> 64 KB) rejected with 413
    too_big_backup = _make_backup_zip(extra_bytes=b"Z" * (80 * 1024))
    assert (
        client.post(
            "/api/backup",
            headers=headers,
            files={"file": ("big.zip", too_big_backup, "application/zip")},
        ).status_code
        == 413
    )

    # Oversized episode audio (> 32 KB) rejected with 413
    assert (
        client.post(
            "/api/episodes/ep-big-audio",
            headers=headers,
            data={
                "meta": json.dumps({"series": "S", "title": "Big", "duration": 2.0}),
                "sentences": json.dumps([{"index": 1, "start": 0.0, "end": 2.0, "text": "Hi", "zh": "嗨"}]),
            },
            files={"audio": ("big.mp3", b"0" * (40 * 1024), "audio/mpeg")},
        ).status_code
        == 413
    )

    # Issue #2: Raw Windows folder paths in state/listening_progress.json must NOT pollute user_listening_progress
    win_backup = _make_backup_zip(
        listening_progress={
            "episodes": {
                r"D:\English-learn\output\Culips\Episode 1": {
                    "positionMs": 9000,
                    "listenedSeconds": 30,
                    "updatedAt": "2026-12-24T03:00:00Z",
                },
                "ep-abcdef123456": {
                    "positionMs": 7000,
                    "listenedSeconds": 20,
                    "updatedAt": "2026-12-24T03:00:00Z",
                },
            }
        }
    )
    assert (
        client.post(
            "/api/backup",
            headers=headers,
            files={"file": ("win.zip", win_backup, "application/zip")},
        ).status_code
        == 200
    )
    lsync = client.post("/api/sync/listening", headers=headers, json={"since": None}).json()
    ep_ids = {p["episodeId"] for p in lsync["progress"]}
    assert "ep-abcdef123456" in ep_ids
    assert all("\\" not in eid and ":" not in eid for eid in ep_ids)

    # Issue #3: Spoofed X-Forwarded-For must NOT bypass login rate limit when trust_proxy=False
    for i in range(10):
        resp = client.post(
            "/api/auth/login",
            headers={"X-Forwarded-For": f"198.51.100.{i + 1}"},
            json={"username": "secuser", "password": "wrongpassword"},
        )
        assert resp.status_code == 401
    blocked = client.post(
        "/api/auth/login",
        headers={"X-Forwarded-For": "203.0.113.99"},
        json={"username": "secuser", "password": "password123"},
    )
    assert blocked.status_code == 429

    # Issue #9: High-compression backup exceeding free disk floor after unzip returns 507
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        zf.writestr(
            "manifest.json",
            json.dumps({"format": "english-learn-full-backup", "exportedAt": "2026-12-24T04:00:00Z"}),
        )
        zf.writestr("zeros.bin", b"\x00" * (10 * 1024 * 1024))  # 10 MB uncompressed, ~10 KB compressed
    compressed_zip = buf.getvalue()
    assert len(compressed_zip) < 50 * 1024

    cfg_floor = CloudSettings(data_dir=tmp_path, min_free_disk_mb=3072)
    app_floor = create_app(cfg_floor)
    # 3075 MB free: len(zip)*2 passes pre-check, but +10MB uncompressed drops below 3072 MB floor!
    monkeypatch.setattr(
        "shutil.disk_usage",
        lambda _p: (40 * 1024**3, 37 * 1024**3, 3075 * 1024**2),
    )
    client_floor = TestClient(app_floor)
    login_ok = client_floor.post("/api/auth/login", json={"username": "secuser", "password": "password123"})
    hdr_floor = {"Authorization": f"Bearer {login_ok.json()['accessToken']}"}
    r_floor = client_floor.post(
        "/api/backup",
        headers=hdr_floor,
        files={"file": ("comp.zip", compressed_zip, "application/zip")},
    )
    assert r_floor.status_code == 507


def test_p0_security_headers_proxy_csrf_and_malformed_payloads(tmp_path: Path) -> None:
    # Default config ignores X-Forwarded-Proto when trust_proxy=False
    cfg = CloudSettings(
        data_dir=tmp_path,
        allow_register=True,
        trust_proxy=False,
        min_free_disk_mb=0,
    )
    app = create_app(cfg)
    client = TestClient(app)

    health = client.get("/api/health", headers={"X-Forwarded-Proto": "https"})
    assert health.status_code == 200
    assert health.headers.get("x-content-type-options") == "nosniff"
    assert health.headers.get("x-frame-options") == "DENY"
    assert "default-src 'self'" in (health.headers.get("content-security-policy") or "")
    assert "strict-transport-security" not in health.headers

    reg = client.post(
        "/api/auth/register",
        headers={"X-Forwarded-Proto": "https"},
        json={"username": "hardened", "password": "password123"},
    )
    assert reg.status_code == 201
    set_cookie = reg.headers.get("set-cookie", "").lower()
    assert "secure" not in set_cookie
    bearer = {"Authorization": f"Bearer {reg.json()['accessToken']}"}

    # Cross-origin cookie-authenticated mutation rejected with 403
    csrf_resp = client.post(
        "/api/sync/reading",
        headers={"Origin": "https://evil.example"},
        json={"since": None},
    )
    assert csrf_resp.status_code == 403

    # Malformed numeric fields in sync payloads must not cause HTTP 500
    bad_reading = client.post(
        "/api/sync/reading",
        headers=bearer,
        json={
            "articles": [{"id": "a1", "title": "T", "content": "hi", "wordCount": "not-a-num"}],
            "progress": [{"articleId": "a1", "paragraphIndex": "bad", "percent": "NaN"}],
            "annotations": [{"id": "n1", "articleId": "a1", "paragraphIndex": True, "startOffset": "x"}],
            "savedWords": [{"id": "w1", "lemma": "test", "definition": "d", "paragraphIndex": "nope"}],
        },
    )
    assert bad_reading.status_code == 200

    bad_listening = client.post(
        "/api/sync/listening",
        headers=bearer,
        json={
            "progress": [
                {
                    "episodeId": "ep-1",
                    "positionMs": "oops",
                    "durationMs": "NaN",
                    "starredIndices": [1, "bad", True],
                }
            ]
        },
    )
    assert bad_listening.status_code == 200

    # Unsupported manifest version rejected cleanly
    bad_ver = io.BytesIO()
    with zipfile.ZipFile(bad_ver, "w") as zf:
        zf.writestr(
            "manifest.json",
            json.dumps({"format": "english-learn-full-backup", "version": 99}),
        )
    assert (
        client.post(
            "/api/backup",
            headers=bearer,
            files={"file": ("v99.zip", bad_ver.getvalue(), "application/zip")},
        ).status_code
        == 400
    )

    # Symlink entries inside backup ZIP rejected cleanly
    bad_link = io.BytesIO()
    with zipfile.ZipFile(bad_link, "w") as zf:
        zf.writestr(
            "manifest.json",
            json.dumps({"format": "english-learn-full-backup", "version": 1}),
        )
        link_info = zipfile.ZipInfo("evil-link")
        link_info.external_attr = 0o120777 << 16
        zf.writestr(link_info, "/etc/passwd")
    assert (
        client.post(
            "/api/backup",
            headers=bearer,
            files={"file": ("link.zip", bad_link.getvalue(), "application/zip")},
        ).status_code
        == 400
    )

    # With trust_proxy=True, rightmost X-Forwarded-For is used so spoofed leftmost cannot bypass limiter
    cfg_proxy = CloudSettings(data_dir=tmp_path, trust_proxy=True, min_free_disk_mb=0)
    app_proxy = create_app(cfg_proxy)
    client_proxy = TestClient(app_proxy)
    for i in range(10):
        resp = client_proxy.post(
            "/api/auth/login",
            headers={
                "X-Forwarded-Proto": "https",
                "X-Forwarded-For": f"198.51.100.{i + 1}, 203.0.113.5",
            },
            json={"username": "hardened", "password": "wrongpassword"},
        )
        assert resp.status_code == 401
        assert "strict-transport-security" in resp.headers
    blocked = client_proxy.post(
        "/api/auth/login",
        headers={"X-Forwarded-For": "198.51.100.250, 203.0.113.5"},
        json={"username": "hardened", "password": "password123"},
    )
    assert blocked.status_code == 429

