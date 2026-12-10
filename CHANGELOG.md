# Changelog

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
