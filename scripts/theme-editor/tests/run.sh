#!/bin/zsh
# Runs the Theme Editor tests headless in Aseprite, on a temp copy of the
# built-in default theme. The window (and the theme reload on Apply) needs the
# UI and isn't covered.
set -euo pipefail
here="${0:A:h}"
source "${here}/../../../tools/aseprite-path.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/src"
data="$("$ASEPRITE" -b --script-param dir="$here" --script "$here/builtin-dir.lua" 2>&1)"
cp "$data/aseprite-theme/"{sheet.png,theme.xml,sheet.aseprite-data,LICENSE.txt} "$tmp/src/"
out=$("$ASEPRITE" -b --script-param dir="$here" --script-param tmp="$tmp" --script "$here/test.lua" 2>&1)
echo "$out"
[[ "$out" == *"All theme editor tests passed"* ]] || exit 1

# Command line: the preview as a PNG.
"$ASEPRITE" -b --script-param sheet="$tmp/src/sheet.png" --script-param out="$tmp/preview.png" \
  --script-param zoom=2 --script "$here/../Theme Editor.lua"
[[ -s "$tmp/preview.png" ]] || { echo "no preview written"; exit 1; }
