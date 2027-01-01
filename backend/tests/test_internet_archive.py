import asyncio
import sys
import types
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "app"))

# Stub aiohttp if not installed in the test interpreter
if "aiohttp" not in sys.modules:
    aiohttp_stub = types.ModuleType("aiohttp")
    aiohttp_stub.ClientSession = object
    aiohttp_stub.ClientError = Exception
    aiohttp_stub.ClientTimeout = lambda **kw: None
    sys.modules["aiohttp"] = aiohttp_stub

from music.repository import (  # noqa: E402
    InternetArchiveRepository,
    _build_lucene_query,
    _parse_duration,
    _pick_mp3_files,
    decode_track_id,
    encode_track_id,
)


class _FakeResponse:
    def __init__(self, status: int, payload: dict):
        self.status = status
        self._payload = payload

    async def json(self):
        return self._payload

    async def text(self):
        return str(self._payload)

    async def __aenter__(self):
        return self

    async def __aexit__(self, exc_type, exc, tb):
        return False


class _FakeSession:
    def __init__(self, handler):
        self._handler = handler
        self.closed = False

    def get(self, url, params=None):
        return self._handler(url, params)

    async def close(self):
        self.closed = True


class TestInternetArchiveHelpers(unittest.TestCase):
    def test_encode_decode_track_id_roundtrip(self):
        identifier = "gd73-03-24.sbd"
        filename = "disc1/01 - Promised Land (live).mp3"
        encoded = encode_track_id(identifier, filename)
        self.assertTrue(encoded.startswith("ia_"))
        self.assertEqual(decode_track_id(encoded), (identifier, filename))

    def test_decode_plain_identifier(self):
        self.assertEqual(decode_track_id("some_archive_item"), ("some_archive_item", None))

    def test_parse_duration_formats(self):
        self.assertEqual(_parse_duration("426.13"), 426)
        self.assertEqual(_parse_duration(120), 120)
        self.assertEqual(_parse_duration("03:45"), 225)
        self.assertEqual(_parse_duration("1:02:03"), 3723)
        self.assertEqual(_parse_duration(None), 0)
        self.assertEqual(_parse_duration("invalid"), 0)

    def test_build_lucene_query_escaping_and_filter(self):
        q = _build_lucene_query("twenty one pilots", music_only=True)
        self.assertIn("mediatype:audio", q)
        self.assertIn('format:"VBR MP3"', q)
        self.assertIn("twenty AND one AND pilots", q)
        self.assertIn("-collection:", q)

        raw = _build_lucene_query("rock:classic (live)", music_only=False)
        self.assertIn(r"rock\:classic", raw)
        self.assertIn(r"\(live\)", raw)
        self.assertNotIn("-collection:", raw)

    def test_pick_mp3_files_dedup_and_sort(self):
        files = [
            {"name": "02.mp3", "format": "VBR MP3", "track": "2"},
            {"name": "cover.jpg", "format": "JPEG"},
            {"name": "01.mp3", "format": "128Kbps MP3", "track": "1"},
            {"name": "01.mp3", "format": "VBR MP3", "track": "1"},
        ]
        picked = _pick_mp3_files(files)
        self.assertEqual(len(picked), 2)
        self.assertEqual(picked[0]["name"], "01.mp3")
        self.assertEqual(picked[0]["format"], "VBR MP3")
        self.assertEqual(picked[1]["name"], "02.mp3")


class TestInternetArchiveRepository(unittest.TestCase):
    def test_search_and_stream_flow(self):
        captured = {}

        def handler(url, params):
            if "advancedsearch.php" in url:
                captured["params"] = dict(params)
                return _FakeResponse(
                    200,
                    {
                        "response": {
                            "docs": [
                                {
                                    "identifier": "demo-album",
                                    "title": "Demo Album",
                                    "creator": "Demo Artist",
                                    "year": "2024",
                                    "subject": ["lofi", "ambient"],
                                    "downloads": 1234,
                                    "collection": ["opensource_audio"],
                                }
                            ]
                        }
                    },
                )
            if "/metadata/demo-album" in url:
                return _FakeResponse(
                    200,
                    {
                        "metadata": {"title": "Demo Album", "creator": "Demo Artist", "year": "2024"},
                        "files": [
                            {
                                "name": "01 track one.mp3",
                                "format": "VBR MP3",
                                "title": "Track One",
                                "length": "185.4",
                                "track": "1",
                            }
                        ],
                    },
                )
            raise AssertionError(f"Unexpected URL: {url}")

        async def run():
            repo = InternetArchiveRepository()
            repo._session = _FakeSession(handler)

            results = await repo.search_tracks("lofi", offset=0, limit=10, music_only=True, sort="date desc")
            self.assertEqual(len(results), 1)
            self.assertEqual(results[0]["id"], "demo-album")
            self.assertEqual(results[0]["artist"], "Demo Artist")
            self.assertEqual(results[0]["downloads"], 1234)
            self.assertEqual(captured["params"]["sort[]"], "date desc")

            tracks = await repo.get_item_tracks("demo-album")
            self.assertEqual(len(tracks), 1)
            self.assertEqual(tracks[0]["duration"], 185)
            self.assertIn("01%20track%20one.mp3", tracks[0]["stream_url"])

            stream = await repo.stream_track(tracks[0]["id"])
            self.assertEqual(stream["url"], tracks[0]["stream_url"])
            self.assertEqual(stream["title"], "Track One")
            await repo.close()

        asyncio.run(run())


if __name__ == "__main__":
    unittest.main()
