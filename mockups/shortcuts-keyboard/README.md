# Aseprite Shortcuts mockup

A picture, not an app: KeyboardKit's keyboard drawn in Aseprite's look, with the shortcuts in effect on this Mac.
`./make.sh` redraws it from the current shortcuts.

- `shortcuts.py` works out the shortcuts: Aseprite's defaults, then extensions, then `user.aseprite-keys`. It only reads them.
- `draw.lua` draws the window in Aseprite's batch mode.

White keys do something on their own, gray ones only with a modifier or not at all. The Context menu, buttons and search are only drawn.

Theme art by David Capello and Ilija Melentijevic, with custom icons by Nicolas Desilets, and the Aseprite font by David Capello,
all used under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The picture arranges and recolors parts of them.
