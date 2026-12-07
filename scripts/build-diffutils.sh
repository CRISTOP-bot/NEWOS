#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/ports/diffutils/diff}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/diffutils-newos"
DIST="$ROOT/ports/distfiles"
CC_BIN="$CROSS/bin/x86_64-linux-musl-gcc"
STRIP_BIN="$CROSS/bin/x86_64-linux-musl-strip"
VER=3.10
URL="https://ftp.gnu.org/gnu/diffutils/diffutils-${VER}.tar.xz"
if [ ! -x "$CC_BIN" ]; then echo "build-diffutils: missing musl cross compiler" >&2; exit 1; fi
mkdir -p "$DIST" "$BUILD" "$(dirname "$OUT")"
[ -f "$DIST/diffutils-${VER}.tar.xz" ] || curl -fsSL -o "$DIST/diffutils-${VER}.tar.xz" "$URL"
rm -rf "$BUILD/diffutils-${VER}"
tar -xf "$DIST/diffutils-${VER}.tar.xz" -C "$BUILD"
cd "$BUILD/diffutils-${VER}"
CC="$CC_BIN" CFLAGS="-O2 -static -no-pie" LDFLAGS="-static -no-pie" \
  ./configure --host=x86_64-linux-musl --disable-nls > /tmp/newos-diffutils-configure.log 2>&1 || { tail -30 /tmp/newos-diffutils-configure.log; exit 1; }
make -j"$(nproc)" > /tmp/newos-diffutils-make.log 2>&1 || { tail -40 /tmp/newos-diffutils-make.log; exit 1; }
"$STRIP_BIN" -s src/diff
cp src/diff "$OUT"
chmod 0755 "$OUT"
echo "build-diffutils: wrote $OUT ($(stat -c %s "$OUT") bytes)"
