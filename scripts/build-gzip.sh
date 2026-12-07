#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/ports/gzip/gzip}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/gzip-newos"
DIST="$ROOT/ports/distfiles"
CC_BIN="$CROSS/bin/x86_64-linux-musl-gcc"
STRIP_BIN="$CROSS/bin/x86_64-linux-musl-strip"
VER=1.13
URL="https://ftp.gnu.org/gnu/gzip/gzip-${VER}.tar.gz"
if [ ! -x "$CC_BIN" ]; then echo "build-gzip: missing musl cross compiler" >&2; exit 1; fi
mkdir -p "$DIST" "$BUILD" "$(dirname "$OUT")"
[ -f "$DIST/gzip-${VER}.tar.gz" ] || curl -fsSL -o "$DIST/gzip-${VER}.tar.gz" "$URL"
rm -rf "$BUILD/gzip-${VER}"
tar -xf "$DIST/gzip-${VER}.tar.gz" -C "$BUILD"
cd "$BUILD/gzip-${VER}"
CC="$CC_BIN" CFLAGS="-O2 -static -no-pie" LDFLAGS="-static -no-pie" \
  ./configure --host=x86_64-linux-musl > /tmp/newos-gzip-configure.log 2>&1 || { tail -30 /tmp/newos-gzip-configure.log; exit 1; }
make -j"$(nproc)" > /tmp/newos-gzip-make.log 2>&1 || { tail -40 /tmp/newos-gzip-make.log; exit 1; }
"$STRIP_BIN" -s gzip
cp gzip "$OUT"
chmod 0755 "$OUT"
echo "build-gzip: wrote $OUT ($(stat -c %s "$OUT") bytes)"
