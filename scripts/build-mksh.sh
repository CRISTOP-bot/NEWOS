#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/ports/mksh/mksh}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/mksh-newos"
DIST="$ROOT/ports/distfiles"
CC_BIN="$CROSS/bin/x86_64-linux-musl-gcc"
STRIP_BIN="$CROSS/bin/x86_64-linux-musl-strip"
VER=R59c
URL="http://www.mirbsd.org/MirOS/dist/mir/mksh/mksh-${VER}.tgz"
if [ ! -x "$CC_BIN" ]; then echo "build-mksh: missing musl cross compiler" >&2; exit 1; fi
mkdir -p "$DIST" "$BUILD" "$(dirname "$OUT")"
[ -f "$DIST/mksh-${VER}.tgz" ] || curl -fsSL -o "$DIST/mksh-${VER}.tgz" "$URL"
rm -rf "$BUILD/mksh"
tar -xf "$DIST/mksh-${VER}.tgz" -C "$BUILD"
cd "$BUILD/mksh"
CC="$CC_BIN" TARGET_OS=Linux CFLAGS="-O2 -pipe" LDFLAGS="-static -no-pie" sh ./Build.sh -r \
  > /tmp/newos-mksh-make.log 2>&1 || { tail -40 /tmp/newos-mksh-make.log; exit 1; }
"$STRIP_BIN" -s mksh
cp mksh "$OUT"
chmod 0755 "$OUT"
echo "build-mksh: wrote $OUT ($(stat -c %s "$OUT") bytes)"
