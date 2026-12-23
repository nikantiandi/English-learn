#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Apply P2 content & experience enhancements to offline_dict.sqlite.gz -> v6.

P2 scope (content coverage and lookup experience):

1. Lemma coverage from `exchange` 0: bases
   - Adds `lemmas` rows for pure inflection stubs (e.g. `accidents -> accident`)
     that ECDICT stored as their own entries but never mapped. Independent
     senses (abandoned, abiding, accounting, ...) and P0 shadow words are
     explicitly excluded so nothing starts shadowing real entries again.

2. Modern vocabulary and contractions
   - Adds high-frequency modern / digital / abbreviation entries missing from
     ECDICT: 3D, 3G/4G/5G, MP3/MP4, PDF, JPEG, WAV, USB, Bluetooth, COVID-19,
     vlog, WeChat, TikTok, iPad, JavaScript, smartwatch, U.S., U.K., e.g.,
     i.e., a.m., p.m.
   - Refreshes legacy entries with modern senses and phonetics: startup,
     offline, AR, VR, blog, Google, iPhone, PC, Python, Java, Android, HTML,
     CSS, SQL, API, URL, HTTP, HTTPS, PNG, GPT, email.
   - Adds missing contractions (mustn't, needn't, mightn't, oughtn't, there's)
     and repairs shan't.
   - Merges duplicate `e-mail` into `email` with an alias lemma.

3. Example coverage
   - Adds curated bilingual examples for 140+ high-frequency exam entries
     (mostly KY / CET6 / IELTS) that previously had no example.
   - Adds multi-sense examples for 20 additional high-frequency polysemous
     verbs (take, make, get, give, ...), keeping `entries.example` in sync.

4. Meta bump to v6; schema stays 4.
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

from dict_v6_data import (
    CONTRACTION_ENTRIES,
    CONTRACTION_UPDATES,
    CORE_EXAMPLES,
    EXAMPLE_TEXT_FIXES,
    MODERN_ENTRIES,
    MODERN_ENTRY_UPDATES,
    MULTI_EXAMPLES,
)
from fix_offline_dict_v5 import LEMMA_SHADOWS_TO_DROP

DICT_GZ = (
    Path(__file__).resolve().parent.parent
    / "assets"
    / "dictionary"
    / "offline_dict.sqlite.gz"
)

TARGET_VERSION = "v6"
SCHEMA_VERSION = "4"

_INFLECTION_RE = re.compile(
    r"(的过去式|的过去分词|的复数|的第三人称单数|的现在分词|"
    r"的比较级|的最高级|的过去式及过去分词|的过去式和过去分词)"
)


def _is_inflection_stub(translation: str) -> bool:
    """True only for single-line pure inflection notes.

    Multi-line entries (e.g. `flowers` with both a plural noun and a
    third-person verb sense) are treated as independent entries and are never
    redirected, so their own gloss is not shadowed.
    """
    lines = [line.strip() for line in translation.split("\n") if line.strip()]
    if len(lines) != 1 or len(translation) > 80:
        return False
    return bool(_INFLECTION_RE.search(lines[0]))


def _exchange_base(exchange: str | None) -> str | None:
    if not exchange:
        return None
    for part in exchange.split("/"):
        if part.startswith("0:"):
            base = part[2:].strip()
            if base:
                return base
    return None


def _next_example_id(cur: sqlite3.Cursor) -> int:
    return cur.execute("SELECT COALESCE(MAX(id), 0) + 1 FROM examples").fetchone()[0]


def _insert_example(
    cur: sqlite3.Cursor,
    entry_key: str,
    en: str,
    zh: str | None,
    *,
    pos: str | None = None,
    sense: str | None = None,
    source: str = "curated",
    sort_order: int = 0,
) -> None:
    cur.execute(
        "INSERT INTO examples "
        "(id, entry_key, pos, sense, en, zh, source, sort_order) "
        "VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
        (_next_example_id(cur), entry_key, pos, sense, en, zh, source, sort_order),
    )


def _insert_curated_entry(
    cur: sqlite3.Cursor,
    key: str,
    word: str,
    uk: str,
    us: str | None,
    translation: str,
    en_definition: str,
    example: str,
    example_zh: str,
) -> None:
    if us == uk:
        us = None
    cur.execute(
        "INSERT INTO entries "
        "(key, word, phonetic, phonetic_uk, phonetic_us, translation, "
        "en_definition, tags, collins, oxford, exchange, example, example_zh) "
        "VALUES (?, ?, ?, ?, ?, ?, ?, NULL, 0, 0, NULL, ?, ?)",
        (key, word, uk, uk, us, translation, en_definition, example, example_zh),
    )
    _insert_example(cur, key, example, example_zh, source="curated", sort_order=0)


def _apply_updates(
    cur: sqlite3.Cursor,
    updates: dict[str, dict[str, str | None]],
    keys: set[str],
    stats: dict[str, int],
    stat_key: str,
) -> None:
    for key, fields in updates.items():
        if key not in keys:
            raise AssertionError(f"curated update entry missing: {key}")
        sets: list[str] = []
        params: list[object] = []
        for column, value in fields.items():
            if column in ("phonetic_uk", "phonetic_us"):
                continue
            if column == "example":
                continue
            if column == "example_zh":
                continue
            sets.append(f"{column} = ?")
            params.append(value)
        has_phonetic = "phonetic_uk" in fields
        if has_phonetic:
            uk = fields["phonetic_uk"]
            us = fields.get("phonetic_us")
            if us == uk:
                us = None
            sets.extend(["phonetic = ?", "phonetic_uk = ?", "phonetic_us = ?"])
            params.extend([uk, uk, us])
        if sets:
            params.append(key)
            cur.execute(
                f"UPDATE entries SET {', '.join(sets)} WHERE key = ?", params
            )
        if "example" in fields:
            en = fields["example"]
            zh = fields.get("example_zh")
            cur.execute(
                "UPDATE entries SET example = ?, example_zh = ? WHERE key = ?",
                (en, zh, key),
            )
            has_rows = cur.execute(
                "SELECT 1 FROM examples WHERE entry_key = ? LIMIT 1", (key,)
            ).fetchone()
            if has_rows:
                cur.execute(
                    "UPDATE examples SET en = ?, zh = ? "
                    "WHERE entry_key = ? AND sort_order = 0",
                    (en, zh, key),
                )
            else:
                _insert_example(cur, key, en, zh, source="curated", sort_order=0)
                stats["examples_added"] += 1
        stats[stat_key] += 1


def enhance_database(gz_path: Path) -> dict[str, int]:
    if not gz_path.exists():
        raise FileNotFoundError(f"Dictionary not found: {gz_path}")

    stats: dict[str, int] = {
        "entries": 0,
        "lemmas_backfilled": 0,
        "modern_entries_added": 0,
        "modern_entries_updated": 0,
        "contraction_entries_added": 0,
        "contractions_updated": 0,
        "example_text_fixes": 0,
        "core_examples_added": 0,
        "multi_example_entries_added": 0,
        "multi_examples_added": 0,
        "examples_added": 0,
        "email_merged": 0,
    }

    with tempfile.TemporaryDirectory(prefix="enhance_offline_dict_v6_") as tmpdir:
        db_path = Path(tmpdir) / "offline_dict.sqlite"
        with gzip.open(gz_path, "rb") as fin, open(db_path, "wb") as fout:
            fout.write(fin.read())

        conn = sqlite3.connect(str(db_path))
        conn.row_factory = sqlite3.Row
        try:
            cur = conn.cursor()
            version_row = cur.execute(
                "SELECT value FROM meta WHERE key = 'version'"
            ).fetchone()
            current_version = version_row[0] if version_row else None
            if current_version != "v5":
                raise RuntimeError(
                    f"enhance_offline_dict_v6.py expects a v5 dictionary, got "
                    f"{current_version!r}; run build_offline_dict.py instead"
                )
            keys = {row[0] for row in cur.execute("SELECT key FROM entries")}
            stats["entries"] = len(keys)

            # -- 1. Backfill pure inflection lemmas from exchange 0: --------
            shadow_words = set(LEMMA_SHADOWS_TO_DROP)
            lemma_rows = cur.execute(
                "SELECT inflected, lemma FROM lemmas"
            ).fetchall()
            existing_lemmas = {row["inflected"] for row in lemma_rows}
            candidates = cur.execute(
                "SELECT key, translation, exchange FROM entries "
                "WHERE exchange LIKE '%0:%'"
            ).fetchall()
            to_add: list[tuple[str, str]] = []
            for row in candidates:
                key = row["key"]
                if key in existing_lemmas or key in shadow_words:
                    continue
                base = _exchange_base(row["exchange"])
                if not base or base == key or base not in keys:
                    continue
                if not _is_inflection_stub(row["translation"] or ""):
                    continue
                to_add.append((key, base))
            if len(to_add) < 1500:
                raise AssertionError(
                    f"unexpectedly few inflection lemmas to backfill: {len(to_add)}"
                )
            cur.executemany(
                "INSERT OR REPLACE INTO lemmas (inflected, lemma) VALUES (?, ?)",
                to_add,
            )
            stats["lemmas_backfilled"] = len(to_add)

            # -- 2a. Add modern / digital / abbreviation entries ------------
            for key, (
                word,
                uk,
                us,
                translation,
                en_definition,
                example,
                example_zh,
            ) in MODERN_ENTRIES.items():
                if key in keys:
                    raise AssertionError(f"modern entry already exists: {key}")
                _insert_curated_entry(
                    cur, key, word, uk, us, translation, en_definition,
                    example, example_zh,
                )
                stats["modern_entries_added"] += 1
                stats["examples_added"] += 1

            # -- 2b. Add missing contractions ------------------------------
            for key, (
                word,
                uk,
                us,
                translation,
                en_definition,
                example,
                example_zh,
            ) in CONTRACTION_ENTRIES.items():
                if key in keys:
                    raise AssertionError(f"contraction entry already exists: {key}")
                _insert_curated_entry(
                    cur, key, word, uk, us, translation, en_definition,
                    example, example_zh,
                )
                stats["contraction_entries_added"] += 1
                stats["examples_added"] += 1

            # -- 2c. Refresh existing entries with modern senses -----------
            _apply_updates(
                cur, MODERN_ENTRY_UPDATES, keys, stats, "modern_entries_updated"
            )
            _apply_updates(
                cur, CONTRACTION_UPDATES, keys, stats, "contractions_updated"
            )

            # -- 2d. Fix awkward machine translations of existing examples -
            for key, (expected_en, new_zh) in EXAMPLE_TEXT_FIXES.items():
                row = cur.execute(
                    "SELECT example FROM entries WHERE key = ?", (key,)
                ).fetchone()
                if row is None:
                    raise AssertionError(f"example fix entry missing: {key}")
                if (row["example"] or "").strip() != expected_en:
                    raise AssertionError(
                        f"example text changed for {key}: {row['example']!r}"
                    )
                cur.execute(
                    "UPDATE entries SET example_zh = ? WHERE key = ?", (new_zh, key)
                )
                cur.execute(
                    "UPDATE examples SET zh = ? "
                    "WHERE entry_key = ? AND sort_order = 0",
                    (new_zh, key),
                )
                stats["example_text_fixes"] += 1

            # -- 3a. Backfill core examples that were missing --------------
            for key, (en, zh) in CORE_EXAMPLES.items():
                if key not in keys:
                    raise AssertionError(f"core example entry missing: {key}")
                row = cur.execute(
                    "SELECT example FROM entries WHERE key = ?", (key,)
                ).fetchone()
                has_rows = cur.execute(
                    "SELECT 1 FROM examples WHERE entry_key = ? LIMIT 1", (key,)
                ).fetchone()
                if has_rows or (row["example"] or "").strip():
                    raise AssertionError(
                        f"core entry already has an example: {key}"
                    )
                cur.execute(
                    "UPDATE entries SET example = ?, example_zh = ? WHERE key = ?",
                    (en, zh, key),
                )
                _insert_example(cur, key, en, zh, source="curated", sort_order=0)
                stats["core_examples_added"] += 1
                stats["examples_added"] += 1

            # -- 3b. Add multi-sense examples for polysemous verbs ---------
            for key, items in MULTI_EXAMPLES.items():
                if key not in keys:
                    raise AssertionError(f"multi-example entry missing: {key}")
                if not items:
                    raise AssertionError(f"empty multi-example list: {key}")
                cur.execute("DELETE FROM examples WHERE entry_key = ?", (key,))
                for idx, (pos, sense, en, zh) in enumerate(items):
                    _insert_example(
                        cur, key, en, zh, pos=pos, sense=sense,
                        source="curated", sort_order=idx,
                    )
                    stats["multi_examples_added"] += 1
                primary_en, primary_zh = items[0][2], items[0][3]
                cur.execute(
                    "UPDATE entries SET example = ?, example_zh = ? WHERE key = ?",
                    (primary_en, primary_zh, key),
                )
                stats["multi_example_entries_added"] += 1

            # -- 2e. Merge duplicate e-mail into email ---------------------
            if "e-mail" in keys and "email" in keys:
                email_has_primary = cur.execute(
                    "SELECT 1 FROM examples WHERE entry_key = 'email' "
                    "AND sort_order = 0"
                ).fetchone()
                next_order = 1 if email_has_primary else 0
                cur.execute(
                    "UPDATE examples SET entry_key = 'email', sort_order = ? "
                    "WHERE entry_key = 'e-mail'",
                    (next_order,),
                )
                cur.execute("DELETE FROM entries WHERE key = 'e-mail'")
                cur.execute(
                    "INSERT OR REPLACE INTO lemmas (inflected, lemma) "
                    "VALUES ('e-mail', 'email')"
                )
                stats["email_merged"] = 1

            # Defensive cleanup: dangling / self-referencing lemma rows.
            cur.execute(
                "DELETE FROM lemmas WHERE inflected = lemma OR lemma NOT IN "
                "(SELECT key FROM entries)"
            )

            # -- 4. Meta + integrity ---------------------------------------
            entry_count = cur.execute("SELECT COUNT(*) FROM entries").fetchone()[0]
            lemma_count = cur.execute("SELECT COUNT(*) FROM lemmas").fetchone()[0]
            example_count = cur.execute("SELECT COUNT(*) FROM examples").fetchone()[0]
            dual_count = cur.execute(
                "SELECT COUNT(*) FROM entries WHERE phonetic_uk IS NOT NULL "
                "AND phonetic_us IS NOT NULL AND phonetic_uk != phonetic_us"
            ).fetchone()[0]
            multi_example_count = cur.execute(
                "SELECT COUNT(*) FROM (SELECT entry_key FROM examples "
                "GROUP BY entry_key HAVING COUNT(*) > 1)"
            ).fetchone()[0]

            meta_updates = {
                "version": TARGET_VERSION,
                "schema_version": SCHEMA_VERSION,
                "entry_count": str(entry_count),
                "lemma_count": str(lemma_count),
                "example_count": str(example_count),
                "dual_phonetic_count": str(dual_count),
                "multi_example_entry_count": str(multi_example_count),
                "sources": "ECDICT (MIT) + Tatoeba (CC-BY 2.0 FR) + Curated v2-v6",
            }
            cur.executemany(
                "INSERT OR REPLACE INTO meta (key, value) VALUES (?, ?)",
                list(meta_updates.items()),
            )

            conn.commit()
            cur.execute("VACUUM")
            conn.commit()

            check = [row[0] for row in cur.execute("PRAGMA integrity_check").fetchall()]
            assert check == ["ok"], f"integrity check failed: {check}"
            quick = [row[0] for row in cur.execute("PRAGMA quick_check").fetchall()]
            assert quick == ["ok"], f"quick_check failed: {quick}"
        finally:
            conn.close()

        # Deterministic gzip (level 9, mtime=0); write next to target so
        # os.replace stays on the same drive (Windows cannot rename across drives).
        tmp_out = gz_path.with_name(gz_path.name + ".tmp")
        try:
            with open(db_path, "rb") as f_in, open(tmp_out, "wb") as f_raw:
                with gzip.GzipFile(
                    filename="", mode="wb", compresslevel=9, mtime=0, fileobj=f_raw
                ) as f_gz:
                    f_gz.write(f_in.read())
            stats["raw_bytes"] = db_path.stat().st_size
            stats["gz_bytes"] = tmp_out.stat().st_size
            os.replace(tmp_out, gz_path)
        finally:
            if tmp_out.exists():
                tmp_out.unlink()

    return stats


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    result = enhance_database(DICT_GZ)
    print("=== v6 P2 Content Enhancement Complete ===")
    for key, value in result.items():
        print(f"  {key}: {value}")
