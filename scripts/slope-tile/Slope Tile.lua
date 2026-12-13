-- Slope Tile
-- Builds a slope out of one flat terrain tile. The tile is repeated to the right
-- for as long as the slope needs, cut into vertical strips ("steps"), and each
-- strip moves 1 px further than the last. Slopes can go up, down or both (a
-- hill), and be straight, convex (bulges up) or concave (dips in).
--
-- Use: select one flat tile, run File > Scripts > Slope Tile, pick the options, OK.
--
-- From the command line (whole sprite, or a region):
--   aseprite -b flat.png --script-param steps=8 --script-param direction=both \
--     --script-param length=tiles --script "Slope Tile.lua" --save-as sloped.png
-- Params: steps, stepwidth, rise, direction (up|down|both),
--         shape (straight|convex|concave), length (fit|tiles|exact),
--         clip (true|false), fill (true|false), grow (true|false), x, y, width, height.
--
-- https://github.com/mrbrownjeremy/aseprite-scripts

local M = {}

M.SHAPES = { "straight", "convex", "concave" }
M.DIRECTIONS = { "up", "down", "both" }
-- How long the slope is: whole tiles, exactly steps x step width, or squeezed
-- into the selection.
M.LENGTHS = { "tiles", "exact", "fit" }

local function oneOf(v, list)
  for _, s in ipairs(list) do if s == v then return true end end
  return false
end

-- The options the functions below take, from what the user picks. "both" goes up
-- then down. A negative rise turns any direction over, so "both" makes a dip.
function M.options(p)
  local opts = { steps = p.steps, stepWidth = p.stepWidth, rise = p.rise, shape = p.shape,
                 length = p.length, clip = p.clip, fill = p.fill, grow = p.grow,
                 dir = p.direction == "down" and -1 or 1, both = p.direction == "both" }
  if opts.rise < 0 then opts.rise, opts.dir = -opts.rise, -opts.dir end
  return opts
end

-- Width in px of the slope made from a tile `tileW` px wide.
function M.slopeWidth(tileW, opts)
  if not opts.length or opts.length == "fit" then return tileW end
  local w = opts.steps * opts.stepWidth
  if opts.length == "tiles" then w = math.ceil(w / tileW) * tileW end
  return opts.both and 2 * w or w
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

-- Vertical offset (in px, positive = up) for every column of a slope `width` px wide,
-- indexed from 0. dir = 1 for up, -1 for down. Straight slopes have steps of
-- equal width (to within 1 px); curves have narrow steps where they're steep and
-- wide ones where they're gentle. With `both`, the slope is two halves: the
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

local MAX_SIZE = 4096

-- What's wrong with the options for a tile this wide, or nil if they're fine.
function M.problem(tileW, opts)
  if opts.steps < 1 then return "Steps must be 1 or more." end
  if opts.rise < 1 then return "Rise can't be 0." end
  if opts.length == "tiles" or opts.length == "exact" then
    if opts.stepWidth < 1 then return "Step width must be 1 or more." end
  else
    local w = opts.both and tileW // 2 or tileW
    if opts.steps > w then
      return "That's more steps than there are columns (" .. w .. " px)."
    end
  end
  if M.slopeWidth(tileW, opts) > MAX_SIZE or opts.steps * opts.rise > MAX_SIZE then
    return "That slope is too big. The limit is " .. MAX_SIZE .. " px."
  end
end

-- Everything the slope can touch, in sprite coordinates: the tile itself, the
-- tiles added to its right, and the rows strips move into.
function M.footprint(area, opts)
  local move = opts.clip and 0 or opts.steps * opts.rise
  return Rectangle(area.x, area.y - (opts.dir == 1 and move or 0),
    math.max(area.width, M.slopeWidth(area.width, opts)), area.height + move)
end

-- What the options will do, in two or three short lines.
function M.describe(tileW, opts)
  local problem = M.problem(tileW, opts)
  if problem then return problem end

  local width = M.slopeWidth(tileW, opts)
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

  local up = opts.dir == 1
  local shape = opts.shape or "straight"
  local kind = opts.both and (up and "hill" or "dip") or (up and "slope up" or "slope down")
  local size = width .. " px wide"
  if opts.length == "tiles" then
    local tiles = width // tileW
    size = tiles .. (tiles == 1 and " tile, " or " tiles, ") .. width .. " px"
  end
  local widths = minW == maxW and minW or (minW .. "-" .. maxW)
  local text = ("%s %s: %s.\n%d %s, %s px wide, %s %s px."):format(
    shape:sub(1, 1):upper() .. shape:sub(2), kind, size,
    count, count == 1 and "step" or "steps", widths,
    up and "up" or "down", low == high and low or (low .. "-" .. high))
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

M.DEFAULTS = { version = 2, direction = "up", shape = "straight", length = "tiles",
               steps = 4, stepWidth = 4, rise = 1, clip = false, fill = false, grow = false }

-- Saved settings with anything missing or unusable replaced by its default.
function M.cleanSettings(saved)
  local s = {}
  -- Settings from before version 2 worked on two selected tiles and kept pixels
  -- inside the selection by default, so only the basics carry over.
  local current = saved and saved.version == M.DEFAULTS.version
  for k, default in pairs(M.DEFAULTS) do
    local v = saved and saved[k]
    if type(v) ~= type(default) or (k == "clip" and not current) then v = default end
    s[k] = v
  end
  s.version = M.DEFAULTS.version
  if not oneOf(s.direction, M.DIRECTIONS) then s.direction = M.DEFAULTS.direction end
  if not oneOf(s.shape, M.SHAPES) then s.shape = M.DEFAULTS.shape end
  if not oneOf(s.length, M.LENGTHS) then s.length = M.DEFAULTS.length end
  for _, k in ipairs({ "steps", "stepWidth", "rise" }) do
    s[k] = math.floor(s[k])
    if s[k] == 0 or (s[k] < 0 and k ~= "rise") then s[k] = M.DEFAULTS[k] end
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

-- Replace the tile `area` in `img` with its slope. The image's top-left pixel is at
-- (ox, oy) in sprite coordinates. `isEmpty` says whether a pixel value is
-- transparent. Anything already in the tile's rows along the slope is replaced.
local function drawSlope(img, ox, oy, area, mask, opts, clear, isEmpty)
  local width = M.slopeWidth(area.width, opts)
  local offsets = M.columnOffsets(width, opts)
  local top, bottom = area.y, area.y + area.height - 1

  -- Read the whole tile first; the slope is drawn over it. A mask (a selection
  -- that isn't a rectangle) repeats along with the tile.
  local tile, inMask = {}, {}
  for col = 0, area.width - 1 do
    local pixels, inside = {}, {}
    for y = top, bottom do
      inside[y] = (not mask) or mask:contains(area.x + col, y)
      if inside[y] then pixels[#pixels + 1] = { y, img:getPixel(area.x + col - ox, y - oy) } end
    end
    tile[col], inMask[col] = pixels, inside
  end

  -- Past the end of a slope shorter than the tile, what's left of it is cleared.
  for x = 0, math.max(width, area.width) - 1 do
    local ix = area.x + x - ox
    local col = x % area.width
    if ix >= 0 and ix < img.width then
      for _, p in ipairs(tile[col]) do
        local iy = p[1] - oy
        if iy >= 0 and iy < img.height then img:drawPixel(ix, iy, clear) end
      end
      if x < width then
        for _, p in ipairs(tile[col]) do
          local ty = p[1] - offsets[x] -- image y grows downward
          local iy = ty - oy
          if (not opts.clip or inMask[col][ty]) and iy >= 0 and iy < img.height
            and not isEmpty(p[2]) then
            img:drawPixel(ix, iy, p[2])
          end
        end

        -- Carry the column's lowest pixel down to the slope's base, through
        -- whatever is empty. A tile with nothing on its bottom row has no gap.
        local last = tile[col][#tile[col]]
        if opts.fill and last and not isEmpty(last[2]) then
          local base = last[1]
          if opts.dir == -1 and not opts.clip then base = base + opts.steps * opts.rise end
          for ty = last[1] - offsets[x] + 1, base do
            local iy = ty - oy
            if (not opts.clip or inMask[col][ty]) and iy >= 0 and iy < img.height then
              local v = img:getPixel(ix, iy)
              if isEmpty(v) or v == clear then img:drawPixel(ix, iy, last[2]) end
            end
          end
        end
      end
    end
  end
end

-- Draw the slope on `layer` at `frame` from the tile in `area` (a Rectangle in
-- sprite coordinates). `mask` is an optional Selection limiting which pixels count.
-- opts: see M.options
function M.apply(sprite, layer, frame, area, mask, opts)
  if not layer:cel(frame) then return end -- nothing to move on an empty cel

  if opts.grow then
    local past = M.pastCanvas(sprite, layer, frame, area, mask, opts)
    if past then
      app.command.CanvasSize{ ui = false, trimOutside = false,
        left = past.left, top = past.top, right = past.right, bottom = past.bottom }
      if mask then
        local moved = Selection()
        moved:add(mask)
        -- The sprite's own selection may or may not have moved with the canvas.
        moved.origin = Point(area.x + past.left, area.y + past.top)
        mask = moved
      end
      area = Rectangle(area.x + past.left, area.y + past.top, area.width, area.height)
    end
  end

  -- Work on an image that covers the cel, the canvas and the slope, so moved
  -- pixels have somewhere to land, even past the canvas. A background layer
  -- always matches the canvas.
  local cel = layer:cel(frame)
  local clear = clearValue(sprite, layer)
  local bounds = sprite.bounds
  if not layer.isBackground then
    bounds = cel.bounds:union(bounds):union(M.footprint(area, opts))
  end
  local img = Image(bounds.width, bounds.height, sprite.colorMode)
  img:clear(clear)
  img:drawImage(cel.image, Point(cel.position.x - bounds.x, cel.position.y - bounds.y))

  drawSlope(img, bounds.x, bounds.y, area, mask, opts, clear,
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
  drawSlope(img, rect.x, rect.y, area, mask, opts,
    layer.isBackground and app.bgColor.rgbaPixel or 0,
    function(v) return app.pixelColor.rgbaA(v) == 0 end)
  return img
end

-- How far the slope's pixels run past each side of the canvas, or nil if they fit.
-- `img` is the preview of the slope's footprint; it's made here if left out.
function M.pastCanvas(sprite, layer, frame, area, mask, opts, img)
  local rect = M.footprint(area, opts)
  img = img or M.preview(M.rgbCopy(sprite, layer, frame, rect), rect, layer, area, mask, opts)
  if img:isEmpty() then return end
  local b, canvas = img:shrinkBounds(), sprite.bounds
  local x, y = rect.x + b.x, rect.y + b.y
  local past = {
    left = math.max(0, -x), top = math.max(0, -y),
    right = math.max(0, x + b.width - canvas.width),
    bottom = math.max(0, y + b.height - canvas.height),
  }
  if past.left + past.top + past.right + past.bottom > 0 then return past end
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
  local picked = {
    steps = tonumber(p.steps) or 4,
    stepWidth = tonumber(p.stepwidth) or 4,
    rise = tonumber(p.rise) or 1,
    direction = p.direction or "up",
    shape = p.shape or "straight",
    length = p.length or "fit",
    clip = truthy(p.clip),
    fill = truthy(p.fill),
  }
  -- A longer slope needs the room, so the canvas grows unless told not to.
  if p.grow then picked.grow = truthy(p.grow) else picked.grow = picked.length ~= "fit" end
  for name, list in pairs({ direction = M.DIRECTIONS, shape = M.SHAPES, length = M.LENGTHS }) do
    if not oneOf(picked[name], list) then
      print("Slope Tile: " .. name .. " must be " .. table.concat(list, ", ") .. ".")
      return
    end
  end
  local opts = M.options(picked)
  -- Older spelling of direction=both, where direction=down made a dip.
  if truthy(p.both) then opts.both = true end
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
    text = "Select one flat tile first." }
end
local area = sel.bounds
local frame = app.frame
local settings = loadSettings()

local SHAPE_NAMES = {
  straight = "Straight",
  convex = "Convex (bulges up)",
  concave = "Concave (dips in)",
}
local LENGTH_NAMES = {
  tiles = "Whole tiles",
  exact = "Exact steps",
  fit = "Fit the selection",
}

-- Combobox options for `keys`, and a table to get the key back from its name.
local function choices(keys, names)
  local options, byName = {}, {}
  for _, key in ipairs(keys) do
    options[#options + 1] = names[key]
    byName[names[key]] = key
  end
  return options, byName
end
local shapeOptions, shapeByName = choices(M.SHAPES, SHAPE_NAMES)
local lengthOptions, lengthByName = choices(M.LENGTHS, LENGTH_NAMES)

local dlg = Dialog{ title = "Slope Tile" }

local function readSettings()
  local d = dlg.data
  return {
    version = M.DEFAULTS.version,
    direction = d.up and "up" or d.down and "down" or "both",
    shape = shapeByName[d.shape],
    length = lengthByName[d.length],
    steps = math.floor(d.steps or 0),
    stepWidth = math.floor(d.stepWidth or 0),
    rise = math.floor(d.rise or 0),
    clip = d.clip,
    fill = d.fill,
    grow = d.grow,
  }
end

-- The preview and its text are canvases, not labels: changing a label's text
-- makes Aseprite resize the dialog to fit it.
local CANVAS_W, PREVIEW_H, TEXT_H = 160, 100, 50
local previewImage, infoText = nil, ""
local base, baseRect

local function refresh()
  local opts = M.options(readSettings())
  infoText = M.describe(area.width, opts)

  local problem = M.problem(area.width, opts)
  local rect = problem and area or M.footprint(area, opts)
  if not base or rect ~= baseRect then
    base, baseRect = M.rgbCopy(sprite, layer, frame, rect), rect
  end
  if problem then
    previewImage = base
  else
    previewImage = M.preview(base, rect, layer, area, sel, opts)
    local extra = rect.width - area.width
    if extra > 0 and not layer.isBackground then
      local beside = Image(base, Rectangle(area.width, area.y - rect.y, extra, area.height))
      if not beside:isEmpty() then infoText = infoText .. "\nReplaces art to the right." end
    end
    local past = M.pastCanvas(sprite, layer, frame, area, sel, opts, previewImage)
    if past and opts.grow then
      infoText = infoText .. ("\nCanvas grows to %d x %d px."):format(
        sprite.width + past.left + past.right, sprite.height + past.top + past.bottom)
    elseif past then
      infoText = infoText .. "\nRuns past the canvas edge."
    end
  end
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
  :label{ label = "Tile", text = area.width .. " x " .. area.height .. " px" }
  :separator{ text = "Slope" }
  :radio{ id = "up", label = "Direction", text = "Up", selected = settings.direction == "up",
          onclick = refresh }
  :radio{ id = "down", text = "Down", selected = settings.direction == "down", onclick = refresh }
  :radio{ id = "both", text = "Both", selected = settings.direction == "both", onclick = refresh }
  :combobox{ id = "shape", label = "Shape", option = SHAPE_NAMES[settings.shape],
             options = shapeOptions, onchange = refresh }
  :combobox{ id = "length", label = "Length", option = LENGTH_NAMES[settings.length],
             options = lengthOptions, onchange = refresh }
  :separator{ text = "Steps" }
  :number{ id = "steps", label = "Steps", text = tostring(settings.steps), decimals = 0,
           onchange = refresh }
  :number{ id = "stepWidth", label = "Step width (px)", text = tostring(settings.stepWidth),
           decimals = 0, onchange = refresh }
  :number{ id = "rise", label = "Rise per step (px)", text = tostring(settings.rise), decimals = 0,
           onchange = refresh }
  :separator{ text = "Edges" }
  :check{ id = "clip", label = "Pixels", text = "Keep inside selection height",
          selected = settings.clip, onclick = refresh }
  :check{ id = "fill", label = "Gap", text = "Fill under the slope",
          selected = settings.fill, onclick = refresh }
  :check{ id = "grow", label = "Canvas", text = "Grow to fit the slope",
          selected = settings.grow, onclick = refresh }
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

local picked = readSettings()
local opts = M.options(picked)
local problem = M.problem(area.width, opts)
if problem then return app.alert{ title = "Slope Tile", text = problem } end

app.transaction("Slope Tile", function()
  M.apply(sprite, layer, frame, area, sel, opts)
end)
app.refresh()

saveSettings(picked, settings)
