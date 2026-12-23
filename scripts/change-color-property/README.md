# Change Color Property

A small window with one row of color swatches: red, orange, yellow, green, blue, violet,
and a slashed box for none. Clicking a swatch sets the timeline color of the selected
layers or cels, or of the active cel when nothing is selected in the timeline. The
slashed box clears the color. Each click is one undo step.

While the window is open, the swatches matching the selection's current colors look
pressed in (several, if the selected items have different colors), and the window's
title says what a click will change: "Color for 3 layers", "Color for 1 cel", or
"Color for empty cel" on an empty cel. It follows the timeline as you click around and select.

The window stays open while you work (it doesn't block the sprite), so you can select
other layers or cels and click again.

## Use

File → Scripts → Change Color Property. To open it with a key, give it a shortcut in
Edit → Keyboard Shortcuts. Running it again while
the window is open closes the window, so one shortcut opens and closes it.

The window opens where you last left it, even after restarting Aseprite. The position is
kept in `change-color-property-position.txt` in Aseprite's settings folder. The first time,
Aseprite may ask whether the script may open that file; choose `Give Script Full Access`
so it doesn't ask again. If the main window has gotten smaller (after switching displays,
say), the window moves back inside it, both when it opens and while it's open.

The script needs Aseprite's window; it does nothing from the command line.
