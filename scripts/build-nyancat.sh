#!/usr/bin/env bash
# build-nyancat.sh: build the NEWOS nyancat port.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/ports/nyancat/nyancat}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/nyancat-newos"
DIST="$ROOT/ports/distfiles"
CC_BIN="$CROSS/bin/x86_64-linux-musl-gcc"
STRIP_BIN="$CROSS/bin/x86_64-linux-musl-strip"

if [ ! -x "$CC_BIN" ]; then echo "build-nyancat: missing musl cross compiler" >&2; exit 1; fi
mkdir -p "$DIST" "$BUILD" "$(dirname "$OUT")"

if [ ! -f "$DIST/nyancat-master.tar.gz" ]; then
    curl -fsSL -o "$DIST/nyancat-master.tar.gz" "https://github.com/klange/nyancat/archive/refs/heads/master.tar.gz"
fi
rm -rf "$BUILD/nyancat-master"
tar -xf "$DIST/nyancat-master.tar.gz" -C "$BUILD"
cd "$BUILD/nyancat-master"

"$CC_BIN" -static -no-pie -O2 -pipe -I. -o "$BUILD/nyancat" src/nyancat.c \
    > /tmp/newos-nyancat-make.log 2>&1 || { echo "--- nyancat build tail ---"; tail -40 /tmp/newos-nyancat-make.log; exit 1; }
"$STRIP_BIN" -s "$BUILD/nyancat"
cp "$BUILD/nyancat" "$OUT"
chmod 0755 "$OUT"
echo "build-nyancat: wrote $OUT ($(stat -c %s "$OUT") bytes)"
