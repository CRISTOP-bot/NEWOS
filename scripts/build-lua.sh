#!/usr/bin/env bash
# build-lua.sh: build the NEWOS Lua port (ports/lua) on the host.
#
# Lua is a static x86_64-linux-musl ET_EXEC that runs through NEWOS's
# Linux-compatible SYSCALL entry (same model as busybox/nano/git).
#
# Usage:
#   bash scripts/build-lua.sh [output]

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/ports/lua/lua}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/lua-newos"
DIST="$ROOT/ports/distfiles"
CC_BIN="$CROSS/bin/x86_64-linux-musl-gcc"
AR_BIN="$CROSS/bin/x86_64-linux-musl-ar"
RANLIB_BIN="$CROSS/bin/x86_64-linux-musl-ranlib"
STRIP_BIN="$CROSS/bin/x86_64-linux-musl-strip"

LUA_VER=5.4.7
LUA_URL="https://www.lua.org/ftp/lua-${LUA_VER}.tar.gz"

if [ ! -x "$CC_BIN" ]; then
    echo "build-lua: missing musl cross compiler at $CC_BIN" >&2
    exit 1
fi
export PATH="$CROSS/bin:$PATH"
mkdir -p "$DIST" "$BUILD" "$(dirname "$OUT")"

if [ ! -f "$DIST/lua-${LUA_VER}.tar.gz" ]; then
    echo "build-lua: downloading lua ${LUA_VER}"
    curl -fsSL -o "$DIST/lua-${LUA_VER}.tar.gz" "$LUA_URL"
fi

rm -rf "$BUILD/lua-${LUA_VER}"
tar -xf "$DIST/lua-${LUA_VER}.tar.gz" -C "$BUILD"
cd "$BUILD/lua-${LUA_VER}"

make -j"$(nproc)" posix \
    CC="$CC_BIN" AR="$AR_BIN rcu" RANLIB="$RANLIB_BIN" \
    MYCFLAGS="-static -O2 -pipe -DLUA_USE_POSIX -DLUA_USE_DLOPEN=0" \
    MYLDFLAGS="-static -no-pie" \
    MYLIBS="-lm" \
    > /tmp/newos-lua-make.log 2>&1 \
    || { echo "--- lua make tail ---"; tail -40 /tmp/newos-lua-make.log; exit 1; }

"$STRIP_BIN" -s src/lua
cp src/lua "$OUT"
chmod 0755 "$OUT"
file "$OUT" 2>/dev/null || true
echo "build-lua: wrote $OUT ($(stat -c %s "$OUT") bytes)"
