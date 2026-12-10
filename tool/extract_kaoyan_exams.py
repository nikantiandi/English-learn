#!/usr/bin/env python3
"""Offline extractor & quality gate for Kaoyan English (2010-2026) past papers."""

from __future__ import annotations

import argparse
import copy
import datetime as dt
import json
import os
import re
import sys
from pathlib import Path
from typing import Any

import pymupdf

DEFAULT_SOURCE_DIR = Path(r"D:\5E\历年考研英语真题")
DEFAULT_OUTPUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "practice" / "kaoyan"
OVERRIDES_DIR = Path(__file__).resolve().parent / "kaoyan_overrides"
REPORT_PATH = Path(__file__).resolve().parent / "kaoyan_extraction_report.json"

OCR_CHAR_FIXES = [
    ("Text4", "Text 4"),
    ("Text3", "Text 3"),
    ("Text2", "Text 2"),
    ("Text1", "Text 1"),
    ("PartB", "Part B"),
    ("PartC", "Part C"),
    ("PartA", "Part A"),
    ("Section ill", "Section III"),
    ("Section I1I", "Section III"),
    ("Section II1", "Section III"),
    ("Section Ⅱ", "Section II"),
    ("Section Ⅰ", "Section I"),
    ("Section Ⅲ", "Section III"),
    ("Section Ⅳ", "Section IV"),
    ("5 1.", "51."),
    ("5 2.", "52."),
    ("4 1.", "41."),
    ("4 2.", "42."),
    ("4 3.", "43."),
    ("4 4.", "44."),
    ("4 5.", "45."),
    ("4 6.", "46."),
    ("4 7.", "47."),
    ("4 8.", "48."),
    ("5 0.", "50."),
    ("4 1-", "41-"),
    ("4 1—", "41-"),
    # Systematic OCR CJK-in-English ligature/punctuation fixes
    ("聽", " "),
    ("con皿", "comm"),
    ("confi皿", "confirm"),
    ("e呻anc", "enhanc"),
    ("gree呻ouse", "greenhouse"),
    ("U呻ealthy", "Unhealthy"),
    ("fim函investment", "firm investment"),
    ("the伍m", "the firm"),
    ("伍ms", "firms"),
    ("him小er", "him/her"),
    ("him加r", "him/her"),
    ("perforn记d", "performed"),
    ("detern血es", "determines"),
    ("warn血g", "warming"),
    ("Fu门her", "Further"),
    ("buz研ord", "buzzword"),
    ("lifi. 动ack", "life-hack"),
    ("tern飞", "terms"),
    ("cu订ent", "current"),
    ("writing一and", "writing—and"),
    ("patterns一this", "patterns—this"),
    ("Dtretlons", "Directions"),
    ("(20 poins)", "(20 points)"),
    ("write nealy", "write neatly"),
]


def clean_ocr_noise(text: str) -> str:
    """Normalize common OCR spacing/punctuation quirks while keeping content intact."""
    s = text.replace("\r\n", "\n").replace("\r", "\n").replace("\xa0", " ")
    # Convert full-width digits, Latin letters, and ASCII punctuation commonly used in 2016/2020 PDFs
    trans = {}
    for code in range(0xFF10, 0xFF1A):
        trans[code] = chr(code - 0xFEE0)
    for code in range(0xFF21, 0xFF3B):
        trans[code] = chr(code - 0xFEE0)
    for code in range(0xFF41, 0xFF5B):
        trans[code] = chr(code - 0xFEE0)
    trans.update({0xFF0E: ".", 0xFF0C: ",", 0xFF1A: ":", 0xFF08: "(", 0xFF09: ")", 0xFF1B: ";", 0xFF1F: "?"})
    s = s.translate(trans)

    for old, new in OCR_CHAR_FIXES:
        s = s.replace(old, new)
    # Fix OCR split two-digit question numbers like "3 6." or "2 1."
    s = re.sub(r"(?m)^(\d)\s+(\d)\s*\.", r"\1\2.", s)
    # Fix common OCR bracket typos like "[Al", "CD]", "：c ]", "{C]", "[ B}", "[A!"
    s = re.sub(r"\[([A-G])l\b", r"[\1]", s)
    s = re.sub(r"[\{\[]\s*([A-Ga-g])\s*[\}\!\]]", lambda m: f"[{m.group(1).upper()}]", s)
    s = re.sub(r"\{\s*\[([A-G])\]", r"[\1]", s)
    s = re.sub(r"[:：]\s*([A-Da-d])\s*\]", lambda m: f"[{m.group(1).upper()}]", s)
    s = re.sub(r"\bCD\]", "[D]", s)
    s = re.sub(r"(?:^|\s)([B-D])\s*\]", r" [\1]", s)
    s = re.sub(r"\[\[([A-D])\]", r"[\1]", s)
    # Collapse excessive runs of spaces on a line
    lines = []
    for line in s.splitlines():
        cleaned = re.sub(r"[ \t]{2,}", " ", line).strip()
        lines.append(cleaned)
    return "\n".join(lines)


def strip_page_chrome(text: str) -> str:
    """Remove exam header/footer lines and third-party watermarks."""
    raw_lines = text.splitlines()
    non_empty_indices = [idx for idx, l in enumerate(raw_lines) if l.strip()]
    edge_indices = set(non_empty_indices[:2] + non_empty_indices[-2:])
    out = []
    for idx, line in enumerate(raw_lines):
        s = line.strip()
        if not s:
            out.append("")
            continue
        # Strip inline third-party promotional watermarks & year-prefixed page footers
        s = re.sub(r"\s*公众号\s*[:：]\s*\[.*?\]\s*持续免费分享各种考研干货\s*", " ", s).strip()
        s = re.sub(
            r"\s*20\d{2}\s*年\s*英语\s*[（(]?\s*[一二]\s*[）)]?\s*试题\s*第\s*[\d\s]+页\s*共\s*[\d\s]+页\s*",
            " ",
            s,
        ).strip()
        s = re.sub(
            r"\s*英语\s*[（(]?\s*[一二]\s*[）)]?\s*[试诚]题\s*[.,·\-]?\s*\d+\s*[.,·]?\s*[（(]?\s*共\s*[\d\s]+页\s*[）)]?\s*",
            " ",
            s,
        ).strip()
        if not s:
            continue
        if idx in edge_indices and (re.fullmatch(r"\d{1,2}", s) or re.fullmatch(r"-\s*\d{1,2}\s*-", s)):
            continue
        if re.match(r"^-\s*\d{1,2}\s*-$", s):
            continue
        if re.match(r"^20\d{2}\s*年全国硕士研究生.*(?:真题|试题).*$", s):
            continue
        if re.match(r"^(?:20\d{2}\s*年\s*)?英语\s*[（(]?[一二][）)]?\s*试题.*$", s):
            continue
        if re.match(r"^·?\s*第?\s*\d+\s*页\s*[（(]?共\s*[\d\s]+页[）)]?.*$", s):
            continue
        if "公众号" in s and "考研" in s:
            continue
        out.append(s)
    return "\n".join(out)


def join_wrapped_lines(lines: list[str]) -> list[str]:
    """Merge soft-wrapped lines within paragraphs while preserving blank-line splits and list markers."""
    paragraphs: list[str] = []
    buf: list[str] = []

    def flush():
        if not buf:
            return
        joined = buf[0]
        for nxt in buf[1:]:
            if joined.endswith("-") and len(joined) >= 2 and joined[-2].isalpha() and nxt and nxt[0].islower():
                joined = joined[:-1] + nxt
            else:
                joined = joined + " " + nxt
        paragraphs.append(re.sub(r" {2,}", " ", joined).strip())
        buf.clear()

    for line in lines:
        s = line.strip()
        if not s:
            flush()
            continue
        starts_marker = bool(
            re.match(r"^(?:\[[A-G]\]|[A-G]\.|(?:\d{1,2})\.\s|\(\d{2}\)\s|\d{2}\)\s|Text\s+\d|Part\s+[ABC]|Section\s+[IV]+|Directions)", s, re.I)
        )
        if starts_marker and buf:
            flush()
        buf.append(s)
    flush()
    return paragraphs


def parse_answer_key_page(text: str) -> tuple[int, dict[int, str]] | None:
    """Parse one page of 答案速查 PDF -> (year, {1..45: 'A'..'G'/'T'/'F'})."""
    if "答案速查" not in text or "题号" not in text:
        return None
    m = re.search(r"(20\d{2})\s*年", text)
    if not m:
        return None
    year = int(m.group(1))
    # Strip section headers and page title so 'Part B' / 'Text 1' / '答案速查' cannot pollute tokens.
    cleaned = re.sub(r"英语[一二]答案速查|统考英语答案速查", " ", text)
    cleaned = re.sub(r"\b(?:Section\s+[IV]+|Use\s+of\s+English|Text\s*\d|Part\s*[AB])\b", " ", cleaned, flags=re.I)
    tokens = re.findall(r"(?<![A-Za-z0-9])\d{1,2}(?![A-Za-z0-9])|(?<![A-Za-z0-9])[A-GT](?![A-Za-z0-9])|题号|答案", cleaned)
    answers: dict[int, str] = {}
    i = 0
    while i < len(tokens):
        if tokens[i] == "题号":
            i += 1
            nums: list[int] = []
            while i < len(tokens) and tokens[i].isdigit():
                nums.append(int(tokens[i]))
                i += 1
            if i < len(tokens) and tokens[i] == "答案":
                i += 1
                vals: list[str] = []
                while i < len(tokens) and re.fullmatch(r"[A-GT]", tokens[i]) and len(vals) < len(nums):
                    vals.append(tokens[i])
                    i += 1
                if len(nums) == len(vals):
                    for n, v in zip(nums, vals):
                        answers[n] = v
                continue
        i += 1
    if len(answers) < 45:
        return None
    return year, {k: answers[k] for k in range(1, 46) if k in answers}


def load_all_answer_keys(pdf_path: Path) -> dict[int, dict[int, str]]:
    """Load 2010-2026 objective answers (1..45) from an answer-key PDF."""
    doc = pymupdf.open(str(pdf_path))
    result: dict[int, dict[int, str]] = {}
    try:
        for page in doc:
            parsed = parse_answer_key_page(page.get_text())
            if parsed is None:
                continue
            year, ans = parsed
            if 2010 <= year <= 2026 and len(ans) == 45:
                result[year] = ans
    finally:
        doc.close()
    return result


def _cloze_monotonic_window(s: str, n: int, nums: list[int]) -> tuple[int, int]:
    """Return [lo, hi) bounded by already-placed neighboring [[k]] tokens."""
    lo = 0
    hi = len(s)
    for k in nums:
        if k < n:
            pos = s.find(f"[[{k}]]")
            if pos != -1:
                lo = max(lo, pos + len(f"[[{k}]]"))
        elif k > n:
            pos = s.find(f"[[{k}]]")
            if pos != -1:
                hi = min(hi, pos)
                break
    return (lo, hi) if lo < hi else (0, len(s))


def normalize_cloze_blanks(text: str, expected_numbers: list[int] | None = None) -> str:
    """Normalize cloze blank placeholders into [[1]]..[[20]] without altering years/numbers."""
    nums = expected_numbers if expected_numbers is not None else list(range(1, 21))
    s = text
    # 1. Bracketed / underlined blanks: _1_, __1__, [1], (1)
    for n in nums:
        s = re.sub(
            rf"(?<![\dA-Za-z])(?:_+\s*{n}\s*_+|\[{n}\]|\({n}\))(?![\dA-Za-z])",
            f" [[{n}]] ",
            s,
        )
    # 2. Standalone numbers 1..20 (may precede punctuation like '.' or ',')
    for n in nums:
        token = f"[[{n}]]"
        if token in s:
            continue
        lo, hi = _cloze_monotonic_window(s, n, nums)
        pattern = re.compile(rf"(?<![\dA-Za-z.\-\[\(]){n}(?!\d)(?![\-\]\):%])")
        for m in pattern.finditer(s, lo, hi):
            before = s[max(0, m.start() - 14) : m.start()].lower()
            after = s[m.end() : min(len(s), m.end() + 14)].lower()
            if re.search(r"(sheet|part|text|section|january|february|march|april|may|june|july|august|september|october|november|december)\s*$", before):
                continue
            if re.match(r"^\s*(?:points|%|percent|st|nd|rd|th|months|years|days|feet)\b", after):
                continue
            # Avoid decimal like 3.5 or thousands like 12,000 / 3,000
            if re.match(r"^\.\d", after) or re.search(r"\d\.$", before) or re.match(r"^,\d{3}\b", after):
                continue
            s = s[: m.start()] + token + s[m.end() :]
            break

    # 3. Glued OCR blanks (e.g. 'To8', '1those', 'others10', '7their', '12us') for still-missing numbers
    for n in nums:
        token = f"[[{n}]]"
        if token in s:
            continue
        lo, hi = _cloze_monotonic_window(s, n, nums)
        # Only match inside prose if not ordinal (1st, 2nd, 3rd, 4th) and not multi-digit number
        glued_pat = re.compile(
            rf"(?<![\d\[\(])(?<!\d\.)(?<![A-Za-z]\d){n}(?!(?:\d|st\b|nd\b|rd\b|th\b|\]\]))"
        )
        for m in glued_pat.finditer(s, lo, hi):
            before = s[max(0, m.start() - 14) : m.start()].lower()
            after = s[m.end() : min(len(s), m.end() + 14)].lower()
            if re.search(r"(sheet|part|text|section|january|february|march|april|may|june|july|august|september|october|november|december)\s*$", before):
                continue
            if re.match(r"^\s*(?:points|%|percent)\b", after) or re.match(r"^,\d{3}\b", after):
                continue
            s = s[: m.start()] + f" {token} " + s[m.end() :]
            break

    # 4. Repair OCR-corrupted blank 1 (e.g. ' L ' or ' ] ') when [[1]] is still missing and [[2]] exists
    if 1 in nums and "[[1]]" not in s:
        pos2 = s.find("[[2]]")
        search_area = s[:pos2] if pos2 != -1 else s
        replaced = re.sub(r"(?<=[A-Za-z,;])\s+(?:\]|L|I_|l_)\s+(?=[A-Za-z])", " [[1]] ", search_area, count=1)
        if replaced != search_area:
            s = replaced + (s[pos2:] if pos2 != -1 else "")

    # Tidy spacing around [[n]]
    s = re.sub(r"[ \t]*(\[\[\d{1,2}\]\])[ \t]*", r" \1 ", s)
    s = re.sub(r" +([,.;:!?])", r"\1", s)
    s = re.sub(r" {2,}", " ", s)
    return s.strip()


def detect_part_b_subtype(directions: str, answer_values: list[str]) -> str:
    """Identify Part B subtype from directions text and answer pool."""
    d = directions.lower()
    if all(v in {"T", "F"} for v in answer_values) or "true or false" in d:
        return "trueFalse"
    if "wrong order" in d or "reorganize these paragraphs" in d or "fill them into the numbered boxes" in d:
        return "paragraphOrdering"
    if "sentences have been removed" in d or "numbered blanks" in d:
        return "gapFilling"
    if "subheading" in d or "subtitle" in d:
        return "headingMatching"
    return "informationMatching"


def page_words_display_order(page: pymupdf.Page) -> list[tuple[float, float, float, float, str]]:
    """Return words in visual display coordinates (handling rotated PDFs like 2021 英一)."""
    raw_words = page.get_text("words")
    rot_mat = page.rotation_matrix
    out = []
    for w in raw_words:
        x0, y0, x1, y1, text = w[0], w[1], w[2], w[3], w[4]
        if page.rotation != 0:
            rect = pymupdf.Rect(x0, y0, x1, y1) * rot_mat
            x0, y0, x1, y1 = rect.x0, rect.y0, rect.x1, rect.y1
        out.append((x0, y0, x1, y1, text))
    return out


def page_blocks_sorted(page: pymupdf.Page) -> str:
    """Extract page text with blocks sorted top-to-bottom so floating boxes keep logical order."""
    blocks = page.get_text("blocks")
    rot_mat = page.rotation_matrix
    items = []
    for b in blocks:
        if len(b) < 5 or (len(b) >= 7 and b[6] != 0):
            continue
        x0, y0, x1, y1, text = b[0], b[1], b[2], b[3], b[4]
        if page.rotation != 0:
            rect = pymupdf.Rect(x0, y0, x1, y1) * rot_mat
            x0, y0, x1, y1 = rect.x0, rect.y0, rect.x1, rect.y1
        if text.strip():
            items.append((round(y0 / 10) * 10, x0, text.strip()))
    items.sort(key=lambda t: (t[0], t[1]))
    return "\n".join(t[2] for t in items)


def extract_cloze_questions_from_words(page: pymupdf.Page) -> list[dict[str, Any]] | None:
    """Reconstruct 4-column Cloze options (1..20) by visual (y, x) coordinates."""
    raw_words = page.get_text("words")
    words = [(w[0], w[1], w[2], w[3], w[4]) for w in raw_words]
    is_rot180 = page.rotation == 180
    # Group into visual horizontal rows by raw y (ascending normally, descending for rot=180)
    words.sort(key=lambda w: (-w[1] if is_rot180 else w[1], w[0]))
    rows: list[list[tuple[float, float, float, float, str]]] = []
    for w in words:
        if not rows or abs(w[1] - rows[-1][0][1]) > 8.5:
            rows.append([w])
        else:
            rows[-1].append(w)

    page_w = page.rect.width or 515.0
    parsed: dict[int, dict[str, str]] = {}
    for row in rows:
        row.sort(key=lambda w: w[0])
        line_text = clean_ocr_noise(" ".join(w[4] for w in row))
        # Find question number (at start of row normally, or anywhere in row if rot=180)
        m_num = re.search(r"(?:^|\s)(\d{1,2})\s*\.", line_text)
        if not m_num:
            continue
        qnum = int(m_num.group(1))
        if not (1 <= qnum <= 20):
            continue

        if not is_rot180:
            opts = parse_four_options_from_text(line_text)
            if opts:
                parsed[qnum] = {o["label"]: o["text"] for o in opts}
                continue
        else:
            # On rot=180 pages, line_text contains [D]..[C]..[B]..[A] in reverse column order; parse segments by [A]..[D]
            seg_text = re.sub(rf"\b{qnum}\s*\.", " ", line_text)
            segs = list(re.finditer(r"\[([A-D])\]\.?", seg_text))
            if len(segs) == 4 and {m.group(1) for m in segs} == {"A", "B", "C", "D"}:
                row_map = {}
                for idx, m in enumerate(segs):
                    end = segs[idx + 1].start() if idx + 1 < len(segs) else len(seg_text)
                    val = re.sub(r"\s+", " ", seg_text[m.end() : end]).strip()
                    if val:
                        row_map[m.group(1)] = val
                if len(row_map) == 4:
                    parsed[qnum] = row_map
                    continue

        # 4-column x-band fallback (D,C,B,A left-to-right for rot=180; A,B,C,D normally)
        if is_rot180:
            col_bounds = [
                ("D", 0.0, 0.275 * page_w),
                ("C", 0.275 * page_w, 0.49 * page_w),
                ("B", 0.49 * page_w, 0.70 * page_w),
                ("A", 0.70 * page_w, 1.1 * page_w),
            ]
        else:
            col_bounds = [
                ("A", 0.12 * page_w, 0.355 * page_w),
                ("B", 0.355 * page_w, 0.535 * page_w),
                ("C", 0.535 * page_w, 0.735 * page_w),
                ("D", 0.735 * page_w, 1.1 * page_w),
            ]

        cols: dict[str, list[str]] = {"A": [], "B": [], "C": [], "D": []}
        for tok in row:
            cx = tok[0]
            txt = clean_ocr_noise(tok[4])
            if re.fullmatch(rf"{qnum}\.?", txt):
                continue
            txt = re.sub(rf"^{qnum}\s*\.\s*", "", txt)
            txt = re.sub(r"^(?:\[[A-D]\]\.?|[A-D]\.|\[|\]|\.)+", "", txt).strip()
            txt = re.sub(r"\[[A-D]\]?$", "", txt).strip()
            if not txt or txt in {"[", "]", "A", "B", "C", "D"}:
                continue
            for label, lo, hi in col_bounds:
                if lo <= cx < hi:
                    cols[label].append(txt)
                    break
        if all(cols[l] for l in "ABCD"):
            parsed[qnum] = {l: " ".join(cols[l]).strip() for l in "ABCD"}

    if len(parsed) < 15:
        return None
    out = []
    for qnum in range(1, 21):
        if qnum not in parsed:
            continue
        out.append(
            {
                "number": qnum,
                "stem": "",
                "options": [{"label": l, "text": parsed[qnum][l]} for l in "ABCD"],
            }
        )
    return out


def parse_four_options_from_text(text: str) -> list[dict[str, str]] | None:
    """Parse A/B/C/D options from a question block or single line."""
    s = clean_ocr_noise(text)
    # Try bracket style [A] ... [B] ... [C] ... [D] ...
    m = re.search(
        r"\[A\]\s*(.+?)\s*\[B\]\s*(.+?)\s*\[C\]\s*(.+?)\s*\[D\]\s*(.+)$",
        s,
        re.S,
    )
    if not m:
        # Try dot style A. ... B. ... C. ... D. ... (allow missing dot or missing space after dot)
        m = re.search(
            r"(?:^|\s)A\.?\s*(.+?)\s+B\.?\s*(.+?)\s+C\.?\s*(.+?)\s+D\.?\s*(.+)$",
            s,
            re.S,
        )
    if not m:
        return None
    vals = [re.sub(r"\s+", " ", m.group(i)).strip() for i in range(1, 5)]
    if any(not v for v in vals):
        return None
    return [{"label": l, "text": v} for l, v in zip("ABCD", vals)]


def parse_cloze_questions_from_text(text: str) -> list[dict[str, Any]]:
    """Parse 1..20 cloze questions from linear text (such as 手译版 or digital PDFs)."""
    s = clean_ocr_noise(text)
    chunks = re.split(r"(?:^|\n)\s*(\d{1,2})\.\s*", s)
    parsed: dict[int, dict[str, Any]] = {}
    i = 1
    while i + 1 < len(chunks):
        qnum = int(chunks[i])
        body = chunks[i + 1].strip()
        i += 2
        if not (1 <= qnum <= 20):
            continue
        opts = parse_four_options_from_text(body)
        if opts:
            parsed[qnum] = {"number": qnum, "stem": "", "options": opts}
    return [parsed[n] for n in sorted(parsed)]


def parse_reading_section(text: str, start_q: int) -> tuple[str, list[str], list[dict[str, Any]]]:
    """Split a Reading Text unit into (directions, passage_paragraphs, 5 questions)."""
    s = clean_ocr_noise(text)
    # Find first question number start_q
    q_pat = re.compile(rf"(?:^|\n)\s*{start_q}\s*\.\s*")
    m_first = q_pat.search(s)
    if not m_first:
        return "", join_wrapped_lines(s.splitlines()), []

    passage_raw = s[: m_first.start()].strip()
    questions_raw = s[m_first.start() :].strip()

    # Clean leading 'Text X' title
    passage_lines = [l for l in passage_raw.splitlines()]
    while passage_lines and (not passage_lines[0].strip() or re.match(r"^Text\s*[1-4]$", passage_lines[0].strip(), re.I)):
        passage_lines.pop(0)
    paragraphs = join_wrapped_lines(passage_lines)

    # Split questions start_q .. start_q + 4 (allow optional space before/after dot, e.g. '22 .Which' or '33.The')
    expected_nums = list(range(start_q, start_q + 5))
    num_alt = "|".join(str(n) for n in expected_nums)
    parts = re.split(rf"(?:^|\n)\s*({num_alt})\s*\.\s*", questions_raw)
    questions: list[dict[str, Any]] = []
    i = 1
    while i + 1 < len(parts):
        qnum = int(parts[i])
        qbody = parts[i + 1].strip()
        i += 2
        # Split stem from options ([A] or A. or newline + standalone A before lowercase option text)
        opt_start = re.search(r"(?:(?:^|\n|\s)(?:\[A\]|A\.(?=\s*\S))|\n\s*A(?=\s+[a-z]))\s*", qbody)
        if opt_start:
            stem = re.sub(r"\s+", " ", qbody[: opt_start.start()]).strip()
            opts = parse_four_options_from_text(qbody[opt_start.start() :]) or []
        else:
            stem = re.sub(r"\s+", " ", qbody).strip()
            opts = []
        questions.append({"number": qnum, "stem": stem, "options": opts})

    return "", paragraphs, questions


def parse_labeled_options_ag(
    text: str, *, single_line_last: bool = False
) -> tuple[list[dict[str, str]], str]:
    """Extract A..G option pool items from Part B text.

    Returns (items, trailing_after_last) where trailing_after_last captures
    any passage title/intro that immediately follows a single-line [G] subheading.
    """
    s = clean_ocr_noise(text)
    # Match [A]..[G] anywhere after whitespace/start, or A. .. G. at line starts
    matches = list(re.finditer(r"(?:(?:^|\s)\[([A-G])\]|(?:^|\n)\s*([A-G])\.)\s*", s))
    if not matches:
        return [], ""
    items: list[dict[str, str]] = []
    seen = set()
    trailing_after_last = ""
    for idx, m in enumerate(matches):
        label = (m.group(1) or m.group(2)).upper()
        end = matches[idx + 1].start() if idx + 1 < len(matches) else len(s)
        raw_body = s[m.end() : end].strip()
        # Cut any trailing numbered question 41..45 (handles '41. ', '41.___', '(41) ', '41) ')
        q_cut = re.search(r"\n\s*(?:4[1-5]\s*[\.)]|\(4[1-5]\))", raw_body)
        body = raw_body[: q_cut.start()].strip() if q_cut else raw_body
        if single_line_last and idx == len(matches) - 1:
            body_lines = [ln for ln in body.splitlines() if ln.strip()]
            if len(body_lines) > 1:
                first_line = body_lines[0].strip()
                trailing_after_last = "\n".join(body_lines[1:]).strip()
                body = first_line
        body_paras = join_wrapped_lines(body.splitlines())
        clean_body = "\n".join(body_paras).strip()
        if label not in seen and clean_body:
            seen.add(label)
            items.append({"label": label, "text": clean_body})
    items.sort(key=lambda o: o["label"])
    return items, trailing_after_last


def parse_part_b(text: str, answers: dict[int, str]) -> dict[str, Any]:
    """Parse Part B into unified PartBData fields."""
    s = clean_ocr_noise(strip_page_chrome(text))
    # Extract Directions
    m_dir = re.search(
        r"Directions\s*[:;]\s*(.+?)(?:\n\s*(?:\[?[A-G]\]?\.|\d{2}\.|[A-Z][a-z]+|\(10\s*points\)))",
        s,
        re.S | re.I,
    )
    directions = ""
    body = s
    if m_dir:
        # Include up to "(10 points)" if present
        m_pts = re.search(r"Directions\s*[:;]\s*(.+?\(\s*10\s*points\s*\))", s, re.S | re.I)
        if m_pts:
            directions = re.sub(r"\s+", " ", m_pts.group(1)).strip()
            body = s[m_pts.end() :].strip()
        else:
            directions = re.sub(r"\s+", " ", m_dir.group(1)).strip()
            body = s[m_dir.end() :].strip()

    ans_list = [answers.get(n, "") for n in range(41, 46)]
    subtype = detect_part_b_subtype(directions, ans_list)

    if subtype == "trueFalse":
        # 2010 English 2: passage followed by 41..45 statements
        m_q = re.search(r"(?:^|\n)\s*41\.\s+", body)
        passage_raw = body[: m_q.start()].strip() if m_q else body
        q_raw = body[m_q.start() :].strip() if m_q else ""
        paragraphs = join_wrapped_lines(passage_raw.splitlines())
        parts = re.split(r"(?:^|\n)\s*(41|42|43|44|45)\.\s+", q_raw)
        questions = []
        i = 1
        while i + 1 < len(parts):
            qn = int(parts[i])
            st = re.sub(r"\s+", " ", parts[i + 1]).strip()
            questions.append(
                {
                    "number": qn,
                    "stem": st,
                    "options": [],
                    "correctOption": answers.get(qn, ""),
                    "points": 2.0,
                }
            )
            i += 2
        return {
            "directions": directions,
            "paragraphs": paragraphs,
            "partBSubtype": subtype,
            "sequenceSlots": None,
            "optionPool": [
                {"label": "T", "text": "True（正确）"},
                {"label": "F", "text": "False（错误）"},
            ],
            "questions": questions,
        }

    option_pool, trailing_intro = parse_labeled_options_ag(
        body, single_line_last=(subtype == "headingMatching")
    )
    paragraphs: list[str] = []
    sequence_slots: list[dict[str, Any]] | None = None
    questions: list[dict[str, Any]] = []

    if subtype == "paragraphOrdering":
        # Detect fixed paragraph anchors from directions or inline boxes (e.g. 'Paragraph E has been...' or '41 -> E -> 42')
        fixed_map: dict[int, str] = {}
        # Pattern: "41 -> E -> 42 -> 43 -> F -> 44 -> 45" or "41 — E — 42" or "A  41  42 ..."
        box_tokens = re.findall(r"\b(4[1-5]|[A-G])\b", body[:600])
        # Build slots if 41..45 and 2 fixed letters appear in order near start
        if all(str(n) in box_tokens for n in range(41, 46)):
            seen_slots = []
            for tok in box_tokens:
                if tok in {"41", "42", "43", "44", "45"} and not any(
                    not sl["isFixed"] and sl["questionNumber"] == int(tok) for sl in seen_slots
                ):
                    seen_slots.append({"isFixed": False, "fixedLabel": None, "questionNumber": int(tok)})
                elif tok in {"A", "B", "C", "D", "E", "F", "G"} and tok not in ans_list and not any(
                    sl["isFixed"] and sl["fixedLabel"] == tok for sl in seen_slots
                ):
                    seen_slots.append({"isFixed": True, "fixedLabel": tok, "questionNumber": None})
            if sum(1 for sl in seen_slots if not sl["isFixed"]) == 5:
                sequence_slots = seen_slots
        if sequence_slots is None:
            # Fallback: infer 2 fixed anchors from optionPool minus answers
            fixed_letters = [o["label"] for o in option_pool if o["label"] not in set(ans_list)]
            sequence_slots = [{"isFixed": False, "fixedLabel": None, "questionNumber": n} for n in range(41, 46)]
            if fixed_letters:
                paragraphs.append(f"已固定基准段落：{'、'.join(fixed_letters)}（请按顺序将其余段落填入 41–45 空位）")

        for qn in range(41, 46):
            questions.append(
                {
                    "number": qn,
                    "stem": f"第 {qn} 顺序位置",
                    "options": [],
                    "correctOption": answers.get(qn, ""),
                    "points": 2.0,
                }
            )
    elif subtype == "gapFilling":
        # Remove option pool lines [A]..[G] from passage (allow missing space after [A])
        m_pool = re.search(r"(?:^|\n)\s*\[A\]\s*", body)
        passage_raw = body[: m_pool.start()].strip() if m_pool else body
        for n in range(41, 46):
            passage_raw = re.sub(
                rf"(?:\({n}\)|\[{n}\]|\b{n}\b)[_\s—\-]*_{2,}|_{2,}\s*{n}\s*_{2,}|\({n}\)\s*_+",
                f" [[{n}]] ",
                passage_raw,
            )
        # Also catch "(41)" or "41)" followed by blank or at line end, or OCR "(4.5)"
        for n in range(41, 46):
            if f"[[{n}]]" not in passage_raw:
                passage_raw = re.sub(rf"(?:\({n}\)|{n}\))\s*(?:_+)?", f" [[{n}]] ", passage_raw, count=1)
            if f"[[{n}]]" not in passage_raw:
                d1, d2 = str(n)[0], str(n)[1]
                passage_raw = re.sub(rf"\(\s*{d1}\.{d2}\s*\)\s*(?:_+)?", f" [[{n}]] ", passage_raw, count=1)
        paragraphs = join_wrapped_lines(passage_raw.splitlines())
        for qn in range(41, 46):
            questions.append(
                {
                    "number": qn,
                    "stem": f"空位 [[{qn}]]",
                    "options": [],
                    "correctOption": answers.get(qn, ""),
                    "points": 2.0,
                }
            )
    else:
        # headingMatching or informationMatching
        # Questions 41..45 may appear as `41. ____`, `(41) Name`, or `41. Person / Statement`
        parts = re.split(
            r"(?:^|\n)\s*(?:\(\s*(41|42|43|44|45)\s*\)|(41|42|43|44|45)\s*\.)\s*",
            body,
        )
        stems: dict[int, str] = {}
        i = 1
        while i + 2 < len(parts):
            qn_str = parts[i] or parts[i + 1]
            raw_seg = parts[i + 2]
            i += 3
            if not qn_str:
                continue
            qn = int(qn_str)
            # Cut at next [A] option if pool follows stems
            cut = re.search(r"(?:^|\n)\s*(?:\[A\]|A\.)\s*", raw_seg)
            seg = raw_seg[: cut.start()] if cut else raw_seg
            cleaned_seg = re.sub(r"^_+\s*", "", seg.strip())
            stems[qn] = re.sub(r"\s+", " ", cleaned_seg).strip() or f"第 {qn} 题"

        # Clean passage paragraphs excluding [A]..[G] option pool
        m_pool = re.search(r"(?:^|\n)\s*(?:\[A\]|A\.)\s*", body)
        if m_pool:
            before_pool = body[: m_pool.start()].strip()
            paragraphs = join_wrapped_lines(before_pool.splitlines())
        if not paragraphs and trailing_intro:
            paragraphs = join_wrapped_lines(trailing_intro.splitlines())
        for qn in range(41, 46):
            questions.append(
                {
                    "number": qn,
                    "stem": stems.get(qn, f"第 {qn} 段 / 第 {qn} 项"),
                    "options": [],
                    "correctOption": answers.get(qn, ""),
                    "points": 2.0,
                }
            )

    return {
        "directions": directions,
        "paragraphs": paragraphs,
        "partBSubtype": subtype,
        "sequenceSlots": sequence_slots,
        "optionPool": option_pool[:7],
        "questions": questions,
    }


def parse_translation_unit(text: str, exam_type: str) -> dict[str, Any]:
    """Parse Translation section into paragraphs and subjectiveItems."""
    s = clean_ocr_noise(strip_page_chrome(text))
    m_dir = re.search(r"Directions:\s*(.+?\(\s*\d{2}\s*points\s*\))", s, re.S | re.I)
    directions = re.sub(r"\s+", " ", m_dir.group(1)).strip() if m_dir else "Translate into Chinese."
    body = s[m_dir.end() :].strip() if m_dir else s
    paragraphs = join_wrapped_lines(body.splitlines())

    if exam_type == "english2":
        return {
            "unitId": "translation",
            "sectionKind": "translation",
            "title": "Section III Translation",
            "directions": directions,
            "paragraphs": paragraphs,
            "subjectiveItems": [
                {
                    "number": 46,
                    "promptText": "\n\n".join(paragraphs),
                    "wordTargetMin": None,
                    "wordTargetMax": None,
                    "imageAssetPath": None,
                    "visualContext": None,
                    "maxScore": 15.0,
                }
            ],
        }

    # English 1: extract sentences (46)..(50) or 46)..50)
    full = " ".join(paragraphs)
    items: list[dict[str, Any]] = []
    for n in range(46, 51):
        m = re.search(rf"(?:\({n}\)|{n}\))\s*(.+?)(?=(?:\({n+1}\)|{n+1}\)|[.!?](?:\s|$)))", full, re.S)
        if m:
            sent = re.sub(r"\s+", " ", m.group(1)).strip()
            # Append sentence-ending punctuation if captured right before it
            end_pos = m.end()
            if end_pos < len(full) and full[end_pos] in ".!?":
                sent += full[end_pos]
        else:
            sent = f"请对照左侧原文第 ({n}) 句作答。"
        items.append(
            {
                "number": n,
                "promptText": sent,
                "wordTargetMin": None,
                "wordTargetMax": None,
                "imageAssetPath": None,
                "visualContext": None,
                "maxScore": 2.0,
            }
        )
    return {
        "unitId": "translation",
        "sectionKind": "translation",
        "title": "Part C Translation",
        "directions": directions,
        "paragraphs": paragraphs,
        "subjectiveItems": items,
    }


def _is_writing_footer_block(rect: pymupdf.Rect, txt: str, page_height: float) -> bool:
    """Return True if a PDF text block near the bottom edge is a page number or exam footer."""
    s = txt.strip()
    if not s:
        return True
    if "公众号" in s and "考研" in s:
        return True
    if re.search(r"第\s*[\d\s]+页|共\s*[\d\s]+页|(?:20\d{2}\s*年\s*)?英语\s*[（(]?\s*[一二]\s*[）)]?\s*试题", s):
        return True
    if rect.y0 >= page_height - 72 and (
        re.fullmatch(r"\d{1,2}", s) or re.fullmatch(r"-\s*\d{1,2}\s*-", s)
    ):
        return True
    return False


def _compute_tight_crop_rect(
    page: pymupdf.Page,
    crop_rect: pymupdf.Rect,
    scale: float = 2.0,
    pad_px: int = 24,
) -> tuple[pymupdf.Pixmap, bool]:
    """Render crop_rect at `scale` and re-render tightened around non-white ink."""
    mat = pymupdf.Matrix(scale, scale)
    pix = page.get_pixmap(matrix=mat, clip=crop_rect, alpha=False)
    w, h, n = pix.width, pix.height, pix.n
    if w <= 0 or h <= 0 or n < 3:
        return pix, False
    samples = memoryview(pix.samples)
    row_stride = w * n
    min_y, max_y = h, -1
    min_x, max_x = w, -1
    non_white = 0
    for y in range(0, h, 2):
        base = y * row_stride
        row_has_ink = False
        for x in range(0, w, 2):
            off = base + x * n
            if samples[off] < 245 or samples[off + 1] < 245 or samples[off + 2] < 245:
                non_white += 1
                row_has_ink = True
                if x < min_x:
                    min_x = x
                if x > max_x:
                    max_x = x
        if row_has_ink:
            if y < min_y:
                min_y = y
            if y > max_y:
                max_y = y
    if non_white < 40 or max_y < min_y or max_x < min_x:
        return pix, False
    x0_px = max(0, min_x - pad_px)
    y0_px = max(0, min_y - pad_px)
    x1_px = min(w, max_x + pad_px + 2)
    y1_px = min(h, max_y + pad_px + 2)
    if x1_px - x0_px < 40 or y1_px - y0_px < 40:
        return pix, True
    tight_rect = pymupdf.Rect(
        crop_rect.x0 + x0_px / scale,
        crop_rect.y0 + y0_px / scale,
        crop_rect.x0 + x1_px / scale,
        crop_rect.y0 + y1_px / scale,
    )
    tight_pix = page.get_pixmap(matrix=mat, clip=tight_rect, alpha=False)
    return tight_pix, True


def _truncate_writing_prompt(prompt: str, *, is_part_b: bool) -> str:
    """Keep only pure English Directions and strip trailing chart/cartoon text or noise."""
    s = prompt.strip()
    if not s:
        return s
    if is_part_b:
        # Stop right after the FIRST '(15 points)' or '(20 points)' (including OCR typo 'poins')
        m_pts = re.search(r"\(\s*(?:15|20)\s*points?\s*\)", s, re.I)
        if m_pts:
            return s[: m_pts.end()].strip()
        m_sheet = re.search(r"on\s+(?:the\s+)?ANSWER\s*SHEET\s*\.?", s, re.I)
        if m_sheet:
            return s[: m_sheet.end()].strip()
        m_comm = re.search(r"give\s+your\s+comments\s*\.?", s, re.I)
        if m_comm:
            return s[: m_comm.end()].strip()
    else:
        m_pts = re.search(r"\(\s*10\s*points?\s*\)", s, re.I)
        if m_pts:
            return s[: m_pts.end()].strip()
    return s


def crop_writing_part_b_image(doc: pymupdf.Document, out_png: Path) -> tuple[bool, str | None]:
    """Crop Writing Part B chart/cartoon image at 2x DPI and extract clean chart text as visualContext."""
    target_page = doc[-1]
    page_text = page_blocks_sorted(target_page)
    # Handle 2023 English 2 where p14 is scanned image without text layer for Part B
    has_part_b_text = bool(re.search(r"Part\s*B|\b(?:48|52)\.\s*Directions", page_text, re.I))

    if not has_part_b_text and len(target_page.get_images()) >= 1:
        # Full page scan of Part B (e.g. 2023 English 2 p14)
        crop_rect = pymupdf.Rect(
            target_page.rect.x0 + 18,
            target_page.rect.y0 + 18,
            target_page.rect.x1 - 18,
            target_page.rect.y1 - 48,
        )
        pix, _ = _compute_tight_crop_rect(target_page, crop_rect, scale=2.0, pad_px=24)
        out_png.parent.mkdir(parents=True, exist_ok=True)
        pix.save(str(out_png))
        return True, None

    page_h = target_page.rect.height
    blocks = target_page.get_text("blocks")
    rot_mat = target_page.rotation_matrix
    sorted_blocks: list[tuple[pymupdf.Rect, str]] = []
    for b in blocks:
        if len(b) < 5 or (len(b) >= 7 and b[6] != 0):
            continue
        r = pymupdf.Rect(b[0], b[1], b[2], b[3])
        if target_page.rotation != 0:
            r = r * rot_mat
        txt = b[4].strip()
        if txt:
            sorted_blocks.append((r, txt))
    sorted_blocks.sort(key=lambda t: (t[0].y0, t[0].x0))

    # Pass 1: find true bottom of Part B Directions block
    found_part_b_y: float | None = None
    directions_bottom_y: float | None = None
    directions_closed = False
    for r, txt in sorted_blocks:
        if re.search(r"Part\s*B|\b(?:48|52)\.\s*(?:Directions|Dtretlons)", txt, re.I):
            found_part_b_y = r.y0
            directions_bottom_y = r.y1
            if re.search(r"\(\s*(?:15|20)\s*points?\s*\)|\(\s*20\s*poins\s*\)", txt, re.I):
                directions_closed = True
            continue
        if found_part_b_y is None or directions_closed:
            continue
        if "Yours," in txt or "Dear Li Ming" in txt or "Hi Li Ming" in txt:
            continue
        if _is_writing_footer_block(r, txt, page_h):
            continue
        # Stop expanding directions once chart content starts (CJK, %, or standalone numeric labels)
        if re.search(r"[\u4e00-\u9fff]|%", txt) or re.fullmatch(r"[\d.,\s\-]+", txt):
            directions_closed = True
            continue
        if re.search(
            r"Write\s+an\s+essay|In\s+your\s+(?:essay|writing)|1\)|2\)|3\)|ANSWER\s*SHEET|\(\s*(?:15|20)\s*poin|should\s+write|give\s+your\s+comments|interpret\s+the|describe\s+the",
            txt,
            re.I,
        ):
            directions_bottom_y = max(directions_bottom_y or r.y1, r.y1)
            if re.search(r"\(\s*(?:15|20)\s*poin|ANSWER\s*SHEET", txt, re.I):
                directions_closed = True

    y_start = page_h * 0.42
    if directions_bottom_y is not None:
        y_start = min(directions_bottom_y + 1, page_h * 0.72)

    # Pass 2: determine y_end above footer/page-number/floating email, and collect only chart texts
    y_end = page_h - 20
    chart_texts: list[str] = []
    for r, txt in sorted_blocks:
        if r.y0 < y_start - 4:
            continue
        if ("Yours," in txt or "Dear Li Ming" in txt or "Hi Li Ming" in txt) and r.y0 > y_start + 80:
            y_end = min(y_end, r.y0 - 6)
            continue
        if _is_writing_footer_block(r, txt, page_h):
            if r.y0 > y_start + 40:
                y_end = min(y_end, r.y0 - 6)
            continue
        cleaned = re.sub(r"\s+", " ", txt).strip()
        if cleaned:
            chart_texts.append(cleaned)

    if y_end - y_start < 80:
        y_start = max(target_page.rect.y0 + 36, y_end - 260)

    crop_rect = pymupdf.Rect(target_page.rect.x0 + 24, y_start, target_page.rect.x1 - 24, y_end)
    pix, has_ink = _compute_tight_crop_rect(target_page, crop_rect, scale=2.0, pad_px=24)
    if not has_ink:
        return False, None

    out_png.parent.mkdir(parents=True, exist_ok=True)
    pix.save(str(out_png))
    visual_ctx = "\n".join(t for t in chart_texts if t).strip() or None
    return True, visual_ctx


def parse_writing_units(
    text: str,
    exam_type: str,
    year: int,
    image_rel_path: str | None,
    visual_context: str | None,
) -> tuple[dict[str, Any], dict[str, Any]]:
    """Parse Writing Part A & Part B units."""
    s = clean_ocr_noise(strip_page_chrome(text))
    part_a_num = 51 if exam_type == "english1" else 47
    part_b_num = 52 if exam_type == "english1" else 48
    part_b_max = 20.0 if exam_type == "english1" else 15.0
    part_b_min_w, part_b_max_w = (160, 200) if exam_type == "english1" else (140, 170)

    m_b = re.search(r"(?:^|\n)\s*Part\s*B\b", s, re.I)
    part_a_raw = s[: m_b.start()].strip() if m_b else s
    part_b_raw = s[m_b.start() :].strip() if m_b else ""

    # Clean Part A header and truncate trailing noise after (10 points)
    part_a_lines = [
        l for l in part_a_raw.splitlines() if not re.match(r"^(?:Section\s+[IV]+.*Writing|Part\s*A)$", l.strip(), re.I)
    ]
    part_a_prompt = _truncate_writing_prompt(
        "\n".join(join_wrapped_lines(part_a_lines)).strip(), is_part_b=False
    )
    if not part_a_prompt:
        part_a_prompt = f"{part_a_num}. Write a practical essay in about 100 words."

    # Clean Part B header and strictly keep only pure English Directions (no chart labels/data)
    part_b_lines = [l for l in part_b_raw.splitlines() if not re.match(r"^Part\s*B$", l.strip(), re.I)]
    part_b_prompt = _truncate_writing_prompt(
        "\n".join(join_wrapped_lines(part_b_lines)).strip(), is_part_b=True
    )
    if not part_b_prompt:
        part_b_prompt = f"{part_b_num}. Write an essay based on the picture/chart below."

    unit_a = {
        "unitId": "writing_a",
        "sectionKind": "writingA",
        "title": "Writing Part A",
        "directions": f"Part A (Question {part_a_num}, 10 points)",
        "paragraphs": [part_a_prompt],
        "subjectiveItems": [
            {
                "number": part_a_num,
                "promptText": part_a_prompt,
                "wordTargetMin": 90,
                "wordTargetMax": 120,
                "imageAssetPath": None,
                "visualContext": None,
                "maxScore": 10.0,
            }
        ],
    }
    unit_b = {
        "unitId": "writing_b",
        "sectionKind": "writingB",
        "title": "Writing Part B",
        "directions": f"Part B (Question {part_b_num}, {int(part_b_max)} points)",
        "paragraphs": [part_b_prompt],
        "subjectiveItems": [
            {
                "number": part_b_num,
                "promptText": part_b_prompt,
                "wordTargetMin": part_b_min_w,
                "wordTargetMax": part_b_max_w,
                "imageAssetPath": image_rel_path,
                "visualContext": visual_context,
                "maxScore": part_b_max,
            }
        ],
    }
    return unit_a, unit_b


def apply_override(paper: dict[str, Any], override: dict[str, Any]) -> dict[str, Any]:
    """Deterministically merge an override JSON file into an extracted paper dict."""
    merged = copy.deepcopy(paper)
    for k, v in override.items():
        if k != "units":
            merged[k] = v
    unit_overrides = override.get("units", {})
    if isinstance(unit_overrides, dict):
        for unit in merged.get("units", []):
            uid = unit.get("unitId")
            if uid not in unit_overrides or not isinstance(unit_overrides[uid], dict):
                continue
            patch = unit_overrides[uid]
            for uk, uv in patch.items():
                if uk == "paragraphReplacements" and isinstance(uv, list):
                    paras = unit.get("paragraphs", [])
                    new_paras = []
                    for p in paras:
                        for old_s, new_s in uv:
                            p = p.replace(old_s, new_s)
                        new_paras.append(p)
                    unit["paragraphs"] = new_paras
                elif uk == "questionPatches" and isinstance(uv, dict):
                    qs = unit.get("questions", [])
                    by_num = {q["number"]: q for q in qs}
                    for qn_str, q_patch in uv.items():
                        qn = int(qn_str)
                        if qn in by_num:
                            by_num[qn].update(q_patch)
                        else:
                            new_q = {"number": qn, **q_patch}
                            qs.append(new_q)
                    qs.sort(key=lambda q: q["number"])
                    unit["questions"] = qs
                elif uk == "subjectiveItemPatches" and isinstance(uv, dict):
                    subs = unit.get("subjectiveItems", [])
                    by_num = {it["number"]: it for it in subs}
                    for sn_str, s_patch in uv.items():
                        sn = int(sn_str)
                        if sn in by_num:
                            by_num[sn].update(s_patch)
                    unit["subjectiveItems"] = subs
                else:
                    unit[uk] = uv
    return merged


def validate_paper(paper: dict[str, Any], assets_root: Path | None = None) -> list[str]:
    """Strict quality gate for a single Kaoyan paper. Returns error list (empty == PASS)."""
    errors: list[str] = []
    pid = paper.get("paperId", "unknown")
    exam_type = paper.get("examType")
    units = paper.get("units", [])
    expected_ids = [
        "cloze",
        "reading_1",
        "reading_2",
        "reading_3",
        "reading_4",
        "part_b",
        "translation",
        "writing_a",
        "writing_b",
    ]
    actual_ids = [u.get("unitId") for u in units]
    if actual_ids != expected_ids:
        errors.append(f"{pid}: unitIds mismatch {actual_ids} != {expected_ids}")
        return errors

    by_id = {u["unitId"]: u for u in units}

    # 1. Cloze (1..20)
    cloze = by_id["cloze"]
    cloze_text = "\n".join(cloze.get("paragraphs", []))
    missing_blanks = [n for n in range(1, 21) if f"[[{n}]]" not in cloze_text]
    for n in missing_blanks:
        errors.append(f"{pid}: cloze missing blank [[{n}]]")
    cloze_blanks = [int(x) for x in re.findall(r"\[\[(\d+)\]\]", cloze_text)]
    if not missing_blanks and cloze_blanks != list(range(1, 21)):
        errors.append(f"{pid}: cloze blanks must be unique 1..20 in order, got {cloze_blanks}")
    cloze_qs = {q["number"]: q for q in cloze.get("questions", [])}
    for n in range(1, 21):
        q = cloze_qs.get(n)
        if not q:
            errors.append(f"{pid}: cloze missing question {n}")
            continue
        opts = q.get("options", [])
        if [o.get("label") for o in opts] != ["A", "B", "C", "D"] or any(not o.get("text") for o in opts):
            errors.append(f"{pid}: cloze Q{n} invalid options {opts}")
        if q.get("correctOption") not in {"A", "B", "C", "D"}:
            errors.append(f"{pid}: cloze Q{n} invalid answer {q.get('correctOption')}")

    # 2. Reading 1..4 (21..40)
    for idx in range(4):
        uid = f"reading_{idx + 1}"
        ru = by_id[uid]
        if not ru.get("paragraphs") or sum(len(p) for p in ru["paragraphs"]) < 80:
            errors.append(f"{pid}: {uid} passage empty/too short")
        rqs = {q["number"]: q for q in ru.get("questions", [])}
        start = 21 + idx * 5
        for n in range(start, start + 5):
            q = rqs.get(n)
            if not q:
                errors.append(f"{pid}: {uid} missing Q{n}")
                continue
            if not q.get("stem"):
                errors.append(f"{pid}: {uid} Q{n} empty stem")
            opts = q.get("options", [])
            if [o.get("label") for o in opts] != ["A", "B", "C", "D"] or any(not o.get("text") for o in opts):
                errors.append(f"{pid}: {uid} Q{n} invalid options")
            if q.get("correctOption") not in {"A", "B", "C", "D"}:
                errors.append(f"{pid}: {uid} Q{n} invalid answer {q.get('correctOption')}")

    # 3. Part B (41..45)
    pb = by_id["part_b"]
    subtype = pb.get("partBSubtype")
    valid_subtypes = {"gapFilling", "paragraphOrdering", "headingMatching", "informationMatching", "trueFalse"}
    if subtype not in valid_subtypes:
        errors.append(f"{pid}: part_b invalid subtype {subtype}")
    pool = pb.get("optionPool", [])
    valid_labels = {o.get("label") for o in pool if o.get("text")}
    if subtype == "trueFalse":
        if valid_labels != {"T", "F"}:
            errors.append(f"{pid}: part_b trueFalse invalid pool {valid_labels}")
    else:
        if len(valid_labels) < 7 or not valid_labels.issuperset({"A", "B", "C", "D", "E", "F", "G"}):
            errors.append(f"{pid}: part_b optionPool incomplete {sorted(valid_labels)}")
    pqs = {q["number"]: q for q in pb.get("questions", [])}
    for n in range(41, 46):
        q = pqs.get(n)
        if not q:
            errors.append(f"{pid}: part_b missing Q{n}")
            continue
        if q.get("correctOption") not in valid_labels:
            errors.append(f"{pid}: part_b Q{n} answer {q.get('correctOption')} not in {sorted(valid_labels)}")
        if re.search(r"第\s*\d+\s*段\s*/\s*第\s*\d+\s*项", q.get("stem", "")):
            errors.append(f"{pid}: part_b Q{n} stem fell back to placeholder")
    max_opt_len = 1500 if subtype == "paragraphOrdering" else 600
    for o in pool:
        if len(o.get("text", "")) > max_opt_len:
            errors.append(f"{pid}: part_b optionPool[{o.get('label')}] abnormally long ({len(o['text'])} chars)")
    if subtype == "gapFilling":
        pb_joined = "\n".join(pb.get("paragraphs", []))
        for n in range(41, 46):
            if f"[[{n}]]" not in pb_joined:
                errors.append(f"{pid}: part_b gapFilling missing blank [[{n}]]")
    if subtype == "headingMatching" and not pb.get("paragraphs"):
        errors.append(f"{pid}: part_b headingMatching missing intro paragraphs")

    # 4. Translation
    tr = by_id["translation"]
    tr_items = tr.get("subjectiveItems", [])
    if exam_type == "english1":
        if [it.get("number") for it in tr_items] != [46, 47, 48, 49, 50]:
            errors.append(f"{pid}: translation items mismatch {[it.get('number') for it in tr_items]}")
    else:
        if [it.get("number") for it in tr_items] != [46]:
            errors.append(f"{pid}: eng2 translation items mismatch {[it.get('number') for it in tr_items]}")

    # 5. Writing A & B
    wa_items = by_id["writing_a"].get("subjectiveItems", [])
    wb_items = by_id["writing_b"].get("subjectiveItems", [])
    exp_a = 51 if exam_type == "english1" else 47
    exp_b = 52 if exam_type == "english1" else 48
    if len(wa_items) != 1 or wa_items[0].get("number") != exp_a or not wa_items[0].get("promptText"):
        errors.append(f"{pid}: writing_a invalid")
    if len(wb_items) != 1 or wb_items[0].get("number") != exp_b or not wb_items[0].get("promptText"):
        errors.append(f"{pid}: writing_b invalid")
    if wb_items:
        wb_prompt = wb_items[0].get("promptText", "")
        if re.search(r"[\u4e00-\u9fff]|%", wb_prompt):
            errors.append(f"{pid}: writing_b promptText contains chart/CJK text")
        m_pts = re.search(r"\(\s*(?:15|20)\s*points?\s*\)", wb_prompt, re.I)
        if m_pts and wb_prompt[m_pts.end() :].strip():
            errors.append(f"{pid}: writing_b promptText has trailing text after points marker")
        for p_idx, p_txt in enumerate(by_id["writing_b"].get("paragraphs", [])):
            if re.search(r"[\u4e00-\u9fff]|%", p_txt):
                errors.append(f"{pid}: writing_b paragraphs[{p_idx}] contains chart/CJK text")
    img_rel = wb_items[0].get("imageAssetPath") if wb_items else None
    if assets_root is not None and img_rel:
        img_file = assets_root / img_rel.replace("assets/practice/kaoyan/", "")
        if not img_file.exists() or img_file.stat().st_size < 500:
            errors.append(f"{pid}: writing_b image missing/empty at {img_file}")

    # 6. Global content hygiene checks (watermarks, page footers, option bleeding, CJK-in-English OCR noise)
    def _check_clean_text(where: str, text: str, *, check_cjk_noise: bool = True) -> None:
        if not text:
            return
        if "公众号" in text or "弦姐" in text:
            errors.append(f"{pid}: {where} contains watermark")
        if re.search(r"第\s*\d+\s*页|共\s*[\d\s]+页|试题第|英语\s*[（(]?[一二][）)]?\s*[试诚]题", text):
            errors.append(f"{pid}: {where} contains page footer")
        if check_cjk_noise and not any(
            ok in text for ok in ("请对照左侧原文", "已固定基准段落", "True（正确）", "False（错误）")
        ):
            if re.search(r"[A-Za-z0-9][\u4e00-\u9fff]|[\u4e00-\u9fff][A-Za-z]{2,}", text):
                errors.append(f"{pid}: {where} contains CJK-in-English OCR noise")

    for u in units:
        uid = u["unitId"]
        for i, para in enumerate(u.get("paragraphs", [])):
            _check_clean_text(f"{uid}.paragraphs[{i}]", para)
        for o in u.get("optionPool", []):
            _check_clean_text(f"{uid}.optionPool[{o.get('label')}]", o.get("text", ""))
        for q in u.get("questions", []):
            _check_clean_text(f"{uid}.Q{q.get('number')}.stem", q.get("stem", ""))
            for o in q.get("options", []):
                opt_txt = o.get("text", "")
                _check_clean_text(f"{uid}.Q{q.get('number')}.{o.get('label')}", opt_txt)
                if re.search(r"\b\d{2}\s*[.\s].*\[[AB]\]", opt_txt):
                    errors.append(f"{pid}: {uid}.Q{q.get('number')}.{o.get('label')} bleeds into next question")
        for it in u.get("subjectiveItems", []):
            _check_clean_text(f"{uid}.sub{it.get('number')}.promptText", it.get("promptText", ""))

    return errors


def _hand_trans_pages_for_year(doc_10_19: pymupdf.Document, doc_20: pymupdf.Document, year: int) -> list[str]:
    """Return per-page clean text from 手译版 for English 1 2010-2020."""
    if year == 2020:
        return [doc_20[i].get_text() for i in range(len(doc_20))]

    # Find start pages of each year in 2010-2019 doc
    starts: list[tuple[int, int]] = []
    for i, page in enumerate(doc_10_19):
        head = "\n".join(page.get_text().splitlines()[:4])
        m = re.search(r"(201\d)\s*年全国硕士研究生", head)
        if m:
            starts.append((int(m.group(1)), i))
    starts.sort(key=lambda t: t[1])
    for idx, (yr, start_p) in enumerate(starts):
        if yr == year:
            end_p = starts[idx + 1][1] if idx + 1 < len(starts) else len(doc_10_19)
            return [doc_10_19[p].get_text() for p in range(start_p, end_p)]
    return []


def _split_paper_sections(full_text: str) -> dict[str, str]:
    """Split a full paper text into canonical sections (per-page chrome already stripped)."""
    s = clean_ocr_noise(full_text)
    # Locate key section markers in order
    m_s1 = re.search(r"Section\s+I\b.*?Use\s+of\s+English", s, re.S | re.I)
    m_t1 = re.search(r"(?:^|\n)\s*Text\s+1\b", s)
    m_t2 = re.search(r"(?:^|\n)\s*Text\s+2\b", s)
    m_t3 = re.search(r"(?:^|\n)\s*Text\s+3\b", s)
    m_t4 = re.search(r"(?:^|\n)\s*Text\s+4\b", s)
    m_pb = re.search(r"(?:^|\n)\s*Part\s+B\b", s)
    m_tr = re.search(r"(?:^|\n)\s*(?:Part\s+C\b|Section\s+I{2,3}\s+Translation\b|46\.\s*Directions\b)", s)
    m_wr = re.search(r"(?:^|\n)\s*Section\s+(?:III|IV)\s+Writing\b", s)

    # Fallback if Writing header dropped 'Section III'
    if not m_wr and m_tr:
        tail = s[m_tr.end() :]
        m_pa = re.search(r"(?:^|\n)\s*Part\s+A\s*\n\s*(?:47|51)\.\s*Directions", tail)
        if m_pa:
            class _Span:
                def __init__(self, a, b):
                    self._a, self._b = a, b
                def start(self): return self._a
                def end(self): return self._b
            m_wr = _Span(m_tr.end() + m_pa.start(), m_tr.end() + m_pa.start())

    def slice_between(a, b):
        st = a.start() if a else 0
        ed = b.start() if b else len(s)
        return s[st:ed].strip() if st < ed else ""

    # Trim Section II Part A Directions from Cloze end
    cloze_raw = slice_between(m_s1, m_t1)
    m_s2 = re.search(r"(?:^|\n)\s*Section\s+II\b", cloze_raw)
    if m_s2:
        cloze_raw = cloze_raw[: m_s2.start()].strip()

    return {
        "cloze": cloze_raw,
        "reading_1": slice_between(m_t1, m_t2),
        "reading_2": slice_between(m_t2, m_t3),
        "reading_3": slice_between(m_t3, m_t4),
        "reading_4": slice_between(m_t4, m_pb),
        "part_b": slice_between(m_pb, m_tr),
        "translation": slice_between(m_tr, m_wr),
        "writing": s[m_wr.start() :].strip() if m_wr else "",
    }


def _find_analysis_pdf_rel(source_dir: Path, exam_type: str, year: int) -> str | None:
    ans_dir = "英语一答案" if exam_type == "english1" else "英语二答案"
    suffix = "一" if exam_type == "english1" else "二"
    candidates = [
        f"{ans_dir}/逐年解析/{year}年英语{suffix}真题解析.pdf",
        f"{ans_dir}/{year}年英语{suffix}答案与解析.pdf",
        f"{ans_dir}/{year}年英语{suffix}真题解析.pdf",
    ]
    for rel in candidates:
        if (source_dir / rel).exists():
            return rel.replace("/", "\\")
    return None


def extract_single_paper(
    source_dir: Path,
    output_dir: Path,
    exam_type: str,
    year: int,
    answers: dict[int, str],
    hand_10_19: pymupdf.Document | None,
    hand_20: pymupdf.Document | None,
) -> tuple[dict[str, Any], dict[str, Any], list[str]]:
    suffix = "一" if exam_type == "english1" else "二"
    exam_folder = "英语一" if exam_type == "english1" else "英语二"
    single_pdf_rel = f"{exam_folder}\\{year}年考研英语{suffix}真题.pdf"
    single_pdf_path = source_dir / single_pdf_rel
    paper_id = f"{exam_type}_{year}"

    doc = pymupdf.open(str(single_pdf_path))
    try:
        # 1. Crop Writing Part B PNG & visualContext from single-year PDF
        img_filename = f"{paper_id}_writing_b.png"
        img_out = output_dir / "images" / img_filename
        has_img, visual_ctx = crop_writing_part_b_image(doc, img_out)
        img_asset_rel = f"assets/practice/kaoyan/images/{img_filename}" if has_img else None

        # 2. Choose cleanest text source (strip page chrome per-page so mid-page blanks like 9, 14 survive)
        single_pages_text = [strip_page_chrome(page_blocks_sorted(p)) for p in doc]
        if exam_type == "english1" and 2010 <= year <= 2020 and hand_10_19 is not None and hand_20 is not None:
            source_quality = "hand_trans"
            hand_pages = [strip_page_chrome(pt) for pt in _hand_trans_pages_for_year(hand_10_19, hand_20, year)]
            full_text = "\n".join(hand_pages)
            sections = _split_paper_sections(full_text)
            # If Writing Part A/B missing or short in hand_trans, supplement from single PDF
            if len(sections["writing"]) < 80:
                sections["writing"] = single_pages_text[-1]
        else:
            source_quality = "digital" if year >= 2023 else "ocr_cleaned"
            full_text = "\n".join(single_pages_text)
            sections = _split_paper_sections(full_text)

        # 3. Parse Cloze
        cloze_sec = sections["cloze"]
        m_dir = re.search(r"Directions:\s*(.+?\(\s*10\s*points\s*\))", cloze_sec, re.S | re.I)
        cloze_dir = re.sub(r"\s+", " ", m_dir.group(1)).strip() if m_dir else "Choose the best word(s) for each numbered blank."
        cloze_after_dir = cloze_sec[m_dir.end() :].strip() if m_dir else cloze_sec

        # Split cloze prose vs 1..20 option rows
        m_q1 = re.search(r"(?:^|\n)\s*1\s*\.\s*(?:\[?A\]?|A\.)", cloze_after_dir)
        if m_q1:
            cloze_prose_raw = cloze_after_dir[: m_q1.start()].strip()
            cloze_q_raw = cloze_after_dir[m_q1.start() :].strip()
        else:
            cloze_prose_raw = single_pages_text[0]
            cloze_q_raw = single_pages_text[1]
        # Strip leading Directions if we fell back to page 0
        m_fb_dir = re.search(r"Directions:\s*.+?\(\s*(?:10|IO)\s*points\s*\)", cloze_prose_raw, re.S | re.I)
        if m_fb_dir:
            cloze_prose_raw = cloze_prose_raw[m_fb_dir.end() :].strip()

        cloze_paras = [normalize_cloze_blanks(p) for p in join_wrapped_lines(cloze_prose_raw.splitlines())]
        # If blanks got split across paragraphs, normalize across whole joined text too
        joined_check = "\n".join(cloze_paras)
        if sum(1 for n in range(1, 21) if f"[[{n}]]" in joined_check) < 20:
            joined_fixed = normalize_cloze_blanks(joined_check)
            cloze_paras = [p for p in joined_fixed.splitlines() if p.strip()]

        cloze_qs = parse_cloze_questions_from_text(cloze_q_raw)
        if len(cloze_qs) < 20 and source_quality != "hand_trans":
            coord_qs = extract_cloze_questions_from_words(doc[1])
            if coord_qs and len(coord_qs) >= len(cloze_qs):
                cloze_qs = coord_qs
            # Also try prose from page 0 + page 1 if blanks were missed
            if sum(1 for n in range(1, 21) if f"[[{n}]]" in "\n".join(cloze_paras)) < 20:
                prose_fb = single_pages_text[0]
                m_fb = re.search(r"Directions:\s*.+?\(\s*10\s*points\s*\)", prose_fb, re.S | re.I)
                if m_fb:
                    prose_fb = prose_fb[m_fb.end() :].strip()
                fb_paras = [normalize_cloze_blanks(p) for p in join_wrapped_lines(prose_fb.splitlines())]
                fb_joined = normalize_cloze_blanks("\n".join(fb_paras))
                if sum(1 for n in range(1, 21) if f"[[{n}]]" in fb_joined) > sum(
                    1 for n in range(1, 21) if f"[[{n}]]" in "\n".join(cloze_paras)
                ):
                    cloze_paras = [p for p in fb_joined.splitlines() if p.strip()]

        for q in cloze_qs:
            q["correctOption"] = answers.get(q["number"], "")
            q["points"] = 0.5

        # 4. Parse Reading 1..4
        reading_units = []
        for idx in range(4):
            start_q = 21 + idx * 5
            _, r_paras, r_qs = parse_reading_section(sections[f"reading_{idx + 1}"], start_q)
            for q in r_qs:
                q["correctOption"] = answers.get(q["number"], "")
                q["points"] = 2.0
            reading_units.append(
                {
                    "unitId": f"reading_{idx + 1}",
                    "sectionKind": "reading",
                    "title": f"Text {idx + 1}",
                    "directions": "Read the text and answer the questions (10 points).",
                    "paragraphs": r_paras,
                    "questions": r_qs,
                }
            )

        # 5. Parse Part B
        pb_parsed = parse_part_b(sections["part_b"], answers)
        part_b_unit = {
            "unitId": "part_b",
            "sectionKind": "partB",
            "title": "Part B",
            **pb_parsed,
        }

        # 6. Parse Translation
        trans_unit = parse_translation_unit(sections["translation"], exam_type)

        # 7. Parse Writing A & B
        writing_a_unit, writing_b_unit = parse_writing_units(
            sections["writing"],
            exam_type,
            year,
            img_asset_rel,
            visual_ctx,
        )

        paper = {
            "schemaVersion": 1,
            "paperId": paper_id,
            "examType": exam_type,
            "year": year,
            "title": f"{year} 年全国硕士研究生招生考试英语（{suffix}）",
            "sourceQuality": source_quality,
            "units": [
                {
                    "unitId": "cloze",
                    "sectionKind": "cloze",
                    "title": "Section I Use of English",
                    "directions": cloze_dir,
                    "paragraphs": cloze_paras,
                    "questions": cloze_qs,
                },
                *reading_units,
                part_b_unit,
                trans_unit,
                writing_a_unit,
                writing_b_unit,
            ],
        }

        # Apply optional deterministic override patch if present
        override_file = OVERRIDES_DIR / f"{paper_id}.json"
        if override_file.exists():
            override = json.loads(override_file.read_text(encoding="utf-8"))
            paper = apply_override(paper, override)

        errors = validate_paper(paper, output_dir)
        analysis_rel = _find_analysis_pdf_rel(source_dir, exam_type, year)

        manifest_entry = {
            "paperId": paper_id,
            "examType": exam_type,
            "year": year,
            "title": paper["title"],
            "paperAssetPath": f"assets/practice/kaoyan/papers/{paper_id}.json",
            "sourcePdfRelPath": single_pdf_rel,
            "analysisPdfRelPath": analysis_rel,
            "hasAnalysisPdf": analysis_rel is not None,
            "sourceQuality": source_quality,
            "qualityNote": "原生电子排版" if source_quality != "ocr_cleaned" else "OCR 清洗版（可点击原卷 PDF 对照）",
            "objectiveCount": 45,
            "objectiveMaxScore": 60.0,
            "subjectiveMaxScore": 40.0,
            "units": [
                {
                    "unitId": u["unitId"],
                    "sectionKind": u["sectionKind"],
                    "title": u["title"],
                    "questionCount": len(u.get("questions", u.get("subjectiveItems", []))),
                    "maxScore": (
                        10.0
                        if u["unitId"] in {"cloze", "part_b", "writing_a"}
                        else 10.0
                        if u["sectionKind"] == "reading"
                        else 10.0
                        if (u["unitId"] == "translation" and exam_type == "english1")
                        else 15.0
                        if (u["unitId"] == "translation" and exam_type == "english2")
                        else 20.0
                        if exam_type == "english1"
                        else 15.0
                    ),
                    "isObjective": u["sectionKind"] in {"cloze", "reading", "partB"},
                }
                for u in paper["units"]
            ],
        }
        return paper, manifest_entry, errors
    finally:
        doc.close()


def extract_all(source_dir: Path, output_dir: Path) -> int:
    """Extract all 34 Kaoyan English 1 & 2 papers (2010-2026) and enforce quality gate."""
    ans1 = load_all_answer_keys(source_dir / "英语一答案" / "答案速查（2010-2026）.pdf")
    ans2 = load_all_answer_keys(source_dir / "英语二答案" / "答案速查（2010-2026）.pdf")

    hand_10_19 = pymupdf.open(str(source_dir / "英语一" / "手译版" / "2010—2019年历年考研英语一真题集.pdf"))
    hand_20 = pymupdf.open(str(source_dir / "英语一" / "手译版" / "2020考研英语（一)真题手译.pdf"))

    papers_dir = output_dir / "papers"
    papers_dir.mkdir(parents=True, exist_ok=True)
    (output_dir / "images").mkdir(parents=True, exist_ok=True)

    manifest_entries: list[dict[str, Any]] = []
    report_items: list[dict[str, Any]] = []
    failed = 0

    try:
        for exam_type, ans_map in [("english1", ans1), ("english2", ans2)]:
            for year in range(2010, 2027):
                answers = ans_map.get(year, {})
                paper, entry, errors = extract_single_paper(
                    source_dir,
                    output_dir,
                    exam_type,
                    year,
                    answers,
                    hand_10_19,
                    hand_20,
                )
                status = "PASS" if not errors else "FAIL"
                if errors:
                    failed += 1
                else:
                    (papers_dir / f"{paper['paperId']}.json").write_text(
                        json.dumps(paper, ensure_ascii=False, indent=2),
                        encoding="utf-8",
                    )
                    manifest_entries.append(entry)
                report_items.append(
                    {
                        "paperId": paper["paperId"],
                        "status": status,
                        "sourceQuality": paper["sourceQuality"],
                        "errors": errors,
                    }
                )
                print(f"[{status}] {paper['paperId']} ({len(errors)} errors)")
                for e in errors[:5]:
                    print(f"    - {e}")
    finally:
        hand_10_19.close()
        hand_20.close()

    manifest = {
        "schemaVersion": 1,
        "generatedAt": dt.datetime.now(dt.timezone.utc).isoformat(),
        "papers": manifest_entries,
    }
    if failed == 0:
        (output_dir / "manifest.json").write_text(
            json.dumps(manifest, ensure_ascii=False, indent=2),
            encoding="utf-8",
        )

    report = {
        "generatedAt": dt.datetime.now(dt.timezone.utc).isoformat(),
        "total": len(report_items),
        "passed": len(report_items) - failed,
        "failed": failed,
        "items": report_items,
    }
    REPORT_PATH.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"\nSummary: passed={report['passed']}, failed={failed}, total={report['total']}")
    return 0 if failed == 0 else 1


def main() -> int:
    parser = argparse.ArgumentParser(description="Extract Kaoyan English past exams (2010-2026).")
    parser.add_argument("--source", type=Path, default=DEFAULT_SOURCE_DIR)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT_DIR)
    args = parser.parse_args()
    return extract_all(args.source, args.output)


if __name__ == "__main__":
    sys.exit(main())
