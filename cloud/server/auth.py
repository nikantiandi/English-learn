from __future__ import annotations

import base64
import hashlib
import hmac
import secrets
import threading
import time
from collections import deque

SESSION_COOKIE_NAME = "el_cloud_session"
DEFAULT_SESSION_TTL_SECONDS = 30 * 24 * 3600

_SCRYPT_N = 16384
_SCRYPT_R = 8
_SCRYPT_P = 1
_SCRYPT_DKLEN = 32


def hash_password(password: str) -> str:
    if not isinstance(password, str) or len(password) < 6 or len(password) > 128:
        raise ValueError("密码长度需在 6 到 128 个字符之间。")
    salt = secrets.token_bytes(16)
    derived = hashlib.scrypt(
        password.encode("utf-8"),
        salt=salt,
        n=_SCRYPT_N,
        r=_SCRYPT_R,
        p=_SCRYPT_P,
        dklen=_SCRYPT_DKLEN,
    )
    salt_b64 = base64.b64encode(salt).decode("ascii")
    hash_b64 = base64.b64encode(derived).decode("ascii")
    return f"scrypt${salt_b64}${hash_b64}"


def verify_password(password: str, stored_hash: str) -> bool:
    if not password or not stored_hash or not isinstance(stored_hash, str):
        return False
    parts = stored_hash.split("$")
    if len(parts) != 3 or parts[0] != "scrypt":
        return False
    try:
        salt = base64.b64decode(parts[1].encode("ascii"), validate=True)
        expected = base64.b64decode(parts[2].encode("ascii"), validate=True)
    except Exception:
        return False
    if not salt or not expected:
        return False
    try:
        derived = hashlib.scrypt(
            password.encode("utf-8"),
            salt=salt,
            n=_SCRYPT_N,
            r=_SCRYPT_R,
            p=_SCRYPT_P,
            dklen=len(expected),
        )
    except ValueError:
        return False
    return hmac.compare_digest(derived, expected)


def hash_session_token(raw_token: str) -> str:
    return hashlib.sha256(raw_token.strip().encode("utf-8")).hexdigest()


def generate_session_token() -> tuple[str, str]:
    raw_token = secrets.token_urlsafe(32)
    return raw_token, hash_session_token(raw_token)


def extract_bearer_token(header: str | None) -> str | None:
    if not header:
        return None
    parts = header.strip().split(None, 1)
    if len(parts) != 2 or parts[0].lower() != "bearer":
        return None
    token = parts[1].strip()
    return token or None


class SlidingRateLimiter:
    """In-memory per-key sliding-window rate limiter."""

    def __init__(self, max_attempts: int = 10, window_seconds: int = 300) -> None:
        self._max_attempts = max(1, int(max_attempts))
        self._window_seconds = max(1, int(window_seconds))
        self._lock = threading.Lock()
        self._events: dict[str, deque[float]] = {}

    def _prune(self, bucket: deque[float], ts: float) -> None:
        cutoff = ts - self._window_seconds
        while bucket and bucket[0] <= cutoff:
            bucket.popleft()

    def is_blocked(self, key: str, *, now: float | None = None) -> bool:
        ts = time.time() if now is None else float(now)
        with self._lock:
            bucket = self._events.get(key)
            if not bucket:
                return False
            self._prune(bucket, ts)
            if not bucket:
                self._events.pop(key, None)
                return False
            return len(bucket) >= self._max_attempts

    def record(self, key: str, *, now: float | None = None) -> None:
        ts = time.time() if now is None else float(now)
        with self._lock:
            bucket = self._events.setdefault(key, deque())
            self._prune(bucket, ts)
            bucket.append(ts)

    def record_failure(self, key: str, *, now: float | None = None) -> None:
        self.record(key, now=now)

    def reset(self, key: str) -> None:
        with self._lock:
            self._events.pop(key, None)


LoginRateLimiter = SlidingRateLimiter
