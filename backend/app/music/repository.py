from abc import ABC, abstractmethod
import base64
import re
from typing import Optional
from urllib.parse import quote

import aiohttp

from core.exceptions import UpstreamServiceError

_LUCENE_SPECIAL_RE = re.compile(r'([+\-&|!(){}\[\]^"~*?:\\/])')
_TRACK_NUM_RE = re.compile(r'^\s*(\d+)')
_IA_TRACK_PREFIX = "ia_"


def encode_track_id(identifier: str, filename: str) -> str:
    raw = f"{identifier}\n{filename}".encode("utf-8")
    token = base64.urlsafe_b64encode(raw).decode("ascii").rstrip("=")
    return f"{_IA_TRACK_PREFIX}{token}"


def decode_track_id(track_id: str) -> tuple[str, Optional[str]]:
    if track_id.startswith(_IA_TRACK_PREFIX):
        token = track_id[len(_IA_TRACK_PREFIX):]
        padding = "=" * (-len(token) % 4)
        try:
            decoded = base64.urlsafe_b64decode(token + padding).decode("utf-8")
            if "\n" in decoded:
                identifier, filename = decoded.split("\n", 1)
                if identifier and filename:
                    return identifier, filename
        except Exception:
            pass
    return track_id, None


def _parse_duration(value) -> int:
    if value is None or value == "":
        return 0
    if isinstance(value, (int, float)):
        return max(0, int(round(value)))
    text = str(value).strip()
    if ":" in text:
        parts = text.split(":")
        try:
            nums = [float(p) for p in parts]
            if len(nums) == 2:
                return max(0, int(round(nums[0] * 60 + nums[1])))
            if len(nums) == 3:
                return max(0, int(round(nums[0] * 3600 + nums[1] * 60 + nums[2])))
        except ValueError:
            return 0
    try:
        return max(0, int(round(float(text))))
    except ValueError:
        return 0


def _first_str(value, default: str = "") -> str:
    if isinstance(value, list):
        return str(value[0]) if value else default
    if value is None:
        return default
    return str(value)


def _track_sort_key(file_info: dict) -> tuple[int, str]:
    raw_track = str(file_info.get("track", ""))
    match = _TRACK_NUM_RE.match(raw_track)
    num = int(match.group(1)) if match else 999999
    return (num, str(file_info.get("name", "")).lower())


def _escape_lucene(term: str) -> str:
    return _LUCENE_SPECIAL_RE.sub(r"\\\1", term)


def _build_lucene_query(query: str, music_only: bool = True) -> str:
    terms = [t for t in query.strip().split() if t]
    if not terms:
        search_expr = "*"
    else:
        escaped_terms = " AND ".join(_escape_lucene(t) for t in terms)
        search_expr = f"({escaped_terms})"

    clauses = [
        "mediatype:audio",
        'format:"VBR MP3"',
        search_expr,
    ]
    if music_only:
        clauses.append(
            "-collection:(librivoxaudio OR audio_bookspoetry OR podcasts OR radioprograms OR audio_religion OR spiritualityandreligion)"
        )
        clauses.append('-subject:(sermon OR sermons OR church OR "sunday service")')
    return " AND ".join(clauses)


def _pick_mp3_files(files: list[dict]) -> list[dict]:
    selected: dict[str, dict] = {}
    for f in files:
        name = str(f.get("name", ""))
        if not name.lower().endswith(".mp3"):
            continue
        fmt = str(f.get("format", "")).lower()
        key = name.lower()
        existing = selected.get(key)
        if existing is None or "vbr mp3" in fmt:
            selected[key] = f
    return sorted(selected.values(), key=_track_sort_key)


class MusicRepository(ABC):
    @abstractmethod
    async def search_tracks(
            self,
            query: str,
            offset: int = 0,
            limit: int = 20,
            music_only: bool = True,
            sort: str = "downloads desc",
    ) -> list[dict]:
        pass

    @abstractmethod
    async def get_item_tracks(self, identifier: str) -> list[dict]:
        pass

    @abstractmethod
    async def stream_track(self, track_id: str) -> dict:
        pass

    @abstractmethod
    async def close(self):
        pass


_ALLOWED_SORTS = {"downloads desc", "date desc", ""}


class InternetArchiveRepository(MusicRepository):
    def __init__(self, base_url: str = "https://archive.org"):
        self.base_url = base_url.rstrip("/")
        self._session: Optional[aiohttp.ClientSession] = None

    async def _ensure_session(self):
        if self._session is None or self._session.closed:
            timeout = aiohttp.ClientTimeout(total=15)
            headers = {"User-Agent": "OasisMusicApp/1.0 (https://github.com/sabure-dev/oasis)"}
            self._session = aiohttp.ClientSession(timeout=timeout, headers=headers)

    def _cover_url(self, identifier: str) -> str:
        return f"{self.base_url}/services/img/{quote(identifier, safe='')}"

    def _download_url(self, identifier: str, filename: str) -> str:
        safe_id = quote(identifier, safe="")
        safe_name = quote(filename, safe="/")
        return f"{self.base_url}/download/{safe_id}/{safe_name}"

    async def _fetch_metadata(self, identifier: str) -> dict:
        await self._ensure_session()
        url = f"{self.base_url}/metadata/{quote(identifier, safe='')}"
        try:
            async with self._session.get(url) as response:
                if response.status != 200:
                    text = await response.text()
                    raise UpstreamServiceError(
                        f"Internet Archive metadata failed ({response.status}): {text[:200]}"
                    )
                return await response.json()
        except aiohttp.ClientError as e:
            raise UpstreamServiceError(f"Internet Archive connection failed: {e}")

    async def search_tracks(
            self,
            query: str,
            offset: int = 0,
            limit: int = 20,
            music_only: bool = True,
            sort: str = "downloads desc",
    ) -> list[dict]:
        await self._ensure_session()
        safe_limit = max(1, min(limit, 50))
        page = (offset // safe_limit) + 1
        lucene_q = _build_lucene_query(query, music_only=music_only)
        safe_sort = sort if sort in _ALLOWED_SORTS else "downloads desc"

        url = f"{self.base_url}/advancedsearch.php"
        params = [
            ("q", lucene_q),
            ("fl[]", "identifier"),
            ("fl[]", "title"),
            ("fl[]", "creator"),
            ("fl[]", "year"),
            ("fl[]", "subject"),
            ("fl[]", "downloads"),
            ("fl[]", "collection"),
            ("rows", str(safe_limit)),
            ("page", str(page)),
            ("output", "json"),
        ]
        if safe_sort:
            params.append(("sort[]", safe_sort))

        try:
            async with self._session.get(url, params=params) as response:
                if response.status != 200:
                    text = await response.text()
                    raise UpstreamServiceError(
                        f"Internet Archive search failed ({response.status}): {text[:200]}"
                    )
                data = await response.json()
        except aiohttp.ClientError as e:
            raise UpstreamServiceError(f"Internet Archive search error: {e}")

        docs = data.get("response", {}).get("docs", [])
        results = []
        for doc in docs:
            identifier = _first_str(doc.get("identifier")).strip()
            if not identifier:
                continue
            subject = doc.get("subject", "")
            genre = ", ".join(subject[:3]) if isinstance(subject, list) else _first_str(subject)
            collections = doc.get("collection", [])
            if isinstance(collections, str):
                collections = [collections]

            results.append({
                "id": identifier,
                "identifier": identifier,
                "title": _first_str(doc.get("title"), "Untitled"),
                "artist": _first_str(doc.get("creator"), "Unknown"),
                "album": _first_str(doc.get("title"), "Unknown"),
                "album_cover": self._cover_url(identifier),
                "release_date": _first_str(doc.get("year"), ""),
                "genre": genre,
                "duration": 0,
                "downloads": int(doc.get("downloads") or 0),
                "collections": collections,
                "source": "internet_archive",
            })
        return results

    async def get_item_tracks(self, identifier: str) -> list[dict]:
        data = await self._fetch_metadata(identifier)
        meta = data.get("metadata", {}) or {}
        files = _pick_mp3_files(data.get("files", []) or [])

        item_title = _first_str(meta.get("title"), identifier)
        item_artist = _first_str(meta.get("creator"), "Unknown")
        item_date = _first_str(meta.get("year") or meta.get("date"), "")
        cover = self._cover_url(identifier)

        tracks = []
        for f in files:
            filename = str(f.get("name", ""))
            clean_title = _first_str(f.get("title")) or filename.rsplit("/", 1)[-1].rsplit(".", 1)[0]
            tracks.append({
                "id": encode_track_id(identifier, filename),
                "identifier": identifier,
                "filename": filename,
                "title": clean_title,
                "artist": _first_str(f.get("artist"), item_artist),
                "album": _first_str(f.get("album"), item_title),
                "album_cover": cover,
                "release_date": item_date,
                "genre": _first_str(f.get("genre"), ""),
                "duration": _parse_duration(f.get("length")),
                "track_number": _first_str(f.get("track"), ""),
                "format": _first_str(f.get("format"), "MP3"),
                "stream_url": self._download_url(identifier, filename),
                "source": "internet_archive",
            })
        return tracks

    async def stream_track(self, track_id: str) -> dict:
        identifier, requested_filename = decode_track_id(track_id)
        data = await self._fetch_metadata(identifier)
        meta = data.get("metadata", {}) or {}
        files = _pick_mp3_files(data.get("files", []) or [])

        if not files:
            raise UpstreamServiceError(f"No playable MP3 files found for item '{identifier}'")

        chosen = None
        if requested_filename:
            chosen = next((f for f in files if f.get("name") == requested_filename), None)
        if chosen is None:
            chosen = files[0]

        filename = str(chosen.get("name", ""))
        item_title = _first_str(meta.get("title"), identifier)
        item_artist = _first_str(meta.get("creator"), "Unknown")
        clean_title = _first_str(chosen.get("title")) or filename.rsplit("/", 1)[-1].rsplit(".", 1)[0]

        return {
            "id": encode_track_id(identifier, filename),
            "identifier": identifier,
            "filename": filename,
            "title": clean_title,
            "artist": _first_str(chosen.get("artist"), item_artist),
            "album": _first_str(chosen.get("album"), item_title),
            "album_cover": self._cover_url(identifier),
            "duration": _parse_duration(chosen.get("length")),
            "format": _first_str(chosen.get("format"), "MP3"),
            "url": self._download_url(identifier, filename),
        }

    async def close(self):
        if self._session and not self._session.closed:
            await self._session.close()
            self._session = None
