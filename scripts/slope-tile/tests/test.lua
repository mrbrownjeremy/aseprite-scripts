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

-- Strip widths for odd sizes.
local e = M.stripEdges(16, 4)
check("edges 16/4", e[1] == 0 and e[2] == 4 and e[3] == 8 and e[4] == 12 and e[5] == 16, "bad edges")
e = M.stripEdges(10, 4)
check("edges 10/4", e[1] == 0 and e[5] == 10, "edges must span the whole width")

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

-- Non-square, uneven width (10 x 8, 3 steps).
run("10 wide 3 steps", 10, 8, 4, { steps = 3, rise = 1, dir = 1, both = false, clip = true },
  function(x)
    local edges = M.stripEdges(10, 3)
    for i = 1, 3 do if x < edges[i + 1] then return 4 - i end end
  end)

if failures == 0 then print("All slope tests passed") else print(failures .. " failure(s)") end
