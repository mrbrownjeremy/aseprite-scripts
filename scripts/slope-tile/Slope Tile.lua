-- Slope Tile
-- Builds a slope out of one flat terrain tile. Pick a kind of slope (direction,
-- shape and steepness) and how many tiles long it should be. The tile is
-- repeated to the right and its columns are moved up or down in 1 px steps.
--
-- Use: select one flat tile, run File > Scripts > Slope Tile, pick the options, OK.
--
-- From the command line (whole sprite, or a region):
--   aseprite -b flat.png --script-param direction=hill --script-param length=4 \
--     --script "Slope Tile.lua" --save-as sloped.png
-- Params: direction (up|down|hill|valley), shape (straight|convex|concave),
--         steepness (steep|medium|gentle|verygentle), length (in tiles),
--         even (true|false), clip (true|false), fill (true|false), grow (true|false),
--         x, y, width, height.
-- With sheet=options.png, every kind of slope is drawn in that new file instead,
-- at the given length, and the sprite is left alone.
--
-- https://github.com/mrbrownjeremy/aseprite-scripts

local M = {}

M.SHAPES = { "straight", "convex", "concave" }
M.DIRECTIONS = { "up", "down", "hill", "valley" }
M.STEEPNESS = { "steep", "medium", "gentle", "verygentle" }
-- How many px across for each px up or down, on average.
M.RUNS = { steep = 1, medium = 2, gentle = 4, verygentle = 8 }

local function oneOf(v, list)
  for _, s in ipairs(list) do if s == v then return true end end
  return false
end

-- The options the functions below take, from what the user picks. Hills go up and
-- then down, valleys down and then up.
function M.options(p)
  return { tiles = p.length, run = M.RUNS[p.steepness], shape = p.shape,
           even = p.even, clip = p.clip, fill = p.fill, grow = p.grow,
           dir = (p.direction == "down" or p.direction == "valley") and -1 or 1,
           both = p.direction == "hill" or p.direction == "valley" }
end

-- Width in px of the slope made from a tile `tileW` px wide.
function M.slopeWidth(tileW, opts) return (opts.tiles or 1) * tileW end

-- How many px a slope `width` px wide moves in total, in 1 px steps.
function M.slopeHeight(width, opts)
  return math.max(1, (opts.both and width // 2 or width) // opts.run)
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
-- (up) or a low point (down).
function M.columnOffsets(width, opts)
  local offsets, steps = {}, M.slopeHeight(width, opts)
  local function offsetAt(x, w)
    local t = (x + 0.5) / w
    -- The tiny nudge keeps rounding errors from bumping an exact step up by one.
    local n = math.ceil(steps * progress(t, opts.dir, opts.shape) - 1e-9)
    return math.max(1, n) * opts.dir
  end
  local left = opts.both and width // 2 or width
  for x = 0, left - 1 do offsets[x] = offsetAt(x, left) end
  local right = width - left
  for x = 0, right - 1 do offsets[left + x] = offsetAt(right - 1 - x, right) end
  return offsets
end

-- The pixels of a small line drawing of the slope, for the dialog's buttons: a list
-- of {x, y} inside a `size` x `size` box, y growing downward, centered up and down.
function M.iconPixels(size, opts)
  local o = M.columnOffsets(size, opts)
  local lo, hi = math.huge, -math.huge
  for x = 0, size - 1 do lo, hi = math.min(lo, o[x]), math.max(hi, o[x]) end
  local top = (size - (hi - lo + 1)) // 2
  local pixels = {}
  for x = 0, size - 1 do
    -- Fill the rise from the last column, so steep lines don't break up.
    local from, to = o[x], o[x]
    if x > 0 and math.abs(o[x] - o[x - 1]) > 1 then
      from = o[x - 1] + (o[x] > o[x - 1] and 1 or -1)
    end
    for v = math.min(from, to), math.max(from, to) do
      pixels[#pixels + 1] = { x, top + hi - v }
    end
  end
  return pixels
end

-- Whether the tile gets curved around the slope (see `curvedTile`) instead of
-- just having its columns moved. Up to 1 in 4 the columns lose at most 3% of
-- their thickness, so those slopes keep their plain, regular steps.
function M.isCurved(opts)
  local steepest = (opts.shape == "convex" or opts.shape == "concave") and 2 or 1
  return opts.even and opts.run / steepest < 4 or false
end

-- Moving a column up or down keeps its height, so on steep ground the tile gets
-- thin when measured across the slope. This curves the tile around the slope
-- instead: how deep a pixel is in the tile is its distance from the slope's line,
-- and which tile column it uses is how far along that line it is. So the ground
-- is equally thick, and its texture equally dense, everywhere.
--
-- Returns a function giving the tile's column and depth for the middle of the pixel
-- in column `x`, `y` rows below the flat ground's surface, or nil if it's above the
-- slope or deeper than `maxDepth`. Both start at 0.
local function curvedTile(width, tileW, opts, maxDepth)
  -- The slope's line as points 1 px apart, with y growing downward.
  local height = M.slopeHeight(width, opts)
  local half = opts.both and width / 2 or width
  local line, along = {}, { [0] = 0 }
  for x = 0, width do
    local t = x / half
    if t > 1 then t = 2 - t end
    line[x] = -height * progress(t, opts.dir, opts.shape) * opts.dir
    if x > 0 then along[x] = along[x - 1] + math.sqrt(1 + (line[x] - line[x - 1]) ^ 2) end
  end
  -- A slope is longer than it is wide. Use a whole number of tiles along it, so
  -- both ends match the tiles next to them.
  local tiles = math.max(1, math.floor(along[width] / tileW + 0.5))
  local scale = tiles * tileW / along[width]

  return function(x, y)
    local px, py = x + 0.5, y + 0.5
    if py < (line[x] + line[x + 1]) / 2 then return end
    -- The nearest point on the line, looking outward from the pixel's own column
    -- until nothing further away can be nearer.
    local best, at = math.huge, 0
    local function try(i)
      if i < 0 or i >= width then return end
      local dy = line[i + 1] - line[i]
      local t = ((px - i) + (py - line[i]) * dy) / (1 + dy * dy)
      t = math.max(0, math.min(1, t))
      local ex, ey = i + t - px, line[i] + t * dy - py
      local d = ex * ex + ey * ey
      if d < best then best, at = d, along[i] + t * (along[i + 1] - along[i]) end
    end
    try(x)
    local r = 1
    while r < width and (r - 0.5) * (r - 0.5) < best do
      try(x - r)
      try(x + r)
      r = r + 1
    end
    local depth = math.floor(math.sqrt(best))
    if depth < maxDepth then return math.floor(at * scale) % tileW, depth end
  end
end

local MAX_SIZE = 4096

-- What's wrong with the options for a tile this wide, or nil if they're fine.
function M.problem(tileW, opts)
  if opts.tiles < 1 then return "Length must be 1 or more." end
  if M.slopeWidth(tileW, opts) > MAX_SIZE then
    return "That slope is too long. The limit is " .. MAX_SIZE .. " px."
  end
end

-- Everything the slope can touch, in sprite coordinates: the tile itself, the
-- tiles added to its right, and the rows strips move into.
function M.footprint(area, opts)
  local width = M.slopeWidth(area.width, opts)
  local move = opts.clip and 0 or M.slopeHeight(width, opts)
  return Rectangle(area.x, area.y - (opts.dir == 1 and move or 0), width, area.height + move)
end

-- What the options will do, in two short lines.
function M.describe(tileW, opts)
  local problem = M.problem(tileW, opts)
  if problem then return problem end
  local width, up = M.slopeWidth(tileW, opts), opts.dir == 1
  local shape = opts.shape or "straight"
  local kind = opts.both and (up and "hill" or "valley") or (up and "slope up" or "slope down")
  return ("%s %s: %d %s, %d px.\n%s %d px."):format(
    shape:sub(1, 1):upper() .. shape:sub(2), kind,
    opts.tiles, opts.tiles == 1 and "tile" or "tiles", width,
    up and "Rises" or "Drops", M.slopeHeight(width, opts))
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

M.DEFAULTS = { version = 3, direction = "up", shape = "straight", steepness = "gentle",
               length = 1, even = true, clip = false, fill = false, grow = false }

-- Settings saved by version 2, which had a step width and a rise (negative to turn
-- the slope over) instead of a steepness, and one direction for hills and valleys.
local function fromVersion2(old)
  local s = {}
  for k in pairs(M.DEFAULTS) do s[k] = old[k] end
  local turned = type(old.rise) == "number" and old.rise < 0
  if old.direction == "both" then s.direction = turned and "valley" or "hill" end
  local w = type(old.stepWidth) == "number" and old.stepWidth or 4
  s.steepness = w < 2 and "steep" or w < 4 and "medium" or w < 8 and "gentle" or "verygentle"
  return s
end

-- Saved settings with anything missing or unusable replaced by its default.
function M.cleanSettings(saved)
  if saved and saved.version == 2 then saved = fromVersion2(saved) end
  local s = {}
  for k, default in pairs(M.DEFAULTS) do
    local v = saved and saved[k]
    if type(v) ~= type(default) then v = default end
    s[k] = v
  end
  s.version = M.DEFAULTS.version
  if not oneOf(s.direction, M.DIRECTIONS) then s.direction = M.DEFAULTS.direction end
  if not oneOf(s.shape, M.SHAPES) then s.shape = M.DEFAULTS.shape end
  if not oneOf(s.steepness, M.STEEPNESS) then s.steepness = M.DEFAULTS.steepness end
  s.length = math.floor(s.length)
  if s.length < 1 then s.length = M.DEFAULTS.length end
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

  local function put(x, ty, v, onlyEmpty)
    local ix, iy = area.x + x - ox, ty - oy
    if ix < 0 or ix >= img.width or iy < 0 or iy >= img.height then return end
    if opts.clip and not inMask[x % area.width][ty] then return end
    if onlyEmpty then
      local old = img:getPixel(ix, iy)
      if not isEmpty(old) and old ~= clear then return end
    end
    img:drawPixel(ix, iy, v)
  end

  for x = 0, width - 1 do
    local ix = area.x + x - ox
    if ix >= 0 and ix < img.width then
      for _, p in ipairs(tile[x % area.width]) do
        local iy = p[1] - oy
        if iy >= 0 and iy < img.height then img:drawPixel(ix, iy, clear) end
      end
    end
  end

  -- The lowest row the slope can reach.
  local base = bottom
  if opts.dir == -1 and not opts.clip then base = base + M.slopeHeight(width, opts) end

  if M.isCurved(opts) then
    -- The slope's line follows the top of the tile's art.
    local surface
    local rows = {}
    for col = 0, area.width - 1 do
      rows[col] = {}
      for _, p in ipairs(tile[col]) do
        if not isEmpty(p[2]) then
          rows[col][p[1]] = p[2]
          surface = math.min(surface or p[1], p[1])
        end
      end
    end
    if not surface then return end
    local find = curvedTile(width, area.width, opts, bottom - surface + 1)
    for x = 0, width - 1 do
      local last
      local inside = false
      for ty = surface - math.max(0, offsets[x]) - 1, base do
        local col, depth
        if not inside or inside == ty - 1 then col, depth = find(x, ty - surface) end
        if col then
          inside = ty
          last = rows[col][surface + depth]
          if last then put(x, ty, last) end
        elseif inside and opts.fill and last then
          put(x, ty, last, true)
        end
      end
    end
    return
  end

  for x = 0, width - 1 do
    local pixels = tile[x % area.width]
    for _, p in ipairs(pixels) do
      if not isEmpty(p[2]) then put(x, p[1] - offsets[x], p[2]) end -- image y grows downward
    end
    -- Carry the column's lowest pixel down to the slope's base, through
    -- whatever is empty. A tile with nothing on its bottom row has no gap.
    local last = pixels[#pixels]
    if opts.fill and last and not isEmpty(last[2]) then
      for ty = last[1] - offsets[x] + 1, base do put(x, ty, last[2], true) end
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

------------------------------------------------------------------------------
-- Sheet of options
------------------------------------------------------------------------------
-- Every direction, shape and steepness at one length. Each steepness gets two rows,
-- steepest first: up and down slopes, then hills and valleys, which are half as tall.
local SHEET_ROWS = { { "up", "down" }, { "hill", "valley" } }
local SHEET_COLUMNS = #SHEET_ROWS[1] * #M.SHAPES

local function sheetWidth(tileW, length) return (SHEET_COLUMNS * (length + 1) + 1) * tileW end

-- Why there can't be a sheet for this tile and these settings, or nil if there can.
function M.sheetProblem(tileW, settings)
  if settings.length < 1 then return "Length must be 1 or more." end
  if sheetWidth(tileW, settings.length) > MAX_SIZE then
    local longest = (MAX_SIZE // tileW - 1) // SHEET_COLUMNS - 1
    if longest < 1 then return "That tile is too wide for a sheet." end
    return ("That's too long for a sheet. The longest that fits is %d %s."):format(
      longest, longest == 1 and "tile" or "tiles")
  end
end

-- Where everything goes on the sheet: its width and height, and a list of slopes, each
-- with its options and the `area` its tile starts from. Everything is one tile apart,
-- below a copy of the flat tile. `settings` gives the length, even, clip and fill.
function M.sheetLayout(tileW, tileH, settings)
  local slopes, y = {}, 3 * tileH
  for _, steepness in ipairs(M.STEEPNESS) do
    for _, directions in ipairs(SHEET_ROWS) do
      local x, rowH = tileW, 0
      local row = {}
      for _, direction in ipairs(directions) do
        for _, shape in ipairs(M.SHAPES) do
          local opts = M.options{ direction = direction, shape = shape, steepness = steepness,
            length = settings.length, even = settings.even, clip = settings.clip,
            fill = settings.fill }
          local h = M.footprint(Rectangle(0, 0, tileW, tileH), opts).height
          rowH = math.max(rowH, math.ceil(h / tileH) * tileH)
          row[#row + 1] = { direction = direction, shape = shape, steepness = steepness,
                            opts = opts, x = x, height = h }
          x = x + (settings.length + 1) * tileW
        end
      end
      -- A row's slopes all stand on the same line, which is on the tile grid.
      for _, slope in ipairs(row) do
        local top = y + rowH - slope.height
        if slope.opts.dir == 1 then top = y + rowH - tileH end
        slope.area = Rectangle(slope.x, top, tileW, tileH)
        slopes[#slopes + 1] = slope
      end
      y = y + rowH + tileH
    end
  end
  return { width = sheetWidth(tileW, settings.length), height = y, slopes = slopes }
end

-- Make a new sprite with every kind of slope, from the tile in `area`. The sprite the
-- tile comes from isn't changed. Returns the new sprite, which isn't saved yet.
function M.makeSheet(sprite, layer, frame, area, mask, settings)
  -- The sheet has the same colors as the sprite. The one exception is an indexed
  -- background, where the transparent color can be in use as a normal one.
  local mode = sprite.colorMode
  local toRgb = layer.isBackground and mode == ColorMode.INDEXED
  if toRgb then mode = ColorMode.RGB end
  local empty = mode == ColorMode.INDEXED and sprite.transparentColor or 0

  local tile = Image(area.width, area.height, mode)
  tile:clear(empty)
  local cel = layer:cel(frame)
  local rgb = toRgb and M.rgbCopy(sprite, layer, frame, area)
  for y = 0, area.height - 1 do
    for x = 0, area.width - 1 do
      if cel and (not mask or mask:contains(area.x + x, area.y + y)) then
        local ix, iy = area.x + x - cel.position.x, area.y + y - cel.position.y
        if rgb then
          tile:drawPixel(x, y, rgb:getPixel(x, y))
        elseif ix >= 0 and iy >= 0 and ix < cel.image.width and iy < cel.image.height then
          tile:drawPixel(x, y, cel.image:getPixel(ix, iy))
        end
      end
    end
  end

  local function isEmpty(v)
    if mode == ColorMode.RGB then return app.pixelColor.rgbaA(v) == 0
    elseif mode == ColorMode.GRAY then return app.pixelColor.grayaA(v) == 0 end
    return v == empty
  end
  local layout = M.sheetLayout(area.width, area.height, settings)
  local img = Image(layout.width, layout.height, mode)
  img:clear(empty)
  local function putTile(x, y)
    for it in tile:pixels() do img:drawPixel(x + it.x, y + it.y, it()) end
  end
  putTile(area.width, area.height)
  for _, slope in ipairs(layout.slopes) do
    putTile(slope.area.x, slope.area.y)
    drawSlope(img, 0, 0, slope.area, nil, slope.opts, empty, isEmpty)
  end

  local palette, colorSpace, transparent = sprite.palettes[1], sprite.colorSpace, sprite.transparentColor
  local folder, title = app.fs.filePath(sprite.filename), app.fs.fileTitle(sprite.filename)
  local sheet = Sprite(layout.width, layout.height, mode)
  app.transaction("Slope Tile Sheet", function()
    sheet.filename = app.fs.joinPath(folder, title .. "-slopes.aseprite")
    sheet:assignColorSpace(colorSpace)
    sheet:setPalette(palette)
    if mode == ColorMode.INDEXED then sheet.transparentColor = transparent end
    sheet.gridBounds = Rectangle(0, 0, area.width, area.height)
    sheet.layers[1].name = "Slopes"
    sheet:newCel(sheet.layers[1], 1, img, Point(0, 0))
  end)
  return sheet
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
  if p.steps or p.stepwidth or p.rise then
    print("Slope Tile: steps, stepwidth and rise are now steepness and length.")
    return
  end
  local picked = {
    direction = p.direction or "up",
    shape = p.shape or "straight",
    steepness = p.steepness or "gentle",
    length = tonumber(p.length or 1),
    even = p.even == nil or truthy(p.even),
    clip = truthy(p.clip),
    fill = truthy(p.fill),
  }
  -- The slope needs the room, so the canvas grows unless told not to.
  if p.grow then picked.grow = truthy(p.grow) else picked.grow = true end
  for name, list in pairs({ direction = M.DIRECTIONS, shape = M.SHAPES, steepness = M.STEEPNESS }) do
    if not oneOf(picked[name], list) then
      print("Slope Tile: " .. name .. " must be " .. table.concat(list, ", ") .. ".")
      return
    end
  end
  if not picked.length or picked.length ~= math.floor(picked.length) then
    print("Slope Tile: length must be a whole number of tiles.")
    return
  end
  picked.length = math.floor(picked.length)
  if p.sheet then
    local problem = M.sheetProblem(area.width, picked)
    if problem then print("Slope Tile: " .. problem) return end
    local sheet = M.makeSheet(sprite, layer, app.frame, area, nil, picked)
    sheet:saveCopyAs(p.sheet)
    sheet:close()
    return
  end
  local opts = M.options(picked)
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
      for _, k in ipairs({ "stepWidth", "rise" }) do SLOPE_TILE_SETTINGS[k] = saved[k] end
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

local SHAPE_NAMES = { straight = "Straight", convex = "Convex", concave = "Concave" }
local STEEPNESS_NAMES = { steep = "1 in 1", medium = "1 in 2", gentle = "1 in 4",
                          verygentle = "1 in 8" }
-- Picked with the drawn buttons below, which aren't part of dlg.data.
local picks = { shape = settings.shape, steepness = settings.steepness }

local dlg = Dialog{ title = "Slope Tile" }

local function readSettings()
  local d = dlg.data
  return {
    version = M.DEFAULTS.version,
    direction = d.up and "up" or d.down and "down" or d.hill and "hill" or "valley",
    shape = picks.shape,
    steepness = picks.steepness,
    length = math.floor(d.length or 0),
    even = d.even,
    clip = d.clip,
    fill = d.fill,
    grow = d.grow,
  }
end

-- The preview and its text are canvases, not labels: changing a label's text
-- makes Aseprite resize the dialog to fit it.
local CANVAS_W, PREVIEW_H, TEXT_H = 160, 100, 40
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
  for y = 0, gc.height - 1, size do
    for x = 0, gc.width - 1, size do
      gc.color = ((x + y) // size) % 2 == 0 and CHECK_LIGHT or CHECK_DARK
      gc:fillRect(Rectangle(x, y, size, size))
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

-- Aseprite's number fields have no arrows, so these are drawn, with its own
-- button art. `name` is "down" or "up".
local arrowHeld

local function arrowButton(name)
  return {
    id = name .. "Arrow", width = 18, height = 16, hexpand = false, vexpand = false,
    onpaint = function(ev)
      local gc, held = ev.context, arrowHeld == name
      gc:drawThemeRect(held and "buttonset_item_pushed" or "buttonset_item_normal",
        Rectangle(0, 0, gc.width, gc.height))
      gc:drawThemeImage("combobox_arrow_" .. name .. (held and "_selected" or ""),
        Point((gc.width - 9) // 2, (gc.height - 8) // 2 - 1))
    end,
    onmousedown = function(ev)
      if ev.button ~= MouseButton.LEFT then return end
      arrowHeld = name
      local length = math.floor(dlg.data.length or 0) + (name == "up" and 1 or -1)
      dlg:modify{ id = "length", text = tostring(math.max(1, length)) }
      refresh()
    end,
    onmouseup = function()
      arrowHeld = nil
      dlg:repaint()
    end,
  }
end

-- Shape and Steepness are rows of buttons that each show a small drawing of the
-- slope they make, in the direction picked above. Aseprite's own buttons can't
-- show a picture or stay pressed in, so these are drawn too. Shape buttons are
-- drawn steep so the curves show; Steepness buttons use the shape picked.
local ICON = 16

local function direction()
  local d = dlg.data
  return d.up and "up" or d.down and "down" or d.hill and "hill" or "valley"
end

local function pickButton(group, key)
  return {
    id = group .. "_" .. key, width = ICON + 8, height = ICON + 6,
    hexpand = false, vexpand = false,
    onpaint = function(ev)
      local gc, on = ev.context, picks[group] == key
      gc:drawThemeRect(on and "buttonset_item_pushed" or "buttonset_item_normal",
        Rectangle(0, 0, gc.width, gc.height))
      local opts = M.options{ direction = direction(),
        shape = group == "shape" and key or picks.shape,
        steepness = group == "steepness" and key or "steep", length = 1 }
      gc.color = on and app.theme.color.button_selected_text or app.theme.color.button_normal_text
      local x0, y0 = (gc.width - ICON) // 2, (gc.height - ICON) // 2
      for _, p in ipairs(M.iconPixels(ICON, opts)) do
        gc:fillRect(Rectangle(x0 + p[1], y0 + p[2], 1, 1))
      end
    end,
    onmousedown = function(ev)
      if ev.button ~= MouseButton.LEFT then return end
      picks[group] = key
      refresh()
    end,
  }
end

-- The name of the picked button, in the space left at the end of its row.
local function pickName(group, names)
  return {
    id = group .. "Name", height = ICON + 6, vexpand = false,
    onpaint = function(ev)
      local gc, text = ev.context, names[picks[group]]
      gc.color = app.theme.color.text
      gc:fillText(text, 4, (gc.height - gc:measureText(text).height) // 2)
    end,
  }
end

dlg
  :label{ label = "Tile", text = area.width .. " x " .. area.height .. " px" }
  :separator{ text = "Slope" }
  :radio{ id = "up", label = "Direction", text = "Up", selected = settings.direction == "up",
          onclick = refresh }
  :radio{ id = "down", text = "Down", selected = settings.direction == "down", onclick = refresh }
  :radio{ id = "hill", text = "Hill", selected = settings.direction == "hill", onclick = refresh }
  :radio{ id = "valley", text = "Valley", selected = settings.direction == "valley",
          onclick = refresh }
  :newrow()
for i, key in ipairs(M.SHAPES) do
  local b = pickButton("shape", key)
  if i == 1 then b.label = "Shape" end
  dlg:canvas(b)
end
dlg:canvas(pickName("shape", SHAPE_NAMES))
dlg:newrow()
for i, key in ipairs(M.STEEPNESS) do
  local b = pickButton("steepness", key)
  if i == 1 then b.label = "Steepness" end
  dlg:canvas(b)
end
dlg:canvas(pickName("steepness", STEEPNESS_NAMES))
dlg
  :number{ id = "length", label = "Length (tiles)", text = tostring(settings.length),
           decimals = 0, onchange = refresh }
  :canvas(arrowButton("down"))
  :canvas(arrowButton("up"))
  :check{ id = "even", label = "Thickness", text = "Keep even on steep slopes",
          selected = settings.even, onclick = refresh }
  :separator{ text = "Edges" }
  :check{ id = "clip", label = "Pixels", text = "Keep inside selection height",
          selected = settings.clip, onclick = refresh }
  :check{ id = "fill", label = "Gap", text = "Fill under the slope",
          selected = settings.fill, onclick = refresh }
  :check{ id = "grow", label = "Canvas", text = "Grow to fit the slope",
          selected = settings.grow, onclick = refresh }
  -- A tab has its own layout, without the column for labels, so the preview gets
  -- the dialog's full width.
  :tab{ id = "previewTab", text = "Preview" }
  :canvas{ id = "preview", width = CANVAS_W, height = PREVIEW_H, onpaint = paintPreview }
  :newrow()
  :canvas{ id = "info", width = CANVAS_W, height = TEXT_H, vexpand = false, onpaint = paintText }
  :endtabs{ id = "tabs" } -- draws a line of its own
  :button{ id = "ok", text = "OK", focus = true }
  :button{ id = "sheet", text = "All to New File" }
  :button{ id = "cancel", text = "Cancel" }

refresh()
dlg:show()

if not dlg.data.ok and not dlg.data.sheet then return end

local picked = readSettings()
if dlg.data.sheet then
  local problem = M.sheetProblem(area.width, picked)
  if problem then return app.alert{ title = "Slope Tile", text = problem } end
  local sheet = M.makeSheet(sprite, layer, frame, area, sel, picked)
  -- The new tab only picks up the sheet's name when the active sprite changes.
  app.sprite = sprite
  app.sprite = sheet
  app.refresh()
  return saveSettings(picked, settings)
end

local opts = M.options(picked)
local problem = M.problem(area.width, opts)
if problem then return app.alert{ title = "Slope Tile", text = problem } end

app.transaction("Slope Tile", function()
  M.apply(sprite, layer, frame, area, sel, opts)
end)
app.refresh()

saveSettings(picked, settings)
