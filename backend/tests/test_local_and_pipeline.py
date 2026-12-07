from __future__ import annotations

import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

import main as bilisub_main
from core import fetch


def _ffmpeg_gen(args: list[str]) -> None:
    ffmpeg = shutil.which("ffmpeg")
    assert ffmpeg is not None, "ffmpeg must be installed for local media tests"
    res = subprocess.run(
        [ffmpeg, "-y", "-hide_banner", "-loglevel", "error", *args],
        capture_output=True,
        text=True,
        timeout=30,
    )
    assert res.returncode == 0, f"ffmpeg failed: {res.stderr}"


def _probe_streams(path: Path) -> list[str]:
    ffprobe = shutil.which("ffprobe")
    assert ffprobe is not None, "ffprobe must be installed for local media tests"
    res = subprocess.run(
        [
            ffprobe,
            "-v",
            "error",
            "-show_entries",
            "stream=codec_type",
            "-of",
            "default=noprint_wrappers=1:nokey=1",
            str(path),
        ],
        capture_output=True,
        text=True,
        timeout=15,
    )
    assert res.returncode == 0, f"ffprobe failed: {res.stderr}"
    return [line.strip() for line in res.stdout.splitlines() if line.strip()]


class TestLocalMediaAndPipeline(unittest.TestCase):
    def test_out_dir_for_bilibili_preserves_legacy_layout(self) -> None:
        root = Path("D:/out")
        meta = {
            "source_type": "bilibili",
            "main": "英语播客 | 完整合集",
            "part": "EP01",
            "title": "英语播客 | 完整合集 - EP01",
        }
        self.assertEqual(fetch.out_dir_for(meta, root), root / "英语播客" / "EP01")

    def test_out_dir_for_youtube_douyin_news_and_local(self) -> None:
        root = Path("D:/out")
        yt_meta = {
            "source_type": "web",
            "platform": "YouTube",
            "channel": "BBC Learning English",
            "title": "How to Learn Fast",
            "main": "How to Learn Fast",
            "part": "",
        }
        self.assertEqual(
            fetch.out_dir_for(yt_meta, root),
            root / "YouTube · BBC Learning English" / "How to Learn Fast",
        )

        dy_meta = {
            "source_type": "web",
            "platform": "抖音",
            "uploader": "英语兔",
            "title": "每日一句精听",
            "main": "每日一句精听",
            "part": "",
        }
        self.assertEqual(
            fetch.out_dir_for(dy_meta, root),
            root / "抖音 · 英语兔" / "每日一句精听",
        )

        bbc_meta = {
            "source_type": "web",
            "platform": "BBC",
            "channel": "",
            "uploader": "",
            "title": "Global Markets Update",
            "main": "Global Markets Update",
            "part": "",
        }
        self.assertEqual(
            fetch.out_dir_for(bbc_meta, root),
            root / "BBC" / "Global Markets Update",
        )

        local_meta = {
            "source_type": "local",
            "series": "本地导入",
            "title": "my_clip",
            "main": "my_clip",
            "part": "",
        }
        self.assertEqual(
            fetch.out_dir_for(local_meta, root),
            root / "本地导入" / "my_clip",
        )

    def test_resolve_output_dir_collision_safety_local_and_url(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            out_root = Path(tmp) / "output"
            first_dir = out_root / "本地导入" / "news"
            first_dir.mkdir(parents=True)
            (first_dir / "meta.json").write_text(
                json.dumps(
                    {
                        "source_type": "local",
                        "source_path": r"D:\a\news.mp4",
                        "source_size": 100,
                        "source_mtime": 1000.0,
                        "title": "news",
                    }
                ),
                encoding="utf-8",
            )

            same_local = {
                "source_type": "local",
                "series": "本地导入",
                "title": "news",
                "source_path": r"D:\a\news.mp4",
                "source_size": 100,
                "source_mtime": 1000.0,
            }
            self.assertEqual(fetch.resolve_output_dir(same_local, out_root), first_dir)

            diff_local = {
                "source_type": "local",
                "series": "本地导入",
                "title": "news",
                "source_path": r"D:\b\news.mp4",
                "source_size": 200,
                "source_mtime": 2000.0,
            }
            self.assertEqual(
                fetch.resolve_output_dir(diff_local, out_root),
                out_root / "本地导入" / "news (2)",
            )

            web_dir = out_root / "BBC" / "Report"
            web_dir.mkdir(parents=True)
            (web_dir / "meta.json").write_text(
                json.dumps({"source_type": "web", "url": "https://bbc.com/1"}),
                encoding="utf-8",
            )
            same_web = {
                "source_type": "web",
                "platform": "BBC",
                "title": "Report",
                "url": "https://bbc.com/1",
            }
            self.assertEqual(fetch.resolve_output_dir(same_web, out_root), web_dir)

            diff_web = {
                "source_type": "web",
                "platform": "BBC",
                "title": "Report",
                "url": "https://bbc.com/2",
            }
            self.assertEqual(
                fetch.resolve_output_dir(diff_web, out_root),
                out_root / "BBC" / "Report (2)",
            )

            # Issue 1: non-empty legacy folder without meta.json must NOT be reused
            legacy_dir = out_root / "本地导入" / "legacy_ep"
            legacy_dir.mkdir(parents=True)
            (legacy_dir / "audio.m4a").write_bytes(b"old-audio")
            new_local = {
                "source_type": "local",
                "series": "本地导入",
                "title": "legacy_ep",
                "source_path": r"D:\new\legacy_ep.mp4",
                "source_size": 300,
                "source_mtime": 3000.0,
            }
            self.assertEqual(
                fetch.resolve_output_dir(new_local, out_root),
                out_root / "本地导入" / "legacy_ep (2)",
            )

    def test_download_audio_ignores_incomplete_part_and_converting_files(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            out_dir = Path(tmp) / "ep"
            out_dir.mkdir()
            (out_dir / "audio.mp4.part").write_bytes(b"partial")
            (out_dir / "audio.converting.m4a").write_bytes(b"partial")

            # Ready audio detector must ignore partial/converting files
            self.assertIsNone(fetch._find_ready_audio(out_dir))

            called = []

            class FakeYDL:
                def __init__(self, opts: dict) -> None:
                    self.opts = opts

                def __enter__(self):
                    return self

                def __exit__(self, *args):
                    return False

                def extract_info(self, url: str, download: bool = False) -> dict:
                    called.append(url)
                    _ffmpeg_gen(
                        [
                            "-f",
                            "lavfi",
                            "-i",
                            "sine=frequency=440:duration=1",
                            str(out_dir / "audio.wav"),
                        ]
                    )
                    return {"title": "Fresh Title", "duration": 1.0, "extractor_key": "BBC"}

            with mock.patch("yt_dlp.YoutubeDL", FakeYDL):
                audio, title, dur = fetch.download_audio(
                    "https://www.bbc.com/news/1",
                    out_dir,
                    download_cfg={"proxy_mode": "none"},
                )

            self.assertEqual(called, ["https://www.bbc.com/news/1"])
            self.assertEqual(audio, out_dir / "audio.wav")
            self.assertEqual(title, "Fresh Title")
            self.assertGreater(dur, 0.5)

    def test_probe_local_and_prepare_local_audio_for_wav_and_mp4(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            wav_src = base / "sample.wav"
            _ffmpeg_gen(
                ["-f", "lavfi", "-i", "sine=frequency=440:duration=1", str(wav_src)]
            )

            wav_meta = fetch.probe_local(wav_src)
            self.assertEqual(wav_meta["source_type"], "local")
            self.assertEqual(wav_meta["title"], "sample")
            self.assertGreater(wav_meta["duration"], 0.5)

            wav_out = base / "out_wav"
            audio_path, title, dur = fetch.prepare_local_audio(wav_src, wav_out, wav_meta)
            self.assertEqual(audio_path, wav_out / "audio.wav")
            self.assertTrue(audio_path.is_file())
            self.assertEqual(title, "sample")
            self.assertGreater(dur, 0.5)
            meta_written = json.loads((wav_out / "meta.json").read_text(encoding="utf-8"))
            self.assertEqual(meta_written["source_type"], "local")
            self.assertEqual(meta_written["source_path"], str(wav_src.resolve()))

            mp4_src = base / "clip.mp4"
            _ffmpeg_gen(
                [
                    "-f",
                    "lavfi",
                    "-i",
                    "color=c=black:s=64x64:d=1",
                    "-f",
                    "lavfi",
                    "-i",
                    "sine=frequency=440:duration=1",
                    "-c:v",
                    "mpeg4",
                    "-c:a",
                    "aac",
                    "-shortest",
                    str(mp4_src),
                ]
            )
            mp4_meta = fetch.probe_local(mp4_src)
            mp4_out = base / "out_mp4"
            extracted, _, _ = fetch.prepare_local_audio(mp4_src, mp4_out, mp4_meta)
            self.assertEqual(extracted, mp4_out / "audio.m4a")
            self.assertTrue(extracted.is_file())
            streams = _probe_streams(extracted)
            self.assertIn("audio", streams)
            self.assertNotIn("video", streams)

            silent_mp4 = base / "no_audio.mp4"
            _ffmpeg_gen(
                [
                    "-f",
                    "lavfi",
                    "-i",
                    "color=c=black:s=64x64:d=1",
                    "-c:v",
                    "mpeg4",
                    str(silent_mp4),
                ]
            )
            with self.assertRaises(RuntimeError) as ctx:
                fetch.probe_local(silent_mp4)
            self.assertIn("不包含音轨", str(ctx.exception))

    def test_ensure_audio_file_extracts_audio_from_downloaded_video_container(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            out_dir = Path(tmp) / "ep"
            out_dir.mkdir()
            dl_mp4 = out_dir / "audio.mp4"
            _ffmpeg_gen(
                [
                    "-f",
                    "lavfi",
                    "-i",
                    "color=c=black:s=64x64:d=1",
                    "-f",
                    "lavfi",
                    "-i",
                    "sine=frequency=440:duration=1",
                    "-c:v",
                    "mpeg4",
                    "-c:a",
                    "aac",
                    "-shortest",
                    str(dl_mp4),
                ]
            )
            result = fetch.ensure_audio_file(dl_mp4, out_dir)
            self.assertEqual(result, out_dir / "audio.m4a")
            self.assertTrue(result.is_file())
            self.assertFalse(dl_mp4.exists())
            streams = _probe_streams(result)
            self.assertIn("audio", streams)
            self.assertNotIn("video", streams)

    def test_probe_passes_download_cfg_cookies_and_proxy(self) -> None:
        captured: dict = {}

        class FakeYDL:
            def __init__(self, opts: dict) -> None:
                captured.update(opts)

            def __enter__(self):
                return self

            def __exit__(self, *args):
                return False

            def extract_info(self, url: str, download: bool = False) -> dict:
                return {
                    "title": "Test Video",
                    "duration": 120,
                    "id": "abc",
                    "extractor_key": "Youtube",
                    "channel": "Demo Channel",
                }

        cfg = {
            "proxy_mode": "custom",
            "proxy_url": "http://127.0.0.1:7890",
            "bypass_cn_direct": True,
            "cookie_mode": "browser",
            "cookie_browser": "firefox",
        }
        with mock.patch("yt_dlp.YoutubeDL", FakeYDL):
            meta = fetch.probe("https://www.youtube.com/watch?v=abc", download_cfg=cfg)

        self.assertEqual(captured["proxy"], "http://127.0.0.1:7890")
        self.assertEqual(captured["cookiesfrombrowser"], ("firefox",))
        self.assertEqual(meta["platform"], "YouTube")
        self.assertEqual(meta["channel"], "Demo Channel")
        self.assertEqual(meta["source_type"], "web")

    def test_trim_audio_applies_range_and_replaces_source_audio(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            src = base / "source.wav"
            _ffmpeg_gen(
                ["-f", "lavfi", "-i", "sine=frequency=440:duration=3", str(src)]
            )
            out_dir = base / "out"
            out_dir.mkdir()
            ready = out_dir / "audio.wav"
            shutil.copy2(src, ready)

            trimmed, duration = fetch.trim_audio(ready, out_dir, 0.5, 1.5)

            self.assertEqual(trimmed, out_dir / "audio.m4a")
            self.assertTrue(trimmed.is_file())
            self.assertFalse(ready.exists())
            self.assertGreater(duration, 0.8)
            self.assertLess(duration, 1.2)

    def test_out_dir_for_appends_clip_suffix(self) -> None:
        root = Path("D:/out")
        local_meta = {
            "source_type": "local",
            "series": "本地导入",
            "title": "news",
            "clip_start": 0.0,
            "clip_end": 90.0,
        }
        self.assertEqual(
            fetch.out_dir_for(local_meta, root),
            root / "本地导入" / "news（片段 00_00-01_30）",
        )

    def test_main_pipeline_dispatches_local_source_without_yt_dlp(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            wav_src = base / "daily_news.wav"
            _ffmpeg_gen(
                ["-f", "lavfi", "-i", "sine=frequency=440:duration=1", str(wav_src)]
            )
            out_root = base / "output"
            cfg = {
                "paths": {"output_dir": str(out_root)},
                "whisper": {"model": "tiny"},
                "segment": {"max_seconds": 12.0, "start_pad": 0.2, "end_pad": 0.3},
                "deepseek": {"api_key": ""},
            }
            logs: list[str] = []
            fake_sentences = [
                {"v": 4, "index": 1, "start": 0.0, "end": 1.0, "text": "Hello world."}
            ]

            with (
                mock.patch("core.align.envelope", return_value=(None, 0.01)),
                mock.patch(
                    "core.transcribe.transcribe",
                    return_value={"segments": []},
                ),
                mock.patch(
                    "core.segment.build_sentences",
                    return_value=fake_sentences,
                ),
                mock.patch("core.segment.apply_pads"),
                mock.patch("yt_dlp.YoutubeDL", side_effect=AssertionError("yt-dlp should not run")),
            ):
                html = bilisub_main.run_pipeline(
                    str(wav_src),
                    cfg,
                    skip_translate=True,
                    log=logs.append,
                )

            self.assertTrue(html.is_file())
            self.assertTrue(any("[1/5] 读取本地媒体信息" in line for line in logs))
            self.assertTrue(any("[2/5] 提取音频" in line for line in logs))
            self.assertEqual(html.parent, out_root / "本地导入" / "daily_news")

    def test_main_pipeline_applies_clip_and_writes_clip_meta(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            wav_src = base / "daily_news.wav"
            _ffmpeg_gen(
                ["-f", "lavfi", "-i", "sine=frequency=440:duration=3", str(wav_src)]
            )
            out_root = base / "output"
            cfg = {
                "paths": {"output_dir": str(out_root)},
                "whisper": {"model": "tiny"},
                "segment": {"max_seconds": 12.0, "start_pad": 0.2, "end_pad": 0.3},
                "deepseek": {"api_key": ""},
            }
            logs: list[str] = []
            fake_sentences = [
                {"v": 4, "index": 1, "start": 0.0, "end": 1.0, "text": "Hello world."}
            ]

            with (
                mock.patch("core.align.envelope", return_value=(None, 0.01)),
                mock.patch(
                    "core.transcribe.transcribe",
                    return_value={"segments": []},
                ),
                mock.patch(
                    "core.segment.build_sentences",
                    return_value=fake_sentences,
                ),
                mock.patch("core.segment.apply_pads"),
            ):
                html = bilisub_main.run_pipeline(
                    str(wav_src),
                    cfg,
                    skip_translate=True,
                    log=logs.append,
                    clip_start=0.5,
                    clip_end=1.5,
                )

            self.assertTrue(html.is_file())
            self.assertEqual(
                html.parent,
                out_root / "本地导入" / "daily_news（片段 00_00-00_01）",
            )
            meta = json.loads((html.parent / "meta.json").read_text(encoding="utf-8"))
            self.assertEqual(meta["clip_start"], 0.5)
            self.assertEqual(meta["clip_end"], 1.5)
            self.assertGreater(meta["source_duration"], 2.5)
            self.assertGreater(meta["duration"], 0.8)
            self.assertLess(meta["duration"], 1.2)
            self.assertTrue(any("裁剪片段 00:00-00:01" in line for line in logs))


if __name__ == "__main__":
    unittest.main()
