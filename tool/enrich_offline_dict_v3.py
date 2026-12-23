#!/usr/bin/env python3
"""Apply Priority-2 enrichments to offline_dict.sqlite.gz -> v3.

Improvements in v3:
1. Insert ~220 curated high-frequency multi-word phrases, phrasal verbs,
   academic/exam connectors, and daily idioms with IPA and bilingual examples.
2. Fix 27 domain-only/broken core & exam entries (e.g., download, flowers,
   laptop, online, stressful, internet, funding, recycling, etc.) plus minor
   v2 leftovers (`baruch` duplicate `n. n.`, `cluttered`, `cance`/`reservior`).
3. Clean trailing `;`/`,` punctuation on truncated core/exam `en_definition`.
4. Backfill missing phonetics across Oxford 3000, zk, gk, cet4, cet6, ky, and
   ielts via curated IPA + phonologically accurate regular-inflection derivation.
5. Backfill all 179 missing Oxford 3000 examples (100% example coverage).
6. Replace the worst overused (7x-12x) and awkward Tatoeba examples on
   ultra-high-frequency words (e.g., `Muiriel's birthday`, `long term`, `cluttered`).
7. Bump `meta.version` to `v3`, update counts, `VACUUM`, and re-compress.
"""

from __future__ import annotations

import gzip
import os
import re
import sqlite3
import sys
import tempfile
from pathlib import Path

from dict_v3_data import (
    CORE_FIXES,
    CURATED_PHONETICS,
    OXFORD_EXAMPLES,
    PHRASES,
    REPLACED_EXAMPLES,
)

DEFAULT_DICT_GZ = (
    Path(__file__).resolve().parent.parent
    / "assets"
    / "dictionary"
    / "offline_dict.sqlite.gz"
)
TARGET_VERSION = "v3"


def _read_meta_version(cur) -> str | None:
    try:
        row = cur.execute("SELECT value FROM meta WHERE key = 'version'").fetchone()
    except sqlite3.OperationalError:
        return None
    return row[0] if row else None

_SIBILANT_END = ("s", "z", "ʃ", "ʒ", "tʃ", "dʒ")
_VOICELESS_END = ("p", "t", "k", "f", "θ")


def _clean_single_ipa(raw: str) -> str | None:
    """Extract the first clean pronunciation segment for inflection derivation."""
    if not raw:
        return None
    # Split on semicolon/comma/dot separators used for multi-pronunciations.
    part = re.split(r"[;,]", raw.strip())[0].strip()
    part = re.sub(r"^(?:UK|US|BrE|AmE):\s*", "", part, flags=re.IGNORECASE).strip()
    part = part.strip("/[] ")
    if not part or " " in part:
        return None
    return part


def _derive_plural_ipa(base_ipa: str) -> str | None:
    ipa = base_ipa
    if ipa.endswith("(r)"):
        return ipa[:-3] + "z"
    if any(ipa.endswith(s) for s in _SIBILANT_END):
        return ipa + "ɪz"
    if any(ipa.endswith(v) for v in _VOICELESS_END):
        return ipa + "s"
    return ipa + "z"


def _derive_ed_ipa(base_ipa: str) -> str | None:
    ipa = base_ipa.removesuffix("(r)")
    if ipa.endswith(("t", "d")):
        return ipa + "ɪd"
    if ipa.endswith(("p", "k", "f", "θ", "s", "ʃ", "tʃ")):
        return ipa + "t"
    return ipa + "d"


def _derive_ing_ipa(base_ipa: str) -> str | None:
    ipa = base_ipa
    if ipa.endswith("(r)"):
        return ipa[:-3] + "rɪŋ"
    if ipa.endswith("r"):
        return ipa + "ɪŋ"
    return ipa + "ɪŋ"


def _derive_ly_ipa(base_ipa: str) -> str | None:
    ipa = base_ipa
    if ipa.endswith("əl"):
        return ipa[:-2] + "li"
    if ipa.endswith("l"):
        return ipa + "i"
    if ipa.endswith("i"):
        return ipa + "li"
    return ipa + "li"


def derive_phonetic(key: str, cur: sqlite3.Cursor) -> tuple[str | None, str | None]:
    """Derive IPA for an inflected word from its base form when unambiguous."""
    def get_base_ipa(base: str) -> str | None:
        row = cur.execute(
            "SELECT phonetic FROM entries WHERE key = ?", (base,)
        ).fetchone()
        if not row or not row[0]:
            return None
        return _clean_single_ipa(row[0])

    # 1. Explicit lemma lookup
    lemma_row = cur.execute(
        "SELECT lemma FROM lemmas WHERE inflected = ?", (key,)
    ).fetchone()
    base_candidates = [lemma_row[0]] if lemma_row else []

    # 2. Regular suffix rules
    if key.endswith("ies") and len(key) > 4:
        for base in base_candidates + [key[:-3] + "y"]:
            b = get_base_ipa(base)
            if b:
                return _derive_plural_ipa(b), f"ies:{base}"

    if key.endswith("s") and not key.endswith("ss") and len(key) > 3:
        candidates = list(base_candidates) + [key[:-1]]
        if key.endswith("es") and len(key) > 4:
            candidates.append(key[:-2])
        for base in candidates:
            b = get_base_ipa(base)
            if b:
                return _derive_plural_ipa(b), f"s:{base}"

    if key.endswith("ing") and len(key) > 5:
        stem = key[:-3]
        candidates = list(base_candidates) + [stem, stem + "e"]
        if len(stem) >= 3 and stem[-1] == stem[-2]:
            candidates.append(stem[:-1])
        for base in candidates:
            b = get_base_ipa(base)
            if b:
                return _derive_ing_ipa(b), f"ing:{base}"

    if key.endswith("ed") and len(key) > 4:
        stem = key[:-2]
        candidates = list(base_candidates) + [stem, key[:-1]]
        if key.endswith("ied"):
            candidates.append(key[:-3] + "y")
        if len(stem) >= 3 and stem[-1] == stem[-2]:
            candidates.append(stem[:-1])
        for base in candidates:
            b = get_base_ipa(base)
            if b:
                return _derive_ed_ipa(b), f"ed:{base}"

    if key.endswith("ily") and len(key) > 5:
        base = key[:-3] + "y"
        b = get_base_ipa(base)
        if b:
            return b + "li" if not b.endswith("i") else b[:-1] + "ɪli", f"ily:{base}"

    if key.endswith("ly") and len(key) > 4:
        stem = key[:-2]
        candidates = [stem]
        if stem.endswith("l"):
            candidates.append(stem + "l")
        candidates.append(stem + "e")
        for base in candidates:
            b = get_base_ipa(base)
            if b:
                return _derive_ly_ipa(b), f"ly:{base}"

    if key.endswith("er") and len(key) > 4:
        stem = key[:-2]
        candidates = list(base_candidates) + [stem, stem + "e"]
        if key.endswith("ier"):
            candidates.append(key[:-3] + "y")
        if len(stem) >= 3 and stem[-1] == stem[-2]:
            candidates.append(stem[:-1])
        for base in candidates:
            b = get_base_ipa(base)
            if b:
                return b.removesuffix("(r)") + "ə(r)", f"er:{base}"

    return None, None


def enrich_dictionary(gz_path: Path) -> None:
    if not gz_path.exists():
        raise FileNotFoundError(f"Dictionary not found: {gz_path}")

    with tempfile.TemporaryDirectory(prefix="enrich_offline_dict_v3_") as tmpdir:
        db_path = Path(tmpdir) / "offline_dict.sqlite"
        with gzip.open(gz_path, "rb") as fin, open(db_path, "wb") as fout:
            fout.write(fin.read())

        conn = sqlite3.connect(str(db_path))
        try:
            cur = conn.cursor()
            current_version = _read_meta_version(cur)
            if current_version != "v2":
                raise RuntimeError(
                    f"enrich_offline_dict_v3.py expects a v2 dictionary, got "
                    f"{current_version!r}; run build_offline_dict.py to apply only "
                    "the missing stages"
                )
            entry_keys = {row[0] for row in cur.execute("SELECT key FROM entries")}
            for label, mapping in (
                ("CORE_FIXES", CORE_FIXES),
                ("CURATED_PHONETICS", CURATED_PHONETICS),
                ("OXFORD_EXAMPLES", OXFORD_EXAMPLES),
                ("REPLACED_EXAMPLES", REPLACED_EXAMPLES),
            ):
                missing = sorted(set(mapping) - entry_keys)
                if missing:
                    raise AssertionError(
                        f"{label} keys missing from entries: {missing}"
                    )

            stats = {
                "core_fixes": 0,
                "en_def_trailing_cleaned": 0,
                "curated_phonetics": 0,
                "derived_phonetics": 0,
                "oxford_examples_added": 0,
                "examples_replaced": 0,
                "phrases_upserted": 0,
            }

            # 1. Apply core/exam fixes (domain-only & broken entries, baruch, cluttered, etc.).
            for key, fields in CORE_FIXES.items():
                cols = list(fields.keys())
                vals = [fields[c] for c in cols]
                set_clause = ", ".join(f"{c} = ?" for c in cols)
                cur.execute(
                    f"UPDATE entries SET {set_clause} WHERE key = ?",
                    (*vals, key),
                )
                stats["core_fixes"] += cur.rowcount

            # 2. Clean trailing `;` / `,` in truncated core/exam en_definition.
            en_rows = cur.execute(
                """
                SELECT key, en_definition FROM entries
                WHERE (oxford = 1 OR COALESCE(tags, '') != '')
                  AND en_definition IS NOT NULL AND TRIM(en_definition) != ''
                """
            ).fetchall()
            en_updates: list[tuple[str, str]] = []
            for key, ed in en_rows:
                stripped = ed.rstrip()
                cleaned = re.sub(r"[,;]\s*$", "", stripped)
                # Also strip dangling `; as` fragments from old Webster entries.
                cleaned = re.sub(r";\s+as$", "", cleaned)
                if cleaned != ed and cleaned.strip():
                    en_updates.append((cleaned, key))
            if en_updates:
                cur.executemany(
                    "UPDATE entries SET en_definition = ? WHERE key = ?",
                    en_updates,
                )
                stats["en_def_trailing_cleaned"] = len(en_updates)

            # 3. Apply curated phonetics (only when missing or explicitly curated).
            for key, ph in CURATED_PHONETICS.items():
                cur.execute(
                    "UPDATE entries SET phonetic = ? WHERE key = ?",
                    (ph, key),
                )
                stats["curated_phonetics"] += cur.rowcount

            # 4. Derive missing phonetics for core/exam words (oxford, zk, gk, cet4, cet6, ky, ielts).
            missing_ph_rows = cur.execute(
                """
                SELECT key FROM entries
                WHERE (oxford = 1
                       OR (' ' || COALESCE(tags, '') || ' ') LIKE '% zk %'
                       OR (' ' || COALESCE(tags, '') || ' ') LIKE '% gk %'
                       OR (' ' || COALESCE(tags, '') || ' ') LIKE '% cet4 %'
                       OR (' ' || COALESCE(tags, '') || ' ') LIKE '% cet6 %'
                       OR (' ' || COALESCE(tags, '') || ' ') LIKE '% ky %'
                       OR (' ' || COALESCE(tags, '') || ' ') LIKE '% ielts %')
                  AND (phonetic IS NULL OR TRIM(phonetic) = '')
                ORDER BY key
                """
            ).fetchall()
            derived_updates: list[tuple[str, str]] = []
            derived_samples: list[tuple[str, str, str]] = []
            still_missing: list[str] = []
            for (key,) in missing_ph_rows:
                ipa, reason = derive_phonetic(key, cur)
                if ipa:
                    derived_updates.append((ipa, key))
                    if len(derived_samples) < 25:
                        derived_samples.append((key, ipa, reason or ""))
                else:
                    still_missing.append(key)
            if derived_updates:
                cur.executemany(
                    "UPDATE entries SET phonetic = ? WHERE key = ?",
                    derived_updates,
                )
                stats["derived_phonetics"] = len(derived_updates)

            # 5. Backfill all 179 missing Oxford 3000 examples.
            for key, (ex, ex_zh) in OXFORD_EXAMPLES.items():
                cur.execute(
                    """
                    UPDATE entries
                    SET example = ?, example_zh = ?
                    WHERE key = ? AND (example IS NULL OR TRIM(example) = '')
                    """,
                    (ex, ex_zh, key),
                )
                stats["oxford_examples_added"] += cur.rowcount

            # 6. Replace heavily reused (7x-12x) or awkward Tatoeba examples.
            for key, (ex, ex_zh) in REPLACED_EXAMPLES.items():
                cur.execute(
                    "UPDATE entries SET example = ?, example_zh = ? WHERE key = ?",
                    (ex, ex_zh, key),
                )
                stats["examples_replaced"] += cur.rowcount

            # 7. Insert curated multi-word phrases & idioms.
            phrase_rows = [
                (key, word, ph, tr, en_def, tags, collins, oxford, None, ex, ex_zh)
                for (key, word, ph, tr, en_def, tags, collins, oxford, ex, ex_zh) in PHRASES
            ]
            cur.executemany(
                """
                INSERT OR REPLACE INTO entries
                (key, word, phonetic, translation, en_definition, tags, collins, oxford, exchange, example, example_zh)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                phrase_rows,
            )
            stats["phrases_upserted"] = len(phrase_rows)

            # 8. Update meta counts & version tag.
            entry_count = cur.execute("SELECT COUNT(*) FROM entries").fetchone()[0]
            example_count = cur.execute(
                "SELECT COUNT(*) FROM entries WHERE example IS NOT NULL AND TRIM(example) != ''"
            ).fetchone()[0]
            lemma_count = cur.execute("SELECT COUNT(*) FROM lemmas").fetchone()[0]
            phrase_count = cur.execute(
                "SELECT COUNT(*) FROM entries WHERE key LIKE '% %'"
            ).fetchone()[0]

            cur.executemany(
                "INSERT OR REPLACE INTO meta (key, value) VALUES (?, ?)",
                [
                    ("version", TARGET_VERSION),
                    ("entry_count", str(entry_count)),
                    ("example_count", str(example_count)),
                    ("lemma_count", str(lemma_count)),
                ],
            )

            conn.commit()
            cur.execute("VACUUM")
            conn.commit()
        finally:
            conn.close()

        raw_bytes = db_path.read_bytes()
        compressed = gzip.compress(raw_bytes, compresslevel=9, mtime=0)
        tmp_gz = gz_path.with_suffix(".gz.tmp")
        tmp_gz.write_bytes(compressed)
        os.replace(tmp_gz, gz_path)

        print("Enrichment v3 stats:")
        for k, v in stats.items():
            print(f"  {k}: {v}")
        print(f"  phrases_in_db (spaces in key): {phrase_count}")
        print(f"  still_missing_phonetics_core_ielts ({len(still_missing)}): {still_missing}")
        print("Sample derived phonetics:")
        for k, ipa, reason in derived_samples:
            print(f"  {k:22s} -> {ipa:26s} ({reason})")
        print(
            f"Final meta: version={TARGET_VERSION}, entries={entry_count}, "
            f"examples={example_count}, lemmas={lemma_count}"
        )
        print(f"Size: raw={len(raw_bytes):,} bytes, gz={len(compressed):,} bytes")


def main() -> int:
    gz_path = Path(sys.argv[1]) if len(sys.argv) > 1 else DEFAULT_DICT_GZ
    enrich_dictionary(gz_path)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
