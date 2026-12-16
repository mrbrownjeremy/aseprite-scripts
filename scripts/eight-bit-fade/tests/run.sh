#!/bin/zsh
# Runs the 8-Bit Fade tests headless in Aseprite.
set -euo pipefail
here="${0:A:h}"
source "${here}/../../../tools/aseprite-path.sh"
out=$("$ASEPRITE" -b --script-param dir="$here" --script "$here/test.lua" 2>&1)
echo "$out"
[[ "$out" == *"All fade tests passed"* ]] || exit 1
