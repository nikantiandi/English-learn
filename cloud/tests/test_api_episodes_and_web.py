from __future__ import annotations

import json
from pathlib import Path

from fastapi.testclient import TestClient

from server.app import create_app
from server.config import CloudSettings


def _make_client(tmp_path: Path, token: str = "ep-secret-token") -> TestClient:
    return TestClient(create_app(CloudSettings(token=token, data_dir=tmp_path)))


def _push_sample_episode(
    client: TestClient,
    *,
    headers: dict[str, str],
    episode_id: str = "ep-0123456789ab",
    audio_filename: str = "audio.m4a",
    audio_bytes: bytes = b"0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ",
):
    meta = {
        "series": "Culips Podcast",
        "title": "Simplified Speech #259",
        "duration": 1112.0,
        "starredIndices": [1],
    }
    sentences = [
        {"index": 1, "start": 0.0, "end": 3.5, "text": "Hello world.", "zh": "你好世界。"},
        {"index": 2, "start": 3.5, "end": 7.0, "text": "Second line.", "zh": "第二句。"},
    ]
    return client.post(
        f"/api/episodes/{episode_id}",
        headers=headers,
        data={
            "meta": json.dumps(meta, ensure_ascii=False),
            "sentences": json.dumps(sentences, ensure_ascii=False),
        },
        files={"audio": (audio_filename, audio_bytes, "audio/mp4")},
    )


def test_episode_push_list_detail_and_delete_flow(tmp_path: Path) -> None:
    client = _make_client(tmp_path)
    headers = {"Authorization": "Bearer ep-secret-token"}

    assert client.get("/api/episodes").status_code == 401
    assert client.get("/api/episodes", headers=headers).json()["episodes"] == []

    push = _push_sample_episode(client, headers=headers)
    assert push.status_code == 200
    body = push.json()
    assert body["id"] == "ep-0123456789ab"
    assert body["sentenceCount"] == 2
    assert body["audioSizeBytes"] == 36

    listed = client.get("/api/episodes", headers=headers)
    assert listed.status_code == 200
    assert len(listed.json()["episodes"]) == 1

    detail = client.get("/api/episodes/ep-0123456789ab", headers=headers)
    assert detail.status_code == 200
    assert len(detail.json()["sentences"]) == 2
    assert detail.json()["audioUrl"] == "/api/episodes/ep-0123456789ab/audio"

    deleted = client.delete("/api/episodes/ep-0123456789ab", headers=headers)
    assert deleted.status_code == 200
    assert client.get("/api/episodes/ep-0123456789ab", headers=headers).status_code == 404
    assert client.delete("/api/episodes/ep-0123456789ab", headers=headers).status_code == 404


def test_episode_audio_requires_auth_and_supports_http_range_seeking(tmp_path: Path) -> None:
    client = _make_client(tmp_path)
    headers = {"Authorization": "Bearer ep-secret-token"}
    payload = b"0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    assert _push_sample_episode(client, headers=headers, audio_bytes=payload).status_code == 200

    # Must be protected
    assert client.get("/api/episodes/ep-0123456789ab/audio").status_code == 401

    # Full request
    full = client.get("/api/episodes/ep-0123456789ab/audio", headers=headers)
    assert full.status_code == 200
    assert full.content == payload
    assert full.headers["accept-ranges"] == "bytes"
    assert full.headers["content-type"] == "audio/mp4"

    # Partial range 0-9
    part1 = client.get(
        "/api/episodes/ep-0123456789ab/audio",
        headers={**headers, "Range": "bytes=0-9"},
    )
    assert part1.status_code == 206
    assert part1.content == b"0123456789"
    assert part1.headers["content-range"] == f"bytes 0-9/{len(payload)}"

    # Partial open-ended range 30-
    part2 = client.get(
        "/api/episodes/ep-0123456789ab/audio",
        headers={**headers, "Range": "bytes=30-"},
    )
    assert part2.status_code == 206
    assert part2.content == payload[30:]
    assert part2.headers["content-range"] == f"bytes 30-{len(payload) - 1}/{len(payload)}"

    # Out-of-bounds range -> 416
    oob = client.get(
        "/api/episodes/ep-0123456789ab/audio",
        headers={**headers, "Range": "bytes=999-1000"},
    )
    assert oob.status_code == 416


def test_episode_push_rejects_invalid_id_and_unsupported_audio_ext(tmp_path: Path) -> None:
    client = _make_client(tmp_path)
    headers = {"Authorization": "Bearer ep-secret-token"}

    bad_id = _push_sample_episode(client, headers=headers, episode_id=".bad-id")
    assert bad_id.status_code == 400

    bad_ext = _push_sample_episode(client, headers=headers, audio_filename="script.sh")
    assert bad_ext.status_code == 400


def test_web_root_and_static_assets_serve_correctly(tmp_path: Path) -> None:
    client = _make_client(tmp_path)
    root = client.get("/")
    assert root.status_code == 200
    assert "text/html" in root.headers["content-type"]
    assert "English-learn" in root.text

    css = client.get("/static/styles.css")
    assert css.status_code == 200
    assert "text/css" in css.headers["content-type"]

    js = client.get("/static/app.js")
    assert js.status_code == 200
    assert "javascript" in js.headers["content-type"]
