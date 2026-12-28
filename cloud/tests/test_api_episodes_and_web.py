from __future__ import annotations

import json
import sys
from pathlib import Path

from fastapi.testclient import TestClient

CLOUD_ROOT = Path(__file__).resolve().parent.parent
if str(CLOUD_ROOT) not in sys.path:
    sys.path.insert(0, str(CLOUD_ROOT))

from server.app import create_app
from server.config import CloudSettings


def test_shared_demo_episode_streaming_and_cross_user_isolation(tmp_path: Path) -> None:
    cfg = CloudSettings(
        data_dir=tmp_path,
        shared_demo_dir=CLOUD_ROOT / "demo",
        allow_register=True,
        min_free_disk_mb=0,
    )
    app = create_app(cfg)
    client = TestClient(app)

    r_a = client.post("/api/auth/register", json={"username": "user_a", "password": "password123"})
    r_b = client.post("/api/auth/register", json={"username": "user_b", "password": "password123"})
    assert r_a.status_code == 201 and r_b.status_code == 201
    hdr_a = {"Authorization": f"Bearer {r_a.json()['accessToken']}"}
    hdr_b = {"Authorization": f"Bearer {r_b.json()['accessToken']}"}

    # New user immediately sees shared demo-welcome episode
    eps_a = client.get("/api/episodes", headers=hdr_a)
    assert eps_a.status_code == 200
    demo_items = [e for e in eps_a.json()["episodes"] if e["id"] == "demo-welcome"]
    assert len(demo_items) == 1
    assert demo_items[0]["isDemo"] is True
    assert demo_items[0]["audioSha256"]

    # Demo detail + audio Range 206 + ETag + 416
    detail = client.get("/api/episodes/demo-welcome", headers=hdr_a)
    assert detail.status_code == 200
    assert detail.json()["isDemo"] is True
    assert len(detail.json()["sentences"]) >= 5

    full_audio = client.get("/api/episodes/demo-welcome/audio", headers=hdr_a)
    assert full_audio.status_code == 200
    assert full_audio.headers.get("etag")
    assert len(full_audio.content) > 10000

    partial = client.get(
        "/api/episodes/demo-welcome/audio",
        headers={**hdr_a, "Range": "bytes=0-1023"},
    )
    assert partial.status_code == 206
    assert len(partial.content) == 1024
    assert partial.headers["content-range"].startswith("bytes 0-1023/")

    bad_range = client.get(
        "/api/episodes/demo-welcome/audio",
        headers={**hdr_a, "Range": "bytes=99999999-"},
    )
    assert bad_range.status_code == 416

    # Deleting shared demo episode MUST be forbidden (403)
    del_demo = client.delete("/api/episodes/demo-welcome", headers=hdr_a)
    assert del_demo.status_code == 403

    # Pushing over reserved demo- prefix MUST be forbidden (403)
    push_demo = client.post(
        "/api/episodes/demo-hijack",
        headers=hdr_a,
        data={
            "meta": json.dumps({"series": "S", "title": "Hijack", "duration": 2.0}),
            "sentences": json.dumps([{"index": 1, "start": 0.0, "end": 2.0, "text": "Hi", "zh": "嗨"}]),
        },
        files={"audio": ("audio.mp3", b"ID3fakeaudio", "audio/mpeg")},
    )
    assert push_demo.status_code == 403

    # User A pushes a personal episode
    push_a = client.post(
        "/api/episodes/ep-private-001",
        headers=hdr_a,
        data={
            "meta": json.dumps({"series": "BBC", "title": "Private Lesson", "duration": 4.0}),
            "sentences": json.dumps(
                [{"index": 1, "start": 0.0, "end": 4.0, "text": "Secret audio", "zh": "私密音频"}]
            ),
        },
        files={"audio": ("lesson.mp3", b"ID3-private-audio-content-12345", "audio/mpeg")},
    )
    assert push_a.status_code == 200
    assert push_a.json()["audioSha256"]

    # Review Focus #1: User B CANNOT see, fetch, stream, or delete User A's episode
    eps_b = client.get("/api/episodes", headers=hdr_b).json()["episodes"]
    assert all(e["id"] != "ep-private-001" for e in eps_b)
    assert client.get("/api/episodes/ep-private-001", headers=hdr_b).status_code == 404
    assert client.get("/api/episodes/ep-private-001/audio", headers=hdr_b).status_code == 404
    assert client.delete("/api/episodes/ep-private-001", headers=hdr_b).status_code == 404

    # User A can delete their own episode
    assert client.delete("/api/episodes/ep-private-001", headers=hdr_a).status_code == 200
    assert client.get("/api/episodes/ep-private-001", headers=hdr_a).status_code == 404


def test_web_ui_served_at_root(tmp_path: Path) -> None:
    cfg = CloudSettings(data_dir=tmp_path, min_free_disk_mb=0)
    app = create_app(cfg)
    client = TestClient(app)
    r = client.get("/")
    assert r.status_code == 200
    assert "English-learn" in r.text
