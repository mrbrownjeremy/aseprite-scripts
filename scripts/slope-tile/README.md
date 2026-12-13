# Slope Tile

Builds a slope out of one flat terrain tile for side-view games, the stair-step way: the
tile repeats to the right for as long as the slope needs, is cut into vertical strips
(steps), and each strip moves 1 px further than the one before it. Slopes can be straight,
convex or concave.

With a 16 x 16 tile, 12 steps that are 4 px wide make a slope 3 tiles long and 12 px tall.

## Use

1. Select one flat tile with the rectangle marquee.
2. File > Scripts > Slope Tile.
3. Pick the options and press OK. It's one undo step.

The slope starts at the selected tile and runs to the right, replacing anything in that
tile's rows. The dialog says so when there's art in the way.

| Option | What it does |
| --- | --- |
| Direction | **Up** rises left to right, **Down** falls left to right, **Both** goes up and then mirrors back down to make a hill, twice as long. For a dip, use Both with a negative rise. |
| Shape | **Straight** (default) has steps of equal width. **Convex** bulges up: rounded hilltops. **Concave** dips in: valleys, bowls and pointed peaks. Curves use narrow steps where they're steep and wide ones where they're gentle, and end at the same height as a straight slope. |
| Length | **Whole tiles** (default) uses as many tiles as the steps need, widening the steps to fill the last one. **Exact steps** is steps x step width, wherever that ends. **Fit the selection** squeezes the steps into what's selected, for sloping art that's already as long as you want. |
| Steps | How many steps the slope has (each side, for Both). Default 4. |
| Step width (px) | How wide each step is. Default 4. Not used by Fit the selection. |
| Rise per step (px) | How far each step moves past the last. Default 1. Negative turns the slope over. |
| Keep inside selection height | Off (default): strips move freely above or below the tile's rows. On: pixels pushed past them are dropped, so tiles above and below are never touched. |
| Fill under the slope | Off (default): the gap a raised strip leaves beneath it stays empty. On: each column's bottom pixel is carried down to a flat base, for a solid hill or ramp. Only empty pixels are filled, and only under tiles that reach their bottom row. Best with a plain bottom row; a textured one makes vertical streaks. |
| Grow to fit the slope | Off (default): the canvas stays as it is. What runs past the edge is kept on the layer but hidden (a background layer can't keep it). On: the canvas gets bigger to show it all. |

The dialog previews the result with your own pixels as you change options, along with the
length, step widths and how far they move. More steps make smoother curves; with nearly as many
steps as columns, the steep parts jump several steps at once.

The options you last pressed OK with come back next time. To keep them after Aseprite
quits, the script saves `slope-tile.json` in Aseprite's settings folder, and Aseprite asks
permission for that. Tick "Give full trust to this script" to be asked only once. If you
refuse, the options last until you quit.

Raising a strip leaves a gap beneath it. Turn on **Fill under the slope**, or fill it the
way you normally would, e.g. with the paint bucket.

Works on the active layer and frame, in RGB, grayscale and indexed modes. Tilemap layers
aren't supported; use a regular layer.

## Command line

With no UI, the script uses the whole sprite as the tile (or a region given with
x/y/width/height):

```bash
aseprite -b flat.png --script-param steps=8 --script-param direction=both --script-param length=tiles --script "Slope Tile.lua" --save-as sloped.png
```

Params: `steps`, `stepwidth`, `rise`, `direction` (`up`/`down`/`both`),
`shape` (`straight`/`convex`/`concave`), `length` (`fit`/`tiles`/`exact`, default `fit`),
`clip` (`true`/`false`, default `false`: keep inside the height), `fill` (`true`/`false`, default `false`),
`grow` (`true`/`false`, default `true` unless `length` is `fit`), `x`, `y`, `width`, `height`.

## Tests

```bash
scripts/slope-tile/tests/run.sh
```
