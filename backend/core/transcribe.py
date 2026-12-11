"""Whisper 转写 + 后置词级强制对齐。

设计原则：
1. 主转写保持 vad_filter=False, word_timestamps=False, condition_on_previous_text=False
   且不加 initial_prompt —— 实测这组参数在播客对话与词表朗读区最稳定，不会把词表塌成长句；
2. 主转写与可疑长句重转之后，复用已加载的 WhisperModel 调用 CTranslate2 原生
   model.encode() + model.find_alignment() 做后置词级强制对齐，为每个词拿到 ~20ms
   精度的时间戳，而不干扰解码路径；
3. 若缓存里已有旧版 version=3 转写结果，只补跑词级对齐即可升级到 version=4，
   无需整集重转。
"""
from __future__ import annotations

import difflib
import json
import re
import shutil
from pathlib import Path

from core import align as audio_align
from core.io_utils import atomic_write_json

_APPEND_PUNCT = set(".,?!;:)]}\"'”’…")
_PREPEND_PUNCT = set("([{\"'“‘$£€")


def _patch_av() -> None:
    import av

    if getattr(av.open, "_bili_patched", False):
        return
    original = av.open

    def _open(*args, **kwargs):
        kwargs.pop("metadata_errors", None)
        return original(*args, **kwargs)

    _open._bili_patched = True  # type: ignore[attr-defined]
    av.open = _open  # type: ignore[assignment]


def _prepare_cuda() -> None:
    """ctranslate2 用 LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR 加载依赖，只认自身包目录。
    因此把 nvidia-cublas / nvidia-cudnn 的 DLL 放到 ctranslate2/ 下即可，
    不要再往 python.exe 目录（Scripts）复制——那是早期误判，会多占约 1.8GB。"""
    try:
        import ctranslate2

        ct_dir = Path(ctranslate2.__file__).resolve().parent
        if (ct_dir / "cublas64_12.dll").exists():
            return

        site_pkgs = ct_dir.parent
        for sub in ("cublas/bin", "cudnn/bin"):
            src = site_pkgs / "nvidia" / sub
            if not src.is_dir():
                continue
            for dll in src.glob("*.dll"):
                dst = ct_dir / dll.name
                if dst.exists():
                    continue
                try:
                    shutil.copy2(dll, dst)
                except Exception:  # noqa: BLE001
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


def _load_model(cfg: dict):
    _patch_av()
    requested_device = str(cfg.get("device") or "auto").strip().lower()
    requested_compute = str(cfg.get("compute_type") or "auto").strip().lower()
    download_root = _resolve_download_root(cfg)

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
    model_ref, local = _resolve_model(cfg)

    if use_cuda:
        cuda_device = "cuda" if requested_device == "auto" else requested_device
        cuda_compute = (
            "float16" if requested_compute in ("", "auto") else requested_compute
        )
        try:
            return WhisperModel(
                model_ref,
                device=cuda_device,
                compute_type=cuda_compute,
                download_root=download_root,
                local_files_only=local,
            )
        except Exception as err:  # noqa: BLE001
            print(f"  [降级] CUDA 初始化失败，已自动切换为 CPU (int8)：{err}")
            return WhisperModel(
                model_ref,
                device="cpu",
                compute_type="int8",
                download_root=download_root,
                local_files_only=local,
            )

    cpu_device = "cpu" if requested_device == "auto" else requested_device
    cpu_compute = (
        "int8"
        if requested_compute in ("", "auto", "float16")
        else requested_compute
    )
    return WhisperModel(
        model_ref,
        device=cpu_device,
        compute_type=cpu_compute,
        download_root=download_root,
        local_files_only=local,
    )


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
    audio_path: Path, segs: list[dict], model, cfg: dict, rms, hop: float, thr: float
) -> tuple[list[dict], int]:
    """把可疑片段连带上文一起重转，用更细的边界替换原片段。"""
    from faster_whisper.audio import decode_audio

    flags = [_needs_repair(s, rms, hop, thr) for s in segs]
    if not any(flags):
        return segs, 0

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
    """清理 Whisper 30s 滑窗边界处偶发的重复词（如 '...so cute.' + 'cute I just...'）。

    仅在时间紧贴/重叠且后段剥除重复词后仍有正文时触发，不会误删词表区独立重复词条。
    """
    out: list[dict] = []
    for seg in segs:
        text = str(seg.get("text", "")).strip()
        if not text:
            continue
        cur = {
            "start": round(float(seg["start"]), 3),
            "end": round(float(seg["end"]), 3),
            "text": text,
        }
        if out:
            prev = out[-1]
            if cur["start"] <= prev["end"] + 0.10:
                prev_raw = prev["text"].split()
                cur_raw = cur["text"].split()
                prev_norm = [re.sub(r"[^a-z0-9']+", "", w.lower()) for w in prev_raw]
                cur_norm = [re.sub(r"[^a-z0-9']+", "", w.lower()) for w in cur_raw]
                max_k = min(8, len(prev_norm), len(cur_norm) - 1)
                strip_k = 0
                for k in range(max_k, 0, -1):
                    if prev_norm[-k:] == cur_norm[:k] and all(cur_norm[:k]):
                        if k >= 2 or cur["start"] <= prev["end"]:
                            strip_k = k
                            break
                if strip_k > 0:
                    cur["text"] = " ".join(cur_raw[strip_k:]).strip()
                    if not cur["text"]:
                        continue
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
) -> list[dict]:
    """用 WhisperModel.find_alignment() 为解码后的片段补齐真实词级时间戳。"""
    if not segs:
        return segs

    from faster_whisper.audio import decode_audio, pad_or_trim
    from faster_whisper.tokenizer import Tokenizer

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


def transcribe(
    audio_path: Path,
    cfg: dict,
    cache_path: Path,
    rms=None,
    hop: float = 0.01,
    thr=None,
    *,
    resume: bool = False,
) -> dict:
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
            audio_path, segs, model, language=language, rms=rms, hop=hop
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

    print("  转写中 ...")
    # 保持 vad_filter=False, word_timestamps=False, condition_on_previous_text=False
    # 不干扰 Whisper 解码路径；词级时间戳由后续 find_alignment 单独补齐。
    segments, info = model.transcribe(
        str(audio_path),
        language=language,
        beam_size=int(cfg.get("beam_size", 5)),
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
        segs, fixed = _repair(audio_path, segs, model, cfg, rms, hop, thr)
        if fixed:
            print(f"  可疑片段单独重转：{fixed} 处已拆分")

    segs = clean_overlap_dups(segs)
    segs = align_words_to_audio(
        audio_path, segs, model, language=language, rms=rms, hop=hop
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
