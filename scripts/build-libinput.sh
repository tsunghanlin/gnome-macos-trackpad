#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

LIBINPUT_VER="${LIBINPUT_VER:-1.31.1}"
BUILD_ROOT="${BUILD_ROOT:-$HOME/.local/src/libinput-build}"
PREFIX="${PREFIX:-$HOME/.local/lib/libinput-3fg}"
PATCH_FILE="$REPO_DIR/patches/libinput-${LIBINPUT_VER}-instant-3fg-drag.patch"

if [[ ! -f "$PATCH_FILE" ]]; then
  echo "ERROR: Patch not found: $PATCH_FILE" >&2
  exit 1
fi

for cmd in gcc meson ninja pkg-config curl tar patch apt-get dpkg-deb python3; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "ERROR: Required command not found: $cmd" >&2
    exit 1
  fi
done

SYSROOT="$BUILD_ROOT/sysroot"
SRC="$BUILD_ROOT/libinput-${LIBINPUT_VER}"
TARBALL="$BUILD_ROOT/libinput-${LIBINPUT_VER}.tar.bz2"

mkdir -p "$BUILD_ROOT/debs" "$SYSROOT"

echo "[1/5] Preparing local dev headers in $SYSROOT (no sudo required)..."
(
  cd "$BUILD_ROOT/debs"
  rm -f ./*.deb
  apt-get download libudev-dev libevdev-dev libmtdev-dev
  for deb in ./*.deb; do
    dpkg-deb -x "$deb" "$SYSROOT"
  done
)

mkdir -p "$SYSROOT/usr/lib/x86_64-linux-gnu"
ln -sf /usr/lib/x86_64-linux-gnu/libudev.so.1 "$SYSROOT/usr/lib/x86_64-linux-gnu/libudev.so"
ln -sf /usr/lib/x86_64-linux-gnu/libevdev.so.2 "$SYSROOT/usr/lib/x86_64-linux-gnu/libevdev.so"
ln -sf /usr/lib/x86_64-linux-gnu/libmtdev.so.1 "$SYSROOT/usr/lib/x86_64-linux-gnu/libmtdev.so"

python3 - "$SYSROOT" <<'PY'
import glob, os, sys
sysroot = sys.argv[1]
for pc in glob.glob(os.path.join(sysroot, "usr/lib/x86_64-linux-gnu/pkgconfig/*.pc")):
    with open(pc, "r") as f:
        s = f.read()
    if sysroot not in s:
        s = s.replace("prefix=/usr", f"prefix={sysroot}/usr")
        s = s.replace("libdir=/usr/lib", f"libdir={sysroot}/usr/lib")
        s = s.replace("includedir=/usr/include", f"includedir={sysroot}/usr/include")
    with open(pc, "w") as f:
        f.write(s)
PY

echo "[2/5] Fetching libinput ${LIBINPUT_VER} source..."
if [[ ! -f "$TARBALL" ]]; then
  curl -fsSL "https://gitlab.freedesktop.org/libinput/libinput/-/archive/${LIBINPUT_VER}/libinput-${LIBINPUT_VER}.tar.bz2" -o "$TARBALL"
fi

rm -rf "$SRC"
tar -xjf "$TARBALL" -C "$BUILD_ROOT"

echo "[3/5] Applying instant 3-finger drag patch..."
patch -d "$SRC" -p1 < "$PATCH_FILE"

echo "[4/5] Building & installing private libinput to $PREFIX..."
export PKG_CONFIG_PATH="$SYSROOT/usr/lib/x86_64-linux-gnu/pkgconfig:$SYSROOT/usr/share/pkgconfig"
meson setup "$SRC/build" "$SRC" \
  --prefix="$PREFIX" \
  -Dlibwacom=false \
  -Dlua-plugins=disabled \
  -Ddebug-gui=false \
  -Dtests=false \
  -Ddocumentation=false \
  -Dbuildtype=release \
  -Dzshcompletiondir=no

ninja -C "$SRC/build"
ninja -C "$SRC/build" install

echo "[5/5] Verifying ABI parity against libmutter..."
CUSTOM_LIB="$PREFIX/lib/x86_64-linux-gnu/libinput.so.10"
MUTTER_LIB="$(ls /usr/lib/x86_64-linux-gnu/libmutter-*.so.0 2>/dev/null | head -n 1 || true)"
if [[ -n "$MUTTER_LIB" ]]; then
  python3 - "$MUTTER_LIB" "$CUSTOM_LIB" <<'PY'
import subprocess, sys
mutter_so, custom_so = sys.argv[1], sys.argv[2]
mutter = subprocess.check_output(["nm", "-D", "--undefined-only", mutter_so], text=True)
needed = {line.split()[-1] for line in mutter.splitlines() if len(line.split()) >= 2 and line.split()[-1].startswith("libinput_")}
custom = subprocess.check_output(["nm", "-D", "--defined-only", custom_so], text=True)
provided = {line.split()[-1].replace("@@", "@") for line in custom.splitlines() if len(line.split()) >= 3 and line.split()[-1].startswith("libinput_")}
missing = sorted(needed - provided)
print(f"ABI check ({mutter_so}): {len(needed)} symbols needed, {len(missing)} missing.")
if missing:
    print("MISSING:", missing, file=sys.stderr)
    sys.exit(1)
PY
fi

echo "Done: $CUSTOM_LIB"
