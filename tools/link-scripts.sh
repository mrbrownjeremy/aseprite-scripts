#!/bin/zsh
# Links every script in scripts/<name>/*.lua into the top of Aseprite's scripts
# folder, so each shows up directly in File > Scripts and always runs the version
# in this repo. Safe to run again after adding a script.
# Afterwards, in Aseprite: File > Scripts > Rescan Scripts Folder.
set -euo pipefail
root="${0:A:h}/.."
repo="${root:A}"
target="$HOME/Library/Application Support/Aseprite/scripts"

# Drop links into this repo whose source is gone. Other files are left alone.
for link in "$target"/*.lua(N@); do
  dest=$(readlink "$link")
  if [[ "$dest" == "$repo"/* && ! -e "$link" ]]; then rm "$link"; echo "removed stale ${link:t}"; fi
done

for f in "$repo"/scripts/*/*.lua(N); do
  dest="$target/${f:t}"
  if [[ -e "$dest" && ! -L "$dest" ]]; then
    echo "skipped ${f:t}: a file with that name is already in the scripts folder" >&2
    continue
  fi
  ln -sfn "$f" "$dest"
  echo "linked ${f:t}"
done
echo "In Aseprite: File > Scripts > Rescan Scripts Folder"
