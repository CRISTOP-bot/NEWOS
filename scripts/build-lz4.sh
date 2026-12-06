#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/ports/lz4/lz4}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/lz4-newos"
DIST="$ROOT/ports/distfiles"
CC_BIN="$CROSS/bin/x86_64-linux-musl-gcc"
STRIP_BIN="$CROSS/bin/x86_64-linux-musl-strip"
VER=1.10.0
URL="https://github.com/lz4/lz4/releases/download/v${VER}/lz4-${VER}.tar.gz"
if [ ! -x "$CC_BIN" ]; then echo "build-lz4: missing musl cross compiler" >&2; exit 1; fi
mkdir -p "$DIST" "$BUILD" "$(dirname "$OUT")"
[ -f "$DIST/lz4-${VER}.tar.gz" ] || curl -fsSL -L -o "$DIST/lz4-${VER}.tar.gz" "$URL"
rm -rf "$BUILD/lz4-${VER}"
tar -xf "$DIST/lz4-${VER}.tar.gz" -C "$BUILD"
cd "$BUILD/lz4-${VER}"
make -j"$(nproc)" CC="$CC_BIN" CFLAGS="-O2 -static -no-pie" LDFLAGS="-static -no-pie" BUILD_SHARED=no > /tmp/newos-lz4-make.log 2>&1 || { tail -40 /tmp/newos-lz4-make.log; exit 1; }
"$STRIP_BIN" -s programs/lz4
cp programs/lz4 "$OUT"
chmod 0755 "$OUT"
echo "build-lz4: wrote $OUT ($(stat -c %s "$OUT") bytes)"
