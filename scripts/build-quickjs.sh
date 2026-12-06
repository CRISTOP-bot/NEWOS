#!/usr/bin/env bash
# build-quickjs.sh: build the NEWOS QuickJS (qjs) port.
# Static x86_64-linux-musl ET_EXEC via the Linux SYSCALL entry.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/ports/quickjs/qjs}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/quickjs-newos"
DIST="$ROOT/ports/distfiles"
CC_BIN="$CROSS/bin/x86_64-linux-musl-gcc"
AR_BIN="$CROSS/bin/x86_64-linux-musl-ar"
STRIP_BIN="$CROSS/bin/x86_64-linux-musl-strip"

VER=2024-01-13
URL="https://bellard.org/quickjs/quickjs-${VER}.tar.xz"

if [ ! -x "$CC_BIN" ]; then
    echo "build-quickjs: missing musl cross compiler at $CC_BIN" >&2
    exit 1
fi
export PATH="$CROSS/bin:$PATH"
mkdir -p "$DIST" "$BUILD" "$(dirname "$OUT")"

if [ ! -f "$DIST/quickjs-${VER}.tar.xz" ]; then
    echo "build-quickjs: downloading quickjs ${VER}"
    curl -fsSL -o "$DIST/quickjs-${VER}.tar.xz" "$URL"
fi

rm -rf "$BUILD/quickjs-${VER}"
tar -xf "$DIST/quickjs-${VER}.tar.xz" -C "$BUILD"
cd "$BUILD/quickjs-${VER}"

# QuickJS builds a host codegen tool (qjsc) then the target binary.
# We use host gcc for HOST_CC and musl cross for target.
make -j"$(nproc)" \
    HOST_CC=gcc \
    CC="$CC_BIN" \
    AR="$AR_BIN" \
    CONFIG_LTO= \
    CONFIG_MIMALLOC= \
    CONFIG_BIGNUM=y \
    LDFLAGS="-static -no-pie" \
    qjs \
    > /tmp/newos-quickjs-make.log 2>&1 \
    || { echo "--- quickjs make tail ---"; tail -50 /tmp/newos-quickjs-make.log; exit 1; }

"$STRIP_BIN" -s qjs
cp qjs "$OUT"
chmod 0755 "$OUT"
file "$OUT" 2>/dev/null || true
echo "build-quickjs: wrote $OUT ($(stat -c %s "$OUT") bytes)"
