#!/usr/bin/env bash
# build-ncurses.sh: build static ncursesw for NEWOS ports (musl x86_64).
# Used by nano and available as a dependency for other ports.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/ncurses-newos"
DIST="$ROOT/ports/distfiles"
PREFIX="${1:-$BUILD/prefix}"
CC="$CROSS/bin/x86_64-linux-musl-gcc"
NCURSES_VER=6.5
NCURSES_URL="https://invisible-mirror.net/archives/ncurses/ncurses-${NCURSES_VER}.tar.gz"

if [ ! -x "$CC" ]; then
    echo "build-ncurses: missing musl cross compiler at $CC" >&2
    exit 1
fi
export PATH="$CROSS/bin:$PATH"
mkdir -p "$DIST" "$BUILD"
if [ ! -f "$DIST/ncurses-${NCURSES_VER}.tar.gz" ]; then
    echo "build-ncurses: downloading ncurses ${NCURSES_VER}"
    curl -fsSL -o "$DIST/ncurses-${NCURSES_VER}.tar.gz" "$NCURSES_URL"
fi

rm -rf "$BUILD/ncurses-${NCURSES_VER}" "$PREFIX"
tar -xf "$DIST/ncurses-${NCURSES_VER}.tar.gz" -C "$BUILD"
cd "$BUILD/ncurses-${NCURSES_VER}"
PATH="$CROSS/bin:$PATH" CC="$CC" \
./configure \
    --host=x86_64-linux-musl \
    --with-build-cc=gcc \
    --without-shared --without-debug --without-ada \
    --without-manpages --without-tests \
    --enable-widec --enable-sigwinch \
    --with-fallbacks=linux,xterm,xterm-256color,vt220 \
    --prefix="$PREFIX" \
    > /tmp/newos-ncurses-configure.log 2>&1 \
    || { echo "--- ncurses configure tail ---"; tail -20 /tmp/newos-ncurses-configure.log; exit 1; }
make -j"$(nproc)" > /tmp/newos-ncurses-make.log 2>&1 \
    || { echo "--- ncurses make tail ---"; tail -30 /tmp/newos-ncurses-make.log; exit 1; }
make install > /tmp/newos-ncurses-install.log 2>&1
echo "build-ncurses: installed to $PREFIX"
ls -la "$PREFIX/lib/" | head -10
