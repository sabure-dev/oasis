import json
import mimetypes
import os
import re
import uuid
from datetime import datetime, timezone
from pathlib import Path as FilePath
from typing import Annotated
from urllib.parse import quote

import aiohttp
from fastapi import APIRouter, Depends, File, Form, HTTPException, Query, Path, Response, UploadFile, status
from fastapi.responses import FileResponse
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from config import settings
from core.dependencies import get_current_user_id
from database import get_db
from music.dependencies import get_music_service
from music.models import UserSyncState
from music.schemas import TrackBase, PlaylistResponse, PlaylistCreate
from music.service import MusicService

router = APIRouter(prefix="/music", tags=["Music"])

_UPLOADS_DIR = FilePath(os.getenv("UPLOADS_DIR", "/app/uploads"))
_UPLOADS_INDEX = _UPLOADS_DIR / "index.json"
_ALLOWED_AUDIO_EXTS = {
    ".mp3": "audio/mpeg",
    ".m4a": "audio/mp4",
    ".wav": "audio/wav",
    ".ogg": "audio/ogg",
    ".flac": "audio/flac",
    ".opus": "audio/opus",
    ".aac": "audio/aac",
    ".webm": "audio/webm",
}
_MAX_UPLOAD_BYTES = 50 * 1024 * 1024  # 50 MB per track


def _load_uploads_index() -> list[dict]:
    if not _UPLOADS_INDEX.exists():
        return []
    try:
        data = json.loads(_UPLOADS_INDEX.read_text(encoding="utf-8"))
        return data if isinstance(data, list) else []
    except (OSError, json.JSONDecodeError):
        return []


def _save_uploads_index(items: list[dict]) -> None:
    _UPLOADS_DIR.mkdir(parents=True, exist_ok=True)
    tmp = _UPLOADS_INDEX.with_suffix(".tmp")
    tmp.write_text(json.dumps(items, ensure_ascii=False, indent=2), encoding="utf-8")
    tmp.replace(_UPLOADS_INDEX)


def _clean_title_from_filename(filename: str) -> tuple[str, str]:
    stem = FilePath(filename).stem.strip()
    stem = re.sub(r"[_]+", " ", stem)
    stem = re.sub(r"\s+", " ", stem)
    if " - " in stem:
        parts = stem.split(" - ", 1)
        return parts[1].strip() or stem, parts[0].strip() or "My Uploads"
    return stem or "Untitled Track", "My Uploads"


def _serialize_upload(item: dict) -> dict:
    uid = item["upload_id"]
    return {
        "id": f"upload:{uid}",
        "title": item["title"],
        "artist": item["artist"],
        "album": item.get("album") or "My Uploads",
        "albumCover": "",
        "duration": item.get("duration", 0),
        "filename": item.get("original_filename", ""),
        "streamUrl": f"/api/v1/music/uploads/{uid}/stream",
        "source": "upload",
        "uploadedAt": item.get("uploaded_at", ""),
    }


@router.get("/uploads")
async def list_uploaded_tracks():
    items = _load_uploads_index()
    items.sort(key=lambda x: x.get("uploaded_at", ""), reverse=True)
    return [_serialize_upload(i) for i in items]


@router.post("/uploads", status_code=status.HTTP_201_CREATED)
async def upload_audio_track(
        file: Annotated[UploadFile, File(...)],
        title: Annotated[str | None, Form()] = None,
        artist: Annotated[str | None, Form()] = None,
        duration: Annotated[int, Form()] = 0,
):
    original_name = FilePath(file.filename or "track.mp3").name
    ext = FilePath(original_name).suffix.lower()
    if ext not in _ALLOWED_AUDIO_EXTS:
        allowed = ", ".join(sorted(_ALLOWED_AUDIO_EXTS.keys()))
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Unsupported audio format ({ext}). Allowed: {allowed}",
        )

    _UPLOADS_DIR.mkdir(parents=True, exist_ok=True)
    uid = uuid.uuid4().hex
    stored_name = f"{uid}{ext}"
    dest = _UPLOADS_DIR / stored_name

    total_bytes = 0
    try:
        with dest.open("wb") as out:
            while True:
                chunk = await file.read(1024 * 1024)
                if not chunk:
                    break
                total_bytes += len(chunk)
                if total_bytes > _MAX_UPLOAD_BYTES:
                    out.close()
                    dest.unlink(missing_ok=True)
                    raise HTTPException(
                        status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
                        detail="File exceeds 50 MB limit",
                    )
                out.write(chunk)
    finally:
        await file.close()

    if total_bytes == 0:
        dest.unlink(missing_ok=True)
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Uploaded file is empty",
        )

    inferred_title, inferred_artist = _clean_title_from_filename(original_name)
    entry = {
        "upload_id": uid,
        "stored_filename": stored_name,
        "original_filename": original_name,
        "title": (title or "").strip() or inferred_title,
        "artist": (artist or "").strip() or inferred_artist,
        "duration": max(0, int(duration or 0)),
        "size_bytes": total_bytes,
        "uploaded_at": datetime.now(timezone.utc).isoformat(),
    }

    items = _load_uploads_index()
    items.append(entry)
    _save_uploads_index(items)
    return _serialize_upload(entry)


@router.get("/uploads/{upload_id}/stream")
async def stream_uploaded_track(
        upload_id: Annotated[str, Path(pattern=r"^[a-f0-9]{32}$")],
):
    items = _load_uploads_index()
    entry = next((i for i in items if i.get("upload_id") == upload_id), None)
    if entry is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Track not found")
    file_path = _UPLOADS_DIR / entry["stored_filename"]
    if not file_path.exists():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Audio file missing")
    ext = file_path.suffix.lower()
    media_type = _ALLOWED_AUDIO_EXTS.get(ext) or mimetypes.guess_type(str(file_path))[0] or "audio/mpeg"
    return FileResponse(
        path=file_path,
        media_type=media_type,
        headers={
            "Access-Control-Allow-Origin": "*",
            "Cache-Control": "public, max-age=86400",
        },
    )


@router.patch("/uploads/{upload_id}")
async def update_uploaded_track(
        upload_id: Annotated[str, Path(pattern=r"^[a-f0-9]{32}$")],
        payload: dict,
):
    items = _load_uploads_index()
    entry = next((i for i in items if i.get("upload_id") == upload_id), None)
    if entry is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Track not found")
    title = payload.get("title")
    artist = payload.get("artist")
    album = payload.get("album")
    if isinstance(title, str) and title.strip():
        entry["title"] = title.strip()[:160]
    if isinstance(artist, str) and artist.strip():
        entry["artist"] = artist.strip()[:120]
    if isinstance(album, str):
        entry["album"] = album.strip()[:160]
    _save_uploads_index(items)
    return _serialize_upload(entry)


@router.delete("/uploads/{upload_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_uploaded_track(
        upload_id: Annotated[str, Path(pattern=r"^[a-f0-9]{32}$")],
):
    items = _load_uploads_index()
    entry = next((i for i in items if i.get("upload_id") == upload_id), None)
    if entry is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Track not found")
    file_path = _UPLOADS_DIR / entry["stored_filename"]
    file_path.unlink(missing_ok=True)
    remaining = [i for i in items if i.get("upload_id") != upload_id]
    _save_uploads_index(remaining)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/cover/{identifier}")
async def proxy_cover(
        identifier: Annotated[str, Path(min_length=1)],
):
    safe_id = quote(identifier, safe="")
    url = f"{settings.INTERNET_ARCHIVE_BASE_URL.rstrip('/')}/services/img/{safe_id}"
    timeout = aiohttp.ClientTimeout(total=10)
    try:
        async with aiohttp.ClientSession(timeout=timeout) as session:
            async with session.get(url, allow_redirects=True) as resp:
                if resp.status != 200:
                    raise HTTPException(
                        status_code=status.HTTP_404_NOT_FOUND,
                        detail="Cover not found",
                    )
                data = await resp.read()
                content_type = resp.headers.get("Content-Type", "image/jpeg")
                return Response(
                    content=data,
                    media_type=content_type,
                    headers={
                        "Cache-Control": "public, max-age=86400",
                        "Access-Control-Allow-Origin": "*",
                    },
                )
    except aiohttp.ClientError:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Failed to fetch cover",
        )


@router.get("/search")
async def search_tracks(
        query: Annotated[str, Query(min_length=1)],
        offset: Annotated[int, Query(ge=0)] = 0,
        limit: Annotated[int, Query(ge=1, le=50)] = 20,
        music_only: Annotated[bool, Query()] = True,
        sort: Annotated[str, Query()] = "downloads desc",
        service: Annotated[MusicService, Depends(get_music_service)] = None,
):
    return await service.search_tracks(
        query=query,
        offset=offset,
        limit=limit,
        music_only=music_only,
        sort=sort,
    )


@router.get("/items/{identifier}/tracks")
async def get_item_tracks(
        identifier: Annotated[str, Path(min_length=1)],
        service: Annotated[MusicService, Depends(get_music_service)] = None,
):
    return await service.get_item_tracks(identifier=identifier)


@router.get("/stream/{track_id:path}")
async def stream_track(
        track_id: Annotated[str, Path(min_length=1)],
        service: Annotated[MusicService, Depends(get_music_service)] = None,
):
    return await service.stream_track(track_id=track_id)


@router.get("/sync-state")
async def get_sync_state(
        user_id: Annotated[int, Depends(get_current_user_id)],
        db: Annotated[AsyncSession, Depends(get_db)],
):
    row = await db.scalar(
        select(UserSyncState).where(UserSyncState.user_id == user_id)
    )
    if row is None or not row.payload:
        return {"payload": {}, "updated_at": None}
    try:
        parsed = json.loads(row.payload)
    except Exception:
        parsed = {}
    return {
        "payload": parsed if isinstance(parsed, dict) else {},
        "updated_at": row.updated_at.isoformat() if row.updated_at else None,
    }


@router.put("/sync-state")
async def put_sync_state(
        body: dict,
        user_id: Annotated[int, Depends(get_current_user_id)],
        db: Annotated[AsyncSession, Depends(get_db)],
):
    raw_payload = body.get("payload", body)
    if not isinstance(raw_payload, dict):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="payload must be a JSON object",
        )
    serialized = json.dumps(raw_payload)
    if len(serialized) > 2 * 1024 * 1024:
        raise HTTPException(
            status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
            detail="Sync payload exceeds 2 MB limit",
        )
    row = await db.scalar(
        select(UserSyncState).where(UserSyncState.user_id == user_id)
    )
    if row is None:
        row = UserSyncState(user_id=user_id, payload=serialized)
        db.add(row)
    else:
        row.payload = serialized
    await db.commit()
    await db.refresh(row)
    return {
        "payload": raw_payload,
        "updated_at": row.updated_at.isoformat() if row.updated_at else None,
    }


@router.get("/playlists", response_model=list[PlaylistResponse])
async def get_playlists(
        service: Annotated[MusicService, Depends(get_music_service)]
):
    return await service.get_playlists()


@router.post("/playlists", response_model=PlaylistResponse, status_code=status.HTTP_201_CREATED)
async def create_playlist(
        data: PlaylistCreate,
        service: Annotated[MusicService, Depends(get_music_service)]
):
    return await service.create_playlist(data.name)


@router.delete("/playlists/{playlist_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_playlist(
        playlist_id: int,
        service: Annotated[MusicService, Depends(get_music_service)]
):
    deleted = await service.delete_playlist(playlist_id)
    if not deleted:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Playlist not found")


@router.post("/playlists/{playlist_id}/tracks", response_model=PlaylistResponse)
async def add_track(
        playlist_id: int,
        track: TrackBase,
        service: Annotated[MusicService, Depends(get_music_service)]
):
    result = await service.add_track_to_playlist(playlist_id, track)
    if result is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Playlist not found")
    return result


@router.delete("/playlists/{playlist_id}/tracks/{track_id:path}", response_model=PlaylistResponse)
async def remove_track(
        playlist_id: int,
        track_id: str,
        service: Annotated[MusicService, Depends(get_music_service)]
):
    result = await service.remove_track_from_playlist(playlist_id, track_id)
    if result is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Playlist not found")
    return result
