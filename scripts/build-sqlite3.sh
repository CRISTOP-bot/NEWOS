#!/usr/bin/env bash
# build-sqlite3.sh: build the NEWOS SQLite3 shell port.
# Static x86_64-linux-musl ET_EXEC via the Linux SYSCALL entry.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/ports/sqlite3/sqlite3}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/sqlite3-newos"
DIST="$ROOT/ports/distfiles"
CC_BIN="$CROSS/bin/x86_64-linux-musl-gcc"
STRIP_BIN="$CROSS/bin/x86_64-linux-musl-strip"

VER=3490200
URL="https://www.sqlite.org/2025/sqlite-amalgamation-${VER}.zip"
YEAR=2025

if [ ! -x "$CC_BIN" ]; then
    echo "build-sqlite3: missing musl cross compiler at $CC_BIN" >&2
    exit 1
fi
export PATH="$CROSS/bin:$PATH"
mkdir -p "$DIST" "$BUILD" "$(dirname "$OUT")"

if [ ! -f "$DIST/sqlite-amalgamation-${VER}.zip" ]; then
    echo "build-sqlite3: downloading sqlite amalgamation ${VER}"
    curl -fsSL -o "$DIST/sqlite-amalgamation-${VER}.zip" "$URL"
fi

rm -rf "$BUILD/sqlite-amalgamation-${VER}"
unzip -q -o "$DIST/sqlite-amalgamation-${VER}.zip" -d "$BUILD"
cd "$BUILD/sqlite-amalgamation-${VER}"

"$CC_BIN" -static -no-pie -O2 -pipe \
    -DSQLITE_THREADSAFE=0 -DSQLITE_OMIT_LOAD_EXTENSION \
    -DHAVE_READLINE=0 -DHAVE_EDITLINE=0 \
    -o "$BUILD/sqlite3" shell.c sqlite3.c -lm -lpthread \
    > /tmp/newos-sqlite3-make.log 2>&1 \
    || { echo "--- sqlite3 build tail ---"; tail -40 /tmp/newos-sqlite3-make.log; exit 1; }

"$STRIP_BIN" -s "$BUILD/sqlite3"
cp "$BUILD/sqlite3" "$OUT"
chmod 0755 "$OUT"
file "$OUT" 2>/dev/null || true
echo "build-sqlite3: wrote $OUT ($(stat -c %s "$OUT") bytes)"
