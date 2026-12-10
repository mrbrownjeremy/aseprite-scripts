#!/bin/zsh
# Links every script in scripts/<name>/*.lua into Aseprite's scripts folder, so
# they show up under File > Scripts > Aseprite Scripts (repo) and always run the
# version in this repo. Safe to run again after adding a script.
# Afterwards, in Aseprite: File > Scripts > Rescan Scripts Folder.
set -euo pipefail
root="${0:A:h}/.."
target="$HOME/Library/Application Support/Aseprite/scripts/Aseprite Scripts (repo)"
mkdir -p "$target"

# Drop links whose source is gone.
for link in "$target"/*.lua(N@); do
  [[ -e "$link" ]] || { rm "$link"; echo "removed stale $link:t"; }
done

for f in "$root"/scripts/*/*.lua(N); do
  ln -sfn "${f:A}" "$target/${f:t}"
  echo "linked ${f:t}"
done
echo "In Aseprite: File > Scripts > Rescan Scripts Folder"
