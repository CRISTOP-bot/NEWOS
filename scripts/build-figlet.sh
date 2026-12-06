#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/ports/figlet/figlet}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/figlet-newos"
DIST="$ROOT/ports/distfiles"
CC_BIN="$CROSS/bin/x86_64-linux-musl-gcc"
STRIP_BIN="$CROSS/bin/x86_64-linux-musl-strip"
VER=2.2.5
URL="https://github.com/cmatsuoka/figlet/archive/refs/tags/${VER}.tar.gz"

if [ ! -x "$CC_BIN" ]; then echo "build-figlet: missing musl cross compiler" >&2; exit 1; fi
mkdir -p "$DIST" "$BUILD" "$(dirname "$OUT")"
if [ ! -f "$DIST/figlet-${VER}.tar.gz" ]; then
    curl -fsSL -o "$DIST/figlet-${VER}.tar.gz" "$URL"
fi
rm -rf "$BUILD/figlet-${VER}"
tar -xf "$DIST/figlet-${VER}.tar.gz" -C "$BUILD"
cd "$BUILD/figlet-${VER}"

# musl portability: __BEGIN_DECLS/__END_DECLS not always available.
sed -i 's/__BEGIN_DECLS/#ifdef __cplusplus\nextern "C" {\n#endif/' utf8.h
sed -i 's/__END_DECLS/#ifdef __cplusplus\n}\n#endif/' utf8.h

make -j"$(nproc)" CC="$CC_BIN" LD="$CC_BIN" \
    CFLAGS="-O2 -pipe -Wall -std=gnu89 -Wno-implicit-function-declaration -Wno-unused-value" LDFLAGS="-static -no-pie" \
    DEFAULTFONTDIR=/usr/share/figlet \
    figlet \
    > /tmp/newos-figlet-make.log 2>&1 || { echo "--- figlet make tail ---"; tail -40 /tmp/newos-figlet-make.log; exit 1; }
"$STRIP_BIN" -s figlet
cp figlet "$OUT"
chmod 0755 "$OUT"
echo "build-figlet: wrote $OUT ($(stat -c %s "$OUT") bytes)"
