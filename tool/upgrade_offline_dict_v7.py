#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Apply v7 data quality improvements and size pruning to offline_dict.sqlite.gz.

v7 scope (keeps schema_version = 4 compatible):

1. Unshadow high-value / lexicalized entries
   - Removes `lemmas` redirects for lexicalized plurals, participles,
     prepositions, conjunctions, and homographs (`glasses`, `based`,
     `according`, `specifics`, `fundamentals`, `headphones`, `furnishings`,
     `manners`, `feelings`, `findings`, `readings`, `things`, `years`,
     `growing`, `supposing`, `does`, `stuck`, `torn`, `withdrawn`, ...).
   - Upgrades translations and IPA for unshadowed entries that previously had
     bare inflection stubs or missing phonetics.

2. Fix broken lemma targets & flatten all chained `lemmas`
   - Applies targeted lemma fixes (`bluer -> blue`, `looser -> loose`,
     `hove/hoves/hoving -> heave`, drops bogus `resolder`/`ester`/`hanker`).
   - Flattens every multi-hop chain `A -> B -> C` to `A -> C` with cycle and
     self-loop breaking so `chained_lemmas == 0` (e.g. `backbiting -> backbite`).

3. Backfill missing core phonetics
   - Adds accurate UK/US IPA for all unshadowed exam/Collins/Oxford entries
     that had no phonetics.

4. Clean domain-tag-leading core entries
   - Rewrites all 82 unshadowed core entries whose translation started with
     `[计]`, `[医]`, `[化]`, `[经]`, `[法]`, etc. so the primary general
     meaning appears first (`benchmark`, `air-conditioning`, `apr`, `gdp`,
     `clean-up`, `break-up`, `vcr`, `macho`, ...).

5. Add missing common contractions & colloquialisms
   - Inserts 25 missing contractions/spoken forms (`here's`, `how's`,
     `where's`, `you'll`, `she'll`, `you'd`, `gonna`, `wanna`, `gotta`,
     `should've`, `would've`, `could've`, `must've`, ...) with IPA and
     bilingual examples, and fixes corrupted/weak entries (`ain't`, `they'd`,
     `he's`, `he'll`, `he'd`, `shouldn't`).

6. Prune redundancy & VACUUM
   - Deletes unreachable shadowed `entries` rows (and their shadowed
     `examples` rows) while preserving zero dangling `lemmas` or `examples`.
   - Clears redundant `entries.phonetic` (where equal to `phonetic_uk`) and
     `entries.example` / `entries.example_zh` (where duplicated in `examples`)
     to `''` without dropping columns (`schema_version = 4`).
   - Updates `meta` (`version = 'v7'`), runs `VACUUM` and `PRAGMA integrity_check`.
"""

from __future__ import annotations

import gzip
import os
import sqlite3
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from dict_v7_data import (
    CONTRACTION_ENTRIES,
    CONTRACTION_UPDATES,
    CORE_PHONETIC_BACKFILL,
    DOMAIN_TAG_CLEANUPS,
    LEMMA_DELETES,
    LEMMA_RETARGETS,
    UNSHADOW_ENTRY_UPDATES,
    UNSHADOW_LEMMAS,
)

DICT_GZ = (
    Path(__file__).resolve().parent.parent
    / "assets"
    / "dictionary"
    / "offline_dict.sqlite.gz"
)

TARGET_VERSION = "v7"
SCHEMA_VERSION = "4"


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


def upgrade_database(gz_path: Path) -> dict[str, int]:
    if not gz_path.exists():
        raise FileNotFoundError(f"Dictionary not found: {gz_path}")

    stats: dict[str, int] = {
        "before_gz_bytes": gz_path.stat().st_size,
        "before_raw_bytes": 0,
        "before_entries": 0,
        "before_lemmas": 0,
        "before_examples": 0,
        "unshadowed_lemmas": 0,
        "unshadow_entries_updated": 0,
        "lemmas_deleted": 0,
        "lemmas_retargeted": 0,
        "chains_flattened": 0,
        "cycles_or_self_broken": 0,
        "core_phonetics_filled": 0,
        "domain_tags_cleaned": 0,
        "contractions_added": 0,
        "contractions_updated": 0,
        "shadowed_examples_pruned": 0,
        "shadowed_entries_pruned": 0,
        "redundant_phonetics_cleared": 0,
        "redundant_examples_cleared": 0,
        "after_entries": 0,
        "after_lemmas": 0,
        "after_examples": 0,
        "after_raw_bytes": 0,
        "after_gz_bytes": 0,
    }

    with tempfile.TemporaryDirectory(prefix="upgrade_offline_dict_v7_") as tmpdir:
        db_path = Path(tmpdir) / "offline_dict.sqlite"
        with gzip.open(gz_path, "rb") as fin, open(db_path, "wb") as fout:
            fout.write(fin.read())
        stats["before_raw_bytes"] = db_path.stat().st_size

        conn = sqlite3.connect(str(db_path))
        conn.row_factory = sqlite3.Row
        try:
            cur = conn.cursor()
            version_row = cur.execute(
                "SELECT value FROM meta WHERE key = 'version'"
            ).fetchone()
            current_version = version_row[0] if version_row else None
            if current_version != "v6":
                raise RuntimeError(
                    f"upgrade_offline_dict_v7.py expects a v6 dictionary, got "
                    f"{current_version!r}; run build_offline_dict.py instead"
                )

            stats["before_entries"] = cur.execute(
                "SELECT COUNT(*) FROM entries"
            ).fetchone()[0]
            stats["before_lemmas"] = cur.execute(
                "SELECT COUNT(*) FROM lemmas"
            ).fetchone()[0]
            stats["before_examples"] = cur.execute(
                "SELECT COUNT(*) FROM examples"
            ).fetchone()[0]

            entry_keys = {row[0] for row in cur.execute("SELECT key FROM entries")}

            # -- 1. Unshadow high-value / lexicalized entries ---------------
            for key in UNSHADOW_LEMMAS:
                if key not in entry_keys:
                    raise AssertionError(f"unshadow entry missing from entries: {key}")
                res = cur.execute("DELETE FROM lemmas WHERE inflected = ?", (key,))
                stats["unshadowed_lemmas"] += res.rowcount

            for key, fields in UNSHADOW_ENTRY_UPDATES.items():
                if key not in entry_keys:
                    raise AssertionError(f"unshadow update entry missing: {key}")
                sets: list[str] = []
                params: list[object] = []
                if "translation" in fields and fields["translation"] is not None:
                    sets.append("translation = ?")
                    params.append(fields["translation"])
                if "phonetic_uk" in fields:
                    uk = fields["phonetic_uk"]
                    us = fields.get("phonetic_us")
                    if us == uk:
                        us = None
                    sets.extend(
                        ["phonetic = ''", "phonetic_uk = ?", "phonetic_us = ?"]
                    )
                    params.extend([uk, us])
                if sets:
                    params.append(key)
                    cur.execute(
                        f"UPDATE entries SET {', '.join(sets)} WHERE key = ?",
                        params,
                    )
                    stats["unshadow_entries_updated"] += 1

            # -- 2. Fix bad lemmas & flatten all chained lemmas -------------
            for key in LEMMA_DELETES:
                res = cur.execute("DELETE FROM lemmas WHERE inflected = ?", (key,))
                stats["lemmas_deleted"] += res.rowcount

            for inflected, target in LEMMA_RETARGETS.items():
                if target not in entry_keys:
                    raise AssertionError(
                        f"retarget target missing from entries: {inflected} -> {target}"
                    )
                if inflected == target:
                    raise AssertionError(f"self-retarget: {inflected}")
                cur.execute(
                    "INSERT OR REPLACE INTO lemmas (inflected, lemma) VALUES (?, ?)",
                    (inflected, target),
                )
                stats["lemmas_retargeted"] += 1

            # Flatten every A -> B -> C chain to A -> C with cycle/self breaking.
            lemmas_map = dict(
                cur.execute("SELECT inflected, lemma FROM lemmas").fetchall()
            )
            to_update: list[tuple[str, str]] = []
            to_delete: list[tuple[str]] = []
            for inflected, lemma in lemmas_map.items():
                visited = {inflected}
                target = lemma
                is_cycle = False
                while target in lemmas_map:
                    if target in visited:
                        is_cycle = True
                        break
                    visited.add(target)
                    target = lemmas_map[target]
                if is_cycle or target == inflected or target not in entry_keys:
                    to_delete.append((inflected,))
                    stats["cycles_or_self_broken"] += 1
                elif target != lemma:
                    to_update.append((target, inflected))
                    stats["chains_flattened"] += 1

            if to_delete:
                cur.executemany(
                    "DELETE FROM lemmas WHERE inflected = ?", to_delete
                )
            if to_update:
                cur.executemany(
                    "UPDATE lemmas SET lemma = ? WHERE inflected = ?", to_update
                )

            chained_left = cur.execute(
                "SELECT COUNT(*) FROM lemmas l1 "
                "JOIN lemmas l2 ON l1.lemma = l2.inflected"
            ).fetchone()[0]
            assert chained_left == 0, f"chained_lemmas remained: {chained_left}"

            # -- 3. Backfill missing core phonetics -------------------------
            for key, (uk, us) in CORE_PHONETIC_BACKFILL.items():
                if key not in entry_keys:
                    raise AssertionError(f"phonetic backfill entry missing: {key}")
                if us == uk:
                    us = None
                cur.execute(
                    "UPDATE entries SET phonetic = '', phonetic_uk = ?, phonetic_us = ? "
                    "WHERE key = ?",
                    (uk, us, key),
                )
                stats["core_phonetics_filled"] += 1

            missing_core_phon = cur.execute(
                """
                SELECT e.key FROM entries e
                LEFT JOIN lemmas l ON e.key = l.inflected
                WHERE l.inflected IS NULL
                  AND ((e.tags IS NOT NULL AND trim(e.tags) != '')
                       OR e.collins > 0 OR e.oxford = 1)
                  AND (e.phonetic_uk IS NULL OR trim(e.phonetic_uk) = '')
                  AND (e.phonetic_us IS NULL OR trim(e.phonetic_us) = '')
                """
            ).fetchall()
            if missing_core_phon:
                sample = [r[0] for r in missing_core_phon[:15]]
                raise AssertionError(
                    f"unshadowed core entries still missing phonetics "
                    f"({len(missing_core_phon)}): {sample}"
                )

            # -- 4. Clean domain-tag-leading core entries -------------------
            for key, translation in DOMAIN_TAG_CLEANUPS.items():
                if key not in entry_keys:
                    raise AssertionError(f"domain cleanup entry missing: {key}")
                if translation.lstrip().startswith("["):
                    raise AssertionError(
                        f"cleaned translation still starts with '[': {key}"
                    )
                cur.execute(
                    "UPDATE entries SET translation = ? WHERE key = ?",
                    (translation, key),
                )
                stats["domain_tags_cleaned"] += 1

            remaining_domain_leading = cur.execute(
                """
                SELECT e.key FROM entries e
                LEFT JOIN lemmas l ON e.key = l.inflected
                WHERE l.inflected IS NULL
                  AND ((e.tags IS NOT NULL AND trim(e.tags) != '')
                       OR e.collins > 0 OR e.oxford = 1)
                  AND ltrim(e.translation) LIKE '[%'
                """
            ).fetchall()
            if remaining_domain_leading:
                sample = [r[0] for r in remaining_domain_leading[:15]]
                raise AssertionError(
                    f"core entries still starting with domain tag "
                    f"({len(remaining_domain_leading)}): {sample}"
                )

            # -- 5. Add missing contractions & fix weak existing ones -------
            for key, (
                word,
                uk,
                us,
                translation,
                en_definition,
                example,
                example_zh,
            ) in CONTRACTION_ENTRIES.items():
                if key in entry_keys:
                    raise AssertionError(f"contraction entry already exists: {key}")
                if us == uk:
                    us = None
                cur.execute(
                    "INSERT INTO entries "
                    "(key, word, phonetic, phonetic_uk, phonetic_us, translation, "
                    "en_definition, tags, collins, oxford, exchange, example, example_zh) "
                    "VALUES (?, ?, '', ?, ?, ?, ?, NULL, 0, 0, NULL, '', '')",
                    (key, word, uk, us, translation, en_definition),
                )
                _insert_example(
                    cur, key, example, example_zh, source="curated", sort_order=0
                )
                entry_keys.add(key)
                stats["contractions_added"] += 1

            for key, fields in CONTRACTION_UPDATES.items():
                if key not in entry_keys:
                    raise AssertionError(f"contraction update entry missing: {key}")
                if "translation" in fields and fields["translation"] is not None:
                    cur.execute(
                        "UPDATE entries SET translation = ? WHERE key = ?",
                        (fields["translation"], key),
                    )
                    stats["contractions_updated"] += 1

            # -- 6. Prune unreachable shadowed entries & redundant columns --
            # Remove examples attached to entries that remain shadowed by lemmas.
            res_ex = cur.execute(
                "DELETE FROM examples WHERE entry_key IN "
                "(SELECT inflected FROM lemmas)"
            )
            stats["shadowed_examples_pruned"] = res_ex.rowcount

            # Remove unreachable shadowed entries rows (safe because chained_lemmas == 0).
            res_en = cur.execute(
                "DELETE FROM entries WHERE key IN "
                "(SELECT inflected FROM lemmas)"
            )
            stats["shadowed_entries_pruned"] = res_en.rowcount

            # Clear redundant entries.phonetic where equal to phonetic_uk.
            res_ph = cur.execute(
                "UPDATE entries SET phonetic = '' "
                "WHERE phonetic IS NOT NULL AND phonetic != '' "
                "AND phonetic = phonetic_uk"
            )
            stats["redundant_phonetics_cleared"] = res_ph.rowcount

            # Clear redundant entries.example / example_zh where duplicated in examples.
            res_dup_ex = cur.execute(
                """
                UPDATE entries SET example = '', example_zh = ''
                WHERE (example IS NOT NULL AND example != '')
                  AND EXISTS (
                    SELECT 1 FROM examples x
                    WHERE x.entry_key = entries.key
                      AND x.en = entries.example
                      AND COALESCE(x.zh, '') = COALESCE(entries.example_zh, '')
                  )
                """
            )
            stats["redundant_examples_cleared"] = res_dup_ex.rowcount

            # Defensive integrity checks before updating meta.
            dangling_lemmas = cur.execute(
                "SELECT COUNT(*) FROM lemmas l LEFT JOIN entries e ON e.key = l.lemma "
                "WHERE e.key IS NULL"
            ).fetchone()[0]
            orphan_examples = cur.execute(
                "SELECT COUNT(*) FROM examples x LEFT JOIN entries e ON e.key = x.entry_key "
                "WHERE e.key IS NULL"
            ).fetchone()[0]
            shadowed_entries = cur.execute(
                "SELECT COUNT(*) FROM entries e JOIN lemmas l ON e.key = l.inflected"
            ).fetchone()[0]
            assert dangling_lemmas == 0, f"dangling_lemmas={dangling_lemmas}"
            assert orphan_examples == 0, f"orphan_examples={orphan_examples}"
            assert shadowed_entries == 0, f"shadowed_entries={shadowed_entries}"

            # -- 7. Update meta, VACUUM, integrity_check --------------------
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

            stats["after_entries"] = entry_count
            stats["after_lemmas"] = lemma_count
            stats["after_examples"] = example_count

            meta_updates = {
                "version": TARGET_VERSION,
                "schema_version": SCHEMA_VERSION,
                "entry_count": str(entry_count),
                "lemma_count": str(lemma_count),
                "example_count": str(example_count),
                "dual_phonetic_count": str(dual_count),
                "multi_example_entry_count": str(multi_example_count),
                "sources": "ECDICT (MIT) + Tatoeba (CC-BY 2.0 FR) + Curated v2-v7",
            }
            cur.executemany(
                "INSERT OR REPLACE INTO meta (key, value) VALUES (?, ?)",
                list(meta_updates.items()),
            )

            conn.commit()
            cur.execute("VACUUM")
            conn.commit()

            check = [row[0] for row in cur.execute("PRAGMA integrity_check").fetchall()]
            assert check == ["ok"], f"integrity_check failed: {check}"
            quick = [row[0] for row in cur.execute("PRAGMA quick_check").fetchall()]
            assert quick == ["ok"], f"quick_check failed: {quick}"
        finally:
            conn.close()

        # Deterministic gzip (level 9, mtime=0); write beside target for atomic os.replace.
        tmp_out = gz_path.with_name(gz_path.name + ".tmp")
        try:
            with open(db_path, "rb") as f_in, open(tmp_out, "wb") as f_raw:
                with gzip.GzipFile(
                    filename="", mode="wb", compresslevel=9, mtime=0, fileobj=f_raw
                ) as f_gz:
                    f_gz.write(f_in.read())
            stats["after_raw_bytes"] = db_path.stat().st_size
            stats["after_gz_bytes"] = tmp_out.stat().st_size
            os.replace(tmp_out, gz_path)
        finally:
            if tmp_out.exists():
                tmp_out.unlink()

    return stats


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    result = upgrade_database(DICT_GZ)
    print("=== v7 Data Quality & Pruning Upgrade Complete ===")
    for key, value in result.items():
        print(f"  {key}: {value}")
