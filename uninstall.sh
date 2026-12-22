#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DROPIN_FILE="$HOME/.config/systemd/user/org.gnome.Shell@.service.d/3fg-drag.conf"
UUID="touchpad-gesture-customization@coooolapps.com"

echo "=== 1. Removing systemd user drop-in ==="
rm -f "$DROPIN_FILE"
rmdir "$HOME/.config/systemd/user/org.gnome.Shell@.service.d" 2>/dev/null || true
systemctl --user daemon-reload

echo "=== 2. Removing shim and private libinput ==="
make -C "$REPO_DIR/shim" uninstall
rm -rf "$HOME/.local/lib/libinput-3fg"

echo "=== 3. Disabling GNOME gesture extension ==="
gnome-extensions disable "$UUID" 2>/dev/null || true

echo "=== 4. Removing Chrome desktop override ==="
rm -f "$HOME/.local/share/applications/google-chrome.desktop"
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true

echo "=== 5. Restoring default touchpad click-method ==="
gsettings reset org.gnome.desktop.peripherals.touchpad click-method

echo ""
echo "Uninstalled cleanly. Log out and log back in to revert GNOME Shell completely."
