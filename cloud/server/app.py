from __future__ import annotations

import json
import os
import re
from collections.abc import Iterator
from pathlib import Path
from typing import Any

from fastapi import Depends, FastAPI, File, Form, HTTPException, Request, Response, UploadFile, status
from fastapi.responses import FileResponse, JSONResponse, StreamingResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel

from server.auth import (
    DEFAULT_SESSION_TTL_SECONDS,
    SESSION_COOKIE_NAME,
    LoginRateLimiter,
    create_session_cookie,
    verify_bearer_token,
    verify_session_cookie,
    verify_token_value,
)
from server.config import CloudSettings
from server.storage import CloudStorage, StorageValidationError


class LoginRequest(BaseModel):
    token: str


def _client_ip(request: Request) -> str:
    forwarded = request.headers.get("x-forwarded-for", "").strip()
    if forwarded:
        return forwarded.split(",")[0].strip()
    if request.client and request.client.host:
        return request.client.host
    return "unknown"


def create_app(settings: CloudSettings | None = None) -> FastAPI:
    cfg = settings or CloudSettings.from_env()
    storage = CloudStorage(
        data_dir=cfg.data_dir,
        max_backups=cfg.max_backups,
        max_backup_bytes=cfg.max_backup_bytes,
        max_episode_bytes=cfg.max_episode_bytes,
    )
    limiter = LoginRateLimiter(max_failures=10, window_seconds=300)

    app = FastAPI(
        title="English-learn Personal Cloud",
        version="1.0.0",
        docs_url=None,
        redoc_url=None,
        openapi_url=None,
    )
    app.state.settings = cfg
    app.state.storage = storage
    app.state.limiter = limiter

    def require_auth(request: Request) -> None:
        if not cfg.token:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail="服务端未配置访问密钥（ENGLISH_LEARN_CLOUD_TOKEN）。",
            )
        auth_header = request.headers.get("authorization")
        if verify_bearer_token(auth_header, cfg.token):
            return
        cookie = request.cookies.get(SESSION_COOKIE_NAME)
        if verify_session_cookie(cookie, cfg.token):
            return
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="未授权，请先验证个人访问密钥。",
        )

    # ------------------------------------------------------------------
    # Health & Authentication
    # ------------------------------------------------------------------

    @app.get("/api/health")
    def health() -> dict[str, Any]:
        return {"status": "ok", "configured": bool(cfg.token)}

    @app.post("/api/auth/login")
    def login(payload: LoginRequest, request: Request, response: Response) -> dict[str, Any]:
        if not cfg.token:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail="服务端未配置访问密钥。",
            )
        ip = _client_ip(request)
        if limiter.is_blocked(ip):
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="尝试次数过多，请 5 分钟后再试。",
            )
        if not verify_token_value(payload.token, cfg.token):
            limiter.record_failure(ip)
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="访问密钥错误。",
            )
        limiter.reset(ip)
        cookie_val = create_session_cookie(cfg.token, ttl_seconds=DEFAULT_SESSION_TTL_SECONDS)
        is_https = (
            request.url.scheme == "https"
            or request.headers.get("x-forwarded-proto", "").lower() == "https"
        )
        response.set_cookie(
            key=SESSION_COOKIE_NAME,
            value=cookie_val,
            max_age=DEFAULT_SESSION_TTL_SECONDS,
            httponly=True,
            samesite="lax",
            secure=is_https,
            path="/",
        )
        return {"authenticated": True}

    @app.post("/api/auth/logout")
    def logout(response: Response) -> dict[str, Any]:
        response.delete_cookie(key=SESSION_COOKIE_NAME, path="/")
        return {"authenticated": False}

    @app.get("/api/auth/me", dependencies=[Depends(require_auth)])
    def auth_me() -> dict[str, Any]:
        return {"authenticated": True}

    # ------------------------------------------------------------------
    # Status & Full Backup Sync
    # ------------------------------------------------------------------

    @app.get("/api/status", dependencies=[Depends(require_auth)])
    def get_status() -> dict[str, Any]:
        episodes = storage.list_episodes()
        return {
            "status": "ok",
            "backup": storage.get_latest_backup_meta(),
            "episodeCount": len(episodes),
            "storageUsageBytes": storage.storage_usage_bytes(),
        }

    @app.post("/api/backup", dependencies=[Depends(require_auth)])
    async def upload_backup(request: Request) -> JSONResponse:
        content_length = request.headers.get("content-length")
        if content_length and content_length.isdigit():
            if int(content_length) > cfg.max_backup_bytes + (2 * 1024 * 1024):
                raise HTTPException(
                    status_code=413,
                    detail="备份文件超过大小限制。",
                )

        content_type = request.headers.get("content-type", "").lower()
        if "multipart/form-data" in content_type:
            form = await request.form()
            uploaded = form.get("file")
            if uploaded is None or not hasattr(uploaded, "read"):
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="缺少 file 上传字段。",
                )
            raw_bytes = await uploaded.read()
        else:
            raw_bytes = await request.body()

        if len(raw_bytes) > cfg.max_backup_bytes:
            raise HTTPException(
                status_code=413,
                detail="备份文件超过大小限制。",
            )

        try:
            meta = storage.save_backup(raw_bytes)
        except StorageValidationError as exc:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=str(exc),
            ) from exc
        return JSONResponse(status_code=status.HTTP_200_OK, content=meta)

    @app.get("/api/backup/latest", dependencies=[Depends(require_auth)])
    def download_latest_backup() -> FileResponse:
        zip_path = storage.get_latest_backup_path()
        meta = storage.get_latest_backup_meta()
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
    # Review Data APIs
    # ------------------------------------------------------------------

    @app.get("/api/review/overview", dependencies=[Depends(require_auth)])
    def review_overview() -> dict[str, Any]:
        return storage.read_overview()

    @app.get("/api/review/vocabulary", dependencies=[Depends(require_auth)])
    def review_vocabulary(q: str = "", source_type: str = "all") -> dict[str, Any]:
        return storage.read_vocabulary(query=q, source_type=source_type)

    @app.get("/api/review/wrong-book", dependencies=[Depends(require_auth)])
    def review_wrong_book(status: str = "active", exam_type: str = "all") -> dict[str, Any]:
        return storage.read_wrong_book(status=status, exam_type=exam_type)

    # ------------------------------------------------------------------
    # Listening Episodes & HTTP Range Audio Streaming
    # ------------------------------------------------------------------

    @app.get("/api/episodes", dependencies=[Depends(require_auth)])
    def list_episodes() -> dict[str, Any]:
        return {"episodes": storage.list_episodes()}

    @app.post("/api/episodes/{episode_id}", dependencies=[Depends(require_auth)])
    async def push_episode(
        episode_id: str,
        meta: str = Form(...),
        sentences: str = Form(...),
        audio: UploadFile = File(...),
    ) -> JSONResponse:
        try:
            meta_obj = json.loads(meta)
            sentences_obj = json.loads(sentences)
        except json.JSONDecodeError as exc:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="meta 或 sentences 不是有效的 JSON。",
            ) from exc
        if not isinstance(meta_obj, dict) or not isinstance(sentences_obj, list):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="meta 必须是对象且 sentences 必须是数组。",
            )

        audio_bytes = await audio.read()
        if len(audio_bytes) > cfg.max_episode_bytes:
            raise HTTPException(
                status_code=413,
                detail="音频文件超过大小限制。",
            )

        try:
            saved = storage.save_episode(
                episode_id=episode_id,
                meta=meta_obj,
                sentences=sentences_obj,
                audio_filename=audio.filename or "audio.m4a",
                audio_bytes=audio_bytes,
            )
        except StorageValidationError as exc:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=str(exc),
            ) from exc
        return JSONResponse(status_code=status.HTTP_200_OK, content=saved)

    @app.get("/api/episodes/{episode_id}", dependencies=[Depends(require_auth)])
    def get_episode(episode_id: str) -> dict[str, Any]:
        detail = storage.get_episode(episode_id)
        if detail is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="找不到该精听集。",
            )
        return detail

    @app.get("/api/episodes/{episode_id}/audio", dependencies=[Depends(require_auth)])
    def stream_episode_audio(episode_id: str, request: Request) -> Response:
        audio_info = storage.get_episode_audio_path(episode_id)
        if audio_info is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="找不到该精听集的音频文件。",
            )
        audio_path, media_type = audio_info
        file_size = audio_path.stat().st_size
        range_header = request.headers.get("range")
        if not range_header:
            return StreamingResponse(
                _iter_file_range(audio_path, 0, file_size - 1),
                status_code=status.HTTP_200_OK,
                media_type=media_type,
                headers={
                    "Accept-Ranges": "bytes",
                    "Content-Length": str(file_size),
                    "Cache-Control": "private, max-age=3600",
                },
            )

        parsed = _parse_byte_range(range_header, file_size)
        if parsed is None:
            return Response(
                status_code=416,
                headers={"Content-Range": f"bytes */{file_size}"},
            )
        start, end = parsed
        content_length = end - start + 1
        return StreamingResponse(
            _iter_file_range(audio_path, start, end),
            status_code=status.HTTP_206_PARTIAL_CONTENT,
            media_type=media_type,
            headers={
                "Accept-Ranges": "bytes",
                "Content-Range": f"bytes {start}-{end}/{file_size}",
                "Content-Length": str(content_length),
                "Cache-Control": "private, max-age=3600",
            },
        )

    @app.delete("/api/episodes/{episode_id}", dependencies=[Depends(require_auth)])
    def delete_episode(episode_id: str) -> dict[str, Any]:
        if not storage.delete_episode(episode_id):
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="找不到该精听集。",
            )
        return {"deleted": True, "id": episode_id}

    # ------------------------------------------------------------------
    # Static Mobile Review Web App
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
