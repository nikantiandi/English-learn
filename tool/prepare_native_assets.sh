#!/usr/bin/env bash
# Restores the prebuilt Windows native libraries used by `flutter build`.
#
# Why this exists: on this machine GitHub release downloads time out through the
# configured proxy. Both packages cache their prebuilt DLLs under .dart_tool;
# after `flutter clean`, the download hooks must either reach GitHub or find
# these files already in their cache paths. This script downloads through the
# ghproxy.net mirror and verifies the SHA-256 hashes published by the packages.
#
# Pinned versions: fsrs_dart 0.2.0, sqlite3 3.9.1. Bumping either package
# requires updating the cache paths and hashes below.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

FSRS_HASH="c56aae2ed11921b49e596a3abd1fb0547b13fd2e"
FSRS_SHA="f90df933df19bdec53cda54fb1549bf2747b1fad62ac55115546b101f4ed6dd2"
FSRS_URL="https://github.com/iv-re/fsrs-dart/releases/download/fsrs_${FSRS_HASH}/windows_x64_fsrs_dart.dll"
FSRS_DEST="$ROOT/.dart_tool/hooks_runner/shared/fsrs_dart/build/prebuilt_cache/${FSRS_HASH}/windows_x64/fsrs_dart.dll"

SQLITE_SHA="643956b011d5c705c6eae79d93085f5b206e4bfecf5d57a05aea3e2242612028"
SQLITE_URL="https://github.com/simolus3/sqlite3.dart/releases/download/sqlite3-3.9.1/sqlite3.x64.windows.dll"
SQLITE_DEST="$ROOT/.dart_tool/hooks_runner/shared/sqlite3/build/download-643956b0/sqlite3.dll"

fetch() {
  local url="$1"
  local dest="$2"
  local expected="$3"

  if [ -f "$dest" ] && [ "$(sha256sum "$dest" | awk '{print $1}')" = "$expected" ]; then
    echo "cached: $dest"
    return
  fi

  mkdir -p "$(dirname "$dest")"
  local tmp="${dest}.download"
  rm -f "$tmp"

  for base in "https://ghproxy.net/" ""; do
    echo "downloading: ${base}${url}"
    if curl -fsSL --connect-timeout 15 --max-time 180 -o "$tmp" "${base}${url}"; then
      local actual
      actual="$(sha256sum "$tmp" | awk '{print $1}')"
      if [ "$actual" = "$expected" ]; then
        mv "$tmp" "$dest"
        echo "saved: $dest"
        return
      fi
      echo "hash mismatch: expected $expected, got $actual" >&2
    fi
    rm -f "$tmp"
  done

  echo "failed to prepare: $dest" >&2
  exit 1
}

fetch "$FSRS_URL" "$FSRS_DEST" "$FSRS_SHA"
fetch "$SQLITE_URL" "$SQLITE_DEST" "$SQLITE_SHA"
echo "native assets ready"