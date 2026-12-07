#!/usr/bin/env bash
# build-zlib.sh: build static zlib for NEWOS ports (musl x86_64).

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/zlib-newos"
DIST="$ROOT/ports/distfiles"
PREFIX="$BUILD/prefix"
CC="$CROSS/bin/x86_64-linux-musl-gcc"
AR="$CROSS/bin/x86_64-linux-musl-ar"
RANLIB="$CROSS/bin/x86_64-linux-musl-ranlib"
VER=1.3.1
URL="https://zlib.net/fossils/zlib-${VER}.tar.gz"

if [ ! -x "$CC" ]; then
    echo "build-zlib: missing musl cross compiler at $CC" >&2
    exit 1
fi
export PATH="$CROSS/bin:$PATH"
mkdir -p "$DIST" "$BUILD"
if [ ! -f "$DIST/zlib-${VER}.tar.gz" ]; then
    echo "build-zlib: downloading zlib ${VER}"
    curl -fsSL -o "$DIST/zlib-${VER}.tar.gz" "$URL"
fi

rm -rf "$BUILD/zlib-${VER}" "$PREFIX"
tar -xf "$DIST/zlib-${VER}.tar.gz" -C "$BUILD"
cd "$BUILD/zlib-${VER}"
CC="$CC" AR="$AR" RANLIB="$RANLIB" CFLAGS="-O2 -pipe -fPIC" \
    ./configure --static --prefix="$PREFIX" \
    > /tmp/newos-zlib-configure.log 2>&1 \
    || { echo "--- zlib configure tail ---"; tail -20 /tmp/newos-zlib-configure.log; exit 1; }
make -j"$(nproc)" > /tmp/newos-zlib-make.log 2>&1 \
    || { echo "--- zlib make tail ---"; tail -30 /tmp/newos-zlib-make.log; exit 1; }
make install > /tmp/newos-zlib-install.log 2>&1
echo "build-zlib: installed to $PREFIX"
ls -la "$PREFIX/lib/" "$PREFIX/include/" | head -20
