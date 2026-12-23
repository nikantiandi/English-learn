from __future__ import annotations

import hashlib
import hmac
import threading
import time
from collections import deque

SESSION_COOKIE_NAME = "el_cloud_session"
DEFAULT_SESSION_TTL_SECONDS = 30 * 24 * 3600


def verify_token_value(candidate: str | None, expected_token: str) -> bool:
    if not expected_token or not candidate:
        return False
    return hmac.compare_digest(candidate.strip(), expected_token)


def verify_bearer_token(header: str | None, expected_token: str) -> bool:
    if not header or not expected_token:
        return False
    parts = header.strip().split(None, 1)
    if len(parts) != 2 or parts[0].lower() != "bearer":
        return False
    return hmac.compare_digest(parts[1].strip(), expected_token)


def _sign_expiry(token: str, expiry: int) -> str:
    msg = f"el-cloud-session:{expiry}".encode("utf-8")
    return hmac.new(token.encode("utf-8"), msg, hashlib.sha256).hexdigest()


def create_session_cookie(
    token: str,
    *,
    now: int | None = None,
    ttl_seconds: int = DEFAULT_SESSION_TTL_SECONDS,
) -> str:
    if not token:
        raise ValueError("Cloud token must not be empty")
    ts = int(time.time()) if now is None else int(now)
    expiry = ts + max(60, int(ttl_seconds))
    sig = _sign_expiry(token, expiry)
    return f"{expiry}.{sig}"


def verify_session_cookie(
    cookie: str | None,
    token: str,
    *,
    now: int | None = None,
) -> bool:
    if not cookie or not token:
        return False
    parts = cookie.strip().split(".", 1)
    if len(parts) != 2:
        return False
    exp_raw, sig = parts
    try:
        expiry = int(exp_raw)
    except ValueError:
        return False
    ts = int(time.time()) if now is None else int(now)
    if expiry < ts:
        return False
    expected = _sign_expiry(token, expiry)
    return hmac.compare_digest(sig, expected)


class LoginRateLimiter:
    """In-memory per-IP sliding-window failed-login limiter."""

    def __init__(self, max_failures: int = 10, window_seconds: int = 300) -> None:
        self._max_failures = max(1, int(max_failures))
        self._window_seconds = max(1, int(window_seconds))
        self._lock = threading.Lock()
        self._failures: dict[str, deque[float]] = {}

    def _prune(self, bucket: deque[float], ts: float) -> None:
        cutoff = ts - self._window_seconds
        while bucket and bucket[0] <= cutoff:
            bucket.popleft()

    def is_blocked(self, key: str, *, now: float | None = None) -> bool:
        ts = time.time() if now is None else float(now)
        with self._lock:
            bucket = self._failures.get(key)
            if not bucket:
                return False
            self._prune(bucket, ts)
            if not bucket:
                self._failures.pop(key, None)
                return False
            return len(bucket) >= self._max_failures

    def record_failure(self, key: str, *, now: float | None = None) -> None:
        ts = time.time() if now is None else float(now)
        with self._lock:
            bucket = self._failures.setdefault(key, deque())
            self._prune(bucket, ts)
            bucket.append(ts)

    def reset(self, key: str) -> None:
        with self._lock:
            self._failures.pop(key, None)
