-- Slope Tile
-- Turns a flat terrain tile into a sloped one by splitting the selection into
-- vertical strips ("steps") and moving each strip 1 px further than the last.
-- The slope can be straight, convex (bulges up) or concave (dips in).
--
-- Use: select the flat tile (or two tiles side by side for "Up and down"),
-- run File > Scripts > Slope Tile, pick the options, OK.
--
-- From the command line (whole sprite, or a region):
--   aseprite -b flat.png --script-param steps=4 --script-param direction=up \
--     --script "Slope Tile.lua" --save-as sloped.png
-- Params: steps, rise, direction (up|down), shape (straight|convex|concave),
--         both (true|false), clip (true|false), x, y, width, height.
--
-- https://github.com/mrbrownjeremy/aseprite-scripts

local M = {}

M.SHAPES = { "straight", "convex", "concave" }

local function isShape(v)
  for _, s in ipairs(M.SHAPES) do if s == v then return true end end
  return false
end

-- How much of the full move is done at `t` (0-1) across the tile. Convex ground
-- always bulges up and concave always dips in, so going down they swap: an up
-- slope bulges by moving early, a down slope by moving late.
local function progress(t, dir, shape)
  if shape == "convex" or shape == "concave" then
    local early = (shape == "convex") == (dir == 1)
    if early then return 1 - (1 - t) * (1 - t) else return t * t end
  end
  return t
end

-- Vertical offset (in px, positive = up) for every column of the selection,
-- indexed from 0. dir = 1 for up, -1 for down. Straight slopes have steps of
-- equal width (to within 1 px); curves have narrow steps where they're steep and
-- wide ones where they're gentle. With `both`, the selection is two halves: the
-- first slopes in `dir`, the second is its mirror image so they meet at a peak
-- (up) or a dip (down).
function M.columnOffsets(width, opts)
  local offsets = {}
  local function offsetAt(x, w)
    local t = (x + 0.5) / w
    -- The tiny nudge keeps rounding errors from bumping an exact step up by one.
    local n = math.ceil(opts.steps * progress(t, opts.dir, opts.shape) - 1e-9)
    return math.max(1, n) * opts.rise * opts.dir
  end
  local left = opts.both and width // 2 or width
  for x = 0, left - 1 do offsets[x] = offsetAt(x, left) end
  local right = width - left
  for x = 0, right - 1 do offsets[left + x] = offsetAt(right - 1 - x, right) end
  return offsets
end

-- What's wrong with the options for a selection this wide, or nil if they're fine.
function M.problem(width, opts)
  if opts.steps < 1 or opts.rise < 1 then return "Steps and rise must be 1 or more." end
  local w = opts.both and width // 2 or width
  if opts.steps > w then
    return "That's more steps than there are columns (" .. w .. " px)."
  end
end

-- What the options will do, in one to three short lines.
function M.describe(width, opts)
  local problem = M.problem(width, opts)
  if problem then return problem end

  local offsets = M.columnOffsets(width, opts)
  local w = opts.both and width // 2 or width
  local count, minW, maxW, start = 0, math.huge, 0, 0
  local low, high = math.huge, 0
  for x = 0, w - 1 do
    local move = math.abs(offsets[x])
    low, high = math.min(low, move), math.max(high, move)
    if x == w - 1 or offsets[x + 1] ~= offsets[x] then
      local run = x - start + 1
      count, minW, maxW, start = count + 1, math.min(minW, run), math.max(maxW, run), x + 1
    end
  end

  local shape = isShape(opts.shape) and opts.shape or "straight"
  local up = opts.dir == 1
  local what
  if opts.both then
    what = "A " .. shape .. (up and " hill" or " dip") .. " across two tiles."
  else
    what = "A " .. shape .. " slope " .. (up and "rising" or "falling") .. " left to right."
  end
  local widths = minW == maxW and minW or (minW .. "-" .. maxW)
  local text = ("%s\n%d %s, %s px wide, %s %s px."):format(what, count,
    count == 1 and "step" or "steps", widths, up and "up" or "down", low == high and low or (low .. "-" .. high))
  if count < opts.steps then text = text .. "\nSteep parts skip steps." end
  return text
end

-- Break `text` into lines no wider than `maxWidth`, keeping its own line breaks.
-- `measure` gives a string's width.
function M.wrap(text, maxWidth, measure)
  local lines = {}
  for paragraph in text:gmatch("[^\n]+") do
    local line
    for word in paragraph:gmatch("%S+") do
      local longer = line and (line .. " " .. word) or word
      if line and measure(longer) > maxWidth then
        lines[#lines + 1] = line
        line = word
      else
        line = longer
      end
    end
    lines[#lines + 1] = line
  end
  return lines
end

M.DEFAULTS = { direction = "up", shape = "straight", both = false, steps = 4, rise = 1, clip = true }

-- Saved settings with anything missing or unusable replaced by its default.
function M.cleanSettings(saved)
  local s = {}
  for k, default in pairs(M.DEFAULTS) do
    local v = saved and saved[k]
    if type(v) ~= type(default) then v = default end
    s[k] = v
  end
  if s.direction ~= "down" then s.direction = "up" end
  if not isShape(s.shape) then s.shape = M.DEFAULTS.shape end
  for _, k in ipairs({ "steps", "rise" }) do
    s[k] = math.floor(s[k])
    if s[k] < 1 then s[k] = M.DEFAULTS[k] end
  end
  return s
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

-- Move the columns of `area` in `img`, whose top-left pixel is at (ox, oy) in
-- sprite coordinates. `isEmpty` says whether a pixel value is transparent.
local function shiftColumns(img, ox, oy, area, mask, opts, clear, isEmpty)
  local offsets = M.columnOffsets(area.width, opts)
  local function inMask(x, y) return (not mask) or mask:contains(x, y) end

  local top, bottom = area.y, area.y + area.height - 1
  for col = 0, area.width - 1 do
    local sx = area.x + col
    local dy = -offsets[col] -- image y grows downward
    -- Lift this column's selected pixels out, clear them, then put them back
    -- shifted.
    local moved = {}
    for sy = top, bottom do
      if inMask(sx, sy) then
        local ix, iy = sx - ox, sy - oy
        moved[#moved + 1] = { sy, img:getPixel(ix, iy) }
        img:drawPixel(ix, iy, clear)
      end
    end
    for _, p in ipairs(moved) do
      local ty = p[1] + dy
      local keep = true
      if opts.clip then keep = ty >= top and ty <= bottom and inMask(sx, ty) end
      local iy = ty - oy
      if keep and iy >= 0 and iy < img.height and not isEmpty(p[2]) then
        img:drawPixel(sx - ox, iy, p[2])
      end
    end
  end
end

-- Apply the slope to `layer` at `frame` inside `area` (a Rectangle in sprite
-- coordinates). `mask` is an optional Selection limiting which pixels move.
-- opts: steps, rise, dir (1|-1), shape (see M.SHAPES), both, clip
function M.apply(sprite, layer, frame, area, mask, opts)
  local cel = layer:cel(frame)
  if not cel then return end -- nothing to move on an empty cel

  -- Work on an image that covers the cel, the canvas and the area, so moved
  -- pixels have somewhere to land.
  local clear = clearValue(sprite, layer)
  local bounds = cel.bounds:union(sprite.bounds):union(area)
  local img = Image(bounds.width, bounds.height, sprite.colorMode)
  img:clear(clear)
  img:drawImage(cel.image, Point(cel.position.x - bounds.x, cel.position.y - bounds.y))

  shiftColumns(img, bounds.x, bounds.y, area, mask, opts, clear,
    function(v) return isTransparent(sprite, v) end)

  cel.image = img
  cel.position = Point(bounds.x, bounds.y)
end

-- An RGB copy of the layer's pixels inside `rect`, whatever the color mode.
function M.rgbCopy(sprite, layer, frame, rect)
  local out = Image(rect.width, rect.height, ColorMode.RGB)
  local cel = layer:cel(frame)
  if not cel then return out end
  local pc, mode, palette = app.pixelColor, sprite.colorMode, sprite.palettes[1]
  local src, colors = cel.image, {}
  local dx, dy = rect.x - cel.position.x, rect.y - cel.position.y
  for y = math.max(0, -dy), math.min(rect.height, src.height - dy) - 1 do
    for x = math.max(0, -dx), math.min(rect.width, src.width - dx) - 1 do
      local v = src:getPixel(x + dx, y + dy)
      if layer.isBackground or not isTransparent(sprite, v) then
        local c = v
        if mode == ColorMode.GRAY then
          local g = pc.grayaV(v)
          c = pc.rgba(g, g, g, pc.grayaA(v))
        elseif mode == ColorMode.INDEXED then
          c = colors[v]
          if not c then
            c = v < #palette and palette:getColor(v).rgbaPixel or 0
            colors[v] = c
          end
        end
        out:drawPixel(x, y, c)
      end
    end
  end
  return out
end

-- The result as an RGB image, without touching the sprite. `base` is an rgbCopy
-- of `rect`, which must contain `area`.
function M.preview(base, rect, layer, area, mask, opts)
  local img = base:clone()
  shiftColumns(img, rect.x, rect.y, area, mask, opts,
    layer.isBackground and app.bgColor.rgbaPixel or 0,
    function(v) return app.pixelColor.rgbaA(v) == 0 end)
  return img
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
    shape = p.shape or "straight",
    both = truthy(p.both),
    clip = p.clip == nil or truthy(p.clip),
  }
  if not isShape(opts.shape) then
    print("Slope Tile: shape must be " .. table.concat(M.SHAPES, ", ") .. ".")
    return
  end
  local problem = M.problem(area.width, opts)
  if problem then print("Slope Tile: " .. problem) return end
  app.transaction("Slope Tile", function()
    M.apply(sprite, layer, app.frame, area, nil, opts)
  end)
  return
end

------------------------------------------------------------------------------
-- Remembered settings
------------------------------------------------------------------------------
-- Kept in a global, which Aseprite holds on to until it quits, and in a small
-- file for the next launch. Aseprite asks before a script may use files; if
-- that's refused, settings still last until Aseprite quits, and it isn't asked
-- again until then.
local settingsFile = app.fs.joinPath(app.fs.userConfigPath, "slope-tile.json")

local function loadSettings()
  if not SLOPE_TILE_SETTINGS and app.fs.isFile(settingsFile) then
    local ok = pcall(function()
      local f = io.open(settingsFile, "r")
      local saved = json.decode(f:read("a"))
      f:close()
      SLOPE_TILE_SETTINGS = {}
      for k in pairs(M.DEFAULTS) do SLOPE_TILE_SETTINGS[k] = saved[k] end
    end)
    if not ok then SLOPE_TILE_SETTINGS = {} end
  end
  return M.cleanSettings(SLOPE_TILE_SETTINGS)
end

local function saveSettings(new, old)
  SLOPE_TILE_SETTINGS = new
  local changed = false
  for k, v in pairs(new) do changed = changed or v ~= old[k] end
  if not changed or SLOPE_TILE_NO_FILE then return end
  local ok = pcall(function()
    local f = io.open(settingsFile, "w")
    f:write(json.encode(new))
    f:close()
  end)
  if not ok then SLOPE_TILE_NO_FILE = true end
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
local frame = app.frame
local settings = loadSettings()

local SHAPE_NAMES = {
  straight = "Straight",
  convex = "Convex (bulges up)",
  concave = "Concave (dips in)",
}
local shapeOptions, shapeByName = {}, {}
for _, shape in ipairs(M.SHAPES) do
  shapeOptions[#shapeOptions + 1] = SHAPE_NAMES[shape]
  shapeByName[SHAPE_NAMES[shape]] = shape
end

local dlg = Dialog{ title = "Slope Tile" }

local function readOptions()
  local d = dlg.data
  return {
    steps = math.floor(d.steps or 0),
    rise = math.floor(d.rise or 0),
    dir = d.up and 1 or -1,
    shape = shapeByName[d.shape],
    both = d.both,
    clip = d.clip,
  }
end

-- The preview and its text are canvases, not labels: changing a label's text
-- makes Aseprite resize the dialog to fit it.
local CANVAS_W, PREVIEW_H, TEXT_H = 160, 100, 40
local previewImage, infoText = nil, ""
local base, baseRect

local function refresh()
  local opts = readOptions()
  infoText = M.describe(area.width, opts)
  local valid = not M.problem(area.width, opts)

  -- With "Keep inside" off, leave room to show what lands outside.
  local margin = 0
  if valid and not opts.clip then margin = math.min(opts.steps * opts.rise, area.height) end
  local rect = Rectangle(area.x, area.y - margin, area.width, area.height + 2 * margin)
  if not base or rect ~= baseRect then
    base, baseRect = M.rgbCopy(sprite, layer, frame, rect), rect
  end
  previewImage = valid and M.preview(base, rect, layer, area, sel, opts) or base
  dlg:repaint()
end

local CHECK_LIGHT, CHECK_DARK = Color(192, 192, 192), Color(160, 160, 160)

local function paintPreview(ev)
  local gc, img = ev.context, previewImage
  if not img then return end
  local scale = math.min(gc.width / img.width, gc.height / img.height)
  if scale > 1 then scale = math.floor(scale) end -- whole pixels stay crisp
  local w = math.max(1, math.floor(img.width * scale))
  local h = math.max(1, math.floor(img.height * scale))
  local x0, y0 = (gc.width - w) // 2, (gc.height - h) // 2
  local size = 8
  for y = 0, h - 1, size do
    for x = 0, w - 1, size do
      gc.color = ((x + y) // size) % 2 == 0 and CHECK_LIGHT or CHECK_DARK
      gc:fillRect(Rectangle(x0 + x, y0 + y, math.min(size, w - x), math.min(size, h - y)))
    end
  end
  gc:drawImage(img, Rectangle(0, 0, img.width, img.height), Rectangle(x0, y0, w, h))
end

local function paintText(ev)
  local gc = ev.context
  gc.color = app.theme.color.text
  local lineH = gc:measureText("Ag").height + 2
  local lines = M.wrap(infoText, gc.width, function(s) return gc:measureText(s).width end)
  for i, line in ipairs(lines) do gc:fillText(line, 0, (i - 1) * lineH) end
end

dlg
  :label{ label = "Selection", text = area.width .. " x " .. area.height .. " px" }
  :separator{ text = "Slope" }
  :radio{ id = "up", label = "Direction", text = "Up", selected = settings.direction == "up",
          onclick = refresh }
  :radio{ id = "down", text = "Down", selected = settings.direction == "down", onclick = refresh }
  :combobox{ id = "shape", label = "Shape", option = SHAPE_NAMES[settings.shape],
             options = shapeOptions, onchange = refresh }
  :check{ id = "both", label = "Up and down", text = "Two tiles side by side",
          selected = settings.both, onclick = refresh }
  :separator{ text = "Steps" }
  :number{ id = "steps", label = "Steps", text = tostring(settings.steps), decimals = 0,
           onchange = refresh }
  :number{ id = "rise", label = "Rise per step (px)", text = tostring(settings.rise), decimals = 0,
           onchange = refresh }
  :check{ id = "clip", label = "Pixels", text = "Keep inside the selection",
          selected = settings.clip, onclick = refresh }
  :separator{ text = "Preview" }
  :canvas{ id = "preview", width = CANVAS_W, height = PREVIEW_H, onpaint = paintPreview }
  :newrow()
  :canvas{ id = "info", width = CANVAS_W, height = TEXT_H, vexpand = false, onpaint = paintText }
  :separator()
  :button{ id = "ok", text = "OK", focus = true }
  :button{ id = "cancel", text = "Cancel" }

refresh()
dlg:show()

if not dlg.data.ok then return end

local opts = readOptions()
local problem = M.problem(area.width, opts)
if problem then return app.alert{ title = "Slope Tile", text = problem } end

app.transaction("Slope Tile", function()
  M.apply(sprite, layer, frame, area, sel, opts)
end)
app.refresh()

saveSettings({
  direction = opts.dir == 1 and "up" or "down",
  shape = opts.shape, both = opts.both, steps = opts.steps, rise = opts.rise, clip = opts.clip,
}, settings)
