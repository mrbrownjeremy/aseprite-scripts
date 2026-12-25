# Aseprite Scripts

Lua scripts for Aseprite (tested on 1.3.18.6, Steam build). Public repo:
https://github.com/mrbrownjeremy/aseprite-scripts (branch `master`, GPL-3.0).

## Layout

```
scripts/<script-name>/
  <Menu Name>.lua      the script; the filename is what shows in File > Scripts
  README.md            what it does, options, command-line use
  tests/run.sh         headless tests (optional, but add them when logic is testable)
tools/
  aseprite-path.sh     sets $ASEPRITE to the CLI binary (sourced by other tools)
  link-scripts.sh      symlinks scripts/*/*.lua into the top of Aseprite's scripts folder
  update-docs.sh       refreshes docs/aseprite/
docs/aseprite/         official Aseprite docs as Markdown (see below)
plugins/               Nudge extension (src/ and packaged .aseprite-extension)
```

- New scripts get their own folder. The older 2020 scripts still sit flat in `scripts/*.lua`;
  move one into its own folder only when it's being worked on.

- Only `.lua` files directly inside `scripts/<name>/` are linked into Aseprite. Anything in
  `tests/` or deeper is not, so helpers and test files never appear in the Scripts menu.
- After adding a script, run `tools/link-scripts.sh`, then in Aseprite
  File > Scripts > Rescan Scripts Folder. Links point at this repo, so edits are live.
- Aseprite's user scripts folder: `~/Library/Application Support/Aseprite/scripts/`.
  Other scripts there (CarbsCode's, older ones in `Jeremy's Scripts/`) are not part of
  this repo; don't edit them.

## Aseprite docs: look things up, don't guess

The official docs are vendored in `docs/aseprite/`. Before using an API call you aren't
sure of, read its page there rather than relying on memory; the API changes between
versions (`docs/aseprite/api/Changes.md`).

- **Scripting API index**: `docs/aseprite/api/README.md` links every class/namespace.
  Pages are `docs/aseprite/api/api/<name>.md` (e.g. `app.md`, `image.md`, `dialog.md`,
  `selection.md`, `cel.md`, `rectangle.md`) and `api/command/<Command>.md` for `app.command.*`.
- **CLI**: `docs/aseprite/guide/cli.md` (flags like `-b`, `--script`, `--script-param`,
  `--save-as`, `--scale`).
- **Scripting guide, extensions, debugging**: `docs/aseprite/guide/scripting.md`,
  `extensions.md`, `debug.md`. Other user-guide pages in `guide/` cover tilemaps,
  selections, slices, sprite sheets and exporting.
- `docs/aseprite/SOURCES.txt` records the upstream commits. `guide/` is gitignored (the
  docs repo has no license); if it's missing, run `tools/update-docs.sh`.
- Grep across them freely: `grep -rn "drawPixel" docs/aseprite/api`.

## Writing scripts

- Target Aseprite 1.3+: use `app.sprite`, `app.layer`, `app.frame`, `app.cel` (not the
  older `app.activeSprite` etc.).
- Wrap every change in `app.transaction("Name", function() ... end)` so it's one undo step.
- Dialogs stay narrow and compact; no stretched-out windows. Stack checkboxes and other
  toggles one per row (Aseprite puts consecutive label-less widgets side by side, so
  call `dlg:newrow()` after each one), keep labels and option names short, and don't
  put long sentences in a label. Buttons (OK/Cancel) may share a row.
- No dropdowns (`dlg:combobox`). For a handful of choices use a row of radio buttons or
  buttons; for a number, a slider or number entry.
- Never use `|` in text the user sees (window titles, labels, buttons, options, alerts) unless
  asked for: in Aseprite's font it looks too much like `l` and `I`. To divide two parts of a
  title or label, use ` --- `. Don't use an em-dash there: Aseprite's font doesn't have one
  (its sheet stops around U+049F), so it gets drawn in Arial.
- Check for a sprite, an image layer, an unlocked layer, and (where needed) a selection,
  and say what's missing with `app.alert`.
- Handle RGB, grayscale and indexed color modes when reading/writing raw pixels, and the
  background layer (opaque, can't be transparent).
- Make the core logic runnable headless: guard the dialog with `app.isUIAvailable`, read
  `app.params` for command-line use, and let tests load the file as a library (see
  `scripts/slope-tile/Slope Tile.lua`, `SLOPE_TILE_AS_LIBRARY`).

## Testing

Run a script's tests with `scripts/<name>/tests/run.sh`. They use the Aseprite CLI in batch
mode (`-b`), so no window opens. The dialog itself can't be tested headless; say so when a
change touches dialog code.

## Docs to keep current

- `CHANGELOG.md` (by date, user-facing changes) in the same commit as the change.
- The script's own `README.md` and the script list in the root `README.md`.
