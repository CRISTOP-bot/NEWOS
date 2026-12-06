#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/ports/sed/sed}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/sed-newos"
DIST="$ROOT/ports/distfiles"
CC_BIN="$CROSS/bin/x86_64-linux-musl-gcc"
STRIP_BIN="$CROSS/bin/x86_64-linux-musl-strip"
VER=4.9
URL="https://ftp.gnu.org/gnu/sed/sed-${VER}.tar.xz"
[ -x "$CC_BIN" ] || { echo "missing musl cross" >&2; exit 1; }
mkdir -p "$DIST" "$BUILD" "$(dirname "$OUT")"
[ -f "$DIST/sed-${VER}.tar.xz" ] || curl -fsSL -o "$DIST/sed-${VER}.tar.xz" "$URL"
rm -rf "$BUILD/sed-${VER}"
tar -xf "$DIST/sed-${VER}.tar.xz" -C "$BUILD"
cd "$BUILD/sed-${VER}"
CC="$CC_BIN" ./configure --host=x86_64-linux-musl --disable-nls \
  > /tmp/newos-sed-configure.log 2>&1 || { tail -30 /tmp/newos-sed-configure.log; exit 1; }
make -j"$(nproc)" LDFLAGS="-static -no-pie" \
  > /tmp/newos-sed-make.log 2>&1 || { tail -40 /tmp/newos-sed-make.log; exit 1; }
"$STRIP_BIN" -s sed/sed
cp sed/sed "$OUT"
chmod 0755 "$OUT"
echo "build-sed: wrote $OUT ($(stat -c %s "$OUT") bytes)"
