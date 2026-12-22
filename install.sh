#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DROPIN_DIR="$HOME/.config/systemd/user/org.gnome.Shell@.service.d"
DROPIN_FILE="$DROPIN_DIR/3fg-drag.conf"

echo "=== 1. Building & installing LD_PRELOAD shim ==="
make -C "$REPO_DIR/shim" clean all install

echo "=== 2. Building & installing private patched libinput ==="
"$REPO_DIR/scripts/build-libinput.sh"

echo "=== 3. Installing systemd user drop-in for GNOME Shell ==="
mkdir -p "$DROPIN_DIR"
sed "s|@HOME@|$HOME|g" "$REPO_DIR/systemd/3fg-drag.conf.in" > "$DROPIN_FILE"
systemctl --user daemon-reload

echo "=== 4. Configuring GNOME touchpad settings & 4-finger gestures ==="
"$REPO_DIR/scripts/configure-gnome.sh"

echo "=== 5. Configuring Google Chrome two-finger swipe navigation ==="
"$REPO_DIR/scripts/configure-chrome.sh"

echo ""
echo "Installation complete!"
echo "Please log out and log back in to activate 3-finger drag and 4-finger gestures."
echo "After login, verify with:"
echo "  journalctl --user -u org.gnome.Shell@ubuntu.service -b | grep enable-3fg-drag"
