from __future__ import annotations

import hashlib
import hmac
import json
import os
import re
import tempfile
from collections.abc import Iterator
from pathlib import Path
from typing import Any

from urllib.parse import urlparse

from fastapi import Depends, FastAPI, File, Form, HTTPException, Request, Response, UploadFile, status
from fastapi.responses import FileResponse, JSONResponse, StreamingResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, Field
from starlette.concurrency import run_in_threadpool

from server.auth import (
    DEFAULT_SESSION_TTL_SECONDS,
    SESSION_COOKIE_NAME,
    SlidingRateLimiter,
    extract_bearer_token,
)
from server.config import CloudSettings
from server.db import AuthError, CloudDatabase, ConflictError, DatabaseError, QuotaLimitError
from server.storage import (
    CloudStorage,
    DiskSpaceError,
    ForbiddenResourceError,
    QuotaExceededError,
    StorageValidationError,
)


class RegisterRequest(BaseModel):
    username: str
    password: str
    displayName: str = ""
    inviteCode: str = ""
    deviceName: str = ""


class LoginRequest(BaseModel):
    username: str
    password: str
    deviceName: str = ""


class ChangePasswordRequest(BaseModel):
    oldPassword: str
    newPassword: str


class DeleteAccountRequest(BaseModel):
    password: str


class SyncReadingRequest(BaseModel):
    since: str | None = None
    sinceSeq: int | None = None
    articles: list[dict[str, Any]] = Field(default_factory=list)
    progress: list[dict[str, Any]] = Field(default_factory=list)
    annotations: list[dict[str, Any]] = Field(default_factory=list)
    savedWords: list[dict[str, Any]] = Field(default_factory=list)
    aiCache: list[dict[str, Any]] = Field(default_factory=list)
    vocabReviews: list[dict[str, Any]] = Field(default_factory=list)


class SyncListeningRequest(BaseModel):
    since: str | None = None
    sinceSeq: int | None = None
    progress: list[dict[str, Any]] = Field(default_factory=list)


_CSP_HEADER = (
    "default-src 'self'; "
    "img-src 'self' data:; "
    "media-src 'self' blob:; "
    "style-src 'self' 'unsafe-inline'; "
    "script-src 'self'; "
    "connect-src 'self'; "
    "frame-ancestors 'none'; "
    "base-uri 'self'; "
    "form-action 'self'"
)
_STATE_CHANGING_METHODS = frozenset({"POST", "PUT", "PATCH", "DELETE"})


class _BodyTooLargeError(Exception):
    """Sentinel raised when an incoming ASGI request body exceeds its limit."""


class _SecurityAndBodyLimitMiddleware:
    """Enforces upload size limits before multipart parsing and adds security headers."""

    def __init__(self, app: Any, *, cfg: CloudSettings) -> None:
        self.app = app
        self.cfg = cfg

    def _max_body_for(self, method: str, path: str) -> int | None:
        if method != "POST":
            return None
        if path == "/api/backup":
            return self.cfg.max_backup_bytes + (4 * 1024 * 1024)
        if path.startswith("/api/episodes/") and not path.endswith("/audio"):
            return self.cfg.max_episode_bytes + (8 * 1024 * 1024)
        return 16 * 1024 * 1024

    def _is_https_scope(self, scope: dict[str, Any], headers: dict[bytes, bytes]) -> bool:
        if scope.get("scheme") == "https":
            return True
        if self.cfg.trust_proxy:
            proto = headers.get(b"x-forwarded-proto", b"").decode("latin1").split(",")[0].strip().lower()
            return proto == "https"
        return False

    async def __call__(self, scope: dict[str, Any], receive: Any, send: Any) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        method = str(scope.get("method") or "").upper()
        path = str(scope.get("path") or "")
        headers = {k.lower(): v for k, v in (scope.get("headers") or [])}
        is_https = self._is_https_scope(scope, headers)

        def _append_security_headers(message: dict[str, Any]) -> None:
            raw_headers = list(message.get("headers") or [])
            existing = {k.lower() for k, _ in raw_headers}
            defaults = [
                (b"x-content-type-options", b"nosniff"),
                (b"x-frame-options", b"DENY"),
                (b"referrer-policy", b"same-origin"),
                (b"content-security-policy", _CSP_HEADER.encode("ascii")),
            ]
            if is_https:
                defaults.append((b"strict-transport-security", b"max-age=31536000; includeSubDomains"))
            for key, val in defaults:
                if key not in existing:
                    raw_headers.append((key, val))
            message["headers"] = raw_headers

        limit = self._max_body_for(method, path)
        if limit is not None:
            cl_raw = headers.get(b"content-length", b"").decode("latin1").strip()
            if cl_raw.isdigit() and int(cl_raw) > limit:
                resp = JSONResponse(
                    status_code=413,
                    content={"detail": "上传内容超过大小限制。"},
                )
                await resp(scope, receive, _wrap_send(send, _append_security_headers))
                return

        received_total = 0
        response_started = False

        async def limited_receive() -> dict[str, Any]:
            nonlocal received_total
            message = await receive()
            if limit is not None and message.get("type") == "http.request":
                body = message.get("body") or b""
                received_total += len(body)
                if received_total > limit:
                    raise _BodyTooLargeError()
            return message

        async def wrapped_send(message: dict[str, Any]) -> None:
            nonlocal response_started
            if message.get("type") == "http.response.start":
                response_started = True
                _append_security_headers(message)
            await send(message)

        try:
            await self.app(scope, limited_receive, wrapped_send)
        except _BodyTooLargeError:
            if not response_started:
                resp = JSONResponse(
                    status_code=413,
                    content={"detail": "上传内容超过大小限制。"},
                )
                await resp(scope, receive, wrapped_send)


def _wrap_send(send: Any, header_hook: Any) -> Any:
    async def inner(message: dict[str, Any]) -> None:
        if message.get("type") == "http.response.start":
            header_hook(message)
        await send(message)

    return inner


def _client_ip(request: Request, *, trust_proxy: bool = False) -> str:
    if trust_proxy:
        forwarded = request.headers.get("x-forwarded-for", "").strip()
        if forwarded:
            # Behind an appending reverse proxy, the rightmost entry is the peer IP.
            parts = [part.strip() for part in forwarded.split(",") if part.strip()]
            if parts:
                return parts[-1]
    if request.client and request.client.host:
        return request.client.host
    return "unknown"


def _is_https_request(request: Request, *, trust_proxy: bool = False) -> bool:
    if request.url.scheme == "https":
        return True
    if trust_proxy:
        proto = request.headers.get("x-forwarded-proto", "").split(",")[0].strip().lower()
        return proto == "https"
    return False


def _enforce_same_origin_for_cookie_csrf(request: Request, *, trust_proxy: bool = False) -> None:
    """Block cross-site cookie-authenticated mutations when Origin mismatches Host."""
    if request.method.upper() not in _STATE_CHANGING_METHODS:
        return
    if extract_bearer_token(request.headers.get("authorization")):
        return
    if not request.cookies.get(SESSION_COOKIE_NAME):
        return
    origin = request.headers.get("origin", "").strip()
    if not origin:
        return
    parsed = urlparse(origin)
    host = request.headers.get("host", "").strip().lower()
    if trust_proxy:
        forwarded_host = request.headers.get("x-forwarded-host", "").split(",")[0].strip().lower()
        if forwarded_host:
            host = forwarded_host
    if not parsed.netloc or parsed.netloc.lower() != host:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="跨站请求被拒绝。",
        )


async def _spool_upload_to_tempfile(
    uploaded: Any,
    max_bytes: int,
    error_detail: str,
    tmp_dir: Path,
) -> tuple[Path, int, str]:
    tmp_dir.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=".upload-", suffix=".bin", dir=str(tmp_dir))
    tmp_path = Path(tmp_name)
    hasher = hashlib.sha256()
    total = 0
    try:
        with os.fdopen(fd, "wb") as handle:
            while True:
                chunk = await uploaded.read(64 * 1024)
                if not chunk:
                    break
                total += len(chunk)
                if total > max_bytes:
                    raise HTTPException(status_code=413, detail=error_detail)
                hasher.update(chunk)
                handle.write(chunk)
        return tmp_path, total, hasher.hexdigest()
    except Exception:
        tmp_path.unlink(missing_ok=True)
        raise


async def _spool_request_body_to_tempfile(
    request: Request,
    max_bytes: int,
    error_detail: str,
    tmp_dir: Path,
) -> tuple[Path, int, str]:
    tmp_dir.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=".upload-", suffix=".bin", dir=str(tmp_dir))
    tmp_path = Path(tmp_name)
    hasher = hashlib.sha256()
    total = 0
    try:
        with os.fdopen(fd, "wb") as handle:
            async for chunk in request.stream():
                if not chunk:
                    continue
                total += len(chunk)
                if total > max_bytes:
                    raise HTTPException(status_code=413, detail=error_detail)
                hasher.update(chunk)
                handle.write(chunk)
        return tmp_path, total, hasher.hexdigest()
    except Exception:
        tmp_path.unlink(missing_ok=True)
        raise


def _set_session_cookie(
    response: Response,
    request: Request,
    raw_token: str,
    *,
    trust_proxy: bool = False,
) -> None:
    is_https = _is_https_request(request, trust_proxy=trust_proxy)
    response.set_cookie(
        key=SESSION_COOKIE_NAME,
        value=raw_token,
        max_age=DEFAULT_SESSION_TTL_SECONDS,
        httponly=True,
        samesite="lax",
        secure=is_https,
        path="/",
    )


def _extract_request_token(request: Request) -> str | None:
    bearer = extract_bearer_token(request.headers.get("authorization"))
    if bearer:
        return bearer
    cookie = request.cookies.get(SESSION_COOKIE_NAME)
    if cookie and cookie.strip():
        return cookie.strip()
    return None


def create_app(settings: CloudSettings | None = None) -> FastAPI:
    cfg = settings or CloudSettings.from_env()
    cfg.data_dir.mkdir(parents=True, exist_ok=True)
    db = CloudDatabase(cfg.data_dir / "cloud.db")
    db.prune_expired_sessions()
    db.prune_old_tombstones()
    storage = CloudStorage(settings=cfg, db=db)
    login_limiter = SlidingRateLimiter(max_attempts=10, window_seconds=300)
    login_user_limiter = SlidingRateLimiter(max_attempts=10, window_seconds=300)
    login_account_limiter = SlidingRateLimiter(max_attempts=20, window_seconds=300)
    register_limiter = SlidingRateLimiter(max_attempts=10, window_seconds=3600)
    upload_tmp_dir = cfg.data_dir / ".tmp-uploads"

    app = FastAPI(
        title="English-learn Multi-User Cloud",
        version="2.0.0",
        docs_url=None,
        redoc_url=None,
        openapi_url=None,
    )
    app.add_middleware(_SecurityAndBodyLimitMiddleware, cfg=cfg)
    app.state.settings = cfg
    app.state.db = db
    app.state.storage = storage
    app.state.login_limiter = login_limiter
    app.state.login_user_limiter = login_user_limiter
    app.state.login_account_limiter = login_account_limiter
    app.state.register_limiter = register_limiter

    def require_session(request: Request) -> dict[str, Any]:
        _enforce_same_origin_for_cookie_csrf(request, trust_proxy=cfg.trust_proxy)
        raw_token = _extract_request_token(request)
        if not raw_token:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="未登录或登录已过期，请重新登录。",
            )
        session = db.resolve_session(raw_token)
        if session is None:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="会话无效或已失效，请重新登录。",
            )
        return {**session, "rawToken": raw_token}

    # ------------------------------------------------------------------
    # Health & Authentication
    # ------------------------------------------------------------------

    @app.get("/api/health")
    def health() -> dict[str, Any]:
        return {
            "status": "ok",
            "version": "2.0.0",
            "allowRegister": cfg.allow_register,
            "inviteCodeRequired": bool(cfg.invite_code),
        }

    @app.post("/api/auth/register", status_code=status.HTTP_201_CREATED)
    def register(
        payload: RegisterRequest,
        request: Request,
        response: Response,
    ) -> dict[str, Any]:
        if not cfg.allow_register:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="服务器当前已关闭新账号注册。",
            )
        ip = _client_ip(request, trust_proxy=cfg.trust_proxy)
        if register_limiter.is_blocked(ip):
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="注册过于频繁，请稍后再试。",
            )
        register_limiter.record(ip)

        if cfg.invite_code:
            candidate = payload.inviteCode.strip()
            if not candidate or not hmac.compare_digest(candidate, cfg.invite_code):
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="邀请码不正确。",
                )

        try:
            user = db.create_user(
                username=payload.username,
                password=payload.password,
                display_name=payload.displayName,
                settings=cfg,
                seed_sample=True,
            )
        except ConflictError as exc:
            raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail=str(exc)) from exc
        except QuotaLimitError as exc:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=str(exc)) from exc
        except (DatabaseError, ValueError) as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc

        session = db.create_session(
            user["id"],
            device_name=payload.deviceName or "Unknown Device",
            ttl_seconds=DEFAULT_SESSION_TTL_SECONDS,
        )
        _set_session_cookie(
            response,
            request,
            session["accessToken"],
            trust_proxy=cfg.trust_proxy,
        )
        return {
            "user": user,
            "accessToken": session["accessToken"],
            "expiresAt": session["expiresAt"],
        }

    @app.post("/api/auth/login")
    def login(
        payload: LoginRequest,
        request: Request,
        response: Response,
    ) -> dict[str, Any]:
        ip = _client_ip(request, trust_proxy=cfg.trust_proxy)
        account_key = payload.username.strip().lower()[:64]
        user_key = f"{ip}:{account_key}"
        if (
            login_limiter.is_blocked(ip)
            or login_user_limiter.is_blocked(user_key)
            or (account_key and login_account_limiter.is_blocked(account_key))
        ):
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="登录失败次数过多，请 5 分钟后再试。",
            )
        user = db.authenticate_user(payload.username, payload.password)
        if user is None:
            login_limiter.record(ip)
            login_user_limiter.record(user_key)
            if account_key:
                login_account_limiter.record(account_key)
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="用户名或密码错误。",
            )
        # Only reset the per-(ip, user) bucket; never reset IP-wide failure budget on a single login.
        login_user_limiter.reset(user_key)
        session = db.create_session(
            user["id"],
            device_name=payload.deviceName or "Unknown Device",
            ttl_seconds=DEFAULT_SESSION_TTL_SECONDS,
        )
        _set_session_cookie(
            response,
            request,
            session["accessToken"],
            trust_proxy=cfg.trust_proxy,
        )
        return {
            "user": user,
            "accessToken": session["accessToken"],
            "expiresAt": session["expiresAt"],
        }

    @app.post("/api/auth/logout")
    def logout(request: Request, response: Response) -> dict[str, Any]:
        _enforce_same_origin_for_cookie_csrf(request, trust_proxy=cfg.trust_proxy)
        raw_token = _extract_request_token(request)
        if raw_token:
            db.revoke_session(raw_token)
        response.delete_cookie(key=SESSION_COOKIE_NAME, path="/")
        return {"authenticated": False}

    @app.get("/api/auth/me")
    def auth_me(session: dict[str, Any] = Depends(require_session)) -> dict[str, Any]:
        return {
            "authenticated": True,
            "user": session["user"],
            "expiresAt": session["expiresAt"],
        }

    @app.post("/api/auth/change-password")
    def change_password(
        payload: ChangePasswordRequest,
        session: dict[str, Any] = Depends(require_session),
    ) -> dict[str, Any]:
        try:
            user = db.change_password(
                session["user"]["id"],
                old_password=payload.oldPassword,
                new_password=payload.newPassword,
                keep_token_hash=session["tokenHash"],
            )
        except AuthError as exc:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail=str(exc)) from exc
        except (DatabaseError, ValueError) as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        return {"updated": True, "user": user}

    @app.get("/api/auth/sessions")
    def list_sessions(session: dict[str, Any] = Depends(require_session)) -> dict[str, Any]:
        sessions = db.list_sessions(
            session["user"]["id"],
            current_token_hash=session["tokenHash"],
        )
        return {"sessions": sessions}

    @app.delete("/api/auth/sessions/others")
    def revoke_other_sessions(
        session: dict[str, Any] = Depends(require_session),
    ) -> dict[str, Any]:
        revoked = db.revoke_other_sessions(
            session["user"]["id"],
            keep_token_hash=session["tokenHash"],
        )
        return {"revokedCount": revoked}

    @app.delete("/api/auth/sessions/{session_id}")
    def revoke_session_by_id(
        session_id: str,
        session: dict[str, Any] = Depends(require_session),
    ) -> dict[str, Any]:
        revoked = db.revoke_session_by_id(session["user"]["id"], session_id)
        if not revoked:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="找不到指定的活跃会话。")
        return {"revoked": True, "id": session_id}

    @app.delete("/api/auth/account")
    def delete_account(
        payload: DeleteAccountRequest,
        response: Response,
        session: dict[str, Any] = Depends(require_session),
    ) -> dict[str, Any]:
        user_id = session["user"]["id"]
        try:
            db.delete_user(user_id, password=payload.password)
        except AuthError as exc:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail=str(exc)) from exc
        storage.delete_user_storage(user_id)
        response.delete_cookie(key=SESSION_COOKIE_NAME, path="/")
        return {"deleted": True}

    # ------------------------------------------------------------------
    # Bidirectional LWW Sync Endpoints (Reading & Listening)
    # ------------------------------------------------------------------

    @app.post("/api/sync/reading")
    def sync_reading(
        payload: SyncReadingRequest,
        session: dict[str, Any] = Depends(require_session),
    ) -> dict[str, Any]:
        return db.sync_reading(session["user"]["id"], payload.model_dump())

    @app.post("/api/sync/listening")
    def sync_listening(
        payload: SyncListeningRequest,
        session: dict[str, Any] = Depends(require_session),
    ) -> dict[str, Any]:
        return db.sync_listening(session["user"]["id"], payload.model_dump())

    # ------------------------------------------------------------------
    # Status & Full Backup Sync (Per-User Isolated)
    # ------------------------------------------------------------------

    @app.get("/api/status")
    def get_status(session: dict[str, Any] = Depends(require_session)) -> dict[str, Any]:
        user = session["user"]
        user_id = user["id"]
        episodes = storage.list_episodes_for_user(user_id)
        counts = db.get_user_reading_counts(user_id)
        return {
            "status": "ok",
            "user": user,
            "backup": storage.get_latest_backup_meta(user_id),
            "episodeCount": len(episodes),
            "storageUsageBytes": storage.user_storage_usage_bytes(user_id),
            "storageQuotaBytes": user["storageQuotaBytes"],
            "articleCount": counts["articleCount"],
            "savedWordCount": counts["savedWordCount"],
        }

    @app.post("/api/backup")
    async def upload_backup(
        request: Request,
        session: dict[str, Any] = Depends(require_session),
    ) -> JSONResponse:
        content_length = request.headers.get("content-length")
        if content_length and content_length.isdigit():
            if int(content_length) > cfg.max_backup_bytes + (4 * 1024 * 1024):
                raise HTTPException(status_code=413, detail="备份文件超过大小限制。")

        content_type = request.headers.get("content-type", "").lower()
        tmp_path: Path | None = None
        try:
            if "multipart/form-data" in content_type:
                form = await request.form()
                try:
                    uploaded = form.get("file")
                    if uploaded is None or not hasattr(uploaded, "read"):
                        raise HTTPException(status_code=400, detail="缺少 file 上传字段。")
                    tmp_path, _size, sha256 = await _spool_upload_to_tempfile(
                        uploaded,
                        cfg.max_backup_bytes,
                        "备份文件超过大小限制。",
                        upload_tmp_dir,
                    )
                finally:
                    await form.close()
            else:
                tmp_path, _size, sha256 = await _spool_request_body_to_tempfile(
                    request,
                    cfg.max_backup_bytes,
                    "备份文件超过大小限制。",
                    upload_tmp_dir,
                )

            try:
                meta = await run_in_threadpool(
                    storage.save_backup,
                    session["user"],
                    tmp_path,
                    precomputed_sha256=sha256,
                )
            except DiskSpaceError as exc:
                raise HTTPException(status_code=507, detail=str(exc)) from exc
            except QuotaExceededError as exc:
                raise HTTPException(status_code=413, detail=str(exc)) from exc
            except StorageValidationError as exc:
                raise HTTPException(status_code=400, detail=str(exc)) from exc
            return JSONResponse(status_code=status.HTTP_200_OK, content=meta)
        finally:
            if tmp_path is not None:
                tmp_path.unlink(missing_ok=True)

    @app.get("/api/backup/latest")
    def download_latest_backup(session: dict[str, Any] = Depends(require_session)) -> FileResponse:
        user_id = session["user"]["id"]
        zip_path = storage.get_latest_backup_path(user_id)
        meta = storage.get_latest_backup_meta(user_id)
        if zip_path is None or meta is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="云端还没有任何学习备份。",
            )
        headers = {
            "X-Backup-Sha256": str(meta.get("sha256") or ""),
            "X-Backup-Uploaded-At": str(meta.get("uploadedAt") or ""),
        }
        return FileResponse(
            path=zip_path,
            media_type="application/zip",
            filename="English-learn-cloud-latest.zip",
            headers=headers,
        )

    # ------------------------------------------------------------------
    # Review Data APIs (Fallback Web UI)
    # ------------------------------------------------------------------

    @app.get("/api/review/overview")
    def review_overview(session: dict[str, Any] = Depends(require_session)) -> dict[str, Any]:
        return storage.read_overview_for_user(session["user"])

    @app.get("/api/review/vocabulary")
    def review_vocabulary(
        q: str = "",
        source_type: str = "all",
        session: dict[str, Any] = Depends(require_session),
    ) -> dict[str, Any]:
        return storage.read_vocabulary_for_user(
            session["user"]["id"],
            query=q,
            source_type=source_type,
        )

    @app.get("/api/review/wrong-book")
    def review_wrong_book(
        status: str = "active",
        exam_type: str = "all",
        session: dict[str, Any] = Depends(require_session),
    ) -> dict[str, Any]:
        return storage.read_wrong_book_for_user(
            session["user"]["id"],
            status=status,
            exam_type=exam_type,
        )

    # ------------------------------------------------------------------
    # Listening Episodes & HTTP Range + ETag Audio Streaming
    # ------------------------------------------------------------------

    @app.get("/api/episodes")
    def list_episodes(session: dict[str, Any] = Depends(require_session)) -> dict[str, Any]:
        return {"episodes": storage.list_episodes_for_user(session["user"]["id"])}

    @app.post("/api/episodes/{episode_id}")
    async def push_episode(
        episode_id: str,
        meta: str = Form(...),
        sentences: str | None = Form(None),
        subtitles: str | None = Form(None),
        audio: UploadFile = File(...),
        session: dict[str, Any] = Depends(require_session),
    ) -> JSONResponse:
        raw_subtitles = sentences if sentences is not None else subtitles
        if raw_subtitles is None:
            raise HTTPException(status_code=400, detail="缺少 sentences 或 subtitles 字段。")
        try:
            meta_obj = json.loads(meta)
            sentences_obj = json.loads(raw_subtitles)
        except json.JSONDecodeError as exc:
            raise HTTPException(
                status_code=400,
                detail="meta 或 sentences 不是有效的 JSON。",
            ) from exc
        if not isinstance(meta_obj, dict) or not isinstance(sentences_obj, list):
            raise HTTPException(
                status_code=400,
                detail="meta 必须是对象且 sentences 必须是数组。",
            )

        tmp_audio_path: Path | None = None
        try:
            tmp_audio_path, audio_size, audio_sha256 = await _spool_upload_to_tempfile(
                audio,
                cfg.max_episode_bytes,
                "音频文件超过单集大小限制。",
                upload_tmp_dir,
            )
            try:
                saved = await run_in_threadpool(
                    storage.save_episode,
                    user=session["user"],
                    episode_id=episode_id,
                    meta=meta_obj,
                    sentences=sentences_obj,
                    audio_filename=audio.filename or "audio.m4a",
                    audio_path=tmp_audio_path,
                    audio_sha256=audio_sha256,
                    audio_size_bytes=audio_size,
                )
            except ForbiddenResourceError as exc:
                raise HTTPException(status_code=403, detail=str(exc)) from exc
            except DiskSpaceError as exc:
                raise HTTPException(status_code=507, detail=str(exc)) from exc
            except QuotaExceededError as exc:
                raise HTTPException(status_code=413, detail=str(exc)) from exc
            except StorageValidationError as exc:
                raise HTTPException(status_code=400, detail=str(exc)) from exc
            return JSONResponse(status_code=status.HTTP_200_OK, content=saved)
        finally:
            if tmp_audio_path is not None:
                tmp_audio_path.unlink(missing_ok=True)

    @app.get("/api/episodes/{episode_id}")
    def get_episode(
        episode_id: str,
        session: dict[str, Any] = Depends(require_session),
    ) -> dict[str, Any]:
        detail = storage.get_episode_for_user(session["user"]["id"], episode_id)
        if detail is None:
            raise HTTPException(status_code=404, detail="找不到该精听集。")
        return detail

    @app.get("/api/episodes/{episode_id}/audio")
    def stream_episode_audio(
        episode_id: str,
        request: Request,
        session: dict[str, Any] = Depends(require_session),
    ) -> Response:
        audio_info = storage.get_episode_audio_path(session["user"]["id"], episode_id)
        if audio_info is None:
            raise HTTPException(status_code=404, detail="找不到该精听集的音频文件。")
        audio_path, media_type, sha256 = audio_info
        file_size = audio_path.stat().st_size
        etag = f'"{sha256}"'
        if request.headers.get("if-none-match") == etag and not request.headers.get("range"):
            return Response(status_code=304, headers={"ETag": etag})

        common_headers = {
            "Accept-Ranges": "bytes",
            "ETag": etag,
            "Cache-Control": "private, max-age=3600",
        }
        range_header = request.headers.get("range")
        if not range_header:
            return StreamingResponse(
                _iter_file_range(audio_path, 0, file_size - 1),
                status_code=status.HTTP_200_OK,
                media_type=media_type,
                headers={**common_headers, "Content-Length": str(file_size)},
            )

        parsed = _parse_byte_range(range_header, file_size)
        if parsed is None:
            return Response(
                status_code=416,
                headers={"Content-Range": f"bytes */{file_size}", "ETag": etag},
            )
        start, end = parsed
        content_length = end - start + 1
        return StreamingResponse(
            _iter_file_range(audio_path, start, end),
            status_code=status.HTTP_206_PARTIAL_CONTENT,
            media_type=media_type,
            headers={
                **common_headers,
                "Content-Range": f"bytes {start}-{end}/{file_size}",
                "Content-Length": str(content_length),
            },
        )

    @app.delete("/api/episodes/{episode_id}")
    def delete_episode(
        episode_id: str,
        session: dict[str, Any] = Depends(require_session),
    ) -> dict[str, Any]:
        try:
            deleted = storage.delete_episode_for_user(session["user"]["id"], episode_id)
        except ForbiddenResourceError as exc:
            raise HTTPException(status_code=403, detail=str(exc)) from exc
        if not deleted:
            raise HTTPException(status_code=404, detail="找不到该精听集。")
        return {"deleted": True, "id": episode_id}

    # ------------------------------------------------------------------
    # Static Fallback Web App
    # ------------------------------------------------------------------

    static_dir = Path(__file__).resolve().parent.parent / "static"
    if static_dir.is_dir():
        app.mount("/static", StaticFiles(directory=str(static_dir)), name="static")

        @app.get("/", include_in_schema=False)
        def serve_index() -> FileResponse:
            return FileResponse(static_dir / "index.html", media_type="text/html; charset=utf-8")

    return app


_RANGE_RE = re.compile(r"^bytes=(\d*)-(\d*)$", re.IGNORECASE)


def _parse_byte_range(header: str, file_size: int) -> tuple[int, int] | None:
    if file_size <= 0:
        return None
    match = _RANGE_RE.match(header.strip())
    if not match:
        return None
    start_s, end_s = match.group(1), match.group(2)
    if not start_s and not end_s:
        return None
    if start_s == "":
        suffix = int(end_s)
        if suffix <= 0:
            return None
        start = max(0, file_size - suffix)
        end = file_size - 1
    else:
        start = int(start_s)
        end = int(end_s) if end_s else file_size - 1
    if start >= file_size or start > end:
        return None
    end = min(end, file_size - 1)
    return start, end


def _iter_file_range(path: Path, start: int, end: int, chunk_size: int = 64 * 1024) -> Iterator[bytes]:
    remaining = end - start + 1
    with path.open("rb") as handle:
        handle.seek(start)
        while remaining > 0:
            chunk = handle.read(min(chunk_size, remaining))
            if not chunk:
                break
            remaining -= len(chunk)
            yield chunk


def load_dotenv_file(env_path: Path) -> None:
    if not env_path.is_file():
        return
    for raw_line in env_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        key = key.strip()
        value = value.strip().strip('"').strip("'")
        if key and key not in os.environ:
            os.environ[key] = value
