"""Whisper 批量高召回转写 + 集成词级时间戳 + 漏句自动补录。

设计原则：
1. 优先通过停顿感知的「Silero VAD + 能量包络融合分片」将音频切分为自然停顿边界的
   <=27.5s 连续片段（绝不在 >=0.9s 停顿/广告转场/词表朗读间隙处强行拼接），从根源消除
   Whisper large-v3 遇到音乐或转场时提前输出 <|endoftext|> 导致的大段漏句；
2. 复用 faster-whisper 1.2+ 的 BatchedInferencePipeline（without_timestamps=True +
   word_timestamps=True），在单次批量编码内同时完成解码与词级强制对齐，省去二次全音频
   encoder 计算并充分利用 GPU/CPU 并行吞吐（速度较串行滑窗提升 2~3 倍）；
3. 对高压缩比/低置信度可疑片段自动回退到多温度解码，并在主转写后自动扫描全片未被覆盖的
   活跃语音空洞做一次批量漏句补录，保证极高召回率；
4. 若缓存里已有旧版 version=3 转写结果，只补跑词级对齐即可升级到 version=4；若模型对象
   不支持批量管线或显式关闭 batched，则平滑回退到串行转写 + 后置对齐路径。
"""
from __future__ import annotations

import difflib
import gc
import json
import os
import re
import shutil
from pathlib import Path

import numpy as np

from core import align as audio_align
from core.io_utils import atomic_write_json

_APPEND_PUNCT = set(".,?!;:)]}\"'”’…")
_PREPEND_PUNCT = set("([{\"'“‘$£€")

_HALLUCINATION_EXACT = frozenset(
    {
        "music",
        "[music]",
        "(music)",
        "♪",
        "♪♪",
        "♫",
        "[applause]",
        "(applause)",
        "[laughter]",
        "(laughter)",
        "[silence]",
        "(silence)",
        "[blank_audio]",
        "(blank audio)",
    }
)

_RECOVERY_HALLUCINATION_PHRASES = frozenset(
    {
        "thank you",
        "thanks for watching",
        "thank you for watching",
        "thanks for listening",
        "thank you for listening",
        "please subscribe",
        "subscribe",
        "bye",
        "bye-bye",
        "you",
    }
)


from core.av_compat import patch_av as _shared_patch_av


def _patch_av() -> None:
    _shared_patch_av()


def _prepare_cuda() -> None:
    """ctranslate2 用 LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR 加载依赖，只认自身包目录。
    因此把 nvidia-cublas / nvidia-cudnn 的 DLL 原子复制到 ctranslate2/ 下，
    逐个检查避免部分复制遗漏，且绝不往 python.exe 目录（Scripts）重复复制。"""
    if os.name != "nt":
        return
    try:
        import ctranslate2

        ct_dir = Path(ctranslate2.__file__).resolve().parent
        site_pkgs = ct_dir.parent
        for sub in ("cublas/bin", "cudnn/bin"):
            src = site_pkgs / "nvidia" / sub
            if not src.is_dir():
                continue
            for dll in src.glob("*.dll"):
                dst = ct_dir / dll.name
                if dst.exists():
                    continue
                tmp = ct_dir / f".{dll.name}.{os.getpid()}.tmp"
                try:
                    shutil.copy2(dll, tmp)
                    os.replace(tmp, dst)
                except Exception:  # noqa: BLE001
                    try:
                        tmp.unlink(missing_ok=True)
                    except OSError:
                        pass
    except Exception:  # noqa: BLE001
        pass


def _resolve_download_root(cfg: dict) -> str | None:
    root = cfg.get("download_root")
    if not root:
        return None
    path = Path(str(root).strip())
    if not path.is_absolute():
        path = (Path(__file__).resolve().parents[1] / path).resolve()
    return str(path)


def _has_cuda_device() -> bool:
    try:
        import ctranslate2

        return int(ctranslate2.get_cuda_device_count()) > 0
    except Exception:  # noqa: BLE001
        return False


def _resolve_model(cfg: dict) -> tuple[str, bool]:
    """本地已有模型快照就直接用，避免每次启动都向 HF 校验版本（无网即失败）。"""
    name = str(cfg["model"])
    root = _resolve_download_root(cfg)
    if root:
        snap = Path(root) / f"models--Systran--faster-whisper-{name}" / "snapshots"
        if snap.is_dir():
            for d in sorted(snap.iterdir(), key=lambda p: p.stat().st_mtime, reverse=True):
                if (d / "model.bin").exists():
                    return str(d), True
    return name, False


_MODEL_CACHE_ENABLED = False
_CACHED_MODEL_KEY: tuple[str, str, str, str | None, bool] | None = None
_CACHED_MODEL = None


def set_model_cache_enabled(enabled: bool) -> None:
    """启用或关闭进程内 Whisper 模型热缓存（常驻 Worker 模式开启）。"""
    global _MODEL_CACHE_ENABLED
    _MODEL_CACHE_ENABLED = bool(enabled)
    if not _MODEL_CACHE_ENABLED:
        unload_cached_model()


def has_cached_model() -> bool:
    return _CACHED_MODEL is not None


def unload_cached_model() -> bool:
    """释放常驻缓存的 Whisper 模型，及时归还显存与内存。"""
    global _CACHED_MODEL_KEY, _CACHED_MODEL
    had_model = _CACHED_MODEL is not None
    _CACHED_MODEL_KEY = None
    _CACHED_MODEL = None
    if had_model:
        gc.collect()
    return had_model


def _load_model(cfg: dict):
    global _CACHED_MODEL_KEY, _CACHED_MODEL
    _patch_av()
    requested_device = str(cfg.get("device") or "auto").strip().lower()
    requested_compute = str(cfg.get("compute_type") or "auto").strip().lower()
    download_root = _resolve_download_root(cfg)
    model_ref, local = _resolve_model(cfg)
    cache_key = (model_ref, requested_device, requested_compute, download_root, local)

    if _MODEL_CACHE_ENABLED and _CACHED_MODEL is not None:
        if _CACHED_MODEL_KEY == cache_key:
            print(f"  [热启动] 复用已加载模型 {cfg['model']}")
            return _CACHED_MODEL
        unload_cached_model()

    use_cuda = False
    if requested_device == "auto":
        _prepare_cuda()
        use_cuda = _has_cuda_device()
        if not use_cuda:
            print("  未检测到可用 CUDA GPU，自动切换为 CPU (int8) 转写 ...")
    elif requested_device.startswith("cuda"):
        _prepare_cuda()
        use_cuda = True

    from faster_whisper import WhisperModel

    print(f"  加载模型 {cfg['model']}（首次运行会下载，约 3GB）...")

    if use_cuda:
        cuda_device = "cuda" if requested_device == "auto" else requested_device
        cuda_compute = (
            "float16" if requested_compute in ("", "auto") else requested_compute
        )
        try:
            model = WhisperModel(
                model_ref,
                device=cuda_device,
                compute_type=cuda_compute,
                download_root=download_root,
                local_files_only=local,
            )
        except Exception as err:  # noqa: BLE001
            print(f"  [降级] CUDA 初始化失败，已自动切换为 CPU (int8)：{err}")
            model = WhisperModel(
                model_ref,
                device="cpu",
                compute_type="int8",
                download_root=download_root,
                local_files_only=local,
            )
    else:
        cpu_device = "cpu" if requested_device == "auto" else requested_device
        cpu_compute = (
            "int8"
            if requested_compute in ("", "auto", "float16")
            else requested_compute
        )
        model = WhisperModel(
            model_ref,
            device=cpu_device,
            compute_type=cpu_compute,
            download_root=download_root,
            local_files_only=local,
        )

    if _MODEL_CACHE_ENABLED:
        _CACHED_MODEL_KEY = cache_key
        _CACHED_MODEL = model
    return model


def _norm_words(text: str) -> list[str]:
    return re.findall(r"[a-z0-9']+", text.lower())


def _long_gaps(rms, hop: float, thr: float, a: float, b: float, gap: float = 0.7) -> int:
    """统计 [a, b) 内长度 >= gap 的静音段个数。"""
    i0 = max(0, int(a / hop))
    i1 = min(len(rms), int(b / hop))
    n = 0
    j = i0
    while j < i1:
        if rms[j] <= thr:
            k = j
            while k + 1 < i1 and rms[k + 1] <= thr:
                k += 1
            if (k + 1 - j) * hop >= gap:
                n += 1
            j = k + 1
        else:
            j += 1
    return n


def _needs_repair(seg: dict, rms, hop: float, thr: float) -> bool:
    """判断一个片段是否"疑似把多个互不相关的短语并成了一条"。"""
    dur = float(seg["end"]) - float(seg["start"])
    if dur < 2.5:
        return False
    text = str(seg["text"]).strip()
    if len(text.split()) < 5:
        return False
    if re.search(r"[.?!][\"')\]]*$", text):
        return False
    return _long_gaps(rms, hop, thr, float(seg["start"]), float(seg["end"])) >= 2


def _repair(
    audio_path: Path,
    segs: list[dict],
    model,
    cfg: dict,
    rms,
    hop: float,
    thr: float,
    *,
    pcm=None,
) -> tuple[list[dict], int]:
    """把可疑片段连带上文一起重转，用更细的边界替换原片段。"""
    from faster_whisper.audio import decode_audio

    flags = [_needs_repair(s, rms, hop, thr) for s in segs]
    if not any(flags):
        return segs, 0

    if pcm is None:
        _patch_av()
        pcm = decode_audio(str(audio_path), sampling_rate=16000)
    n = len(segs)
    repl: dict[int, list[dict]] = {}

    for i in range(n):
        if not flags[i]:
            continue
        seg = segs[i]
        parts = None
        for lead in (1, 2, 3):
            lo = max(0, i - lead)
            a = float(segs[lo]["start"])
            b = float(seg["end"]) + 0.3
            clip = pcm[int(a * 16000) : int(b * 16000)]
            if clip.size < 3200:
                continue
            sub, _ = model.transcribe(
                clip,
                language=cfg.get("language", "en"),
                beam_size=int(cfg.get("beam_size", 5)),
                vad_filter=False,
                word_timestamps=False,
                condition_on_previous_text=False,
            )
            cand = []
            for x in sub:
                t = (x.text or "").strip()
                if not t:
                    continue
                cand.append(
                    {
                        "start": round(a + float(x.start), 3),
                        "end": round(a + float(x.end), 3),
                        "text": t,
                    }
                )
            keep = [
                p
                for p in cand
                if (p["start"] + p["end"]) / 2.0 >= float(seg["start"])
                and p["start"] < float(seg["end"]) - 0.05
            ]
            if len(keep) > 1:
                joined = " ".join(p["text"] for p in keep)
                ratio = difflib.SequenceMatcher(
                    None, _norm_words(seg["text"]), _norm_words(joined)
                ).ratio()
                covered = (
                    keep[0]["start"] - float(seg["start"]) <= 1.0
                    and float(seg["end"]) - keep[-1]["end"] <= 1.5
                )
                if ratio >= 0.75 and covered:
                    parts = keep
                    break
        if parts:
            repl[i] = parts

    if not repl:
        return segs, 0

    out: list[dict] = []
    for i, seg in enumerate(segs):
        if i in repl:
            out.extend(repl[i])
        else:
            out.append(seg)
    return out, len(repl)


def clean_overlap_dups(segs: list[dict]) -> list[dict]:
    """清理相邻分片边界处偶发的重复词（如 '...podcast app' + 'app to find...'）。

    仅在时间紧贴/重叠且后段剥除重复词后仍有正文时触发，同时保持 words 词级时间戳同步，
    不会误删词表区独立重复词条。
    """
    out: list[dict] = []
    for seg in segs:
        text = str(seg.get("text", "")).strip()
        if not text:
            continue
        cur = dict(seg)
        cur["start"] = round(float(seg["start"]), 3)
        cur["end"] = round(float(seg["end"]), 3)
        cur["text"] = text
        if isinstance(seg.get("words"), list):
            cur["words"] = [dict(w) for w in seg["words"]]

        if out:
            prev = out[-1]
            if cur["start"] <= prev["end"] + 0.15:
                prev_raw = prev["text"].split()
                cur_raw = cur["text"].split()
                prev_norm = [re.sub(r"[^a-z0-9']+", "", w.lower()) for w in prev_raw]
                cur_norm = [re.sub(r"[^a-z0-9']+", "", w.lower()) for w in cur_raw]

                # 若整段完全被前段尾部覆盖（如漏句补录在边界回显了上段末词），直接丢弃
                if (
                    len(cur_norm) <= 3
                    and len(prev_norm) >= len(cur_norm)
                    and prev_norm[-len(cur_norm) :] == cur_norm
                    and all(cur_norm)
                    and cur["end"] <= prev["end"] + 0.25
                ):
                    continue

                max_k = min(8, len(prev_norm), len(cur_norm) - 1)
                strip_k = 0
                for k in range(max_k, 0, -1):
                    if prev_norm[-k:] == cur_norm[:k] and all(cur_norm[:k]):
                        if k >= 2 or cur["start"] <= prev["end"] + 0.05:
                            strip_k = k
                            break
                if strip_k > 0:
                    cur["text"] = " ".join(cur_raw[strip_k:]).strip()
                    if not cur["text"]:
                        continue
                    cur_words = cur.get("words")
                    if isinstance(cur_words, list) and len(cur_words) > strip_k:
                        trimmed_words = cur_words[strip_k:]
                        cur["words"] = trimmed_words
                        cur["start"] = round(float(trimmed_words[0]["s"]), 3)
                        if cur["end"] < cur["start"]:
                            cur["end"] = round(cur["start"] + 0.05, 3)
        out.append(cur)
    return out


def _collapse_segment_tokens(
    raw_items: list[dict], win_start: float
) -> list[dict]:
    """把 find_alignment 输出的标点/连字符碎片挂回词上，但不让标点拉长前词的结束时间。"""
    words: list[dict] = []
    pending_prefix = ""

    for item in raw_items:
        piece = str(item.get("word", ""))
        stripped = piece.strip()
        if not stripped:
            continue
        s = round(win_start + float(item["start"]), 3)
        e = round(win_start + float(item["end"]), 3)
        if e < s:
            e = s

        # 纯前置标点（引号、左括号、货币符号）挂到下一个词
        if all(ch in _PREPEND_PUNCT for ch in stripped) and not any(
            ch in _APPEND_PUNCT for ch in stripped
        ):
            pending_prefix += stripped
            continue

        # 纯后置标点（. , ? ! ; : 等）只拼接文本，不覆盖前词的真实语音结束点
        if all(ch in _APPEND_PUNCT for ch in stripped):
            if words:
                words[-1]["w"] += stripped
                # 偶发前词被对齐成 0ms 时，补一点最小持续时间避免丢尾音
                if words[-1]["e"] <= words[-1]["s"] and e > words[-1]["s"]:
                    words[-1]["e"] = round(min(e, words[-1]["s"] + 0.15), 3)
            else:
                pending_prefix += stripped
            continue

        # 无前导空格的续接片段（如连字符词、缩写后缀）合并到前词并延伸结束时间
        if not piece[0].isspace() and words and not pending_prefix:
            words[-1]["w"] += stripped
            if e > words[-1]["e"]:
                words[-1]["e"] = e
            continue

        word_text = (pending_prefix + stripped) if pending_prefix else stripped
        pending_prefix = ""
        words.append({"w": word_text, "s": s, "e": e})

    if pending_prefix and words:
        words[-1]["w"] += pending_prefix

    return words


def align_words_to_audio(
    audio_path: Path,
    segs: list[dict],
    model,
    language: str = "en",
    rms=None,
    hop: float = 0.01,
    pcm=None,
) -> list[dict]:
    """用 WhisperModel.find_alignment() 为解码后的片段补齐真实词级时间戳。"""
    if not segs:
        return segs

    from faster_whisper.audio import decode_audio, pad_or_trim
    from faster_whisper.tokenizer import Tokenizer

    if pcm is None:
        _patch_av()
        pcm = decode_audio(str(audio_path), sampling_rate=16000)
    total_dur = len(pcm) / 16000.0
    tokenizer = Tokenizer(
        model.hf_tokenizer,
        model.model.is_multilingual,
        task="transcribe",
        language=language,
    )
    thr_low, thr_high = audio_align.speech_thresholds(rms) if rms is not None else (0.002, 0.01)
    nb_max_frames = model.feature_extractor.nb_max_frames

    out: list[dict] = []
    i = 0
    n = len(segs)

    while i < n:
        win_start = max(0.0, float(segs[i]["start"]) - 0.4)
        j = i
        word_budget = len(segs[i]["text"].split())
        while j + 1 < n:
            nxt_end = min(total_dur, float(segs[j + 1]["end"]) + 0.4)
            nxt_words = len(segs[j + 1]["text"].split())
            if nxt_end - win_start > 28.5 or word_budget + nxt_words > 140:
                break
            j += 1
            word_budget += nxt_words

        raw_win_end = min(total_dur, float(segs[j]["end"]) + 0.4)
        win_end = min(total_dur, max(win_start + 0.5, min(raw_win_end, win_start + 29.5)))
        batch = segs[i : j + 1]

        clip = pcm[int(win_start * 16000) : int(win_end * 16000)]
        aligned_ok = False
        if clip.size >= 1600:
            try:
                features = model.feature_extractor(clip)
                num_frames = min(int(features.shape[-1]), nb_max_frames)
                enc_input = pad_or_trim(features, nb_max_frames)
                encoder_output = model.encode(enc_input)

                tokens_per_seg = [
                    [
                        t
                        for t in tokenizer.encode(" " + str(s["text"]).strip())
                        if t < tokenizer.eot
                    ]
                    for s in batch
                ]
                all_tokens = [t for seq in tokens_per_seg for t in seq]
                if all_tokens:
                    raw_aligned = model.find_alignment(
                        tokenizer, [all_tokens], encoder_output, num_frames
                    )
                    items = raw_aligned[0] if raw_aligned else []

                    cursor = 0
                    for seg_obj, seg_tokens in zip(batch, tokens_per_seg):
                        need = len(seg_tokens)
                        got = 0
                        seg_items: list[dict] = []
                        while cursor < len(items) and got < need:
                            seg_items.append(items[cursor])
                            got += len(items[cursor]["tokens"])
                            cursor += 1

                        words = _collapse_segment_tokens(seg_items, win_start)
                        if words and rms is not None:
                            for w in words:
                                w["s"] = audio_align.tighten_word_onset(
                                    w["s"], w["e"], w["w"], rms, hop, thr_low, thr_high
                                )
                                if w["e"] < w["s"]:
                                    w["e"] = w["s"]

                        entry = dict(seg_obj)
                        if words:
                            entry["words"] = words
                            entry["start"] = round(words[0]["s"], 3)
                            entry["end"] = round(max(words[-1]["e"], words[0]["s"] + 0.05), 3)
                        out.append(entry)
                    aligned_ok = True
            except Exception as e:  # noqa: BLE001
                print(f"\n    [词对齐降级] {win_start:.1f}s-{win_end:.1f}s: {e}")

        if not aligned_ok:
            out.extend(dict(s) for s in batch)

        pct = (win_end / total_dur * 100) if total_dur else 100.0
        print(f"\r    词级对齐 {win_end:7.1f}s / {total_dur:.1f}s  ({pct:5.1f}%)", end="", flush=True)
        i = j + 1

    print()
    return out


# ---------------- 批量停顿感知转写 + 漏句自动补录 ---------------- #


def _split_long_span(
    start_s: float,
    end_s: float,
    rms,
    hop: float,
    thr_low: float,
    thr_high: float,
    *,
    max_chunk: float = 27.5,
    min_chunk: float = 12.0,
) -> list[dict]:
    """把超过 max_chunk 的连续语音区在声学能量谷底处自然切开，避免截断单词。"""
    clips: list[dict] = []
    cur = float(start_s)
    end_f = float(end_s)
    while end_f - cur > max_chunk:
        lo = cur + min_chunk
        hi = min(end_f - 1.5, cur + max_chunk)
        if hi <= lo or rms is None or len(rms) == 0:
            cut = min(end_f, cur + max_chunk)
        else:
            target = cur + min(max_chunk * 0.85, (end_f - cur) / 2.0)
            runs = audio_align._silence_runs(rms, hop, lo, hi, thr_low, min_gap_s=0.10)
            if not runs:
                runs = audio_align._silence_runs(rms, hop, lo, hi, thr_high, min_gap_s=0.08)
            if runs:
                ba, bb, _ = max(
                    runs,
                    key=lambda r: (r[1] - r[0]) * 4.0
                    - abs((r[0] + r[1]) / 2.0 - target) * 0.15
                    - r[2] * 15.0,
                )
                cut = (ba + bb) / 2.0
            else:
                cut = audio_align.find_valley(rms, hop, lo, hi, target_s=target)
        clips.append({"start": round(cur, 3), "end": round(cut, 3)})
        cur = cut
    if end_f - cur >= 0.15:
        clips.append({"start": round(cur, 3), "end": round(end_f, 3)})
    return clips


def _rms_active_intervals(
    rms,
    hop: float,
    total_dur: float,
    thr_high: float,
    *,
    min_dur: float = 1.8,
) -> list[list[float]]:
    """找出 RMS 持续活跃的长段（防止带强背景音乐的口语被 Silero VAD 过滤）。"""
    if rms is None or len(rms) == 0:
        return []
    arr = np.asarray(rms, dtype=np.float32)
    kernel = np.ones(15, dtype=np.float32) / 15.0
    sm = np.convolve(arr, kernel, mode="same")
    active = sm >= thr_high
    n = len(active)
    out: list[list[float]] = []
    i = 0
    while i < n:
        if active[i]:
            j = i
            while j < n and active[j]:
                j += 1
            s = max(0.0, i * hop - 0.15)
            e = min(total_dur, j * hop + 0.15)
            if out and s - out[-1][1] <= 0.6:
                out[-1][1] = max(out[-1][1], e)
            else:
                out.append([s, e])
            i = j
        else:
            i += 1
    return [iv for iv in out if iv[1] - iv[0] >= min_dur]


def _plan_transcription_clips(
    pcm: np.ndarray,
    rms,
    hop: float,
    thr_low: float,
    thr_high: float,
    *,
    max_chunk: float = 27.5,
    max_merge_gap: float = 0.90,
) -> list[dict]:
    """结合 Silero VAD 与 RMS 能量生成自然停顿切分的 <=max_chunk 片段列表。"""
    total_dur = len(pcm) / 16000.0
    if total_dur <= 0.0:
        return []

    vad_intervals: list[list[float]] = []
    try:
        from faster_whisper.vad import VadOptions, get_speech_timestamps

        vad_opts = VadOptions(
            threshold=0.35,
            neg_threshold=0.20,
            min_speech_duration_ms=120,
            max_speech_duration_s=max_chunk,
            min_silence_duration_ms=450,
            speech_pad_ms=220,
        )
        raw_speeches = get_speech_timestamps(pcm, vad_opts, sampling_rate=16000)
        vad_intervals = [
            [max(0.0, sp["start"] / 16000.0), min(total_dur, sp["end"] / 16000.0)]
            for sp in raw_speeches
            if sp["end"] > sp["start"]
        ]
    except Exception:  # noqa: BLE001
        vad_intervals = []

    # 把 Silero VAD 未覆盖的长段高能量区间也纳入（例如强配乐播客片头）
    if rms is not None and len(rms) > 0:
        rms_intervals = _rms_active_intervals(rms, hop, total_dur, thr_high, min_dur=1.8)
        if not vad_intervals:
            intervals = rms_intervals or [[0.0, total_dur]]
        else:
            intervals = list(vad_intervals)
            for rs, re_ in rms_intervals:
                covered = 0.0
                for vs, ve in vad_intervals:
                    ov = min(re_, ve) - max(rs, vs)
                    if ov > 0:
                        covered += ov
                if covered / max(0.1, re_ - rs) < 0.35:
                    intervals.append([rs, re_])
    else:
        intervals = vad_intervals or [[0.0, total_dur]]

    # 合并重叠区间
    intervals.sort(key=lambda x: (x[0], x[1]))
    merged: list[list[float]] = []
    for s, e in intervals:
        if merged and s <= merged[-1][1]:
            merged[-1][1] = max(merged[-1][1], e)
        else:
            merged.append([s, e])

    # 仅在紧凑停顿 (< max_merge_gap) 且总长 <= max_chunk 时合并，保留长停顿/转场作为自然分界
    grouped: list[list[float]] = []
    for s, e in merged:
        if (
            grouped
            and (s - grouped[-1][1]) < max_merge_gap
            and (e - grouped[-1][0]) <= max_chunk
        ):
            grouped[-1][1] = max(grouped[-1][1], e)
        else:
            grouped.append([s, e])

    clips: list[dict] = []
    for s, e in grouped:
        clips.extend(
            _split_long_span(
                s,
                e,
                rms,
                hop,
                thr_low,
                thr_high,
                max_chunk=max_chunk,
                min_chunk=min(12.0, max_chunk * 0.5),
            )
        )
    return clips


def _extract_words_from_segment(
    seg,
    rms,
    hop: float,
    thr_low: float,
    thr_high: float,
    *,
    offset_s: float = 0.0,
) -> list[dict]:
    """从 faster-whisper Segment.words 提取标准词列表，合并无前导空格的连字符/小数/域名碎片，并收紧词首静音。"""
    raw_words = getattr(seg, "words", None) or []
    words: list[dict] = []
    pending_prefix = ""
    for w in raw_words:
        raw_piece = str(getattr(w, "word", "") or "")
        txt = raw_piece.strip()
        if not txt:
            continue
        ws = round(offset_s + float(getattr(w, "start", 0.0)), 3)
        we = round(max(ws, offset_s + float(getattr(w, "end", ws))), 3)

        # 纯前置标点（引号、左括号、货币符号）挂到下一个词
        if all(ch in _PREPEND_PUNCT for ch in txt) and not any(
            ch in _APPEND_PUNCT for ch in txt
        ):
            pending_prefix += txt
            continue

        # 纯后置标点直接贴回前词，不拉长前词的真实语音结束时间
        if all(ch in _APPEND_PUNCT for ch in txt):
            if words:
                words[-1]["w"] += txt
                if words[-1]["e"] <= words[-1]["s"] and we > words[-1]["s"]:
                    words[-1]["e"] = round(min(we, words[-1]["s"] + 0.15), 3)
            else:
                pending_prefix += txt
            continue

        # 无前导空格的续接碎片（如 "-Cola"、"-wide"、".com."、",000"、".5"）并回前词
        if not raw_piece[0].isspace() and words and not pending_prefix:
            words[-1]["w"] += txt
            if we > words[-1]["e"]:
                words[-1]["e"] = we
            continue

        word_text = (pending_prefix + txt) if pending_prefix else txt
        pending_prefix = ""
        if rms is not None and len(rms) > 0:
            ws = audio_align.tighten_word_onset(ws, we, word_text, rms, hop, thr_low, thr_high)
            if we < ws:
                we = ws
        words.append({"w": word_text, "s": ws, "e": we})

    if pending_prefix and words:
        words[-1]["w"] += pending_prefix
    return words


def _is_hallucination_segment(
    seg,
    words: list[dict],
    *,
    in_recovery: bool = False,
) -> bool:
    txt = str(getattr(seg, "text", "") or "").strip()
    if not txt:
        return True
    raw_low = txt.lower()
    norm = re.sub(r"\s+", " ", txt).strip(" .!?,;:-—\"'()[]").lower()
    if raw_low in _HALLUCINATION_EXACT or norm in _HALLUCINATION_EXACT:
        return True
    if not re.search(r"[A-Za-z0-9]", txt):
        return True

    ns = float(getattr(seg, "no_speech_prob", 0.0) or 0.0)
    lp = float(getattr(seg, "avg_logprob", 0.0) or 0.0)
    if ns > 0.80 and lp < -1.0:
        return True

    if in_recovery:
        dur = (
            (words[-1]["e"] - words[0]["s"])
            if words
            else max(0.0, float(getattr(seg, "end", 0.0)) - float(getattr(seg, "start", 0.0)))
        )
        if norm in _RECOVERY_HALLUCINATION_PHRASES and (ns > 0.25 or dur < 1.2):
            return True
    return False


def _is_suspect_quality(seg, words: list[dict]) -> bool:
    cr = float(getattr(seg, "compression_ratio", 0.0) or 0.0)
    lp = float(getattr(seg, "avg_logprob", 0.0) or 0.0)
    if cr > 2.4:
        return True
    if lp < -1.25 and len(words) >= 6:
        return True
    return False


def _supports_batched_pipeline(model) -> bool:
    try:
        from faster_whisper import BatchedInferencePipeline, WhisperModel  # noqa: F401

        return isinstance(model, WhisperModel)
    except Exception:  # noqa: BLE001
        return False


def _resolve_batch_size(model, cfg: dict) -> int:
    raw = cfg.get("batch_size")
    if raw is not None:
        try:
            val = int(raw)
            if val >= 1:
                return val
        except (TypeError, ValueError):
            pass
    device = str(getattr(getattr(model, "model", None), "device", "") or "").lower()
    return 8 if device.startswith("cuda") else 4


def _transcribe_single_clip_fallback(
    pcm: np.ndarray,
    clip_start: float,
    clip_end: float,
    model,
    language: str,
    beam_size: int,
    rms,
    hop: float,
    thr_low: float,
    thr_high: float,
) -> list[dict]:
    """对高压缩比/低置信度单个片段用完整多温度回退解码。"""
    sub_pcm = pcm[int(clip_start * 16000) : int(clip_end * 16000)]
    if sub_pcm.size < 1600:
        return []
    sub_iter, _ = model.transcribe(
        sub_pcm,
        language=language,
        beam_size=beam_size,
        vad_filter=False,
        word_timestamps=True,
        condition_on_previous_text=False,
    )
    out: list[dict] = []
    for s in sub_iter:
        words = _extract_words_from_segment(
            s, rms, hop, thr_low, thr_high, offset_s=clip_start
        )
        if _is_hallucination_segment(s, words):
            continue
        start = round(words[0]["s"], 3) if words else round(clip_start + float(s.start), 3)
        end = (
            round(max(words[-1]["e"], start + 0.05), 3)
            if words
            else round(clip_start + float(s.end), 3)
        )
        entry = {
            "start": start,
            "end": end,
            "text": (s.text or "").strip(),
        }
        if words:
            entry["words"] = words
        out.append(entry)
    return out


def _run_batched_clips(
    batched,
    model,
    pcm: np.ndarray,
    clips: list[dict],
    language: str,
    beam_size: int,
    batch_size: int,
    rms,
    hop: float,
    thr_low: float,
    thr_high: float,
    *,
    total_dur: float,
    show_progress: bool = True,
    in_recovery: bool = False,
) -> tuple[list[dict], object | None]:
    """执行一次批量转写+集成词对齐，遇显存不足自动降批重试，可疑片段单条回退精解。"""
    if not clips:
        return [], None

    cur_batch = max(1, batch_size)
    while True:
        try:
            segs_iter, info = batched.transcribe(
                pcm,
                language=language,
                beam_size=beam_size,
                batch_size=cur_batch,
                word_timestamps=True,
                without_timestamps=True,
                clip_timestamps=clips,
                vad_filter=False,
            )
            results: list[dict] = []
            suspect_clips: list[tuple[float, float]] = []
            for seg in segs_iter:
                words = _extract_words_from_segment(seg, rms, hop, thr_low, thr_high)
                if _is_hallucination_segment(seg, words, in_recovery=in_recovery):
                    continue
                start = round(words[0]["s"], 3) if words else round(float(seg.start), 3)
                end = (
                    round(max(words[-1]["e"], start + 0.05), 3)
                    if words
                    else round(float(seg.end), 3)
                )
                if not in_recovery and _is_suspect_quality(seg, words):
                    suspect_clips.append((max(0.0, float(seg.start)), min(total_dur, float(seg.end))))
                else:
                    entry = {
                        "start": start,
                        "end": end,
                        "text": (seg.text or "").strip(),
                    }
                    if words:
                        entry["words"] = words
                    results.append(entry)
                if show_progress and total_dur > 0:
                    pct = min(100.0, end / total_dur * 100.0)
                    print(
                        f"\r    {end:7.1f}s / {total_dur:.1f}s  ({pct:5.1f}%)",
                        end="",
                        flush=True,
                    )
            if show_progress:
                print()
            for cs, ce in suspect_clips:
                results.extend(
                    _transcribe_single_clip_fallback(
                        pcm,
                        cs,
                        ce,
                        model,
                        language,
                        beam_size,
                        rms,
                        hop,
                        thr_low,
                        thr_high,
                    )
                )
            results.sort(key=lambda x: (x["start"], x["end"]))
            return results, info
        except RuntimeError as err:
            msg = str(err).lower()
            if cur_batch > 1 and any(k in msg for k in ("out of memory", "cuda", "alloc")):
                cur_batch = max(1, cur_batch // 2)
                print(f"\n  [自适配] 显存紧张，已将批大小降为 {cur_batch} 重试 ...")
                continue
            raise


def _find_uncovered_speech_gaps(
    segs: list[dict],
    pcm: np.ndarray,
    total_dur: float,
    rms,
    hop: float,
    thr_low: float,
    thr_high: float,
    *,
    min_gap: float = 1.6,
) -> list[dict]:
    """扫描主转写后仍未被覆盖的活跃语音空洞，避免任何漏句。"""
    if rms is None or len(rms) == 0 or total_dur <= min_gap:
        return []

    ordered = sorted(segs, key=lambda x: (float(x["start"]), float(x["end"])))
    raw_gaps: list[tuple[float, float]] = []
    prev_end = 0.0
    for s in ordered:
        gs = prev_end
        ge = float(s["start"])
        if ge - gs >= min_gap:
            raw_gaps.append((gs, ge))
        prev_end = max(prev_end, float(s["end"]))
    if total_dur - prev_end >= min_gap:
        raw_gaps.append((prev_end, total_dur))

    if not raw_gaps:
        return []

    try:
        from faster_whisper.vad import VadOptions, get_speech_timestamps

        has_vad = True
    except Exception:  # noqa: BLE001
        has_vad = False

    recover_clips: list[dict] = []
    for gs, ge in raw_gaps:
        # 向内收缩 120ms，避免邻句尾音/首音触发虚假补录
        probe_s = gs + (0.12 if gs > 0.0 else 0.0)
        probe_e = ge - (0.12 if ge < total_dur else 0.0)
        if probe_e - probe_s < 1.0:
            continue

        i0 = max(0, int(probe_s / hop))
        i1 = min(len(rms), int(probe_e / hop))
        sl = rms[i0:i1]
        if len(sl) == 0:
            continue
        speech_ratio = float((sl >= thr_high).mean())
        if speech_ratio < 0.22:
            continue

        found_vad = False
        if has_vad:
            sub_pcm = pcm[int(probe_s * 16000) : int(probe_e * 16000)]
            if sub_pcm.size >= 3200:
                sub_vad = get_speech_timestamps(
                    sub_pcm,
                    VadOptions(
                        threshold=0.28,
                        neg_threshold=0.16,
                        min_speech_duration_ms=250,
                        min_silence_duration_ms=400,
                        speech_pad_ms=160,
                    ),
                    sampling_rate=16000,
                )
                for sp in sub_vad:
                    sp_dur = (sp["end"] - sp["start"]) / 16000.0
                    if sp_dur < 0.75:
                        continue
                    found_vad = True
                    rs = max(gs, probe_s + sp["start"] / 16000.0 - 0.15)
                    re_ = min(ge, probe_s + sp["end"] / 16000.0 + 0.35)
                    # 若空洞后半段仍有持续语音能量（如渐强配乐盖住句尾导致 VAD 提前截断），延伸到末活跃帧
                    if ge - re_ <= 5.0:
                        tail_i0 = max(0, int(re_ / hop))
                        tail_i1 = min(len(rms), int(ge / hop))
                        if tail_i1 > tail_i0:
                            active_tail = np.flatnonzero(rms[tail_i0:tail_i1] >= thr_high)
                            if len(active_tail) >= 15:
                                last_active_s = (tail_i0 + int(active_tail[-1]) + 1) * hop
                                re_ = min(ge, max(re_, last_active_s + 0.25))
                    recover_clips.extend(
                        _split_long_span(rs, re_, rms, hop, thr_low, thr_high, max_chunk=24.0)
                    )
        if not found_vad and speech_ratio >= 0.48 and (probe_e - probe_s) >= 3.0:
            # 极高能量但被强配乐遮挡导致 VAD 未检出时，强制做一次回退补录
            recover_clips.extend(
                _split_long_span(probe_s, probe_e, rms, hop, thr_low, thr_high, max_chunk=24.0)
            )

    return recover_clips


def load_reusable_transcript_cache(
    cache_path: Path, cfg: dict, *, resume: bool = False
) -> dict | None:
    """读取并校验可复用的 v4 transcript.json，避免调用方二次解析。"""
    if not cache_path.exists():
        return None
    try:
        parsed = json.loads(cache_path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    if not isinstance(parsed, dict) or not parsed.get("segments") or parsed.get("version") != 4:
        return None

    requested_model = str(cfg.get("model") or "").strip()
    requested_language = str(cfg.get("language", "en") or "en").strip()
    cached_model = str(parsed.get("model") or "").strip()
    cached_lang = str(parsed.get("language") or "").strip()
    if requested_model and cached_model and cached_model != requested_model:
        return None
    if requested_model and not cached_model and not resume:
        return None
    if requested_language and cached_lang and cached_lang != requested_language:
        return None
    return parsed


def can_reuse_transcript_cache(
    cache_path: Path, cfg: dict, *, resume: bool = False
) -> bool:
    """只读判断 transcript.json 是否可直接复用，供 main.py 跳过不必要的音频解码。"""
    return load_reusable_transcript_cache(cache_path, cfg, resume=resume) is not None


def transcribe(
    audio_path: Path,
    cfg: dict,
    cache_path: Path,
    rms=None,
    hop: float = 0.01,
    thr=None,
    *,
    resume: bool = False,
    pcm=None,
    preloaded_cache: dict | None = None,
) -> dict:
    if preloaded_cache is not None:
        print("  [缓存] 复用已有转写与词级对齐结果")
        return preloaded_cache
    requested_model = str(cfg.get("model") or "").strip()
    requested_language = str(cfg.get("language", "en") or "en").strip()
    cached_v3 = None
    if cache_path.exists():
        data = None
        try:
            parsed = json.loads(cache_path.read_text(encoding="utf-8"))
            if isinstance(parsed, dict):
                data = parsed
            else:
                print("  [缓存] 转写缓存结构异常，重新转写")
        except (OSError, ValueError) as e:
            print(f"  [缓存] 转写缓存已损坏（{e}），重新转写")
        if data is not None:
            if data.get("segments") and data.get("version") == 4:
                cached_model = str(data.get("model") or "").strip()
                cached_lang = str(data.get("language") or "").strip()
                if (
                    requested_model
                    and cached_model
                    and cached_model != requested_model
                ):
                    print(
                        f"  [缓存] Whisper 模型已变更（{cached_model} -> {requested_model}），重新转写"
                    )
                elif requested_model and not cached_model and not resume:
                    print("  [缓存] 旧版转写缓存缺少模型信息，重新转写")
                elif (
                    requested_language
                    and cached_lang
                    and cached_lang != requested_language
                ):
                    print(
                        f"  [缓存] 转写语言已变更（{cached_lang} -> {requested_language}），重新转写"
                    )
                else:
                    print("  [缓存] 复用已有转写与词级对齐结果")
                    return data
            elif data.get("segments") and data.get("version") == 3:
                cached_model = str(data.get("model") or "").strip()
                cached_lang = str(data.get("language") or "").strip()
                if (
                    requested_model
                    and cached_model
                    and cached_model != requested_model
                ):
                    print(
                        f"  [缓存] Whisper 模型已变更（{cached_model} -> {requested_model}），重新转写"
                    )
                elif requested_model and not cached_model and not resume:
                    print("  [缓存] 旧版转写缓存缺少模型信息，重新转写")
                elif (
                    requested_language
                    and cached_lang
                    and cached_lang != requested_language
                ):
                    print(
                        f"  [缓存] 转写语言已变更（{cached_lang} -> {requested_language}），重新转写"
                    )
                else:
                    cached_v3 = data
                    print("  [缓存] 复用已有转写文本，补充词级强制对齐 ...")
            else:
                print("  [缓存] 旧格式，重新转写")

    model = _load_model(cfg)
    language = requested_language or "en"

    if cached_v3 is not None:
        segs = clean_overlap_dups(cached_v3["segments"])
        segs = align_words_to_audio(
            audio_path, segs, model, language=language, rms=rms, hop=hop, pcm=pcm
        )
        data = {
            "version": 4,
            "model": requested_model,
            "duration": float(cached_v3.get("duration") or 0.0),
            "language": cached_v3.get("language", language),
            "segments": segs,
        }
        atomic_write_json(cache_path, data)
        print(f"  词级对齐完成：{len(segs)} 个片段")
        return data

    use_batched = bool(cfg.get("batched", True)) and _supports_batched_pipeline(model)
    beam_size = int(cfg.get("beam_size", 5))

    if use_batched:
        from faster_whisper import BatchedInferencePipeline
        from faster_whisper.audio import decode_audio

        if pcm is None:
            _patch_av()
            pcm = decode_audio(str(audio_path), sampling_rate=16000)
        if rms is None:
            rms, hop = audio_align.envelope_from_pcm(pcm, sr=16000, hop=hop)
        total = float(len(pcm) / 16000.0)
        thr_low, thr_high = (
            audio_align.speech_thresholds(rms) if rms is not None else (0.002, 0.01)
        )
        if thr is not None:
            thr_high = max(thr_low * 2.0, float(thr))

        clips = _plan_transcription_clips(pcm, rms, hop, thr_low, thr_high)
        batch_size = _resolve_batch_size(model, cfg)
        print(f"  批量转写与词级对齐中（{len(clips)} 个自然片段，批大小 {batch_size}）...")
        batched = BatchedInferencePipeline(model=model)
        segs, info = _run_batched_clips(
            batched,
            model,
            pcm,
            clips,
            language,
            beam_size,
            batch_size,
            rms,
            hop,
            thr_low,
            thr_high,
            total_dur=total,
            show_progress=True,
            in_recovery=False,
        )

        recover_clips = _find_uncovered_speech_gaps(
            segs, pcm, total, rms, hop, thr_low, thr_high
        )
        if recover_clips:
            print(f"  检测到 {len(recover_clips)} 处潜在漏句区间，正在自动补录 ...")
            rec_segs, _ = _run_batched_clips(
                batched,
                model,
                pcm,
                recover_clips,
                language,
                beam_size,
                batch_size,
                rms,
                hop,
                thr_low,
                thr_high,
                total_dur=total,
                show_progress=False,
                in_recovery=True,
            )
            if rec_segs:
                segs.extend(rec_segs)
                segs.sort(key=lambda x: (x["start"], x["end"]))
                print(f"  已自动补录 {len(rec_segs)} 个片段")

        segs = clean_overlap_dups(segs)
        detected_lang = getattr(info, "language", language) if info is not None else language
        data = {
            "version": 4,
            "model": requested_model,
            "duration": total,
            "language": detected_lang,
            "segments": segs,
        }
        atomic_write_json(cache_path, data)
        print(f"  转写与对齐完成：{len(segs)} 个片段")
        return data

    # 回退路径：串行转写 + 后置词级强制对齐（兼容自定义/测试模型或显式关闭 batched）
    print("  转写中 ...")
    source_input = pcm if pcm is not None else str(audio_path)
    segments, info = model.transcribe(
        source_input,
        language=language,
        beam_size=beam_size,
        vad_filter=bool(cfg.get("vad_filter", False)),
        vad_parameters=dict(min_silence_duration_ms=500),
        word_timestamps=False,
        condition_on_previous_text=False,
    )

    segs: list[dict] = []
    total = float(getattr(info, "duration", 0.0) or 0.0)
    last = 0.0
    for seg in segments:
        text = (seg.text or "").strip()
        if not text:
            continue
        segs.append(
            {
                "start": round(float(seg.start), 3),
                "end": round(float(seg.end), 3),
                "text": text,
            }
        )
        if seg.end:
            last = float(seg.end)
            pct = (last / total * 100) if total else 0
            print(f"\r    {last:7.1f}s / {total:.1f}s  ({pct:5.1f}%)", end="", flush=True)
    print()

    if rms is not None and thr is not None:
        segs, fixed = _repair(audio_path, segs, model, cfg, rms, hop, thr, pcm=pcm)
        if fixed:
            print(f"  可疑片段单独重转：{fixed} 处已拆分")

    segs = clean_overlap_dups(segs)
    segs = align_words_to_audio(
        audio_path, segs, model, language=language, rms=rms, hop=hop, pcm=pcm
    )

    data = {
        "version": 4,
        "model": requested_model,
        "duration": total,
        "language": getattr(info, "language", language),
        "segments": segs,
    }
    atomic_write_json(cache_path, data)
    print(f"  转写与对齐完成：{len(segs)} 个片段")
    return data
