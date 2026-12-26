# Changelog

## 2026-12-26

### Fixed

- Theme Editor: tags on the Timeline page look like Aseprite's own, a label box in the
  tag's color over its brace, instead of using the flag icon. The flag now appears where
  Aseprite uses it: the notifications button at the end of the menu bar on the Window
  page, both normal and red for unread news.

## 2026-12-25

### Changed

- Theme Editor: the preview is now five pages (Timeline, Tools, Controls, Window,
  Cursors) picked with a row of radio buttons, which between them show every part of the sheet in
  context. The timeline page has layers in every state, including selected layers that
  are hidden or locked. The window opens on the current theme's sheet by itself, with the first page
  already drawn; switching pages is instant. It draws at
  the interface's own scale (the Zoom setting is gone), and is smaller.

### Added

- Theme Editor: keys for the buttons and pages, underlined in their names: E Edit Current,
  S Save as New, A Apply, P Preview Image; T Timeline, L Tools, C Controls, W Window,
  U Cursors.
- Theme Editor: the preview now shows the focused cel in the timeline (the
  `timeline_focused` part). When you edit a part that's on another page, the window names it
  and its page ("Not on this page: ...").

### Fixed

- Theme Editor: the preview appears as soon as the window opens, without pressing Edit
  Current or clicking in the window. A page's key now changes the page too, not just the
  radio button. Button sets on the Tools page and the Canvas Size anchors on the Window page
  are drawn as Aseprite draws them, with shared borders instead of doubled frames.
- Theme Editor: Edit Current no longer crashes Aseprite. The preview's labels are now drawn
  in the window instead of into the preview image, which crashed Aseprite 1.3.18.6. Preview
  Image now makes a sprite without the labels.

## 2026-12-23

### Added

- Color and Opacity Strip: a new script that puts the Change Color Property swatches and the
  Non-active Layer Opacity buttons in one long, single-row window. The current opacity's
  button looks pressed in. Running it again closes it.

### Changed

- Color and Opacity Strip: the two parts of the window's title are divided by `---` instead of `|`,
  which is easier to read in Aseprite's font.

### Fixed

- Layer Opacity 1.1: the window can no longer get lost off screen. After switching from a
  larger display to a smaller one it could reopen outside Aseprite's window, even after a
  restart; it now always opens inside.
- Layer Opacity and Change Color Property: if the main window shrinks while one of these is
  open, it moves back inside.

## 2026-12-19

### Added

- Theme Editor: a new script for editing a theme's icons and frames. It opens the current
  theme's sheet (making your own named copy first when it's a built-in theme), shows a
  preview of the interface drawn from the sheet that updates as you draw, saves the sheet
  as a new theme, and reloads the theme so the real interface shows your changes. The
  preview can also be put in a new sprite.

## 2026-12-18

### Added

- Reopen Files: a new extension that reopens the files that were open when you last quit
  Aseprite, in the same order and with the same one in front. Unsaved sprites can't be
  restored; moved or deleted files are skipped.

### Fixed

- Layer Opacity: the buttons and the switch command no longer change the Preview
  window's non-active layer opacity. Like the slider in Preferences, they affect the
  editor only.

## 2026-12-16

### Added

- 8-Bit Fade: a new script that fades the selected frame in from black or out to black
  using the Master System fade styles (uniform, sequential, cyclic, priority). It adds
  one frame per step, copied from the selected frame, and lets you either set the frame
  duration or repeat each step 2x, 3x… for more time (repeating is the default and keeps
  the frame's own duration). Fades can go in, out, or in then out, and work on documents
  with linked cels. With several frames selected, the fade in goes on the first and the
  fade out on the last; the window says which frames.
  A "Fade the existing frames" option fades an animation as it is, without adding
  frames: the first frames fade in and the last ones fade out, each keeping its artwork.
- Change Color Property: the window opens where you last left it, also after restarting
  Aseprite. Aseprite may ask once whether the script may save that position.
- Change Color Property: running it while its window is open closes the window instead
  of opening a second one, so one shortcut opens and closes it.
- Change Color Property: the window follows the timeline. Swatches matching the
  selected layers' or cels' current colors look pressed in, and the window's title says
  what is selected ("Color for 3 layers", "Color for 1 cel").

## 2026-12-15

### Added

- Change Color Property: a narrow window with one row of color swatches (red, orange,
  yellow, green, blue, violet, and a slashed box for none) that sets the timeline color
  of the selected layers or cels. The buttons show the colors themselves instead of the
  letters R O Y G B V. Each click is one undo step.
- Layer Opacity extension: View → Non-active Layer Opacity... opens a small window with
  one row of buttons, 0 1 2 3 F, for "Opacity for non-active layers" (0, 32, 64, 128 and
  full), so you can change it while you work without going to Preferences. View → Switch Non-active Layer Opacity flips it
  between full and your last lower value, and can be given a shortcut.

### Changed

- Slope Tile: Shape and Steepness are rows of buttons with a small drawing of each slope
  instead of dropdowns. The drawings follow the direction (and, for Steepness, the shape)
  you've picked.

## 2026-12-14

### Added

- Slope Tile keeps the ground equally thick on steep slopes by curving the tile around the
  slope (on by default). Turn off "Keep even on steep slopes", or pass `even=false`, for the
  plain moved columns.
- Slope Tile: "All to New File" opens a new file with every kind of slope (48 of them) made
  from the selected tile, at the length you picked, and leaves your sprite alone. From the
  command line, use `sheet=options.png`.
- Slope Tile: arrows under Length to make the slope a tile longer or shorter.

### Changed

- Slope Tile is simpler: pick the kind of slope (direction, shape and one of four
  steepnesses), then one number, its length in tiles. A longer slope continues at the same
  steepness instead of being stretched.
- Slope Tile's directions are Up, Down, Hill and Valley. Hill replaces Both, and Valley
  replaces Both with a negative rise. Length counts the whole hill or valley, not one side.
- Slope Tile's preview uses the full width of the dialog.
- From the command line, Slope Tile takes `steepness` and `length` (in tiles), and grows the
  canvas unless `grow=false`.

### Removed

- Slope Tile's Steps, Step width and Rise per step settings, the Exact steps and Fit the
  selection lengths (a length of 1 fits the selection), and the matching command-line
  parameters.

## 2026-12-13

### Added

- Slope Tile builds the whole slope from one selected tile, repeating it as many times as
  the steps need. Length can be whole tiles, the exact length of the steps, or fitted into
  the selection as before. A new Step width option sets how wide each step is.
- Slope Tile can fill the gap under a slope (off by default), making a solid hill or ramp.
- Slope Tile can grow the canvas when a slope doesn't fit (off by default), and says when
  a slope runs past the canvas or replaces art next to the tile.
- Slope Tile: curved slopes. Shape can be straight, convex (bulges up) or concave (dips in),
  also from the command line with `shape`.
- Slope Tile: a live preview of the result, drawn with your own pixels.
- Slope Tile remembers the options you last used. Aseprite asks permission to save them for
  the next launch; if refused, they last until it quits.

### Changed

- Slope Tile's directions are now Up, Down and Both. Both replaces the "Up and down"
  checkbox and needs only one tile; use a negative rise with it for a dip.
- Slope Tile no longer keeps pixels inside the selection by default, in the dialog and
  from the command line.
- Slope Tile's dialog stays the same size as options change, and its text wraps.
- From the command line, Slope Tile reports impossible options (such as more steps than
  columns) instead of running with them.

### Fixed

- Slope Tile: hills and dips are exact mirrors when the steps don't divide the tile evenly.

## 2026-12-10

### Added

- Slope Tile script: turns a selected flat tile into a stair-stepped slope. Choose up or
  down, the number of steps (default 4) and the rise per step (default 1 px). "Up and down"
  slopes two side-by-side tiles at once into a hill or dip. Also runs from the command line.
- Official Aseprite scripting API docs in `docs/aseprite/`, with `tools/update-docs.sh` to
  refresh them.
- `tools/link-scripts.sh` links the repo's scripts straight into Aseprite's scripts folder,
  so each one appears directly in File > Scripts (no extra submenu).

## 2020-12-20

### Changed

- Duplicate Layers is now Duplicate activeLayer.
- Duplicate and Link Cels has a checkbox to link or copy.
- Fade In-Out shows the frame range it will affect.

### Fixed

- Move Cels and Shift Cels handle ranges that include empty cels.

### Removed

- Duplicate Cels (replaced by Duplicate and Link Cels).

## 2020-12-18

### Added

- Move Cels script, showing the destination range; cels keep their color after the move
  and can't be moved before frame 1.
- Shift Cels script.

## 2020-12-17

### Added

- Align, Move to Canvas Center and Duplicate and Link Cels scripts.

## 2020-12-16

### Added

- Nudge extension (source and packaged `.aseprite-extension`).
- Fade In-Out, Change Selection Color Property and Duplicate Layers scripts.

### Changed

- Scripts moved into the `scripts/` folder.

### Removed

- Cel Properties script.

## 2019-10-22

### Added

- First three scripts.
