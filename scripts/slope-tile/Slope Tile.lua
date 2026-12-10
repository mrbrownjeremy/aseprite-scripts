-- Slope Tile
-- Turns a flat terrain tile into a sloped one by splitting the selection into
-- vertical strips ("steps") and moving each strip 1 px further than the last.
--
-- Use: select the flat tile (or two tiles side by side for "Up and down"),
-- run File > Scripts > Slope Tile, pick the options, OK.
--
-- From the command line (whole sprite, or a region):
--   aseprite -b flat.png --script-param steps=4 --script-param direction=up \
--     --script "Slope Tile.lua" --save-as sloped.png
-- Params: steps, rise, direction (up|down), both (true|false),
--         clip (true|false), x, y, width, height.
--
-- https://github.com/mrbrownjeremy/aseprite-scripts

local M = {}

-- Strip boundaries for `steps` strips across `width` px. Works for widths that
-- don't divide evenly: strip i covers [edges[i], edges[i+1]).
function M.stripEdges(width, steps)
  local edges = {}
  for i = 0, steps do
    edges[#edges + 1] = math.floor(i * width / steps + 0.5)
  end
  return edges
end

-- Vertical offset (in px, positive = up) for every column of the selection.
-- dir = 1 for up, -1 for down. With `both`, the selection is two halves: the
-- first slopes in `dir`, the second is its mirror image so they meet at a peak
-- (up) or a dip (down).
function M.columnOffsets(width, steps, rise, dir, both)
  local offsets = {}
  local function fill(startX, w, mirrored)
    local edges = M.stripEdges(w, steps)
    for i = 1, steps do
      local n = mirrored and (steps - i + 1) or i
      for x = edges[i], edges[i + 1] - 1 do
        offsets[startX + x] = n * rise * dir
      end
    end
  end
  if both then
    local left = width // 2
    fill(0, left, false)
    fill(left, width - left, true)
  else
    fill(0, width, false)
  end
  return offsets
end

-- Pixel helpers that work in RGB, grayscale and indexed modes.
local function clearValue(sprite, layer)
  local mode = sprite.colorMode
  if layer.isBackground then
    local c = app.bgColor
    if mode == ColorMode.RGB then return c.rgbaPixel
    elseif mode == ColorMode.GRAY then return c.grayPixel
    else return c.index end
  end
  if mode == ColorMode.INDEXED then return sprite.transparentColor end
  return 0
end

local function isTransparent(sprite, v)
  local mode = sprite.colorMode
  if mode == ColorMode.RGB then return app.pixelColor.rgbaA(v) == 0
  elseif mode == ColorMode.GRAY then return app.pixelColor.grayaA(v) == 0
  else return v == sprite.transparentColor end
end

-- Apply the slope to `layer` at `frame` inside `area` (a Rectangle in sprite
-- coordinates). `mask` is an optional Selection limiting which pixels move.
-- opts: steps, rise, dir (1|-1), both, clip
function M.apply(sprite, layer, frame, area, mask, opts)
  local cel = layer:cel(frame)
  if not cel then return end -- nothing to move on an empty cel

  -- Work on an image that covers the cel, the canvas and the area, so moved
  -- pixels have somewhere to land.
  local bounds = cel.bounds:union(sprite.bounds):union(area)
  local img = Image(bounds.width, bounds.height, sprite.colorMode)
  img:clear(clearValue(sprite, layer))
  img:drawImage(cel.image, Point(cel.position.x - bounds.x, cel.position.y - bounds.y))

  local clear = clearValue(sprite, layer)
  local offsets = M.columnOffsets(area.width, opts.steps, opts.rise, opts.dir, opts.both)
  local function inMask(x, y) return (not mask) or mask:contains(x, y) end

  local top, bottom = area.y, area.y + area.height - 1
  for col = 0, area.width - 1 do
    local sx = area.x + col
    local dy = -offsets[col] -- image y grows downward
    if dy ~= 0 then
      -- Lift this column's selected pixels out, clear them, then put them back
      -- shifted.
      local moved = {}
      for sy = top, bottom do
        if inMask(sx, sy) then
          local ix, iy = sx - bounds.x, sy - bounds.y
          moved[#moved + 1] = { sy, img:getPixel(ix, iy) }
          img:drawPixel(ix, iy, clear)
        end
      end
      for _, p in ipairs(moved) do
        local ty = p[1] + dy
        local keep = true
        if opts.clip then keep = ty >= top and ty <= bottom and inMask(sx, ty) end
        local iy = ty - bounds.y
        if keep and iy >= 0 and iy < bounds.height and not isTransparent(sprite, p[2]) then
          img:drawPixel(sx - bounds.x, iy, p[2])
        end
      end
    end
  end

  cel.image = img
  cel.position = Point(bounds.x, bounds.y)
end

-- Loaded by the tests: hand back the functions without running anything.
if SLOPE_TILE_AS_LIBRARY then return M end

------------------------------------------------------------------------------
-- Command-line run
------------------------------------------------------------------------------
local function truthy(s) return s == "true" or s == "1" or s == "yes" end

local function checkTarget(sprite)
  if not sprite then return "Open a sprite first." end
  local layer = app.layer
  if not layer or not layer.isImage then return "Pick a normal (image) layer." end
  if layer.isTilemap then return "Tilemap layers aren't supported. Use a regular layer." end
  if not layer.isEditable then return "The layer is locked." end
  return nil, layer
end

if not app.isUIAvailable then
  local p = app.params
  local sprite = app.sprite
  local err, layer = checkTarget(sprite)
  if err then print("Slope Tile: " .. err) return end
  local area = sprite.bounds
  if p.width and p.height then
    area = Rectangle(tonumber(p.x) or 0, tonumber(p.y) or 0, tonumber(p.width), tonumber(p.height))
  end
  local opts = {
    steps = tonumber(p.steps) or 4,
    rise = tonumber(p.rise) or 1,
    dir = (p.direction == "down") and -1 or 1,
    both = truthy(p.both),
    clip = p.clip == nil or truthy(p.clip),
  }
  app.transaction("Slope Tile", function()
    M.apply(sprite, layer, app.frame, area, nil, opts)
  end)
  return
end

------------------------------------------------------------------------------
-- Dialog
------------------------------------------------------------------------------
local sprite = app.sprite
local err, layer = checkTarget(sprite)
if err then return app.alert{ title = "Slope Tile", text = err } end

local sel = sprite.selection
if sel.isEmpty then
  return app.alert{ title = "Slope Tile",
    text = { "Select the flat tile first.",
             "For \"Up and down\", select two tiles side by side." } }
end
local area = sel.bounds

local dlg = Dialog{ title = "Slope Tile" }

local function describe()
  local d = dlg.data
  local steps = math.max(1, math.floor(d.steps or 1))
  local rise = math.max(1, math.floor(d.rise or 1))
  local w = d.both and (area.width // 2) or area.width
  local edges = M.stripEdges(w, steps)
  local minW, maxW = math.huge, 0
  for i = 1, steps do
    local sw = edges[i + 1] - edges[i]
    minW, maxW = math.min(minW, sw), math.max(maxW, sw)
  end
  local widthText = (minW == maxW) and (minW .. " px") or (minW .. "-" .. maxW .. " px")
  local shape
  if d.both then shape = d.up and "a hill" or "a dip"
  else shape = d.up and "a slope rising left to right" or "a slope falling left to right" end
  dlg:modify{ id = "info1", text = steps .. " steps, each " .. widthText .. " wide" }
  dlg:modify{ id = "info2", text = "moving " .. rise .. " to " .. (steps * rise) .. " px, making " .. shape }
end

dlg
  :label{ label = "Selection", text = area.width .. " x " .. area.height .. " px" }
  :separator{ text = "Direction" }
  :radio{ id = "up", label = "Slope", text = "Up", selected = true, onclick = describe }
  :radio{ id = "down", text = "Down", onclick = describe }
  :check{ id = "both", label = "Up and down", text = "Two tiles side by side", selected = false,
          onclick = describe }
  :separator{ text = "Steps" }
  :number{ id = "steps", label = "Steps", text = "4", decimals = 0, onchange = describe }
  :number{ id = "rise", label = "Rise per step (px)", text = "1", decimals = 0, onchange = describe }
  :check{ id = "clip", label = "Pixels", text = "Keep inside the selection", selected = true }
  :separator()
  :label{ id = "info1", text = "" }
  :newrow()
  :label{ id = "info2", text = "" }
  :separator()
  :button{ id = "ok", text = "OK", focus = true }
  :button{ id = "cancel", text = "Cancel" }

describe()
dlg:show()

local d = dlg.data
if not d.ok then return end

local steps = math.floor(d.steps or 0)
local rise = math.floor(d.rise or 0)
local halfW = d.both and (area.width // 2) or area.width
if steps < 1 or rise < 1 then
  return app.alert{ title = "Slope Tile", text = "Steps and rise must be 1 or more." }
end
if steps > halfW then
  return app.alert{ title = "Slope Tile",
    text = "That's more steps than there are columns (" .. halfW .. " px)." }
end

app.transaction("Slope Tile", function()
  M.apply(sprite, layer, app.frame, area, sel, {
    steps = steps, rise = rise, dir = d.up and 1 or -1, both = d.both, clip = d.clip,
  })
end)
app.refresh()
