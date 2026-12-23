# Color and Opacity Strip

[Change Color Property](../change-color-property/) and the
[Layer Opacity](../../plugins/src/Layer%20Opacity/) window in one long, single-row window.

- **Left: color.** Red, orange, yellow, green, blue, violet, and a slashed box for none.
  Clicking one sets the timeline color of the selected layers or cels, or of the active cel
  when nothing is selected. Each click is one undo step.
- **Right: opacity for non-active layers.** `0 1 2 3 F` set 0, 32, 64, 128 and 255 (full).
  This is Aseprite's own setting (Edit → Preferences → Experimental), so it isn't part of
  undo. The Preview window's opacity is left alone.

Swatches matching the selection's colors, and the button matching the current opacity, look
pressed in. The title says what a color click will change, e.g. "Color for 3 layers".

## Use

File → Scripts → Color and Opacity Strip. Running it again closes it, so one shortcut (set in
Edit → Keyboard Shortcuts) opens and closes it. The window stays open while you work.

It works on its own; the Layer Opacity extension isn't needed. If you also use that
extension's Switch command, it goes back to the last low value it saw itself, which may not be
the one last picked in the strip.

The window opens where you last left it, and moves back inside Aseprite's main window if that
has gotten smaller (after switching displays, say), also while it's open. The position is kept
in `color-opacity-strip-position.txt` in Aseprite's settings folder. The first time, Aseprite
may ask whether the script may open that file; choose `Give Script Full Access` so it doesn't
ask again.

The script needs Aseprite's window; it does nothing from the command line.
