# -*- coding: utf-8 -*-
"""Upgrade offline_dict.sqlite.gz from v3 to v4 (Priority 3 architecture upgrade):
1. Schema v4:
   - Adds `phonetic_uk` and `phonetic_us` columns to `entries` (keeps `phonetic`).
   - Adds `examples` table (id, entry_key, pos, sense, en, zh, source, sort_order)
     with index `idx_examples_entry_key` for multi-sense/POS-grouped examples.
2. POS normalization:
   - `translation`: `a.` -> `adj.` (line-start and parenthetical-inflection inline).
   - `en_definition`: `a.` / `s.` -> `adj.`, `r.` -> `adv.` (line-start).
3. Phonetic repair & modern IPA normalization:
   - Applies CURATED_PHONETIC_FIXES (backslashes, '?', brackets, '=', heteronyms).
   - Fixes legacy `jj` -> `jʊ` and non-vowel-following `j` -> `ʊ`.
   - Normalizes legacy DJ diphthongs/vowels/stress to consistent modern IPA.
4. Dual UK / US phonetics:
   - Applies CURATED_DUAL_PHONETICS and explicit `; US:` splits.
   - Derives safe US rhotic / GOAT variants where unambiguous.
5. Multi-sense examples:
   - Migrates existing single examples into `examples`.
   - Populates CURATED_MULTI_EXAMPLES for 100+ polysemous core words and syncs
     `entries.example` / `entries.example_zh` to the primary example.
"""

from __future__ import annotations

import gzip
import os
import re
import sqlite3
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from dict_v4_data import (
    CURATED_DUAL_PHONETICS,
    CURATED_MULTI_EXAMPLES,
    CURATED_PHONETIC_FIXES,
)

DICT_GZ = (
    Path(__file__).resolve().parent.parent
    / "assets"
    / "dictionary"
    / "offline_dict.sqlite.gz"
)

_VOWEL_OR_STRESS = "aeiouæɑɒɔəɛɜɪʊʌːˈˌ"
_POS_A_LINE_RE = re.compile(r"(?m)^a\.(?=\s)")
_POS_A_INLINE_RE = re.compile(r"(?<=[）\)]\s)a\.(?=\s)")
_EN_A_S_LINE_RE = re.compile(r"(?m)^(?:a|s)\.(?=\s)")
_EN_R_LINE_RE = re.compile(r"(?m)^r\.(?=\s)")


def normalize_translation_pos(text: str | None) -> str | None:
    if not text:
        return text
    # Normalize literal `\n` to actual newline if any leaked, preserving structure
    updated = _POS_A_LINE_RE.sub("adj.", text)
    updated = _POS_A_INLINE_RE.sub("adj.", updated)
    return updated


def normalize_en_definition_pos(text: str | None) -> str | None:
    if not text:
        return text
    updated = _EN_A_S_LINE_RE.sub("adj.", text)
    updated = _EN_R_LINE_RE.sub("adv.", updated)
    return updated


def normalize_ipa_string(raw: str) -> str:
    s = raw.strip()
    if not s:
        return s

    # Strip surrounding slashes / square brackets / stray '='
    s = s.replace("=", "")
    if s.startswith("/") and s.endswith("/") and len(s) > 2:
        s = s[1:-1].strip()
    if s.startswith("[") and s.endswith("]") and len(s) > 2:
        s = s[1:-1].strip()
    s = s.strip("/[] ").strip()

    # Collapse repeated spacing / double stress / acute modifier
    s = s.replace("ˊ", "ˈ")
    s = re.sub(r"ˈ{2,}", "ˈ", s)
    s = re.sub(r"ˌ{2,}", "ˌ", s)
    s = re.sub(r"ː{2,}", "ː", s)
    s = s.replace(",,", "; ")
    s = re.sub(r"\s+", " ", s)
    s = re.sub(r"ˈ\s+", "ˈ", s)
    s = re.sub(r"ˌ\s+", "ˌ", s)

    # Fix legacy `ɡ` (U+0261) -> ASCII `g` for consistent Windows Consolas rendering
    s = s.replace("ɡ", "g")

    # Fix legacy font glitch where `ʊ` was encoded as `j`
    # First `jj` -> `jʊ`, then any remaining `j` NOT followed by vowel/stress/`)` -> `ʊ`
    s = s.replace("jj", "jʊ")
    s = re.sub(rf"j(?![{_VOWEL_OR_STRESS}\)])", "ʊ", s)

    # Modernize diphthongs & vowels (order matters!)
    s = s.replace("εə", "eə").replace("ɛə", "eə").replace("ε", "e")
    s = s.replace("ɒː", "ɔː")
    s = s.replace("əː", "ɜː")
    s = s.replace("əu", "əʊ")
    s = s.replace("au", "aʊ").replace("ɑʊ", "aʊ")
    s = s.replace("ai", "aɪ")
    s = s.replace("ei", "eɪ")
    s = s.replace("ɔi", "ɔɪ")
    s = s.replace("ou", "oʊ")
    s = s.replace("iə", "ɪə")
    s = s.replace("uə", "ʊə")
    # Convert short open-o `ɔ` (not followed by `ː` or `ɪ`) to standard UK `ɒ`
    s = re.sub(r"ɔ(?![ːɪ])", "ɒ", s)

    # Convert ASCII secondary-stress commas into `ˌ`
    # Keep `, ` (comma followed by space) or `,-` / `, -` as variant separators
    s = re.sub(r",\s*;", ";", s)
    s = re.sub(r",(?!\s|-|;|$)", "ˌ", s)

    # Clean stray whitespace around semicolons/commas
    s = re.sub(r"\s*;\s*", "; ", s)
    s = re.sub(r"\s+,", ",", s)
    s = re.sub(r"\s+", " ", s).strip(" ;,")
    return s


def _derive_us_from_uk(key: str, uk: str) -> str | None:
    """Conservatively derive a US pronunciation from UK IPA only for high-confidence rules."""
    if not uk or ";" in uk or "," in uk:
        return None

    us = uk
    # Centring diphthongs at word end when spelling ends in r-colored sequence
    # (run BEFORE optional `(r)` -> `r` and final schwa rules, and anchor with `$`
    # so `aɪə` in words like `pioneer` / `quiet` is never corrupted!)
    if re.search(r"(?:ear|eer|ere|ier|eir)$", key):
        us = re.sub(r"(?<![ae])ɪə(?:\(r\))?$", "ɪr", us)
    if re.search(r"(?:air|are|ear|ere|eir)$", key):
        us = re.sub(r"eə(?:\(r\))?$", "er", us)
    if re.search(r"(?:ure|our|oor|uar)$", key):
        us = re.sub(r"ʊə(?:\(r\))?$", "ʊr", us)

    # Optional linking (r) in UK RP becomes rhotic r in US
    us = us.replace("(r)", "r")
    # GOAT vowel UK /əʊ/ -> US /oʊ/
    us = us.replace("əʊ", "oʊ")

    # Word-final schwa -> ər when spelling clearly ends in r-colored suffix
    if re.search(r"(?:er|or|ar|re|our)$", key) and us.endswith("ə"):
        us = us + "r"
    elif re.search(r"(?:ers|ors|ars|res|ours)$", key) and us.endswith("əz"):
        us = us[:-1] + "rz"
    elif re.search(r"(?:ed)$", key) and us.endswith("əd") and re.search(r"(?:ered|ored|ared)$", key):
        us = us[:-1] + "rd"

    # NURSE vowel /ɜː/ -> /ɜːr/ when word spelling contains r (not already rhotic)
    if "ɜː" in us and "r" in key and not re.search(r"ɜːr", us):
        us = re.sub(r"ɜː(?!r)", "ɜːr", us)

    # Avoid awkward double `rr` created at boundaries
    us = re.sub(r"r{2,}", "r", us)
    return us if us != uk else None


def resolve_dual_phonetics(key: str, raw_phonetic: str | None) -> tuple[str | None, str | None, str | None]:
    """Return (phonetic, phonetic_uk, phonetic_us)."""
    if key in CURATED_DUAL_PHONETICS:
        uk_raw, us_raw = CURATED_DUAL_PHONETICS[key]
        uk = normalize_ipa_string(uk_raw)
        us = normalize_ipa_string(us_raw)
        if us == uk:
            return uk, uk, None
        return uk, uk, us

    if key in CURATED_PHONETIC_FIXES:
        uk_raw, us_raw = CURATED_PHONETIC_FIXES[key]
        uk = normalize_ipa_string(uk_raw)
        us = normalize_ipa_string(us_raw) if us_raw else None
        if us == uk:
            us = None
        return uk, uk, us

    if not raw_phonetic or not raw_phonetic.strip():
        return None, None, None

    text = raw_phonetic.strip()
    if "; US:" in text:
        parts = text.split("; US:", 1)
        uk = normalize_ipa_string(parts[0])
        us = normalize_ipa_string(parts[1])
        if not uk and us:
            return us, us, None
        if us == uk or not us:
            return uk, uk, None
        return uk, uk, us

    uk = normalize_ipa_string(text)
    if not uk:
        return None, None, None
    us = _derive_us_from_uk(key, uk)
    return uk, uk, us


def upgrade_database(gz_path: Path) -> dict[str, int]:
    tmp_in = tempfile.NamedTemporaryFile(suffix=".sqlite", delete=False)
    tmp_in_path = tmp_in.name
    tmp_in.close()
    tmp_out = tempfile.NamedTemporaryFile(suffix=".sqlite", delete=False)
    tmp_out_path = tmp_out.name
    tmp_out.close()

    stats = {
        "entries": 0,
        "pos_translation_updated": 0,
        "pos_en_def_updated": 0,
        "phonetic_normalized": 0,
        "dual_phonetics": 0,
        "curated_dual_applied": 0,
        "curated_fixes_applied": 0,
        "examples_total": 0,
        "multi_example_entries": 0,
        "curated_multi_entries": 0,
    }

    try:
        with gzip.open(gz_path, "rb") as f_in, open(tmp_in_path, "wb") as f_out:
            f_out.write(f_in.read())

        src = sqlite3.connect(tmp_in_path)
        dst = sqlite3.connect(tmp_out_path)
        try:
            src_cur = src.cursor()
            dst_cur = dst.cursor()
            try:
                version_row = src_cur.execute(
                    "SELECT value FROM meta WHERE key = 'version'"
                ).fetchone()
            except sqlite3.OperationalError:
                version_row = None
            current_version = version_row[0] if version_row else None
            if current_version != "v3":
                raise RuntimeError(
                    f"upgrade_offline_dict_v4.py expects a v3 dictionary, got "
                    f"{current_version!r}; run build_offline_dict.py to apply only "
                    "the missing stages"
                )

            dst_cur.execute("""
                CREATE TABLE entries (
                  key TEXT PRIMARY KEY,
                  word TEXT NOT NULL,
                  phonetic TEXT,
                  phonetic_uk TEXT,
                  phonetic_us TEXT,
                  translation TEXT NOT NULL,
                  en_definition TEXT,
                  tags TEXT,
                  collins INTEGER NOT NULL DEFAULT 0,
                  oxford INTEGER NOT NULL DEFAULT 0,
                  exchange TEXT,
                  example TEXT,
                  example_zh TEXT
                ) WITHOUT ROWID
            """)
            dst_cur.execute("""
                CREATE TABLE lemmas (
                  inflected TEXT PRIMARY KEY,
                  lemma TEXT NOT NULL
                ) WITHOUT ROWID
            """)
            dst_cur.execute("""
                CREATE TABLE examples (
                  id INTEGER PRIMARY KEY,
                  entry_key TEXT NOT NULL,
                  pos TEXT,
                  sense TEXT,
                  en TEXT NOT NULL,
                  zh TEXT,
                  source TEXT NOT NULL DEFAULT 'tatoeba',
                  sort_order INTEGER NOT NULL DEFAULT 0
                )
            """)
            dst_cur.execute("""
                CREATE TABLE meta (
                  key TEXT PRIMARY KEY,
                  value TEXT NOT NULL
                ) WITHOUT ROWID
            """)

            src_cols = {
                row[1]
                for row in src_cur.execute("PRAGMA table_info(entries)").fetchall()
            }
            has_dual_cols = "phonetic_uk" in src_cols and "phonetic_us" in src_cols
            if has_dual_cols:
                existing_entries = src_cur.execute(
                    "SELECT key, word, phonetic, translation, en_definition, tags, "
                    "collins, oxford, exchange, example, example_zh, phonetic_uk, phonetic_us "
                    "FROM entries"
                ).fetchall()
            else:
                existing_entries = [
                    (*row, None, None)
                    for row in src_cur.execute(
                        "SELECT key, word, phonetic, translation, en_definition, tags, "
                        "collins, oxford, exchange, example, example_zh FROM entries"
                    ).fetchall()
                ]

            entry_keys = {row[0] for row in existing_entries}
            for label, mapping in (
                ("CURATED_DUAL_PHONETICS", CURATED_DUAL_PHONETICS),
                ("CURATED_PHONETIC_FIXES", CURATED_PHONETIC_FIXES),
                ("CURATED_MULTI_EXAMPLES", CURATED_MULTI_EXAMPLES),
            ):
                missing = sorted(set(mapping) - entry_keys)
                if missing:
                    raise AssertionError(
                        f"{label} keys missing from entries: {missing}"
                    )

            entry_rows = []
            example_rows = []
            next_ex_id = 1

            for (
                key,
                word,
                phonetic,
                translation,
                en_def,
                tags,
                collins,
                oxford,
                exchange,
                example,
                example_zh,
                existing_uk,
                existing_us,
            ) in existing_entries:
                stats["entries"] += 1

                # POS normalization
                new_tr = normalize_translation_pos(translation) or translation
                if new_tr != translation:
                    stats["pos_translation_updated"] += 1

                new_en_def = normalize_en_definition_pos(en_def)
                if new_en_def != en_def:
                    stats["pos_en_def_updated"] += 1

                # Dual phonetics & IPA normalization
                if key in CURATED_DUAL_PHONETICS:
                    stats["curated_dual_applied"] += 1
                elif key in CURATED_PHONETIC_FIXES:
                    stats["curated_fixes_applied"] += 1

                if has_dual_cols and existing_us and key not in CURATED_DUAL_PHONETICS and key not in CURATED_PHONETIC_FIXES:
                    raw_for_dual = f"{existing_uk or phonetic or ''}; US: {existing_us}"
                else:
                    raw_for_dual = phonetic
                new_ph, ph_uk, ph_us = resolve_dual_phonetics(key, raw_for_dual)
                if new_ph != phonetic:
                    stats["phonetic_normalized"] += 1
                if ph_uk and ph_us and ph_uk != ph_us:
                    stats["dual_phonetics"] += 1

                # Multi-sense examples
                if key in CURATED_MULTI_EXAMPLES:
                    curated_list = CURATED_MULTI_EXAMPLES[key]
                    stats["curated_multi_entries"] += 1
                    if len(curated_list) > 1:
                        stats["multi_example_entries"] += 1
                    primary_en = curated_list[0][2]
                    primary_zh = curated_list[0][3]
                    for idx, (pos, sense, ex_en, ex_zh) in enumerate(curated_list):
                        example_rows.append(
                            (next_ex_id, key, pos, sense, ex_en, ex_zh, "curated", idx)
                        )
                        next_ex_id += 1
                    new_example = primary_en
                    new_example_zh = primary_zh
                else:
                    new_example = example
                    new_example_zh = example_zh
                    if example and example.strip():
                        source = "curated" if " " in key else "tatoeba"
                        example_rows.append(
                            (
                                next_ex_id,
                                key,
                                None,
                                None,
                                example.strip(),
                                example_zh.strip() if example_zh and example_zh.strip() else None,
                                source,
                                0,
                            )
                        )
                        next_ex_id += 1

                entry_rows.append(
                    (
                        key,
                        word,
                        new_ph,
                        ph_uk,
                        ph_us,
                        new_tr,
                        new_en_def,
                        tags,
                        collins,
                        oxford,
                        exchange,
                        new_example,
                        new_example_zh,
                    )
                )

            stats["examples_total"] = len(example_rows)

            dst_cur.executemany(
                "INSERT INTO entries "
                "(key, word, phonetic, phonetic_uk, phonetic_us, translation, "
                "en_definition, tags, collins, oxford, exchange, example, example_zh) "
                "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                entry_rows,
            )
            dst_cur.executemany(
                "INSERT INTO examples "
                "(id, entry_key, pos, sense, en, zh, source, sort_order) "
                "VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
                example_rows,
            )
            dst_cur.execute(
                "CREATE INDEX idx_examples_entry_key ON examples(entry_key, sort_order)"
            )

            lemma_rows = src_cur.execute("SELECT inflected, lemma FROM lemmas").fetchall()
            dst_cur.executemany(
                "INSERT INTO lemmas (inflected, lemma) VALUES (?, ?)",
                lemma_rows,
            )

            meta_rows = [
                ("version", "v4"),
                ("schema_version", "4"),
                ("entry_count", str(len(entry_rows))),
                ("lemma_count", str(len(lemma_rows))),
                ("example_count", str(len(example_rows))),
                ("dual_phonetic_count", str(stats["dual_phonetics"])),
                ("multi_example_entry_count", str(stats["multi_example_entries"])),
                ("sources", "ECDICT (MIT) + Tatoeba (CC-BY 2.0 FR) + Curated v2-v4"),
            ]
            dst_cur.executemany(
                "INSERT INTO meta (key, value) VALUES (?, ?)", meta_rows
            )

            dst.commit()
            dst_cur.execute("VACUUM")
            dst.commit()

            # Integrity check
            check = dst_cur.execute("PRAGMA integrity_check").fetchall()
            assert check == [("ok",)], f"integrity check failed: {check}"
        finally:
            src.close()
            dst.close()

        # Write deterministic gzipped output (level 9, mtime=0) atomically.
        raw_size = os.path.getsize(tmp_out_path)
        gz_tmp = gz_path.with_name(gz_path.name + ".tmp")
        try:
            with open(tmp_out_path, "rb") as f_in, open(gz_tmp, "wb") as f_raw:
                with gzip.GzipFile(
                    filename="", mode="wb", compresslevel=9, mtime=0, fileobj=f_raw
                ) as f_gz:
                    f_gz.write(f_in.read())
            gz_size = os.path.getsize(gz_tmp)
            os.replace(gz_tmp, gz_path)
        finally:
            if os.path.exists(gz_tmp):
                os.remove(gz_tmp)
        stats["raw_bytes"] = raw_size
        stats["gz_bytes"] = gz_size
        return stats
    finally:
        for path in (tmp_in_path, tmp_out_path):
            if os.path.exists(path):
                os.remove(path)


if __name__ == "__main__":
    result = upgrade_database(DICT_GZ)
    print("=== v4 Upgrade Complete ===")
    for k, v in result.items():
        print(f"  {k}: {v}")
