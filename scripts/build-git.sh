#!/usr/bin/env bash
# build-git.sh: build the NEWOS Git port (ports/git) on the host.
#
# Same model as ports/busybox and scripts/build-nano.sh: git is a static
# x86_64-linux-musl ET_EXEC that runs through NEWOS's Linux-compatible
# SYSCALL entry. It is built as a monolithic binary with optional features
# that need networking, TLS, gettext, or scripting runtimes disabled.
#
# Usage:
#   bash scripts/build-git.sh [output]
#
# Requires MUSL_CROSS (see scripts/build-nano.sh). Downloads the git and zlib
# source tarballs into ports/distfiles (git-ignored) on first use.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/ports/git/git}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/git-newos"
DIST="$ROOT/ports/distfiles"
PREFIX="$BUILD/prefix"
CC="$CROSS/bin/x86_64-linux-musl-gcc"
AR="$CROSS/bin/x86_64-linux-musl-ar"
RANLIB="$CROSS/bin/x86_64-linux-musl-ranlib"
STRIP="$CROSS/bin/x86_64-linux-musl-strip"

GIT_VER=2.49.0
GIT_URL="https://mirrors.edge.kernel.org/pub/software/scm/git/git-${GIT_VER}.tar.xz"
ZLIB_VER=1.3.1
ZLIB_URL="https://zlib.net/fossils/zlib-${ZLIB_VER}.tar.gz"

if [ ! -x "$CC" ]; then
    echo "build-git: missing musl cross compiler at $CC" >&2
    echo "build-git: set MUSL_CROSS=<prefix> or unpack musl.cc under" >&2
    echo "build-git: ports/build/x86_64-linux-musl-cross" >&2
    exit 1
fi
export PATH="$CROSS/bin:$PATH"

mkdir -p "$DIST" "$BUILD" "$PREFIX" "$(dirname "$OUT")"

if [ ! -f "$DIST/git-${GIT_VER}.tar.xz" ]; then
    echo "build-git: downloading git ${GIT_VER}"
    curl -fsSL -o "$DIST/git-${GIT_VER}.tar.xz" "$GIT_URL"
fi
if [ ! -f "$DIST/zlib-${ZLIB_VER}.tar.gz" ]; then
    echo "build-git: downloading zlib ${ZLIB_VER}"
    curl -fsSL -o "$DIST/zlib-${ZLIB_VER}.tar.gz" "$ZLIB_URL"
fi

# --- zlib (static) ---------------------------------------------------------
if [ ! -f "$PREFIX/lib/libz.a" ]; then
    rm -rf "$BUILD/zlib-${ZLIB_VER}"
    tar -xf "$DIST/zlib-${ZLIB_VER}.tar.gz" -C "$BUILD"
    cd "$BUILD/zlib-${ZLIB_VER}"
    CC="$CC" AR="$AR" RANLIB="$RANLIB" \
        ./configure --static --prefix="$PREFIX" \
        > /tmp/newos-zlib-configure.log 2>&1 \
        || { echo "--- zlib configure tail ---"; tail -20 /tmp/newos-zlib-configure.log; exit 1; }
    make -j"$(nproc)" > /tmp/newos-zlib-make.log 2>&1 \
        || { echo "--- zlib make tail ---"; tail -30 /tmp/newos-zlib-make.log; exit 1; }
    make install > /tmp/newos-zlib-install.log 2>&1 \
        || { echo "--- zlib install tail ---"; tail -20 /tmp/newos-zlib-install.log; exit 1; }
fi

# --- git -------------------------------------------------------------------
rm -rf "$BUILD/git-${GIT_VER}"
tar -xf "$DIST/git-${GIT_VER}.tar.xz" -C "$BUILD"
cd "$BUILD/git-${GIT_VER}"

# Monolithic static build. NO_* disables optional deps we cannot satisfy on
# NEWOS (no curl/openssl/gettext/iconv/perl/python/tcltk). NO_REGEX=NeedsStartEnd
# uses the bundled compat regex. Internal sha1/sha256 avoid OpenSSL.
make -j"$(nproc)" \
    CC="$CC" \
    AR="$AR" \
    STRIP="$STRIP" \
    CFLAGS="-static -O2 -pipe -I$PREFIX/include" \
    LDFLAGS="-static -no-pie -L$PREFIX/lib" \
    NO_OPENSSL=YesPlease \
    NO_CURL=YesPlease \
    NO_GETTEXT=YesPlease \
    NO_TCLTK=YesPlease \
    NO_PERL=YesPlease \
    NO_PYTHON=YesPlease \
    NO_EXPAT=YesPlease \
    NO_ICONV=YesPlease \
    NO_REGEX=NeedsStartEnd \
    NO_INSTALL_HARDLINKS=YesPlease \
    NO_SYS_POLL_H=0 \
    USE_NED_ALLOCATOR= \
    NEEDS_CRYPTO_WITH_SSL= \
    NEEDS_SSL_WITH_CURL= \
    RUNTIME_PREFIX=1 \
    prefix=/usr \
    git \
    > /tmp/newos-git-make.log 2>&1 \
    || { echo "--- git make tail ---"; tail -40 /tmp/newos-git-make.log; exit 1; }

"$STRIP" -s git
cp git "$OUT"
chmod 0755 "$OUT"

file "$OUT" 2>/dev/null || true
echo "build-git: wrote $OUT ($(stat -c %s "$OUT") bytes)"
