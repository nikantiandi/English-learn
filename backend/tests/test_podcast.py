from __future__ import annotations

import json
import sys
import threading
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from core import fetch, podcast

RSS_SAMPLE = """<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">
  <channel>
    <title>6 Minute English</title>
    <itunes:author>BBC Radio</itunes:author>
    <description><![CDATA[<p>Learn useful <b>English</b> every week.</p>]]></description>
    <itunes:image href="https://example.com/cover.jpg" />
    <item>
      <title>Why do we procrastinate?</title>
      <guid>bbc-6min-001</guid>
      <pubDate>Sat, 28 Nov 2026 10:00:00 +0000</pubDate>
      <itunes:duration>06:12</itunes:duration>
      <description><![CDATA[<p>Explore why people <i>delay</i> tasks.</p>]]></description>
      <enclosure url="https://cdn.example.com/ep1.mp3?token=abc" type="audio/mpeg" length="12345" />
    </item>
    <item>
      <title>No Audio Announcement</title>
      <guid>bbc-6min-text-only</guid>
      <description>Text announcement with no enclosure.</description>
    </item>
    <item>
      <title>Silent walking</title>
      <guid>bbc-6min-002</guid>
      <pubDate>Sat, 21 Nov 2026 10:00:00 +0000</pubDate>
      <itunes:duration>01:02:03</itunes:duration>
      <itunes:summary>Walking without headphones.</itunes:summary>
      <enclosure url="https://cdn.example.com/ep2.m4a" type="audio/mp4" />
    </item>
  </channel>
</rss>
"""

ATOM_SAMPLE = """<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">
  <title>Atom Show</title>
  <author><name>Atom Host</name></author>
  <subtitle>Daily briefings.</subtitle>
  <entry>
    <id>atom-ep-1</id>
    <title>Morning Briefing</title>
    <updated>2026-11-30T08:15:00Z</updated>
    <itunes:duration>95</itunes:duration>
    <summary>Top stories today.</summary>
    <link rel="enclosure" type="audio/mp4" href="https://cdn.example.com/ep1.m4a" />
  </entry>
</feed>
"""


def _fake_http_response(
    *,
    url: str,
    body: bytes,
    content_type: str = "application/xml",
    status_code: int = 200,
):
    return podcast._HttpResponse(
        url=url,
        status_code=status_code,
        headers={"Content-Type": content_type},
        content=body,
    )


class TestPodcastParsingAndSearch(unittest.TestCase):
    def test_parse_duration_seconds_variants(self) -> None:
        self.assertEqual(podcast.parse_duration_seconds("06:12"), 372.0)
        self.assertEqual(podcast.parse_duration_seconds("01:02:03"), 3723.0)
        self.assertEqual(podcast.parse_duration_seconds("95"), 95.0)
        self.assertEqual(podcast.parse_duration_seconds(120), 120.0)
        self.assertEqual(podcast.parse_duration_seconds("invalid"), 0.0)
        self.assertEqual(podcast.parse_duration_seconds(None), 0.0)

    def test_parse_rss2_and_itunes_namespaces(self) -> None:
        data = podcast.parse_feed_xml(RSS_SAMPLE, "https://example.com/feed.rss")
        self.assertEqual(data["kind"], "podcast")
        self.assertEqual(data["title"], "6 Minute English")
        self.assertEqual(data["author"], "BBC Radio")
        self.assertEqual(data["artwork_url"], "https://example.com/cover.jpg")
        self.assertNotIn("<p>", data["description"])
        self.assertEqual(len(data["episodes"]), 2)

        ep1 = data["episodes"][0]
        self.assertEqual(ep1["index"], 1)
        self.assertEqual(ep1["guid"], "bbc-6min-001")
        self.assertEqual(ep1["title"], "Why do we procrastinate?")
        self.assertEqual(ep1["audio_url"], "https://cdn.example.com/ep1.mp3?token=abc")
        self.assertEqual(ep1["published_at"], "2026-11-28")
        self.assertEqual(ep1["duration_seconds"], 372.0)
        self.assertNotIn("<p>", ep1["summary"])
        self.assertNotIn("<i>", ep1["summary"])

        ep2 = data["episodes"][1]
        self.assertEqual(ep2["index"], 2)
        self.assertEqual(ep2["duration_seconds"], 3723.0)

    def test_parse_atom_feed(self) -> None:
        data = podcast.parse_feed_xml(ATOM_SAMPLE, "https://example.com/atom.xml")
        self.assertEqual(data["title"], "Atom Show")
        self.assertEqual(data["author"], "Atom Host")
        self.assertEqual(len(data["episodes"]), 1)
        ep = data["episodes"][0]
        self.assertEqual(ep["audio_url"], "https://cdn.example.com/ep1.m4a")
        self.assertEqual(ep["duration_seconds"], 95.0)
        self.assertEqual(ep["published_at"], "2026-11-30")

    def test_parse_rejects_html_or_zero_audio_feed(self) -> None:
        with self.assertRaises(ValueError) as ctx1:
            podcast.parse_feed_xml(
                "<html><body>404 Not Found</body></html>",
                "https://example.com/page",
            )
        self.assertIn("RSS", str(ctx1.exception))

        with self.assertRaises(ValueError) as ctx2:
            podcast.parse_feed_xml(
                "<rss><channel><title>No Audio</title>"
                "<item><title>A</title></item></channel></rss>",
                "https://example.com/empty.rss",
            )
        self.assertIn("没有找到可用音频", str(ctx2.exception))

    def test_apple_podcast_url_and_direct_audio_detection(self) -> None:
        self.assertEqual(
            podcast.extract_apple_podcast_id(
                "https://podcasts.apple.com/us/podcast/6-minute-english/id262026989?i=100"
            ),
            "262026989",
        )
        self.assertIsNone(
            podcast.extract_apple_podcast_id("https://example.com/feed.rss")
        )
        self.assertTrue(
            podcast.is_direct_audio_url("https://cdn.example.com/ep1.mp3?token=abc")
        )
        self.assertFalse(
            podcast.is_direct_audio_url("https://podcasts.files.bbci.co.uk/p02pc9tn.rss")
        )

    def test_search_podcasts_filters_items_without_feed_url(self) -> None:
        fake_json = {
            "results": [
                {
                    "collectionName": "BBC 6Min",
                    "artistName": "BBC",
                    "feedUrl": "https://x/a.rss",
                    "artworkUrl600": "https://x/a.jpg",
                    "primaryGenreName": "Education",
                    "trackCount": 100,
                },
                {"collectionName": "No Feed", "artistName": "X"},
            ]
        }

        def fake_get(url: str, download_cfg=None, **kwargs):
            return _fake_http_response(
                url=url,
                body=json.dumps(fake_json).encode("utf-8"),
                content_type="application/json",
            )

        results = podcast.search_podcasts("bbc", http_get=fake_get)
        self.assertEqual(len(results), 1)
        self.assertEqual(results[0]["title"], "BBC 6Min")
        self.assertEqual(results[0]["feed_url"], "https://x/a.rss")
        self.assertEqual(results[0]["artwork_url"], "https://x/a.jpg")

    def test_resolve_podcast_input_apple_lookup_and_single_audio(self) -> None:
        def fake_get(url: str, download_cfg=None, **kwargs):
            if "itunes.apple.com/lookup" in url:
                payload = {
                    "results": [{"feedUrl": "https://example.com/feed.rss"}]
                }
                return _fake_http_response(
                    url=url,
                    body=json.dumps(payload).encode("utf-8"),
                    content_type="application/json",
                )
            return _fake_http_response(
                url=url,
                body=RSS_SAMPLE.encode("utf-8"),
                content_type="application/rss+xml",
            )

        resolved = podcast.resolve_podcast_input(
            "https://podcasts.apple.com/us/podcast/6-minute-english/id262026989",
            http_get=fake_get,
        )
        self.assertEqual(resolved["kind"], "podcast")
        self.assertEqual(resolved["title"], "6 Minute English")
        self.assertEqual(len(resolved["episodes"]), 2)

        single = podcast.resolve_podcast_input(
            "https://cdn.example.com/daily_lesson_01.mp3?sig=1",
            http_get=fake_get,
        )
        self.assertEqual(single["kind"], "single_audio")
        self.assertEqual(len(single["episodes"]), 1)
        self.assertEqual(single["episodes"][0]["title"], "daily_lesson_01")

    def test_socks5_transport_selection_and_credential_sanitization(self) -> None:
        self.assertTrue(
            podcast._is_socks_proxy("socks5://user:secret@127.0.0.1:1080")
        )
        self.assertTrue(podcast._is_socks_proxy("socks5h://127.0.0.1:1080"))
        self.assertFalse(podcast._is_socks_proxy("http://127.0.0.1:7890"))
        sanitized = fetch.format_fetch_error(
            RuntimeError("ProxyError: socks5://alice:topsecret@127.0.0.1:1080 refused")
        )
        self.assertNotIn("alice", sanitized)
        self.assertNotIn("topsecret", sanitized)
        self.assertIn("代理连接失败", sanitized)


class TestDirectDownloadAndEpisodeProbe(unittest.TestCase):
    @staticmethod
    def _make_tiny_mp3(path: Path) -> bytes:
        import shutil
        import subprocess

        ffmpeg = shutil.which("ffmpeg")
        if not ffmpeg:
            raise unittest.SkipTest("ffmpeg not available")
        res = subprocess.run(
            [
                ffmpeg,
                "-y",
                "-f",
                "lavfi",
                "-i",
                "sine=frequency=440:duration=1",
                "-c:a",
                "libmp3lame",
                "-b:a",
                "64k",
                str(path),
            ],
            capture_output=True,
            text=True,
            timeout=30,
        )
        if res.returncode != 0:
            raise RuntimeError(res.stderr)
        return path.read_bytes()

    def test_download_direct_audio_extensionless_query_url_and_cache_reuse(self) -> None:
        import tempfile

        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            mp3_bytes = self._make_tiny_mp3(tmp_path / "sample.mp3")
            hits = {"download": 0}

            def fake_stream_get(url: str, download_cfg=None, **kwargs):
                hits["download"] += 1
                mid = len(mp3_bytes) // 2

                def _chunks(_size: int):
                    yield mp3_bytes[:mid]
                    yield mp3_bytes[mid:]

                return podcast._HttpResponse(
                    url="https://cdn.example.com/download?id=42",
                    status_code=200,
                    headers={"Content-Type": "audio/mpeg"},
                    _iter_chunks_fn=_chunks,
                )

            out_dir = tmp_path / "out_ep"
            url = "https://dts.podtrac.com/redirect/download?id=42"
            meta = {
                "series": "6 Minute English",
                "title": "Why do we procrastinate?",
                "feed_url": "https://example.com/feed.rss",
                "guid": "ep-guid-42",
            }
            audio, title, duration = podcast.download_direct_audio(
                url,
                out_dir,
                meta,
                download_cfg={"proxy_mode": "none"},
                http_get=fake_stream_get,
            )
            self.assertEqual(audio.name, "audio.mp3")
            self.assertTrue(audio.is_file())
            self.assertEqual(list(out_dir.glob("*.part")), [])
            self.assertEqual(title, "Why do we procrastinate?")
            self.assertGreater(duration, 0.5)
            self.assertEqual(hits["download"], 1)

            saved_meta = json.loads(
                (out_dir / "meta.json").read_text(encoding="utf-8")
            )
            self.assertEqual(saved_meta["source_type"], "podcast")
            self.assertEqual(saved_meta["guid"], "ep-guid-42")
            self.assertEqual(saved_meta["feed_url"], "https://example.com/feed.rss")

            # Second call reuses cached file without calling http_get again
            audio2, title2, duration2 = podcast.download_direct_audio(
                url,
                out_dir,
                meta,
                download_cfg={"proxy_mode": "none"},
                http_get=fake_stream_get,
            )
            self.assertEqual(audio2, audio)
            self.assertEqual(title2, title)
            self.assertGreater(duration2, 0.5)
            self.assertEqual(hits["download"], 1)

    def test_download_direct_audio_cleans_part_file_on_error(self) -> None:
        import tempfile

        with tempfile.TemporaryDirectory() as tmp:
            out_dir = Path(tmp) / "out_err"

            def failing_chunks(_chunk_size: int):
                yield b"partial-bytes"
                raise RuntimeError("connection reset mid-stream")

            def fake_get(url: str, download_cfg=None, **kwargs):
                return podcast._HttpResponse(
                    url=url,
                    status_code=200,
                    headers={"Content-Type": "audio/mpeg"},
                    _iter_chunks_fn=failing_chunks,
                )

            with self.assertRaises(RuntimeError):
                podcast.download_direct_audio(
                    "https://cdn.example.com/broken.mp3",
                    out_dir,
                    {"series": "Test", "title": "Broken"},
                    http_get=fake_get,
                )
            self.assertEqual(list(out_dir.glob("*.part")), [])

    def test_out_dir_for_podcast_uses_series_and_title(self) -> None:
        out = fetch.out_dir_for(
            {
                "source_type": "podcast",
                "series": "6 Minute English",
                "title": "Why do we procrastinate?",
            },
            Path("/out"),
        )
        self.assertEqual(out, Path("/out") / "6 Minute English" / "Why do we procrastinate_")

    def test_list_episodes_local_bilibili_rss_single_and_error(self) -> None:
        import tempfile

        # 1. Local file -> 1 episode
        with tempfile.TemporaryDirectory() as tmp:
            local_file = Path(tmp) / "demo.mp3"
            local_file.write_bytes(b"abc")
            res_local = fetch.list_episodes(str(local_file))
            self.assertTrue(res_local["ok"])
            self.assertEqual(res_local["kind"], "local")
            self.assertEqual(len(res_local["episodes"]), 1)

        # 2. Bilibili multi-P with ?p=2 -> 3 episodes, default_index=2
        def fake_bili_get(url: str, download_cfg=None, **kwargs):
            if "pagelist" in url:
                payload = {
                    "code": 0,
                    "data": [
                        {"page": 1, "part": "Intro", "duration": 120},
                        {"page": 2, "part": "Lesson 2", "duration": 240},
                        {"page": 3, "part": "Lesson 3", "duration": 300},
                    ],
                }
                return _fake_http_response(
                    url=url,
                    body=json.dumps(payload).encode("utf-8"),
                    content_type="application/json",
                )
            raise AssertionError(f"unexpected url: {url}")

        res_bili = fetch.list_episodes(
            "https://www.bilibili.com/video/BV1xx411c7mD?p=2",
            http_get=fake_bili_get,
        )
        self.assertEqual(res_bili["kind"], "bilibili")
        self.assertEqual(res_bili["default_index"], 2)
        self.assertEqual(len(res_bili["episodes"]), 3)
        self.assertEqual(res_bili["episodes"][1]["page"], 2)
        self.assertEqual(res_bili["episodes"][1]["title"], "Lesson 2")
        self.assertEqual(
            res_bili["episodes"][1]["url"],
            "https://www.bilibili.com/video/BV1xx411c7mD?p=2",
        )

        # 3. RSS feed -> kind="podcast", 2 episodes, is_direct_audio=True
        def fake_rss_get(url: str, download_cfg=None, **kwargs):
            return _fake_http_response(
                url=url,
                body=RSS_SAMPLE.encode("utf-8"),
                content_type="application/rss+xml",
            )

        res_rss = fetch.list_episodes(
            "https://example.com/feed.rss",
            http_get=fake_rss_get,
        )
        self.assertEqual(res_rss["kind"], "podcast")
        self.assertEqual(len(res_rss["episodes"]), 2)
        self.assertTrue(res_rss["episodes"][0]["is_direct_audio"])
        self.assertEqual(res_rss["episodes"][0]["series"], "6 Minute English")

        # 4. Ordinary single YouTube video (no list=) -> 1 episode immediately without yt-dlp
        res_single = fetch.list_episodes(
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
        )
        self.assertEqual(len(res_single["episodes"]), 1)

        # 5. Proxy error with credentials -> sanitized error
        def failing_get(url: str, download_cfg=None, **kwargs):
            raise RuntimeError("ProxyError: http://bob:pw123@127.0.0.1:7890 failed")

        with self.assertRaises(RuntimeError) as err_ctx:
            fetch.list_episodes(
                "https://example.com/feed.rss",
                http_get=failing_get,
            )
        formatted = fetch.format_fetch_error(err_ctx.exception)
        self.assertNotIn("bob", formatted)
        self.assertNotIn("pw123", formatted)
        self.assertIn("代理连接失败", formatted)

    def test_fetch_feed_handles_lowercase_content_type_streaming_without_reading_audio(self) -> None:
        observed = {"stream": None, "chunks_read": False}

        def _never_read(_size: int):
            observed["chunks_read"] = True
            yield b"should-not-download-entire-mp3"

        def fake_get(url: str, download_cfg=None, **kwargs):
            observed["stream"] = kwargs.get("stream")
            return podcast._HttpResponse(
                url="https://cdn.example.com/download?id=99",
                status_code=200,
                headers={"content-type": "audio/mpeg"},
                _iter_chunks_fn=_never_read,
            )

        res = podcast.fetch_feed("https://cdn.example.com/download?id=99", http_get=fake_get)
        self.assertTrue(observed["stream"])
        self.assertFalse(observed["chunks_read"])
        self.assertEqual(res["kind"], "single_audio")
        self.assertEqual(res["episodes"][0]["audio_url"], "https://cdn.example.com/download?id=99")

    def test_socks5_auth_errors_and_socks4_redaction(self) -> None:
        msg1 = fetch.format_fetch_error(
            RuntimeError("<urlopen error [Errno 254] unknown username or invalid password>")
        )
        self.assertIn("代理连接失败", msg1)
        msg2 = fetch.format_fetch_error(
            RuntimeError("<urlopen error [Errno 255] all offered authentication methods were rejected>")
        )
        self.assertIn("代理连接失败", msg2)
        msg3 = fetch.format_fetch_error(
            RuntimeError("socks4://alice:s3cr3t@127.0.0.1:1080 general SOCKS server failure")
        )
        self.assertIn("代理连接失败", msg3)
        self.assertNotIn("alice", msg3)
        self.assertNotIn("s3cr3t", msg3)

    def test_nonstandard_rss_urls_and_html_json_decode_errors(self) -> None:
        def fake_rss_get(url: str, download_cfg=None, **kwargs):
            return _fake_http_response(
                url=url,
                body=RSS_SAMPLE.encode("utf-8"),
                content_type="application/rss+xml",
            )

        for url in (
            "https://anchor.fm/s/12345/podcast/rss",
            "https://rss.art19.com/the-daily",
            "https://www.npr.org/rss/podcast.php?id=510318",
        ):
            res = fetch.list_episodes(url, http_get=fake_rss_get)
            self.assertEqual(res["kind"], "podcast", msg=f"failed for {url}")
            self.assertEqual(len(res["episodes"]), 2, msg=f"failed for {url}")

        def fake_html_get(url: str, download_cfg=None, **kwargs):
            return _fake_http_response(
                url=url,
                body=b"<html><body>Captive Portal</body></html>",
                content_type="text/html",
            )

        with self.assertRaises(ValueError) as ctx:
            podcast.search_podcasts("bbc", http_get=fake_html_get)
        self.assertIn("返回格式异常", str(ctx.exception))


class TestEnglishFilteringAndCatalogSearch(unittest.TestCase):
    def test_is_english_text_rejects_japanese_chinese_korean_and_romance_shows(self) -> None:
        self.assertTrue(podcast.is_english_text("6 Minute English"))
        self.assertTrue(podcast.is_english_text("Answers in Vascular: A Podcast"))
        self.assertTrue(podcast.is_english_text("#115 The Science of Blueberries for Vascular Health"))
        self.assertFalse(podcast.is_english_text("月刊「摩天楼」"))
        self.assertFalse(podcast.is_english_text("摩天楼プロジェクト製作委員会"))
        self.assertFalse(podcast.is_english_text("中文医学播客"))
        self.assertFalse(podcast.is_english_text("한국어 팟캐스트"))
        self.assertFalse(podcast.is_english_text("La ciencia para todos con los médicos"))
        self.assertFalse(podcast.is_english_text("Der Podcast für Gesundheit und Medizin"))

    def test_search_catalog_translates_chinese_filters_non_english_and_drops_irrelevant(self) -> None:
        def fake_translator(query: str, llm_cfg):
            self.assertEqual(query, "血管")
            return ["vascular", "blood vessel"]

        def fake_get(url: str, download_cfg=None, **kwargs):
            if url == "https://cdn.example.com/vascular.rss":
                return _fake_http_response(
                    url=url,
                    body=(
                        "<rss version='2.0' xmlns:itunes='http://www.itunes.com/dtds/podcast-1.0.dtd'>"
                        "<channel><title>Vascular Crosstalk</title>"
                        "<description><![CDATA[<p>Interviews with scientists studying blood vessels and vascular biology.</p>]]></description>"
                        "<item><title>Ep 1</title><description>Episode specific note</description></item>"
                        "</channel></rss>"
                    ).encode("utf-8"),
                    content_type="application/rss+xml",
                )
            self.assertIn("country=US", url)
            self.assertIn("lang=en_us", url)
            if "entity=podcastEpisode" in url:
                payload = {
                    "results": [
                        {
                            "trackName": "#115 Science of Blueberries for Vascular Health",
                            "collectionName": "FoundMyFitness",
                            "episodeUrl": "https://cdn.example.com/ep115.mp3",
                            "episodeGuid": "ep-115",
                            "releaseDate": "2026-11-10T10:00:00Z",
                            "trackTimeMillis": 1800000,
                            "shortDescription": "How blueberries support blood vessel function.",
                            "feedUrl": "https://cdn.example.com/fmf.rss",
                        },
                        {
                            "trackName": "月刊「摩天楼」音楽トーク",
                            "collectionName": "月刊「摩天楼」",
                            "episodeUrl": "https://cdn.example.com/jp.mp3",
                            "episodeGuid": "jp-1",
                            "releaseDate": "2026-11-01T10:00:00Z",
                            "trackTimeMillis": 600000,
                            "shortDescription": "音楽について",
                            "feedUrl": "https://cdn.example.com/jp.rss",
                        },
                        {
                            "trackName": "Unrelated Movie Review",
                            "collectionName": "Cinema Chat",
                            "episodeUrl": "https://cdn.example.com/movie.mp3",
                            "episodeGuid": "mov-1",
                            "releaseDate": "2026-11-05T10:00:00Z",
                            "trackTimeMillis": 900000,
                            "shortDescription": "Talking about summer blockbusters.",
                            "feedUrl": "https://cdn.example.com/cinema.rss",
                        },
                    ]
                }
            else:
                payload = {
                    "results": [
                        {
                            "collectionName": "月刊「摩天楼」",
                            "artistName": "摩天楼プロジェクト製作委員会",
                            "feedUrl": "https://cdn.example.com/jp.rss",
                            "artworkUrl600": "",
                            "primaryGenreName": "Music Interviews",
                            "trackCount": 2,
                        },
                        {
                            "collectionName": "The Story Must Be Told",
                            "artistName": "The Last Podcast Network",
                            "feedUrl": "https://cdn.example.com/story.rss",
                            "artworkUrl600": "",
                            "primaryGenreName": "Arts",
                            "trackCount": 100,
                        },
                        {
                            "collectionName": "Vascular Crosstalk",
                            "artistName": "NAVBO",
                            "feedUrl": "https://cdn.example.com/vascular.rss",
                            "artworkUrl600": "https://cdn.example.com/v.jpg",
                            "primaryGenreName": "Life Sciences",
                            "trackCount": 40,
                        },
                    ]
                }
            return _fake_http_response(
                url=url,
                body=json.dumps(payload).encode("utf-8"),
                content_type="application/json",
            )

        out = podcast.search_podcast_catalog(
            "血管",
            http_get=fake_get,
            translator=fake_translator,
        )
        self.assertEqual(out["translated_terms"], ["vascular", "blood vessel"])
        self.assertEqual([s["title"] for s in out["results"]], ["Vascular Crosstalk"])
        self.assertIn(
            "Interviews with scientists studying blood vessels",
            out["results"][0]["description"],
        )
        self.assertNotIn("Episode specific note", out["results"][0]["description"])
        self.assertEqual(
            [e["title"] for e in out["episodes"]],
            ["#115 Science of Blueberries for Vascular Health"],
        )
        self.assertEqual(out["episodes"][0]["show_title"], "FoundMyFitness")
        self.assertEqual(out["episodes"][0]["duration_seconds"], 1800.0)

    def test_search_catalog_fast_mode_parallelizes_itunes_and_skips_enrichment(self) -> None:
        barrier = threading.Barrier(4)

        def fake_translator(query: str, llm_cfg):
            self.assertEqual(query, "血管")
            return ["vascular", "blood vessel"]

        def fake_get(url: str, download_cfg=None, **kwargs):
            self.assertIn("itunes.apple.com/search", url)
            barrier.wait(timeout=2)
            if "entity=podcastEpisode" in url:
                payload = {
                    "results": [
                        {
                            "trackName": "Blood Vessel Health",
                            "collectionName": "Vascular Crosstalk",
                            "episodeUrl": "https://cdn.example.com/vascular.mp3",
                            "episodeGuid": "vascular-1",
                            "feedUrl": "https://cdn.example.com/vascular.rss",
                        }
                    ]
                }
            else:
                payload = {
                    "results": [
                        {
                            "collectionName": "Vascular Crosstalk",
                            "artistName": "NAVBO",
                            "feedUrl": "https://cdn.example.com/vascular.rss",
                            "primaryGenreName": "Life Sciences",
                            "trackCount": 40,
                        }
                    ]
                }
            return _fake_http_response(
                url=url,
                body=json.dumps(payload).encode("utf-8"),
                content_type="application/json",
            )

        def unexpected_title_translator(titles, llm_cfg):
            self.fail("fast search must not translate titles")

        out = podcast.search_podcast_catalog(
            "血管",
            enrich_descriptions=False,
            translate_titles=False,
            http_get=fake_get,
            translator=fake_translator,
            title_translator=unexpected_title_translator,
        )
        self.assertEqual(out["translated_terms"], ["vascular", "blood vessel"])
        self.assertEqual([s["title"] for s in out["results"]], ["Vascular Crosstalk"])
        self.assertEqual(out["results"][0]["description"], "")
        self.assertEqual([e["title"] for e in out["episodes"]], ["Blood Vessel Health"])

    def test_enrich_podcast_catalog_accepts_flutter_payload_without_mutating_it(self) -> None:
        payload = {
            "query": "vascular",
            "translatedTerms": ["vascular"],
            "results": [
                {
                    "title": "Vascular Crosstalk",
                    "titleZh": "",
                    "feedUrl": "https://cdn.example.com/vascular.rss",
                    "description": "",
                }
            ],
            "episodes": [
                {
                    "title": "Blood Vessel Health",
                    "titleZh": "",
                    "audioUrl": "https://cdn.example.com/vascular.mp3",
                    "feedUrl": "https://cdn.example.com/vascular.rss",
                    "summary": "A practical episode about blood vessel health.",
                }
            ],
        }

        def fake_get(url: str, download_cfg=None, **kwargs):
            return _fake_http_response(
                url=url,
                body=(
                    "<rss version='2.0'><channel><title>Vascular Crosstalk</title>"
                    "<description>Interviews about vascular biology.</description>"
                    "<item><title>Episode 1</title></item></channel></rss>"
                ).encode("utf-8"),
                content_type="application/rss+xml",
            )

        out = podcast.enrich_podcast_catalog(
            payload,
            http_get=fake_get,
            title_translator=lambda titles, _: {
                "Vascular Crosstalk": "血管串扰",
                "Blood Vessel Health": "血管健康",
            },
        )
        self.assertEqual(out["results"][0]["description"], "Interviews about vascular biology.")
        self.assertEqual(out["results"][0]["title_zh"], "血管串扰")
        self.assertEqual(out["episodes"][0]["title_zh"], "血管健康")
        self.assertEqual(payload["results"][0]["description"], "")
        self.assertNotIn("title_zh", payload["results"][0])

    def test_enrich_podcast_catalog_overlaps_rss_and_title_translation(self) -> None:
        barrier = threading.Barrier(2)
        payload = {
            "results": [
                {
                    "title": "Vascular Crosstalk",
                    "feed_url": "https://cdn.example.com/vascular.rss",
                }
            ],
            "episodes": [],
        }

        def fake_get(url: str, download_cfg=None, **kwargs):
            barrier.wait(timeout=2)
            return _fake_http_response(
                url=url,
                body=(
                    "<rss version='2.0'><channel><title>Vascular Crosstalk</title>"
                    "<description>Interviews about vascular biology.</description>"
                    "<item><title>Episode 1</title></item></channel></rss>"
                ).encode("utf-8"),
                content_type="application/rss+xml",
            )

        def fake_title_translator(titles, llm_cfg):
            barrier.wait(timeout=2)
            return {"Vascular Crosstalk": "血管串扰"}

        out = podcast.enrich_podcast_catalog(
            payload,
            http_get=fake_get,
            title_translator=fake_title_translator,
        )
        self.assertTrue(out["results"][0]["description"])
        self.assertEqual(out["results"][0]["title_zh"], "血管串扰")

    def test_extract_feed_header_description_and_full_feed_description_limit(self) -> None:
        long_desc = (
            "Yale Vascular Review explores modern vascular surgery, aortic aneurysms, "
            "carotid artery disease, peripheral arterial interventions, and venous care. "
            * 5
        ).strip()
        rss = (
            "<?xml version='1.0' encoding='UTF-8'?>"
            "<rss version='2.0' xmlns:itunes='http://www.itunes.com/dtds/podcast-1.0.dtd'>"
            "<channel>"
            "<title>Yale Vascular Review</title>"
            "<itunes:subtitle>Yale Vascular Review</itunes:subtitle>"
            f"<description><![CDATA[<p>{long_desc}</p>]]></description>"
            "<item>"
            "<title>Episode 1</title>"
            "<description>Only episode text</description>"
            "<enclosure url='https://cdn.example.com/1.mp3' type='audio/mpeg' />"
            "</item>"
            "</channel></rss>"
        )
        brief = podcast._extract_feed_header_description(
            rss, title="Yale Vascular Review", limit=180
        )
        self.assertTrue(brief.startswith("Yale Vascular Review explores modern vascular surgery"))
        self.assertLessEqual(len(brief), 182)
        self.assertTrue(brief.endswith("…"))
        self.assertNotIn("Only episode text", brief)

        full = podcast.parse_feed_xml(rss, "https://example.com/yale.rss")
        self.assertGreater(len(full["description"]), 300)
        self.assertIn("venous care.", full["description"])

    def test_search_catalog_handles_rss_description_fetch_errors_gracefully(self) -> None:
        def fake_get(url: str, download_cfg=None, **kwargs):
            if "itunes.apple.com" not in url:
                raise RuntimeError("HTTP 403：无法访问该外部链接。")
            if "entity=podcastEpisode" in url:
                payload = {
                    "results": [
                        {
                            "trackName": "Aortic Care Basics",
                            "collectionName": "Yale Vascular Review",
                            "episodeUrl": "https://cdn.example.com/aortic.mp3",
                            "episodeGuid": "ep-aortic",
                            "releaseDate": "2026-11-01T10:00:00Z",
                            "trackTimeMillis": 900000,
                            "shortDescription": "Clinicians discuss aortic care and vascular screening.",
                            "feedUrl": "https://example.com/yale.rss",
                        }
                    ]
                }
            else:
                payload = {
                    "results": [
                        {
                            "collectionName": "Yale Vascular Review",
                            "artistName": "Yale Vascular Surgery",
                            "feedUrl": "https://example.com/yale.rss",
                            "artworkUrl600": "",
                            "primaryGenreName": "Medicine",
                            "trackCount": 10,
                        }
                    ]
                }
            return _fake_http_response(
                url=url,
                body=json.dumps(payload).encode("utf-8"),
                content_type="application/json",
            )

        out = podcast.search_podcast_catalog("vascular", http_get=fake_get)
        self.assertEqual(len(out["results"]), 1)
        self.assertIn("aortic care", out["results"][0]["description"])

    def test_chinese_query_without_ai_key_raises_helpful_message(self) -> None:
        with self.assertRaises(ValueError) as ctx:
            podcast.translate_query_to_english("血管", llm_cfg={"api_key": "", "base_url": "https://api.deepseek.com"})
        self.assertIn("英文关键词", str(ctx.exception))

    def test_search_catalog_populates_title_zh_and_episode_artwork_with_safe_fallback(self) -> None:
        def fake_get(url: str, download_cfg=None, **kwargs):
            if "entity=podcastEpisode" in url:
                payload = {
                    "results": [
                        {
                            "trackName": "Aortic Care Basics",
                            "collectionName": "Yale Vascular Review",
                            "episodeUrl": "https://cdn.example.com/aortic.mp3",
                            "episodeGuid": "ep-aortic",
                            "releaseDate": "2026-11-01T10:00:00Z",
                            "trackTimeMillis": 900000,
                            "artworkUrl160": "https://img.example.com/ep160.jpg",
                            "shortDescription": "Clinicians discuss aortic care and vascular screening.",
                            "feedUrl": "https://example.com/yale.rss",
                        }
                    ]
                }
            else:
                payload = {
                    "results": [
                        {
                            "collectionName": "Yale Vascular Review",
                            "artistName": "Yale Vascular Surgery",
                            "feedUrl": "https://example.com/yale.rss",
                            "artworkUrl600": "https://img.example.com/show600.jpg",
                            "primaryGenreName": "Medicine",
                            "trackCount": 10,
                        }
                    ]
                }
            return _fake_http_response(
                url=url,
                body=json.dumps(payload).encode("utf-8"),
                content_type="application/json",
            )

        out = podcast.search_podcast_catalog(
            "vascular",
            enrich_descriptions=False,
            http_get=fake_get,
            title_translator=lambda titles, _: {
                "Yale Vascular Review": "耶鲁血管医学评论",
                "Aortic Care Basics": "主动脉护理基础",
            },
        )
        self.assertEqual(out["results"][0]["title_zh"], "耶鲁血管医学评论")
        self.assertEqual(out["episodes"][0]["title_zh"], "主动脉护理基础")
        self.assertEqual(
            out["episodes"][0]["artwork_url"], "https://img.example.com/ep160.jpg"
        )

        # Fallback when title_translator raises
        out_fallback = podcast.search_podcast_catalog(
            "vascular",
            enrich_descriptions=False,
            http_get=fake_get,
            title_translator=lambda *_: (_ for _ in ()).throw(RuntimeError("boom")),
        )
        self.assertEqual(out_fallback["results"][0]["title_zh"], "")
        self.assertEqual(out_fallback["episodes"][0]["title_zh"], "")

    def test_parse_feed_xml_supports_default_namespace_and_cdata_doctype(self) -> None:
        xml_text = """<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns="http://backend.userland.com/rss2">
  <channel>
    <title>Web Dev Radio</title>
    <description><![CDATA[We discuss <!DOCTYPE html> and <!ENTITY nbsp> in browsers.]]></description>
    <image><url>https://cdn.example.com/cover.jpg</url></image>
    <item>
      <title>Episode 1: HTML5</title>
      <guid>ep-html5</guid>
      <description><![CDATA[Starts with <!DOCTYPE html> declaration.]]></description>
      <enclosure url="https://cdn.example.com/ep1.mp3" type="audio/mpeg" />
    </item>
  </channel>
</rss>"""
        parsed = podcast.parse_feed_xml(xml_text, "https://example.com/feed.xml")
        self.assertEqual(parsed["title"], "Web Dev Radio")
        self.assertEqual(parsed["artwork_url"], "https://cdn.example.com/cover.jpg")
        self.assertEqual(len(parsed["episodes"]), 1)
        self.assertEqual(parsed["episodes"][0]["title"], "Episode 1: HTML5")
        self.assertEqual(parsed["episodes"][0]["audio_url"], "https://cdn.example.com/ep1.mp3")

        # Real DOCTYPE outside CDATA is still rejected
        with self.assertRaises(ValueError):
            podcast.parse_feed_xml(
                '<?xml version="1.0"?><!DOCTYPE rss [<!ENTITY xxe "bad">]><rss><channel/></rss>',
                "https://example.com/evil.xml",
            )

    def test_fetch_feed_streams_early_stop_after_limit_and_returns_validators(self) -> None:
        state = {"chunks_read": 0}

        def _chunks(_size: int):
            header = (
                b'<?xml version="1.0" encoding="UTF-8"?>'
                b'<rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">'
                b"<channel><title>Big Show</title><itunes:author>Host</itunes:author>"
                b"<description>Weekly episodes.</description>"
            )
            state["chunks_read"] += 1
            yield header
            for i in range(1, 20):
                state["chunks_read"] += 1
                yield (
                    f"<item><title>Ep {i}</title><guid>g-{i}</guid>"
                    f'<enclosure url="https://cdn.example.com/{i}.mp3" type="audio/mpeg" /></item>'
                ).encode("utf-8")
            state["chunks_read"] += 1
            yield b"</channel></rss>"

        def fake_get(url: str, download_cfg=None, **kwargs):
            return podcast._HttpResponse(
                url=url,
                status_code=200,
                headers={
                    "Content-Type": "application/rss+xml",
                    "ETag": '"etag-123"',
                    "Last-Modified": "Mon, 01 Dec 2026 00:00:00 GMT",
                },
                _iter_chunks_fn=_chunks,
            )

        res = podcast.fetch_feed("https://example.com/big.rss", limit=2, http_get=fake_get)
        self.assertEqual(res["title"], "Big Show")
        self.assertEqual(res["author"], "Host")
        self.assertEqual([e["title"] for e in res["episodes"]], ["Ep 1", "Ep 2"])
        self.assertEqual(res["etag"], '"etag-123"')
        self.assertEqual(res["last_modified"], "Mon, 01 Dec 2026 00:00:00 GMT")
        # Header + 2 items only; trailing 17 items + closing tag must not be read
        self.assertEqual(state["chunks_read"], 3)

    def test_fetch_feed_conditional_304_and_split_doctype_rejection(self) -> None:
        captured_headers: dict = {}

        def fake_304(url: str, download_cfg=None, **kwargs):
            captured_headers.update(kwargs.get("headers") or {})
            return podcast._HttpResponse(
                url=url,
                status_code=304,
                headers={"ETag": '"etag-new"'},
            )

        res = podcast.fetch_feed(
            "https://example.com/feed.rss",
            etag='"etag-old"',
            last_modified="Mon, 01 Dec 2026 00:00:00 GMT",
            http_get=fake_304,
        )
        self.assertEqual(captured_headers["If-None-Match"], '"etag-old"')
        self.assertEqual(captured_headers["If-Modified-Since"], "Mon, 01 Dec 2026 00:00:00 GMT")
        self.assertTrue(res["not_modified"])
        self.assertEqual(res["etag"], '"etag-new"')
        self.assertEqual(res["last_modified"], "Mon, 01 Dec 2026 00:00:00 GMT")

        # Split <!DOCTYPE across chunks is rejected by streaming scanner
        def _evil_chunks(_size: int):
            yield b'<?xml version="1.0"?><!DOC'
            yield b'TYPE rss [<!ENTITY xxe "bad">]><rss><channel/></rss>'

        def fake_evil(url: str, download_cfg=None, **kwargs):
            return podcast._HttpResponse(
                url=url,
                status_code=200,
                headers={"Content-Type": "application/xml"},
                _iter_chunks_fn=_evil_chunks,
            )

        with self.assertRaises(ValueError) as ctx:
            podcast.fetch_feed("https://example.com/evil.rss", http_get=fake_evil)
        self.assertIn("DOCTYPE", str(ctx.exception))


if __name__ == "__main__":
    unittest.main()
