# Sourced by other scripts. Sets $ASEPRITE to the Aseprite command-line binary.
# Override by exporting ASEPRITE before running.
if [[ -z "${ASEPRITE:-}" ]]; then
  for candidate in \
    "$HOME/Library/Application Support/Steam/steamapps/common/Aseprite/Aseprite.app/Contents/MacOS/aseprite" \
    "/Applications/Aseprite.app/Contents/MacOS/aseprite" \
    "$(command -v aseprite 2>/dev/null || true)"; do
    if [[ -n "$candidate" && -x "$candidate" ]]; then ASEPRITE="$candidate"; break; fi
  done
fi
if [[ -z "${ASEPRITE:-}" ]]; then
  echo "Aseprite not found. Set ASEPRITE=/path/to/aseprite" >&2
  exit 1
fi
export ASEPRITE
