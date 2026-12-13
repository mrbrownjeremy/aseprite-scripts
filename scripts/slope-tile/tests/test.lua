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
run("up 16", 16, 16, 8, { steps = 4, rise = 1, dir = 1, both = false, clip = true },
  function(x) return 8 - (x // 4 + 1) end,
  function(x) return 15 - (x // 4 + 1) end)

-- Down: strip i sinks i px; with clip on, pixels past the bottom are dropped.
run("down 16", 16, 16, 8, { steps = 4, rise = 1, dir = -1, both = false, clip = true },
  function(x) return 8 + (x // 4 + 1) end,
  function(x) return 15 end)

-- Rise 2.
run("up rise 2", 16, 16, 10, { steps = 4, rise = 2, dir = 1, both = false, clip = true },
  function(x) return 10 - 2 * (x // 4 + 1) end)

-- Both, up: a hill over two 16 px tiles: 1,2,3,4 then 4,3,2,1.
run("hill 32", 32, 16, 8, { steps = 4, rise = 1, dir = 1, both = true, clip = true },
  function(x)
    local n = (x < 16) and (x // 4 + 1) or (4 - (x - 16) // 4)
    return 8 - n
  end)

-- Both, down: a dip.
run("dip 32", 32, 16, 8, { steps = 4, rise = 1, dir = -1, both = true, clip = true },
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
    { steps = 4, rise = 1, dir = 1, both = false, clip = clip })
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
  opts.rise = opts.rise or 1
  local o, out = M.columnOffsets(w, opts), {}
  for x = 0, w - 1 do out[#out + 1] = math.abs(o[x]) end
  return table.concat(out, " ")
end
local function checkProfile(name, w, opts, want)
  local got = profile(w, opts)
  check(name, got == want, "got " .. got .. ", expected " .. want)
end

-- Uneven widths: steps differ by at most 1 px, and the second half is a true mirror.
checkProfile("10 wide 4 steps", 10, { steps = 4, dir = 1 }, "1 1 1 2 2 3 3 3 4 4")
checkProfile("uneven hill", 20, { steps = 4, dir = 1, both = true },
  "1 1 1 2 2 3 3 3 4 4 4 4 3 3 3 2 2 1 1 1")

-- Every straight slope matches evenly spaced strip edges.
for w = 1, 70 do
  for steps = 1, w do
    local o = M.columnOffsets(w, { steps = steps, rise = 1, dir = 1, shape = "straight" })
    for i = 1, steps do
      local from = math.floor((i - 1) * w / steps + 0.5)
      local to = math.floor(i * w / steps + 0.5) - 1
      for x = from, to do
        check("edges", o[x] == i, ("w=%d steps=%d x=%d got %d"):format(w, steps, x, o[x]))
      end
    end
  end
end

-- Curves. Convex up is steep first, concave up is steep last; going down they swap.
local early, late = "1 1 2 2 2 3 3 3 4 4 4 4 4 4 4 4", "1 1 1 1 1 1 1 1 2 2 2 3 3 3 4 4"
checkProfile("convex up", 16, { steps = 4, dir = 1, shape = "convex" }, early)
checkProfile("concave up", 16, { steps = 4, dir = 1, shape = "concave" }, late)
checkProfile("convex down", 16, { steps = 4, dir = -1, shape = "convex" }, late)
checkProfile("concave down", 16, { steps = 4, dir = -1, shape = "concave" }, early)

-- Curves end where the straight slope does and never turn back, at any size.
for _, shape in ipairs({ "convex", "concave" }) do
  for _, dir in ipairs({ 1, -1 }) do
    for w = 2, 40 do
      for steps = 1, w do
        local o = M.columnOffsets(w, { steps = steps, rise = 2, dir = dir, shape = shape })
        check("curve end", o[w - 1] == steps * 2 * dir, ("w=%d steps=%d"):format(w, steps))
        for x = 1, w - 1 do
          check("curve order", o[x] * dir >= o[x - 1] * dir, ("w=%d steps=%d x=%d"):format(w, steps, x))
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
    local opts = { steps = 4, rise = 1, dir = 1, shape = "convex", clip = clip }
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

-- Lengths made from one 16 px tile.
local function width(o) return M.slopeWidth(16, o) end
check("exact", width({ steps = 5, stepWidth = 4, length = "exact" }) == 20, "expected 20")
check("tiles", width({ steps = 5, stepWidth = 4, length = "tiles" }) == 32, "expected 32")
check("tiles even", width({ steps = 4, stepWidth = 4, length = "tiles" }) == 16, "expected 16")
check("tiles both", width({ steps = 5, stepWidth = 4, length = "tiles", both = true }) == 64, "expected 64")
check("fit", width({ steps = 5, stepWidth = 4, length = "fit", both = true }) == 16, "expected 16")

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
  { direction = "up", length = "tiles", steps = 12, stepWidth = 4, w = 48, h = 24, top = 8 },
  { direction = "down", length = "tiles", steps = 12, stepWidth = 4, w = 48, h = 28, top = 0 },
  { direction = "both", length = "tiles", steps = 6, stepWidth = 4, w = 64, h = 18, top = 2 },
  { direction = "both", length = "exact", steps = 6, stepWidth = 3, w = 36, h = 18, top = 2 },
}) do
  for _, masked in ipairs({ true, false }) do
    case.rise, case.shape, case.clip, case.grow = 1, "straight", false, true
    local opts = M.options(case)
    local s, flat = rainbow()
    if masked then s.selection = Selection(s.bounds) end
    M.apply(s, s.layers[1], s.frames[1], s.bounds, masked and s.selection or nil, opts)
    local name = case.direction .. " " .. case.length .. (masked and " masked" or "")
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
  local opts = M.options({ direction = "up", length = "tiles", steps = 8, stepWidth = 4, rise = 1 })
  M.apply(s, s.layers[1], s.frames[1], s.bounds, nil, opts)
  check("no grow", s.width == 16 and s.height == 16, "canvas changed")
  check("no grow", s.cels[1].bounds.width == 32, "pixels past the canvas were lost")
  s:close()
end

-- Art already to the right is replaced; a slope shorter than the tile clears the rest.
do
  local s = flatSprite(48, 16, 2)
  M.apply(s, s.layers[1], s.frames[1], Rectangle(0, 0, 16, 16), nil,
    M.options({ direction = "down", length = "tiles", steps = 8, stepWidth = 4, rise = 1 }))
  check("replace", column(s, 31) == 10 and column(s, 32) == 2, "wrong columns")
  s:close()
  s = flatSprite(16, 16, 8)
  M.apply(s, s.layers[1], s.frames[1], s.bounds, nil,
    M.options({ direction = "up", length = "exact", steps = 2, stepWidth = 4, rise = 1 }))
  check("short", column(s, 7) == 6 and column(s, 8) == nil, "wrong columns")
  s:close()
end

-- Filling the gap: solid down to a flat base, in the color of each column's bottom row.
for _, direction in ipairs({ "up", "down", "both" }) do
  local s, flat = rainbow()
  local opts = M.options({ direction = direction, length = "tiles", steps = 8, stepWidth = 4,
    rise = 2, fill = true, grow = true })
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
    M.options({ direction = "up", length = "tiles", steps = 4, stepWidth = 4, rise = 1, fill = true }))
  local top, bottom = column(s, 15)
  check("fill floating", top == 4 and bottom == 4, "filled under a floating tile")
  s:close()
end

-- The fill leaves existing art below alone.
do
  local s = flatSprite(16, 32, 0)
  local other = app.pixelColor.rgba(1, 2, 3, 255)
  local img = s.cels[1].image:clone()
  for x = 0, 15 do img:drawPixel(x, 19, other) end
  s.cels[1].image = img
  M.apply(s, s.layers[1], s.frames[1], Rectangle(0, 0, 16, 16), nil,
    M.options({ direction = "down", length = "tiles", steps = 4, stepWidth = 4, rise = 1, fill = true }))
  check("fill keeps art", s.cels[1].image:getPixel(0, 19) == other, "art below was painted over")
  s:close()
end

-- Background layers stay the size of the canvas.
for _, grow in ipairs({ true, false }) do
  local s = flatSprite(16, 16, 0)
  app.command.BackgroundFromLayer()
  M.apply(s, s.layers[1], s.frames[1], s.bounds, nil,
    M.options({ direction = "up", length = "tiles", steps = 8, stepWidth = 4, rise = 1, grow = grow }))
  check("background", s.layers[1].isBackground and s.width == (grow and 32 or 16)
    and s.cels[1].bounds == s.bounds, "cel and canvas differ")
  s:close()
end

-- A negative rise turns the slope over.
local dip = M.options({ direction = "both", steps = 4, rise = -2 })
check("dip", dip.both and dip.dir == -1 and dip.rise == 2, "expected a dip")

-- Info text and wrapping.
local function checkText(name, got, want) check(name, got == want, "got " .. tostring(got)) end
checkText("describe hill", M.describe(16,
  { steps = 8, stepWidth = 4, rise = 1, dir = 1, both = true, length = "tiles" }),
  "Straight hill: 4 tiles, 64 px.\n8 steps, 4 px wide, up 1-8 px.")
checkText("describe curve", M.describe(16, { steps = 4, rise = 1, dir = -1, shape = "concave" }),
  "Concave slope down: 16 px wide.\n4 steps, 2-8 px wide, down 1-4 px.")
checkText("describe too many", M.describe(16, { steps = 9, rise = 1, dir = 1, both = true }),
  "That's more steps than there are columns (8 px).")
check("too big", M.problem(16, { steps = 2000, stepWidth = 4, rise = 1, length = "exact" }), "no limit")
checkText("wrap", table.concat(M.wrap("aa bb cc dddddddd\ne", 5, function(s) return #s end), "|"),
  "aa bb|cc|dddddddd|e")

-- Saved settings: good values survive, bad ones fall back.
local c = M.cleanSettings({ version = 2, direction = "both", shape = "wavy", steps = -2, rise = -3.0,
  clip = true })
check("settings", c.direction == "both" and c.shape == "straight" and c.steps == 4
  and c.rise == -3 and c.clip == true and c.length == "tiles", "bad cleanup")
check("old settings", M.cleanSettings({ steps = 7, clip = true }).clip == false, "old clip kept")
check("settings none", M.cleanSettings(nil).steps == 4, "defaults expected")

if failures == 0 then print("All slope tests passed") else print(failures .. " failure(s)") end
