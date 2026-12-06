#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/ports/xz/xz}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/xz-newos"
DIST="$ROOT/ports/distfiles"
CC_BIN="$CROSS/bin/x86_64-linux-musl-gcc"
STRIP_BIN="$CROSS/bin/x86_64-linux-musl-strip"
VER=5.4.6
URL="https://github.com/tukaani-project/xz/releases/download/v${VER}/xz-${VER}.tar.gz"
if [ ! -x "$CC_BIN" ]; then echo "build-xz: missing musl cross compiler" >&2; exit 1; fi
mkdir -p "$DIST" "$BUILD" "$(dirname "$OUT")"
[ -f "$DIST/xz-${VER}.tar.gz" ] || curl -fsSL -L -o "$DIST/xz-${VER}.tar.gz" "$URL"
rm -rf "$BUILD/xz-${VER}"
tar -xf "$DIST/xz-${VER}.tar.gz" -C "$BUILD"
cd "$BUILD/xz-${VER}"
CC="$CC_BIN" CFLAGS="-O2 -static -no-pie" LDFLAGS="-static -no-pie" \
  ./configure --host=x86_64-linux-musl --disable-shared --enable-static \
    --disable-nls --disable-doc --disable-scripts --disable-lzmadec --disable-lzmainfo \
  > /tmp/newos-xz-configure.log 2>&1 || { tail -30 /tmp/newos-xz-configure.log; exit 1; }
make -j"$(nproc)" > /tmp/newos-xz-make.log 2>&1 || { tail -40 /tmp/newos-xz-make.log; exit 1; }
"$STRIP_BIN" -s src/xz/xz
cp src/xz/xz "$OUT"
chmod 0755 "$OUT"
echo "build-xz: wrote $OUT ($(stat -c %s "$OUT") bytes)"
