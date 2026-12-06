#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/ports/zstd/zstd}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/zstd-newos"
DIST="$ROOT/ports/distfiles"
CC_BIN="$CROSS/bin/x86_64-linux-musl-gcc"
STRIP_BIN="$CROSS/bin/x86_64-linux-musl-strip"
VER=1.5.7
URL="https://github.com/facebook/zstd/releases/download/v${VER}/zstd-${VER}.tar.gz"
if [ ! -x "$CC_BIN" ]; then echo "build-zstd: missing musl cross compiler" >&2; exit 1; fi
mkdir -p "$DIST" "$BUILD" "$(dirname "$OUT")"
[ -f "$DIST/zstd-${VER}.tar.gz" ] || curl -fsSL -L -o "$DIST/zstd-${VER}.tar.gz" "$URL"
rm -rf "$BUILD/zstd-${VER}"
tar -xf "$DIST/zstd-${VER}.tar.gz" -C "$BUILD"
cd "$BUILD/zstd-${VER}"
make -j"$(nproc)" CC="$CC_BIN" CFLAGS="-O2 -static -no-pie" LDFLAGS="-static -no-pie" HAVE_ZLIB=0 HAVE_LZMA=0 HAVE_LZ4=0 BACKTRACE=0 -C programs zstd-release > /tmp/newos-zstd-make.log 2>&1 || { tail -40 /tmp/newos-zstd-make.log; exit 1; }
"$STRIP_BIN" -s programs/zstd
cp programs/zstd "$OUT"
chmod 0755 "$OUT"
echo "build-zstd: wrote $OUT ($(stat -c %s "$OUT") bytes)"
