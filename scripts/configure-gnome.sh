#!/usr/bin/env bash
set -euo pipefail

# Touchpad gsettings matching macOS trackpad preferences:
# - Two-finger click/tap = right-click (clickfinger)
# - Tap-to-click enabled
# - Natural scrolling disabled (set NATURAL_SCROLL=true to enable)
NATURAL_SCROLL="${NATURAL_SCROLL:-false}"
UUID="touchpad-gesture-customization@coooolapps.com"
EXT_DIR="$HOME/.local/share/gnome-shell/extensions/$UUID"
SCHEMA="org.gnome.shell.extensions.touchpad-gesture-customization"

echo "[1/3] Applying GNOME touchpad gsettings..."
gsettings set org.gnome.desktop.peripherals.touchpad click-method 'fingers'
gsettings set org.gnome.desktop.peripherals.touchpad tap-to-click true
gsettings set org.gnome.desktop.peripherals.touchpad tap-and-drag true
gsettings set org.gnome.desktop.peripherals.touchpad two-finger-scrolling-enabled true
gsettings set org.gnome.desktop.peripherals.touchpad natural-scroll "$NATURAL_SCROLL"

echo "[2/3] Installing GNOME Shell extension ($UUID)..."
SHELL_MAJOR="$(gnome-shell --version | awk '{print $3}' | cut -d. -f1)"
TMP_ZIP="$(mktemp --suffix=.zip)"
trap 'rm -f "$TMP_ZIP"' EXIT

DL_URL="$(curl -fsSL "https://extensions.gnome.org/extension-info/?uuid=${UUID}&shell_version=${SHELL_MAJOR}" | python3 -c 'import sys, json; print("https://extensions.gnome.org" + json.load(sys.stdin)["download_url"])')"
curl -fsSL "$DL_URL" -o "$TMP_ZIP"
gnome-extensions install --force "$TMP_ZIP"

if [[ -d "$EXT_DIR/schemas" ]]; then
  glib-compile-schemas "$EXT_DIR/schemas"
fi

echo "[3/3] Configuring 4-finger gestures (freeing 3 fingers exclusively for drag)..."
SCHEMA_DIR="$EXT_DIR/schemas"
gsettings --schemadir "$SCHEMA_DIR" set "$SCHEMA" vertical-swipe-3-fingers-gesture "'NONE'"
gsettings --schemadir "$SCHEMA_DIR" set "$SCHEMA" horizontal-swipe-3-fingers-gesture "'NONE'"
gsettings --schemadir "$SCHEMA_DIR" set "$SCHEMA" pinch-3-finger-gesture "'NONE'"
gsettings --schemadir "$SCHEMA_DIR" set "$SCHEMA" tap-3-finger-gesture "'NONE'"
gsettings --schemadir "$SCHEMA_DIR" set "$SCHEMA" vertical-swipe-4-fingers-gesture "'OVERVIEW_NAVIGATION'"
gsettings --schemadir "$SCHEMA_DIR" set "$SCHEMA" horizontal-swipe-4-fingers-gesture "'WORKSPACE_SWITCHING'"
gsettings --schemadir "$SCHEMA_DIR" set "$SCHEMA" pinch-4-finger-gesture "'SHOW_DESKTOP'"
gsettings --schemadir "$SCHEMA_DIR" set "$SCHEMA" tap-4-finger-gesture "'NONE'"

# Pre-enable extension in org.gnome.shell enabled-extensions so it activates on next login
python3 - "$UUID" <<'PY'
import ast, subprocess, sys
uuid = sys.argv[1]
cur = subprocess.check_output(["gsettings", "get", "org.gnome.shell", "enabled-extensions"], text=True).strip()
exts = [] if cur.startswith("@as ") else ast.literal_eval(cur)
if uuid not in exts:
    exts.append(uuid)
    subprocess.check_call(["gsettings", "set", "org.gnome.shell", "enabled-extensions", str(exts)])
dis_cur = subprocess.check_output(["gsettings", "get", "org.gnome.shell", "disabled-extensions"], text=True).strip()
if not dis_cur.startswith("@as "):
    dis = ast.literal_eval(dis_cur)
    if uuid in dis:
        dis.remove(uuid)
        subprocess.check_call(["gsettings", "set", "org.gnome.shell", "disabled-extensions", str(dis)])
PY

echo "Done: GNOME touchpad settings & 4-finger gesture extension configured."
