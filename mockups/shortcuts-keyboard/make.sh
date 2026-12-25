#!/bin/zsh
# Draws "Aseprite Shortcuts mockup.png" from the shortcuts, theme art and fonts on this Mac.
set -euo pipefail
here="${0:A:h}"
source "$here/../../tools/aseprite-path.sh"
theme="$HOME/Library/Application Support/Aseprite/extensions/aseprite-default-custom-icons"
data="$(mktemp -t shortcuts)"; trap 'rm -f "$data"' EXIT
python3 "$here/shortcuts.py" > "$data"
"$ASEPRITE" -b --script-param data="$data" --script-param theme="$theme" \
  --script-param fonts="${ASEPRITE:h}/../Resources/data/fonts" \
  --script-param out="$here/Aseprite Shortcuts mockup.png" --script "$here/draw.lua"
