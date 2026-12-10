#!/bin/zsh
# Downloads the official Aseprite docs into docs/aseprite/ as Markdown.
#
#   docs/aseprite/api/    Lua scripting API reference, from github.com/aseprite/api
#                         (MIT license, committed to this repo).
#   docs/aseprite/guide/  User-guide pages about scripting, the CLI and extensions,
#                         from github.com/aseprite/docs. That repo has no license,
#                         so these are gitignored: run this script to get them.
#
# Run again any time to refresh both.
set -euo pipefail
root="${0:A:h}/.."
dest="$root/docs/aseprite"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

git clone --depth 1 -q https://github.com/aseprite/api.git "$tmp/api"
git clone --depth 1 -q https://github.com/aseprite/docs.git "$tmp/docs"

# Scripting API: every Markdown page, keeping folders.
rm -rf "$dest/api"
mkdir -p "$dest/api"
(cd "$tmp/api" && find . -name '*.md' -not -path './.git/*' -print0 \
  | xargs -0 -I{} rsync -R {} "$dest/api/")
cp "$tmp/api/LICENSE.txt" "$dest/api/LICENSE.txt"
echo "api: $(git -C "$tmp/api" rev-parse --short HEAD) $(git -C "$tmp/api" log -1 --format=%cs)" > "$dest/SOURCES.txt"

# User guide: only the pages that matter for scripts and the command line.
pages=(cli scripting extensions debug run-command preferences-folder tilemap
       slices selecting sprite-sheet exporting files keyboard-shortcuts)
rm -rf "$dest/guide"
mkdir -p "$dest/guide"
for p in $pages; do cp "$tmp/docs/$p.md" "$dest/guide/$p.md"; done
echo "guide: $(git -C "$tmp/docs" rev-parse --short HEAD) $(git -C "$tmp/docs" log -1 --format=%cs)" >> "$dest/SOURCES.txt"

echo "Docs updated in docs/aseprite/"
cat "$dest/SOURCES.txt"
