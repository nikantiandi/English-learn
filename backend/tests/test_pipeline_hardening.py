from __future__ import annotations

import json
import math
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

import main as bilisub_main
from core import fetch, segment, transcribe, translate
from core.io_utils import atomic_write_json


def _ffmpeg_gen(args: list[str]) -> None:
    ffmpeg = shutil.which("ffmpeg")
    assert ffmpeg is not None, "ffmpeg must be installed for audio tests"
    res = subprocess.run(
        [ffmpeg, "-y", "-hide_banner", "-loglevel", "error", *args],
        capture_output=True,
        text=True,
        timeout=30,
    )
    assert res.returncode == 0, f"ffmpeg failed: {res.stderr}"


class TestBiliSubHardening(unittest.TestCase):
    def test_segment_preserves_degraded_segments_without_words(self) -> None:
        segs = [
            {
                "start": 0.0,
                "end": 2.0,
                "text": "Hello world.",
                "words": [
                    {"w": "Hello", "s": 0.0, "e": 0.8},
                    {"w": "world.", "s": 0.9, "e": 1.8},
                ],
            },
            # 模拟某个 30s 窗口词对齐降级：没有 words 字段
            {
                "start": 3.0,
                "end": 6.0,
                "text": "This fallback segment must not disappear.",
            },
            {
                "start": 7.0,
                "end": 9.0,
                "text": "Final sentence.",
                "words": [
                    {"w": "Final", "s": 7.0, "e": 7.8},
                    {"w": "sentence.", "s": 7.9, "e": 8.9},
                ],
            },
        ]
        sentences = segment.build_sentences(segs, {"max_seconds": 12.0})
        joined = " ".join(s["text"] for s in sentences)
        self.assertIn("Hello world.", joined)
        self.assertIn("This fallback segment must not disappear.", joined)
        self.assertIn("Final sentence.", joined)

    def test_translate_401_fails_fast_without_retry_storm_or_blank_cache(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cache = Path(tmp) / "translated.json"
            sents = [
                {"v": 4, "index": 1, "start": 0.0, "end": 1.0, "text": "Hello."},
                {"v": 4, "index": 2, "start": 1.0, "end": 2.0, "text": "World."},
            ]
            resp = mock.MagicMock(status_code=401, text="invalid api key")
            with mock.patch("core.translate.requests.post", return_value=resp) as post:
                with self.assertRaises(translate.FatalTranslationError):
                    translate.translate(
                        sents,
                        {
                            "base_url": "https://api.deepseek.com",
                            "model": "deepseek-chat",
                            "api_key": "bad-key",
                            "batch_size": 10,
                        },
                        cache,
                    )
            self.assertEqual(post.call_count, 1)
            self.assertFalse(cache.exists())

    def test_translate_does_not_reuse_blank_zh_cache_and_checkpoints_batches(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cache = Path(tmp) / "translated.json"
            atomic_write_json(
                cache,
                [
                    {"v": 4, "index": 1, "start": 0.0, "end": 1.0, "text": "One.", "zh": "第一句。"},
                    {"v": 4, "index": 2, "start": 1.0, "end": 2.0, "text": "Two.", "zh": ""},
                    {"v": 4, "index": 3, "start": 2.0, "end": 3.0, "text": "Three.", "zh": ""},
                ],
                indent=1,
            )

            sents = [
                {"v": 4, "index": 1, "start": 0.0, "end": 1.0, "text": "One."},
                {"v": 4, "index": 2, "start": 1.0, "end": 2.0, "text": "Two."},
                {"v": 4, "index": 3, "start": 2.0, "end": 3.0, "text": "Three."},
            ]

            call_idx = 0

            def fake_post(url, headers, json, timeout):
                nonlocal call_idx
                call_idx += 1
                self.assertEqual(url, "http://127.0.0.1:11434/v1/chat/completions")
                self.assertNotIn("Authorization", headers)
                if call_idx == 1:
                    r = mock.MagicMock(status_code=200)
                    r.json.return_value = {
                        "choices": [{"message": {"content": "1. 第二句。"}}]
                    }
                    return r
                return mock.MagicMock(status_code=401, text="expired")

            with mock.patch("core.translate.requests.post", side_effect=fake_post):
                with self.assertRaises(translate.FatalTranslationError):
                    translate.translate(
                        sents,
                        {
                            "base_url": "http://127.0.0.1:11434/v1/chat/completions",
                            "model": "qwen",
                            "api_key": "",
                            "batch_size": 1,
                        },
                        cache,
                    )

            # 第一批补译结果（"Two." -> "第二句。"）应已作为 checkpoint 原子落盘
            saved = json.loads(cache.read_text(encoding="utf-8"))
            self.assertEqual(saved[0]["zh"], "第一句。")
            self.assertEqual(saved[1]["zh"], "第二句。")
            self.assertEqual(saved[2]["zh"], "")

    def test_transcribe_recovers_from_corrupt_cache(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cache = Path(tmp) / "transcript.json"
            cache.write_text("{truncated-json", encoding="utf-8")
            audio = Path(tmp) / "audio.wav"
            audio.write_bytes(b"fake")

            fake_seg = SimpleNamespace(start=0.0, end=1.5, text="Hello again.")
            fake_info = SimpleNamespace(duration=1.5, language="en")
            fake_model = mock.MagicMock()
            fake_model.transcribe.return_value = ([fake_seg], fake_info)

            with (
                mock.patch("core.transcribe._load_model", return_value=fake_model),
                mock.patch(
                    "core.transcribe.align_words_to_audio",
                    side_effect=lambda _a, segs, _m, **_kw: segs,
                ),
            ):
                data = transcribe.transcribe(audio, {"model": "tiny"}, cache)

            self.assertEqual(data["version"], 4)
            self.assertEqual(len(data["segments"]), 1)
            self.assertEqual(data["segments"][0]["text"], "Hello again.")
            reloaded = json.loads(cache.read_text(encoding="utf-8"))
            self.assertEqual(reloaded["version"], 4)

    def test_safe_name_handles_trailing_dots_spaces_and_windows_reserved_names(self) -> None:
        sliced = fetch.safe_name("a" * 19 + " .xyz", limit=20)
        self.assertFalse(sliced.endswith(" "))
        self.assertFalse(sliced.endswith("."))
        self.assertEqual(sliced, "a" * 19)

        self.assertEqual(fetch.safe_name("CON"), "_CON")
        self.assertEqual(fetch.safe_name("nul.txt"), "_nul.txt")
        self.assertEqual(fetch.safe_name("com1"), "_com1")
        self.assertEqual(fetch.safe_name("   ...  "), "untitled")

    def test_series_override_applies_to_web_and_bilibili(self) -> None:
        root = Path("D:/out")
        web_meta = {
            "source_type": "web",
            "platform": "YouTube",
            "channel": "BBC",
            "series": "我的精听合集",
            "title": "Sample Video",
        }
        self.assertEqual(
            fetch.out_dir_for(web_meta, root),
            root / "我的精听合集" / "Sample Video",
        )
        bili_meta = {
            "source_type": "bilibili",
            "series": "自定义B站合集",
            "main": "原标题",
            "part": "EP01",
        }
        self.assertEqual(
            fetch.out_dir_for(bili_meta, root),
            root / "自定义B站合集" / "EP01",
        )

    def test_clip_subsecond_collision_does_not_double_trim_and_rejects_nan(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            wav_src = base / "clip_test.wav"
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

            with self.assertRaises(ValueError):
                bilisub_main.run_pipeline(
                    str(wav_src), cfg, skip_translate=True, clip_start=math.nan
                )
            with self.assertRaises(ValueError):
                bilisub_main.run_pipeline(
                    str(wav_src), cfg, skip_translate=True, clip_end=math.inf
                )

            fake_sentences = [
                {"v": 4, "index": 1, "start": 0.0, "end": 1.0, "text": "Hello."}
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
                html1 = bilisub_main.run_pipeline(
                    str(wav_src),
                    cfg,
                    skip_translate=True,
                    clip_start=0.5,
                    clip_end=1.5,
                )
                # 第二次用同整数秒前缀但不同起止时间 (0.0, 1.9)，必须进入新目录而非二次裁剪
                html2 = bilisub_main.run_pipeline(
                    str(wav_src),
                    cfg,
                    skip_translate=True,
                    clip_start=0.0,
                    clip_end=1.9,
                )
                # 第三次用相同 (0.5, 1.5) 应复用第一个目录
                html1_retry = bilisub_main.run_pipeline(
                    str(wav_src),
                    cfg,
                    skip_translate=True,
                    clip_start=0.5,
                    clip_end=1.5,
                )

            self.assertNotEqual(html1.parent, html2.parent)
            self.assertEqual(html1.parent, html1_retry.parent)
            meta1 = json.loads((html1.parent / "meta.json").read_text(encoding="utf-8"))
            meta2 = json.loads((html2.parent / "meta.json").read_text(encoding="utf-8"))
            self.assertGreater(meta1["duration"], 0.8)
            self.assertLess(meta1["duration"], 1.2)
            self.assertGreater(meta2["duration"], 1.7)
            self.assertLess(meta2["duration"], 2.1)

    def test_whisper_model_change_invalidates_transcript_cache(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cache = Path(tmp) / "transcript.json"
            audio = Path(tmp) / "audio.wav"
            audio.write_bytes(b"fake")

            atomic_write_json(
                cache,
                {
                    "version": 4,
                    "model": "tiny",
                    "duration": 1.5,
                    "language": "en",
                    "segments": [{"start": 0.0, "end": 1.5, "text": "Old tiny text."}],
                },
            )

            # 同模型命中缓存，不加载模型
            with mock.patch(
                "core.transcribe._load_model",
                side_effect=AssertionError("same model should reuse cache"),
            ):
                reused = transcribe.transcribe(audio, {"model": "tiny"}, cache)
            self.assertEqual(reused["segments"][0]["text"], "Old tiny text.")

            # 切换到 large-v3 必须失效缓存并重新转写
            fake_seg = SimpleNamespace(start=0.0, end=1.5, text="New large text.")
            fake_info = SimpleNamespace(duration=1.5, language="en")
            fake_model = mock.MagicMock()
            fake_model.transcribe.return_value = ([fake_seg], fake_info)

            with (
                mock.patch("core.transcribe._load_model", return_value=fake_model) as load_m,
                mock.patch(
                    "core.transcribe.align_words_to_audio",
                    side_effect=lambda _a, segs, _m, **_kw: segs,
                ),
            ):
                updated = transcribe.transcribe(audio, {"model": "large-v3"}, cache)

            self.assertEqual(load_m.call_count, 1)
            self.assertEqual(updated["model"], "large-v3")
            self.assertEqual(updated["segments"][0]["text"], "New large text.")

    def test_translation_model_change_invalidates_translated_cache(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cache = Path(tmp) / "translated.json"
            sents1 = [{"v": 4, "index": 1, "start": 0.0, "end": 1.0, "text": "Hello."}]
            resp1 = mock.MagicMock(status_code=200)
            resp1.json.return_value = {"choices": [{"message": {"content": "1. 你好（旧模型）。"}}]}

            with mock.patch("core.translate.requests.post", return_value=resp1) as post1:
                out1 = translate.translate(
                    sents1,
                    {
                        "base_url": "https://api.deepseek.com",
                        "model": "deepseek-chat",
                        "api_key": "k",
                        "batch_size": 10,
                    },
                    cache,
                )
            self.assertEqual(post1.call_count, 1)
            self.assertEqual(out1[0]["zh"], "你好（旧模型）。")

            # 同模型应直接复用缓存
            sents2 = [{"v": 4, "index": 1, "start": 0.0, "end": 1.0, "text": "Hello."}]
            with mock.patch(
                "core.translate.requests.post",
                side_effect=AssertionError("same model should reuse cache"),
            ):
                out2 = translate.translate(
                    sents2,
                    {
                        "base_url": "https://api.deepseek.com",
                        "model": "deepseek-chat",
                        "api_key": "k",
                        "batch_size": 10,
                    },
                    cache,
                )
            self.assertEqual(out2[0]["zh"], "你好（旧模型）。")

            # 切换翻译模型后必须重新调用接口
            sents3 = [{"v": 4, "index": 1, "start": 0.0, "end": 1.0, "text": "Hello."}]
            resp3 = mock.MagicMock(status_code=200)
            resp3.json.return_value = {"choices": [{"message": {"content": "1. 你好（新模型）。"}}]}
            with mock.patch("core.translate.requests.post", return_value=resp3) as post3:
                out3 = translate.translate(
                    sents3,
                    {
                        "base_url": "https://api.openai.com/v1",
                        "model": "gpt-4o-mini",
                        "api_key": "k",
                        "batch_size": 10,
                    },
                    cache,
                )
            self.assertEqual(post3.call_count, 1)
            self.assertEqual(out3[0]["zh"], "你好（新模型）。")

    def test_prepare_local_audio_atomic_copy_cleans_part_on_failure_and_preserves_pending_clip_meta(
        self,
    ):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            src = root / "sample.mp3"
            src.write_bytes(b"ID3" + b"\x00" * 1024)
            out_dir = root / "out" / "ep"
            meta = {
                "source_type": "local",
                "source_path": str(src.resolve()),
                "source_size": src.stat().st_size,
                "source_mtime": src.stat().st_mtime,
                "title": "Sample",
                "duration": 120.0,
                "has_video": False,
                "clip_start": 10.0,
                "clip_end": 30.0,
            }

            # 模拟拷贝中途失败：不能留下残缺 audio.mp3 或残留 .part
            with mock.patch("core.fetch.shutil.copyfileobj", side_effect=OSError("disk full")):
                with self.assertRaises(OSError):
                    fetch.prepare_local_audio(src, out_dir, meta)
            self.assertFalse((out_dir / "audio.mp3").exists())
            self.assertFalse((out_dir / "audio.mp3.part").exists())

            # 正常完成后 meta.json 保留 clip_start/clip_end 且标记 clip_trimmed=False
            audio, title, duration = fetch.prepare_local_audio(src, out_dir, meta)
            self.assertEqual(audio, out_dir / "audio.mp3")
            self.assertEqual(title, "Sample")
            self.assertEqual(duration, 120.0)
            saved_meta = json.loads((out_dir / "meta.json").read_text(encoding="utf-8"))
            self.assertEqual(saved_meta["clip_start"], 10.0)
            self.assertEqual(saved_meta["clip_end"], 30.0)
            self.assertIs(saved_meta["clip_trimmed"], False)
            # 重试时 resolve_output_dir 应命中同一目录，不生成 (2)
            self.assertTrue(fetch._meta_matches_source(saved_meta, meta))

    def test_yt_dlp_entry_points_reject_private_and_non_http_urls(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            out_dir = Path(tmp) / "ep"
            for bad in (
                "http://127.0.0.1:8080/video",
                "http://169.254.169.254/latest/meta-data",
                "file:///etc/passwd",
            ):
                with self.assertRaises(ValueError):
                    fetch.resolve_source(bad)
                with mock.patch(
                    "yt_dlp.YoutubeDL",
                    side_effect=AssertionError("yt-dlp must not be invoked for blocked URL"),
                ):
                    with self.assertRaises(ValueError):
                        fetch.probe(bad)
                    with self.assertRaises(ValueError):
                        fetch.download_audio(bad, out_dir)

    def test_render_phone_streams_base64_identically_across_multi_chunks(self) -> None:
        import base64
        from core import render

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            # > 192 KiB and not divisible by 3 to exercise multi-chunk boundary + final padding
            raw_audio = bytes((i * 37) % 256 for i in range(250_001))
            audio_path = root / "sample.mp3"
            audio_path.write_bytes(raw_audio)
            out_html = root / "phone.html"
            sentences = [{"index": 1, "start": 0.0, "end": 2.0, "text": "Hello", "zh": "你好"}]

            render.render_phone(sentences, "Stream Test", audio_path, out_html, duration=2.0)
            html_text = out_html.read_text(encoding="utf-8")
            expected_b64 = base64.b64encode(raw_audio).decode("ascii")
            self.assertIn(f"data:audio/mpeg;base64,{expected_b64}", html_text)

    def test_transcribe_v3_cache_checks_language_before_reuse(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cache = Path(tmp) / "transcript.json"
            audio = Path(tmp) / "audio.wav"
            audio.write_bytes(b"fake")

            atomic_write_json(
                cache,
                {
                    "version": 3,
                    "model": "tiny",
                    "duration": 1.5,
                    "language": "ja",
                    "segments": [{"start": 0.0, "end": 1.5, "text": "こんにちは"}],
                },
            )

            fake_seg = SimpleNamespace(start=0.0, end=1.5, text="Hello English.")
            fake_info = SimpleNamespace(duration=1.5, language="en")
            fake_model = mock.MagicMock()
            fake_model.transcribe.return_value = ([fake_seg], fake_info)

            with (
                mock.patch("core.transcribe._load_model", return_value=fake_model),
                mock.patch(
                    "core.transcribe.align_words_to_audio",
                    side_effect=lambda _a, segs, _m, **_kw: segs,
                ),
            ):
                data = transcribe.transcribe(
                    audio, {"model": "tiny", "language": "en"}, cache
                )
            self.assertEqual(data["language"], "en")
            self.assertEqual(data["segments"][0]["text"], "Hello English.")
            self.assertTrue(fake_model.transcribe.called)

    def test_translate_respects_retry_after_header(self) -> None:
        self.assertEqual(translate._parse_retry_after({"Retry-After": "5"}), 5.0)
        self.assertEqual(translate._parse_retry_after({"retry-after": "999"}), 60.0)
        self.assertIsNone(translate._parse_retry_after({}))

        fake_429 = SimpleNamespace(status_code=429, text="rate limited", headers={"Retry-After": "7"})
        fake_200 = SimpleNamespace(
            status_code=200,
            text='{"choices":[{"message":{"content":"1. 你好"}}]}',
            headers={},
            json=lambda: {"choices": [{"message": {"content": "1. 你好"}}]},
        )
        slept: list[float] = []
        with (
            mock.patch("core.translate.requests.post", side_effect=[fake_429, fake_200]),
            mock.patch("core.translate.time.sleep", side_effect=lambda s: slept.append(s)),
        ):
            out = translate._translate_batch(
                [{"text": "Hello"}],
                [],
                {"base_url": "https://api.example.com/v1", "model": "test", "api_key": "k"},
            )
        self.assertEqual(out, ["你好"])
        self.assertEqual(slept, [7.0])


if __name__ == "__main__":
    unittest.main()
