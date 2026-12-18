#!/bin/zsh
# Runs the Reopen Files tests headless in Aseprite. The window itself needs the UI
# and isn't covered.
set -euo pipefail
here="${0:A:h}"
source "${here}/../../../../tools/aseprite-path.sh"
out=$("$ASEPRITE" -b --script-param dir="$here" --script "$here/test.lua" 2>&1)
echo "$out"
[[ "$out" == *"All reopen files tests passed"* ]]
