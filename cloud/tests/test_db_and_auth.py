from __future__ import annotations

import sys
from pathlib import Path

import pytest

CLOUD_ROOT = Path(__file__).resolve().parent.parent
if str(CLOUD_ROOT) not in sys.path:
    sys.path.insert(0, str(CLOUD_ROOT))

from server.auth import (
    SlidingRateLimiter,
    extract_bearer_token,
    generate_session_token,
    hash_password,
    hash_session_token,
    verify_password,
)
from server.config import CloudSettings
from server.db import CloudDatabase, ConflictError, QuotaLimitError
from server.seed_data import build_sample_article_for_user


def test_password_scrypt_roundtrip_and_wrong_password_rejected() -> None:
    import base64
    import hashlib

    h1 = hash_password("MyStrongPass123!")
    h2 = hash_password("MyStrongPass123!")
    assert h1.startswith("scrypt$16384$8$1$")
    assert h1 != h2  # distinct random salts
    assert verify_password("MyStrongPass123!", h1) is True
    assert verify_password("MyStrongPass123!", h2) is True
    assert verify_password("WrongPass123!", h1) is False
    assert verify_password("", h1) is False
    assert verify_password("MyStrongPass123!", "invalid-hash") is False

    # Backward compatibility with legacy 3-part hashes
    legacy_salt = b"0123456789abcdef"
    legacy_digest = hashlib.scrypt(b"LegacyPass123!", salt=legacy_salt, n=16384, r=8, p=1, dklen=32)
    legacy_hash = f"scrypt${base64.b64encode(legacy_salt).decode()}${base64.b64encode(legacy_digest).decode()}"
    assert verify_password("LegacyPass123!", legacy_hash) is True
    assert verify_password("WrongPass123!", legacy_hash) is False

    with pytest.raises(ValueError):
        hash_password("short")

    raw_token, token_hash = generate_session_token()
    assert len(raw_token) >= 32
    assert hash_session_token(raw_token) == token_hash
    assert extract_bearer_token(f"Bearer {raw_token}") == raw_token
    assert extract_bearer_token("Basic abc") is None
    assert extract_bearer_token(None) is None


def test_sliding_rate_limiter() -> None:
    limiter = SlidingRateLimiter(max_attempts=2, window_seconds=60, max_keys=20)
    assert limiter.is_blocked("1.2.3.4", now=100.0) is False
    limiter.record("1.2.3.4", now=100.0)
    assert limiter.is_blocked("1.2.3.4", now=110.0) is False
    limiter.record("1.2.3.4", now=110.0)
    assert limiter.is_blocked("1.2.3.4", now=120.0) is True
    assert limiter.is_blocked("1.2.3.4", now=161.0) is False
    limiter.reset("1.2.3.4")
    assert limiter.is_blocked("1.2.3.4", now=120.0) is False

    # Evicts expired keys and respects max_keys cap
    for i in range(40):
        limiter.record(f"10.0.0.{i}", now=200.0 + i)
    assert limiter.tracked_keys <= 20
    assert limiter.is_blocked("10.0.0.39", now=300.0) is False
    assert limiter.tracked_keys == 0


def test_open_registration_without_invite_cannot_hijack_admin_role(tmp_path: Path) -> None:
    settings = CloudSettings(
        data_dir=tmp_path,
        allow_register=True,
        invite_code="",
        admin_users=frozenset({"owner"}),
        max_users=5,
    )
    db = CloudDatabase(tmp_path / "cloud.db")
    try:
        user = db.create_user(
            username="owner",
            password="password123",
            display_name="Attacker",
            settings=settings,
        )
        assert user["role"] == "user"
        assert user["storageQuotaBytes"] == settings.user_quota_bytes
    finally:
        db.close()


def test_register_seeds_one_sample_article_and_respects_admin_and_max_users(tmp_path: Path) -> None:
    settings = CloudSettings(
        data_dir=tmp_path,
        invite_code="OWNER-INVITE",
        admin_users=frozenset({"owner"}),
        max_users=2,
    )
    db = CloudDatabase(tmp_path / "cloud.db")
    try:
        alice = db.create_user(
            username="alice",
            password="password123",
            display_name="Alice",
            settings=settings,
        )
        assert alice["role"] == "user"
        assert alice["storageQuotaBytes"] == 300 * 1024 * 1024
        assert alice["maxBackups"] == 3

        # Seeded with exactly 1 sample article
        sync_res = db.sync_reading(alice["id"], {"since": None})
        assert len(sync_res["articles"]) == 1
        seeded = sync_res["articles"][0]
        assert seeded["sourceType"] == "sample"
        assert seeded["wordCount"] > 100
        assert "Sleep" in seeded["title"]

        # Duplicate username (case-insensitive) raises ConflictError
        with pytest.raises(ConflictError):
            db.create_user(
                username="Alice",
                password="password456",
                display_name="Alice 2",
                settings=settings,
            )

        # Admin user receives admin role + 5 GiB quota + 10 backups
        owner = db.create_user(
            username="Owner",
            password="ownerpassword",
            display_name="Owner",
            settings=settings,
        )
        assert owner["role"] == "admin"
        assert owner["storageQuotaBytes"] == 5 * 1024 * 1024 * 1024
        assert owner["maxBackups"] == 10
        assert db.count_users() == 2

        # Exceeding max_users raises QuotaLimitError
        with pytest.raises(QuotaLimitError):
            db.create_user(
                username="bob",
                password="bobpassword",
                display_name="Bob",
                settings=settings,
            )
    finally:
        db.close()


def test_session_lifecycle_and_change_password_revokes_other_sessions(tmp_path: Path) -> None:
    settings = CloudSettings(data_dir=tmp_path)
    db = CloudDatabase(tmp_path / "cloud.db")
    try:
        user = db.create_user(
            username="reader1",
            password="oldpassword",
            display_name="Reader 1",
            settings=settings,
        )
        assert db.authenticate_user("reader1", "oldpassword") is not None
        assert db.authenticate_user("reader1", "wrongpass") is None

        s1 = db.create_session(user["id"], device_name="Android Phone", ttl_seconds=3600)
        s2 = db.create_session(user["id"], device_name="Windows PC", ttl_seconds=3600)
        assert db.resolve_session(s1["accessToken"])["user"]["id"] == user["id"]
        assert db.resolve_session(s2["accessToken"])["user"]["id"] == user["id"]

        # Change password keeping s1 active; s2 must be revoked
        keep_hash = hash_session_token(s1["accessToken"])
        db.change_password(
            user["id"],
            old_password="oldpassword",
            new_password="newpassword999",
            keep_token_hash=keep_hash,
        )
        assert db.resolve_session(s1["accessToken"]) is not None
        assert db.resolve_session(s2["accessToken"]) is None
        assert db.authenticate_user("reader1", "oldpassword") is None
        assert db.authenticate_user("reader1", "newpassword999") is not None

        db.revoke_session(s1["accessToken"])
        assert db.resolve_session(s1["accessToken"]) is None
    finally:
        db.close()


def test_lww_reading_sync_merges_and_preserves_tombstones(tmp_path: Path) -> None:
    settings = CloudSettings(data_dir=tmp_path)
    db = CloudDatabase(tmp_path / "cloud.db")
    try:
        user = db.create_user(
            username="syncuser",
            password="password123",
            display_name="Sync",
            settings=settings,
        )
        uid = user["id"]

        # Initial upload at T1
        res1 = db.sync_reading(
            uid,
            {
                "since": None,
                "articles": [
                    {
                        "id": "art-1",
                        "title": "Title V1",
                        "content": "Paragraph one.\n\nParagraph two.",
                        "sourceType": "manual",
                        "wordCount": 4,
                        "createdAt": "2026-12-24T01:00:00Z",
                        "updatedAt": "2026-12-24T01:00:00Z",
                        "deletedAt": None,
                    }
                ],
                "progress": [
                    {
                        "articleId": "art-1",
                        "paragraphIndex": 1,
                        "percent": 0.5,
                        "updatedAt": "2026-12-24T01:05:00Z",
                        "completedAt": "2026-12-24T01:05:00Z",
                    }
                ],
                "savedWords": [
                    {
                        "id": "word-1",
                        "articleId": "art-1",
                        "sourceType": "reading",
                        "lemma": "resilient",
                        "definition": "able to recover quickly",
                        "createdAt": "2026-12-24T01:00:00Z",
                        "updatedAt": "2026-12-24T01:00:00Z",
                        "deletedAt": None,
                    }
                ],
                "annotations": [
                    {
                        "id": "ann-1",
                        "articleId": "art-1",
                        "paragraphIndex": 0,
                        "kind": "highlight",
                        "selectedText": "Paragraph one.",
                        "note": "Nice opening",
                        "createdAt": "2026-12-24T01:00:00Z",
                        "updatedAt": "2026-12-24T01:00:00Z",
                        "deletedAt": None,
                    }
                ],
            },
        )
        assert any(a["id"] == "art-1" and a["title"] == "Title V1" for a in res1["articles"])

        # Soft-delete word-1 and update art-1 at T2
        db.sync_reading(
            uid,
            {
                "since": None,
                "articles": [
                    {
                        "id": "art-1",
                        "title": "Title V2",
                        "content": "Paragraph one.\n\nParagraph two.",
                        "sourceType": "manual",
                        "wordCount": 4,
                        "createdAt": "2026-12-24T01:00:00Z",
                        "updatedAt": "2026-12-24T02:00:00Z",
                        "deletedAt": None,
                    }
                ],
                "progress": [
                    {
                        "articleId": "art-1",
                        "paragraphIndex": 0,
                        "percent": 0.3,
                        "updatedAt": "2026-12-24T02:05:00Z",
                        "completedAt": None,
                    }
                ],
                "savedWords": [
                    {
                        "id": "word-1",
                        "articleId": "art-1",
                        "sourceType": "reading",
                        "lemma": "resilient",
                        "definition": "able to recover quickly",
                        "createdAt": "2026-12-24T01:00:00Z",
                        "updatedAt": "2026-12-24T02:00:00Z",
                        "deletedAt": "2026-12-24T02:00:00Z",
                    }
                ],
            },
        )

        # Stale offline client syncs old T1 copies — must NOT resurrect word-1 or downgrade art-1
        res_stale = db.sync_reading(
            uid,
            {
                "since": "2026-12-24T01:30:00Z",
                "articles": [
                    {
                        "id": "art-1",
                        "title": "Stale Title",
                        "content": "Old",
                        "sourceType": "manual",
                        "wordCount": 1,
                        "createdAt": "2026-12-24T01:00:00Z",
                        "updatedAt": "2026-12-24T01:00:00Z",
                        "deletedAt": None,
                    }
                ],
                "savedWords": [
                    {
                        "id": "word-1",
                        "articleId": "art-1",
                        "sourceType": "reading",
                        "lemma": "resilient",
                        "definition": "old def",
                        "createdAt": "2026-12-24T01:00:00Z",
                        "updatedAt": "2026-12-24T01:00:00Z",
                        "deletedAt": None,
                    }
                ],
            },
        )
        art1 = next(a for a in res_stale["articles"] if a["id"] == "art-1")
        assert art1["title"] == "Title V2"
        word1 = next(w for w in res_stale["savedWords"] if w["id"] == "word-1")
        assert word1["deletedAt"] == "2026-12-24T02:00:00Z"
        # Progress keeps completedAt even though T2 had completedAt=None
        prog1 = next(p for p in res_stale["progress"] if p["articleId"] == "art-1")
        assert prog1["completedAt"] == "2026-12-24T01:05:00Z"
        # Cursor filtering: ann-1 was at 01:00 < since 01:30 so not returned
        assert all(a["id"] != "ann-1" for a in res_stale["annotations"])
    finally:
        db.close()


def test_lww_listening_sync_monotonic_max_reached_and_completed(tmp_path: Path) -> None:
    settings = CloudSettings(data_dir=tmp_path)
    db = CloudDatabase(tmp_path / "cloud.db")
    try:
        user = db.create_user(
            username="listener1",
            password="password123",
            display_name="Listener",
            settings=settings,
        )
        uid = user["id"]

        db.sync_listening(
            uid,
            {
                "since": None,
                "progress": [
                    {
                        "episodeId": "demo-welcome",
                        "positionMs": 12000,
                        "durationMs": 30000,
                        "activeSentenceIndex": 3,
                        "totalSentences": 6,
                        "maxReachedIndex": 5,
                        "starredIndices": [1, 3],
                        "listenedSeconds": 90,
                        "completed": True,
                        "lastStudiedAt": "2026-12-24T01:00:00Z",
                        "updatedAt": "2026-12-24T01:00:00Z",
                    }
                ],
            },
        )

        # Newer playback from another device that rewound to sentence 1
        res = db.sync_listening(
            uid,
            {
                "since": None,
                "progress": [
                    {
                        "episodeId": "demo-welcome",
                        "positionMs": 4000,
                        "durationMs": 30000,
                        "activeSentenceIndex": 1,
                        "totalSentences": 6,
                        "maxReachedIndex": 2,
                        "starredIndices": [1, 4],
                        "listenedSeconds": 40,
                        "completed": False,
                        "lastStudiedAt": "2026-12-24T02:00:00Z",
                        "updatedAt": "2026-12-24T02:00:00Z",
                    }
                ],
            },
        )
        item = next(p for p in res["progress"] if p["episodeId"] == "demo-welcome")
        assert item["positionMs"] == 4000
        assert item["activeSentenceIndex"] == 1
        assert item["maxReachedIndex"] == 5
        assert item["listenedSeconds"] == 90
        assert item["completed"] is True
        assert item["starredIndices"] == [1, 3, 4]
    finally:
        db.close()


def test_sync_reading_monotonic_server_seq_catches_backdated_client_writes(tmp_path: Path) -> None:
    settings = CloudSettings(data_dir=tmp_path)
    db = CloudDatabase(tmp_path / "cloud.db")
    try:
        user = db.create_user(
            username="seqtest",
            password="password123",
            display_name="Seq",
            settings=settings,
        )
        uid = user["id"]

        # Device A pulls initial state and records serverSeq
        pull1 = db.sync_reading(uid, {"sinceSeq": 0})
        seq1 = pull1["serverSeq"]
        assert seq1 >= 1

        # Device B uploads an edit with a BACKDATED client clock (would be skipped by timestamp cursor!)
        db.sync_reading(
            uid,
            {
                "sinceSeq": 0,
                "savedWords": [
                    {
                        "id": "backdated-word",
                        "lemma": "resilient",
                        "definition": "able to recover",
                        "createdAt": "2020-01-01T00:00:00Z",
                        "updatedAt": "2020-01-01T00:00:00Z",
                        "deletedAt": None,
                    }
                ],
            },
        )

        # Device A syncs with sinceSeq=seq1 -> MUST receive backdated-word!
        pull2 = db.sync_reading(uid, {"sinceSeq": seq1})
        assert pull2["serverSeq"] > seq1
        assert any(w["id"] == "backdated-word" for w in pull2["savedWords"])
        # Seeded sample article had seq <= seq1, so not re-sent
        assert all(a["id"] != "sample-science-sleep" for a in pull2["articles"])

        # Stale edit sent with high sinceSeq still gets canonical server copy back
        db.sync_reading(
            uid,
            {
                "sinceSeq": pull2["serverSeq"],
                "savedWords": [
                    {
                        "id": "backdated-word",
                        "lemma": "resilient",
                        "definition": "updated canonical",
                        "createdAt": "2020-01-01T00:00:00Z",
                        "updatedAt": "2026-12-24T05:00:00Z",
                        "deletedAt": None,
                    }
                ],
            },
        )
        seq_after_update = db._current_server_seq(uid, "reading")
        pull_stale = db.sync_reading(
            uid,
            {
                "sinceSeq": seq_after_update,
                "savedWords": [
                    {
                        "id": "backdated-word",
                        "lemma": "resilient",
                        "definition": "stale overwrite",
                        "createdAt": "2020-01-01T00:00:00Z",
                        "updatedAt": "2021-01-01T00:00:00Z",
                        "deletedAt": None,
                    }
                ],
            },
        )
        canon = next(w for w in pull_stale["savedWords"] if w["id"] == "backdated-word")
        assert canon["definition"] == "updated canonical"
    finally:
        db.close()


def test_resolve_session_throttles_last_seen_and_prunes_old_sessions(tmp_path: Path) -> None:
    settings = CloudSettings(data_dir=tmp_path)
    db = CloudDatabase(tmp_path / "cloud.db")
    try:
        user = db.create_user(
            username="sessionopt",
            password="password123",
            display_name="SessionOpt",
            settings=settings,
        )
        session = db.create_session(user["id"], device_name="Phone")
        token_hash = session["tokenHash"]

        # Fresh session: immediate resolve should NOT rewrite last_seen_at
        before = db._conn.execute(
            "SELECT last_seen_at FROM sessions WHERE token_hash = ?",
            (token_hash,),
        ).fetchone()["last_seen_at"]
        assert db.resolve_session(session["accessToken"]) is not None
        after_fast = db._conn.execute(
            "SELECT last_seen_at FROM sessions WHERE token_hash = ?",
            (token_hash,),
        ).fetchone()["last_seen_at"]
        assert after_fast == before

        # Backdate last_seen_at past throttle window -> resolve updates last_seen_at
        old_seen = "2020-01-01T00:00:00.000Z"
        db._conn.execute(
            "UPDATE sessions SET last_seen_at = ? WHERE token_hash = ?",
            (old_seen, token_hash),
        )
        db._conn.commit()
        assert db.resolve_session(session["accessToken"]) is not None
        after_stale = db._conn.execute(
            "SELECT last_seen_at FROM sessions WHERE token_hash = ?",
            (token_hash,),
        ).fetchone()["last_seen_at"]
        assert after_stale != old_seen

        # Insert an expired session older than retention window; creating a new session prunes it
        db._conn.execute(
            """
            INSERT INTO sessions (token_hash, user_id, device_name, created_at, expires_at, last_seen_at, revoked_at)
            VALUES (?, ?, 'Old', '2020-01-01T00:00:00Z', '2020-01-02T00:00:00Z', '2020-01-01T00:00:00Z', NULL)
            """,
            ("expired-hash-old", user["id"]),
        )
        db._conn.commit()
        db.create_session(user["id"], device_name="Desktop")
        leftover = db._conn.execute(
            "SELECT 1 FROM sessions WHERE token_hash = ?",
            ("expired-hash-old",),
        ).fetchone()
        assert leftover is None
    finally:
        db.close()


def test_reading_review_snapshot_is_read_only(tmp_path: Path) -> None:
    settings = CloudSettings(data_dir=tmp_path)
    db = CloudDatabase(tmp_path / "cloud.db")
    try:
        user = db.create_user(
            username="reviewro",
            password="password123",
            display_name="ReviewRO",
            settings=settings,
        )
        uid = user["id"]
        db.sync_reading(
            uid,
            {
                "since": None,
                "savedWords": [
                    {
                        "id": "w-active",
                        "articleId": "sample-science-sleep",
                        "lemma": "consolidate",
                        "definition": "strengthen",
                        "createdAt": "2026-12-24T01:00:00Z",
                        "updatedAt": "2026-12-24T01:00:00Z",
                        "deletedAt": None,
                    },
                    {
                        "id": "w-deleted",
                        "articleId": "sample-science-sleep",
                        "lemma": "obsolete",
                        "definition": "outdated",
                        "createdAt": "2026-12-24T01:00:00Z",
                        "updatedAt": "2026-12-24T02:00:00Z",
                        "deletedAt": "2026-12-24T02:00:00Z",
                    },
                ],
            },
        )
        seq_before = db._current_server_seq(uid, "reading")
        snap = db.get_reading_review_snapshot(uid)
        assert db._current_server_seq(uid, "reading") == seq_before
        assert "sample-science-sleep" in snap["articleTitles"]
        assert [w["id"] for w in snap["savedWords"]] == ["w-active"]
    finally:
        db.close()


def test_http_sync_reading_preserves_since_seq(tmp_path: Path) -> None:
    from fastapi.testclient import TestClient

    from server.app import create_app

    settings = CloudSettings(data_dir=tmp_path, allow_register=True)
    app = create_app(settings)
    with TestClient(app) as client:
        reg = client.post(
            "/api/auth/register",
            json={"username": "httpseq", "password": "password123"},
        )
        assert reg.status_code == 201
        token = reg.json()["accessToken"]
        headers = {"Authorization": f"Bearer {token}"}

        r1 = client.post("/api/sync/reading", json={"sinceSeq": 0}, headers=headers)
        assert r1.status_code == 200
        seq1 = r1.json()["serverSeq"]
        assert seq1 >= 1
        assert len(r1.json()["articles"]) >= 1

        # Second incremental call with sinceSeq=seq1 should return zero unchanged articles
        r2 = client.post("/api/sync/reading", json={"sinceSeq": seq1}, headers=headers)
        assert r2.status_code == 200
        assert r2.json()["articles"] == []
        assert r2.json()["serverSeq"] == seq1


def test_sample_article_builder_structure() -> None:
    article = build_sample_article_for_user("2026-12-24T00:00:00Z")
    assert article["id"] == "sample-science-sleep"
    assert article["sourceType"] == "sample"
    assert article["wordCount"] > 150
    assert "What Sleep Builds in the Brain" in article["title"]
