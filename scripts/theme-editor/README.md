# Theme Editor

Edit the current theme's icons and frames (its `sheet.png`) with a live preview of the
interface, then save the result as your own theme and switch to it.

Aseprite already does part of this by itself: when you open a theme's `sheet.png`, each
part of the theme (an icon, a button frame, a tab) is loaded as a named slice, and when you
save, moved or resized slices are written back to the theme's `theme.xml`. Theme Editor
adds a preview, a safe copy and a way to load the result.

## Use

1. File > Scripts > Theme Editor. A small window opens with a preview of the interface.
2. **Edit Current** opens the sheet of the theme you're using now. Aseprite's built-in
   themes are never changed: for those you're asked for a name first and get your own copy.
3. Draw on the sheet. The preview redraws every time the sheet changes.
4. **Apply** saves the sheet and reloads the theme, so the real interface shows the change.

**Save as New...** copies whichever theme sheet is open into a new theme under a new name.
Later saves and Apply go to the new theme. Aseprite only finds new themes when it starts,
so restart it once after making one; Apply says so and sets it as your theme for the
restart.

**Preview Image** puts the preview in a new sprite, at the window's zoom, without the
labels (Aseprite can't draw text into an image from a script without crashing).

The window follows the active sprite: switch to any theme's `sheet.png` (one with a
`theme.xml` next to it) and the preview shows that sheet.

| Option | What it does |
| --- | --- |
| Zoom | 1x, 2x (default) or 3x. Remembered, along with where the window was. |

## The preview

A mock Aseprite window built only from the sheet's parts and the theme's colors: menu
bar, tabs, color bar, tools, an editor with a sprite, a dialog (check box, radio buttons,
text field, slider, buttons), the timeline (eye, padlock, continuous and group icons,
keyframes, frame numbers, the focused cel) and the status bar with the play buttons.

It draws about 70 of the sheet's 345 parts. When you edit a part it doesn't draw, the window
says so under the theme name ("Not in preview: timeline_none"), so an unchanged preview
isn't mistaken for a stuck one. Apply shows those parts in the real interface. It doesn't use the
theme's styles, so spacing can differ a little from the real thing; Apply shows the real
interface.

## Where things go

- New themes are extension folders in Aseprite's settings:
  `~/Library/Application Support/Aseprite/extensions/<name>/`, with `package.json`,
  `theme.xml`, `sheet.png`, `sheet.aseprite-data` and the license. The source theme's
  credits and license are kept in `package.json`.
- The zoom and window position are kept in `theme-editor.txt` in the same settings folder.
- Aseprite may ask once before letting the script read and write those files.

## Command line

```
aseprite -b --script-param sheet=path/to/sheet.png --script-param out=preview.png \
  --script-param zoom=2 --script "Theme Editor.lua"
aseprite -b --script-param sheet=path/to/sheet.png --script-param name="My Theme" \
  --script "Theme Editor.lua"
```

The first draws the preview to a PNG (without text, which needs the interface). The second
saves the sheet as a new theme; add `--script-param extensions=folder` to put it somewhere
other than Aseprite's extensions folder.

## Tests

`tests/run.sh` runs headless on a temporary copy of the built-in theme: finding themes,
the preview, an edit showing up in it, and Save as New. The window and the live reload on
Apply need the interface and aren't covered.
