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
_MIN_PASSWORD_LENGTH = 8
_DUMMY_SALT = b"\x00" * 16
_DUMMY_HASH = hashlib.scrypt(
    b"english-learn-dummy-password",
    salt=_DUMMY_SALT,
    n=_SCRYPT_N,
    r=_SCRYPT_R,
    p=_SCRYPT_P,
    dklen=_SCRYPT_DKLEN,
)


def hash_password(password: str) -> str:
    if not isinstance(password, str) or len(password) < _MIN_PASSWORD_LENGTH or len(password) > 128:
        raise ValueError(f"密码长度需在 {_MIN_PASSWORD_LENGTH} 到 128 个字符之间。")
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
    return f"scrypt${_SCRYPT_N}${_SCRYPT_R}${_SCRYPT_P}${salt_b64}${hash_b64}"


def verify_password(password: str, stored_hash: str) -> bool:
    if not password or not stored_hash or not isinstance(stored_hash, str):
        return False
    parts = stored_hash.split("$")
    if parts[0] != "scrypt":
        return False
    if len(parts) == 6:
        try:
            n = int(parts[1])
            r = int(parts[2])
            p = int(parts[3])
            salt = base64.b64decode(parts[4].encode("ascii"), validate=True)
            expected = base64.b64decode(parts[5].encode("ascii"), validate=True)
        except Exception:
            return False
        if n <= 1 or (n & (n - 1)) != 0 or r <= 0 or p <= 0 or n > (1 << 20):
            return False
    elif len(parts) == 3:
        # Backward compatibility with legacy hashes lacking embedded cost params.
        n, r, p = _SCRYPT_N, _SCRYPT_R, _SCRYPT_P
        try:
            salt = base64.b64decode(parts[1].encode("ascii"), validate=True)
            expected = base64.b64decode(parts[2].encode("ascii"), validate=True)
        except Exception:
            return False
    else:
        return False
    if not salt or not expected:
        return False
    try:
        derived = hashlib.scrypt(
            password.encode("utf-8"),
            salt=salt,
            n=n,
            r=r,
            p=p,
            dklen=len(expected),
        )
    except ValueError:
        return False
    return hmac.compare_digest(derived, expected)


def verify_dummy_password(password: str) -> None:
    """Spend comparable CPU time when a username does not exist."""
    try:
        derived = hashlib.scrypt(
            (password or "").encode("utf-8"),
            salt=_DUMMY_SALT,
            n=_SCRYPT_N,
            r=_SCRYPT_R,
            p=_SCRYPT_P,
            dklen=_SCRYPT_DKLEN,
        )
        hmac.compare_digest(derived, _DUMMY_HASH)
    except Exception:
        pass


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
    """In-memory per-key sliding-window rate limiter with bounded memory."""

    def __init__(
        self,
        max_attempts: int = 10,
        window_seconds: int = 300,
        max_keys: int = 10_000,
    ) -> None:
        self._max_attempts = max(1, int(max_attempts))
        self._window_seconds = max(1, int(window_seconds))
        self._max_keys = max(16, int(max_keys))
        self._lock = threading.Lock()
        self._events: dict[str, deque[float]] = {}
        self._last_sweep: float = 0.0

    def _prune(self, bucket: deque[float], ts: float) -> None:
        cutoff = ts - self._window_seconds
        while bucket and bucket[0] <= cutoff:
            bucket.popleft()

    def _sweep_locked(self, ts: float, *, force: bool = False) -> None:
        if not force and (ts - self._last_sweep) < max(30.0, float(self._window_seconds) / 2.0):
            return
        self._last_sweep = ts
        expired_keys: list[str] = []
        for k, bucket in self._events.items():
            self._prune(bucket, ts)
            if not bucket:
                expired_keys.append(k)
        for k in expired_keys:
            self._events.pop(k, None)

        # Hard cap: drop oldest-accessed keys if still above max_keys (dict preserves insertion order).
        while len(self._events) > self._max_keys:
            oldest_key = next(iter(self._events))
            self._events.pop(oldest_key, None)

    def is_blocked(self, key: str, *, now: float | None = None) -> bool:
        ts = time.time() if now is None else float(now)
        with self._lock:
            self._sweep_locked(ts)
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
            bucket = self._events.get(key)
            if bucket is None:
                if len(self._events) >= self._max_keys:
                    self._sweep_locked(ts, force=True)
                while len(self._events) >= self._max_keys:
                    oldest_key = next(iter(self._events))
                    self._events.pop(oldest_key, None)
                bucket = deque()
                self._events[key] = bucket
            else:
                self._prune(bucket, ts)
                # Refresh LRU position so recently active keys are not evicted first.
                self._events.pop(key, None)
                self._events[key] = bucket
            bucket.append(ts)

    def record_failure(self, key: str, *, now: float | None = None) -> None:
        self.record(key, now=now)

    def reset(self, key: str) -> None:
        with self._lock:
            self._events.pop(key, None)

    @property
    def tracked_keys(self) -> int:
        with self._lock:
            return len(self._events)


LoginRateLimiter = SlidingRateLimiter
