from __future__ import annotations

import os
from dataclasses import dataclass, field
from pathlib import Path


def _env_int(name: str, default: int, *, minimum: int = 0) -> int:
    raw = os.environ.get(name, "").strip()
    if not raw:
        return default
    try:
        value = int(raw)
    except ValueError:
        return default
    return max(minimum, value)


def _env_bool(name: str, default: bool) -> bool:
    raw = os.environ.get(name, "").strip().lower()
    if not raw:
        return default
    if raw in ("1", "true", "yes", "on"):
        return True
    if raw in ("0", "false", "no", "off"):
        return False
    return default


def _env_csv_lower_set(name: str) -> frozenset[str]:
    raw = os.environ.get(name, "").strip()
    if not raw:
        return frozenset()
    return frozenset(part.strip().lower() for part in raw.split(",") if part.strip())


@dataclass(frozen=True)
class CloudSettings:
    data_dir: Path
    shared_demo_dir: Path | None = None
    allow_register: bool = False
    invite_code: str = ""
    max_users: int = 50
    min_free_disk_mb: int = 3072
    admin_users: frozenset[str] = field(default_factory=frozenset)
    user_quota_bytes: int = 300 * 1024 * 1024
    admin_quota_bytes: int = 5 * 1024 * 1024 * 1024
    user_max_backups: int = 3
    admin_max_backups: int = 10
    max_backup_bytes: int = 150 * 1024 * 1024
    max_episode_bytes: int = 200 * 1024 * 1024
    host: str = "0.0.0.0"
    port: int = 8765
    trust_proxy: bool = False
    legacy_token: str = ""

    def resolved_shared_demo_dir(self) -> Path:
        if self.shared_demo_dir is not None:
            return Path(self.shared_demo_dir)
        data_demo = self.data_dir / "shared_demo"
        if data_demo.is_dir():
            return data_demo
        return (Path(__file__).resolve().parent.parent / "demo").resolve()

    @classmethod
    def from_env(cls) -> CloudSettings:
        data_dir_raw = os.environ.get("ENGLISH_LEARN_CLOUD_DATA_DIR", "").strip()
        data_dir = (
            Path(data_dir_raw).expanduser().resolve()
            if data_dir_raw
            else (Path(__file__).resolve().parent.parent / "data").resolve()
        )
        shared_demo_raw = os.environ.get("ENGLISH_LEARN_CLOUD_SHARED_DEMO_DIR", "").strip()
        shared_demo_dir = Path(shared_demo_raw).expanduser().resolve() if shared_demo_raw else None

        allow_register = _env_bool("ENGLISH_LEARN_CLOUD_ALLOW_REGISTER", False)
        invite_code = os.environ.get("ENGLISH_LEARN_CLOUD_INVITE_CODE", "").strip()
        max_users = _env_int("ENGLISH_LEARN_CLOUD_MAX_USERS", 50, minimum=1)
        min_free_disk_mb = _env_int("ENGLISH_LEARN_CLOUD_MIN_FREE_DISK_MB", 3072, minimum=0)
        admin_users = _env_csv_lower_set("ENGLISH_LEARN_CLOUD_ADMIN_USERS")
        user_quota_mb = _env_int("ENGLISH_LEARN_CLOUD_USER_QUOTA_MB", 300, minimum=10)
        admin_quota_mb = _env_int("ENGLISH_LEARN_CLOUD_ADMIN_QUOTA_MB", 5120, minimum=100)
        user_max_backups = _env_int("ENGLISH_LEARN_CLOUD_USER_MAX_BACKUPS", 3, minimum=1)
        admin_max_backups = _env_int("ENGLISH_LEARN_CLOUD_ADMIN_MAX_BACKUPS", 10, minimum=1)
        max_backup_mb = _env_int("ENGLISH_LEARN_CLOUD_MAX_BACKUP_MB", 150, minimum=1)
        max_episode_mb = _env_int("ENGLISH_LEARN_CLOUD_MAX_EPISODE_MB", 200, minimum=1)
        host = os.environ.get("ENGLISH_LEARN_CLOUD_HOST", "0.0.0.0").strip() or "0.0.0.0"
        port = _env_int("ENGLISH_LEARN_CLOUD_PORT", 8765, minimum=1)
        trust_proxy = _env_bool("ENGLISH_LEARN_CLOUD_TRUST_PROXY", False)
        legacy_token = os.environ.get("ENGLISH_LEARN_CLOUD_TOKEN", "").strip()

        return cls(
            data_dir=data_dir,
            shared_demo_dir=shared_demo_dir,
            allow_register=allow_register,
            invite_code=invite_code,
            max_users=max_users,
            min_free_disk_mb=min_free_disk_mb,
            admin_users=admin_users,
            user_quota_bytes=user_quota_mb * 1024 * 1024,
            admin_quota_bytes=admin_quota_mb * 1024 * 1024,
            user_max_backups=user_max_backups,
            admin_max_backups=admin_max_backups,
            max_backup_bytes=max_backup_mb * 1024 * 1024,
            max_episode_bytes=max_episode_mb * 1024 * 1024,
            host=host,
            port=port,
            trust_proxy=trust_proxy,
            legacy_token=legacy_token,
        )
