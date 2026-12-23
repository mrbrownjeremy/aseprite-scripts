# Layer Opacity

An Aseprite extension that puts **Opacity for non-active layers** (normally in Edit →
Preferences → Experimental) in a small window of buttons you can leave open next to your
sprite.

It adds two items to the **View** menu:

- **Non-active Layer Opacity...** opens the window: one row of buttons, **0 1 2 3 F**.
  They set the opacity to 0, 32, 64, 128 and 255; F is full, where other layers look normal.
  Changes show at once in every open sprite. The window stays open while you draw and
  reopens where you left it. Close it with its ✕. For any other value, use Preferences.
  If the main window has gotten smaller (after switching displays, say), the window moves
  back inside it, both when it opens and while it's open.
- **Switch Non-active Layer Opacity** flips between full (255, other layers look normal) and
  the last lower value you used (128 the first time).

Both can get a shortcut in Edit → Keyboard Shortcuts (search for "non-active").

It changes Aseprite's own setting, so the Preferences dialog shows the same number and the
value is kept when you quit.

## Install

In Aseprite: Edit → Preferences → Extensions → Add Extension, and pick
`plugins/Layer Opacity.aseprite-extension`. Double-clicking the file also works when
`.aseprite-extension` files open with Aseprite (with the Steam build they may open in
TextEdit instead). From Terminal, `open -a Aseprite "plugins/Layer Opacity.aseprite-extension"`
asks Aseprite to install it.

## Rebuild the package

```sh
cd "plugins/src/Layer Opacity"
rm -f "../../Layer Opacity.aseprite-extension"
zip "../../Layer Opacity.aseprite-extension" package.json "Layer Opacity.lua"
```

## Tests

`tests/run.sh` checks setting, clamping and switching headless, and puts your setting back
afterwards. The window itself needs the UI and isn't covered.
