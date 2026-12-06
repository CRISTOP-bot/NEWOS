#!/usr/bin/env bash
# build-dos2unix.sh: build the NEWOS dos2unix port.
# Static x86_64-linux-musl ET_EXEC via the Linux SYSCALL entry.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/ports/dos2unix/dos2unix}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/dos2unix-newos"
DIST="$ROOT/ports/distfiles"
CC_BIN="$CROSS/bin/x86_64-linux-musl-gcc"
STRIP_BIN="$CROSS/bin/x86_64-linux-musl-strip"

VER=7.5.2
URL="https://downloads.sourceforge.net/project/dos2unix/dos2unix/${VER}/dos2unix-${VER}.tar.gz"

if [ ! -x "$CC_BIN" ]; then
    echo "build-dos2unix: missing musl cross compiler at $CC_BIN" >&2
    exit 1
fi
export PATH="$CROSS/bin:$PATH"
mkdir -p "$DIST" "$BUILD" "$(dirname "$OUT")"

if [ ! -f "$DIST/dos2unix-${VER}.tar.gz" ]; then
    echo "build-dos2unix: downloading dos2unix ${VER}"
    curl -fsSL -o "$DIST/dos2unix-${VER}.tar.gz" "$URL"
fi

rm -rf "$BUILD/dos2unix-${VER}"
tar -xf "$DIST/dos2unix-${VER}.tar.gz" -C "$BUILD"
cd "$BUILD/dos2unix-${VER}"

make -j"$(nproc)" CC="$CC_BIN" ENABLE_NLS= \
    CFLAGS="-O2 -pipe -Wall -DVER_REVISION=\\\"${VER}\\\" -DVER_DATE=\\\"2024-01-01\\\"" \
    LDFLAGS="-static -no-pie" \
    dos2unix \
    > /tmp/newos-dos2unix-make.log 2>&1 \
    || { echo "--- dos2unix make tail ---"; tail -40 /tmp/newos-dos2unix-make.log; exit 1; }

"$STRIP_BIN" -s dos2unix
cp dos2unix "$OUT"
chmod 0755 "$OUT"
file "$OUT" 2>/dev/null || true
echo "build-dos2unix: wrote $OUT ($(stat -c %s "$OUT") bytes)"
