#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/ports/bc/bc}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
CROSS="${MUSL_CROSS:-$ROOT/ports/build/x86_64-linux-musl-cross}"
BUILD="$ROOT/ports/build/bc-newos"
DIST="$ROOT/ports/distfiles"
CC_BIN="$CROSS/bin/x86_64-linux-musl-gcc"
STRIP_BIN="$CROSS/bin/x86_64-linux-musl-strip"
VER=1.07.1
URL="https://ftp.gnu.org/gnu/bc/bc-${VER}.tar.gz"
if [ ! -x "$CC_BIN" ]; then echo "build-bc: missing musl cross compiler" >&2; exit 1; fi
mkdir -p "$DIST" "$BUILD" "$(dirname "$OUT")"
[ -f "$DIST/bc-${VER}.tar.gz" ] || curl -fsSL -o "$DIST/bc-${VER}.tar.gz" "$URL"
rm -rf "$BUILD/bc-${VER}"
tar -xf "$DIST/bc-${VER}.tar.gz" -C "$BUILD"
cd "$BUILD/bc-${VER}"
CC="$CC_BIN" CFLAGS="-O2 -static -no-pie" LDFLAGS="-static -no-pie" ./configure --host=x86_64-linux-musl --with-readline=no > /tmp/newos-bc-configure.log 2>&1 || { tail -30 /tmp/newos-bc-configure.log; exit 1; }
# Cross-build quirk: libmath.h generation runs ./fbc (host-runnable x86_64) then
# pipes through fix-libmath_h which requires `ed` (often absent). Provide a
# no-op ed; if make still fails, apply the transform with python and retry.
mkdir -p "$BUILD/fakebin"
cat > "$BUILD/fakebin/ed" <<'ED'
#!/usr/bin/env bash
cat >/dev/null
exit 0
ED
chmod +x "$BUILD/fakebin/ed"
if ! PATH="$BUILD/fakebin:$PATH" make -j"$(nproc)" > /tmp/newos-bc-make.log 2>&1; then
  if [ -f bc/libmath.h ]; then
    python3 - <<'PY'
fname='bc/libmath.h'
lines = open(fname).read().rstrip('\n').split('\n')
lines[0] = '{"' + lines[0]
lines = [l + '",' for l in lines]
for i in range(1, len(lines)):
    lines[i] = '"' + lines[i]
lines = lines[:-1]
if lines[-1].endswith('",'):
    lines[-1] = lines[-1][:-2] + '",0}'
elif lines[-1].endswith(','):
    lines[-1] = lines[-1][:-1] + ',0}'
else:
    lines[-1] = lines[-1] + ',0}'
open(fname,'w').write('\n'.join(lines)+'\n')
PY
    PATH="$BUILD/fakebin:$PATH" make -j"$(nproc)" > /tmp/newos-bc-make2.log 2>&1 || { tail -40 /tmp/newos-bc-make2.log; exit 1; }
  else
    tail -40 /tmp/newos-bc-make.log; exit 1
  fi
fi
"$STRIP_BIN" -s bc/bc
cp bc/bc "$OUT"
chmod 0755 "$OUT"
echo "build-bc: wrote $OUT ($(stat -c %s "$OUT") bytes)"
