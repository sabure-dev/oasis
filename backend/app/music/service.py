from typing import Optional

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from config import settings
from music.models import Playlist, Track
from music.repository import InternetArchiveRepository, MusicRepository
from music.schemas import TrackBase, PlaylistResponse


def serialize_playlist(playlist: Playlist) -> PlaylistResponse:
    tracks = [
        TrackBase(
            id=t.source_id,
            title=t.title,
            artist=t.artist,
            album=t.album,
            album_cover=t.album_cover,
            duration=t.duration,
        )
        for t in (playlist.tracks or [])
    ]
    return PlaylistResponse(
        id=playlist.id,
        name=playlist.name,
        cover_image=playlist.cover_image,
        tracks=tracks,
    )


class MusicService:
    def __init__(self, user_id: int, db: AsyncSession):
        self.user_id = user_id
        self.db = db
        self.repository: Optional[MusicRepository] = None

    def _get_repository(self) -> MusicRepository:
        if self.repository is None:
            self.repository = InternetArchiveRepository(
                base_url=settings.INTERNET_ARCHIVE_BASE_URL,
            )
        return self.repository

    async def search_tracks(
            self,
            query: str,
            offset: int = 0,
            limit: int = 20,
            music_only: bool = True,
            sort: str = "downloads desc",
    ) -> list[dict]:
        repo = self._get_repository()
        return await repo.search_tracks(
            query=query,
            offset=offset,
            limit=limit,
            music_only=music_only,
            sort=sort,
        )

    async def get_item_tracks(self, identifier: str) -> list[dict]:
        repo = self._get_repository()
        return await repo.get_item_tracks(identifier)

    async def stream_track(self, track_id: str) -> dict:
        repo = self._get_repository()
        return await repo.stream_track(track_id)

    async def close(self):
        if self.repository:
            await self.repository.close()

    async def get_playlists(self) -> list[PlaylistResponse]:
        result = await self.db.execute(
            select(Playlist).where(Playlist.user_id == self.user_id)
        )
        return [serialize_playlist(p) for p in result.scalars().all()]

    async def create_playlist(self, name: str) -> PlaylistResponse:
        query = select(Playlist).where(
            Playlist.user_id == self.user_id,
            Playlist.name == name,
        )
        result = await self.db.execute(query)
        existing_playlist = result.scalars().first()

        if existing_playlist:
            return serialize_playlist(existing_playlist)

        new_playlist = Playlist(name=name, user_id=self.user_id)
        self.db.add(new_playlist)
        await self.db.commit()
        await self.db.refresh(new_playlist)
        return serialize_playlist(new_playlist)

    async def delete_playlist(self, playlist_id: int) -> bool:
        playlist = await self.db.get(Playlist, playlist_id)
        if not playlist or playlist.user_id != self.user_id:
            return False
        await self.db.delete(playlist)
        await self.db.commit()
        return True

    async def add_track_to_playlist(self, playlist_id: int, track_data: TrackBase) -> Optional[PlaylistResponse]:
        playlist = await self.db.get(Playlist, playlist_id)
        if not playlist or playlist.user_id != self.user_id:
            return None

        source_id = str(track_data.id)
        result = await self.db.execute(select(Track).where(Track.source_id == source_id))
        track = result.scalar_one_or_none()

        if not track:
            track = Track(
                source_id=source_id,
                title=track_data.title,
                artist=track_data.artist,
                album=track_data.album,
                album_cover=track_data.album_cover,
                duration=track_data.duration,
            )
            self.db.add(track)
            await self.db.commit()
            await self.db.refresh(track)

        if track not in playlist.tracks:
            playlist.tracks.append(track)
            await self.db.commit()
            await self.db.refresh(playlist)

        return serialize_playlist(playlist)

    async def remove_track_from_playlist(self, playlist_id: int, track_source_id: str) -> Optional[PlaylistResponse]:
        playlist = await self.db.get(Playlist, playlist_id)
        if not playlist or playlist.user_id != self.user_id:
            return None

        track_to_remove = next((t for t in playlist.tracks if t.source_id == str(track_source_id)), None)
        if track_to_remove:
            playlist.tracks.remove(track_to_remove)
            await self.db.commit()
            await self.db.refresh(playlist)

        return serialize_playlist(playlist)
