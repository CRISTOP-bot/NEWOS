#!/usr/bin/env bash
# build-dropbear.sh: build Dropbear SSH (multi-call) for NEWOS (musl x86_64).
# Produces a static ET_EXEC with dbclient/scp/dropbearkey.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/dropbear-newos"
DIST="$ROOT/ports/distfiles"
PREFIX="$BUILD/prefix"
CC="$CROSS/bin/x86_64-linux-musl-gcc"
STRIP="$CROSS/bin/x86_64-linux-musl-strip"
VER=2024.86
URL="https://matt.ucc.asn.au/dropbear/releases/dropbear-${VER}.tar.bz2"
if [ ! -x "$CC" ]; then echo "build-dropbear: missing musl cross compiler at $CC" >&2; exit 1; fi
export PATH="$CROSS/bin:$PATH"
mkdir -p "$DIST" "$BUILD" "$PREFIX"
if [ ! -f "$DIST/dropbear-${VER}.tar.bz2" ]; then
  echo "build-dropbear: downloading dropbear ${VER}"
  curl -fsSL -o "$DIST/dropbear-${VER}.tar.bz2" "$URL"
fi
rm -rf "$BUILD/dropbear-${VER}"
tar -xf "$DIST/dropbear-${VER}.tar.bz2" -C "$BUILD"
cd "$BUILD/dropbear-${VER}"
./configure --host=x86_64-linux-musl --disable-zlib --disable-syslog --disable-lastlog --disable-utmp --disable-utmpx --disable-wtmp --disable-wtmpx --disable-loginfunc --disable-pututline --disable-pututxline --enable-static --prefix="$PREFIX" CC="$CC" CFLAGS="-O2 -pipe -static -fno-pie" LDFLAGS="-static -no-pie" > /tmp/db-config.log 2>&1 || { tail -40 /tmp/db-config.log; exit 1; }
make -j"$(nproc)" PROGRAMS="dbclient dropbearkey scp" MULTI=1 STATIC=1 > /tmp/db-make.log 2>&1 || { tail -60 /tmp/db-make.log; exit 1; }
"$STRIP" -s dropbearmulti
mkdir -p "$ROOT/ports/dropbear"
cp dropbearmulti "$ROOT/ports/dropbear/dropbearmulti"
echo "build-dropbear: wrote $ROOT/ports/dropbear/dropbearmulti"
file "$ROOT/ports/dropbear/dropbearmulti"
