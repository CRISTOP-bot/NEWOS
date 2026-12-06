#!/usr/bin/env bash
# build-nasm.sh: build the NEWOS NASM port.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/ports/nasm/nasm}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/nasm-newos"
DIST="$ROOT/ports/distfiles"
CC_BIN="$CROSS/bin/x86_64-linux-musl-gcc"
STRIP_BIN="$CROSS/bin/x86_64-linux-musl-strip"

VER=2.16.03
URL="https://www.nasm.us/pub/nasm/releasebuilds/${VER}/nasm-${VER}.tar.xz"

if [ ! -x "$CC_BIN" ]; then echo "build-nasm: missing musl cross compiler" >&2; exit 1; fi
export PATH="$CROSS/bin:$PATH"
mkdir -p "$DIST" "$BUILD" "$(dirname "$OUT")"

if [ ! -f "$DIST/nasm-${VER}.tar.xz" ]; then
    curl -fsSL -o "$DIST/nasm-${VER}.tar.xz" "$URL"
fi
rm -rf "$BUILD/nasm-${VER}"
tar -xf "$DIST/nasm-${VER}.tar.xz" -C "$BUILD"
cd "$BUILD/nasm-${VER}"

CC="$CC_BIN" ./configure --host=x86_64-linux-musl \
    > /tmp/newos-nasm-configure.log 2>&1 || { echo "--- nasm configure tail ---"; tail -30 /tmp/newos-nasm-configure.log; exit 1; }
make -j"$(nproc)" CC="$CC_BIN" CFLAGS="-O2 -pipe" LDFLAGS="-static -no-pie" nasm \
    > /tmp/newos-nasm-make.log 2>&1 || { echo "--- nasm make tail ---"; tail -40 /tmp/newos-nasm-make.log; exit 1; }

"$STRIP_BIN" -s nasm
cp nasm "$OUT"
chmod 0755 "$OUT"
echo "build-nasm: wrote $OUT ($(stat -c %s "$OUT") bytes)"
