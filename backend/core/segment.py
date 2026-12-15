"""把 Whisper 的转写与词级对齐结果重组为适合精听的学习单元（完整一句话一条）。

v4 切句原则：
1. 优先使用后置词级强制对齐（segment["words"]）提供的真实词起止时间，
   不再用字符长度比例盲猜句中切点；
2. 跨片段合并被 Whisper 30s 分窗截断的半句（无句末标点 + 极短语音间隙 +
   小写续接或悬空虚词），同时以语音停顿和大写边界保护词表朗读区不被误并；
3. 按句末标点（. ? !，避开 Mr./Dr./e.g./小数/域名）在真实词界切句；
4. 对缺少标点或超过 max_seconds 的超长独白，综合词间真实静音能量谷值、
   逗号/从句边界和悬空词惩罚选出最自然的切点，绝不在连读词中间或冠词/介词后下刀；
5. apply_pads 在相邻句重叠时沿音频能量谷底落刀，保证每句首尾发音完整。
"""
from __future__ import annotations

import math
import re

from core import align as audio_align

# 句末标点后跟空白才切，避免把 3.5 / e.g. / EnglishPod.com 这类切开
SPLIT_RE = re.compile(r"""(?<=[.?!])["')\]]*\s+""")
HAS_LETTER = re.compile(r"[A-Za-z]")

_NON_FINAL_ABBREVS = {
    "mr.", "mrs.", "ms.", "dr.", "prof.", "sr.", "jr.", "st.",
    "vs.", "e.g.", "i.e.", "no.", "fig.", "vol.", "gov.", "sen.",
    "rep.", "gen.", "lt.", "col.", "sgt.", "capt.", "rev.", "est.",
    "approx.", "dept.", "univ.", "mt.", "al.",
    "jan.", "feb.", "mar.", "apr.", "jun.", "jul.",
    "aug.", "sep.", "sept.", "oct.", "nov.", "dec.",
}

_CONTEXT_ABBREVS = {
    "u.s.", "u.s.a.", "u.k.", "a.m.", "p.m.", "etc.", "inc.", "ltd.",
    "corp.", "co.", "ave.", "blvd.", "rd.", "ft.", "ph.d.", "b.c.", "a.d.",
}

_ABBREVS = _NON_FINAL_ABBREVS | _CONTEXT_ABBREVS

_MULTI_DOT_ACRONYM_RE = re.compile(r"^(?:[A-Za-z]\.){2,}$")

_DANGLING_WORDS = {
    "a", "an", "the", "to", "of", "in", "on", "at", "for", "with", "from",
    "by", "into", "onto", "about", "over", "under", "between", "through",
    "during", "before", "after", "as", "my", "your", "our", "their", "his",
    "her", "its", "this", "that", "these", "those", "is", "are", "was",
    "were", "be", "been", "being", "have", "has", "had", "do", "does", "did",
    "will", "would", "shall", "should", "can", "could", "may", "might",
    "must", "don't", "doesn't", "didn't", "won't", "can't", "couldn't",
    "wouldn't", "shouldn't", "isn't", "aren't", "wasn't", "weren't",
    "haven't", "hasn't", "hadn't", "i", "i'm", "you're", "we're", "they're",
    "he's", "she's", "it's", "i've", "you've", "we've", "they've", "i'll",
    "you'll", "we'll", "they'll", "i'd", "you'd", "we'd", "they'd",
    "and", "but", "or", "nor", "so", "yet", "because", "although", "though",
    "while", "whereas", "if", "unless", "until", "since", "when", "whenever",
    "where", "wherever", "whether", "who", "whom", "whose", "which", "what",
    "not", "very", "really", "quite", "pretty", "too", "just", "only",
    "also", "even", "still", "going", "gonna", "wanna", "gotta", "trying",
    "like", "um", "uh",
}

_STRONG_CLAUSE_STARTERS = {
    "but", "so", "because", "however", "anyway", "actually", "basically",
    "honestly", "obviously", "unfortunately", "normally", "usually",
    "well", "okay", "meanwhile", "besides", "if", "when", "hello",
}

_MILD_CLAUSE_STARTERS = {
    "and", "while", "although", "though", "then", "now",
    "first", "second", "finally", "plus", "also", "i", "we", "you", "they",
    "it", "there", "this", "that", "he", "she", "i'm", "you're", "we're",
    "they're", "it's", "i've", "i'll", "i'd",
}

_BAD_SPLIT_STARTERS = {
    "for", "of", "to", "with", "from", "about", "at", "in", "on", "by", "into",
}


def _norm_token(word: str) -> str:
    return re.sub(r"^[^A-Za-z0-9']+|[^A-Za-z0-9']+$", "", word).lower()


def _starts_lowercase(word: str | None) -> bool:
    if not word:
        return False
    lead = word.strip().lstrip("\"'“‘([")
    return bool(lead) and lead[0].islower()


def _ends_sentence(word: str, next_word: str | None = None) -> bool:
    stripped = word.strip().rstrip("\"'”’)]")
    if not stripped or stripped[-1] not in ".?!":
        return False
    low = stripped.lower()
    if low in _NON_FINAL_ABBREVS:
        return False
    if low in _CONTEXT_ABBREVS:
        # 如 "U.S.A. is ..." / "Inc. announced ..." 仍在句中；后接大写新句或句末则允许断句
        if next_word is not None and _starts_lowercase(next_word):
            return False
        if next_word is None:
            return True
    # 省略号（如 "Well..."）后紧接小写续接词时不强行切句
    if stripped.endswith("...") and _starts_lowercase(next_word):
        return False
    if stripped[-1] == ".":
        # 单字母缩写/选项标记（如 "J." / "a." / "b."）不作为句末
        if len(stripped) == 2 and stripped[0].isalpha():
            return False
        # 列表编号（如 "1." / "2."）不作为句末
        if len(stripped) >= 2 and stripped[:-1].isdigit():
            return False
        # 多点缩写（如 "U.S.A." / "B.B.C."）后跟小写续接词时仍在句中
        if _MULTI_DOT_ACRONYM_RE.match(stripped) and _starts_lowercase(next_word):
            return False
    return True


def _tidy(text: str) -> str:
    """片段边界切出来的独立话头常是小写开头（"ready to go."），补成句子。
    第二个字符大写的不动，避免把 iPhone / eBay 这类改坏。"""
    if len(text) >= 2 and text[0].islower() and not text[1].isupper():
        return text[0].upper() + text[1:]
    return text


def _join_words(words: list[dict]) -> str:
    return " ".join(str(w["w"]).strip() for w in words if str(w["w"]).strip())


_STRICT_NON_TERMINAL_WORDS = {
    "a", "an", "the", "of", "to", "for", "with", "from", "into", "onto",
    "and", "but", "or", "nor", "because", "although", "though", "if",
    "unless", "while", "whereas", "my", "your", "our", "their", "his",
    "her", "its",
}


def _should_merge_blocks(a: list[dict], b: list[dict]) -> bool:
    if not a or not b:
        return False
    last_w = str(a[-1]["w"]).strip()
    first_w = str(b[0]["w"]).strip()
    gap = float(b[0]["s"]) - float(a[-1]["e"])

    b_lower = _starts_lowercase(first_w)
    b_is_i = _norm_token(first_w) in {"i", "i'm", "i've", "i'll", "i'd"}
    last_norm = _norm_token(last_w)

    # 修复分片边界偶发多出的假句号：
    # 1) 后块以小写字母无缝续接（如 "for all." + "your family..."）
    # 2) 前块停在明显不可能收句的虚词或 "is that." 上（如 "...is that." + "Climate change..."）
    if (
        last_w.endswith(".")
        and not last_w.endswith("...")
        and last_w.lower() not in _ABBREVS
        and gap <= 0.45
    ):
        prev_norm = _norm_token(str(a[-2]["w"])) if len(a) >= 2 else ""
        spurious_dangling = (
            last_norm in _STRICT_NON_TERMINAL_WORDS
            or (last_norm == "that" and prev_norm in {"is", "was", "are", "were", "means", "says", "said", "think", "know"})
        )
        if b_lower or (spurious_dangling and gap <= 0.35):
            a[-1]["w"] = last_w[:-1]
            return True

    if _ends_sentence(last_w, first_w):
        return False

    if gap >= 1.30:
        return False

    # 无句末标点且语音几乎无缝衔接（<=0.35s）：即便后词是大写专有名词
    # （如 "Against All | Odds"、"BBC | Learning English"、"Vietnamese | Robusta"）也应合并
    if gap <= 0.35:
        return True

    a_clause_punct = last_w.endswith((",", ";", ":", "—", "-"))
    a_dangling = last_norm in _DANGLING_WORDS or a_clause_punct

    # 逗号/分号/破折号或悬空虚词后接小写从句（如 "after Brazil," + "but they..."），允许更长喘气停顿
    if a_dangling and (b_lower or b_is_i) and gap <= 1.25:
        return True
    if a_dangling and gap <= 0.75:
        return True
    if b_lower and gap <= 0.85:
        return True
    return False


def _synthesize_fallback_words(seg: dict) -> list[dict]:
    """当局部窗口词级对齐降级（缺少 words）时，按词长比例估算词时间戳，避免整段字幕丢失。"""
    text = str(seg.get("text") or "").strip()
    if not text:
        return []
    tokens = [tok for tok in text.split() if tok]
    if not tokens:
        return []
    start = float(seg.get("start") or 0.0)
    end = max(start, float(seg.get("end") or start))
    span = end - start
    weights = [max(1, len(tok)) for tok in tokens]
    total_w = sum(weights)
    out: list[dict] = []
    acc = 0
    for tok, w in zip(tokens, weights):
        ws = start + span * (acc / total_w) if span > 0 else start
        acc += w
        we = start + span * (acc / total_w) if span > 0 else end
        out.append({"w": tok, "s": round(ws, 3), "e": round(max(ws, we), 3)})
    return out


def _merge_word_blocks(
    segments: list[dict],
    rms=None,
    hop: float = 0.01,
    thr_low: float = 0.002,
    thr_high: float = 0.01,
) -> list[list[dict]]:
    blocks: list[list[dict]] = []
    for seg in segments:
        words = seg.get("words")
        if not words:
            words = _synthesize_fallback_words(seg)
            if not words:
                continue
            print(
                f"  [回退] 片段 {float(seg.get('start') or 0.0):.1f}s-"
                f"{float(seg.get('end') or 0.0):.1f}s 缺少词级时间戳，已按句界估算保留"
            )
        cleaned = [
            {
                "w": str(w["w"]).strip(),
                "s": float(w["s"]),
                "e": max(float(w["s"]), float(w["e"])),
            }
            for w in words
            if str(w.get("w", "")).strip()
        ]
        if not cleaned:
            continue
        # 二次收紧块首词的前导静音，确保词表朗读停顿不被误判成零间隙
        if rms is not None and len(rms) > 0:
            cleaned[0]["s"] = audio_align.tighten_word_onset(
                cleaned[0]["s"],
                cleaned[0]["e"],
                cleaned[0]["w"],
                rms,
                hop,
                thr_low,
                thr_high,
            )
            if cleaned[0]["e"] < cleaned[0]["s"]:
                cleaned[0]["e"] = cleaned[0]["s"]
        if blocks and _should_merge_blocks(blocks[-1], cleaned):
            blocks[-1].extend(cleaned)
        else:
            blocks.append(cleaned)
    return blocks


def _split_block_on_punctuation(
    words: list[dict],
    rms=None,
    hop: float = 0.01,
    thr_low: float = 0.002,
) -> list[list[dict]]:
    chunks: list[list[dict]] = []
    cur: list[dict] = []
    n = len(words)
    for idx, w in enumerate(words):
        cur.append(w)
        nxt = words[idx + 1] if idx + 1 < n else None
        nxt_text = nxt["w"] if nxt is not None else None
        if _ends_sentence(w["w"], nxt_text):
            chunks.append(cur)
            cur = []
            continue

        # Whisper 漏标点时，利用显著真实静音停顿（>=1.25s）识别独立句子或词表项边界
        if nxt is not None:
            gap = float(nxt["s"]) - float(w["e"])
            if gap >= 1.25:
                lw_text = str(w["w"]).strip()
                lw_norm = _norm_token(lw_text)
                left_safe = (
                    lw_norm not in _DANGLING_WORDS
                    and not lw_text.endswith((",", ";", ":", "—", "-"))
                )
                right_starts_new = not _starts_lowercase(nxt_text) or (n - idx - 1) >= 2
                left_enough = len(cur) >= 2 or (float(w["e"]) - float(cur[0]["s"])) >= 0.6
                if left_safe and right_starts_new and left_enough:
                    silent_ok = True
                    if rms is not None and len(rms) > 0:
                        min_e = audio_align.min_boundary_rms(
                            rms, hop, float(w["e"]) - 0.03, float(nxt["s"]) + 0.03
                        )
                        silent_ok = min_e < thr_low * 1.4
                    if silent_ok:
                        chunks.append(cur)
                        cur = []
    if cur:
        chunks.append(cur)
    return chunks


def _score_word_split(
    words: list[dict],
    k: int,
    target_t: float,
    total_dur: float,
    rms,
    hop: float,
    thr_low: float,
    thr_high: float,
) -> float:
    """为 words[:k+1] | words[k+1:] 的切点打分，越高越适合断句。"""
    left_w = words[k]
    right_w = words[k + 1]
    t_left = float(left_w["e"])
    t_right = float(right_w["s"])
    gap = max(0.0, t_right - t_left)

    score = 0.0

    # 1. 真实声学静音 / 能量谷值（权重最高，防止切在连读音节里）
    if rms is not None and len(rms) > 0:
        lo = min(t_left, t_right) - 0.04
        hi = max(t_left, t_right) + 0.04
        min_e = audio_align.min_boundary_rms(rms, hop, lo, hi)
        if min_e < thr_low:
            score += 3.2 + min(gap, 0.8) * 4.0
        elif min_e < thr_high:
            score += 1.2 + min(gap, 0.5) * 2.5
        else:
            score -= 2.4
    else:
        score += min(gap, 0.8) * 4.0

    # 2. 句法 / 标点边界
    lw_text = left_w["w"].strip()
    if lw_text.endswith((";", ":", "—")):
        score += 2.8
    elif lw_text.endswith(","):
        score += 2.2
    rw_norm = _norm_token(right_w["w"])
    lw_norm = _norm_token(lw_text)
    if rw_norm in _STRONG_CLAUSE_STARTERS:
        score += 1.4
    elif rw_norm in _MILD_CLAUSE_STARTERS:
        score += 0.7
    elif rw_norm in _BAD_SPLIT_STARTERS:
        score -= 1.5

    # 3. 重罚悬空虚词（绝不把 "a" / "the" / "of" / "I'm" / "don't" 留在句尾）
    if lw_norm in _DANGLING_WORDS:
        score -= 4.5

    # 4. 长度均衡偏好，避免切出过长或极短碎片
    t_cut = (t_left + t_right) / 2.0
    span = max(total_dur * 0.35, 1.5)
    dist = (t_cut - target_t) / span
    score -= 1.2 * dist * dist

    return score


def _split_long_word_chunk(
    words: list[dict],
    max_s: float,
    rms,
    hop: float,
    thr_low: float,
    thr_high: float,
) -> list[list[dict]]:
    if len(words) <= 6:
        return [words]
    dur = float(words[-1]["e"]) - float(words[0]["s"])
    if dur <= max_s * 1.05 and len(words) <= 34:
        return [words]

    n_chunks = max(
        2,
        int(math.ceil(dur / max(max_s * 0.85, 4.0))),
        int(math.ceil(len(words) / 28.0)),
    )
    target_dur = dur / n_chunks
    target_t = float(words[0]["s"]) + target_dur

    best_k = None
    best_score = -float("inf")
    min_words = 3
    for k in range(min_words - 1, len(words) - min_words):
        left_dur = float(words[k]["e"]) - float(words[0]["s"])
        right_dur = float(words[-1]["e"]) - float(words[k + 1]["s"])
        if left_dur < 1.5 or right_dur < 1.5:
            continue
        if left_dur > max_s * 1.25:
            break
        sc = _score_word_split(
            words, k, target_t, dur, rms, hop, thr_low, thr_high
        )
        if sc > best_score:
            best_score = sc
            best_k = k

    if best_k is None:
        best_k = len(words) // 2

    left = words[: best_k + 1]
    right = words[best_k + 1 :]
    return [left] + _split_long_word_chunk(
        right, max_s, rms, hop, thr_low, thr_high
    )


# ---------------- 无词级时间戳时的降级切句逻辑 ---------------- #

def _split_text(text: str) -> list[str]:
    text = " ".join(text.split())
    if not text:
        return []
    parts = [p.strip() for p in SPLIT_RE.split(text) if p.strip()]
    return parts or [text]


def _silences(rms, hop: float, a: float, b: float, thr: float):
    i0 = max(0, int(round(a / hop)))
    i1 = min(len(rms), int(round(b / hop)))
    out = []
    j = i0
    while j < i1:
        if rms[j] <= thr:
            k = j
            while k + 1 < i1 and rms[k + 1] <= thr:
                k += 1
            out.append((j * hop, (k + 1) * hop))
            j = k + 1
        else:
            j += 1
    return out


def _monotone(bounds: list[float], min_gap: float = 0.15) -> list[float]:
    out = list(bounds)
    for i in range(1, len(out)):
        if out[i] - out[i - 1] < min_gap:
            out[i] = out[i - 1] + min_gap
    if len(out) >= 2 and out[-1] > bounds[-1]:
        out[-1] = bounds[-1]
        for i in range(len(out) - 2, 0, -1):
            if out[i] > out[i + 1] - min_gap:
                out[i] = out[i + 1] - min_gap
        out[0] = bounds[0]
    return out


def _place_cuts(seg_start: float, seg_end: float, parts: list[str], rms, hop, thr):
    k = len(parts)
    if k == 1:
        return [seg_start, seg_end]

    dur = seg_end - seg_start
    lens = [len(p) for p in parts]
    total = float(sum(lens)) or 1.0

    prior: list[float] = []
    acc = 0.0
    for L in lens[:-1]:
        acc += L
        prior.append(seg_start + dur * acc / total)

    if rms is None or thr is None:
        return _monotone([seg_start] + prior + [seg_end])

    tol = min(0.35 * dur, max(0.25, dur / (2.2 * k)))
    cuts: list[float] = []
    for c in prior:
        lo = max(seg_start + 0.1, c - tol)
        hi = min(seg_end - 0.1, c + tol)
        best = None
        if hi > lo:
            for sa, sb in _silences(rms, hop, lo, hi, thr):
                if best is None or (sb - sa) > (best[1] - best[0]):
                    best = (sa, sb)
        if best and (best[1] - best[0]) >= 0.06:
            cuts.append((best[0] + best[1]) / 2.0)
        else:
            cuts.append(audio_align.find_valley(rms, hop, lo, hi, target_s=c))
    return _monotone([seg_start] + cuts + [seg_end])


def _split_at_ratios(text: str, ratios: list[float]) -> list[str]:
    words = text.split()
    if not words or not ratios:
        return [text]
    total = sum(len(w) + 1 for w in words)
    cum: list[float] = []
    acc = 0
    for w in words:
        acc += len(w) + 1
        cum.append(acc / total)

    idxs: list[int] = []
    for r in ratios:
        def _score(i: int) -> float:
            d = abs(cum[i] - r)
            return d * 0.45 if words[i].endswith((",", ";", ":", "—")) else d

        best = min(range(max(1, len(words) - 1)), key=_score)
        if idxs and best <= idxs[-1]:
            best = idxs[-1] + 1
        best = min(best, len(words) - 1)
        idxs.append(best)

    out: list[str] = []
    prev = 0
    for i in idxs:
        out.append(" ".join(words[prev : i + 1]))
        prev = i + 1
    out.append(" ".join(words[prev:]))
    return [p for p in out if p]


def _build_legacy(segments: list[dict], max_s: float, rms, hop, thr) -> list[dict]:
    out: list[dict] = []
    for seg in segments:
        s = float(seg["start"])
        e = float(seg["end"])
        parts = _split_text(seg.get("text", ""))
        if not parts or e <= s:
            continue
        bounds = None
        if len(parts) == 1 and (e - s) > max_s * 1.05:
            n = int(math.ceil((e - s) / max_s))
            probe = _place_cuts(s, e, ["x"] * n, rms, hop, thr)
            ratios = [(b - s) / (e - s) for b in probe[1:-1]]
            sub = _split_at_ratios(parts[0], ratios)
            if len(sub) == len(ratios) + 1:
                parts = sub
                bounds = probe
        if bounds is None:
            bounds = _place_cuts(s, e, parts, rms, hop, thr)
        for i, p in enumerate(parts):
            if bounds[i + 1] - bounds[i] < 0.05:
                continue
            out.append(
                {
                    "start": bounds[i],
                    "end": bounds[i + 1],
                    "text": _tidy(p) if i == 0 else p,
                }
            )
    return out


def build_sentences(
    segments: list[dict], cfg: dict, rms=None, hop: float = 0.01, thr: float | None = None
) -> list[dict]:
    max_s = float(cfg.get("max_seconds", 12.0))
    thr_low, thr_high = audio_align.speech_thresholds(rms) if rms is not None else (0.002, 0.01)
    if thr is not None:
        thr_high = max(thr_low * 2.0, float(thr))

    has_words = any(seg.get("words") for seg in segments)
    out: list[dict] = []

    if has_words:
        blocks = _merge_word_blocks(segments, rms, hop, thr_low, thr_high)
        for block in blocks:
            for sent_words in _split_block_on_punctuation(
                block, rms=rms, hop=hop, thr_low=thr_low
            ):
                for sub_words in _split_long_word_chunk(
                    sent_words, max_s, rms, hop, thr_low, thr_high
                ):
                    text = _tidy(_join_words(sub_words))
                    if not text or not HAS_LETTER.search(text):
                        continue
                    s_t = float(sub_words[0]["s"])
                    e_t = max(s_t + 0.08, float(sub_words[-1]["e"]))
                    out.append(
                        {
                            "start": s_t,
                            "end": e_t,
                            "text": text,
                            "_first_word_end": float(sub_words[0]["e"]),
                            "_last_word_start": float(sub_words[-1]["s"]),
                        }
                    )
    else:
        out = _build_legacy(segments, max_s, rms, hop, thr_high)

    out = [x for x in out if HAS_LETTER.search(x["text"])]

    # 仅去重时间实际重叠的完全相同碎片，不误删词表区连续朗读的重复词条
    dedup: list[dict] = []
    for x in out:
        if (
            dedup
            and x["text"].strip().lower() == dedup[-1]["text"].strip().lower()
            and x["start"] < dedup[-1]["end"] - 0.02
        ):
            dedup[-1]["end"] = max(dedup[-1]["end"], x["end"])
            if "_last_word_start" in x:
                dedup[-1]["_last_word_start"] = x["_last_word_start"]
            continue
        dedup.append(x)
    out = dedup

    for i, x in enumerate(out, 1):
        x["index"] = i
        x["v"] = 4
        x["start"] = round(float(x["start"]), 3)
        x["end"] = round(float(x["end"]), 3)
    return out


def apply_pads(
    sentences: list[dict],
    cfg: dict,
    rms=None,
    hop: float = 0.01,
) -> None:
    """两侧加垫并用音频能量谷值解决相邻句重叠。"""
    sp = float(cfg.get("start_pad", 0.22))
    ep = float(cfg.get("end_pad", 0.32))
    raw = [(float(s["start"]), float(s["end"])) for s in sentences]
    total_dur = len(rms) * hop if rms is not None and len(rms) > 0 else None

    for i, s in enumerate(sentences):
        s["start"] = round(max(0.0, raw[i][0] - sp), 3)
        end_val = raw[i][1] + ep
        if total_dur is not None:
            end_val = min(total_dur, end_val)
        s["end"] = round(end_val, 3)

    for i in range(len(sentences) - 1):
        if sentences[i]["end"] <= sentences[i + 1]["start"]:
            continue
        mid = (raw[i][1] + raw[i + 1][0]) / 2.0
        guard_lo = raw[i][0] + 0.10
        guard_hi = raw[i + 1][1] - 0.10
        if rms is not None and len(rms) > 0 and guard_hi > guard_lo:
            lo = max(guard_lo, min(raw[i][1], raw[i + 1][0]) - 0.05)
            hi = min(guard_hi, max(raw[i][1], raw[i + 1][0]) + 0.05)
            if hi > lo:
                cut = audio_align.find_valley(rms, hop, lo, hi, target_s=mid)
            else:
                cut = mid
        else:
            cut = mid
        cut = max(cut, guard_lo)
        cut = min(cut, guard_hi) if guard_hi >= guard_lo else cut
        sentences[i]["end"] = round(cut, 3)
        sentences[i + 1]["start"] = round(cut, 3)

    # 清理内部对齐辅助字段，保持输出 JSON 干净
    for s in sentences:
        s.pop("_first_word_end", None)
        s.pop("_last_word_start", None)
