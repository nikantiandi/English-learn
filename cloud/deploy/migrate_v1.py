#!/usr/bin/env python3
"""Explicit administrator CLI to migrate legacy v1 single-user cloud data into a v2 user account.

Usage on ECS:
  /opt/english-learn-cloud/.venv/bin/python /opt/english-learn-cloud/deploy/migrate_v1.py \
      --data-dir /opt/english-learn-cloud/data --username <your_username> --grant-admin
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

CLOUD_ROOT = Path(__file__).resolve().parent.parent
if str(CLOUD_ROOT) not in sys.path:
    sys.path.insert(0, str(CLOUD_ROOT))

from server.config import CloudSettings
from server.db import CloudDatabase
from server.storage import CloudStorage


def migrate_v1_data(
    *,
    data_dir: Path,
    username: str,
    grant_admin: bool = False,
) -> dict[str, Any]:
    data_dir = Path(data_dir).resolve()
    settings = CloudSettings(data_dir=data_dir, min_free_disk_mb=0)
    db = CloudDatabase(data_dir / "cloud.db")
    try:
        user = db.get_user_by_username(username)
        if user is None:
            raise ValueError(f"找不到用户 '{username}'，请先在 App 或网页端注册该账号。")

        if grant_admin:
            user = db.set_user_role_and_quota(
                user["id"],
                role="admin",
                quota_bytes=settings.admin_quota_bytes,
                max_backups=settings.admin_max_backups,
            )

        storage = CloudStorage(settings=settings, db=db)

        migrated_backup = False
        legacy_latest_zip = data_dir / "backups" / "latest.zip"
        if legacy_latest_zip.is_file():
            storage.save_backup(user, legacy_latest_zip.read_bytes())
            migrated_backup = True

        migrated_episodes = 0
        legacy_episodes_dir = data_dir / "episodes"
        if legacy_episodes_dir.is_dir():
            for ep_dir in sorted(legacy_episodes_dir.iterdir(), key=lambda p: p.name):
                if not ep_dir.is_dir() or ep_dir.name.startswith("."):
                    continue
                meta_path = ep_dir / "meta.json"
                sent_path = ep_dir / "sentences.json"
                if not meta_path.is_file() or not sent_path.is_file():
                    continue
                meta = json.loads(meta_path.read_text(encoding="utf-8"))
                sentences = json.loads(sent_path.read_text(encoding="utf-8"))
                audio_file = str(meta.get("audioFile") or "")
                audio_path = ep_dir / audio_file
                if not audio_file or not audio_path.is_file():
                    continue
                storage.save_episode(
                    user=user,
                    episode_id=str(meta.get("id") or ep_dir.name),
                    meta=meta,
                    sentences=sentences,
                    audio_filename=audio_file,
                    audio_bytes=audio_path.read_bytes(),
                )
                migrated_episodes += 1

        return {
            "username": user["username"],
            "userId": user["id"],
            "grantedAdmin": grant_admin,
            "migratedBackup": migrated_backup,
            "migratedEpisodes": migrated_episodes,
        }
    finally:
        db.close()


def main() -> None:
    parser = argparse.ArgumentParser(description="Migrate legacy v1 English-learn cloud data into a v2 user.")
    parser.add_argument(
        "--data-dir",
        default="/opt/english-learn-cloud/data",
        help="Path to the cloud data directory (default: /opt/english-learn-cloud/data)",
    )
    parser.add_argument("--username", required=True, help="Target registered v2 username")
    parser.add_argument("--grant-admin", action="store_true", help="Grant admin role and 5 GiB quota")
    args = parser.parse_args()

    result = migrate_v1_data(
        data_dir=Path(args.data_dir),
        username=args.username,
        grant_admin=args.grant_admin,
    )
    print(json.dumps(result, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
