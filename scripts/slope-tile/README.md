# Slope Tile

Turns a flat terrain tile into a sloped one for side-view games, the stair-step way: the
selection is cut into vertical strips (steps), and each strip moves 1 px further than the
one before it. The slope can be straight, convex or concave.

On a 16 × 16 tile with 4 steps, the strips are 4 px wide and move 1, 2, 3 and 4 px.

## Use

1. Select the flat tile with the rectangle marquee.
   For **Up and down**, select two flat tiles side by side (e.g. 32 × 16).
2. File > Scripts > Slope Tile.
3. Pick the options and press OK. It's one undo step.

| Option | What it does |
| --- | --- |
| Direction: Up / Down | Up rises left to right; Down falls left to right. |
| Shape | **Straight** (default) has steps of equal width. **Convex** bulges up: rounded hilltops. **Concave** dips in: valleys, bowls and pointed peaks. Curves use narrow steps where they're steep and wide ones where they're gentle, and end at the same height as a straight slope. |
| Up and down | Treats the selection as two tiles: the left half slopes the chosen way, the right half is its mirror. Up makes a hill, Down makes a dip, so the two tiles meet cleanly. |
| Steps | How many strips to cut each tile into. Default 4. Any tile size works; widths that don't divide evenly get strips that differ by 1 px. |
| Rise per step (px) | How far each step moves past the last. Default 1. |
| Keep inside the selection | On (default): pixels pushed past the selection edge are dropped, so neighboring tiles are never touched. Off: they're drawn outside the selection. |

The dialog previews the result with your own pixels as you change options, along with the
step widths and how far they move. More steps make smoother curves; with nearly as many
steps as columns, the steep parts jump several steps at once.

The options you last pressed OK with come back next time. To keep them after Aseprite
quits, the script saves `slope-tile.json` in Aseprite's settings folder, and Aseprite asks
permission for that. Tick "Give full trust to this script" to be asked only once. If you
refuse, the options last until you quit.

Moving a strip leaves a gap at the other end (at the bottom for an up slope). Fill it the
way you normally would, e.g. with the paint bucket.

Works on the active layer and frame, in RGB, grayscale and indexed modes. Tilemap layers
aren't supported; use a regular layer.

## Command line

With no UI, the script slopes the whole sprite (or a region given with x/y/width/height):

```bash
aseprite -b flat.png --script-param steps=4 --script-param direction=up --script "Slope Tile.lua" --save-as sloped.png
```

Params: `steps`, `rise`, `direction` (`up`/`down`),
`shape` (`straight`/`convex`/`concave`), `both` (`true`/`false`),
`clip` (`true`/`false`, default `true`), `x`, `y`, `width`, `height`.

## Tests

```bash
scripts/slope-tile/tests/run.sh
```
