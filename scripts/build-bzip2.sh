#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/ports/bzip2/bzip2}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/bzip2-newos"
DIST="$ROOT/ports/distfiles"
CC_BIN="$CROSS/bin/x86_64-linux-musl-gcc"
STRIP_BIN="$CROSS/bin/x86_64-linux-musl-strip"
VER=1.0.8
URL="https://sourceware.org/pub/bzip2/bzip2-${VER}.tar.gz"
[ -x "$CC_BIN" ] || { echo "missing musl cross" >&2; exit 1; }
mkdir -p "$DIST" "$BUILD" "$(dirname "$OUT")"
[ -f "$DIST/bzip2-${VER}.tar.gz" ] || curl -fsSL -o "$DIST/bzip2-${VER}.tar.gz" "$URL"
rm -rf "$BUILD/bzip2-${VER}"
tar -xf "$DIST/bzip2-${VER}.tar.gz" -C "$BUILD"
cd "$BUILD/bzip2-${VER}"
make -j"$(nproc)" CC="$CC_BIN" CFLAGS="-Wall -Winline -O2 -pipe -D_FILE_OFFSET_BITS=64" LDFLAGS="-static -no-pie" bzip2 \
  > /tmp/newos-bzip2-make.log 2>&1 || { tail -40 /tmp/newos-bzip2-make.log; exit 1; }
"$STRIP_BIN" -s bzip2
cp bzip2 "$OUT"
chmod 0755 "$OUT"
echo "build-bzip2: wrote $OUT ($(stat -c %s "$OUT") bytes)"
