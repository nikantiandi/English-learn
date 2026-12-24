from __future__ import annotations

import io
import json
import sys
import zipfile
from pathlib import Path

CLOUD_ROOT = Path(__file__).resolve().parent.parent
if str(CLOUD_ROOT) not in sys.path:
    sys.path.insert(0, str(CLOUD_ROOT))

from deploy.migrate_v1 import migrate_v1_data
from server.config import CloudSettings
from server.db import CloudDatabase
from server.storage import CloudStorage


def _build_legacy_backup_zip() -> bytes:
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as zf:
        zf.writestr(
            "manifest.json",
            json.dumps({"format": "english-learn-full-backup", "exportedAt": "2026-12-23T10:00:00Z"}),
        )
        zf.writestr(
            "reading.json",
            json.dumps(
                {
                    "articles": [
                        {
                            "id": "legacy-art-1",
                            "title": "Legacy Article",
                            "content": "From v1 backup.",
                            "sourceType": "manual",
                            "wordCount": 3,
                            "createdAt": "2026-12-23T10:00:00Z",
                            "updatedAt": "2026-12-23T10:00:00Z",
                        }
                    ],
                    "progress": [],
                    "annotations": [],
                    "savedWords": [],
                    "aiCache": [],
                    "dailyStats": [],
                }
            ),
        )
    return buf.getvalue()


def test_migrate_v1_moves_legacy_backup_and_episodes_into_target_user_and_grants_admin(tmp_path: Path) -> None:
    # Prepare legacy v1 directory layout at tmp_path/backups & tmp_path/episodes
    legacy_backups = tmp_path / "backups"
    legacy_backups.mkdir(parents=True)
    (legacy_backups / "latest.zip").write_bytes(_build_legacy_backup_zip())
    (legacy_backups / "latest_meta.json").write_text(
        json.dumps({"uploadedAt": "2026-12-23T10:00:00Z", "sha256": "abc", "sizeBytes": 100}),
        encoding="utf-8",
    )

    legacy_ep = tmp_path / "episodes" / "ep-legacy-1"
    legacy_ep.mkdir(parents=True)
    (legacy_ep / "audio.mp3").write_bytes(b"ID3legacyaudio")
    (legacy_ep / "sentences.json").write_text(
        json.dumps([{"index": 1, "start": 0.0, "end": 3.0, "text": "Legacy line", "zh": "旧字幕"}]),
        encoding="utf-8",
    )
    (legacy_ep / "meta.json").write_text(
        json.dumps(
            {
                "id": "ep-legacy-1",
                "series": "Legacy",
                "title": "Old Episode",
                "duration": 3.0,
                "sentenceCount": 1,
                "audioFile": "audio.mp3",
                "audioSizeBytes": 14,
                "pushedAt": "2026-12-23T10:00:00Z",
            }
        ),
        encoding="utf-8",
    )

    settings = CloudSettings(data_dir=tmp_path, min_free_disk_mb=0)
    db = CloudDatabase(tmp_path / "cloud.db")
    alice = db.create_user(username="alice", password="password123", settings=settings)
    other = db.create_user(username="other", password="password123", settings=settings)
    db.close()

    summary = migrate_v1_data(data_dir=tmp_path, username="alice", grant_admin=True)
    assert summary["migratedBackup"] is True
    assert summary["migratedEpisodes"] == 1
    assert summary["grantedAdmin"] is True

    # Verify alice now has admin quota, legacy article in SQLite, legacy episode, and legacy backup
    db2 = CloudDatabase(tmp_path / "cloud.db")
    storage = CloudStorage(settings=settings, db=db2)
    try:
        alice_after = db2.get_user(alice["id"])
        assert alice_after["role"] == "admin"
        assert alice_after["storageQuotaBytes"] == settings.admin_quota_bytes

        alice_reading = db2.sync_reading(alice["id"], {"since": None})
        assert any(a["id"] == "legacy-art-1" for a in alice_reading["articles"])

        alice_eps = storage.list_episodes_for_user(alice["id"])
        assert any(e["id"] == "ep-legacy-1" for e in alice_eps)
        assert storage.get_latest_backup_path(alice["id"]) is not None

        # Other user was NOT affected
        other_reading = db2.sync_reading(other["id"], {"since": None})
        assert all(a["id"] != "legacy-art-1" for a in other_reading["articles"])
        assert storage.get_latest_backup_path(other["id"]) is None
    finally:
        db2.close()
