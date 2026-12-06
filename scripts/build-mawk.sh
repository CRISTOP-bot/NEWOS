#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/ports/mawk/mawk}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/mawk-newos"
DIST="$ROOT/ports/distfiles"
CC_BIN="$CROSS/bin/x86_64-linux-musl-gcc"
STRIP_BIN="$CROSS/bin/x86_64-linux-musl-strip"
VER=1.3.4-20250131
URL="https://invisible-mirror.net/archives/mawk/mawk-${VER}.tgz"
if [ ! -x "$CC_BIN" ]; then echo "build-mawk: missing musl cross compiler" >&2; exit 1; fi
mkdir -p "$DIST" "$BUILD" "$(dirname "$OUT")"
[ -f "$DIST/mawk-${VER}.tgz" ] || curl -fsSL -o "$DIST/mawk-${VER}.tgz" "$URL"
rm -rf "$BUILD/mawk-${VER}"
tar -xf "$DIST/mawk-${VER}.tgz" -C "$BUILD"
cd "$BUILD/mawk-${VER}"
CC="$CC_BIN" CFLAGS="-O2 -static -no-pie" LDFLAGS="-static -no-pie" ./configure --host=x86_64-linux-musl > /tmp/newos-mawk-configure.log 2>&1 || { tail -30 /tmp/newos-mawk-configure.log; exit 1; }
make -j"$(nproc)" > /tmp/newos-mawk-make.log 2>&1 || { tail -40 /tmp/newos-mawk-make.log; exit 1; }
"$STRIP_BIN" -s mawk
cp mawk "$OUT"
chmod 0755 "$OUT"
echo "build-mawk: wrote $OUT ($(stat -c %s "$OUT") bytes)"
