"""按音频能量把句子时间轴精修到真实语音边缘，并在句间寻找能量谷值切点。

v4 改进：
1. 双阈值（低阈值保护清辅音起音 /s/ /f/ /h/ /p/ /t/ /k/ 与句尾爆破释放，
   高阈值识别元音语音核），配合局部底噪自适应背景音乐；
2. 针对 Whisper 词级 DTW 对齐在停顿后首词吸收前导静音的特性，主动跳过前导静音并收紧首词起音；
3. 成对精修每处相邻句边界 (i, i+1)：在 [前句末词起音, 后句首词结束] 的安全搜索窗内，
   直接定位真实句间静音段（含纠正 Whisper DTW 常见 150~400ms 提前结束的问题），
   把前句尾扩到真实语音结束、把后句首对到真实语音开始，彻底消除吞开头/丢结尾；
4. apply_pads 在相邻句重叠时沿音频能量谷底落刀。
"""
from __future__ import annotations

import re

import numpy as np


def envelope_from_pcm(pcm, sr: int = 16000, hop: float = 0.01):
    """直接从已解码的 16kHz 单声道 PCM 计算每 10ms RMS 包络，避免重复解码。"""
    if pcm is None or len(pcm) == 0:
        return None, hop
    step = max(1, int(hop * sr))
    n = len(pcm) // step
    if n <= 0:
        return None, hop
    frames = np.asarray(pcm[: n * step], dtype=np.float32).reshape(n, step)
    rms = np.sqrt(np.mean(frames * frames, axis=1))
    return rms, hop


def decode_and_envelope(audio_path, sr: int = 16000, hop: float = 0.01):
    """一次解码音频，同时返回 (pcm, rms, hop)，供转写/VAD/能量精修共用。"""
    from faster_whisper.audio import decode_audio

    from core.transcribe import _patch_av

    _patch_av()
    pcm = decode_audio(str(audio_path), sampling_rate=sr)
    rms, hop = envelope_from_pcm(pcm, sr=sr, hop=hop)
    return pcm, rms, hop


def envelope(audio_path, sr: int = 16000, hop: float = 0.01):
    """返回 (每 10ms 的 RMS 序列, hop)。失败时返回 (None, hop)。"""
    _, rms, hop = decode_and_envelope(audio_path, sr=sr, hop=hop)
    return rms, hop


def speech_thresholds(rms) -> tuple[float, float]:
    """返回 (低阈值 thr_low, 高阈值 thr_high)。"""
    if rms is None or len(rms) == 0:
        return 0.002, 0.01
    nz = rms[rms > 1e-6]
    sample = nz if len(nz) >= 32 else rms
    p90 = float(np.percentile(sample, 90))
    noise = float(np.percentile(sample, 15))
    thr_low = max(0.0015, min(p90 * 0.05, max(noise * 1.5, p90 * 0.025)))
    thr_high = max(0.004, max(thr_low * 2.2, p90 * 0.085))
    return thr_low, thr_high


def speech_threshold(rms) -> float:
    """兼容旧接口：返回语音核心阈值 thr_high。"""
    return speech_thresholds(rms)[1]


def local_thresholds(
    rms,
    hop: float,
    center_s: float,
    global_low: float,
    global_high: float,
    win_s: float = 3.0,
) -> tuple[float, float]:
    """结合局部底噪的自适应双阈值，避免片头音乐或轻声说话误判。"""
    if rms is None or len(rms) == 0:
        return global_low, global_high
    half = int(round((win_s / 2.0) / hop))
    c = max(0, min(len(rms) - 1, int(round(center_s / hop))))
    lo = max(0, c - half)
    hi = min(len(rms), c + half + 1)
    if hi <= lo:
        return global_low, global_high
    loc_floor = float(np.percentile(rms[lo:hi], 10))
    loc_low = max(global_low, min(global_high * 1.5, loc_floor * 1.35))
    loc_high = max(global_high, loc_low * 1.8)
    return loc_low, loc_high


def _smoothed_slice(rms, i0: int, i1: int) -> np.ndarray:
    """向量化计算 rms[i0:i1+1] 对应的 30ms（3 帧）均值平滑序列。"""
    n = len(rms)
    arr = np.asarray(rms, dtype=np.float32)
    a = max(0, i0 - 1)
    b = min(n, i1 + 2)
    seg = arr[a:b]
    # 使用前缀和在 O(k) 内计算任意边界长度的局部 3 帧均值
    csum = np.empty(len(seg) + 1, dtype=np.float64)
    csum[0] = 0.0
    np.cumsum(seg, out=csum[1:])
    idxs = np.arange(i0, i1 + 1)
    left = np.maximum(0, idxs - 1) - a
    right = np.minimum(n, idxs + 2) - a
    counts = np.maximum(1, right - left)
    return (csum[right] - csum[left]) / counts


def find_valley(
    rms,
    hop: float,
    lo_s: float,
    hi_s: float,
    target_s: float | None = None,
) -> float:
    """在 [lo_s, hi_s] 内找 30ms 平滑能量最低的切点。"""
    if rms is None or len(rms) == 0 or hi_s <= lo_s:
        return target_s if target_s is not None else (lo_s + hi_s) / 2.0

    i0 = max(0, min(len(rms) - 1, int(round(lo_s / hop))))
    i1 = max(i0, min(len(rms) - 1, int(round(hi_s / hop))))
    if i1 <= i0:
        return round(i0 * hop, 3)

    energies = _smoothed_slice(rms, i0, i1)
    if target_s is not None:
        half_span = max((hi_s - lo_s) / 2.0, 0.02)
        times = np.arange(i0, i1 + 1, dtype=np.float64) * hop
        dist = (times - target_s) / half_span
        scores = (energies + 1e-5) * (1.0 + 0.15 * dist * dist)
        best_i = i0 + int(np.argmin(scores))
    else:
        best_i = i0 + int(np.argmin(energies))

    return round(best_i * hop, 3)


def min_boundary_rms(rms, hop: float, lo_s: float, hi_s: float) -> float:
    """返回 [lo_s, hi_s] 内 30ms 平滑 RMS 的最小值。"""
    if rms is None or len(rms) == 0:
        return 0.0
    i0 = max(0, min(len(rms) - 1, int(round(lo_s / hop))))
    i1 = max(i0, min(len(rms) - 1, int(round(hi_s / hop))))
    return float(np.min(_smoothed_slice(rms, i0, i1)))


def tighten_word_onset(
    word_start: float,
    word_end: float,
    word_text: str,
    rms,
    hop: float,
    thr_low: float,
    thr_high: float,
) -> float:
    """去掉词首吸收的前导静音/前奏，还原该词真实的语音起音位置。"""
    if word_end <= word_start + 0.04:
        return word_start
    letters = len(re.sub(r"[^A-Za-z0-9]", "", word_text or ""))
    max_dur = min(1.4, max(0.45, 0.25 + 0.085 * letters))
    if rms is None or len(rms) == 0:
        if word_end - word_start > max_dur:
            return round(max(word_start, word_end - max_dur), 3)
        return word_start

    loc_low, loc_high = local_thresholds(rms, hop, word_end, thr_low, thr_high)
    i_start = max(0, min(len(rms) - 1, int(round(word_start / hop))))
    i_end = max(i_start, min(len(rms) - 1, int(round(word_end / hop))))
    if i_end <= i_start + 2:
        return word_start

    # 1. 无论词长是否超过 max_dur，先跳过词首明确的静音段（解决停顿后重复词/词表粘连）
    trimmed_start = word_start
    if rms[i_start] < loc_low:
        scan_hi = max(i_start, i_end - 4)
        for idx in range(i_start, scan_hi + 1):
            if rms[idx] >= loc_low:
                if idx - i_start >= 3:
                    trimmed_start = round(max(word_start, (idx - 1) * hop), 3)
                break

    if word_end - trimmed_start <= max_dur:
        return trimmed_start

    # 2. 若仍明显长于合理词长（说明前段混进了上一句尾音或背景音乐），从词尾反向找真实起音
    i_tstart = max(0, min(len(rms) - 1, int(round(trimmed_start / hop))))
    search_floor = max(i_tstart, int(round((word_end - max_dur * 1.35) / hop)))
    core_limit = max(i_tstart, int(round((word_end - min(max_dur, 0.55)) / hop)))
    core_idx = None
    for idx in range(i_end, core_limit - 1, -1):
        if rms[idx] >= loc_high:
            core_idx = idx
            break
    if core_idx is None:
        return round(max(trimmed_start, word_end - max_dur), 3)

    gap_frames = 0
    max_bridge = max(1, int(round(0.14 / hop)))
    onset = core_idx
    dropped_below = False
    for idx in range(core_idx, search_floor - 1, -1):
        if rms[idx] >= loc_low:
            onset = idx
            gap_frames = 0
        else:
            gap_frames += 1
            if gap_frames > max_bridge:
                dropped_below = True
                break

    if not dropped_below:
        return round(max(trimmed_start, word_end - max_dur), 3)
    return round(max(trimmed_start, onset * hop), 3)


def _silence_runs(
    rms, hop: float, lo_s: float, hi_s: float, thr_low: float, min_gap_s: float = 0.03
) -> list[tuple[float, float, float]]:
    """返回 [lo_s, hi_s] 内所有低于 thr_low 的静音区间 (start, end, min_rms)。"""
    n = len(rms)
    i0 = max(0, min(n - 1, int(round(lo_s / hop))))
    i1 = max(i0, min(n - 1, int(round(hi_s / hop))))
    runs: list[tuple[float, float, float]] = []
    j = i0
    while j <= i1:
        if rms[j] < thr_low:
            k = j
            while k + 1 <= i1 and rms[k + 1] < thr_low:
                k += 1
            dur = (k - j + 1) * hop
            if dur >= min_gap_s:
                runs.append((j * hop, (k + 1) * hop, float(np.min(rms[j : k + 1]))))
            j = k + 1
        else:
            j += 1
    return runs


def _capture_stop_release(
    b: float,
    right_limit: float,
    total_dur: float,
    rms,
    hop: float,
    loc_low: float,
) -> float:
    """检测句尾 <=80ms 静默闭塞之后的短暂清塞音释放（<=120ms 且后面接明显停顿）。"""
    if right_limit - b < 0.08:
        return b
    n = len(rms)
    ib = max(0, min(n - 1, int(round(b / hop))))
    gap_hi = min(n - 1, int(round(min(right_limit, b + 0.08) / hop)))
    burst_start = None
    for idx in range(ib + 1, gap_hi + 1):
        if rms[idx] >= loc_low:
            burst_start = idx
            break
    if burst_start is None:
        return b

    max_burst_hi = min(
        n - 1,
        int(round(min(right_limit, burst_start * hop + 0.13) / hop)),
    )
    burst_end = burst_start
    while burst_end < max_burst_hi and rms[burst_end + 1] >= loc_low:
        burst_end += 1

    burst_len = (burst_end - burst_start + 1) * hop
    if burst_len > 0.12:
        return b
    tail_end_s = (burst_end + 1) * hop
    if right_limit >= total_dur - 0.05:
        return round(min(total_dur, tail_end_s + 0.01), 3)

    quiet_check_hi = min(n - 1, int(round(min(right_limit, tail_end_s + 0.06) / hop)))
    if quiet_check_hi <= burst_end + 3:
        return b
    if all(rms[idx] < loc_low for idx in range(burst_end + 1, quiet_check_hi + 1)):
        return round(min(right_limit, tail_end_s + 0.01), 3)
    return b


def _refine_open_left(
    a: float,
    b: float,
    left_limit: float,
    first_word_end: float,
    rms,
    hop: float,
    thr_low: float,
    thr_high: float,
) -> float:
    """精修整集首句（或宽停顿之后）的左边界。"""
    n = len(rms)
    loc_low, _ = local_thresholds(rms, hop, a, thr_low, thr_high)
    ia = max(0, min(n - 1, int(round(a / hop))))
    i_limit = max(0, min(ia, int(round(left_limit / hop))))
    i_max_expand = max(i_limit, ia - int(round(0.20 / hop)))

    if rms[ia] >= loc_low:
        cursor = ia
        while cursor > i_max_expand:
            if rms[cursor - 1] < loc_low:
                return round((cursor - 1) * hop, 3)
            cursor -= 1
        return find_valley(rms, hop, i_max_expand * hop, a, target_s=a)

    i_scan_hi = min(n - 1, int(round(min(b - 0.10, first_word_end) / hop)))
    for idx in range(ia, i_scan_hi + 1):
        if rms[idx] >= loc_low:
            if idx - ia > 4:
                return round(max(a, (idx - 1) * hop), 3)
            return a
    return a


def _refine_open_right(
    a: float,
    b: float,
    right_limit: float,
    last_word_start: float,
    rms,
    hop: float,
    thr_low: float,
    thr_high: float,
) -> float:
    """精修整集末句（或后面有宽停顿）的右边界，最多向外追踪 0.55s 找到真实尾音结束。"""
    n = len(rms)
    total_dur = n * hop
    loc_low, _ = local_thresholds(rms, hop, b, thr_low, thr_high)
    ib = max(0, min(n - 1, int(round(b / hop))))
    i_limit = max(ib, min(n - 1, int(round(right_limit / hop))))
    i_max_expand = min(i_limit, ib + int(round(0.55 / hop)))

    if rms[ib] >= loc_low:
        cursor = ib
        found_quiet = False
        while cursor < i_max_expand:
            if rms[cursor + 1] < loc_low:
                cursor += 1
                found_quiet = True
                break
            cursor += 1
        if found_quiet:
            return _capture_stop_release(
                cursor * hop, right_limit, total_dur, rms, hop, loc_low
            )
        return find_valley(rms, hop, b, i_max_expand * hop, target_s=b)

    burst_end = _capture_stop_release(b, right_limit, total_dur, rms, hop, loc_low)
    if burst_end > b + 0.005:
        return burst_end

    i_scan_lo = max(0, int(round(max(a + 0.10, last_word_start) / hop)))
    if ib - i_scan_lo > 4:
        for idx in range(ib, i_scan_lo - 1, -1):
            if rms[idx] >= loc_low:
                if ib - idx > 4:
                    return round(min(b, (idx + 2) * hop), 3)
                break
    return b


def refine_sentence_edges(
    sentences: list[dict],
    rms,
    hop: float = 0.01,
    thr: float | None = None,
    min_len: float = 0.15,
) -> int:
    """成对精修相邻句子的真实语音起止边界，彻底避免吞开头或丢结尾。"""
    if rms is None or len(rms) == 0 or not sentences:
        return 0
    thr_low, thr_high = speech_thresholds(rms)
    if thr is not None:
        thr_high = max(thr_low * 2.0, float(thr))

    total_dur = len(rms) * hop
    n_s = len(sentences)
    starts = [float(s["start"]) for s in sentences]
    ends = [float(s["end"]) for s in sentences]
    orig_starts = list(starts)
    orig_ends = list(ends)

    # 1. 首句左边界 & 末句右边界
    starts[0] = _refine_open_left(
        starts[0],
        ends[0],
        0.0,
        float(sentences[0].get("_first_word_end", ends[0])),
        rms,
        hop,
        thr_low,
        thr_high,
    )
    ends[-1] = _refine_open_right(
        starts[-1],
        ends[-1],
        total_dur,
        float(sentences[-1].get("_last_word_start", starts[-1])),
        rms,
        hop,
        thr_low,
        thr_high,
    )

    # 2. 成对精修每一处相邻句边界 (i, i+1)
    for i in range(n_s - 1):
        b_i = ends[i]
        a_next = starts[i + 1]
        s_i = sentences[i]
        s_next = sentences[i + 1]

        # 绝对保护锚点：绝不越过前句末词起音，也绝不越过后句首词结束
        left_anchor = max(starts[i] + 0.08, float(s_i.get("_last_word_start", starts[i])) + 0.04)
        left_anchor = min(left_anchor, b_i)

        next_first_end = float(s_next.get("_first_word_end", ends[i + 1]))
        # 后句为单词短句时留一点起音余量，多词句以首词结束为安全右护栏
        right_anchor = min(ends[i + 1] - 0.08, max(a_next + 0.04, next_first_end - 0.03))
        if right_anchor <= left_anchor + 0.04:
            continue

        # Whisper DTW 常见把词尾提前 150~400ms，因此允许搜索窗向右延伸最多 0.50s
        win_lo = max(left_anchor, min(b_i, a_next) - 0.12)
        win_hi = min(right_anchor, max(b_i, a_next) + 0.50)
        if win_hi <= win_lo + 0.02:
            continue

        center = (b_i + a_next) / 2.0
        loc_low, loc_high = local_thresholds(rms, hop, center, thr_low, thr_high)

        # 找搜索窗内所有低于 loc_low 的静音段；若背景音乐托底则降一级用局部谷底
        runs = _silence_runs(rms, hop, win_lo, win_hi, loc_low, min_gap_s=0.03)
        if not runs and loc_low < loc_high:
            runs = _silence_runs(rms, hop, win_lo, win_hi, (loc_low + loc_high) * 0.5, min_gap_s=0.04)

        if runs:
            # 选最像真实句间停顿的静音段：越长越优，同时兼顾离 DTW 预测切点不要过远
            def _run_score(r: tuple[float, float, float]) -> float:
                ra, rb, _ = r
                dur = rb - ra
                mid_r = (ra + rb) / 2.0
                # 稍微偏向 DTW 预测点偏右 0.12s（补偿 DTW 提前结束的系统偏置）
                dist = abs(mid_r - (center + 0.12))
                return dur * 3.0 - dist * 0.6

            best_a, best_b, _ = max(runs, key=_run_score)
            # 若 best_a 前紧接清塞音闭塞+短爆破，已包含在静音段之间的话不拆散
            new_end = round(max(starts[i] + min_len, best_a), 3)
            new_start = round(min(ends[i + 1] - min_len, best_b), 3)
            if new_end <= new_start:
                ends[i] = new_end
                starts[i + 1] = new_start
            else:
                mid = round((best_a + best_b) / 2.0, 3)
                if mid - starts[i] >= min_len and ends[i + 1] - mid >= min_len:
                    ends[i] = mid
                    starts[i + 1] = mid
        else:
            # 无明显静音（快语速连读或强背景音乐）：直接落到平滑能量最低谷
            valley = find_valley(rms, hop, win_lo, win_hi, target_s=center + 0.08)
            if valley - starts[i] >= min_len and ends[i + 1] - valley >= min_len:
                ends[i] = valley
                starts[i + 1] = valley

    moved = 0
    for i, s in enumerate(sentences):
        if ends[i] - starts[i] < min_len:
            continue
        if abs(starts[i] - orig_starts[i]) > 0.005 or abs(ends[i] - orig_ends[i]) > 0.005:
            moved += 1
        s["start"] = round(starts[i], 3)
        s["end"] = round(ends[i], 3)
    return moved


def trim_to_speech(
    sentences: list[dict],
    rms,
    hop: float = 0.01,
    thr: float | None = None,
    min_len: float = 0.15,
) -> int:
    """兼容旧调用名，统一走成对能量谷底精修逻辑。"""
    return refine_sentence_edges(sentences, rms, hop=hop, thr=thr, min_len=min_len)
