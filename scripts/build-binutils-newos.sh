#!/usr/bin/env bash
# build-binutils-newos.sh: build GNU binutils (fork CRISTOP-bot/binutils-newos
# @ 2.44) for NEWOS: static musl x86_64 ET_EXEC tools (as ld ar nm objcopy
# objdump readelf size strip ranlib strings addr2line), x86_64-elf target.
#
# libtool strips -static from link lines, so CC is a wrapper that appends
# it. Usage: bash scripts/build-binutils-newos.sh [output-dir]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
DIST="$ROOT/ports/distfiles"
BUILD="$ROOT/ports/build/binutils-newos"
OUT="${1:-$ROOT/ports/binutils-newos}"
ZLIB="$ROOT/ports/build/zlib-newos/prefix"
VER=2.44
URL="https://ftp.gnu.org/gnu/binutils/binutils-${VER}.tar.xz"
CC_REAL="$CROSS/bin/x86_64-linux-musl-gcc"
STRIP="$CROSS/bin/x86_64-linux-musl-strip"

[ -x "$CC_REAL" ] || { echo "build-binutils: missing musl cross compiler" >&2; exit 1; }
[ -f "$ZLIB/lib/libz.a" ] || { echo "build-binutils: run scripts/build-zlib.sh first" >&2; exit 1; }

mkdir -p "$DIST" "$BUILD" "$OUT" "$BUILD/wrap"
cat > "$BUILD/wrap/gcc-static" << EOF
#!/usr/bin/env bash
exec $CC_REAL "\$@" -static -no-pie
EOF
chmod +x "$BUILD/wrap/gcc-static"

if [ ! -f "$DIST/binutils-${VER}.tar.xz" ]; then
    echo "build-binutils: downloading binutils ${VER}"
    curl -fsSL -o "$DIST/binutils-${VER}.tar.xz" "$URL"
fi

rm -rf "$BUILD/src"
mkdir -p "$BUILD/src"
tar -xf "$DIST/binutils-${VER}.tar.xz" -C "$BUILD/src" --strip-components=1
cd "$BUILD/src"
export PATH="$CROSS/bin:$PATH"
MAKEINFO=true ./configure \
    --host=x86_64-linux-musl \
    --target=x86_64-elf \
    --disable-gdb --disable-gdbserver --disable-sim --disable-gprofng \
    --disable-nls --disable-werror --disable-gold \
    --enable-static --disable-shared \
    --with-zlib="$ZLIB" \
    CC="$BUILD/wrap/gcc-static" CFLAGS="-O2 -pipe" \
    CPPFLAGS="-I$ZLIB/include" LDFLAGS="-L$ZLIB/lib" \
    > /tmp/newos-bu-configure.log 2>&1 \
    || { echo "--- configure tail ---"; tail -30 /tmp/newos-bu-configure.log; exit 1; }

make -j"$(nproc)" MAKEINFO=true all-gas all-ld all-binutils \
    > /tmp/newos-bu-make.log 2>&1 \
    || { echo "--- make tail ---"; tail -30 /tmp/newos-bu-make.log; exit 1; }

copy_tool() { "$STRIP" -s "$1"; cp "$1" "$OUT/$2"; }
copy_tool gas/as-new as
copy_tool ld/ld-new ld
copy_tool binutils/ar ar
copy_tool binutils/nm-new nm
copy_tool binutils/objcopy objcopy
copy_tool binutils/objdump objdump
copy_tool binutils/readelf readelf
copy_tool binutils/size size
copy_tool binutils/strip-new strip
copy_tool binutils/ranlib ranlib
copy_tool binutils/strings strings
copy_tool binutils/addr2line addr2line
echo "build-binutils: wrote tools to $OUT"
ls -lh "$OUT" | head -16
