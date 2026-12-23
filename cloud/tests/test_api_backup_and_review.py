from __future__ import annotations

import hashlib
from pathlib import Path

from fastapi.testclient import TestClient

from server.app import create_app
from server.config import CloudSettings
from tests.test_storage_and_auth import make_backup_zip


def _make_client(tmp_path: Path, token: str = "test-secret-token") -> TestClient:
    settings = CloudSettings(token=token, data_dir=tmp_path)
    return TestClient(create_app(settings))


def test_health_is_public_while_protected_routes_require_auth(tmp_path: Path) -> None:
    client = _make_client(tmp_path)
    resp = client.get("/api/health")
    assert resp.status_code == 200
    assert resp.json()["status"] == "ok"

    for method, path in [
        ("GET", "/api/auth/me"),
        ("GET", "/api/status"),
        ("GET", "/api/backup/latest"),
        ("GET", "/api/review/overview"),
        ("GET", "/api/review/vocabulary"),
        ("GET", "/api/review/wrong-book"),
    ]:
        r = client.request(method, path)
        assert r.status_code == 401, f"Expected 401 for {method} {path}, got {r.status_code}"

    # Tampered cookie is rejected
    r = client.get("/api/status", cookies={"el_cloud_session": "9999999999.deadbeef"})
    assert r.status_code == 401


def test_cookie_login_logout_and_rate_limit_429(tmp_path: Path) -> None:
    client = _make_client(tmp_path, token="my-good-token")

    # Wrong token fails and eventually triggers 429
    for i in range(10):
        bad = client.post("/api/auth/login", json={"token": f"wrong-{i}"})
        assert bad.status_code == 401
    blocked = client.post("/api/auth/login", json={"token": "my-good-token"})
    assert blocked.status_code == 429

    # Fresh client (fresh limiter) tests valid login -> cookie auth -> logout
    client2 = _make_client(tmp_path, token="my-good-token")
    ok = client2.post("/api/auth/login", json={"token": "my-good-token"})
    assert ok.status_code == 200
    assert "el_cloud_session" in ok.cookies
    assert client2.get("/api/auth/me").status_code == 200
    assert client2.get("/api/status").status_code == 200

    out = client2.post("/api/auth/logout")
    assert out.status_code == 200
    assert client2.get("/api/auth/me").status_code == 401


def test_empty_cloud_status_and_review_endpoints_return_clean_empty_state(tmp_path: Path) -> None:
    client = _make_client(tmp_path)
    headers = {"Authorization": "Bearer test-secret-token"}

    status_resp = client.get("/api/status", headers=headers)
    assert status_resp.status_code == 200
    body = status_resp.json()
    assert body["backup"] is None
    assert body["episodeCount"] == 0

    assert client.get("/api/backup/latest", headers=headers).status_code == 404

    ov = client.get("/api/review/overview", headers=headers)
    assert ov.status_code == 200
    assert ov.json()["hasBackup"] is False

    vocab = client.get("/api/review/vocabulary", headers=headers)
    assert vocab.status_code == 200
    assert vocab.json()["savedWords"] == []

    wrong = client.get("/api/review/wrong-book", headers=headers)
    assert wrong.status_code == 200
    assert wrong.json()["items"] == []


def test_backup_upload_download_roundtrip_and_review_endpoints_populate(tmp_path: Path) -> None:
    client = _make_client(tmp_path)
    headers = {"Authorization": "Bearer test-secret-token"}
    zip_bytes = make_backup_zip(
        exported_at="2026-12-23T15:00:00Z",
        reading={
            "format": "english-learn-reading",
            "version": 1,
            "articles": [{"id": "a1", "title": "Economy Weekly", "deletedAt": None}],
            "progress": [],
            "annotations": [],
            "savedWords": [
                {
                    "id": "w1",
                    "lemma": "pragmatic",
                    "definition": "adj. 务实的",
                    "sourceType": "reading",
                    "sourceTitle": "Economy Weekly",
                    "sentence": "A pragmatic choice.",
                    "createdAt": "2026-12-23T14:00:00Z",
                }
            ],
            "dailyStats": [],
            "aiCache": [],
            "settings": [],
            "customFeeds": [],
        },
        practice={
            "format": "english-learn-practice",
            "version": 1,
            "attempts": [],
            "answers": [],
            "wrongBook": [
                {
                    "questionKey": "e1-2024-r2-q26",
                    "paperId": "e1-2024",
                    "unitId": "r2",
                    "examType": "english1",
                    "year": 2024,
                    "sectionKind": "reading",
                    "questionNumber": 26,
                    "wrongCount": 1,
                    "lastWrongAnswer": "D",
                    "lastWrongAt": 1700000000000,
                    "status": "active",
                    "userNote": "定位句看错",
                }
            ],
            "aiExplanations": [
                {
                    "cacheKey": "exp1",
                    "kind": "question",
                    "questionKey": "e1-2024-r2-q26",
                    "modelName": "deepseek-chat",
                    "contentMarkdown": "正确答案是 A。",
                    "createdAt": 1700000001000,
                }
            ],
            "settings": [],
        },
        state_files={"check_ins.json": {"version": 2, "days": {"2026-12-23": ["reading"]}}},
    )

    up = client.post(
        "/api/backup",
        content=zip_bytes,
        headers={**headers, "Content-Type": "application/zip"},
    )
    assert up.status_code == 200
    up_meta = up.json()
    expected_sha = hashlib.sha256(zip_bytes).hexdigest()
    assert up_meta["sha256"] == expected_sha
    assert up_meta["counts"]["savedWords"] == 1

    down = client.get("/api/backup/latest", headers=headers)
    assert down.status_code == 200
    assert down.content == zip_bytes
    assert down.headers["x-backup-sha256"] == expected_sha

    vocab = client.get("/api/review/vocabulary?q=pragmatic", headers=headers)
    assert vocab.status_code == 200
    assert len(vocab.json()["savedWords"]) == 1

    wrong = client.get("/api/review/wrong-book?status=active", headers=headers)
    assert wrong.status_code == 200
    assert len(wrong.json()["items"]) == 1
    assert wrong.json()["items"][0]["explanations"][0]["contentMarkdown"] == "正确答案是 A。"


def test_invalid_backup_upload_returns_400_preserving_previous_backup(tmp_path: Path) -> None:
    client = _make_client(tmp_path)
    headers = {"Authorization": "Bearer test-secret-token"}
    good = make_backup_zip(exported_at="2026-12-23T11:00:00Z")
    assert client.post("/api/backup", content=good, headers=headers).status_code == 200

    bad = make_backup_zip(extra_entries={"../hack.txt": b"no"})
    bad_resp = client.post("/api/backup", content=bad, headers=headers)
    assert bad_resp.status_code == 400

    down = client.get("/api/backup/latest", headers=headers)
    assert down.status_code == 200
    assert down.content == good
