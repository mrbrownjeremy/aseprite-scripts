# Theme Editor

Edit the current theme's icons and frames (its `sheet.png`) with a live preview of the
interface, then save the result as your own theme and switch to it.

Aseprite already does part of this by itself: when you open a theme's `sheet.png`, each
part of the theme (an icon, a button frame, a tab) is loaded as a named slice, and when you
save, moved or resized slices are written back to the theme's `theme.xml`. Theme Editor
adds a preview, a safe copy and a way to load the result.

## Use

1. `File → Scripts → Theme Editor`. The window opens on the sheet of the theme you're
   using now (when that's one of Aseprite's built-in themes, press **Edit Current** to
   make your own named copy first; built-in themes are never changed).
2. Pick a page of the preview with the radio buttons under the theme name. The first
   page is drawn as soon as the window opens, and switching pages is instant.
3. Draw on the sheet. The preview redraws after every change.
4. **Apply** saves the sheet and reloads the theme, so the real interface shows the change.

**Edit Current** opens the current theme's sheet again, or switches back to it.

Each button and page has a key, underlined in its name: **E** Edit Current, **S** Save
as New, **A** Apply, **P** Preview Image, and for the pages **T** Timeline, **L** Tools,
**C** Controls, **W** Window, **U** Cursors. The keys work while the Theme Editor window has focus (click
in it first); otherwise Aseprite takes them as its own shortcuts.

**Save as New...** copies whichever theme sheet is open into a new theme under a new name.
Later saves and Apply go to the new theme. Aseprite only finds new themes when it starts,
so restart it once after making one; Apply says so and sets it as your theme for the
restart.

**Preview Image** puts the shown page in a new sprite, at the interface's scale, without
the labels (Aseprite can't draw text into an image from a script without crashing).

The window follows the active sprite: switch to any theme's `sheet.png` (one with a
`theme.xml` next to it) and the preview shows that sheet. It remembers the page and where
the window was.

## The preview

Each page is a small scene built only from the sheet's parts and the theme's colors, drawn
at the interface's own scale so parts show at their real size. Between them, the pages
show every part of the sheet.

| Page | What's on it |
| --- | --- |
| Timeline | Tags, loop range, onion skin, frame numbers in each state, and layers in every state: visible, hidden, locked, discontinuous, open and closed groups, both as normal and as selected layers (so a hidden selected layer shows its active eye). Keyframes, empty cels, continuous and linked cels, the focused cel, the z-index mark, drop markers and the padding. |
| Tools | Every tool in the toolbar (pressed, hovered and the last buttons), and context bars: brush, inks, dynamics, gradients, selection modes, drop-pixel buttons, tile modes, symmetry, outline options, drop-down buttons in each state, and a selection with its handles and pivots. |
| Controls | A dialog with window buttons, buttons, check boxes and radio buttons in each state, fields, combo box arrows, sliders, file dialog buttons and field icons, plus a menu, a tooltip, a warning, every kind of scroll bar and color swatches. |
| Window | The notifications flag (normal and unread), tabs (home, modified, close on hover and pressed), two editors with their own tabs, the color bar, color mode icons, the home page's face, the Canvas Size anchors, the debugger's buttons and the status bar. |
| Cursors | Every mouse cursor on a checkered canvas. |

When you edit a part that's on a different page, the line under the preview says where
it is, for example `Not on this page: button_hot (Controls)`. The pages don't use the
theme's styles, so spacing can differ a little from the real thing; Apply shows the real
interface.

## Where things go

- New themes are extension folders in Aseprite's settings:
  `~/Library/Application Support/Aseprite/extensions/<name>/`, with `package.json`,
  `theme.xml`, `sheet.png`, `sheet.aseprite-data` and the license. The source theme's
  credits and license are kept in `package.json`.
- The page and window position are kept in `theme-editor.txt` in the same settings folder.
- Aseprite may ask once before letting the script read and write those files.

## Command line

```
aseprite -b --script-param sheet=path/to/sheet.png --script-param out=preview.png \
  --script-param page=timeline --script-param zoom=2 --script "Theme Editor.lua"
aseprite -b --script-param sheet=path/to/sheet.png --script-param name="My Theme" \
  --script "Theme Editor.lua"
```

The first draws one page of the preview to a PNG (`timeline`, `tools`, `controls`,
`window` or `cursors`; without text, which needs the interface). The second
saves the sheet as a new theme; add `--script-param extensions=folder` to put it somewhere
other than Aseprite's extensions folder.

## Tests

`tests/run.sh` runs headless on a temporary copy of the built-in theme: finding themes,
every page, that the pages show every part, an edit showing up, and Save as New. The window and the live reload on
Apply need the interface and aren't covered.
