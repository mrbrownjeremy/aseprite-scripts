#!/bin/zsh
# Runs the Layer Opacity tests headless in Aseprite. The window itself needs the UI
# and isn't covered.
set -euo pipefail
here="${0:A:h}"
source "${here}/../../../../tools/aseprite-path.sh"
out=$("$ASEPRITE" -b --script-param dir="$here" --script "$here/test.lua" 2>&1)
echo "$out"
[[ "$out" == *"All layer opacity tests passed"* ]]
