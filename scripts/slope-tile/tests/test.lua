-- Headless tests for Slope Tile. Run with:
--   scripts/slope-tile/tests/run.sh
-- Each case builds a "flat" tile (solid from row `ground` down), slopes it and
-- checks where the top surface of every column ended up.

SLOPE_TILE_AS_LIBRARY = true
local dir = app.params.dir
local M = dofile(dir .. "/../Slope Tile.lua")

local failures = 0
local function check(name, cond, msg)
  if not cond then
    failures = failures + 1
    print("FAIL " .. name .. ": " .. msg)
  end
end

local SOLID = app.pixelColor.rgba(90, 160, 60, 255)

local function flatSprite(w, h, ground)
  local s = Sprite(w, h, ColorMode.RGB)
  local img = Image(w, h, ColorMode.RGB)
  for y = ground, h - 1 do
    for x = 0, w - 1 do img:drawPixel(x, y, SOLID) end
  end
  s.cels[1].image = img
  return s
end

-- Top surface row and bottom-most solid row of column x.
local function column(s, x)
  local cel = s.cels[1]
  local top, bottom
  for y = 0, s.height - 1 do
    local ix, iy = x - cel.position.x, y - cel.position.y
    local v = 0
    if ix >= 0 and iy >= 0 and ix < cel.image.width and iy < cel.image.height then
      v = cel.image:getPixel(ix, iy)
    end
    if app.pixelColor.rgbaA(v) > 0 then
      top = top or y
      bottom = y
    end
  end
  return top, bottom
end

local function run(name, w, h, ground, opts, expectTop, expectBottom)
  local s = flatSprite(w, h, ground)
  M.apply(s, s.layers[1], s.frames[1], s.bounds, nil, opts)
  for x = 0, w - 1 do
    local top, bottom = column(s, x)
    check(name, top == expectTop(x),
      ("x=%d top %s, expected %s"):format(x, tostring(top), tostring(expectTop(x))))
    if expectBottom then
      check(name, bottom == expectBottom(x),
        ("x=%d bottom %s, expected %s"):format(x, tostring(bottom), tostring(expectBottom(x))))
    end
  end
  s:close()
end

-- Up: strip i (1-4) rises i px; bottom rows open up.
run("up 16", 16, 16, 8, { run = 4, dir = 1, both = false, clip = true },
  function(x) return 8 - (x // 4 + 1) end,
  function(x) return 15 - (x // 4 + 1) end)

-- Down: strip i sinks i px; with clip on, pixels past the bottom are dropped.
run("down 16", 16, 16, 8, { run = 4, dir = -1, both = false, clip = true },
  function(x) return 8 + (x // 4 + 1) end,
  function(x) return 15 end)

-- A hill 32 px wide: 1,2,3,4 then 4,3,2,1.
run("hill 32", 32, 16, 8, { run = 4, dir = 1, both = true, clip = true },
  function(x)
    local n = (x < 16) and (x // 4 + 1) or (4 - (x - 16) // 4)
    return 8 - n
  end)

-- A valley.
run("valley 32", 32, 16, 8, { run = 4, dir = -1, both = true, clip = true },
  function(x)
    local n = (x < 16) and (x // 4 + 1) or (4 - (x - 16) // 4)
    return 8 + n
  end)

-- A fully solid tile under an empty one. Clip on: nothing spills into the
-- empty tile above. Clip off: pixels land above the selection.
for _, clip in ipairs({ true, false }) do
  local s = flatSprite(16, 32, 16)
  local area = Rectangle(0, 16, 16, 16)
  M.apply(s, s.layers[1], s.frames[1], area, nil,
    { run = 4, dir = 1, both = false, clip = clip })
  for x = 0, 15 do
    local n = x // 4 + 1
    local top, bottom = column(s, x)
    local want = clip and 16 or (16 - n)
    check("clip " .. tostring(clip), top == want,
      ("x=%d top %s, expected %d"):format(x, tostring(top), want))
    check("clip " .. tostring(clip), bottom == 31 - n,
      ("x=%d bottom %s, expected %d"):format(x, tostring(bottom), 31 - n))
  end
  s:close()
end

-- Offsets as a string, for comparing whole profiles.
local function profile(w, opts)
  local o, out = M.columnOffsets(w, opts), {}
  for x = 0, w - 1 do out[#out + 1] = math.abs(o[x]) end
  return table.concat(out, " ")
end
local function checkProfile(name, w, opts, want)
  local got = profile(w, opts)
  check(name, got == want, "got " .. got .. ", expected " .. want)
end

-- Uneven widths: steps differ by at most 1 px, and the second half is a true mirror.
checkProfile("10 wide 1 in 4", 10, { run = 4, dir = 1 }, "1 1 1 1 1 2 2 2 2 2")
checkProfile("11 wide 1 in 3", 11, { run = 3, dir = 1 }, "1 1 1 1 2 2 2 3 3 3 3")
checkProfile("uneven hill", 20, { run = 3, dir = 1, both = true },
  "1 1 1 2 2 2 2 3 3 3 3 3 3 2 2 2 2 1 1 1")
checkProfile("steep", 6, { run = 1, dir = 1 }, "1 2 3 4 5 6")
checkProfile("narrower than a step", 3, { run = 8, dir = 1 }, "1 1 1")
checkProfile("one column hill", 1, { run = 1, dir = 1, both = true }, "1")

-- A straight slope is the same stair all along, however many tiles it spans: each
-- tile continues exactly where the last one stopped.
for _, run in ipairs({ 1, 2, 4, 8 }) do
  local o = M.columnOffsets(16 * 5, { run = run, dir = 1, shape = "straight" })
  for x = 0, 16 * 5 - 1 do
    check("repeats", o[x] == x // run + 1, ("run=%d x=%d got %d"):format(run, x, o[x]))
  end
end

-- Curves. Convex up is steep first, concave up is steep last; going down they swap.
local early, late = "1 1 2 2 2 3 3 3 4 4 4 4 4 4 4 4", "1 1 1 1 1 1 1 1 2 2 2 3 3 3 4 4"
checkProfile("convex up", 16, { run = 4, dir = 1, shape = "convex" }, early)
checkProfile("concave up", 16, { run = 4, dir = 1, shape = "concave" }, late)
checkProfile("convex down", 16, { run = 4, dir = -1, shape = "convex" }, late)
checkProfile("concave down", 16, { run = 4, dir = -1, shape = "concave" }, early)

-- Curves end where the straight slope does and never turn back, at any size.
for _, shape in ipairs({ "convex", "concave" }) do
  for _, dir in ipairs({ 1, -1 }) do
    for w = 2, 40 do
      for run = 1, 8 do
        local opts = { run = run, dir = dir, shape = shape }
        local o = M.columnOffsets(w, opts)
        check("curve end", o[w - 1] == M.slopeHeight(w, opts) * dir, ("w=%d run=%d"):format(w, run))
        for x = 1, w - 1 do
          check("curve order", o[x] * dir >= o[x - 1] * dir, ("w=%d run=%d x=%d"):format(w, run, x))
        end
      end
    end
  end
end

-- The preview shows exactly what OK produces, in every color mode.
for _, mode in ipairs({ ColorMode.RGB, ColorMode.GRAY, ColorMode.INDEXED }) do
  for _, clip in ipairs({ true, false }) do
    local s = Sprite(16, 24, mode)
    local value = 3
    if mode == ColorMode.RGB then value = SOLID
    elseif mode == ColorMode.GRAY then value = app.pixelColor.graya(120, 255)
    else
      local pal = Palette(8)
      pal:setColor(3, Color(200, 100, 50))
      s:setPalette(pal)
    end
    local img = Image(16, 10, mode)
    for y = 0, 9 do for x = 0, 15 do img:drawPixel(x, y, value) end end
    s:newCel(s.layers[1], 1, img, Point(0, 10))
    local opts = { run = 4, dir = 1, shape = "convex", clip = clip, even = true }
    local area = Rectangle(0, 8, 16, 12)
    local base = M.rgbCopy(s, s.layers[1], s.frames[1], s.bounds)
    local shown = M.preview(base, s.bounds, s.layers[1], area, nil, opts)
    M.apply(s, s.layers[1], s.frames[1], area, nil, opts)
    local result = M.rgbCopy(s, s.layers[1], s.frames[1], s.bounds)
    check("preview", not shown:isEmpty() and shown:isEqual(result),
      "differs from the result, mode " .. tostring(mode) .. " clip " .. tostring(clip))
    s:close()
  end
end

-- Length and height for one 16 px tile. The length is the whole slope's, hill or not.
local function size(direction, steepness, length)
  local opts = M.options({ direction = direction, steepness = steepness, length = length })
  local w = M.slopeWidth(16, opts)
  return w .. " x " .. M.slopeHeight(w, opts)
end
for _, case in ipairs({
  { "up", "steep", 2, "32 x 32" }, { "up", "medium", 2, "32 x 16" },
  { "down", "gentle", 3, "48 x 12" }, { "up", "verygentle", 1, "16 x 2" },
  { "hill", "gentle", 1, "16 x 2" }, { "hill", "steep", 4, "64 x 32" },
  { "valley", "medium", 3, "48 x 12" },
}) do
  local got = size(case[1], case[2], case[3])
  check("size", got == case[4], case[1] .. " " .. case[2] .. " got " .. got .. ", expected " .. case[4])
end

-- One 16 x 16 tile becomes a longer slope: every column is the matching tile
-- column, moved. Pixels past the canvas survive, or the canvas grows for them.
local function rainbow()
  local s = Sprite(16, 16, ColorMode.RGB)
  local img = Image(16, 16, ColorMode.RGB)
  for y = 4, 15 do for x = 0, 15 do
    img:drawPixel(x, y, app.pixelColor.rgba(x * 10 + 5, y * 10, 50, 255))
  end end
  s.cels[1].image = img
  return s, img
end
for _, case in ipairs({
  { direction = "up", steepness = "gentle", length = 3, w = 48, h = 24, top = 8 },
  { direction = "down", steepness = "gentle", length = 3, w = 48, h = 28, top = 0 },
  { direction = "hill", steepness = "gentle", length = 3, w = 48, h = 18, top = 2 },
  { direction = "valley", steepness = "medium", length = 2, w = 32, h = 24, top = 0 },
}) do
  for _, masked in ipairs({ true, false }) do
    case.shape, case.clip, case.grow = "straight", false, true
    local opts = M.options(case)
    local s, flat = rainbow()
    if masked then s.selection = Selection(s.bounds) end
    M.apply(s, s.layers[1], s.frames[1], s.bounds, masked and s.selection or nil, opts)
    local name = case.direction .. (masked and " masked" or "")
    check(name, s.width == case.w and s.height == case.h,
      ("canvas %d x %d, expected %d x %d"):format(s.width, s.height, case.w, case.h))
    local got = M.rgbCopy(s, s.layers[1], s.frames[1], s.bounds)
    local want = Image(case.w, case.h, ColorMode.RGB)
    local o = M.columnOffsets(case.w, opts)
    for x = 0, case.w - 1 do
      for y = 4, 15 do
        want:drawPixel(x, y + case.top - o[x], flat:getPixel(x % 16, y))
      end
    end
    check(name, got:isEqual(want), "pixels differ")
    s:close()
  end
end
do
  local s = rainbow()
  local opts = M.options({ direction = "up", steepness = "gentle", length = 2 })
  M.apply(s, s.layers[1], s.frames[1], s.bounds, nil, opts)
  check("no grow", s.width == 16 and s.height == 16, "canvas changed")
  check("no grow", s.cels[1].bounds.width == 32, "pixels past the canvas were lost")
  s:close()
end

-- Art already to the right is replaced, but only as far as the slope goes.
do
  local s = flatSprite(48, 16, 2)
  M.apply(s, s.layers[1], s.frames[1], Rectangle(0, 0, 16, 16), nil,
    M.options({ direction = "down", steepness = "gentle", length = 2 }))
  check("replace", column(s, 31) == 10 and column(s, 32) == 2, "wrong columns")
  s:close()
end

-- Filling the gap: solid down to a flat base, in the color of each column's bottom row.
for _, direction in ipairs({ "up", "down", "hill", "valley" }) do
  local s, flat = rainbow()
  local opts = M.options({ direction = direction, steepness = "medium", length = 3,
    fill = true, grow = true })
  M.apply(s, s.layers[1], s.frames[1], s.bounds, nil, opts)
  local got = M.rgbCopy(s, s.layers[1], s.frames[1], s.bounds)
  for x = 0, s.width - 1 do
    local top, bottom = column(s, x)
    check("fill " .. direction, bottom == s.height - 1, ("x=%d stops at %s"):format(x, tostring(bottom)))
    check("fill " .. direction, got:getPixel(x, s.height - 1) == flat:getPixel(x % 16, 15),
      ("x=%d wrong color"):format(x))
    for y = top, bottom do
      check("fill " .. direction, app.pixelColor.rgbaA(got:getPixel(x, y)) > 0, ("hole at %d,%d"):format(x, y))
    end
  end
  s:close()
end

-- Nothing to fill under a tile that doesn't reach its bottom row.
do
  local s = Sprite(16, 16, ColorMode.RGB)
  local img = Image(16, 16, ColorMode.RGB)
  for x = 0, 15 do img:drawPixel(x, 8, SOLID) end
  s.cels[1].image = img
  M.apply(s, s.layers[1], s.frames[1], s.bounds, nil,
    M.options({ direction = "up", steepness = "gentle", length = 1, fill = true }))
  local top, bottom = column(s, 15)
  check("fill floating", top == 4 and bottom == 4, "filled under a floating tile")
  s:close()
end

-- Even thickness: a band `T` px thick stays that thick across the slope, where moving
-- columns alone would leave it thinner the steeper it gets.
local BAND, BODY = app.pixelColor.rgba(200, 100, 50, 255), app.pixelColor.rgba(20, 30, 60, 255)
local function banded(opts, T)
  local s = Sprite(16, 24, ColorMode.RGB)
  local img = Image(16, 24, ColorMode.RGB)
  for y = 4, 23 do for x = 0, 15 do img:drawPixel(x, y, y < 4 + T and BAND or BODY) end end
  s.cels[1].image = img
  M.apply(s, s.layers[1], s.frames[1], s.bounds, nil, opts)
  local out = M.rgbCopy(s, s.layers[1], s.frames[1], s.bounds)
  s:close()
  return out
end
local function bandHeight(img, x)
  local n = 0
  for y = 0, img.height - 1 do if img:getPixel(x, y) == BAND then n = n + 1 end end
  return n
end
for _, direction in ipairs({ "up", "down" }) do
  for _, even in ipairs({ true, false }) do
    local img = banded(M.options({ direction = direction, shape = "straight", steepness = "steep",
      length = 4, fill = true, grow = true, even = even }), 8)
    -- 8 px across a 45 degree slope is 8 * sqrt(2) = 11.3 px straight down.
    for x = 16, 47 do
      local n = bandHeight(img, x)
      check("even " .. direction, even and (n == 11 or n == 12) or n == 8,
        ("even=%s x=%d band is %d px tall"):format(tostring(even), x, n))
    end
  end
end

-- Curving the tile leaves no holes, keeps hills the same size, and starts and
-- ends as deep as the flat tile beside it.
for _, direction in ipairs({ "up", "down", "hill", "valley" }) do
  for _, shape in ipairs(M.SHAPES) do
    for _, length in ipairs({ 1, 3, 6 }) do
      local picked = { direction = direction, shape = shape, steepness = "steep", length = length,
        fill = true, grow = true, even = true }
      local name = ("curved %s %s %d"):format(shape, direction, length)
      local img = banded(M.options(picked), 8)
      picked.even = false
      local plain = banded(M.options(picked), 8)
      check(name, img.width == plain.width and math.abs(img.height - plain.height) <= 1,
        ("%d x %d, moved columns give %d x %d"):format(img.width, img.height, plain.width, plain.height))
      for x = 0, img.width - 1 do
        local started, holes = false, 0
        for y = 0, img.height - 1 do
          local solid = app.pixelColor.rgbaA(img:getPixel(x, y)) > 0
          if started and not solid then holes = holes + 1 end
          started = started or solid
        end
        check(name, started and holes == 0, ("x=%d has %d holes"):format(x, holes))
      end
    end
  end
end
do
  local img = banded(M.options({ direction = "hill", shape = "convex", steepness = "steep",
    length = 6, fill = true, grow = true, even = true }), 8)
  check("curved ends", math.abs(bandHeight(img, 0) - 8) <= 1
    and math.abs(bandHeight(img, img.width - 1) - 8) <= 1, "doesn't meet the flat tile")
end

-- Slopes up to 1 in 4 are nearly even already, so they keep their plain steps.
check("plain gentle", not M.isCurved({ even = true, run = 4, shape = "straight" })
  and not M.isCurved({ even = true, run = 8, shape = "convex" })
  and M.isCurved({ even = true, run = 4, shape = "convex" })
  and M.isCurved({ even = true, run = 2, shape = "straight" })
  and not M.isCurved({ run = 1, shape = "convex" }), "wrong slopes curved")

-- The fill leaves existing art below alone.
do
  local s = flatSprite(16, 32, 0)
  local other = app.pixelColor.rgba(1, 2, 3, 255)
  local img = s.cels[1].image:clone()
  for x = 0, 15 do img:drawPixel(x, 19, other) end
  s.cels[1].image = img
  M.apply(s, s.layers[1], s.frames[1], Rectangle(0, 0, 16, 16), nil,
    M.options({ direction = "down", steepness = "gentle", length = 1, fill = true }))
  check("fill keeps art", s.cels[1].image:getPixel(0, 19) == other, "art below was painted over")
  s:close()
end

-- Background layers stay the size of the canvas.
for _, grow in ipairs({ true, false }) do
  local s = flatSprite(16, 16, 0)
  app.command.BackgroundFromLayer()
  M.apply(s, s.layers[1], s.frames[1], s.bounds, nil,
    M.options({ direction = "up", steepness = "gentle", length = 2, grow = grow }))
  check("background", s.layers[1].isBackground and s.width == (grow and 32 or 16)
    and s.cels[1].bounds == s.bounds, "cel and canvas differ")
  s:close()
end

-- The sheet: every kind of slope once, on its own patch, looking just like the slope
-- made one at a time, in the sprite's own color mode, with the sprite left alone.
for _, mode in ipairs({ ColorMode.RGB, ColorMode.GRAY, ColorMode.INDEXED }) do
  for _, clip in ipairs({ false, true }) do
    local name = "sheet mode " .. mode .. (clip and " clip" or "")
    local s = Sprite(24, 20, mode)
    if mode == ColorMode.INDEXED then s.transparentColor = 3 end
    local tile = Image(24, 20, mode)
    tile:clear(mode == ColorMode.INDEXED and 3 or 0)
    local colors = mode == ColorMode.RGB and { SOLID, app.pixelColor.rgba(9, 9, 9, 255) }
      or mode == ColorMode.GRAY and { app.pixelColor.graya(90, 255), app.pixelColor.graya(9, 255) }
      or { 0, 5 }
    for y = 7, 19 do
      for x = 0, 23 do tile:drawPixel(x, y, colors[(x * y) % 3 == 0 and 2 or 1]) end
    end
    s.cels[1].image = tile
    local before = s.cels[1].image:clone()
    local area = Rectangle(4, 4, 16, 16)
    local settings = { length = 3, even = true, clip = clip, fill = true }
    local sheet = M.makeSheet(s, s.layers[1], s.frames[1], area, Selection(area), settings)
    local layout = M.sheetLayout(16, 16, settings)
    check(name, #layout.slopes == 48, "expected 48 slopes, got " .. #layout.slopes)
    check(name, sheet.colorMode == mode and sheet.width == layout.width
      and sheet.height == layout.height, "wrong mode or size")
    check(name, mode ~= ColorMode.INDEXED or sheet.transparentColor == 3, "transparent color lost")
    check(name, s.cels[1].image:isEqual(before) and s.width == 24, "changed the sprite")
    local seen, patches = {}, {}
    for _, slope in ipairs(layout.slopes) do
      local kind = slope.direction .. " " .. slope.shape .. " " .. slope.steepness
      check(name, not seen[kind], kind .. " is there twice")
      seen[kind] = true
      local rect = M.footprint(slope.area, slope.opts)
      check(name, sheet.bounds:contains(rect), kind .. " runs off the sheet")
      for _, other in ipairs(patches) do
        check(name, not rect:intersects(other), kind .. " overlaps another")
      end
      patches[#patches + 1] = rect
      local from = M.footprint(area, slope.opts)
      local alone = M.preview(M.rgbCopy(s, s.layers[1], s.frames[1], from), from, s.layers[1],
        area, nil, slope.opts)
      local got = M.rgbCopy(sheet, sheet.layers[1], sheet.frames[1], rect)
      check(name, got:isEqual(alone), kind .. " differs from the single slope")
    end
    sheet:close()
    s:close()
  end
end

-- An indexed background can use the transparent color as a normal one.
do
  local s = Sprite(16, 16, ColorMode.INDEXED)
  app.command.BackgroundFromLayer()
  s.cels[1].image:clear(0)
  local sheet = M.makeSheet(s, s.layers[1], s.frames[1], s.bounds, nil,
    { length = 1, even = true, clip = false, fill = false })
  local v = sheet.cels[1].image:getPixel(16, 16)
  check("sheet background", sheet.colorMode == ColorMode.RGB and app.pixelColor.rgbaA(v) == 255,
    "the tile came out see-through")
  sheet:close()
  s:close()
end

check("sheet limit", not M.sheetProblem(16, { length = 41 })
  and M.sheetProblem(16, { length = 42 }):find("41 tiles", 1, true)
  and M.sheetProblem(16, { length = 0 }) and M.sheetProblem(2000, { length = 1 }), "wrong limit")

-- Button icons: an unbroken line, one pixel per row step, inside the box.
for _, direction in ipairs(M.DIRECTIONS) do
  for _, shape in ipairs(M.SHAPES) do
    for _, steepness in ipairs(M.STEEPNESS) do
      local kind = "icon " .. direction .. " " .. shape .. " " .. steepness
      local px, rows = M.iconPixels(16, M.options{ direction = direction, shape = shape,
        steepness = steepness, length = 1 }), {}
      for _, p in ipairs(px) do
        check(kind, p[1] >= 0 and p[1] < 16 and p[2] >= 0 and p[2] < 16, "outside the box")
        rows[p[1]] = rows[p[1]] or {}
        rows[p[1]][p[2]] = true
      end
      for x = 1, 15 do
        local touches = false
        for y in pairs(rows[x] or {}) do
          if rows[x - 1] and (rows[x - 1][y - 1] or rows[x - 1][y] or rows[x - 1][y + 1]) then
            touches = true
          end
        end
        check(kind, touches, "line breaks at x=" .. x)
      end
    end
  end
end

-- Info text and wrapping.
local function checkText(name, got, want) check(name, got == want, "got " .. tostring(got)) end
checkText("describe hill", M.describe(16,
  M.options({ direction = "hill", steepness = "gentle", shape = "straight", length = 4 })),
  "Straight hill: 4 tiles, 64 px.\nRises 8 px.")
checkText("describe curve", M.describe(16,
  M.options({ direction = "down", steepness = "medium", shape = "concave", length = 1 })),
  "Concave slope down: 1 tile, 16 px.\nDrops 8 px.")
checkText("no length", M.describe(16, { tiles = 0, run = 1, dir = 1 }), "Length must be 1 or more.")
check("too big", M.problem(16, { tiles = 2000, run = 1, dir = 1 }), "no limit")
checkText("wrap", table.concat(M.wrap("aa bb cc dddddddd\ne", 5, function(s) return #s end), "|"),
  "aa bb|cc|dddddddd|e")

-- Saved settings: good values survive, bad ones fall back.
local c = M.cleanSettings({ version = 3, direction = "valley", shape = "wavy", steepness = "steep",
  length = 3.0, clip = true })
check("settings", c.direction == "valley" and c.shape == "straight" and c.steepness == "steep"
  and c.length == 3 and c.clip == true, "bad cleanup")
check("settings none", M.cleanSettings(nil).steepness == "gentle", "defaults expected")
c = M.cleanSettings({ version = 2, direction = "both", shape = "convex", length = "tiles", steps = 12,
  stepWidth = 2, rise = -1, clip = false, fill = true, grow = true })
check("old settings", c.version == 3 and c.direction == "valley" and c.shape == "convex"
  and c.steepness == "medium" and c.even and c.length == 1 and c.fill and c.grow, "not carried over")

if failures == 0 then print("All slope tests passed") else print(failures .. " failure(s)") end
