from __future__ import annotations

import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from types import ModuleType, SimpleNamespace
from unittest import mock

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from core import align, fetch, segment, transcribe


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


def _fake_faster_whisper_vad(fake_timestamps: list[dict]):
    """在未安装 faster-whisper 的精简 CI 环境中注入伪造的 faster_whisper.vad 模块。"""
    fake_get_ts = mock.Mock(return_value=fake_timestamps)
    fake_vad_mod = ModuleType("faster_whisper.vad")
    fake_vad_mod.VadOptions = lambda **kwargs: SimpleNamespace(**kwargs)
    fake_vad_mod.get_speech_timestamps = fake_get_ts
    fake_pkg = ModuleType("faster_whisper")
    fake_pkg.vad = fake_vad_mod
    return (
        mock.patch.dict(
            sys.modules,
            {
                "faster_whisper": fake_pkg,
                "faster_whisper.vad": fake_vad_mod,
            },
        ),
        fake_get_ts,
    )


class TestAudioExtractionAndAlign(unittest.TestCase):
    def test_extract_audio_uses_lossless_stream_copy_for_aac_video(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            src = base / "video_aac.mp4"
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
                    str(src),
                ]
            )
            dst = base / "audio.m4a"

            ffmpeg_calls: list[list[str]] = []
            real_run = subprocess.run

            def spy_run(cmd, *args, **kwargs):
                if isinstance(cmd, list) and cmd and "ffmpeg" in Path(cmd[0]).name.lower():
                    ffmpeg_calls.append(list(cmd))
                return real_run(cmd, *args, **kwargs)

            with mock.patch("core.fetch.subprocess.run", side_effect=spy_run):
                out = fetch._extract_audio_with_ffmpeg(src, dst)

            self.assertEqual(out, dst)
            self.assertTrue(dst.is_file())
            self.assertEqual(len(ffmpeg_calls), 1)
            self.assertIn("copy", ffmpeg_calls[0])
            dur, has_audio, has_video = fetch._probe_media_streams(dst)
            self.assertTrue(has_audio)
            self.assertFalse(has_video)
            self.assertGreater(dur, 0.5)

    def test_extract_audio_encodes_non_aac_video_to_m4a(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            src = base / "video_pcm.mkv"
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
                    "pcm_s16le",
                    "-shortest",
                    str(src),
                ]
            )
            dst = base / "audio.m4a"
            out = fetch._extract_audio_with_ffmpeg(src, dst)
            self.assertEqual(out, dst)
            self.assertTrue(dst.is_file())
            self.assertEqual(fetch._probe_audio_codec(dst), "aac")

    def test_build_ydl_opts_enables_concurrent_fragment_downloads(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            opts = fetch.build_ydl_opts(
                "https://www.youtube.com/watch?v=demo",
                {"proxy_mode": "none"},
                for_download=True,
                out_dir=Path(tmp),
            )
            self.assertGreaterEqual(int(opts.get("concurrent_fragment_downloads", 0)), 2)

    def test_envelope_from_pcm_and_vectorized_valley(self) -> None:
        sr = 16000
        t = np.arange(sr * 2, dtype=np.float32) / sr
        pcm = 0.2 * np.sin(2 * np.pi * 440 * t)
        # 在 1.00s - 1.20s 之间制造明显静音谷底
        pcm[int(1.00 * sr) : int(1.20 * sr)] = 0.0
        rms, hop = align.envelope_from_pcm(pcm, sr=sr, hop=0.01)
        self.assertIsNotNone(rms)
        assert rms is not None
        self.assertEqual(len(rms), 200)

        valley = align.find_valley(rms, hop, 0.80, 1.40, target_s=1.10)
        self.assertGreaterEqual(valley, 1.00)
        self.assertLessEqual(valley, 1.20)

        min_e = align.min_boundary_rms(rms, hop, 0.95, 1.25)
        self.assertLess(min_e, 1e-4)


class TestTranscribeOptimization(unittest.TestCase):
    def test_extract_words_merges_hyphens_decimals_domains_without_spaces(self) -> None:
        fake_seg = SimpleNamespace(
            words=[
                SimpleNamespace(word=" Coca", start=1.0, end=1.3),
                SimpleNamespace(word="-Cola", start=1.3, end=1.6),
                SimpleNamespace(word=".", start=1.6, end=1.9),
                SimpleNamespace(word=" 500", start=2.0, end=2.3),
                SimpleNamespace(word=",000,", start=2.3, end=2.6),
                SimpleNamespace(word=" 2", start=2.7, end=2.9),
                SimpleNamespace(word=".5", start=2.9, end=3.1),
                SimpleNamespace(word=" bbclearningenglish", start=3.2, end=3.8),
                SimpleNamespace(word=".com.", start=3.8, end=4.1),
            ]
        )
        words = transcribe._extract_words_from_segment(
            fake_seg, rms=None, hop=0.01, thr_low=0.002, thr_high=0.01
        )
        self.assertEqual(
            [w["w"] for w in words],
            ["Coca-Cola.", "500,000,", "2.5", "bbclearningenglish.com."],
        )
        # 句末独立标点 "." 不应拉长 "Coca-Cola." 的语音结束时间
        self.assertEqual(words[0]["e"], 1.6)

    def test_clean_overlap_dups_trims_text_and_syncs_words(self) -> None:
        segs = [
            {
                "start": 10.0,
                "end": 12.0,
                "text": "in your podcast app",
                "words": [
                    {"w": "in", "s": 10.0, "e": 10.4},
                    {"w": "your", "s": 10.4, "e": 10.8},
                    {"w": "podcast", "s": 10.8, "e": 11.5},
                    {"w": "app", "s": 11.5, "e": 12.0},
                ],
            },
            {
                "start": 11.9,
                "end": 14.0,
                "text": "app to find more.",
                "words": [
                    {"w": "app", "s": 11.9, "e": 12.1},
                    {"w": "to", "s": 12.1, "e": 12.4},
                    {"w": "find", "s": 12.4, "e": 13.0},
                    {"w": "more.", "s": 13.0, "e": 14.0},
                ],
            },
            # 边界回显末词（完全落在前段尾部），应直接丢弃
            {
                "start": 13.9,
                "end": 14.1,
                "text": "more.",
                "words": [{"w": "more.", "s": 13.9, "e": 14.1}],
            },
        ]
        cleaned = transcribe.clean_overlap_dups(segs)
        self.assertEqual(len(cleaned), 2)
        self.assertEqual(cleaned[1]["text"], "to find more.")
        self.assertEqual([w["w"] for w in cleaned[1]["words"]], ["to", "find", "more."])
        self.assertEqual(cleaned[1]["start"], 12.1)

    def test_plan_transcription_clips_preserves_long_pauses_and_splits_long_spans(self) -> None:
        sr = 16000
        pcm = np.zeros(sr * 40, dtype=np.float32)
        rms = np.full(4000, 0.05, dtype=np.float32)
        # 在 20.0s-20.5s 放一个静音谷底
        rms[2000:2050] = 0.0005

        fake_vad = [
            {"start": 0, "end": int(3.2 * sr)},
            # 2.5s 间隔（广告/音乐转场），不应与前段合并
            {"start": int(5.7 * sr), "end": int(39.0 * sr)},
        ]
        patch_vad, mock_get_ts = _fake_faster_whisper_vad(fake_vad)
        with patch_vad:
            clips = transcribe._plan_transcription_clips(
                pcm, rms, 0.01, 0.002, 0.01, max_chunk=27.5, max_merge_gap=0.90
            )
        mock_get_ts.assert_called_once()

        # 第一段保持独立 [0, 3.2]
        self.assertEqual(clips[0]["start"], 0.0)
        self.assertAlmostEqual(clips[0]["end"], 3.2, places=2)
        # 第二段 33.3s > 27.5s，应在 20.0-20.5s 的谷底处切开为两段
        self.assertGreaterEqual(len(clips), 3)
        self.assertAlmostEqual(clips[1]["start"], 5.7, places=2)
        self.assertGreaterEqual(clips[1]["end"], 20.0)
        self.assertLessEqual(clips[1]["end"], 20.55)
        self.assertAlmostEqual(clips[2]["start"], clips[1]["end"], places=3)

    def test_find_uncovered_speech_gaps_recovers_missed_region(self) -> None:
        sr = 16000
        pcm = np.zeros(sr * 15, dtype=np.float32)
        rms = np.full(1500, 0.0005, dtype=np.float32)
        # 4.0s - 9.0s 是未被覆盖的活跃语音区
        rms[400:900] = 0.08
        segs = [
            {"start": 0.0, "end": 3.0, "text": "Intro."},
            {"start": 10.5, "end": 14.0, "text": "Outro."},
        ]
        fake_sub_vad = [{"start": int(0.8 * sr), "end": int(4.5 * sr)}]
        patch_vad, mock_get_ts = _fake_faster_whisper_vad(fake_sub_vad)
        with patch_vad:
            gaps = transcribe._find_uncovered_speech_gaps(
                segs, pcm, 15.0, rms, 0.01, 0.002, 0.01
            )
        mock_get_ts.assert_called_once()
        self.assertEqual(len(gaps), 1)
        self.assertGreaterEqual(gaps[0]["start"], 3.0)
        self.assertLessEqual(gaps[0]["end"], 10.5)

    def test_hallucination_filter_drops_music_and_short_recovery_thank_you(self) -> None:
        music_seg = SimpleNamespace(text="Music", no_speech_prob=0.1, avg_logprob=-0.2)
        self.assertTrue(transcribe._is_hallucination_segment(music_seg, []))

        ty_seg = SimpleNamespace(
            text="Thank you.", start=10.0, end=10.6, no_speech_prob=0.1, avg_logprob=-0.2
        )
        ty_words = [{"w": "Thank", "s": 10.0, "e": 10.3}, {"w": "you.", "s": 10.3, "e": 10.6}]
        # 正常主转写中保留真实 "Thank you."
        self.assertFalse(transcribe._is_hallucination_segment(ty_seg, ty_words, in_recovery=False))
        # 漏句补录里的短音乐幻觉 "Thank you." 被过滤
        self.assertTrue(transcribe._is_hallucination_segment(ty_seg, ty_words, in_recovery=True))

    def test_can_reuse_transcript_cache_checks_model_and_language(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cache = Path(tmp) / "transcript.json"
            cache.write_text(
                json.dumps(
                    {
                        "version": 4,
                        "model": "large-v3",
                        "language": "en",
                        "segments": [{"start": 0.0, "end": 1.0, "text": "Hi."}],
                    }
                ),
                encoding="utf-8",
            )
            self.assertTrue(
                transcribe.can_reuse_transcript_cache(
                    cache, {"model": "large-v3", "language": "en"}
                )
            )
            self.assertFalse(
                transcribe.can_reuse_transcript_cache(
                    cache, {"model": "medium", "language": "en"}
                )
            )
            self.assertFalse(
                transcribe.can_reuse_transcript_cache(
                    cache, {"model": "large-v3", "language": "ja"}
                )
            )


class TestSentenceSegmentation(unittest.TestCase):
    def test_merges_mid_sentence_proper_nouns_and_acronyms(self) -> None:
        segs = [
            {
                "start": 0.0,
                "end": 2.0,
                "text": "Hello and welcome to 6 Minute English from BBC",
                "words": [
                    {"w": "Hello", "s": 0.0, "e": 0.3},
                    {"w": "and", "s": 0.3, "e": 0.5},
                    {"w": "welcome", "s": 0.5, "e": 0.9},
                    {"w": "to", "s": 0.9, "e": 1.0},
                    {"w": "6", "s": 1.0, "e": 1.1},
                    {"w": "Minute", "s": 1.1, "e": 1.4},
                    {"w": "English", "s": 1.4, "e": 1.7},
                    {"w": "from", "s": 1.7, "e": 1.85},
                    {"w": "BBC", "s": 1.85, "e": 2.0},
                ],
            },
            {
                "start": 2.02,
                "end": 2.8,
                "text": "Learning English.",
                "words": [
                    {"w": "Learning", "s": 2.02, "e": 2.4},
                    {"w": "English.", "s": 2.4, "e": 2.8},
                ],
            },
            {
                "start": 4.0,
                "end": 6.0,
                "text": "Could we drink more Vietnamese",
                "words": [
                    {"w": "Could", "s": 4.0, "e": 4.4},
                    {"w": "we", "s": 4.4, "e": 4.6},
                    {"w": "drink", "s": 4.6, "e": 5.0},
                    {"w": "more", "s": 5.0, "e": 5.4},
                    {"w": "Vietnamese", "s": 5.4, "e": 6.0},
                ],
            },
            {
                "start": 6.05,
                "end": 6.9,
                "text": "Robusta coffee?",
                "words": [
                    {"w": "Robusta", "s": 6.05, "e": 6.5},
                    {"w": "coffee?", "s": 6.5, "e": 6.9},
                ],
            },
        ]
        sents = segment.build_sentences(segs, {"max_seconds": 12.0})
        self.assertEqual(
            [s["text"] for s in sents],
            [
                "Hello and welcome to 6 Minute English from BBC Learning English.",
                "Could we drink more Vietnamese Robusta coffee?",
            ],
        )

    def test_merges_comma_clause_across_breath_pause_and_heals_spurious_period(self) -> None:
        segs = [
            {
                "start": 0.0,
                "end": 3.0,
                "text": "Vietnam is big, after Brazil,",
                "words": [
                    {"w": "Vietnam", "s": 0.0, "e": 0.8},
                    {"w": "is", "s": 0.8, "e": 1.0},
                    {"w": "big,", "s": 1.0, "e": 1.6},
                    {"w": "after", "s": 1.7, "e": 2.2},
                    {"w": "Brazil,", "s": 2.2, "e": 3.0},
                ],
            },
            {
                "start": 4.1,
                "end": 6.0,
                "text": "but they export Robusta.",
                "words": [
                    {"w": "but", "s": 4.1, "e": 4.4},
                    {"w": "they", "s": 4.4, "e": 4.7},
                    {"w": "export", "s": 4.7, "e": 5.3},
                    {"w": "Robusta.", "s": 5.3, "e": 6.0},
                ],
            },
            {
                "start": 7.0,
                "end": 9.0,
                "text": "Stock up for all.",
                "words": [
                    {"w": "Stock", "s": 7.0, "e": 7.5},
                    {"w": "up", "s": 7.5, "e": 7.8},
                    {"w": "for", "s": 7.8, "e": 8.2},
                    {"w": "all.", "s": 8.2, "e": 9.0},
                ],
            },
            {
                "start": 9.1,
                "end": 10.5,
                "text": "your family fiestas.",
                "words": [
                    {"w": "your", "s": 9.1, "e": 9.5},
                    {"w": "family", "s": 9.5, "e": 10.0},
                    {"w": "fiestas.", "s": 10.0, "e": 10.5},
                ],
            },
            {
                "start": 12.0,
                "end": 14.0,
                "text": "The point is that.",
                "words": [
                    {"w": "The", "s": 12.0, "e": 12.4},
                    {"w": "point", "s": 12.4, "e": 13.0},
                    {"w": "is", "s": 13.0, "e": 13.4},
                    {"w": "that.", "s": 13.4, "e": 14.0},
                ],
            },
            {
                "start": 14.1,
                "end": 16.0,
                "text": "Climate change matters.",
                "words": [
                    {"w": "Climate", "s": 14.1, "e": 14.8},
                    {"w": "change", "s": 14.8, "e": 15.4},
                    {"w": "matters.", "s": 15.4, "e": 16.0},
                ],
            },
        ]
        sents = segment.build_sentences(segs, {"max_seconds": 12.0})
        self.assertEqual(
            [s["text"] for s in sents],
            [
                "Vietnam is big, after Brazil, but they export Robusta.",
                "Stock up for all your family fiestas.",
                "The point is that Climate change matters.",
            ],
        )

    def test_ends_sentence_handles_abbrevs_numbers_options_ellipses_acronyms(self) -> None:
        self.assertFalse(segment._ends_sentence("1.", "First"))
        self.assertFalse(segment._ends_sentence("a.", "500,000,"))
        self.assertFalse(segment._ends_sentence("Dr.", "Smith"))
        self.assertFalse(segment._ends_sentence("Inc.", "announced"))
        self.assertFalse(segment._ends_sentence("Well...", "what"))
        self.assertFalse(segment._ends_sentence("U.S.A.", "is"))
        self.assertTrue(segment._ends_sentence("U.S.A.", "Then"))
        self.assertTrue(segment._ends_sentence("world.", "Next"))

    def test_splits_unpunctuated_long_pause_and_preserves_vocab_list(self) -> None:
        segs = [
            {
                "start": 0.0,
                "end": 5.5,
                "text": "Function work effectively Erratic unpredictable weather",
                "words": [
                    {"w": "Function", "s": 0.0, "e": 0.6},
                    {"w": "work", "s": 0.65, "e": 1.0},
                    {"w": "effectively", "s": 1.05, "e": 1.8},
                    # 1.6s 明显停顿但无句号
                    {"w": "Erratic", "s": 3.4, "e": 4.0},
                    {"w": "unpredictable", "s": 4.05, "e": 4.8},
                    {"w": "weather", "s": 4.85, "e": 5.5},
                ],
            }
        ]
        sents = segment.build_sentences(segs, {"max_seconds": 12.0})
        self.assertEqual(
            [s["text"] for s in sents],
            ["Function work effectively", "Erratic unpredictable weather"],
        )

        # 词表朗读区：两词之间有 0.9s 停顿且无标点，不应误并
        vocab_segs = [
            {
                "start": 0.0,
                "end": 0.7,
                "text": "Function",
                "words": [{"w": "Function", "s": 0.0, "e": 0.7}],
            },
            {
                "start": 1.6,
                "end": 2.3,
                "text": "Erratic",
                "words": [{"w": "Erratic", "s": 1.6, "e": 2.3}],
            },
        ]
        vocab_sents = segment.build_sentences(vocab_segs, {"max_seconds": 12.0})
        self.assertEqual([s["text"] for s in vocab_sents], ["Function", "Erratic"])


if __name__ == "__main__":
    unittest.main()
