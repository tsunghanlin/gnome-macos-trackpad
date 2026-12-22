#!/usr/bin/env bash
set -euo pipefail

SRC_DESKTOP="/usr/share/applications/google-chrome.desktop"
DST_DIR="$HOME/.local/share/applications"
DST_DESKTOP="$DST_DIR/google-chrome.desktop"

if [[ ! -f "$SRC_DESKTOP" ]]; then
  echo "Google Chrome desktop file not found ($SRC_DESKTOP); skipping."
  exit 0
fi

mkdir -p "$DST_DIR"
cp "$SRC_DESKTOP" "$DST_DESKTOP"

python3 - "$DST_DESKTOP" <<'PY'
import sys
path = sys.argv[1]
flags = "--ozone-platform-hint=auto --enable-features=TouchpadOverscrollHistoryNavigation"
with open(path, "r") as f:
    lines = f.readlines()
out = []
for line in lines:
    if line.startswith("Exec=/usr/bin/google-chrome-stable") and "TouchpadOverscrollHistoryNavigation" not in line:
        line = line.replace("/usr/bin/google-chrome-stable", f"/usr/bin/google-chrome-stable {flags}", 1)
    out.append(line)
with open(path, "w") as f:
    f.writelines(out)
PY

update-desktop-database "$DST_DIR" 2>/dev/null || true
echo "Done: Chrome desktop entry updated at $DST_DESKTOP"
