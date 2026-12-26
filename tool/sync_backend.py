"""Synchronize and verify parity between `app/backend` (source of truth) and `D:\\BiliSub`.

Usage:
    python tool/sync_backend.py --check
    python tool/sync_backend.py --to-bilisub
    python tool/sync_backend.py --from-bilisub
"""

from __future__ import annotations

import argparse
import hashlib
import shutil
import sys
from pathlib import Path

APP_BACKEND_DIR = Path(__file__).resolve().parent.parent / "backend"
DEFAULT_BILISUB_DIR = Path(r"D:\BiliSub")

SYNC_PATTERNS = (
    "main.py",
    "requirements.txt",
    "config.example.json",
    ".gitignore",
    "core/*.py",
    "tests/*.py",
    "tools/*.py",
)

IGNORED_NAMES = {"__pycache__", ".venv", ".git", "models", "output", "config.json"}


def _collect_files(root: Path) -> dict[str, Path]:
    files: dict[str, Path] = {}
    for pattern in SYNC_PATTERNS:
        for path in sorted(root.glob(pattern)):
            if not path.is_file():
                continue
            if any(part in IGNORED_NAMES for part in path.relative_to(root).parts):
                continue
            rel = path.relative_to(root).as_posix()
            files[rel] = path
    return files


def _sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def check_parity(src_dir: Path, dst_dir: Path) -> tuple[list[str], list[str], list[str]]:
    src_files = _collect_files(src_dir)
    dst_files = _collect_files(dst_dir)
    missing_in_dst = sorted(set(src_files) - set(dst_files))
    extra_in_dst = sorted(set(dst_files) - set(src_files))
    differing = sorted(
        rel
        for rel in set(src_files) & set(dst_files)
        if _sha256(src_files[rel]) != _sha256(dst_files[rel])
    )
    return missing_in_dst, extra_in_dst, differing


def sync_direction(src_dir: Path, dst_dir: Path) -> int:
    src_files = _collect_files(src_dir)
    copied = 0
    for rel, src_path in src_files.items():
        dst_path = dst_dir / rel
        if dst_path.is_file() and _sha256(src_path) == _sha256(dst_path):
            continue
        dst_path.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src_path, dst_path)
        print(f"synced {rel}")
        copied += 1
    return copied


def main() -> int:
    parser = argparse.ArgumentParser(description="Sync app/backend with D:\\BiliSub")
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--check", action="store_true", help="Exit non-zero if any tracked file drifts")
    group.add_argument("--to-bilisub", action="store_true", help="Copy app/backend -> D:\\BiliSub")
    group.add_argument("--from-bilisub", action="store_true", help="Copy D:\\BiliSub -> app/backend")
    parser.add_argument("--bilisub-dir", type=Path, default=DEFAULT_BILISUB_DIR)
    args = parser.parse_args()

    if not APP_BACKEND_DIR.is_dir():
        print(f"Missing app backend directory: {APP_BACKEND_DIR}", file=sys.stderr)
        return 2
    if not args.bilisub_dir.is_dir():
        print(f"Missing BiliSub directory: {args.bilisub_dir}", file=sys.stderr)
        return 2

    if args.check:
        missing, extra, diff = check_parity(APP_BACKEND_DIR, args.bilisub_dir)
        if not missing and not extra and not diff:
            print(f"OK: app/backend and {args.bilisub_dir} are in sync.")
            return 0
        for rel in missing:
            print(f"MISSING in {args.bilisub_dir}: {rel}")
        for rel in extra:
            print(f"EXTRA in {args.bilisub_dir}: {rel}")
        for rel in diff:
            print(f"DRIFT: {rel}")
        return 1

    if args.to_bilisub:
        count = sync_direction(APP_BACKEND_DIR, args.bilisub_dir)
        print(f"Done: synced {count} file(s) from app/backend -> {args.bilisub_dir}")
        return 0

    count = sync_direction(args.bilisub_dir, APP_BACKEND_DIR)
    print(f"Done: synced {count} file(s) from {args.bilisub_dir} -> app/backend")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
