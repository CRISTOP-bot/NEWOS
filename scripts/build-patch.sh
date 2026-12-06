#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/ports/patch/patch}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/patch-newos"
DIST="$ROOT/ports/distfiles"
CC_BIN="$CROSS/bin/x86_64-linux-musl-gcc"
STRIP_BIN="$CROSS/bin/x86_64-linux-musl-strip"
VER=2.7.6
URL="https://ftp.gnu.org/gnu/patch/patch-${VER}.tar.xz"

if [ ! -x "$CC_BIN" ]; then echo "build-patch: missing musl cross compiler" >&2; exit 1; fi
export PATH="$CROSS/bin:$PATH"
mkdir -p "$DIST" "$BUILD" "$(dirname "$OUT")"
if [ ! -f "$DIST/patch-${VER}.tar.xz" ]; then
    curl -fsSL -o "$DIST/patch-${VER}.tar.xz" "$URL"
fi
rm -rf "$BUILD/patch-${VER}"
tar -xf "$DIST/patch-${VER}.tar.xz" -C "$BUILD"
cd "$BUILD/patch-${VER}"

CC="$CC_BIN" ./configure --host=x86_64-linux-musl ac_cv_func_setmode_dos=no \
    > /tmp/newos-patch-configure.log 2>&1 || { echo "--- patch configure tail ---"; tail -30 /tmp/newos-patch-configure.log; exit 1; }
make -j"$(nproc)" CC="$CC_BIN" CFLAGS="-O2 -pipe" LDFLAGS="-static -no-pie" \
    > /tmp/newos-patch-make.log 2>&1 || { echo "--- patch make tail ---"; tail -40 /tmp/newos-patch-make.log; exit 1; }
"$STRIP_BIN" -s src/patch
cp src/patch "$OUT"
chmod 0755 "$OUT"
echo "build-patch: wrote $OUT ($(stat -c %s "$OUT") bytes)"
