import asyncio
import io
import json
import mimetypes
import os
import re
import uuid
from collections import OrderedDict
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
from core.rate_limit import rate_limit
from database import get_db
from music.dependencies import get_music_service
from music.models import UserSyncState
from music.schemas import TrackBase, PlaylistResponse, PlaylistCreate
from music.service import MusicService
from redis_client import redis_client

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


_COVER_EXTS = (".jpg", ".jpeg", ".png", ".webp")
_COVER_PRIORITY_WORDS = ("cover", "folder", "front", "album", "art", "jacket", "sleeve")
_COVER_THUMB_CACHE: OrderedDict[str, tuple[bytes, str]] = OrderedDict()
_COVER_THUMB_CACHE_MAX = 160


def _snap_cover_width(w: int | None) -> int | None:
    if w is None:
        return None
    if w <= 180:
        return 160
    if w <= 420:
        return 360
    return 800


def _resize_cover_sync(raw: bytes, max_dim: int, fallback_ct: str) -> tuple[bytes, str]:
    try:
        from PIL import Image
    except ImportError:
        return raw, fallback_ct
    try:
        with Image.open(io.BytesIO(raw)) as img:
            if max(img.size) <= max_dim:
                return raw, fallback_ct
            img.thumbnail((max_dim, max_dim), Image.Resampling.LANCZOS)
            out = io.BytesIO()
            has_alpha = img.mode in ("RGBA", "LA") or (
                img.mode == "P" and "transparency" in img.info
            )
            if has_alpha:
                img.save(out, format="WEBP", quality=82, method=4)
                return out.getvalue(), "image/webp"
            if img.mode != "RGB":
                img = img.convert("RGB")
            q = 78 if max_dim <= 160 else (84 if max_dim <= 360 else 88)
            img.save(out, format="JPEG", quality=q, optimize=True)
            return out.getvalue(), "image/jpeg"
    except Exception:
        return raw, fallback_ct


def _pick_best_cover_url(identifier: str, files: list[dict]) -> str | None:
    """Selects the highest-quality real uploaded cover art from IA metadata.

    Skips auto-generated waveform/spectrogram derivatives and tiny `__ia_thumb.jpg`
    tiles so clients render crisp original artwork (or clean colored placeholders
    instead of pixelated black-and-white waveform blobs).
    """
    candidates: list[tuple[int, int, str]] = []
    for f in files:
        if not isinstance(f, dict):
            continue
        name = str(f.get("name") or "")
        if not name:
            continue
        lower = name.lower()
        if not lower.endswith(_COVER_EXTS):
            continue
        base = lower.rsplit("/", 1)[-1]
        if base in ("__ia_thumb.jpg", "__ia_thumb.png"):
            continue
        if "_spectrogram" in base or "_waveform" in base or base.startswith("thumb_"):
            continue
        source = str(f.get("source") or "").lower()
        fmt = str(f.get("format") or "").lower()
        if source != "original":
            continue
        if fmt in ("item tile", "spectrogram", "thumbnail"):
            continue
        try:
            size = int(f.get("size") or 0)
        except (TypeError, ValueError):
            size = 0
        # Ignore tiny corrupt/spacer images
        if 0 < size < 4096:
            continue
        # Rank named cover files first, then larger originals (cap preference at ~3MB)
        priority = 1 if any(w in base for w in _COVER_PRIORITY_WORDS) else 0
        if fmt == "item image":
            priority = max(priority, 2)
        if lower.endswith((".jpg", ".jpeg", ".webp")):
            priority += 1  # slight preference for photographic JPEGs/WebPs
        candidates.append((priority, min(size, 3_000_000), name))

    if not candidates:
        return None
    candidates.sort(key=lambda item: (item[0], item[1]), reverse=True)
    best_name = candidates[0][2]
    encoded_path = "/".join(quote(part, safe="") for part in best_name.split("/"))
    safe_id = quote(identifier, safe="")
    return f"{settings.INTERNET_ARCHIVE_BASE_URL.rstrip('/')}/download/{safe_id}/{encoded_path}"


@router.get(
    "/cover/{identifier}",
    dependencies=[Depends(rate_limit("music_cover", 240, 60))],
)
async def proxy_cover(
        identifier: Annotated[str, Path(min_length=1)],
        w: Annotated[int | None, Query(ge=64, le=1200)] = None,
):
    safe_id = quote(identifier, safe="")
    base_url = settings.INTERNET_ARCHIVE_BASE_URL.rstrip("/")
    bucket = _snap_cover_width(w)
    thumb_key = f"{identifier}:{bucket}" if bucket is not None else None
    if thumb_key and thumb_key in _COVER_THUMB_CACHE:
        cached_bytes, cached_ct = _COVER_THUMB_CACHE.pop(thumb_key)
        _COVER_THUMB_CACHE[thumb_key] = (cached_bytes, cached_ct)
        return Response(
            content=cached_bytes,
            media_type=cached_ct,
            headers={
                "Cache-Control": "public, max-age=86400",
                "Access-Control-Allow-Origin": "*",
            },
        )

    cache_key = f"ia_cover_v2:{identifier}"
    resolved_url: str | None = None
    cached_hit = False

    try:
        cached = await redis_client.get(cache_key)
        if cached is not None:
            cached_hit = True
            resolved_url = None if cached == "NONE" else cached
    except Exception:
        pass

    timeout = aiohttp.ClientTimeout(total=12)
    try:
        async with aiohttp.ClientSession(timeout=timeout) as session:
            if not cached_hit:
                meta_url = f"{base_url}/metadata/{safe_id}/files"
                async with session.get(meta_url, allow_redirects=True) as meta_resp:
                    if meta_resp.status == 200:
                        payload = await meta_resp.json(content_type=None)
                        files = payload.get("result") if isinstance(payload, dict) else []
                        if isinstance(files, list):
                            resolved_url = _pick_best_cover_url(identifier, files)
                try:
                    await redis_client.set(
                        cache_key,
                        resolved_url if resolved_url else "NONE",
                        ex=86400,
                    )
                except Exception:
                    pass

            if not resolved_url:
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail="No original album cover available",
                )

            async with session.get(resolved_url, allow_redirects=True) as resp:
                if resp.status != 200:
                    raise HTTPException(
                        status_code=status.HTTP_404_NOT_FOUND,
                        detail="Cover not found",
                    )
                data = await resp.read()
                content_type = resp.headers.get("Content-Type", "image/jpeg")
                if bucket is not None:
                    data, content_type = await asyncio.to_thread(
                        _resize_cover_sync, data, bucket, content_type
                    )
                    if thumb_key:
                        _COVER_THUMB_CACHE[thumb_key] = (data, content_type)
                        while len(_COVER_THUMB_CACHE) > _COVER_THUMB_CACHE_MAX:
                            _COVER_THUMB_CACHE.popitem(last=False)
                return Response(
                    content=data,
                    media_type=content_type,
                    headers={
                        "Cache-Control": "public, max-age=86400",
                        "Access-Control-Allow-Origin": "*",
                    },
                )
    except HTTPException:
        raise
    except aiohttp.ClientError:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Failed to fetch cover",
        )


@router.get(
    "/search",
    dependencies=[Depends(rate_limit("music_search", 60, 60))],
)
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
