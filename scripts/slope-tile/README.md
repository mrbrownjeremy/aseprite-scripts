# Slope Tile

Builds a slope out of one flat terrain tile for side-view games, the stair-step way. Pick
the kind of slope, then how many tiles long it should be. The tile repeats to the right and
its columns move up or down in 1 px steps. On steep slopes it's curved around the slope
instead, so the ground doesn't get thin.

With a 16 x 16 tile, a Gentle slope 3 tiles long is 48 px wide and 12 px tall.

## Use

1. Select one flat tile with the rectangle marquee.
2. File > Scripts > Slope Tile.
3. Pick the options and press OK. It's one undo step.

The slope starts at the selected tile and runs to the right, replacing anything in that
tile's rows. The dialog says so when there's art in the way.

| Option | What it does |
| --- | --- |
| Direction | **Up** rises left to right, **Down** falls left to right. **Hill** goes up and then mirrors back down; **Valley** goes down and then back up. |
| Shape | Buttons with a small drawing of each shape, in the direction you picked. **Straight** (default) is an even stair. **Convex** bulges up: rounded hilltops. **Concave** dips in: bowls and pointed peaks. Curves end at the same height as a straight slope. |
| Steepness | Buttons drawn with the shape you picked. How far across the slope goes for each pixel up: **Steep** 1 (45 degrees), **Medium** 2, **Gentle** 4 (default), **Very gentle** 8. For curves it's the average. |
| Length (tiles) | How many tiles wide the whole slope is, hills and valleys included. Default 1, which stays inside the selected tile's width. A longer slope keeps its steepness, so it also gets taller. Type it or use the arrows. |
| Keep even on steep slopes | On (default): the tile is curved around the slope, so the ground stays as thick as in the flat tile. Off: columns only move up or down, which leaves the ground thinner the steeper it gets (about 70% as thick at 45 degrees). Slopes no steeper than 1 in 4 look the same either way. |
| Keep inside selection height | Off (default): strips move freely above or below the tile's rows. On: pixels pushed past them are dropped, so tiles above and below are never touched. |
| Fill under the slope | Off (default): the gap a raised strip leaves beneath it stays empty. On: each column's bottom pixel is carried down to a flat base, for a solid hill or ramp. Only empty pixels are filled, and only under tiles that reach their bottom row. Best with a plain bottom row; a textured one makes vertical streaks. |
| Grow to fit the slope | Off (default): the canvas stays as it is. What runs past the edge is kept on the layer but hidden (a background layer can't keep it). On: the canvas gets bigger to show it all. |

The dialog previews the result with your own pixels as you change options, along with its
size.

### All to New File

Press **All to New File** instead of OK to see everything at once. It leaves your sprite
alone and opens a new, unsaved file with a copy of the flat tile and all 48 slopes made from
it: every direction, shape and steepness.

- The length, Keep even, Keep inside and Fill settings from the dialog apply to all of them.
  Direction, Shape, Steepness and Grow are ignored.
- Each steepness has two rows, steepest first: three ups and three downs, then three hills
  and three valleys. Each three are straight, convex, concave.
- Slopes are one tile apart and stand on the tile grid.
- Saving suggests `<your file>-slopes.aseprite`, next to the original.
- The sheet can be up to 4096 px wide. For a 16 px tile that's a length of 41.

The options you last pressed OK or All to New File with come back next time. To keep them after Aseprite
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
aseprite -b flat.png --script-param direction=hill --script-param length=4 --script "Slope Tile.lua" --save-as sloped.png
```

Params: `direction` (`up`/`down`/`hill`/`valley`), `shape` (`straight`/`convex`/`concave`),
`steepness` (`steep`/`medium`/`gentle`/`verygentle`, default `gentle`), `length` (in tiles,
default 1), `even` (`true`/`false`, default `true`: even thickness), `clip` (`true`/`false`, default `false`: keep inside the height), `fill`
(`true`/`false`, default `false`), `grow` (`true`/`false`, default `true`), `x`, `y`,
`width`, `height`.

Add `sheet=options.png` to write all 48 slopes to that file instead (`direction`, `shape`,
`steepness` and `grow` are then ignored):

```bash
aseprite -b flat.png --script-param length=4 --script-param sheet=options.png --script "Slope Tile.lua"
```

## Tests

```bash
scripts/slope-tile/tests/run.sh
```
