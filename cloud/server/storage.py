from __future__ import annotations

import hashlib
import io
import json
import os
import re
import shutil
import tempfile
import threading
import uuid
import zipfile
from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from typing import Any

BACKUP_FORMAT = "english-learn-full-backup"
MAX_ZIP_ENTRY_BYTES = 100 * 1024 * 1024
MAX_ZIP_TOTAL_UNCOMPRESSED_BYTES = 200 * 1024 * 1024

EPISODE_ID_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$")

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
    """Raised when uploaded backup or episode data fails validation."""


def _utc_now_iso() -> str:
    return datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")


def _atomic_write_bytes(target: Path, data: bytes) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=f".{target.name}.", suffix=".tmp", dir=str(target.parent))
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
    """Replace target_dir with staging_dir cleanly across Linux and Windows."""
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
    # Current streak ending on the latest recorded day if within today/yesterday,
    # otherwise consecutive streak ending on the latest check-in day.
    latest_run = 1
    for i in range(len(unique_days) - 1, 0, -1):
        if unique_days[i] - unique_days[i - 1] == timedelta(days=1):
            latest_run += 1
        else:
            break
    return latest_run, longest


class CloudStorage:
    def __init__(
        self,
        data_dir: Path,
        *,
        max_backups: int = 10,
        max_backup_bytes: int = 150 * 1024 * 1024,
        max_episode_bytes: int = 200 * 1024 * 1024,
    ) -> None:
        self.data_dir = Path(data_dir)
        self.max_backups = max(1, int(max_backups))
        self.max_backup_bytes = max(1, int(max_backup_bytes))
        self.max_episode_bytes = max(1, int(max_episode_bytes))
        self._lock = threading.Lock()

        self.backups_dir = self.data_dir / "backups"
        self.history_dir = self.backups_dir / "history"
        self.latest_zip_path = self.backups_dir / "latest.zip"
        self.latest_meta_path = self.backups_dir / "latest_meta.json"
        self.snapshot_dir = self.data_dir / "snapshot"
        self.episodes_dir = self.data_dir / "episodes"

        for directory in (self.history_dir, self.episodes_dir):
            directory.mkdir(parents=True, exist_ok=True)

    # ------------------------------------------------------------------
    # Backups & Snapshots
    # ------------------------------------------------------------------

    def save_backup(self, zip_bytes: bytes) -> dict[str, Any]:
        if not zip_bytes:
            raise StorageValidationError("备份文件不能为空。")
        if len(zip_bytes) > self.max_backup_bytes:
            raise StorageValidationError("备份文件超过大小限制。")

        try:
            zf = zipfile.ZipFile(io.BytesIO(zip_bytes), "r")
        except zipfile.BadZipFile as exc:
            raise StorageValidationError("上传的文件不是有效的 ZIP 压缩包。") from exc

        extracted: dict[str, bytes] = {}
        total_uncompressed = 0
        with zf:
            for info in zf.infolist():
                if info.is_dir():
                    continue
                clean_name = _validate_zip_entry_name(info.filename)
                if info.file_size > MAX_ZIP_ENTRY_BYTES:
                    raise StorageValidationError(f"压缩包条目过大：{clean_name}")
                total_uncompressed += info.file_size
                if total_uncompressed > MAX_ZIP_TOTAL_UNCOMPRESSED_BYTES:
                    raise StorageValidationError("压缩包解压后总大小超过限制。")
                raw_entry = zf.read(info)
                if len(raw_entry) > MAX_ZIP_ENTRY_BYTES:
                    raise StorageValidationError(f"压缩包条目过大：{clean_name}")
                extracted[clean_name] = raw_entry

        if "manifest.json" not in extracted:
            raise StorageValidationError("备份压缩包缺少 manifest.json。")

        try:
            manifest = json.loads(extracted["manifest.json"].decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
            raise StorageValidationError("manifest.json 不是有效的 JSON。") from exc

        if not isinstance(manifest, dict) or manifest.get("format") != BACKUP_FORMAT:
            raise StorageValidationError("不是受支持的 English-learn 全量备份格式。")

        sha256 = hashlib.sha256(zip_bytes).hexdigest()
        uploaded_at = _utc_now_iso()
        exported_at = str(manifest.get("exportedAt") or "")
        files_list = sorted(extracted.keys())

        reading_data = self._decode_json_bytes(extracted.get("reading.json"))
        practice_data = self._decode_json_bytes(extracted.get("practice.json"))
        check_ins_raw = self._decode_json_bytes(extracted.get("state/check_ins.json"))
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
            "sizeBytes": len(zip_bytes),
            "files": files_list,
            "counts": counts,
        }

        with self._lock:
            staging = self.data_dir / f".snapshot-staging-{uuid.uuid4().hex[:8]}"
            staging.mkdir(parents=True, exist_ok=True)
            try:
                for rel_name, content in extracted.items():
                    dest = (staging / rel_name).resolve()
                    if staging.resolve() not in dest.parents:
                        raise StorageValidationError(f"非法目标路径：{rel_name}")
                    dest.parent.mkdir(parents=True, exist_ok=True)
                    dest.write_bytes(content)

                stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S")
                history_name = f"backup-{stamp}-{uuid.uuid4().hex[:6]}-{sha256[:8]}.zip"
                _atomic_write_bytes(self.history_dir / history_name, zip_bytes)
                _atomic_write_bytes(self.latest_zip_path, zip_bytes)
                _swap_directory(staging, self.snapshot_dir)
                _atomic_write_json(self.latest_meta_path, meta)
                self._prune_history()
            except Exception:
                shutil.rmtree(staging, ignore_errors=True)
                raise

        return meta

    def _decode_json_bytes(self, raw: bytes | None) -> Any:
        if raw is None:
            return None
        try:
            return json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            return None

    def _prune_history(self) -> None:
        files = sorted(
            self.history_dir.glob("*.zip"),
            key=lambda p: (p.stat().st_mtime_ns, p.name),
            reverse=True,
        )
        for stale in files[self.max_backups :]:
            stale.unlink(missing_ok=True)

    def get_latest_backup_meta(self) -> dict[str, Any] | None:
        data = _read_json(self.latest_meta_path)
        return data if isinstance(data, dict) else None

    def get_latest_backup_path(self) -> Path | None:
        return self.latest_zip_path if self.latest_zip_path.is_file() else None

    # ------------------------------------------------------------------
    # Review Data Readers (from extracted snapshot)
    # ------------------------------------------------------------------

    def read_overview(self) -> dict[str, Any]:
        meta = self.get_latest_backup_meta()
        reading = _read_json(self.snapshot_dir / "reading.json")
        practice = _read_json(self.snapshot_dir / "practice.json")
        check_ins_raw = _read_json(self.snapshot_dir / "state" / "check_ins.json")
        listening_raw = _read_json(self.snapshot_dir / "state" / "listening_progress.json")

        check_in_days = _parse_check_ins(check_ins_raw)
        latest_streak, longest_streak = _compute_streaks(list(check_in_days.keys()))

        # Listening stats
        total_listened_seconds = 0
        completed_episodes = 0
        total_starred = 0
        if isinstance(listening_raw, dict):
            episodes_map = listening_raw.get("episodes")
            if isinstance(episodes_map, dict):
                for ep in episodes_map.values():
                    if not isinstance(ep, dict):
                        continue
                    total_listened_seconds += int(ep.get("listenedSeconds") or 0)
                    if ep.get("completed"):
                        completed_episodes += 1
                    starred = ep.get("starredIndices")
                    if isinstance(starred, list):
                        total_starred += len(starred)

        # Reading stats
        article_count = 0
        completed_articles = 0
        saved_word_count = 0
        annotation_count = 0
        reading_minutes = 0
        reading_words = 0
        if isinstance(reading, dict):
            articles = reading.get("articles") or []
            active_article_ids: set[str] = set()
            for art in articles:
                if isinstance(art, dict) and not art.get("deletedAt"):
                    article_count += 1
                    if isinstance(art.get("id"), str):
                        active_article_ids.add(art["id"])
            for prog in reading.get("progress") or []:
                if (
                    isinstance(prog, dict)
                    and prog.get("articleId") in active_article_ids
                    and prog.get("completedAt")
                ):
                    completed_articles += 1
            saved_word_count = len(reading.get("savedWords") or [])
            annotation_count = len(reading.get("annotations") or [])
            for stat in reading.get("dailyStats") or []:
                if isinstance(stat, dict):
                    reading_minutes += int(stat.get("activeSeconds") or 0)
                    reading_words += int(stat.get("wordsRead") or 0)
            reading_minutes //= 60

        # Practice stats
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

        episodes_list = self.list_episodes()
        return {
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
                "articleCount": article_count,
                "completedArticleCount": completed_articles,
                "savedWordCount": saved_word_count,
                "annotationCount": annotation_count,
                "totalMinutes": reading_minutes,
                "totalWordsRead": reading_words,
            },
            "practice": {
                "submittedAttempts": submitted_attempts,
                "activeWrongCount": active_wrong,
                "totalWrongCount": total_wrong,
                "accuracyPercent": round(correct_obj * 100 / total_obj) if total_obj > 0 else None,
            },
            "storageUsageBytes": self.storage_usage_bytes(),
        }

    def read_vocabulary(
        self,
        *,
        query: str = "",
        source_type: str = "all",
    ) -> dict[str, Any]:
        reading = _read_json(self.snapshot_dir / "reading.json")
        if not isinstance(reading, dict):
            return {"savedWords": [], "annotations": [], "totalWords": 0, "totalAnnotations": 0}

        article_titles: dict[str, str] = {}
        for art in reading.get("articles") or []:
            if isinstance(art, dict) and isinstance(art.get("id"), str):
                article_titles[art["id"]] = str(art.get("title") or "")

        q = query.strip().lower()
        src_filter = source_type.strip().lower() or "all"

        raw_words = [w for w in (reading.get("savedWords") or []) if isinstance(w, dict)]
        filtered_words: list[dict[str, Any]] = []
        for word in raw_words:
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
                    "id": word.get("id", ""),
                    "lemma": word.get("lemma", ""),
                    "definition": word.get("definition", ""),
                    "pronunciation": word.get("pronunciation") or "",
                    "contextMeaning": word.get("contextMeaning") or "",
                    "note": word.get("note") or "",
                    "sentence": word.get("sentence") or "",
                    "sentenceTranslation": word.get("sentenceTranslation") or "",
                    "sourceType": w_src,
                    "sourceTitle": word.get("sourceTitle")
                    or article_titles.get(str(word.get("articleId") or ""), ""),
                    "createdAt": word.get("createdAt") or "",
                }
            )
        filtered_words.sort(key=lambda item: str(item.get("createdAt") or ""), reverse=True)

        raw_annotations = [a for a in (reading.get("annotations") or []) if isinstance(a, dict)]
        filtered_annotations: list[dict[str, Any]] = []
        for ann in raw_annotations:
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
            filtered_annotations.append(
                {
                    "id": ann.get("id", ""),
                    "kind": ann.get("kind") or "note",
                    "selectedText": ann.get("selectedText") or "",
                    "meaning": ann.get("meaning") or "",
                    "note": ann.get("note") or "",
                    "articleTitle": title,
                    "createdAt": ann.get("createdAt") or "",
                }
            )
        filtered_annotations.sort(key=lambda item: str(item.get("createdAt") or ""), reverse=True)

        return {
            "savedWords": filtered_words,
            "annotations": filtered_annotations,
            "totalWords": len(raw_words),
            "totalAnnotations": len(raw_annotations),
        }

    def read_wrong_book(
        self,
        *,
        status: str = "active",
        exam_type: str = "all",
    ) -> dict[str, Any]:
        practice = _read_json(self.snapshot_dir / "practice.json")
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

    # ------------------------------------------------------------------
    # Listening Episodes (Selectively Pushed from PC)
    # ------------------------------------------------------------------

    def _validate_episode_id(self, episode_id: str) -> str:
        clean = episode_id.strip()
        if not EPISODE_ID_RE.match(clean):
            raise StorageValidationError("无效的精听集 ID。")
        return clean

    def save_episode(
        self,
        episode_id: str,
        meta: dict[str, Any],
        sentences: list[dict[str, Any]],
        audio_filename: str,
        audio_bytes: bytes,
    ) -> dict[str, Any]:
        clean_id = self._validate_episode_id(episode_id)
        ext = Path(audio_filename).suffix.lower()
        if ext not in ALLOWED_AUDIO_TYPES:
            raise StorageValidationError(f"不支持的音频格式：{ext or '(无扩展名)'}")
        if not audio_bytes:
            raise StorageValidationError("音频文件不能为空。")
        if len(audio_bytes) > self.max_episode_bytes:
            raise StorageValidationError("音频文件超过大小限制。")
        if not isinstance(sentences, list) or not sentences:
            raise StorageValidationError("字幕句子不能为空。")

        normalized_sentences: list[dict[str, Any]] = []
        for idx, item in enumerate(sentences, start=1):
            if not isinstance(item, dict):
                continue
            text = str(item.get("text") or "").strip()
            if not text:
                continue
            start = float(item.get("start") or 0.0)
            end = float(item.get("end") or (start + 0.5))
            normalized_sentences.append(
                {
                    "index": int(item.get("index") or idx),
                    "start": start,
                    "end": end if end > start else start + 0.5,
                    "text": text,
                    "zh": str(item.get("zh") or "").strip(),
                }
            )
        if not normalized_sentences:
            raise StorageValidationError("没有有效的字幕句子。")

        raw_starred = meta.get("starredIndices")
        starred_indices = (
            sorted({int(x) for x in raw_starred if isinstance(x, (int, float))})
            if isinstance(raw_starred, list)
            else []
        )

        duration = float(meta.get("duration") or 0.0)
        if duration <= 0 and normalized_sentences:
            duration = float(normalized_sentences[-1]["end"])

        record_meta: dict[str, Any] = {
            "id": clean_id,
            "series": str(meta.get("series") or "未分类").strip() or "未分类",
            "title": str(meta.get("title") or clean_id).strip() or clean_id,
            "duration": duration,
            "sentenceCount": len(normalized_sentences),
            "audioFile": f"audio{ext}",
            "audioExt": ext,
            "audioSizeBytes": len(audio_bytes),
            "starredIndices": starred_indices,
            "pushedAt": _utc_now_iso(),
        }

        with self._lock:
            target = self.episodes_dir / clean_id
            staging = self.episodes_dir / f".ep-staging-{uuid.uuid4().hex[:8]}"
            staging.mkdir(parents=True, exist_ok=True)
            try:
                _atomic_write_bytes(staging / f"audio{ext}", audio_bytes)
                _atomic_write_json(staging / "sentences.json", normalized_sentences)
                _atomic_write_json(staging / "meta.json", record_meta)
                _swap_directory(staging, target)
            except Exception:
                shutil.rmtree(staging, ignore_errors=True)
                raise

        return record_meta

    def list_episodes(self) -> list[dict[str, Any]]:
        if not self.episodes_dir.is_dir():
            return []
        items: list[dict[str, Any]] = []
        for entry in self.episodes_dir.iterdir():
            if not entry.is_dir() or entry.name.startswith("."):
                continue
            meta = _read_json(entry / "meta.json")
            if isinstance(meta, dict):
                items.append(meta)
        items.sort(key=lambda item: str(item.get("pushedAt") or ""), reverse=True)
        return items

    def get_episode(self, episode_id: str) -> dict[str, Any] | None:
        try:
            clean_id = self._validate_episode_id(episode_id)
        except StorageValidationError:
            return None
        ep_dir = self.episodes_dir / clean_id
        meta = _read_json(ep_dir / "meta.json")
        sentences = _read_json(ep_dir / "sentences.json")
        if not isinstance(meta, dict) or not isinstance(sentences, list):
            return None
        return {
            **meta,
            "sentences": sentences,
            "audioUrl": f"/api/episodes/{clean_id}/audio",
        }

    def get_episode_audio_path(self, episode_id: str) -> tuple[Path, str] | None:
        try:
            clean_id = self._validate_episode_id(episode_id)
        except StorageValidationError:
            return None
        ep_dir = self.episodes_dir / clean_id
        meta = _read_json(ep_dir / "meta.json")
        if not isinstance(meta, dict):
            return None
        audio_file = str(meta.get("audioFile") or "")
        ext = Path(audio_file).suffix.lower()
        media_type = ALLOWED_AUDIO_TYPES.get(ext)
        if not audio_file or not media_type:
            return None
        path = (ep_dir / audio_file).resolve()
        if ep_dir.resolve() not in path.parents or not path.is_file():
            return None
        return path, media_type

    def delete_episode(self, episode_id: str) -> bool:
        try:
            clean_id = self._validate_episode_id(episode_id)
        except StorageValidationError:
            return False
        with self._lock:
            ep_dir = self.episodes_dir / clean_id
            if not ep_dir.is_dir():
                return False
            shutil.rmtree(ep_dir, ignore_errors=True)
            return True

    def storage_usage_bytes(self) -> int:
        total = 0
        if not self.data_dir.exists():
            return 0
        for root, _, files in os.walk(self.data_dir):
            for name in files:
                try:
                    total += (Path(root) / name).stat().st_size
                except OSError:
                    continue
        return total
