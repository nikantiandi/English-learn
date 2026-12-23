#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Re-entrant build entry for the bundled offline dictionary.

Stages (each stage validates its input version and is safe to resume):

    v1 -> v2  clean_offline_dict.clean_dictionary
    v2 -> v3  enrich_offline_dict_v3.enrich_dictionary
    v3 -> v4  upgrade_offline_dict_v4.upgrade_database
    v4 -> v5  fix_offline_dict_v5.fix_database
    v5 -> v6  enhance_offline_dict_v6.enhance_database

Running this script on an already up-to-date dictionary is a no-op that only
runs verification. Verification checks schema tables, `meta.version` against
the Dart `OfflineDictionary.defaultVersionTag` constant, schema version,
counts, referential integrity, and `PRAGMA quick_check`.
"""

from __future__ import annotations

import gzip
import re
import sqlite3
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import clean_offline_dict
import enhance_offline_dict_v6
import enrich_offline_dict_v3
import fix_offline_dict_v5
import upgrade_offline_dict_v4

DICT_GZ = (
    Path(__file__).resolve().parent.parent
    / "assets"
    / "dictionary"
    / "offline_dict.sqlite.gz"
)
DART_SERVICE = (
    Path(__file__).resolve().parent.parent
    / "lib"
    / "services"
    / "offline_dictionary_service.dart"
)

TARGET_VERSION = enhance_offline_dict_v6.TARGET_VERSION
SCHEMA_VERSION = enhance_offline_dict_v6.SCHEMA_VERSION

REQUIRED_TABLES = ("entries", "lemmas", "examples", "meta")

STAGES = (
    ("v2", {None, "", "v1", "1"}, lambda path: clean_offline_dict.clean_dictionary(path)),
    ("v3", {"v2"}, lambda path: enrich_offline_dict_v3.enrich_dictionary(path)),
    ("v4", {"v3"}, lambda path: upgrade_offline_dict_v4.upgrade_database(path)),
    ("v5", {"v4"}, lambda path: fix_offline_dict_v5.fix_database(path)),
    ("v6", {"v5"}, lambda path: enhance_offline_dict_v6.enhance_database(path)),
)


def read_version(gz_path: Path) -> str | None:
    """Return `meta.version` from the gzipped dictionary, or None if absent."""
    with tempfile.TemporaryDirectory(prefix="dict_version_") as tmpdir:
        db_path = Path(tmpdir) / "meta.sqlite"
        with gzip.open(gz_path, "rb") as fin, open(db_path, "wb") as fout:
            fout.write(fin.read())
        conn = sqlite3.connect(str(db_path))
        try:
            try:
                row = conn.execute(
                    "SELECT value FROM meta WHERE key = 'version'"
                ).fetchone()
            except sqlite3.OperationalError:
                return None
            return row[0] if row else None
        finally:
            conn.close()


def read_dart_version_tag() -> str:
    """Read `OfflineDictionary.defaultVersionTag` from the Dart service."""
    source = DART_SERVICE.read_text(encoding="utf-8")
    match = re.search(r"defaultVersionTag\s*=\s*'([^']+)'", source)
    if not match:
        raise AssertionError(
            f"defaultVersionTag not found in {DART_SERVICE}"
        )
    return match.group(1)


def verify_dictionary(gz_path: Path, expected_version: str) -> dict[str, int]:
    """Validate structure, version consistency and referential integrity."""
    dart_version = read_dart_version_tag()
    if expected_version != dart_version:
        raise AssertionError(
            f"meta.version ({expected_version!r}) does not match Dart "
            f"defaultVersionTag ({dart_version!r}); update "
            "offline_dictionary_service.dart before shipping the dictionary"
        )

    with tempfile.TemporaryDirectory(prefix="dict_verify_") as tmpdir:
        db_path = Path(tmpdir) / "verify.sqlite"
        with gzip.open(gz_path, "rb") as fin, open(db_path, "wb") as fout:
            fout.write(fin.read())
        conn = sqlite3.connect(str(db_path))
        try:
            tables = {
                row[0]
                for row in conn.execute(
                    "SELECT name FROM sqlite_master WHERE type = 'table'"
                )
            }
            missing_tables = [name for name in REQUIRED_TABLES if name not in tables]
            if missing_tables:
                raise AssertionError(f"missing required tables: {missing_tables}")

            meta = {
                row[0]: row[1]
                for row in conn.execute("SELECT key, value FROM meta")
            }
            if meta.get("version") != expected_version:
                raise AssertionError(
                    f"meta.version mismatch: {meta.get('version')!r} != {expected_version!r}"
                )
            if meta.get("schema_version") != SCHEMA_VERSION:
                raise AssertionError(
                    f"meta.schema_version mismatch: {meta.get('schema_version')!r} "
                    f"!= {SCHEMA_VERSION!r}"
                )

            quick_check = [row[0] for row in conn.execute("PRAGMA quick_check")]
            if quick_check != ["ok"]:
                raise AssertionError(f"quick_check failed: {quick_check}")

            counts = {
                "entry_count": conn.execute("SELECT COUNT(*) FROM entries").fetchone()[0],
                "lemma_count": conn.execute("SELECT COUNT(*) FROM lemmas").fetchone()[0],
                "example_count": conn.execute("SELECT COUNT(*) FROM examples").fetchone()[0],
            }
            for key, actual in counts.items():
                if str(actual) != meta.get(key):
                    raise AssertionError(
                        f"meta.{key} mismatch: {meta.get(key)!r} != {actual}"
                    )

            dangling_lemmas = conn.execute(
                "SELECT COUNT(*) FROM lemmas l LEFT JOIN entries e ON e.key = l.lemma "
                "WHERE e.key IS NULL"
            ).fetchone()[0]
            self_lemmas = conn.execute(
                "SELECT COUNT(*) FROM lemmas WHERE inflected = lemma"
            ).fetchone()[0]
            orphan_examples = conn.execute(
                "SELECT COUNT(*) FROM examples x LEFT JOIN entries e ON e.key = x.entry_key "
                "WHERE e.key IS NULL"
            ).fetchone()[0]
            non_lower_keys = conn.execute(
                "SELECT COUNT(*) FROM entries WHERE key != lower(key)"
            ).fetchone()[0]
            for label, value in (
                ("dangling_lemmas", dangling_lemmas),
                ("self_lemmas", self_lemmas),
                ("orphan_examples", orphan_examples),
                ("non_lower_keys", non_lower_keys),
            ):
                if value:
                    raise AssertionError(f"{label} = {value}, expected 0")
        finally:
            conn.close()

    return counts


VERSION_ORDER = ("v1", "v2", "v3", "v4", "v5", "v6")


def _normalize_version(version: str | None) -> str:
    if version in (None, "", "1", "v1"):
        return "v1"
    return version


def build(gz_path: Path) -> int:
    if not gz_path.exists():
        raise FileNotFoundError(f"Dictionary not found: {gz_path}")
    raw_version = read_version(gz_path)
    version = _normalize_version(raw_version)
    if version not in VERSION_ORDER:
        raise RuntimeError(f"Unsupported dictionary version: {raw_version!r}")
    print(f"Current dictionary version: {raw_version or '(none)'} (normalized {version})")
    current_index = VERSION_ORDER.index(version)
    for target, allowed_inputs, run in STAGES:
        target_index = VERSION_ORDER.index(target)
        if target_index <= current_index:
            print(f"Stage -> {target}: already applied, skipping")
            continue
        if version not in allowed_inputs:
            raise RuntimeError(
                f"Cannot apply stage -> {target}: expected input version in "
                f"{sorted(str(item) for item in allowed_inputs)}, got {version!r}"
            )
        print(f"Applying stage -> {target} ...")
        run(gz_path)
        new_version = read_version(gz_path)
        if new_version != target:
            raise AssertionError(
                f"stage -> {target} finished but meta.version is {new_version!r}"
            )
        version = new_version
        current_index = target_index

    if version != TARGET_VERSION:
        raise AssertionError(
            f"unexpected final version {version!r}, expected {TARGET_VERSION!r}"
        )
    counts = verify_dictionary(gz_path, version)
    print(
        f"Verified {gz_path.name}: version={version}, "
        f"schema={SCHEMA_VERSION}, entries={counts['entry_count']}, "
        f"lemmas={counts['lemma_count']}, examples={counts['example_count']}"
    )
    return 0


def main() -> int:
    gz_path = Path(sys.argv[1]) if len(sys.argv) > 1 else DICT_GZ
    return build(gz_path)


if __name__ == "__main__":
    raise SystemExit(main())
