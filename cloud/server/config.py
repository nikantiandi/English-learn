from __future__ import annotations

import os
from dataclasses import dataclass
from pathlib import Path


def _env_int(name: str, default: int, *, minimum: int = 1) -> int:
    raw = os.environ.get(name, "").strip()
    if not raw:
        return default
    try:
        value = int(raw)
    except ValueError:
        return default
    return max(minimum, value)


@dataclass(frozen=True)
class CloudSettings:
    token: str
    data_dir: Path
    max_backups: int = 10
    max_backup_bytes: int = 150 * 1024 * 1024
    max_episode_bytes: int = 200 * 1024 * 1024
    host: str = "0.0.0.0"
    port: int = 8765

    @classmethod
    def from_env(cls) -> CloudSettings:
        token = os.environ.get("ENGLISH_LEARN_CLOUD_TOKEN", "").strip()
        data_dir_raw = os.environ.get("ENGLISH_LEARN_CLOUD_DATA_DIR", "").strip()
        data_dir = (
            Path(data_dir_raw).expanduser().resolve()
            if data_dir_raw
            else (Path(__file__).resolve().parent.parent / "data").resolve()
        )
        max_backups = _env_int("ENGLISH_LEARN_CLOUD_MAX_BACKUPS", 10, minimum=1)
        max_backup_mb = _env_int("ENGLISH_LEARN_CLOUD_MAX_BACKUP_MB", 150, minimum=1)
        max_episode_mb = _env_int("ENGLISH_LEARN_CLOUD_MAX_EPISODE_MB", 200, minimum=1)
        host = os.environ.get("ENGLISH_LEARN_CLOUD_HOST", "0.0.0.0").strip() or "0.0.0.0"
        port = _env_int("ENGLISH_LEARN_CLOUD_PORT", 8765, minimum=1)
        return cls(
            token=token,
            data_dir=data_dir,
            max_backups=max_backups,
            max_backup_bytes=max_backup_mb * 1024 * 1024,
            max_episode_bytes=max_episode_mb * 1024 * 1024,
            host=host,
            port=port,
        )
