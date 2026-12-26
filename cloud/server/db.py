from __future__ import annotations

import json
import math
import re
import sqlite3
import threading
import uuid
from collections.abc import Iterator
from contextlib import contextmanager
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

from server.auth import (
    DEFAULT_SESSION_TTL_SECONDS,
    generate_session_token,
    hash_password,
    hash_session_token,
    verify_dummy_password,
    verify_password,
)
from server.config import CloudSettings
from server.seed_data import build_sample_article_for_user

USERNAME_RE = re.compile(r"^[A-Za-z0-9_-]{3,32}$")


class DatabaseError(ValueError):
    """Base error for user/auth/db validation failures."""


class ConflictError(DatabaseError):
    """Raised on duplicate username or conflicting state."""


class QuotaLimitError(DatabaseError):
    """Raised when registration or quota limits are reached."""


class AuthError(DatabaseError):
    """Raised when credentials are invalid."""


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


_SQL_IN_CHUNK_SIZE = 400
_MAX_FUTURE_SKEW_SECONDS = 300


def _format_utc_iso(dt: datetime) -> str:
    utc_dt = dt.astimezone(timezone.utc)
    if utc_dt.microsecond == 0:
        return utc_dt.isoformat(timespec="seconds").replace("+00:00", "Z")
    return utc_dt.isoformat(timespec="milliseconds").replace("+00:00", "Z")


def utc_now_iso() -> str:
    return (
        datetime.now(timezone.utc)
        .isoformat(timespec="milliseconds")
        .replace("+00:00", "Z")
    )


def parse_iso_utc(raw: str | None) -> datetime:
    if not raw or not isinstance(raw, str):
        return datetime(1970, 1, 1, tzinfo=timezone.utc)
    text = raw.strip()
    if not text:
        return datetime(1970, 1, 1, tzinfo=timezone.utc)
    if text.endswith("Z"):
        text = text[:-1] + "+00:00"
    try:
        dt = datetime.fromisoformat(text)
    except ValueError:
        return datetime(1970, 1, 1, tzinfo=timezone.utc)
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


def _try_parse_iso_utc(raw: Any) -> datetime | None:
    if not raw or not isinstance(raw, str):
        return None
    text = raw.strip()
    if not text:
        return None
    if text.endswith("Z"):
        text = text[:-1] + "+00:00"
    try:
        dt = datetime.fromisoformat(text)
    except ValueError:
        return None
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


def _normalize_client_iso(
    raw: Any,
    *,
    fallback: str | None = None,
    clamp_future: bool = True,
    now_dt: datetime | None = None,
) -> str:
    dt = _try_parse_iso_utc(raw)
    if dt is None:
        if fallback is not None:
            fb_dt = _try_parse_iso_utc(fallback)
            if fb_dt is not None:
                dt = fb_dt
            else:
                return fallback
        else:
            dt = now_dt or datetime.now(timezone.utc)
    if clamp_future:
        ref = now_dt or datetime.now(timezone.utc)
        max_dt = ref + timedelta(seconds=_MAX_FUTURE_SKEW_SECONDS)
        if dt > max_dt:
            dt = max_dt
    return _format_utc_iso(dt)


def _normalize_optional_client_iso(
    raw: Any,
    *,
    clamp_future: bool = True,
    now_dt: datetime | None = None,
) -> str | None:
    if raw is None:
        return None
    text = str(raw).strip()
    if not text:
        return None
    return _normalize_client_iso(
        text,
        clamp_future=clamp_future,
        now_dt=now_dt,
    )


def _newer_or_equal(incoming: str | None, existing: str | None) -> bool:
    return parse_iso_utc(incoming) >= parse_iso_utc(existing)


def _strictly_newer(incoming: str | None, existing: str | None) -> bool:
    return parse_iso_utc(incoming) > parse_iso_utc(existing)


def _normalize_starred_changes(
    raw: Any,
    *,
    clamp_future: bool = True,
    now_dt: datetime | None = None,
) -> dict[str, dict[str, Any]]:
    if not isinstance(raw, dict):
        return {}
    normalized: dict[str, dict[str, Any]] = {}
    for key, value in raw.items():
        if isinstance(key, bool):
            continue
        try:
            idx = int(str(key).strip())
        except (TypeError, ValueError):
            continue
        if idx < 0 or not isinstance(value, dict):
            continue
        starred = value.get("starred")
        if not isinstance(starred, bool):
            continue
        raw_ts = str(value.get("updatedAt") or "").strip()
        if not raw_ts:
            continue
        updated_at = _normalize_client_iso(
            raw_ts,
            clamp_future=clamp_future,
            now_dt=now_dt,
        )
        normalized[str(idx)] = {"starred": starred, "updatedAt": updated_at}
    return normalized


def _merge_starred_state(
    existing_starred: set[int],
    existing_changes: dict[str, dict[str, Any]],
    incoming_starred: list[int],
    incoming_changes: dict[str, dict[str, Any]],
) -> tuple[list[int], dict[str, dict[str, Any]]]:
    merged_changes: dict[str, dict[str, Any]] = dict(existing_changes)
    for key, inc in incoming_changes.items():
        ex = merged_changes.get(key)
        if ex is None or _newer_or_equal(inc["updatedAt"], ex["updatedAt"]):
            merged_changes[key] = inc

    merged_starred: set[int] = set(existing_starred) | set(incoming_starred)
    for key, change in merged_changes.items():
        idx = int(key)
        if change["starred"]:
            merged_starred.add(idx)
        else:
            merged_starred.discard(idx)
    return sorted(merged_starred), merged_changes


def _merge_completed_at(
    ex_completed: str | None,
    ex_completed_updated_at: str | None,
    inc_completed: str | None,
    inc_completed_updated_at: str | None,
) -> tuple[str | None, str | None]:
    ex_has_explicit = bool(ex_completed_updated_at)
    inc_has_explicit = bool(inc_completed_updated_at)

    if ex_has_explicit and inc_has_explicit:
        if _newer_or_equal(inc_completed_updated_at, ex_completed_updated_at):
            return inc_completed, inc_completed_updated_at
        return ex_completed, ex_completed_updated_at

    if inc_has_explicit:
        if ex_completed and _strictly_newer(ex_completed, inc_completed_updated_at):
            return ex_completed, ex_completed
        return inc_completed, inc_completed_updated_at

    if ex_has_explicit:
        if inc_completed and _strictly_newer(inc_completed, ex_completed_updated_at):
            return inc_completed, inc_completed
        return ex_completed, ex_completed_updated_at

    # Neither side recorded an explicit completion state change: preserve earliest completedAt.
    merged = ex_completed or inc_completed
    if ex_completed and inc_completed:
        merged = (
            ex_completed
            if parse_iso_utc(ex_completed) <= parse_iso_utc(inc_completed)
            else inc_completed
        )
    return merged, None


SCHEMA_SQL = """
CREATE TABLE IF NOT EXISTS users (
    id TEXT PRIMARY KEY,
    username TEXT NOT NULL UNIQUE COLLATE NOCASE,
    display_name TEXT NOT NULL DEFAULT '',
    password_hash TEXT NOT NULL,
    role TEXT NOT NULL DEFAULT 'user',
    storage_quota_bytes INTEGER NOT NULL,
    max_backups INTEGER NOT NULL,
    created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS sessions (
    token_hash TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    device_name TEXT NOT NULL DEFAULT '',
    created_at TEXT NOT NULL,
    expires_at TEXT NOT NULL,
    last_seen_at TEXT NOT NULL,
    revoked_at TEXT
);
CREATE INDEX IF NOT EXISTS idx_sessions_user ON sessions(user_id);
CREATE INDEX IF NOT EXISTS idx_sessions_expires ON sessions(expires_at);

CREATE TABLE IF NOT EXISTS user_sync_counters (
    user_id TEXT NOT NULL,
    scope TEXT NOT NULL,
    last_seq INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (user_id, scope)
);

CREATE TABLE IF NOT EXISTS user_articles (
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    id TEXT NOT NULL,
    title TEXT NOT NULL,
    content TEXT NOT NULL,
    source_type TEXT NOT NULL DEFAULT 'manual',
    source_name TEXT NOT NULL DEFAULT '',
    author TEXT NOT NULL DEFAULT '',
    published_at TEXT NOT NULL DEFAULT '',
    summary TEXT NOT NULL DEFAULT '',
    site_name TEXT NOT NULL DEFAULT '',
    word_count INTEGER NOT NULL DEFAULT 0,
    difficulty TEXT NOT NULL DEFAULT '',
    folder TEXT NOT NULL DEFAULT '',
    tags TEXT NOT NULL DEFAULT '',
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    deleted_at TEXT,
    server_seq INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (user_id, id)
);
CREATE INDEX IF NOT EXISTS idx_user_articles_updated ON user_articles(user_id, updated_at);

CREATE TABLE IF NOT EXISTS user_reading_progress (
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    article_id TEXT NOT NULL,
    paragraph_index INTEGER NOT NULL DEFAULT 0,
    percent REAL NOT NULL DEFAULT 0.0,
    updated_at TEXT NOT NULL,
    completed_at TEXT,
    completed_updated_at TEXT,
    server_seq INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (user_id, article_id)
);

CREATE TABLE IF NOT EXISTS user_annotations (
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    id TEXT NOT NULL,
    article_id TEXT NOT NULL,
    paragraph_index INTEGER NOT NULL DEFAULT 0,
    kind TEXT NOT NULL DEFAULT 'highlight',
    selected_text TEXT NOT NULL DEFAULT '',
    note TEXT NOT NULL DEFAULT '',
    meaning TEXT NOT NULL DEFAULT '',
    color TEXT NOT NULL DEFAULT 'yellow',
    start_offset INTEGER NOT NULL DEFAULT 0,
    end_offset INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    deleted_at TEXT,
    server_seq INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (user_id, id)
);
CREATE INDEX IF NOT EXISTS idx_user_annotations_updated ON user_annotations(user_id, updated_at);

CREATE TABLE IF NOT EXISTS user_saved_words (
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    id TEXT NOT NULL,
    article_id TEXT NOT NULL DEFAULT '',
    source_type TEXT NOT NULL DEFAULT 'reading',
    source_id TEXT NOT NULL DEFAULT '',
    source_title TEXT NOT NULL DEFAULT '',
    word_id TEXT NOT NULL DEFAULT '',
    lemma TEXT NOT NULL,
    definition TEXT NOT NULL DEFAULT '',
    pronunciation TEXT NOT NULL DEFAULT '',
    context_meaning TEXT NOT NULL DEFAULT '',
    note TEXT NOT NULL DEFAULT '',
    sentence TEXT NOT NULL DEFAULT '',
    sentence_translation TEXT NOT NULL DEFAULT '',
    paragraph_index INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    deleted_at TEXT,
    server_seq INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (user_id, id)
);
CREATE INDEX IF NOT EXISTS idx_user_saved_words_updated ON user_saved_words(user_id, updated_at);

CREATE TABLE IF NOT EXISTS user_ai_cache (
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    cache_key TEXT NOT NULL,
    kind TEXT NOT NULL DEFAULT '',
    content TEXT NOT NULL DEFAULT '',
    created_at TEXT NOT NULL,
    server_seq INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (user_id, cache_key)
);

CREATE TABLE IF NOT EXISTS user_episodes (
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    episode_id TEXT NOT NULL,
    series TEXT NOT NULL DEFAULT '未分类',
    title TEXT NOT NULL,
    duration REAL NOT NULL DEFAULT 0.0,
    sentence_count INTEGER NOT NULL DEFAULT 0,
    audio_filename TEXT NOT NULL,
    audio_size_bytes INTEGER NOT NULL DEFAULT 0,
    audio_sha256 TEXT NOT NULL DEFAULT '',
    pushed_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    deleted_at TEXT,
    PRIMARY KEY (user_id, episode_id)
);

CREATE TABLE IF NOT EXISTS user_vocab_reviews (
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    word_id TEXT NOT NULL,
    repetitions INTEGER NOT NULL DEFAULT 0,
    interval_days INTEGER NOT NULL DEFAULT 0,
    ease_factor REAL NOT NULL DEFAULT 2.5,
    next_review_at TEXT NOT NULL DEFAULT '',
    last_reviewed_at TEXT NOT NULL DEFAULT '',
    review_count INTEGER NOT NULL DEFAULT 0,
    lapse_count INTEGER NOT NULL DEFAULT 0,
    updated_at TEXT NOT NULL,
    server_seq INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (user_id, word_id)
);
CREATE INDEX IF NOT EXISTS idx_user_vocab_reviews_seq ON user_vocab_reviews(user_id, server_seq);

CREATE TABLE IF NOT EXISTS user_listening_progress (
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    episode_id TEXT NOT NULL,
    position_ms INTEGER NOT NULL DEFAULT 0,
    duration_ms INTEGER NOT NULL DEFAULT 0,
    active_sentence_index INTEGER NOT NULL DEFAULT 0,
    total_sentences INTEGER NOT NULL DEFAULT 0,
    max_reached_index INTEGER NOT NULL DEFAULT 0,
    starred_indices_json TEXT NOT NULL DEFAULT '[]',
    starred_changes_json TEXT NOT NULL DEFAULT '{}',
    listened_seconds INTEGER NOT NULL DEFAULT 0,
    completed INTEGER NOT NULL DEFAULT 0,
    last_studied_at TEXT NOT NULL DEFAULT '',
    updated_at TEXT NOT NULL,
    server_seq INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (user_id, episode_id)
);
"""


class CloudDatabase:
    def __init__(self, db_path: Path) -> None:
        self.db_path = Path(db_path)
        self.db_path.parent.mkdir(parents=True, exist_ok=True)
        self._lock = threading.RLock()
        self._conn = sqlite3.connect(str(self.db_path), check_same_thread=False)
        self._conn.row_factory = sqlite3.Row
        with self._lock:
            self._conn.execute("PRAGMA journal_mode=WAL;")
            self._conn.execute("PRAGMA synchronous=NORMAL;")
            self._conn.execute("PRAGMA busy_timeout=5000;")
            self._conn.execute("PRAGMA foreign_keys=ON;")
            self._conn.executescript(SCHEMA_SQL)
            self._ensure_server_seq_columns()
            self._conn.commit()

    @contextmanager
    def _transaction(self) -> Iterator[None]:
        with self._lock:
            try:
                yield
                self._conn.commit()
            except Exception:
                try:
                    self._conn.rollback()
                except sqlite3.Error:
                    pass
                raise

    def _ensure_server_seq_columns(self) -> None:
        sync_tables = (
            ("user_articles", "reading"),
            ("user_reading_progress", "reading"),
            ("user_annotations", "reading"),
            ("user_saved_words", "reading"),
            ("user_ai_cache", "reading"),
            ("user_vocab_reviews", "reading"),
            ("user_listening_progress", "listening"),
        )
        migrated_scopes: set[str] = set()
        for table, scope in sync_tables:
            cols = {
                row["name"]
                for row in self._conn.execute(f"PRAGMA table_info({table})").fetchall()
            }
            if "server_seq" not in cols:
                self._conn.execute(
                    f"ALTER TABLE {table} ADD COLUMN server_seq INTEGER NOT NULL DEFAULT 0"
                )
                self._conn.execute(
                    f"UPDATE {table} SET server_seq = 1 WHERE server_seq = 0"
                )
                migrated_scopes.add(scope)
            if table == "user_reading_progress" and "completed_updated_at" not in cols:
                self._conn.execute(
                    "ALTER TABLE user_reading_progress ADD COLUMN completed_updated_at TEXT"
                )
            if table == "user_listening_progress" and "starred_changes_json" not in cols:
                self._conn.execute(
                    "ALTER TABLE user_listening_progress ADD COLUMN starred_changes_json TEXT NOT NULL DEFAULT '{}'"
                )
            self._conn.execute(
                f"CREATE INDEX IF NOT EXISTS idx_{table}_server_seq ON {table}(user_id, server_seq)"
            )
        self._conn.execute(
            "CREATE INDEX IF NOT EXISTS idx_sessions_expires ON sessions(expires_at)"
        )
        for scope in migrated_scopes:
            tables = [t for t, s in sync_tables if s == scope]
            user_ids: set[str] = set()
            for table in tables:
                for row in self._conn.execute(f"SELECT DISTINCT user_id FROM {table}").fetchall():
                    user_ids.add(row["user_id"])
            for uid in user_ids:
                self._conn.execute(
                    """
                    INSERT INTO user_sync_counters (user_id, scope, last_seq)
                    VALUES (?, ?, 1)
                    ON CONFLICT(user_id, scope) DO UPDATE SET
                        last_seq = MAX(last_seq, 1)
                    """,
                    (uid, scope),
                )

    def _next_server_seq(self, user_id: str, scope: str) -> int:
        row = self._conn.execute(
            """
            INSERT INTO user_sync_counters (user_id, scope, last_seq)
            VALUES (?, ?, 1)
            ON CONFLICT(user_id, scope) DO UPDATE SET
                last_seq = last_seq + 1
            RETURNING last_seq
            """,
            (user_id, scope),
        ).fetchone()
        return int(row["last_seq"]) if row else 1

    def _current_server_seq(self, user_id: str, scope: str) -> int:
        row = self._conn.execute(
            "SELECT last_seq FROM user_sync_counters WHERE user_id = ? AND scope = ?",
            (user_id, scope),
        ).fetchone()
        return int(row["last_seq"]) if row else 0

    def close(self) -> None:
        with self._lock:
            self._conn.close()

    # ------------------------------------------------------------------
    # Users & Sessions
    # ------------------------------------------------------------------

    @staticmethod
    def _row_to_user(row: sqlite3.Row) -> dict[str, Any]:
        return {
            "id": row["id"],
            "username": row["username"],
            "displayName": row["display_name"],
            "role": row["role"],
            "storageQuotaBytes": int(row["storage_quota_bytes"]),
            "maxBackups": int(row["max_backups"]),
            "createdAt": row["created_at"],
        }

    def count_users(self) -> int:
        with self._lock:
            row = self._conn.execute("SELECT COUNT(*) AS cnt FROM users").fetchone()
            return int(row["cnt"]) if row else 0

    def get_user(self, user_id: str) -> dict[str, Any] | None:
        with self._lock:
            row = self._conn.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
            return self._row_to_user(row) if row else None

    def get_user_by_username(self, username: str) -> dict[str, Any] | None:
        with self._lock:
            row = self._conn.execute(
                "SELECT * FROM users WHERE username = ? COLLATE NOCASE",
                (username.strip(),),
            ).fetchone()
            return self._row_to_user(row) if row else None

    def set_user_role_and_quota(
        self,
        user_id: str,
        *,
        role: str,
        quota_bytes: int,
        max_backups: int,
    ) -> dict[str, Any]:
        with self._transaction():
            cur = self._conn.execute(
                """
                UPDATE users
                SET role = ?, storage_quota_bytes = ?, max_backups = ?
                WHERE id = ?
                """,
                (role, int(quota_bytes), int(max_backups), user_id),
            )
            if cur.rowcount == 0:
                raise DatabaseError("找不到指定用户。")
        user = self.get_user(user_id)
        assert user is not None
        return user

    def create_user(
        self,
        *,
        username: str,
        password: str,
        display_name: str = "",
        settings: CloudSettings,
        seed_sample: bool = True,
    ) -> dict[str, Any]:
        clean_username = username.strip()
        if not USERNAME_RE.match(clean_username):
            raise DatabaseError("用户名需为 3-32 位字母、数字、下划线或连字符。")
        pwd_hash = hash_password(password)
        clean_display = display_name.strip() or clean_username

        allow_admin_auto_assign = (not settings.allow_register) or bool(settings.invite_code)
        is_admin = allow_admin_auto_assign and (clean_username.lower() in settings.admin_users)
        role = "admin" if is_admin else "user"
        quota_bytes = settings.admin_quota_bytes if is_admin else settings.user_quota_bytes
        max_backups = settings.admin_max_backups if is_admin else settings.user_max_backups
        user_id = str(uuid.uuid4())
        now_iso = utc_now_iso()

        with self._transaction():
            existing = self._conn.execute(
                "SELECT id FROM users WHERE username = ? COLLATE NOCASE",
                (clean_username,),
            ).fetchone()
            if existing is not None:
                raise ConflictError("该用户名已被注册，请换一个用户名。")

            if self.count_users() >= settings.max_users:
                raise QuotaLimitError("注册人数已达服务器上限，请联系管理员。")

            self._conn.execute(
                """
                INSERT INTO users (
                    id, username, display_name, password_hash, role,
                    storage_quota_bytes, max_backups, created_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    user_id,
                    clean_username,
                    clean_display,
                    pwd_hash,
                    role,
                    quota_bytes,
                    max_backups,
                    now_iso,
                ),
            )
            if seed_sample:
                sample = build_sample_article_for_user(now_iso)
                self._insert_article_row(user_id, sample)
        user = self.get_user(user_id)
        assert user is not None
        return user

    def authenticate_user(self, username: str, password: str) -> dict[str, Any] | None:
        clean_username = username.strip()
        if not clean_username or not password:
            return None
        with self._lock:
            row = self._conn.execute(
                "SELECT * FROM users WHERE username = ? COLLATE NOCASE",
                (clean_username,),
            ).fetchone()
            stored_hash = row["password_hash"] if row is not None else None
            user_dict = self._row_to_user(row) if row is not None else None
        # Perform CPU-intensive scrypt outside the DB lock so concurrent requests never stall.
        if stored_hash is None:
            verify_dummy_password(password)
            return None
        if not verify_password(password, stored_hash):
            return None
        return user_dict

    SESSION_TOUCH_INTERVAL_SECONDS = 300
    SESSION_RETENTION_DAYS = 7

    def prune_expired_sessions(self, *, now_dt: datetime | None = None) -> int:
        ref = now_dt or datetime.now(timezone.utc)
        cutoff_iso = (
            (ref - timedelta(days=self.SESSION_RETENTION_DAYS))
            .isoformat(timespec="milliseconds")
            .replace("+00:00", "Z")
        )
        with self._transaction():
            cur = self._conn.execute(
                """
                DELETE FROM sessions
                WHERE expires_at < ? OR (revoked_at IS NOT NULL AND revoked_at < ?)
                """,
                (cutoff_iso, cutoff_iso),
            )
            return int(cur.rowcount)

    def create_session(
        self,
        user_id: str,
        *,
        device_name: str = "",
        ttl_seconds: int = DEFAULT_SESSION_TTL_SECONDS,
    ) -> dict[str, Any]:
        raw_token, token_hash = generate_session_token()
        now_dt = datetime.now(timezone.utc)
        now_iso = now_dt.isoformat(timespec="milliseconds").replace("+00:00", "Z")
        exp_iso = (
            (now_dt + timedelta(seconds=max(60, int(ttl_seconds))))
            .isoformat(timespec="milliseconds")
            .replace("+00:00", "Z")
        )
        cutoff_iso = (
            (now_dt - timedelta(days=self.SESSION_RETENTION_DAYS))
            .isoformat(timespec="milliseconds")
            .replace("+00:00", "Z")
        )
        with self._transaction():
            self._conn.execute(
                """
                DELETE FROM sessions
                WHERE expires_at < ? OR (revoked_at IS NOT NULL AND revoked_at < ?)
                """,
                (cutoff_iso, cutoff_iso),
            )
            self._conn.execute(
                """
                INSERT INTO sessions (
                    token_hash, user_id, device_name, created_at, expires_at, last_seen_at, revoked_at
                ) VALUES (?, ?, ?, ?, ?, ?, NULL)
                """,
                (token_hash, user_id, device_name.strip()[:120], now_iso, exp_iso, now_iso),
            )
        return {
            "accessToken": raw_token,
            "tokenHash": token_hash,
            "expiresAt": exp_iso,
        }

    def resolve_session(self, raw_token: str | None) -> dict[str, Any] | None:
        if not raw_token or not raw_token.strip():
            return None
        token_hash = hash_session_token(raw_token)
        now_dt = datetime.now(timezone.utc)
        now_iso = now_dt.isoformat(timespec="milliseconds").replace("+00:00", "Z")
        with self._lock:
            row = self._conn.execute(
                """
                SELECT s.token_hash, s.user_id, s.device_name, s.expires_at, s.last_seen_at, s.revoked_at,
                       u.id, u.username, u.display_name, u.role, u.storage_quota_bytes,
                       u.max_backups, u.created_at
                FROM sessions s
                JOIN users u ON u.id = s.user_id
                WHERE s.token_hash = ?
                """,
                (token_hash,),
            ).fetchone()
            if row is None or row["revoked_at"] is not None:
                return None
            if parse_iso_utc(row["expires_at"]) <= now_dt:
                return None
            last_seen_dt = parse_iso_utc(row["last_seen_at"])
            if (now_dt - last_seen_dt).total_seconds() >= self.SESSION_TOUCH_INTERVAL_SECONDS:
                self._conn.execute(
                    "UPDATE sessions SET last_seen_at = ? WHERE token_hash = ?",
                    (now_iso, token_hash),
                )
                self._conn.commit()
            return {
                "tokenHash": row["token_hash"],
                "deviceName": row["device_name"],
                "expiresAt": row["expires_at"],
                "user": {
                    "id": row["id"],
                    "username": row["username"],
                    "displayName": row["display_name"],
                    "role": row["role"],
                    "storageQuotaBytes": int(row["storage_quota_bytes"]),
                    "maxBackups": int(row["max_backups"]),
                    "createdAt": row["created_at"],
                },
            }

    def revoke_session(self, raw_token: str | None) -> None:
        if not raw_token or not raw_token.strip():
            return
        token_hash = hash_session_token(raw_token)
        now_iso = utc_now_iso()
        with self._transaction():
            self._conn.execute(
                "UPDATE sessions SET revoked_at = ? WHERE token_hash = ? AND revoked_at IS NULL",
                (now_iso, token_hash),
            )

    def list_sessions(
        self,
        user_id: str,
        *,
        current_token_hash: str | None = None,
    ) -> list[dict[str, Any]]:
        now_dt = datetime.now(timezone.utc)
        with self._lock:
            rows = self._conn.execute(
                """
                SELECT token_hash, device_name, created_at, last_seen_at, expires_at
                FROM sessions
                WHERE user_id = ? AND revoked_at IS NULL
                ORDER BY last_seen_at DESC
                """,
                (user_id,),
            ).fetchall()
        active: list[dict[str, Any]] = []
        for row in rows:
            if parse_iso_utc(row["expires_at"]) <= now_dt:
                continue
            th = str(row["token_hash"])
            active.append(
                {
                    "id": th[:16],
                    "deviceName": row["device_name"],
                    "createdAt": row["created_at"],
                    "lastSeenAt": row["last_seen_at"],
                    "expiresAt": row["expires_at"],
                    "isCurrent": bool(current_token_hash and th == current_token_hash),
                }
            )
        return active

    def revoke_session_by_id(self, user_id: str, session_id: str) -> bool:
        clean_id = session_id.strip().lower()
        if len(clean_id) < 16 or not re.fullmatch(r"[0-9a-f]+", clean_id):
            return False
        now_iso = utc_now_iso()
        with self._transaction():
            cur = self._conn.execute(
                """
                UPDATE sessions
                SET revoked_at = ?
                WHERE user_id = ? AND revoked_at IS NULL
                  AND (token_hash = ? OR substr(token_hash, 1, ?) = ?)
                """,
                (now_iso, user_id, clean_id, len(clean_id), clean_id),
            )
            return cur.rowcount > 0

    def revoke_other_sessions(self, user_id: str, *, keep_token_hash: str) -> int:
        now_iso = utc_now_iso()
        with self._transaction():
            cur = self._conn.execute(
                """
                UPDATE sessions
                SET revoked_at = ?
                WHERE user_id = ? AND token_hash != ? AND revoked_at IS NULL
                """,
                (now_iso, user_id, keep_token_hash),
            )
            return int(cur.rowcount)

    def delete_user(self, user_id: str, *, password: str) -> bool:
        with self._lock:
            row = self._conn.execute(
                "SELECT password_hash FROM users WHERE id = ?",
                (user_id,),
            ).fetchone()
            stored_hash = row["password_hash"] if row is not None else None
        if stored_hash is None:
            raise AuthError("用户不存在。")
        if not verify_password(password, stored_hash):
            raise AuthError("当前密码不正确。")
        with self._transaction():
            self._conn.execute(
                "DELETE FROM user_sync_counters WHERE user_id = ?",
                (user_id,),
            )
            cur = self._conn.execute(
                "DELETE FROM users WHERE id = ? AND password_hash = ?",
                (user_id, stored_hash),
            )
            if cur.rowcount == 0:
                raise AuthError("当前密码不正确。")
            return True

    def prune_old_tombstones(
        self,
        *,
        retention_days: int = 90,
        now_dt: datetime | None = None,
    ) -> int:
        ref = now_dt or datetime.now(timezone.utc)
        cutoff_iso = _format_utc_iso(ref - timedelta(days=max(1, int(retention_days))))
        removed = 0
        with self._transaction():
            for table in (
                "user_articles",
                "user_annotations",
                "user_saved_words",
                "user_episodes",
            ):
                cur = self._conn.execute(
                    f"DELETE FROM {table} WHERE deleted_at IS NOT NULL AND deleted_at < ?",
                    (cutoff_iso,),
                )
                removed += int(cur.rowcount)
        return removed

    def estimate_user_db_bytes(self, user_id: str) -> int:
        with self._lock:
            queries = (
                (
                    "SELECT COALESCE(SUM(length(title) + length(content) + length(summary)), 0) "
                    "FROM user_articles WHERE user_id = ?"
                ),
                (
                    "SELECT COALESCE(SUM(length(selected_text) + length(note) + length(meaning)), 0) "
                    "FROM user_annotations WHERE user_id = ?"
                ),
                (
                    "SELECT COALESCE(SUM(length(lemma) + length(definition) + length(context_meaning) "
                    "+ length(note) + length(sentence) + length(sentence_translation)), 0) "
                    "FROM user_saved_words WHERE user_id = ?"
                ),
                (
                    "SELECT COALESCE(SUM(length(cache_key) + length(content)), 0) "
                    "FROM user_ai_cache WHERE user_id = ?"
                ),
            )
            total = 0
            for sql in queries:
                row = self._conn.execute(sql, (user_id,)).fetchone()
                if row and row[0]:
                    total += int(row[0])
            return total

    def _fetch_rows_by_ids(
        self,
        table: str,
        id_col: str,
        user_id: str,
        ids: list[str] | set[str],
    ) -> dict[str, sqlite3.Row]:
        unique_ids = sorted({str(x) for x in ids if x})
        if not unique_ids:
            return {}
        found: dict[str, sqlite3.Row] = {}
        for start in range(0, len(unique_ids), _SQL_IN_CHUNK_SIZE):
            chunk = unique_ids[start : start + _SQL_IN_CHUNK_SIZE]
            placeholders = ", ".join("?" for _ in chunk)
            rows = self._conn.execute(
                f"SELECT * FROM {table} WHERE user_id = ? AND {id_col} IN ({placeholders})",
                (user_id, *chunk),
            ).fetchall()
            for row in rows:
                found[str(row[id_col])] = row
        return found

    def change_password(
        self,
        user_id: str,
        *,
        old_password: str,
        new_password: str,
        keep_token_hash: str | None = None,
    ) -> dict[str, Any]:
        new_hash = hash_password(new_password)
        with self._lock:
            row = self._conn.execute(
                "SELECT * FROM users WHERE id = ?",
                (user_id,),
            ).fetchone()
            stored_hash = row["password_hash"] if row is not None else None
        if stored_hash is None:
            raise AuthError("用户不存在。")
        # Verify old password outside DB lock so concurrent requests never stall.
        if not verify_password(old_password, stored_hash):
            raise AuthError("当前密码不正确。")
        now_iso = utc_now_iso()
        with self._transaction():
            cur = self._conn.execute(
                "UPDATE users SET password_hash = ? WHERE id = ? AND password_hash = ?",
                (new_hash, user_id, stored_hash),
            )
            if cur.rowcount == 0:
                raise AuthError("当前密码不正确。")
            if keep_token_hash:
                self._conn.execute(
                    """
                    UPDATE sessions SET revoked_at = ?
                    WHERE user_id = ? AND token_hash != ? AND revoked_at IS NULL
                    """,
                    (now_iso, user_id, keep_token_hash),
                )
            else:
                self._conn.execute(
                    """
                    UPDATE sessions SET revoked_at = ?
                    WHERE user_id = ? AND revoked_at IS NULL
                    """,
                    (now_iso, user_id),
                )
            refreshed = self._conn.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
            assert refreshed is not None
            return self._row_to_user(refreshed)

    # ------------------------------------------------------------------
    # Reading LWW Sync
    # ------------------------------------------------------------------

    def _insert_article_row(self, user_id: str, art: dict[str, Any]) -> None:
        now_iso = utc_now_iso()
        created_at = str(art.get("createdAt") or now_iso)
        updated_at = str(art.get("updatedAt") or created_at)
        deleted_at = art.get("deletedAt")
        if deleted_at is not None:
            deleted_at = str(deleted_at) or None
        content = str(art.get("content") or "")
        word_count = _safe_int(art.get("wordCount"), len(content.split()))
        if word_count < 0:
            word_count = 0
        seq = self._next_server_seq(user_id, "reading")
        self._conn.execute(
            """
            INSERT INTO user_articles (
                user_id, id, title, content, source_type, source_name, author,
                published_at, summary, site_name, word_count, difficulty, folder,
                tags, created_at, updated_at, deleted_at, server_seq
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(user_id, id) DO UPDATE SET
                title = excluded.title,
                content = excluded.content,
                source_type = excluded.source_type,
                source_name = excluded.source_name,
                author = excluded.author,
                published_at = excluded.published_at,
                summary = excluded.summary,
                site_name = excluded.site_name,
                word_count = excluded.word_count,
                difficulty = excluded.difficulty,
                folder = excluded.folder,
                tags = excluded.tags,
                created_at = excluded.created_at,
                updated_at = excluded.updated_at,
                deleted_at = excluded.deleted_at,
                server_seq = excluded.server_seq
            """,
            (
                user_id,
                str(art["id"]),
                str(art.get("title") or "Untitled"),
                content,
                str(art.get("sourceType") or "manual"),
                str(art.get("sourceName") or ""),
                str(art.get("author") or ""),
                str(art.get("publishedAt") or ""),
                str(art.get("summary") or ""),
                str(art.get("siteName") or ""),
                word_count,
                str(art.get("difficulty") or ""),
                str(art.get("folder") or ""),
                str(art.get("tags") or ""),
                created_at,
                updated_at,
                deleted_at,
                seq,
            ),
        )

    @staticmethod
    def _row_to_article(row: sqlite3.Row) -> dict[str, Any]:
        return {
            "id": row["id"],
            "title": row["title"],
            "content": row["content"],
            "sourceType": row["source_type"],
            "sourceName": row["source_name"],
            "author": row["author"],
            "publishedAt": row["published_at"],
            "summary": row["summary"],
            "siteName": row["site_name"],
            "wordCount": int(row["word_count"]),
            "difficulty": row["difficulty"],
            "folder": row["folder"],
            "tags": row["tags"],
            "createdAt": row["created_at"],
            "updatedAt": row["updated_at"],
            "deletedAt": row["deleted_at"],
        }

    @staticmethod
    def _row_to_progress(row: sqlite3.Row) -> dict[str, Any]:
        completed_updated_at = row["completed_updated_at"]
        res: dict[str, Any] = {
            "articleId": row["article_id"],
            "paragraphIndex": int(row["paragraph_index"]),
            "percent": float(row["percent"]),
            "updatedAt": row["updated_at"],
            "completedAt": row["completed_at"],
        }
        if completed_updated_at:
            res["completedUpdatedAt"] = completed_updated_at
        return res

    @staticmethod
    def _row_to_vocab_review(row: sqlite3.Row) -> dict[str, Any]:
        return {
            "wordId": row["word_id"],
            "repetitions": int(row["repetitions"]),
            "intervalDays": int(row["interval_days"]),
            "easeFactor": float(row["ease_factor"]),
            "nextReviewAt": row["next_review_at"],
            "lastReviewedAt": row["last_reviewed_at"],
            "reviewCount": int(row["review_count"]),
            "lapseCount": int(row["lapse_count"]),
            "updatedAt": row["updated_at"],
        }

    @staticmethod
    def _row_to_annotation(row: sqlite3.Row) -> dict[str, Any]:
        return {
            "id": row["id"],
            "articleId": row["article_id"],
            "paragraphIndex": int(row["paragraph_index"]),
            "kind": row["kind"],
            "selectedText": row["selected_text"],
            "note": row["note"],
            "meaning": row["meaning"],
            "color": row["color"],
            "startOffset": int(row["start_offset"]),
            "endOffset": int(row["end_offset"]),
            "createdAt": row["created_at"],
            "updatedAt": row["updated_at"],
            "deletedAt": row["deleted_at"],
        }

    @staticmethod
    def _row_to_saved_word(row: sqlite3.Row) -> dict[str, Any]:
        return {
            "id": row["id"],
            "articleId": row["article_id"],
            "sourceType": row["source_type"],
            "sourceId": row["source_id"],
            "sourceTitle": row["source_title"],
            "wordId": row["word_id"],
            "lemma": row["lemma"],
            "definition": row["definition"],
            "pronunciation": row["pronunciation"],
            "contextMeaning": row["context_meaning"],
            "note": row["note"],
            "sentence": row["sentence"],
            "sentenceTranslation": row["sentence_translation"],
            "paragraphIndex": int(row["paragraph_index"]),
            "createdAt": row["created_at"],
            "updatedAt": row["updated_at"],
            "deletedAt": row["deleted_at"],
        }

    def sync_reading(
        self,
        user_id: str,
        payload: dict[str, Any],
        *,
        return_changes: bool = True,
    ) -> dict[str, Any]:
        since_raw = payload.get("since")
        since_dt = parse_iso_utc(since_raw) if isinstance(since_raw, str) and since_raw.strip() else None
        since_seq_raw = payload.get("sinceSeq")
        since_seq: int | None = None
        if since_seq_raw is not None and not isinstance(since_seq_raw, bool):
            try:
                parsed_seq = int(since_seq_raw)
                if parsed_seq >= 0:
                    since_seq = parsed_seq
            except (TypeError, ValueError):
                since_seq = None

        stale_article_ids: set[str] = set()
        stale_word_ids: set[str] = set()
        stale_ann_ids: set[str] = set()
        stale_progress_ids: set[str] = set()
        stale_vocab_review_ids: set[str] = set()
        now_dt = datetime.now(timezone.utc)

        raw_articles = [a for a in (payload.get("articles") or []) if isinstance(a, dict) and a.get("id")]
        raw_progress = [p for p in (payload.get("progress") or []) if isinstance(p, dict) and p.get("articleId")]
        raw_annotations = [a for a in (payload.get("annotations") or []) if isinstance(a, dict) and a.get("id")]
        raw_words = [w for w in (payload.get("savedWords") or []) if isinstance(w, dict) and w.get("id")]
        raw_ai_cache = [c for c in (payload.get("aiCache") or []) if isinstance(c, dict) and c.get("key")]
        raw_vocab_reviews = [
            v
            for v in (payload.get("vocabReviews") or [])
            if isinstance(v, dict) and str(v.get("wordId") or "").strip()
        ]

        with self._transaction():
            # Batch-prefetch existing rows to eliminate per-item SELECT N+1
            ex_articles = self._fetch_rows_by_ids(
                "user_articles", "id", user_id, [str(a["id"]) for a in raw_articles]
            )
            ex_progress = self._fetch_rows_by_ids(
                "user_reading_progress", "article_id", user_id, [str(p["articleId"]) for p in raw_progress]
            )
            ex_annotations = self._fetch_rows_by_ids(
                "user_annotations", "id", user_id, [str(a["id"]) for a in raw_annotations]
            )
            ex_words = self._fetch_rows_by_ids(
                "user_saved_words", "id", user_id, [str(w["id"]) for w in raw_words]
            )
            ex_ai_cache = self._fetch_rows_by_ids(
                "user_ai_cache", "cache_key", user_id, [str(c["key"]) for c in raw_ai_cache]
            )
            ex_vocab_reviews = self._fetch_rows_by_ids(
                "user_vocab_reviews",
                "word_id",
                user_id,
                [str(v["wordId"]).strip() for v in raw_vocab_reviews],
            )

            # 1. Articles (LWW with tombstone protection)
            for art in raw_articles:
                art_id = str(art["id"])
                created_at = _normalize_client_iso(art.get("createdAt"), now_dt=now_dt)
                inc_updated = _normalize_client_iso(
                    art.get("updatedAt") or art.get("createdAt"),
                    fallback=created_at,
                    now_dt=now_dt,
                )
                inc_deleted = _normalize_optional_client_iso(art.get("deletedAt"), now_dt=now_dt)
                content = str(art.get("content") or "")
                word_count = max(0, _safe_int(art.get("wordCount"), len(content.split())))
                title = str(art.get("title") or "Untitled")
                source_type = str(art.get("sourceType") or "manual")
                source_name = str(art.get("sourceName") or "")
                author = str(art.get("author") or "")
                published_at = str(art.get("publishedAt") or "")
                summary = str(art.get("summary") or "")
                site_name = str(art.get("siteName") or "")
                difficulty = str(art.get("difficulty") or "")
                folder = str(art.get("folder") or "")
                tags = str(art.get("tags") or "")

                existing = ex_articles.get(art_id)
                if existing is not None:
                    ex_updated = existing["updated_at"]
                    ex_deleted = existing["deleted_at"]
                    if not _newer_or_equal(inc_updated, ex_updated):
                        stale_article_ids.add(art_id)
                        continue
                    if (
                        parse_iso_utc(inc_updated) == parse_iso_utc(ex_updated)
                        and ex_deleted is not None
                        and not inc_deleted
                    ):
                        stale_article_ids.add(art_id)
                        continue
                    if (
                        existing["title"] == title
                        and existing["content"] == content
                        and existing["source_type"] == source_type
                        and existing["source_name"] == source_name
                        and existing["author"] == author
                        and existing["published_at"] == published_at
                        and existing["summary"] == summary
                        and existing["site_name"] == site_name
                        and int(existing["word_count"]) == word_count
                        and existing["difficulty"] == difficulty
                        and existing["folder"] == folder
                        and existing["tags"] == tags
                        and existing["created_at"] == created_at
                        and existing["updated_at"] == inc_updated
                        and existing["deleted_at"] == inc_deleted
                    ):
                        continue
                self._insert_article_row(
                    user_id,
                    {
                        **art,
                        "title": title,
                        "content": content,
                        "sourceType": source_type,
                        "sourceName": source_name,
                        "author": author,
                        "publishedAt": published_at,
                        "summary": summary,
                        "siteName": site_name,
                        "wordCount": word_count,
                        "difficulty": difficulty,
                        "folder": folder,
                        "tags": tags,
                        "createdAt": created_at,
                        "updatedAt": inc_updated,
                        "deletedAt": inc_deleted,
                    },
                )
                refreshed = self._conn.execute(
                    "SELECT * FROM user_articles WHERE user_id = ? AND id = ?",
                    (user_id, art_id),
                ).fetchone()
                if refreshed is not None:
                    ex_articles[art_id] = refreshed

            # 2. Reading Progress (LWW + explicit completedUpdatedAt support)
            for prog in raw_progress:
                art_id = str(prog["articleId"])
                inc_updated = _normalize_client_iso(prog.get("updatedAt"), now_dt=now_dt)
                inc_completed = _normalize_optional_client_iso(prog.get("completedAt"), now_dt=now_dt)
                inc_completed_updated = _normalize_optional_client_iso(
                    prog.get("completedUpdatedAt"),
                    now_dt=now_dt,
                )
                inc_para = _safe_int(prog.get("paragraphIndex"))
                inc_pct = _safe_float(prog.get("percent"))
                existing = ex_progress.get(art_id)
                if existing is not None:
                    merged_completed, merged_completed_updated = _merge_completed_at(
                        existing["completed_at"],
                        existing["completed_updated_at"],
                        inc_completed,
                        inc_completed_updated,
                    )
                    if _newer_or_equal(inc_updated, existing["updated_at"]):
                        if (
                            int(existing["paragraph_index"]) == inc_para
                            and float(existing["percent"]) == inc_pct
                            and existing["updated_at"] == inc_updated
                            and existing["completed_at"] == merged_completed
                            and existing["completed_updated_at"] == merged_completed_updated
                        ):
                            continue
                        seq = self._next_server_seq(user_id, "reading")
                        self._conn.execute(
                            """
                            UPDATE user_reading_progress
                            SET paragraph_index = ?, percent = ?, updated_at = ?,
                                completed_at = ?, completed_updated_at = ?, server_seq = ?
                            WHERE user_id = ? AND article_id = ?
                            """,
                            (
                                inc_para,
                                inc_pct,
                                inc_updated,
                                merged_completed,
                                merged_completed_updated,
                                seq,
                                user_id,
                                art_id,
                            ),
                        )
                    else:
                        if (
                            merged_completed != existing["completed_at"]
                            or merged_completed_updated != existing["completed_updated_at"]
                        ):
                            seq = self._next_server_seq(user_id, "reading")
                            self._conn.execute(
                                """
                                UPDATE user_reading_progress
                                SET completed_at = ?, completed_updated_at = ?, server_seq = ?
                                WHERE user_id = ? AND article_id = ?
                                """,
                                (merged_completed, merged_completed_updated, seq, user_id, art_id),
                            )
                        stale_progress_ids.add(art_id)
                else:
                    seq = self._next_server_seq(user_id, "reading")
                    self._conn.execute(
                        """
                        INSERT INTO user_reading_progress (
                            user_id, article_id, paragraph_index, percent, updated_at,
                            completed_at, completed_updated_at, server_seq
                        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                        """,
                        (
                            user_id,
                            art_id,
                            inc_para,
                            inc_pct,
                            inc_updated,
                            inc_completed,
                            inc_completed_updated,
                            seq,
                        ),
                    )
                refreshed = self._conn.execute(
                    "SELECT * FROM user_reading_progress WHERE user_id = ? AND article_id = ?",
                    (user_id, art_id),
                ).fetchone()
                if refreshed is not None:
                    ex_progress[art_id] = refreshed

            # 3. Annotations (LWW with tombstone protection)
            for ann in raw_annotations:
                ann_id = str(ann["id"])
                created_at = _normalize_client_iso(ann.get("createdAt"), now_dt=now_dt)
                inc_updated = _normalize_client_iso(
                    ann.get("updatedAt") or ann.get("createdAt"),
                    fallback=created_at,
                    now_dt=now_dt,
                )
                inc_deleted = _normalize_optional_client_iso(ann.get("deletedAt"), now_dt=now_dt)
                art_id = str(ann.get("articleId") or "")
                para_idx = _safe_int(ann.get("paragraphIndex"))
                kind = str(ann.get("kind") or "highlight")
                selected_text = str(ann.get("selectedText") or "")
                note = str(ann.get("note") or "")
                meaning = str(ann.get("meaning") or "")
                color = str(ann.get("color") or "yellow")
                start_offset = _safe_int(ann.get("startOffset"))
                end_offset = _safe_int(ann.get("endOffset"))

                existing = ex_annotations.get(ann_id)
                if existing is not None:
                    if not _newer_or_equal(inc_updated, existing["updated_at"]):
                        stale_ann_ids.add(ann_id)
                        continue
                    if (
                        parse_iso_utc(inc_updated) == parse_iso_utc(existing["updated_at"])
                        and existing["deleted_at"] is not None
                        and not inc_deleted
                    ):
                        stale_ann_ids.add(ann_id)
                        continue
                    if (
                        existing["article_id"] == art_id
                        and int(existing["paragraph_index"]) == para_idx
                        and existing["kind"] == kind
                        and existing["selected_text"] == selected_text
                        and existing["note"] == note
                        and existing["meaning"] == meaning
                        and existing["color"] == color
                        and int(existing["start_offset"]) == start_offset
                        and int(existing["end_offset"]) == end_offset
                        and existing["updated_at"] == inc_updated
                        and existing["deleted_at"] == inc_deleted
                    ):
                        continue
                seq = self._next_server_seq(user_id, "reading")
                self._conn.execute(
                    """
                    INSERT INTO user_annotations (
                        user_id, id, article_id, paragraph_index, kind, selected_text,
                        note, meaning, color, start_offset, end_offset, created_at, updated_at, deleted_at, server_seq
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(user_id, id) DO UPDATE SET
                        article_id = excluded.article_id,
                        paragraph_index = excluded.paragraph_index,
                        kind = excluded.kind,
                        selected_text = excluded.selected_text,
                        note = excluded.note,
                        meaning = excluded.meaning,
                        color = excluded.color,
                        start_offset = excluded.start_offset,
                        end_offset = excluded.end_offset,
                        updated_at = excluded.updated_at,
                        deleted_at = excluded.deleted_at,
                        server_seq = excluded.server_seq
                    """,
                    (
                        user_id,
                        ann_id,
                        art_id,
                        para_idx,
                        kind,
                        selected_text,
                        note,
                        meaning,
                        color,
                        start_offset,
                        end_offset,
                        created_at,
                        inc_updated,
                        inc_deleted,
                        seq,
                    ),
                )
                refreshed = self._conn.execute(
                    "SELECT * FROM user_annotations WHERE user_id = ? AND id = ?",
                    (user_id, ann_id),
                ).fetchone()
                if refreshed is not None:
                    ex_annotations[ann_id] = refreshed

            # 4. Saved Words (LWW with tombstone protection)
            for word in raw_words:
                word_id = str(word["id"])
                created_at = _normalize_client_iso(word.get("createdAt"), now_dt=now_dt)
                inc_updated = _normalize_client_iso(
                    word.get("updatedAt") or word.get("createdAt"),
                    fallback=created_at,
                    now_dt=now_dt,
                )
                inc_deleted = _normalize_optional_client_iso(word.get("deletedAt"), now_dt=now_dt)
                art_id = str(word.get("articleId") or "")
                source_type = str(word.get("sourceType") or "reading")
                source_id = str(word.get("sourceId") or "")
                source_title = str(word.get("sourceTitle") or "")
                ref_word_id = str(word.get("wordId") or "")
                lemma = str(word.get("lemma") or "")
                definition = str(word.get("definition") or "")
                pronunciation = str(word.get("pronunciation") or "")
                context_meaning = str(word.get("contextMeaning") or "")
                note = str(word.get("note") or "")
                sentence = str(word.get("sentence") or "")
                sentence_translation = str(word.get("sentenceTranslation") or "")
                para_idx = _safe_int(word.get("paragraphIndex"))

                existing = ex_words.get(word_id)
                if existing is not None:
                    if not _newer_or_equal(inc_updated, existing["updated_at"]):
                        stale_word_ids.add(word_id)
                        continue
                    if (
                        parse_iso_utc(inc_updated) == parse_iso_utc(existing["updated_at"])
                        and existing["deleted_at"] is not None
                        and not inc_deleted
                    ):
                        stale_word_ids.add(word_id)
                        continue
                    if (
                        existing["article_id"] == art_id
                        and existing["source_type"] == source_type
                        and existing["source_id"] == source_id
                        and existing["source_title"] == source_title
                        and existing["word_id"] == ref_word_id
                        and existing["lemma"] == lemma
                        and existing["definition"] == definition
                        and existing["pronunciation"] == pronunciation
                        and existing["context_meaning"] == context_meaning
                        and existing["note"] == note
                        and existing["sentence"] == sentence
                        and existing["sentence_translation"] == sentence_translation
                        and int(existing["paragraph_index"]) == para_idx
                        and existing["updated_at"] == inc_updated
                        and existing["deleted_at"] == inc_deleted
                    ):
                        continue
                seq = self._next_server_seq(user_id, "reading")
                self._conn.execute(
                    """
                    INSERT INTO user_saved_words (
                        user_id, id, article_id, source_type, source_id, source_title,
                        word_id, lemma, definition, pronunciation, context_meaning,
                        note, sentence, sentence_translation, paragraph_index,
                        created_at, updated_at, deleted_at, server_seq
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(user_id, id) DO UPDATE SET
                        article_id = excluded.article_id,
                        source_type = excluded.source_type,
                        source_id = excluded.source_id,
                        source_title = excluded.source_title,
                        word_id = excluded.word_id,
                        lemma = excluded.lemma,
                        definition = excluded.definition,
                        pronunciation = excluded.pronunciation,
                        context_meaning = excluded.context_meaning,
                        note = excluded.note,
                        sentence = excluded.sentence,
                        sentence_translation = excluded.sentence_translation,
                        paragraph_index = excluded.paragraph_index,
                        updated_at = excluded.updated_at,
                        deleted_at = excluded.deleted_at,
                        server_seq = excluded.server_seq
                    """,
                    (
                        user_id,
                        word_id,
                        art_id,
                        source_type,
                        source_id,
                        source_title,
                        ref_word_id,
                        lemma,
                        definition,
                        pronunciation,
                        context_meaning,
                        note,
                        sentence,
                        sentence_translation,
                        para_idx,
                        created_at,
                        inc_updated,
                        inc_deleted,
                        seq,
                    ),
                )
                refreshed = self._conn.execute(
                    "SELECT * FROM user_saved_words WHERE user_id = ? AND id = ?",
                    (user_id, word_id),
                ).fetchone()
                if refreshed is not None:
                    ex_words[word_id] = refreshed

            # 5. AI Cache (LWW by createdAt)
            for item in raw_ai_cache:
                cache_key = str(item["key"])
                inc_created = _normalize_client_iso(item.get("createdAt"), now_dt=now_dt)
                kind = str(item.get("kind") or "")
                content = str(item.get("content") or "")
                existing = ex_ai_cache.get(cache_key)
                if existing is not None:
                    if not _newer_or_equal(inc_created, existing["created_at"]):
                        continue
                    if (
                        existing["kind"] == kind
                        and existing["content"] == content
                        and existing["created_at"] == inc_created
                    ):
                        continue
                seq = self._next_server_seq(user_id, "reading")
                self._conn.execute(
                    """
                    INSERT INTO user_ai_cache (user_id, cache_key, kind, content, created_at, server_seq)
                    VALUES (?, ?, ?, ?, ?, ?)
                    ON CONFLICT(user_id, cache_key) DO UPDATE SET
                        kind = excluded.kind,
                        content = excluded.content,
                        created_at = excluded.created_at,
                        server_seq = excluded.server_seq
                    """,
                    (
                        user_id,
                        cache_key,
                        kind,
                        content,
                        inc_created,
                        seq,
                    ),
                )
                refreshed = self._conn.execute(
                    "SELECT * FROM user_ai_cache WHERE user_id = ? AND cache_key = ?",
                    (user_id, cache_key),
                ).fetchone()
                if refreshed is not None:
                    ex_ai_cache[cache_key] = refreshed

            # 6. Vocab SM-2 Review States (LWW by updatedAt/lastReviewedAt, tie-break reviewCount)
            for item in raw_vocab_reviews:
                word_id = str(item["wordId"]).strip()
                raw_last_reviewed = str(item.get("lastReviewedAt") or "").strip()
                inc_updated = _normalize_client_iso(
                    item.get("updatedAt") or raw_last_reviewed,
                    now_dt=now_dt,
                )
                last_reviewed = (
                    _normalize_client_iso(raw_last_reviewed, fallback=inc_updated, now_dt=now_dt)
                    if raw_last_reviewed
                    else inc_updated
                )
                # nextReviewAt is a scheduled future date; normalize format only without future clamping.
                raw_next_review = str(item.get("nextReviewAt") or "").strip()
                next_review = (
                    _normalize_client_iso(raw_next_review, fallback=raw_next_review, clamp_future=False)
                    if raw_next_review
                    else ""
                )
                inc_review_count = max(0, _safe_int(item.get("reviewCount")))
                reps = max(0, _safe_int(item.get("repetitions")))
                interval_days = max(0, _safe_int(item.get("intervalDays")))
                ease = max(1.3, min(3.0, _safe_float(item.get("easeFactor"), 2.5)))
                lapse_count = max(0, _safe_int(item.get("lapseCount")))

                existing = ex_vocab_reviews.get(word_id)
                if existing is not None:
                    inc_dt = parse_iso_utc(inc_updated)
                    ex_dt = parse_iso_utc(existing["updated_at"])
                    if inc_dt < ex_dt or (
                        inc_dt == ex_dt and inc_review_count < int(existing["review_count"])
                    ):
                        stale_vocab_review_ids.add(word_id)
                        continue
                    if (
                        int(existing["repetitions"]) == reps
                        and int(existing["interval_days"]) == interval_days
                        and float(existing["ease_factor"]) == ease
                        and existing["next_review_at"] == next_review
                        and existing["last_reviewed_at"] == last_reviewed
                        and int(existing["review_count"]) == inc_review_count
                        and int(existing["lapse_count"]) == lapse_count
                        and existing["updated_at"] == inc_updated
                    ):
                        continue
                seq = self._next_server_seq(user_id, "reading")
                self._conn.execute(
                    """
                    INSERT INTO user_vocab_reviews (
                        user_id, word_id, repetitions, interval_days, ease_factor,
                        next_review_at, last_reviewed_at, review_count, lapse_count,
                        updated_at, server_seq
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(user_id, word_id) DO UPDATE SET
                        repetitions = excluded.repetitions,
                        interval_days = excluded.interval_days,
                        ease_factor = excluded.ease_factor,
                        next_review_at = excluded.next_review_at,
                        last_reviewed_at = excluded.last_reviewed_at,
                        review_count = excluded.review_count,
                        lapse_count = excluded.lapse_count,
                        updated_at = excluded.updated_at,
                        server_seq = excluded.server_seq
                    """,
                    (
                        user_id,
                        word_id,
                        reps,
                        interval_days,
                        ease,
                        next_review,
                        last_reviewed,
                        inc_review_count,
                        lapse_count,
                        inc_updated,
                        seq,
                    ),
                )
                refreshed = self._conn.execute(
                    "SELECT * FROM user_vocab_reviews WHERE user_id = ? AND word_id = ?",
                    (user_id, word_id),
                ).fetchone()
                if refreshed is not None:
                    ex_vocab_reviews[word_id] = refreshed

        if not return_changes:
            with self._lock:
                server_seq = self._current_server_seq(user_id, "reading")
            return {
                "serverTime": utc_now_iso(),
                "serverSeq": server_seq,
            }

        with self._lock:
            server_seq = self._current_server_seq(user_id, "reading")

            def _query_since_seq_rows(
                table: str,
                id_col: str,
                stale_ids: set[str],
                *,
                order_by: str = "",
            ) -> list[sqlite3.Row]:
                order_sql = f" ORDER BY {order_by}" if order_by else ""
                if since_seq is not None:
                    if stale_ids:
                        if len(stale_ids) <= _SQL_IN_CHUNK_SIZE:
                            ordered_stale = sorted(stale_ids)
                            placeholders = ", ".join("?" for _ in ordered_stale)
                            return self._conn.execute(
                                f"SELECT * FROM {table} WHERE user_id = ? "
                                f"AND (server_seq > ? OR {id_col} IN ({placeholders})){order_sql}",
                                (user_id, since_seq, *ordered_stale),
                            ).fetchall()
                        # Chunked union to stay well under SQLite SQL parameter limits
                        merged_by_id: dict[str, sqlite3.Row] = {}
                        for row in self._conn.execute(
                            f"SELECT * FROM {table} WHERE user_id = ? AND server_seq > ?",
                            (user_id, since_seq),
                        ).fetchall():
                            merged_by_id[str(row[id_col])] = row
                        for row_id, row in self._fetch_rows_by_ids(
                            table, id_col, user_id, stale_ids
                        ).items():
                            merged_by_id[row_id] = row
                        rows = list(merged_by_id.values())
                        if order_by == "updated_at DESC":
                            rows.sort(key=lambda r: str(r["updated_at"]), reverse=True)
                        return rows
                    return self._conn.execute(
                        f"SELECT * FROM {table} WHERE user_id = ? AND server_seq > ?{order_sql}",
                        (user_id, since_seq),
                    ).fetchall()
                return self._conn.execute(
                    f"SELECT * FROM {table} WHERE user_id = ?{order_sql}",
                    (user_id,),
                ).fetchall()

            def _matches_legacy_since(row: sqlite3.Row, ts_col: str, row_id: str, stale_ids: set[str]) -> bool:
                if since_seq is not None or since_dt is None:
                    return True
                return row_id in stale_ids or parse_iso_utc(row[ts_col]) > since_dt

            articles = [
                self._row_to_article(row)
                for row in _query_since_seq_rows(
                    "user_articles",
                    "id",
                    stale_article_ids,
                    order_by="updated_at DESC",
                )
                if _matches_legacy_since(row, "updated_at", row["id"], stale_article_ids)
            ]

            progress = [
                self._row_to_progress(row)
                for row in _query_since_seq_rows(
                    "user_reading_progress",
                    "article_id",
                    stale_progress_ids,
                )
                if _matches_legacy_since(row, "updated_at", row["article_id"], stale_progress_ids)
            ]

            annotations = [
                self._row_to_annotation(row)
                for row in _query_since_seq_rows(
                    "user_annotations",
                    "id",
                    stale_ann_ids,
                    order_by="updated_at DESC",
                )
                if _matches_legacy_since(row, "updated_at", row["id"], stale_ann_ids)
            ]

            saved_words = [
                self._row_to_saved_word(row)
                for row in _query_since_seq_rows(
                    "user_saved_words",
                    "id",
                    stale_word_ids,
                    order_by="updated_at DESC",
                )
                if _matches_legacy_since(row, "updated_at", row["id"], stale_word_ids)
            ]

            ai_cache = [
                {
                    "key": row["cache_key"],
                    "kind": row["kind"],
                    "content": row["content"],
                    "createdAt": row["created_at"],
                }
                for row in _query_since_seq_rows(
                    "user_ai_cache",
                    "cache_key",
                    set(),
                )
                if _matches_legacy_since(row, "created_at", row["cache_key"], set())
            ]

            vocab_reviews = [
                self._row_to_vocab_review(row)
                for row in _query_since_seq_rows(
                    "user_vocab_reviews",
                    "word_id",
                    stale_vocab_review_ids,
                )
                if _matches_legacy_since(row, "updated_at", row["word_id"], stale_vocab_review_ids)
            ]

        return {
            "articles": articles,
            "progress": progress,
            "annotations": annotations,
            "savedWords": saved_words,
            "aiCache": ai_cache,
            "vocabReviews": vocab_reviews,
            "serverTime": utc_now_iso(),
            "serverSeq": server_seq,
        }

    def get_reading_review_snapshot(self, user_id: str) -> dict[str, Any]:
        """Read-only projection of active article titles, saved words, and annotations."""
        with self._lock:
            title_rows = self._conn.execute(
                "SELECT id, title FROM user_articles WHERE user_id = ? AND deleted_at IS NULL",
                (user_id,),
            ).fetchall()
            word_rows = self._conn.execute(
                """
                SELECT * FROM user_saved_words
                WHERE user_id = ? AND deleted_at IS NULL
                ORDER BY created_at DESC
                """,
                (user_id,),
            ).fetchall()
            ann_rows = self._conn.execute(
                """
                SELECT * FROM user_annotations
                WHERE user_id = ? AND deleted_at IS NULL
                ORDER BY created_at DESC
                """,
                (user_id,),
            ).fetchall()
        return {
            "articleTitles": {str(r["id"]): str(r["title"]) for r in title_rows},
            "savedWords": [self._row_to_saved_word(r) for r in word_rows],
            "annotations": [self._row_to_annotation(r) for r in ann_rows],
        }

    # ------------------------------------------------------------------
    # Listening LWW Sync & Episodes Metadata
    # ------------------------------------------------------------------

    @staticmethod
    def _row_to_listening_progress(row: sqlite3.Row) -> dict[str, Any]:
        try:
            starred = json.loads(row["starred_indices_json"] or "[]")
            if not isinstance(starred, list):
                starred = []
        except json.JSONDecodeError:
            starred = []
        try:
            raw_changes = json.loads(row["starred_changes_json"] or "{}")
            starred_changes = _normalize_starred_changes(raw_changes)
        except json.JSONDecodeError:
            starred_changes = {}
        result: dict[str, Any] = {
            "episodeId": row["episode_id"],
            "positionMs": int(row["position_ms"]),
            "durationMs": int(row["duration_ms"]),
            "activeSentenceIndex": int(row["active_sentence_index"]),
            "totalSentences": int(row["total_sentences"]),
            "maxReachedIndex": int(row["max_reached_index"]),
            "starredIndices": sorted(
                {
                    int(x)
                    for x in starred
                    if isinstance(x, (int, float))
                    and not isinstance(x, bool)
                    and math.isfinite(float(x))
                }
            ),
            "listenedSeconds": int(row["listened_seconds"]),
            "completed": bool(row["completed"]),
            "lastStudiedAt": row["last_studied_at"],
            "updatedAt": row["updated_at"],
        }
        if starred_changes:
            result["starredChanges"] = starred_changes
        return result

    def sync_listening(
        self,
        user_id: str,
        payload: dict[str, Any],
        *,
        return_changes: bool = True,
    ) -> dict[str, Any]:
        since_raw = payload.get("since")
        since_dt = parse_iso_utc(since_raw) if isinstance(since_raw, str) and since_raw.strip() else None
        since_seq_raw = payload.get("sinceSeq")
        since_seq: int | None = None
        if since_seq_raw is not None and not isinstance(since_seq_raw, bool):
            try:
                parsed_seq = int(since_seq_raw)
                if parsed_seq >= 0:
                    since_seq = parsed_seq
            except (TypeError, ValueError):
                since_seq = None
        stale_ids: set[str] = set()
        now_dt = datetime.now(timezone.utc)
        raw_progress = [
            item
            for item in (payload.get("progress") or [])
            if isinstance(item, dict) and item.get("episodeId")
        ]

        with self._transaction():
            ex_map = self._fetch_rows_by_ids(
                "user_listening_progress",
                "episode_id",
                user_id,
                [str(item["episodeId"]) for item in raw_progress],
            )
            for item in raw_progress:
                ep_id = str(item["episodeId"])
                inc_updated = _normalize_client_iso(
                    item.get("updatedAt") or item.get("lastStudiedAt"),
                    now_dt=now_dt,
                )
                inc_last_studied = _normalize_client_iso(
                    item.get("lastStudiedAt") or inc_updated,
                    fallback=inc_updated,
                    now_dt=now_dt,
                )
                inc_starred = item.get("starredIndices")
                norm_starred = (
                    sorted(
                        {
                            _safe_int(x)
                            for x in inc_starred
                            if isinstance(x, (int, float)) and not isinstance(x, bool) and math.isfinite(float(x))
                        }
                    )
                    if isinstance(inc_starred, list)
                    else []
                )
                inc_changes = _normalize_starred_changes(item.get("starredChanges"), now_dt=now_dt)
                existing = ex_map.get(ep_id)
                if existing is not None:
                    inc_is_newer = _newer_or_equal(inc_updated, existing["updated_at"])
                    try:
                        ex_starred_raw = json.loads(existing["starred_indices_json"] or "[]")
                        ex_starred = (
                            {
                                _safe_int(x)
                                for x in ex_starred_raw
                                if isinstance(x, (int, float)) and not isinstance(x, bool) and math.isfinite(float(x))
                            }
                            if isinstance(ex_starred_raw, list)
                            else set()
                        )
                    except json.JSONDecodeError:
                        ex_starred = set()
                    try:
                        ex_changes_raw = json.loads(existing["starred_changes_json"] or "{}")
                        ex_changes = _normalize_starred_changes(ex_changes_raw, clamp_future=False)
                    except json.JSONDecodeError:
                        ex_changes = {}

                    merged_starred, merged_changes = _merge_starred_state(
                        ex_starred,
                        ex_changes,
                        norm_starred,
                        inc_changes,
                    )
                    starred_json = json.dumps(merged_starred)
                    changes_json = json.dumps(merged_changes, sort_keys=True)

                    merged_max_reached = max(
                        int(existing["max_reached_index"]),
                        _safe_int(item.get("maxReachedIndex")),
                    )
                    merged_listened = max(
                        int(existing["listened_seconds"]),
                        _safe_int(item.get("listenedSeconds")),
                    )
                    merged_completed = 1 if (bool(existing["completed"]) or bool(item.get("completed"))) else 0
                    merged_total = max(
                        int(existing["total_sentences"]),
                        _safe_int(item.get("totalSentences")),
                    )
                    merged_duration = max(
                        int(existing["duration_ms"]),
                        _safe_int(item.get("durationMs")),
                    )
                    if inc_is_newer:
                        pos_ms = _safe_int(item.get("positionMs"))
                        active_idx = _safe_int(item.get("activeSentenceIndex"))
                        last_studied = inc_last_studied
                        updated_at = inc_updated
                    else:
                        pos_ms = int(existing["position_ms"])
                        active_idx = int(existing["active_sentence_index"])
                        last_studied = existing["last_studied_at"]
                        updated_at = existing["updated_at"]
                        stale_ids.add(ep_id)

                    if (
                        int(existing["position_ms"]) == pos_ms
                        and int(existing["duration_ms"]) == merged_duration
                        and int(existing["active_sentence_index"]) == active_idx
                        and int(existing["total_sentences"]) == merged_total
                        and int(existing["max_reached_index"]) == merged_max_reached
                        and existing["starred_indices_json"] == starred_json
                        and existing["starred_changes_json"] == changes_json
                        and int(existing["listened_seconds"]) == merged_listened
                        and int(existing["completed"]) == merged_completed
                        and existing["last_studied_at"] == last_studied
                        and existing["updated_at"] == updated_at
                    ):
                        continue

                    seq = self._next_server_seq(user_id, "listening")
                    self._conn.execute(
                        """
                        UPDATE user_listening_progress
                        SET position_ms = ?, duration_ms = ?, active_sentence_index = ?,
                            total_sentences = ?, max_reached_index = ?, starred_indices_json = ?,
                            starred_changes_json = ?, listened_seconds = ?, completed = ?,
                            last_studied_at = ?, updated_at = ?, server_seq = ?
                        WHERE user_id = ? AND episode_id = ?
                        """,
                        (
                            pos_ms,
                            merged_duration,
                            active_idx,
                            merged_total,
                            merged_max_reached,
                            starred_json,
                            changes_json,
                            merged_listened,
                            merged_completed,
                            last_studied,
                            updated_at,
                            seq,
                            user_id,
                            ep_id,
                        ),
                    )
                else:
                    merged_starred, merged_changes = _merge_starred_state(
                        set(),
                        {},
                        norm_starred,
                        inc_changes,
                    )
                    seq = self._next_server_seq(user_id, "listening")
                    self._conn.execute(
                        """
                        INSERT INTO user_listening_progress (
                            user_id, episode_id, position_ms, duration_ms, active_sentence_index,
                            total_sentences, max_reached_index, starred_indices_json,
                            starred_changes_json, listened_seconds, completed, last_studied_at,
                            updated_at, server_seq
                        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                        """,
                        (
                            user_id,
                            ep_id,
                            _safe_int(item.get("positionMs")),
                            _safe_int(item.get("durationMs")),
                            _safe_int(item.get("activeSentenceIndex")),
                            _safe_int(item.get("totalSentences")),
                            _safe_int(item.get("maxReachedIndex")),
                            json.dumps(merged_starred),
                            json.dumps(merged_changes, sort_keys=True),
                            _safe_int(item.get("listenedSeconds")),
                            1 if item.get("completed") else 0,
                            inc_last_studied,
                            inc_updated,
                            seq,
                        ),
                    )
                refreshed = self._conn.execute(
                    "SELECT * FROM user_listening_progress WHERE user_id = ? AND episode_id = ?",
                    (user_id, ep_id),
                ).fetchone()
                if refreshed is not None:
                    ex_map[ep_id] = refreshed

        if not return_changes:
            with self._lock:
                server_seq = self._current_server_seq(user_id, "listening")
            return {
                "serverTime": utc_now_iso(),
                "serverSeq": server_seq,
            }

        with self._lock:
            server_seq = self._current_server_seq(user_id, "listening")

            if since_seq is not None:
                if stale_ids:
                    if len(stale_ids) <= _SQL_IN_CHUNK_SIZE:
                        ordered_stale = sorted(stale_ids)
                        placeholders = ", ".join("?" for _ in ordered_stale)
                        rows = self._conn.execute(
                            "SELECT * FROM user_listening_progress WHERE user_id = ? "
                            f"AND (server_seq > ? OR episode_id IN ({placeholders}))",
                            (user_id, since_seq, *ordered_stale),
                        ).fetchall()
                    else:
                        merged_by_id: dict[str, sqlite3.Row] = {}
                        for row in self._conn.execute(
                            "SELECT * FROM user_listening_progress WHERE user_id = ? AND server_seq > ?",
                            (user_id, since_seq),
                        ).fetchall():
                            merged_by_id[str(row["episode_id"])] = row
                        for row_id, row in self._fetch_rows_by_ids(
                            "user_listening_progress", "episode_id", user_id, stale_ids
                        ).items():
                            merged_by_id[row_id] = row
                        rows = list(merged_by_id.values())
                else:
                    rows = self._conn.execute(
                        "SELECT * FROM user_listening_progress WHERE user_id = ? AND server_seq > ?",
                        (user_id, since_seq),
                    ).fetchall()
                results = [self._row_to_listening_progress(row) for row in rows]
            else:
                results = [
                    self._row_to_listening_progress(row)
                    for row in self._conn.execute(
                        "SELECT * FROM user_listening_progress WHERE user_id = ?",
                        (user_id,),
                    )
                    if row["episode_id"] in stale_ids
                    or since_dt is None
                    or parse_iso_utc(row["updated_at"]) > since_dt
                ]

        return {
            "progress": results,
            "serverTime": utc_now_iso(),
            "serverSeq": server_seq,
        }

    def get_listening_progress_map(self, user_id: str) -> dict[str, dict[str, Any]]:
        with self._lock:
            rows = self._conn.execute(
                "SELECT * FROM user_listening_progress WHERE user_id = ?",
                (user_id,),
            ).fetchall()
            return {r["episode_id"]: self._row_to_listening_progress(r) for r in rows}

    def upsert_episode(self, user_id: str, meta: dict[str, Any]) -> dict[str, Any]:
        now_iso = utc_now_iso()
        ep_id = str(meta["id"])
        pushed_at = str(meta.get("pushedAt") or now_iso)
        with self._transaction():
            self._conn.execute(
                """
                INSERT INTO user_episodes (
                    user_id, episode_id, series, title, duration, sentence_count,
                    audio_filename, audio_size_bytes, audio_sha256, pushed_at, updated_at, deleted_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL)
                ON CONFLICT(user_id, episode_id) DO UPDATE SET
                    series = excluded.series,
                    title = excluded.title,
                    duration = excluded.duration,
                    sentence_count = excluded.sentence_count,
                    audio_filename = excluded.audio_filename,
                    audio_size_bytes = excluded.audio_size_bytes,
                    audio_sha256 = excluded.audio_sha256,
                    pushed_at = excluded.pushed_at,
                    updated_at = excluded.updated_at,
                    deleted_at = NULL
                """,
                (
                    user_id,
                    ep_id,
                    str(meta.get("series") or "未分类"),
                    str(meta.get("title") or ep_id),
                    float(meta.get("duration") or 0.0),
                    int(meta.get("sentenceCount") or 0),
                    str(meta.get("audioFile") or "audio.m4a"),
                    int(meta.get("audioSizeBytes") or 0),
                    str(meta.get("audioSha256") or ""),
                    pushed_at,
                    now_iso,
                ),
            )
        res = self.get_episode(user_id, ep_id)
        assert res is not None
        return res

    @staticmethod
    def _row_to_episode(row: sqlite3.Row) -> dict[str, Any]:
        audio_file = str(row["audio_filename"])
        ext = Path(audio_file).suffix.lower()
        return {
            "id": row["episode_id"],
            "series": row["series"],
            "title": row["title"],
            "duration": float(row["duration"]),
            "sentenceCount": int(row["sentence_count"]),
            "audioFile": audio_file,
            "audioExt": ext,
            "audioSizeBytes": int(row["audio_size_bytes"]),
            "audioSha256": row["audio_sha256"],
            "pushedAt": row["pushed_at"],
            "updatedAt": row["updated_at"],
            "isDemo": False,
        }

    def list_episodes(self, user_id: str) -> list[dict[str, Any]]:
        with self._lock:
            rows = self._conn.execute(
                """
                SELECT * FROM user_episodes
                WHERE user_id = ? AND deleted_at IS NULL
                ORDER BY pushed_at DESC
                """,
                (user_id,),
            ).fetchall()
            return [self._row_to_episode(r) for r in rows]

    def get_episode(self, user_id: str, episode_id: str) -> dict[str, Any] | None:
        with self._lock:
            row = self._conn.execute(
                """
                SELECT * FROM user_episodes
                WHERE user_id = ? AND episode_id = ? AND deleted_at IS NULL
                """,
                (user_id, episode_id),
            ).fetchone()
            return self._row_to_episode(row) if row else None

    def soft_delete_episode(self, user_id: str, episode_id: str) -> bool:
        now_iso = utc_now_iso()
        with self._transaction():
            cur = self._conn.execute(
                """
                UPDATE user_episodes
                SET deleted_at = ?, updated_at = ?
                WHERE user_id = ? AND episode_id = ? AND deleted_at IS NULL
                """,
                (now_iso, now_iso, user_id, episode_id),
            )
            return cur.rowcount > 0

    def get_user_reading_counts(self, user_id: str) -> dict[str, int]:
        with self._lock:
            art_cnt = self._conn.execute(
                "SELECT COUNT(*) FROM user_articles WHERE user_id = ? AND deleted_at IS NULL",
                (user_id,),
            ).fetchone()[0]
            comp_cnt = self._conn.execute(
                """
                SELECT COUNT(*) FROM user_reading_progress p
                JOIN user_articles a ON a.user_id = p.user_id AND a.id = p.article_id
                WHERE p.user_id = ? AND a.deleted_at IS NULL AND p.completed_at IS NOT NULL
                """,
                (user_id,),
            ).fetchone()[0]
            word_cnt = self._conn.execute(
                "SELECT COUNT(*) FROM user_saved_words WHERE user_id = ? AND deleted_at IS NULL",
                (user_id,),
            ).fetchone()[0]
            ann_cnt = self._conn.execute(
                "SELECT COUNT(*) FROM user_annotations WHERE user_id = ? AND deleted_at IS NULL",
                (user_id,),
            ).fetchone()[0]
            return {
                "articleCount": int(art_cnt),
                "completedArticleCount": int(comp_cnt),
                "savedWordCount": int(word_cnt),
                "annotationCount": int(ann_cnt),
            }
