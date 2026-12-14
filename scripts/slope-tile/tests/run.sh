#!/bin/zsh
# Runs the Slope Tile tests headless in Aseprite, plus one command-line round trip.
set -euo pipefail
here="${0:A:h}"
source "${here}/../../../tools/aseprite-path.sh"

out=$("$ASEPRITE" -b --script-param dir="$here" --script "$here/test.lua" 2>&1)
echo "$out"
[[ "$out" == *"All slope tests passed"* ]] || exit 1

# CLI round trip: make a flat 16x16 tile, slope it from the command line.
tmp=$(mktemp -d)
"$ASEPRITE" -b --script-param out="$tmp/flat.png" --script "$here/make-flat.lua" >/dev/null
"$ASEPRITE" -b "$tmp/flat.png" --script-param length=3 --script-param direction=hill \
  --script "$here/../Slope Tile.lua" --save-as "$tmp/sloped.png" >/dev/null
[[ -s "$tmp/sloped.png" ]] && echo "CLI round trip wrote $tmp/sloped.png"

# The same tile, as a sheet of every kind of slope.
"$ASEPRITE" -b "$tmp/flat.png" --script-param length=3 --script-param sheet="$tmp/sheet.png" \
  --script "$here/../Slope Tile.lua"
[[ -s "$tmp/sheet.png" ]] && echo "CLI sheet wrote $tmp/sheet.png"
