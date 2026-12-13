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

-- Info text and wrapping.
local function checkText(name, got, want) check(name, got == want, "got " .. tostring(got)) end
checkText("describe hill", M.describe(64, { steps = 4, rise = 1, dir = 1, both = true }),
  "A straight hill across two tiles.\n4 steps, 8 px wide, up 1-4 px.")
checkText("describe curve", M.describe(16, { steps = 4, rise = 1, dir = -1, shape = "concave" }),
  "A concave slope falling left to right.\n4 steps, 2-8 px wide, down 1-4 px.")
checkText("describe too many", M.describe(16, { steps = 9, rise = 1, dir = 1, both = true }),
  "That's more steps than there are columns (8 px).")
checkText("wrap", table.concat(M.wrap("aa bb cc dddddddd\ne", 5, function(s) return #s end), "|"),
  "aa bb|cc|dddddddd|e")

-- Saved settings: good values survive, bad ones fall back.
local c = M.cleanSettings({ direction = "down", shape = "wavy", both = true, steps = -2, rise = 3.0 })
check("settings", c.direction == "down" and c.shape == "straight" and c.both and c.steps == 4
  and c.rise == 3 and c.clip == true, "bad cleanup")
check("settings none", M.cleanSettings(nil).steps == 4, "defaults expected")

if failures == 0 then print("All slope tests passed") else print(failures .. " failure(s)") end
