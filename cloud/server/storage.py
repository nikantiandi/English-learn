from __future__ import annotations

import hashlib
import io
import json
import math
import os
import re
import shutil
import stat
import tempfile
import threading
import uuid
import zipfile
from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from typing import Any

from server.config import CloudSettings
from server.db import CloudDatabase

BACKUP_FORMAT = "english-learn-full-backup"
MAX_ZIP_ENTRY_BYTES = 100 * 1024 * 1024
MAX_ZIP_TOTAL_UNCOMPRESSED_BYTES = 200 * 1024 * 1024
MAX_ZIP_ENTRIES = 2000
_ZIP_READ_CHUNK_BYTES = 64 * 1024

EPISODE_ID_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$")
DEMO_PREFIX = "demo-"

ALLOWED_AUDIO_TYPES: dict[str, str] = {
    ".m4a": "audio/mp4",
    ".mp3": "audio/mpeg",
    ".aac": "audio/aac",
    ".ogg": "audio/ogg",
    ".opus": "audio/opus",
    ".wav": "audio/wav",
    ".flac": "audio/flac",
    ".webm": "audio/webm",
}


class StorageValidationError(ValueError):
    """Raised when uploaded backup or episode data fails validation (HTTP 400)."""


class QuotaExceededError(StorageValidationError):
    """Raised when upload exceeds user storage quota or file size limit (HTTP 413)."""


class DiskSpaceError(StorageValidationError):
    """Raised when server free disk space drops below safety floor (HTTP 507)."""


class ForbiddenResourceError(StorageValidationError):
    """Raised when modifying or deleting a protected resource such as shared demo (HTTP 403)."""


def _utc_now_iso() -> str:
    return (
        datetime.now(timezone.utc)
        .isoformat(timespec="milliseconds")
        .replace("+00:00", "Z")
    )


def _atomic_write_bytes(target: Path, data: bytes) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(
        prefix=f".{target.name}.",
        suffix=".tmp",
        dir=str(target.parent),
    )
    tmp_path = Path(tmp_name)
    try:
        with os.fdopen(fd, "wb") as handle:
            handle.write(data)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(tmp_path, target)
    except Exception:
        try:
            tmp_path.unlink(missing_ok=True)
        except OSError:
            pass
        raise


def _atomic_copy_file(src_path: Path, target: Path) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(
        prefix=f".{target.name}.",
        suffix=".tmp",
        dir=str(target.parent),
    )
    tmp_path = Path(tmp_name)
    try:
        with src_path.open("rb") as src, os.fdopen(fd, "wb") as dst:
            while True:
                chunk = src.read(_ZIP_READ_CHUNK_BYTES)
                if not chunk:
                    break
                dst.write(chunk)
            dst.flush()
            os.fsync(dst.fileno())
        os.replace(tmp_path, target)
    except Exception:
        try:
            tmp_path.unlink(missing_ok=True)
        except OSError:
            pass
        raise


def _sha256_file(path: Path) -> str:
    hasher = hashlib.sha256()
    with path.open("rb") as fh:
        while True:
            chunk = fh.read(_ZIP_READ_CHUNK_BYTES)
            if not chunk:
                break
            hasher.update(chunk)
    return hasher.hexdigest()


def _atomic_write_json(target: Path, payload: Any) -> None:
    encoded = json.dumps(payload, ensure_ascii=False, indent=2).encode("utf-8")
    _atomic_write_bytes(target, encoded)


def _read_json(path: Path) -> Any:
    if not path.is_file():
        return None
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return None


def _swap_directory(staging_dir: Path, target_dir: Path) -> None:
    backup_old: Path | None = None
    if target_dir.exists():
        backup_old = target_dir.parent / f".{target_dir.name}.old-{uuid.uuid4().hex[:8]}"
        os.replace(target_dir, backup_old)
    try:
        os.replace(staging_dir, target_dir)
    except Exception:
        if backup_old and backup_old.exists() and not target_dir.exists():
            os.replace(backup_old, target_dir)
        raise
    if backup_old and backup_old.exists():
        shutil.rmtree(backup_old, ignore_errors=True)


def _validate_zip_entry_name(name: str) -> str:
    if not name or "\\" in name or name.startswith("/") or ":" in name:
        raise StorageValidationError(f"非法压缩包路径：{name}")
    parts = Path(name).parts
    if any(part in ("..", "") for part in parts):
        raise StorageValidationError(f"压缩包包含越界路径：{name}")
    return name


def _parse_check_ins(raw: Any) -> dict[str, list[str]]:
    days: dict[str, list[str]] = {}
    if isinstance(raw, list):
        for item in raw:
            if isinstance(item, str) and len(item) == 10:
                days[item] = []
    elif isinstance(raw, dict):
        raw_days = raw.get("days")
        if isinstance(raw_days, dict):
            for day_key, sources in raw_days.items():
                if not isinstance(day_key, str) or len(day_key) != 10:
                    continue
                if isinstance(sources, list):
                    days[day_key] = [str(s) for s in sources if isinstance(s, str)]
                else:
                    days[day_key] = []
    return dict(sorted(days.items()))


def _compute_streaks(day_keys: list[str]) -> tuple[int, int]:
    parsed: list[date] = []
    for key in day_keys:
        try:
            parsed.append(date.fromisoformat(key))
        except ValueError:
            continue
    if not parsed:
        return 0, 0
    unique_days = sorted(set(parsed))
    longest = 1
    run = 1
    for prev, curr in zip(unique_days, unique_days[1:]):
        if curr - prev == timedelta(days=1):
            run += 1
            if run > longest:
                longest = run
        else:
            run = 1
    latest_run = 1
    for i in range(len(unique_days) - 1, 0, -1):
        if unique_days[i] - unique_days[i - 1] == timedelta(days=1):
            latest_run += 1
        else:
            break
    return latest_run, longest


def _dir_size_bytes(directory: Path) -> int:
    if not directory.exists():
        return 0
    total = 0
    for root, _, files in os.walk(directory):
        for name in files:
            try:
                total += (Path(root) / name).stat().st_size
            except OSError:
                continue
    return total


def _decode_json_bytes(raw: bytes | None) -> Any:
    if raw is None:
        return None
    try:
        return json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError):
        return None


def _safe_int(value: Any, default: int = 0) -> int:
    if value is None or isinstance(value, bool):
        return default
    try:
        if isinstance(value, float) and not math.isfinite(value):
            return default
        return int(value)
    except (TypeError, ValueError, OverflowError):
        return default


def _safe_float(value: Any, default: float = 0.0) -> float:
    if value is None or isinstance(value, bool):
        return default
    try:
        parsed = float(value)
    except (TypeError, ValueError, OverflowError):
        return default
    return parsed if math.isfinite(parsed) else default


def _normalize_sentences(sentences: list[Any]) -> list[dict[str, Any]]:
    normalized: list[dict[str, Any]] = []
    for idx, item in enumerate(sentences, start=1):
        if not isinstance(item, dict):
            continue
        text = str(item.get("text") or item.get("en") or "").strip()
        if not text:
            continue
        start = _safe_float(item.get("start"), 0.0)
        if start < 0:
            start = 0.0
        end = _safe_float(item.get("end"), start + 0.5)
        normalized.append(
            {
                "index": _safe_int(item.get("index"), idx),
                "start": start,
                "end": end if end > start else start + 0.5,
                "text": text,
                "zh": str(item.get("zh") or "").strip(),
            }
        )
    return normalized


class CloudStorage:
    def __init__(self, *, settings: CloudSettings, db: CloudDatabase) -> None:
        self.settings = settings
        self.db = db
        self.data_dir = Path(settings.data_dir)
        self.users_root = self.data_dir / "users"
        self.users_root.mkdir(parents=True, exist_ok=True)
        self._locks_guard = threading.Lock()
        self._user_locks: dict[str, threading.RLock] = {}

    def _lock_for_user(self, user_id: str) -> threading.RLock:
        with self._locks_guard:
            lock = self._user_locks.get(user_id)
            if lock is None:
                lock = threading.RLock()
                self._user_locks[user_id] = lock
            return lock

    def delete_user_storage(self, user_id: str) -> None:
        with self._lock_for_user(user_id):
            root = self.users_root / user_id
            if root.exists():
                shutil.rmtree(root, ignore_errors=True)
        with self._locks_guard:
            self._user_locks.pop(user_id, None)

    def _user_dir(self, user_id: str) -> Path:
        root = self.users_root / user_id
        (root / "backups" / "history").mkdir(parents=True, exist_ok=True)
        (root / "episodes").mkdir(parents=True, exist_ok=True)
        return root

    def _user_backups_dir(self, user_id: str) -> Path:
        return self._user_dir(user_id) / "backups"

    def _user_snapshot_dir(self, user_id: str) -> Path:
        return self._user_dir(user_id) / "snapshot"

    def _user_episodes_dir(self, user_id: str) -> Path:
        return self._user_dir(user_id) / "episodes"

    def user_storage_usage_bytes(self, user_id: str) -> int:
        root = self.users_root / user_id
        return _dir_size_bytes(root) + self.db.estimate_user_db_bytes(user_id)

    def _check_free_disk_floor(self, incoming_bytes: int) -> None:
        if self.settings.min_free_disk_mb <= 0:
            return
        usage = shutil.disk_usage(self.data_dir)
        free_bytes = usage[2] if isinstance(usage, tuple) else usage.free
        floor_bytes = self.settings.min_free_disk_mb * 1024 * 1024
        if free_bytes - incoming_bytes < floor_bytes:
            raise DiskSpaceError("服务器磁盘剩余空间不足，已暂停新文件上传以保护系统安全。")

    def _prune_history_files(
        self,
        user_id: str,
        *,
        max_keep: int,
        target_free_bytes: int = 0,
        quota_bytes: int = 0,
    ) -> None:
        history_dir = self._user_backups_dir(user_id) / "history"
        if not history_dir.is_dir():
            return
        files = sorted(
            history_dir.glob("*.zip"),
            key=lambda p: (p.stat().st_mtime_ns, p.name),
            reverse=True,
        )
        # First trim by count
        for stale in files[max_keep:]:
            stale.unlink(missing_ok=True)
        # Then if still over quota when adding target_free_bytes, prune oldest history files
        if quota_bytes > 0 and target_free_bytes > 0:
            remaining = sorted(
                history_dir.glob("*.zip"),
                key=lambda p: (p.stat().st_mtime_ns, p.name),
            )
            for oldest in remaining:
                if self.user_storage_usage_bytes(user_id) + target_free_bytes <= quota_bytes:
                    break
                oldest.unlink(missing_ok=True)

    # ------------------------------------------------------------------
    # Full Backups + LWW Merge into SQLite
    # ------------------------------------------------------------------

    def save_backup(
        self,
        user: dict[str, Any],
        zip_source: bytes | Path,
        *,
        precomputed_sha256: str | None = None,
    ) -> dict[str, Any]:
        user_id = str(user["id"])
        quota_bytes = int(user.get("storageQuotaBytes") or self.settings.user_quota_bytes)
        max_backups = int(user.get("maxBackups") or self.settings.user_max_backups)

        is_path = isinstance(zip_source, Path)
        zip_size = zip_source.stat().st_size if is_path else len(zip_source)
        if zip_size <= 0:
            raise StorageValidationError("备份文件不能为空。")
        if zip_size > self.settings.max_backup_bytes:
            raise QuotaExceededError("备份文件超过单次上传大小限制。")

        self._check_free_disk_floor(zip_size * 2)

        try:
            zf = zipfile.ZipFile(zip_source if is_path else io.BytesIO(zip_source), "r")
        except zipfile.BadZipFile as exc:
            raise StorageValidationError("上传的文件不是有效的 ZIP 压缩包。") from exc

        staging = self._user_dir(user_id) / f".snapshot-staging-{uuid.uuid4().hex[:8]}"
        staging.mkdir(parents=True, exist_ok=True)
        staging_resolved = staging.resolve()
        files_list: list[str] = []
        total_uncompressed = 0
        try:
            with zf:
                entry_count = 0
                for info in zf.infolist():
                    if info.is_dir():
                        continue
                    if stat.S_ISLNK(info.external_attr >> 16):
                        raise StorageValidationError("压缩包不允许包含符号链接。")
                    entry_count += 1
                    if entry_count > MAX_ZIP_ENTRIES:
                        raise StorageValidationError("压缩包条目数量超过限制。")
                    clean_name = _validate_zip_entry_name(info.filename)
                    dest = (staging / clean_name).resolve()
                    if staging_resolved not in dest.parents:
                        raise StorageValidationError(f"非法目标路径：{clean_name}")
                    dest.parent.mkdir(parents=True, exist_ok=True)

                    entry_bytes = 0
                    with zf.open(info, "r") as src, dest.open("wb") as out:
                        while True:
                            chunk = src.read(_ZIP_READ_CHUNK_BYTES)
                            if not chunk:
                                break
                            entry_bytes += len(chunk)
                            total_uncompressed += len(chunk)
                            if entry_bytes > MAX_ZIP_ENTRY_BYTES:
                                raise StorageValidationError(f"压缩包条目过大：{clean_name}")
                            if total_uncompressed > MAX_ZIP_TOTAL_UNCOMPRESSED_BYTES:
                                raise StorageValidationError("压缩包解压后总大小超过限制。")
                            out.write(chunk)
                    files_list.append(clean_name)

            manifest_path = staging / "manifest.json"
            if not manifest_path.is_file():
                raise StorageValidationError("备份压缩包缺少 manifest.json。")

            try:
                manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            except (UnicodeDecodeError, json.JSONDecodeError) as exc:
                raise StorageValidationError("manifest.json 不是有效的 JSON。") from exc

            if not isinstance(manifest, dict) or manifest.get("format") != BACKUP_FORMAT:
                raise StorageValidationError("不是受支持的 English-learn 全量备份格式。")
            manifest_version = manifest.get("version")
            if manifest_version is not None and manifest_version != 1:
                raise StorageValidationError("不支持的备份版本号。")

            # Re-check disk floor accounting for actual uncompressed snapshot bytes
            self._check_free_disk_floor(zip_size + total_uncompressed)

            sha256 = (
                precomputed_sha256
                or (_sha256_file(zip_source) if is_path else hashlib.sha256(zip_source).hexdigest())
            )
            uploaded_at = _utc_now_iso()
            exported_at = str(manifest.get("exportedAt") or "")
            files_list.sort()

            reading_data = _read_json(staging / "reading.json")
            practice_data = _read_json(staging / "practice.json")
            check_ins_raw = _read_json(staging / "state" / "check_ins.json")
            listening_raw = _read_json(staging / "state" / "listening_progress.json")
            vocab_review_raw = _read_json(staging / "state" / "vocab_review_state.json")
            check_ins = _parse_check_ins(check_ins_raw)

            counts = {
                "savedWords": len(reading_data.get("savedWords", []))
                if isinstance(reading_data, dict)
                else 0,
                "annotations": len(reading_data.get("annotations", []))
                if isinstance(reading_data, dict)
                else 0,
                "wrongBook": len(practice_data.get("wrongBook", []))
                if isinstance(practice_data, dict)
                else 0,
                "checkInDays": len(check_ins),
            }

            meta: dict[str, Any] = {
                "uploadedAt": uploaded_at,
                "exportedAt": exported_at,
                "sha256": sha256,
                "sizeBytes": zip_size,
                "files": files_list,
                "counts": counts,
            }

            with self._lock_for_user(user_id):
                backups_dir = self._user_backups_dir(user_id)
                history_dir = backups_dir / "history"
                latest_zip = backups_dir / "latest.zip"
                latest_meta = backups_dir / "latest_meta.json"
                snapshot_dir = self._user_snapshot_dir(user_id)

                # Estimate net growth: replacing latest.zip + snapshot, adding 1 history file
                prev_latest_size = latest_zip.stat().st_size if latest_zip.is_file() else 0
                prev_snapshot_size = _dir_size_bytes(snapshot_dir)
                base_other_usage = max(
                    0,
                    self.user_storage_usage_bytes(user_id) - prev_latest_size - prev_snapshot_size,
                )
                needed_min = zip_size + total_uncompressed
                if base_other_usage + needed_min + zip_size > quota_bytes:
                    self._prune_history_files(
                        user_id,
                        max_keep=max(0, max_backups - 1),
                        target_free_bytes=needed_min + zip_size,
                        quota_bytes=quota_bytes,
                    )
                current_other_usage = max(
                    0,
                    self.user_storage_usage_bytes(user_id) - prev_latest_size - prev_snapshot_size,
                )
                if current_other_usage + needed_min > quota_bytes:
                    raise QuotaExceededError("已超出当前账号的云端存储配额，请清理旧剧集或联系管理员扩容。")

                keep_history_copy = (current_other_usage + needed_min + zip_size) <= quota_bytes

                if keep_history_copy:
                    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S")
                    history_name = f"backup-{stamp}-{uuid.uuid4().hex[:6]}-{sha256[:8]}.zip"
                    if is_path:
                        _atomic_copy_file(zip_source, history_dir / history_name)
                    else:
                        _atomic_write_bytes(history_dir / history_name, zip_source)
                if is_path:
                    _atomic_copy_file(zip_source, latest_zip)
                else:
                    _atomic_write_bytes(latest_zip, zip_source)
                _swap_directory(staging, snapshot_dir)
                _atomic_write_json(latest_meta, meta)
                self._prune_history_files(user_id, max_keep=max_backups)
        except Exception:
            shutil.rmtree(staging, ignore_errors=True)
            raise

        # LWW-merge structured reading & listening progress from backup into SQLite
        vocab_reviews_list: list[dict[str, Any]] = []
        if isinstance(vocab_review_raw, dict):
            raw_items = vocab_review_raw.get("items")
            source_map = raw_items if isinstance(raw_items, dict) else vocab_review_raw
            for wid, entry in source_map.items():
                if not isinstance(entry, dict):
                    continue
                word_id = str(entry.get("wordId") or wid).strip()
                if word_id:
                    vocab_reviews_list.append({**entry, "wordId": word_id})

        if isinstance(reading_data, dict) or vocab_reviews_list:
            self.db.sync_reading(
                user_id,
                {
                    "since": None,
                    "articles": (reading_data.get("articles") or []) if isinstance(reading_data, dict) else [],
                    "progress": (reading_data.get("progress") or []) if isinstance(reading_data, dict) else [],
                    "annotations": (reading_data.get("annotations") or []) if isinstance(reading_data, dict) else [],
                    "savedWords": (reading_data.get("savedWords") or []) if isinstance(reading_data, dict) else [],
                    "aiCache": (reading_data.get("aiCache") or []) if isinstance(reading_data, dict) else [],
                    "vocabReviews": vocab_reviews_list,
                },
                return_changes=False,
            )
        if isinstance(listening_raw, dict):
            ep_map = listening_raw.get("episodes")
            if isinstance(ep_map, dict):
                progress_list: list[dict[str, Any]] = []
                for ep_id, item in ep_map.items():
                    if not isinstance(item, dict):
                        continue
                    candidate_id = str(item.get("episodeId") or ep_id).strip()
                    # Skip raw desktop filesystem paths (e.g. D:\...); only merge valid cloud IDs
                    if not EPISODE_ID_RE.match(candidate_id):
                        continue
                    progress_list.append({**item, "episodeId": candidate_id})
                if progress_list:
                    self.db.sync_listening(
                        user_id,
                        {"since": None, "progress": progress_list},
                        return_changes=False,
                    )

        return meta

    def get_latest_backup_meta(self, user_id: str) -> dict[str, Any] | None:
        with self._lock_for_user(user_id):
            meta_path = self.users_root / user_id / "backups" / "latest_meta.json"
            data = _read_json(meta_path)
            return data if isinstance(data, dict) else None

    def get_latest_backup_path(self, user_id: str) -> Path | None:
        path = self.users_root / user_id / "backups" / "latest.zip"
        return path if path.is_file() else None

    # ------------------------------------------------------------------
    # Shared Read-Only Demo Episodes & User Episodes
    # ------------------------------------------------------------------

    def _validate_episode_id(self, episode_id: str) -> str:
        clean = episode_id.strip()
        if not EPISODE_ID_RE.match(clean):
            raise StorageValidationError("无效的精听集 ID。")
        return clean

    def _is_demo_id(self, episode_id: str) -> bool:
        return episode_id.strip().lower().startswith(DEMO_PREFIX)

    def _list_shared_demos(self) -> list[dict[str, Any]]:
        demo_root = self.settings.resolved_shared_demo_dir()
        if not demo_root.is_dir():
            return []
        demos: list[dict[str, Any]] = []
        for entry in sorted(demo_root.iterdir(), key=lambda p: p.name):
            if not entry.is_dir() or entry.name.startswith("."):
                continue
            meta = _read_json(entry / "meta.json")
            if not isinstance(meta, dict):
                continue
            ep_id = str(meta.get("id") or entry.name)
            audio_file = str(meta.get("audioFile") or "audio.mp3")
            audio_path = entry / audio_file
            if not audio_path.is_file():
                continue
            sha = str(meta.get("audioSha256") or "")
            if not sha:
                sha = hashlib.sha256(audio_path.read_bytes()).hexdigest()
            demos.append(
                {
                    **meta,
                    "id": ep_id,
                    "audioFile": audio_file,
                    "audioExt": Path(audio_file).suffix.lower(),
                    "audioSizeBytes": audio_path.stat().st_size,
                    "audioSha256": sha,
                    "isDemo": True,
                }
            )
        return demos

    def _get_shared_demo_detail(self, episode_id: str) -> dict[str, Any] | None:
        demo_root = self.settings.resolved_shared_demo_dir()
        ep_dir = (demo_root / episode_id).resolve()
        if not demo_root.is_dir() or demo_root.resolve() not in ep_dir.parents or not ep_dir.is_dir():
            return None
        meta = _read_json(ep_dir / "meta.json")
        raw_sentences = _read_json(ep_dir / "subtitles.json")
        if raw_sentences is None:
            raw_sentences = _read_json(ep_dir / "sentences.json")
        if not isinstance(meta, dict) or not isinstance(raw_sentences, list):
            return None
        audio_file = str(meta.get("audioFile") or "audio.mp3")
        audio_path = (ep_dir / audio_file).resolve()
        if ep_dir not in audio_path.parents or not audio_path.is_file():
            return None
        sha = str(meta.get("audioSha256") or "") or hashlib.sha256(audio_path.read_bytes()).hexdigest()
        return {
            **meta,
            "id": str(meta.get("id") or episode_id),
            "audioFile": audio_file,
            "audioExt": Path(audio_file).suffix.lower(),
            "audioSizeBytes": audio_path.stat().st_size,
            "audioSha256": sha,
            "isDemo": True,
            "sentences": _normalize_sentences(raw_sentences),
            "audioUrl": f"/api/episodes/{episode_id}/audio",
        }

    def _get_shared_demo_audio_path(self, episode_id: str) -> tuple[Path, str, str] | None:
        demo_root = self.settings.resolved_shared_demo_dir()
        ep_dir = (demo_root / episode_id).resolve()
        if not demo_root.is_dir() or demo_root.resolve() not in ep_dir.parents or not ep_dir.is_dir():
            return None
        meta = _read_json(ep_dir / "meta.json")
        if not isinstance(meta, dict):
            return None
        audio_file = str(meta.get("audioFile") or "audio.mp3")
        ext = Path(audio_file).suffix.lower()
        media_type = ALLOWED_AUDIO_TYPES.get(ext)
        path = (ep_dir / audio_file).resolve()
        if not media_type or ep_dir not in path.parents or not path.is_file():
            return None
        sha = str(meta.get("audioSha256") or "") or hashlib.sha256(path.read_bytes()).hexdigest()
        return path, media_type, sha

    def save_episode(
        self,
        user: dict[str, Any],
        episode_id: str,
        meta: dict[str, Any],
        sentences: list[dict[str, Any]],
        audio_filename: str,
        audio_bytes: bytes | None = None,
        *,
        audio_path: Path | None = None,
        audio_sha256: str | None = None,
        audio_size_bytes: int | None = None,
    ) -> dict[str, Any]:
        user_id = str(user["id"])
        quota_bytes = int(user.get("storageQuotaBytes") or self.settings.user_quota_bytes)
        clean_id = self._validate_episode_id(episode_id)
        if self._is_demo_id(clean_id):
            raise ForbiddenResourceError("禁止覆盖公共示例精听 ID。")

        ext = Path(audio_filename).suffix.lower()
        if ext not in ALLOWED_AUDIO_TYPES:
            raise StorageValidationError(f"不支持的音频格式：{ext or '(无扩展名)'}")
        if audio_path is not None:
            resolved_size = (
                int(audio_size_bytes)
                if audio_size_bytes is not None
                else audio_path.stat().st_size
            )
        elif audio_bytes is not None:
            resolved_size = len(audio_bytes)
        else:
            resolved_size = 0
        if resolved_size <= 0:
            raise StorageValidationError("音频文件不能为空。")
        if resolved_size > self.settings.max_episode_bytes:
            raise QuotaExceededError("音频文件超过单集大小限制。")
        if not isinstance(sentences, list) or not sentences:
            raise StorageValidationError("字幕句子不能为空。")

        normalized_sentences = _normalize_sentences(sentences)
        if not normalized_sentences:
            raise StorageValidationError("没有有效的字幕句子。")

        self._check_free_disk_floor(resolved_size)

        raw_starred = meta.get("starredIndices")
        starred_indices = (
            sorted(
                {
                    _safe_int(x)
                    for x in raw_starred
                    if isinstance(x, (int, float)) and not isinstance(x, bool) and math.isfinite(float(x))
                }
            )
            if isinstance(raw_starred, list)
            else []
        )

        duration = _safe_float(meta.get("duration"), 0.0)
        if duration < 0:
            duration = 0.0
        if duration <= 0 and normalized_sentences:
            duration = float(normalized_sentences[-1]["end"])

        resolved_sha256 = (
            audio_sha256
            or (
                _sha256_file(audio_path)
                if audio_path is not None
                else hashlib.sha256(audio_bytes or b"").hexdigest()
            )
        )
        pushed_at = _utc_now_iso()
        record_meta: dict[str, Any] = {
            "id": clean_id,
            "series": str(meta.get("series") or "未分类").strip() or "未分类",
            "title": str(meta.get("title") or clean_id).strip() or clean_id,
            "duration": duration,
            "sentenceCount": len(normalized_sentences),
            "audioFile": f"audio{ext}",
            "audioExt": ext,
            "audioSizeBytes": resolved_size,
            "audioSha256": resolved_sha256,
            "starredIndices": starred_indices,
            "isDemo": False,
            "pushedAt": pushed_at,
        }

        with self._lock_for_user(user_id):
            episodes_dir = self._user_episodes_dir(user_id)
            target = episodes_dir / clean_id
            prev_size = _dir_size_bytes(target) if target.exists() else 0
            projected = self.user_storage_usage_bytes(user_id) - prev_size + resolved_size + 4096
            if projected > quota_bytes:
                raise QuotaExceededError("已超出当前账号的云端存储配额，无法上传新音频。")

            staging = episodes_dir / f".ep-staging-{uuid.uuid4().hex[:8]}"
            staging.mkdir(parents=True, exist_ok=True)
            try:
                if audio_path is not None:
                    _atomic_copy_file(audio_path, staging / f"audio{ext}")
                else:
                    _atomic_write_bytes(staging / f"audio{ext}", audio_bytes or b"")
                _atomic_write_json(staging / "sentences.json", normalized_sentences)
                _atomic_write_json(staging / "meta.json", record_meta)
                _swap_directory(staging, target)
            except Exception:
                shutil.rmtree(staging, ignore_errors=True)
                raise

        self.db.upsert_episode(user_id, record_meta)
        return record_meta

    def list_episodes_for_user(self, user_id: str) -> list[dict[str, Any]]:
        progress_map = self.db.get_listening_progress_map(user_id)
        items: list[dict[str, Any]] = []

        # User's own episodes (from DB + filesystem fallback)
        db_eps = self.db.list_episodes(user_id)
        for ep in db_eps:
            prog = progress_map.get(ep["id"])
            items.append({**ep, "progress": prog})

        # Append shared read-only demo episodes
        for demo in self._list_shared_demos():
            prog = progress_map.get(demo["id"])
            items.append({**demo, "progress": prog})

        return items

    def get_episode_for_user(self, user_id: str, episode_id: str) -> dict[str, Any] | None:
        try:
            clean_id = self._validate_episode_id(episode_id)
        except StorageValidationError:
            return None

        if self._is_demo_id(clean_id):
            detail = self._get_shared_demo_detail(clean_id)
            if detail is None:
                return None
            prog = self.db.get_listening_progress_map(user_id).get(clean_id)
            if prog:
                detail["progress"] = prog
                detail["starredIndices"] = prog.get("starredIndices", [])
            return detail

        db_ep = self.db.get_episode(user_id, clean_id)
        if db_ep is None:
            return None
        with self._lock_for_user(user_id):
            ep_dir = self.users_root / user_id / "episodes" / clean_id
            sentences = _read_json(ep_dir / "sentences.json")
            if sentences is None:
                sentences = _read_json(ep_dir / "subtitles.json")
            meta_disk = _read_json(ep_dir / "meta.json")
        if not isinstance(sentences, list):
            return None
        prog = self.db.get_listening_progress_map(user_id).get(clean_id)
        starred = (
            prog.get("starredIndices", [])
            if prog
            else (meta_disk.get("starredIndices", []) if isinstance(meta_disk, dict) else [])
        )
        return {
            **db_ep,
            "starredIndices": starred,
            "progress": prog,
            "sentences": _normalize_sentences(sentences),
            "audioUrl": f"/api/episodes/{clean_id}/audio",
        }

    def get_episode_audio_path(self, user_id: str, episode_id: str) -> tuple[Path, str, str] | None:
        try:
            clean_id = self._validate_episode_id(episode_id)
        except StorageValidationError:
            return None

        if self._is_demo_id(clean_id):
            return self._get_shared_demo_audio_path(clean_id)

        db_ep = self.db.get_episode(user_id, clean_id)
        if db_ep is None:
            return None
        ep_dir = (self.users_root / user_id / "episodes" / clean_id).resolve()
        audio_file = str(db_ep.get("audioFile") or "")
        ext = Path(audio_file).suffix.lower()
        media_type = ALLOWED_AUDIO_TYPES.get(ext)
        if not audio_file or not media_type:
            return None
        path = (ep_dir / audio_file).resolve()
        if ep_dir not in path.parents or not path.is_file():
            return None
        sha = str(db_ep.get("audioSha256") or "") or hashlib.sha256(path.read_bytes()).hexdigest()
        return path, media_type, sha

    def delete_episode_for_user(self, user_id: str, episode_id: str) -> bool:
        try:
            clean_id = self._validate_episode_id(episode_id)
        except StorageValidationError:
            return False

        if self._is_demo_id(clean_id):
            raise ForbiddenResourceError("公共示例精听音频为只读资源，不可删除。")

        with self._lock_for_user(user_id):
            deleted = self.db.soft_delete_episode(user_id, clean_id)
            ep_dir = self.users_root / user_id / "episodes" / clean_id
            if ep_dir.is_dir():
                shutil.rmtree(ep_dir, ignore_errors=True)
                return True
            return deleted

    # ------------------------------------------------------------------
    # Review Data Readers (for fallback Web UI, scoped strictly to user)
    # ------------------------------------------------------------------

    def read_overview_for_user(self, user: dict[str, Any]) -> dict[str, Any]:
        user_id = str(user["id"])
        with self._lock_for_user(user_id):
            meta = self.get_latest_backup_meta(user_id)
            snapshot_dir = self.users_root / user_id / "snapshot"
            practice = _read_json(snapshot_dir / "practice.json")
            check_ins_raw = _read_json(snapshot_dir / "state" / "check_ins.json")
            reading_snap = _read_json(snapshot_dir / "reading.json")

        check_in_days = _parse_check_ins(check_ins_raw)
        latest_streak, longest_streak = _compute_streaks(list(check_in_days.keys()))

        progress_map = self.db.get_listening_progress_map(user_id)
        total_listened_seconds = sum(int(p.get("listenedSeconds") or 0) for p in progress_map.values())
        completed_episodes = sum(1 for p in progress_map.values() if p.get("completed"))
        total_starred = sum(len(p.get("starredIndices") or []) for p in progress_map.values())

        reading_counts = self.db.get_user_reading_counts(user_id)
        reading_minutes = 0
        reading_words = 0
        if isinstance(reading_snap, dict):
            for stat in reading_snap.get("dailyStats") or []:
                if isinstance(stat, dict):
                    reading_minutes += int(stat.get("activeSeconds") or 0)
                    reading_words += int(stat.get("wordsRead") or 0)
            reading_minutes //= 60

        submitted_attempts = 0
        active_wrong = 0
        total_wrong = 0
        total_obj = 0
        correct_obj = 0
        if isinstance(practice, dict):
            for att in practice.get("attempts") or []:
                if isinstance(att, dict) and att.get("status") == "submitted":
                    submitted_attempts += 1
                    total_obj += int(att.get("totalObjectiveCount") or 0)
                    correct_obj += int(att.get("correctObjectiveCount") or 0)
            for item in practice.get("wrongBook") or []:
                if isinstance(item, dict):
                    total_wrong += 1
                    if item.get("status", "active") == "active":
                        active_wrong += 1

        episodes_list = self.list_episodes_for_user(user_id)
        return {
            "user": user,
            "hasBackup": meta is not None,
            "backup": meta,
            "checkIns": {
                "totalDays": len(check_in_days),
                "latestStreak": latest_streak,
                "longestStreak": longest_streak,
                "days": check_in_days,
            },
            "listening": {
                "totalListenedSeconds": total_listened_seconds,
                "completedEpisodeCount": completed_episodes,
                "totalStarredCount": total_starred,
                "cloudEpisodeCount": len(episodes_list),
            },
            "reading": {
                **reading_counts,
                "totalMinutes": reading_minutes,
                "totalWordsRead": reading_words,
            },
            "practice": {
                "submittedAttempts": submitted_attempts,
                "activeWrongCount": active_wrong,
                "totalWrongCount": total_wrong,
                "accuracyPercent": round(correct_obj * 100 / total_obj) if total_obj > 0 else None,
            },
            "storageUsageBytes": self.user_storage_usage_bytes(user_id),
            "storageQuotaBytes": int(user.get("storageQuotaBytes") or self.settings.user_quota_bytes),
        }

    def read_vocabulary_for_user(
        self,
        user_id: str,
        *,
        query: str = "",
        source_type: str = "all",
    ) -> dict[str, Any]:
        snapshot = self.db.get_reading_review_snapshot(user_id)
        article_titles = snapshot["articleTitles"]
        q = query.strip().lower()
        src_filter = source_type.strip().lower() or "all"

        active_words = snapshot["savedWords"]
        filtered_words: list[dict[str, Any]] = []
        for word in active_words:
            w_src = str(word.get("sourceType") or "reading").lower()
            if src_filter != "all" and w_src != src_filter:
                continue
            if q:
                haystack = " ".join(
                    str(word.get(k) or "")
                    for k in ("lemma", "definition", "contextMeaning", "note", "sentence", "sourceTitle")
                ).lower()
                if q not in haystack:
                    continue
            filtered_words.append(
                {
                    **word,
                    "sourceTitle": word.get("sourceTitle")
                    or article_titles.get(str(word.get("articleId") or ""), ""),
                }
            )
        filtered_words.sort(key=lambda item: str(item.get("createdAt") or ""), reverse=True)

        active_anns = snapshot["annotations"]
        filtered_anns: list[dict[str, Any]] = []
        for ann in active_anns:
            title = article_titles.get(str(ann.get("articleId") or ""), "")
            if q:
                haystack = " ".join(
                    [
                        str(ann.get("selectedText") or ""),
                        str(ann.get("meaning") or ""),
                        str(ann.get("note") or ""),
                        title,
                    ]
                ).lower()
                if q not in haystack:
                    continue
            filtered_anns.append({**ann, "articleTitle": title})
        filtered_anns.sort(key=lambda item: str(item.get("createdAt") or ""), reverse=True)

        return {
            "savedWords": filtered_words,
            "annotations": filtered_anns,
            "totalWords": len(active_words),
            "totalAnnotations": len(active_anns),
        }

    def read_wrong_book_for_user(
        self,
        user_id: str,
        *,
        status: str = "active",
        exam_type: str = "all",
    ) -> dict[str, Any]:
        with self._lock_for_user(user_id):
            practice = _read_json(self.users_root / user_id / "snapshot" / "practice.json")
        if not isinstance(practice, dict):
            return {"items": [], "totalCount": 0, "activeCount": 0}

        explanations_by_q: dict[str, list[dict[str, Any]]] = {}
        for exp in practice.get("aiExplanations") or []:
            if not isinstance(exp, dict):
                continue
            qkey = str(exp.get("questionKey") or "")
            if not qkey:
                continue
            explanations_by_q.setdefault(qkey, []).append(
                {
                    "cacheKey": exp.get("cacheKey", ""),
                    "kind": exp.get("kind", ""),
                    "modelName": exp.get("modelName", ""),
                    "contentMarkdown": exp.get("contentMarkdown", ""),
                    "suggestedScore": exp.get("suggestedScore"),
                    "createdAt": exp.get("createdAt") or 0,
                }
            )
        for items in explanations_by_q.values():
            items.sort(key=lambda x: int(x.get("createdAt") or 0), reverse=True)

        raw_wrong = [w for w in (practice.get("wrongBook") or []) if isinstance(w, dict)]
        status_filter = status.strip().lower() or "active"
        exam_filter = exam_type.strip().lower() or "all"
        active_count = sum(1 for w in raw_wrong if str(w.get("status") or "active") == "active")

        filtered: list[dict[str, Any]] = []
        for entry in raw_wrong:
            w_status = str(entry.get("status") or "active").lower()
            w_exam = str(entry.get("examType") or "").lower()
            if status_filter != "all" and w_status != status_filter:
                continue
            if exam_filter != "all" and w_exam != exam_filter:
                continue
            qkey = str(entry.get("questionKey") or "")
            filtered.append(
                {
                    "questionKey": qkey,
                    "paperId": entry.get("paperId", ""),
                    "unitId": entry.get("unitId", ""),
                    "examType": entry.get("examType", ""),
                    "year": entry.get("year"),
                    "sectionKind": entry.get("sectionKind", ""),
                    "questionNumber": entry.get("questionNumber"),
                    "wrongCount": int(entry.get("wrongCount") or 1),
                    "lastWrongAnswer": entry.get("lastWrongAnswer") or "",
                    "lastWrongAt": int(entry.get("lastWrongAt") or 0),
                    "status": w_status,
                    "userNote": entry.get("userNote") or "",
                    "explanations": explanations_by_q.get(qkey, []),
                }
            )
        filtered.sort(key=lambda item: int(item.get("lastWrongAt") or 0), reverse=True)
        return {
            "items": filtered,
            "totalCount": len(raw_wrong),
            "activeCount": active_count,
        }
