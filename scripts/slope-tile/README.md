# Slope Tile

Turns a flat terrain tile into a sloped one for side-view games, the stair-step way: the
selection is cut into vertical strips (steps), and each strip moves 1 px further than the
one before it.

On a 16 × 16 tile with 4 steps, the strips are 4 px wide and move 1, 2, 3 and 4 px.

## Use

1. Select the flat tile with the rectangle marquee.
   For **Up and down**, select two flat tiles side by side (e.g. 32 × 16).
2. File > Scripts > Aseprite Scripts (repo) > Slope Tile.
3. Pick the options and press OK. It's one undo step.

| Option | What it does |
| --- | --- |
| Slope: Up / Down | Up rises left to right; Down falls left to right. |
| Up and down | Treats the selection as two tiles: the left half slopes the chosen way, the right half is its mirror. Up makes a hill, Down makes a dip, so the two tiles meet cleanly. |
| Steps | How many strips to cut each tile into. Default 4. Any tile size works; widths that don't divide evenly get strips that differ by 1 px. |
| Rise per step (px) | How far each step moves past the last. Default 1. |
| Keep inside the selection | On (default): pixels pushed past the selection edge are dropped, so neighboring tiles are never touched. Off: they're drawn outside the selection. |

The dialog shows the strip width and how far the steps move before you press OK.

Moving a strip leaves a gap at the other end (at the bottom for an up slope). Fill it the
way you normally would, e.g. with the paint bucket.

Works on the active layer and frame, in RGB, grayscale and indexed modes. Tilemap layers
aren't supported; use a regular layer.

## Command line

With no UI, the script slopes the whole sprite (or a region given with x/y/width/height):

```bash
aseprite -b flat.png --script-param steps=4 --script-param direction=up --script "Slope Tile.lua" --save-as sloped.png
```

Params: `steps`, `rise`, `direction` (`up`/`down`), `both` (`true`/`false`),
`clip` (`true`/`false`, default `true`), `x`, `y`, `width`, `height`.

## Tests

```bash
scripts/slope-tile/tests/run.sh
```
