# Aseprite Scripts

Lua scripts for the pixel art and animation program [Aseprite](https://www.aseprite.org/).

| Script | What it does |
| --- | --- |
| [Change Color Property](scripts/change-color-property/) | A small window of color swatches that sets the timeline color of the selected layers or cels. |
| [Color and Opacity Strip](scripts/color-opacity-strip/) | Change Color Property's swatches and the Layer Opacity buttons in one long, single-row window. |
| [8-Bit Fade](scripts/eight-bit-fade/) | Fades the selected frame in from or out to black in stepped, console-style color levels, one new frame per step. |
| [Theme Editor](scripts/theme-editor/) | Edit the current theme's sheet with a live preview of the interface, then save it as your own theme and load it. |
| [Slope Tile](scripts/slope-tile/) | Builds a stair-stepped slope, straight or curved, from one flat terrain tile (up, down, hill or valley). |
| Align, Change Selection Color Property, Duplicate activeLayer, Duplicate and Link Cels, Fade In-Out, Move Cels, Move to Canvas Center, Scrolling, Shift Cels | Older single-file scripts in [scripts/](scripts/). |
| [Layer Opacity](plugins/src/Layer%20Opacity/) | Extension: a window and a switch for "Opacity for non-active layers", in the View menu. |
| [Reopen Files](plugins/src/Reopen%20Files/) | Extension: reopens the files that were open when you last quit Aseprite. |
| [Nudge](plugins/) | Extension (plugin). |

Newer scripts each have their own folder under `scripts/`, with a README describing the options.

## How to Install

You can download all the files in this repository as a zip here: <https://github.com/mrbrownjeremy/aseprite-scripts/archive/master.zip>

### Install Scripts

After you unzip the download, move the Lua files from the *scripts* folder (and from each
script's own folder, e.g. `scripts/slope-tile/Slope Tile.lua`) to your
[Aseprite user scripts folder](https://community.aseprite.org/t/locate-user-scripts-folder/2170)
(File → Scripts → Open Scripts Folder).

The next time you use Aseprite, or after File → Scripts → Rescan Scripts Folder, those
scripts will be available from **File → Scripts**.

On macOS, from a clone of this repo, `tools/link-scripts.sh` links the foldered scripts in
instead, so pulling updates them in place.

### Install Plugins

After you unzip the download, double click each .aseprite-extension file to install it.

Alternatively, you can import plugins using Aseprite:

1. open Aseprite's **Preferences** panel (Edit → Preferences)
2. click **Extensions** in the left pane of the Preferences panel
3. click **Add Extension**
4. navigate to where your .aseprite-extension file is saved, then click **OK**
5. click **Apply**
6. you're good to go!

## Creating Keyboard Shortcuts

You can use Aseprite's **Keyboard Shortcuts** interface (Edit → Keyboard Shortcuts) to create keybindings for each of these scripts and any custom commands a plugin may create.

## Aseprite docs

`docs/aseprite/api/` is a copy of the official
[Aseprite scripting API reference](https://github.com/aseprite/api) (MIT license, see
`docs/aseprite/api/LICENSE.txt`). `tools/update-docs.sh` refreshes it and also downloads
the scripting and command-line pages of the [Aseprite user guide](https://github.com/aseprite/docs)
locally (not committed).

## License

GPL-3.0, see [LICENSE](LICENSE). The vendored API docs in `docs/aseprite/api/` keep their
own MIT license.
