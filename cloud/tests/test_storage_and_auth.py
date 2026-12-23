from __future__ import annotations

import io
import json
import zipfile
from pathlib import Path

import pytest

from server.auth import (
    LoginRateLimiter,
    create_session_cookie,
    verify_bearer_token,
    verify_session_cookie,
)
from server.config import CloudSettings
from server.storage import CloudStorage, StorageValidationError


def make_backup_zip(
    *,
    exported_at: str = "2026-12-23T12:00:00Z",
    reading: dict | None = None,
    practice: dict | None = None,
    state_files: dict[str, object] | None = None,
    manifest_override: dict | None = None,
    extra_entries: dict[str, bytes] | None = None,
) -> bytes:
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        files: list[str] = []
        if reading is not None:
            zf.writestr("reading.json", json.dumps(reading, ensure_ascii=False))
            files.append("reading.json")
        if practice is not None:
            zf.writestr("practice.json", json.dumps(practice, ensure_ascii=False))
            files.append("practice.json")
        for name, payload in (state_files or {}).items():
            entry = f"state/{name}"
            zf.writestr(entry, json.dumps(payload, ensure_ascii=False))
            files.append(entry)
        manifest = manifest_override if manifest_override is not None else {
            "format": "english-learn-full-backup",
            "version": 1,
            "exportedAt": exported_at,
            "files": files,
        }
        zf.writestr("manifest.json", json.dumps(manifest, ensure_ascii=False))
        for entry_name, raw in (extra_entries or {}).items():
            zf.writestr(entry_name, raw)
    return buf.getvalue()


def test_session_cookie_roundtrip_and_tamper_rejection() -> None:
    token = "super-secret-token-123456"
    cookie = create_session_cookie(token, now=1_700_000_000, ttl_seconds=3600)

    assert token not in cookie
    assert verify_session_cookie(cookie, token, now=1_700_001_000) is True
    assert verify_session_cookie(cookie, token, now=1_700_004_000) is False
    assert verify_session_cookie(cookie + "x", token, now=1_700_001_000) is False
    assert verify_session_cookie(cookie, "other-token", now=1_700_001_000) is False
    assert verify_session_cookie(None, token, now=1_700_001_000) is False
    assert verify_bearer_token(f"Bearer {token}", token) is True
    assert verify_bearer_token("Bearer wrong", token) is False
    assert verify_bearer_token("Basic abc", token) is False


def test_login_rate_limiter_blocks_after_threshold_and_resets() -> None:
    limiter = LoginRateLimiter(max_failures=3, window_seconds=300)
    assert limiter.is_blocked("1.2.3.4", now=1000) is False
    limiter.record_failure("1.2.3.4", now=1001)
    limiter.record_failure("1.2.3.4", now=1002)
    assert limiter.is_blocked("1.2.3.4", now=1003) is False
    limiter.record_failure("1.2.3.4", now=1004)
    assert limiter.is_blocked("1.2.3.4", now=1005) is True
    # Expires after window
    assert limiter.is_blocked("1.2.3.4", now=1400) is False
    # Reset clears failures
    limiter.record_failure("1.2.3.4", now=1401)
    limiter.record_failure("1.2.3.4", now=1402)
    limiter.record_failure("1.2.3.4", now=1403)
    assert limiter.is_blocked("1.2.3.4", now=1404) is True
    limiter.reset("1.2.3.4")
    assert limiter.is_blocked("1.2.3.4", now=1405) is False


def test_save_backup_validates_extracts_and_prunes_history(tmp_path: Path) -> None:
    storage = CloudStorage(data_dir=tmp_path, max_backups=2)
    reading = {
        "format": "english-learn-reading",
        "version": 1,
        "exportedAt": "2026-12-23T12:00:00Z",
        "articles": [{"id": "a1", "title": "Sample Article", "deletedAt": None}],
        "progress": [{"articleId": "a1", "completedAt": "2026-12-23T11:00:00Z"}],
        "annotations": [],
        "savedWords": [
            {
                "id": "w1",
                "lemma": "resilient",
                "definition": "adj. 有韧性的",
                "sourceType": "listening",
                "sourceTitle": "Episode 1",
                "sentence": "She stayed resilient.",
                "createdAt": "2026-12-23T10:00:00Z",
            }
        ],
        "dailyStats": [],
        "aiCache": [],
        "settings": [],
        "customFeeds": [],
    }

    for idx in range(4):
        raw = make_backup_zip(
            exported_at=f"2026-12-23T12:0{idx}:00Z",
            reading=reading,
            state_files={"check_ins.json": {"version": 2, "days": {"2026-12-23": ["listening"]}}},
        )
        meta = storage.save_backup(raw)
        assert meta["sizeBytes"] == len(raw)

    latest = storage.get_latest_backup_meta()
    assert latest is not None
    assert latest["exportedAt"] == "2026-12-23T12:03:00Z"
    assert latest["counts"]["savedWords"] == 1
    assert latest["counts"]["checkInDays"] == 1
    assert storage.get_latest_backup_path() is not None
    assert (tmp_path / "snapshot" / "reading.json").is_file()

    history_files = list((tmp_path / "backups" / "history").glob("*.zip"))
    assert len(history_files) == 2


def test_save_backup_rejects_path_traversal_and_invalid_manifest_without_corrupting_latest(
    tmp_path: Path,
) -> None:
    storage = CloudStorage(data_dir=tmp_path)
    good = make_backup_zip(exported_at="2026-12-23T10:00:00Z")
    good_meta = storage.save_backup(good)

    traversal = make_backup_zip(extra_entries={"../evil.txt": b"boom"})
    with pytest.raises(StorageValidationError):
        storage.save_backup(traversal)

    bad_manifest = make_backup_zip(manifest_override={"format": "wrong", "version": 1})
    with pytest.raises(StorageValidationError):
        storage.save_backup(bad_manifest)

    with pytest.raises(StorageValidationError):
        storage.save_backup(b"not a zip at all")

    assert storage.get_latest_backup_meta() == good_meta
    assert not (tmp_path / "evil.txt").exists()


def test_review_queries_handle_empty_state_and_filter_saved_words_and_wrong_book(
    tmp_path: Path,
) -> None:
    storage = CloudStorage(data_dir=tmp_path)
    empty_overview = storage.read_overview()
    assert empty_overview["hasBackup"] is False
    assert empty_overview["checkIns"]["totalDays"] == 0
    assert storage.read_vocabulary()["savedWords"] == []
    assert storage.read_wrong_book()["items"] == []

    reading = {
        "format": "english-learn-reading",
        "version": 1,
        "articles": [
            {"id": "a1", "title": "Tech News", "deletedAt": None},
            {"id": "a2", "title": "Deleted", "deletedAt": "2026-12-20T00:00:00Z"},
        ],
        "progress": [{"articleId": "a1", "completedAt": "2026-12-22T00:00:00Z"}],
        "annotations": [
            {
                "id": "ann1",
                "articleId": "a1",
                "kind": "phrase",
                "selectedText": "in the long run",
                "meaning": "从长远来看",
                "note": "高频短语",
                "createdAt": "2026-12-22T09:00:00Z",
            }
        ],
        "savedWords": [
            {
                "id": "w1",
                "lemma": "ubiquitous",
                "definition": "adj. 无处不在的",
                "pronunciation": "/juːˈbɪkwɪtəs/",
                "sourceType": "reading",
                "sourceTitle": "Tech News",
                "sentence": "Phones are ubiquitous.",
                "createdAt": "2026-12-21T08:00:00Z",
            },
            {
                "id": "w2",
                "lemma": "five-second rule",
                "definition": "五秒规则",
                "sourceType": "listening",
                "sourceTitle": "Culips #259",
                "sentence": "Talk about the five second rule.",
                "createdAt": "2026-12-23T08:00:00Z",
            },
        ],
        "dailyStats": [
            {"date": "2026-12-22", "activeSeconds": 900, "wordsRead": 1200, "articlesCompleted": 1}
        ],
        "aiCache": [],
        "settings": [],
        "customFeeds": [],
    }
    practice = {
        "format": "english-learn-practice",
        "version": 1,
        "attempts": [{"id": 1, "status": "submitted", "totalObjectiveCount": 10, "correctObjectiveCount": 8}],
        "answers": [],
        "wrongBook": [
            {
                "questionKey": "ky1-2023-r1-q21",
                "paperId": "ky1-2023",
                "unitId": "reading-1",
                "examType": "english1",
                "year": 2023,
                "sectionKind": "reading",
                "questionNumber": 21,
                "wrongCount": 2,
                "lastWrongAnswer": "B",
                "lastWrongAt": 1700000000000,
                "status": "active",
                "userNote": "注意转折词",
            },
            {
                "questionKey": "ky2-2022-cloze-q1",
                "paperId": "ky2-2022",
                "unitId": "cloze",
                "examType": "english2",
                "year": 2022,
                "sectionKind": "cloze",
                "questionNumber": 1,
                "wrongCount": 1,
                "lastWrongAnswer": "A",
                "lastWrongAt": 1699000000000,
                "status": "mastered",
                "userNote": "",
            },
        ],
        "aiExplanations": [
            {
                "cacheKey": "c1",
                "kind": "question",
                "questionKey": "ky1-2023-r1-q21",
                "modelName": "deepseek-chat",
                "contentMarkdown": "**解析**：选 C。",
                "createdAt": 1700000001000,
            }
        ],
        "settings": [],
    }
    state_files = {
        "check_ins.json": {
            "version": 2,
            "days": {
                "2026-12-22": ["reading"],
                "2026-12-23": ["listening", "practice"],
            },
        },
        "listening_progress.json": {
            "version": 1,
            "episodes": {
                "Culips/SS259": {
                    "listenedSeconds": 1200,
                    "completed": True,
                    "starredIndices": [3, 9],
                }
            },
        },
    }
    storage.save_backup(make_backup_zip(reading=reading, practice=practice, state_files=state_files))

    overview = storage.read_overview()
    assert overview["hasBackup"] is True
    assert overview["checkIns"]["totalDays"] == 2
    assert overview["listening"]["totalListenedSeconds"] == 1200
    assert overview["listening"]["completedEpisodeCount"] == 1
    assert overview["listening"]["totalStarredCount"] == 2
    assert overview["reading"]["articleCount"] == 1
    assert overview["reading"]["savedWordCount"] == 2
    assert overview["reading"]["annotationCount"] == 1
    assert overview["practice"]["activeWrongCount"] == 1
    assert overview["practice"]["submittedAttempts"] == 1

    vocab_all = storage.read_vocabulary()
    assert [w["lemma"] for w in vocab_all["savedWords"]] == ["five-second rule", "ubiquitous"]
    assert len(vocab_all["annotations"]) == 1
    assert vocab_all["annotations"][0]["articleTitle"] == "Tech News"

    vocab_listening = storage.read_vocabulary(source_type="listening")
    assert [w["lemma"] for w in vocab_listening["savedWords"]] == ["five-second rule"]

    vocab_search = storage.read_vocabulary(query="ubiq")
    assert [w["lemma"] for w in vocab_search["savedWords"]] == ["ubiquitous"]

    wrong_active = storage.read_wrong_book(status="active")
    assert len(wrong_active["items"]) == 1
    assert wrong_active["items"][0]["questionKey"] == "ky1-2023-r1-q21"
    assert len(wrong_active["items"][0]["explanations"]) == 1
    assert "选 C" in wrong_active["items"][0]["explanations"][0]["contentMarkdown"]

    wrong_all = storage.read_wrong_book(status="all")
    assert len(wrong_all["items"]) == 2


def test_episode_save_list_get_delete_and_reject_invalid_id(tmp_path: Path) -> None:
    storage = CloudStorage(data_dir=tmp_path)
    meta = {"series": "Culips", "title": "Episode 259", "duration": 1112.0, "starredIndices": [2, 5]}
    sentences = [
        {"index": 1, "start": 0.0, "end": 3.2, "text": "Hello world.", "zh": "你好世界。"},
        {"index": 2, "start": 3.2, "end": 6.5, "text": "Second line.", "zh": "第二句。"},
    ]
    saved = storage.save_episode(
        episode_id="ep-a1b2c3d4e5f6",
        meta=meta,
        sentences=sentences,
        audio_filename="audio.m4a",
        audio_bytes=b"FAKE-M4A-DATA-0123456789",
    )
    assert saved["id"] == "ep-a1b2c3d4e5f6"
    assert saved["sentenceCount"] == 2
    assert saved["audioSizeBytes"] == 24
    assert saved["audioExt"] == ".m4a"

    listed = storage.list_episodes()
    assert len(listed) == 1
    assert listed[0]["title"] == "Episode 259"

    detail = storage.get_episode("ep-a1b2c3d4e5f6")
    assert detail is not None
    assert len(detail["sentences"]) == 2
    assert detail["starredIndices"] == [2, 5]

    audio_info = storage.get_episode_audio_path("ep-a1b2c3d4e5f6")
    assert audio_info is not None
    audio_path, media_type = audio_info
    assert audio_path.read_bytes() == b"FAKE-M4A-DATA-0123456789"
    assert media_type == "audio/mp4"

    with pytest.raises(StorageValidationError):
        storage.save_episode("../bad", meta, sentences, "audio.m4a", b"123")
    with pytest.raises(StorageValidationError):
        storage.save_episode("ep-valid", meta, sentences, "evil.exe", b"123")

    assert storage.delete_episode("ep-a1b2c3d4e5f6") is True
    assert storage.delete_episode("ep-a1b2c3d4e5f6") is False
    assert storage.list_episodes() == []


def test_settings_from_env_parses_values(monkeypatch: pytest.MonkeyPatch, tmp_path: Path) -> None:
    monkeypatch.setenv("ENGLISH_LEARN_CLOUD_TOKEN", "abc-token")
    monkeypatch.setenv("ENGLISH_LEARN_CLOUD_DATA_DIR", str(tmp_path))
    monkeypatch.setenv("ENGLISH_LEARN_CLOUD_MAX_BACKUPS", "7")
    settings = CloudSettings.from_env()
    assert settings.token == "abc-token"
    assert settings.data_dir == tmp_path
    assert settings.max_backups == 7
