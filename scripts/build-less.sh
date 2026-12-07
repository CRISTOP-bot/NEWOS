#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/ports/less/less}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/less-newos"
DIST="$ROOT/ports/distfiles"
CC_BIN="$CROSS/bin/x86_64-linux-musl-gcc"
STRIP_BIN="$CROSS/bin/x86_64-linux-musl-strip"
NCURSES_PREFIX="$BUILD/ncurses-prefix"
VER=668
URL="https://www.greenwoodsoftware.com/less/less-${VER}.tar.gz"
NCVER=6.5
if [ ! -x "$CC_BIN" ]; then echo "build-less: missing musl cross compiler" >&2; exit 1; fi
mkdir -p "$DIST" "$BUILD" "$(dirname "$OUT")"
if [ ! -f "$NCURSES_PREFIX/lib/libncursesw.a" ]; then
  [ -f "$DIST/ncurses-${NCVER}.tar.gz" ] || curl -fsSL -o "$DIST/ncurses-${NCVER}.tar.gz" "https://ftp.gnu.org/gnu/ncurses/ncurses-${NCVER}.tar.gz"
  rm -rf "$BUILD/ncurses-${NCVER}"
  tar -xf "$DIST/ncurses-${NCVER}.tar.gz" -C "$BUILD"
  ( cd "$BUILD/ncurses-${NCVER}"
    CC="$CC_BIN" CFLAGS="-O2" LDFLAGS="-static" ./configure --host=x86_64-linux-musl --prefix="$NCURSES_PREFIX" \
      --without-shared --without-debug --without-cxx --without-cxx-binding --without-ada \
      --without-manpages --without-progs --without-tests --enable-widec --disable-stripping \
      --disable-database --with-fallbacks=linux,xterm,xterm-256color,vt100 \
      > /tmp/newos-ncurses-less-configure.log 2>&1 || { tail -30 /tmp/newos-ncurses-less-configure.log; exit 1; }
    make -j"$(nproc)" > /tmp/newos-ncurses-less-make.log 2>&1 || { tail -30 /tmp/newos-ncurses-less-make.log; exit 1; }
    make install.libs install.includes > /tmp/newos-ncurses-less-install.log 2>&1 || { tail -20 /tmp/newos-ncurses-less-install.log; exit 1; }
  )
fi
[ -f "$DIST/less-${VER}.tar.gz" ] || curl -fsSL -o "$DIST/less-${VER}.tar.gz" "$URL"
rm -rf "$BUILD/less-${VER}"
tar -xf "$DIST/less-${VER}.tar.gz" -C "$BUILD"
cd "$BUILD/less-${VER}"
CC="$CC_BIN" CPPFLAGS="-I$NCURSES_PREFIX/include -I$NCURSES_PREFIX/include/ncursesw" LDFLAGS="-static -no-pie -L$NCURSES_PREFIX/lib" LIBS="-lncursesw" \
  ./configure --host=x86_64-linux-musl --with-no-float > /tmp/newos-less-configure.log 2>&1 || { tail -30 /tmp/newos-less-configure.log; exit 1; }
make -j"$(nproc)" > /tmp/newos-less-make.log 2>&1 || { tail -40 /tmp/newos-less-make.log; exit 1; }
"$STRIP_BIN" -s less
cp less "$OUT"
chmod 0755 "$OUT"
echo "build-less: wrote $OUT ($(stat -c %s "$OUT") bytes)"
