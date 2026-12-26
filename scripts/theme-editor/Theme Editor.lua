-- Theme Editor
-- Edit the current theme's sheet.png with a live preview of the interface, then
-- save it as your own theme and switch to it.
--
-- Aseprite already loads a theme sheet's parts (icons, button frames...) as
-- slices when you open it, and writes moved or resized slices back to theme.xml
-- when you save. This window adds the rest. It opens the current theme's sheet
-- by itself, and shows the preview one page at a time (Timeline, Tools,
-- Controls, Window, Cursors), picked with radio buttons, at the interface's
-- own scale.
--   Edit Current   opens the sheet of the theme you're using. The built-in
--                  themes are never changed: you're asked for a name and get
--                  your own copy first.
--   Save as New    copies the open sheet's theme into a new theme (an
--                  extension folder in Aseprite's settings) under a new name.
--   Apply          saves the sheet and reloads the theme, so the real
--                  interface shows your changes. A theme made in this session
--                  needs one restart of Aseprite before it can load.
--   Preview Image  puts the shown page in a new sprite.
-- The preview redraws each time the sheet changes.
--
-- From the command line:
--   aseprite -b --script-param sheet=path/to/sheet.png --script-param out=preview.png \
--     [--script-param page=timeline] [--script-param zoom=2] --script "Theme Editor.lua"
--   aseprite -b --script-param sheet=path/to/sheet.png --script-param name="My Theme" \
--     [--script-param extensions=folder] --script "Theme Editor.lua"
-- The first draws the preview to a PNG; the second saves the sheet as a new
-- theme (into Aseprite's extensions folder unless `extensions` names another).
--
-- https://github.com/mrbrownjeremy/aseprite-scripts

local M = {}

-- Files -----------------------------------------------------------------------

local function readFile(path, mode)
  local f = io.open(path, mode or "r")
  if not f then return nil end
  local s = f:read("a")
  f:close()
  return s
end

local function writeFile(path, data, mode)
  local f = assert(io.open(path, mode or "w"))
  f:write(data)
  f:close()
end

local function norm(p)
  p = app.fs.normalizePath(p)
  return (p:gsub("[/\\]+$", ""))
end

local function isInside(path, dir)
  path, dir = norm(path), norm(dir)
  return path == dir or path:sub(1, #dir + 1) == dir .. app.fs.pathSeparator
end

-- Where extensions live: the user's own (writable) and the built-in ones.
function M.userExtensionsDir()
  return app.fs.joinPath(app.fs.userConfigPath, "extensions")
end

function M.builtinExtensionsDir()
  -- appPath is the program itself. Its data folder sits next to it, in
  -- Contents/Resources on a Mac app, or next to the .app in the Steam build.
  local dir = app.fs.filePath(app.fs.appPath)
  local tries = { app.fs.joinPath(dir, "..", "Resources", "data", "extensions") }
  for _ = 1, 5 do
    tries[#tries + 1] = app.fs.joinPath(dir, "data", "extensions")
    dir = app.fs.filePath(dir)
  end
  for _, p in ipairs(tries) do
    if app.fs.isDirectory(p) then return norm(p) end
  end
end

function M.isBuiltin(path)
  local b = M.builtinExtensionsDir()
  return b ~= nil and isInside(path, b)
end

-- Every theme in the given extensions folders:
-- { id=, dir=, ext=, extDir=, variant=, package= }.
function M.listThemes(roots)
  roots = roots or { M.userExtensionsDir(), M.builtinExtensionsDir() }
  local found = {}
  for _, root in ipairs(roots) do
    if root and app.fs.isDirectory(root) then
      for _, name in ipairs(app.fs.listFiles(root)) do
        local extDir = app.fs.joinPath(root, name)
        local text = readFile(app.fs.joinPath(extDir, "package.json"))
        -- json.decode gives a table-like object: index it, don't ipairs it.
        local ok, themes, pkg = pcall(function()
          local p = json.decode(text)
          return p.contributes.themes, p
        end)
        if text and ok and themes then
          for i = 1, #themes do
            local t = themes[i]
            found[#found + 1] = { id = t.id, variant = t.variant, ext = name, extDir = extDir,
                                  dir = norm(app.fs.joinPath(extDir, t.path or ".")), package = pkg }
          end
        end
      end
    end
  end
  return found
end

function M.findTheme(id, roots)
  for _, t in ipairs(M.listThemes(roots)) do
    if t.id == id then return t end
  end
end

function M.themeForDir(dir, roots)
  dir = norm(dir)
  for _, t in ipairs(M.listThemes(roots)) do
    if t.dir == dir then return t end
  end
end

-- A sprite is a theme sheet when it's a sheet.png with a theme.xml next to it.
function M.isThemeSheet(spr)
  if not spr or spr.filename == "" then return false end
  return app.fs.fileName(spr.filename):lower() == "sheet.png"
     and app.fs.isFile(app.fs.joinPath(app.fs.filePath(spr.filename), "theme.xml"))
end

function M.displayName(t)
  local name = t.package.displayName or t.ext
  if t.variant then name = name .. " (" .. t.variant .. ")" end
  return name
end

-- Theme colors, from theme.xml.
function M.readColors(xmlPath)
  local colors = {}
  local text = readFile(xmlPath) or ""
  for id, hex in text:gmatch('<color%s+id="([^"]+)"%s+value="#(%x+)"') do
    local r, g, b = tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16)
    local a = #hex >= 8 and tonumber(hex:sub(7, 8), 16) or 255
    colors[id] = Color(r, g, b, a)
  end
  return colors
end

-- Preview ---------------------------------------------------------------------

local FALLBACK = {
  text = Color(0, 0, 0), face = Color(211, 203, 190), workspace = Color(125, 146, 158),
  editor_face = Color(101, 85, 97), editor_sprite_border = Color(0, 0, 0),
  tab_active_text = Color(255, 255, 255), tab_normal_text = Color(0, 0, 0),
  window_titlebar_text = Color(255, 255, 255), timeline_normal_text = Color(0, 0, 0),
  timeline_active_text = Color(255, 255, 255), button_normal_text = Color(0, 0, 0),
  button_selected_text = Color(255, 255, 255), textbox_text = Color(0, 0, 0),
  status_bar_face = Color(125, 146, 158), status_bar_text = Color(46, 50, 52),
}

-- What the preview draws from: the sheet flattened to RGB, its parts by name
-- and the theme's colors.
function M.source(spr, frame)
  local img = Image(spr.width, spr.height, ColorMode.RGB)
  img:drawSprite(spr, frame or 1)
  local parts = {}
  for _, s in ipairs(spr.slices) do parts[s.name] = { bounds = s.bounds, center = s.center } end
  local colors = M.readColors(app.fs.joinPath(app.fs.filePath(spr.filename), "theme.xml"))
  return { image = img, parts = parts, colors = colors }
end

-- A drawing surface for one preview page: plain image copies only, since
-- GraphicsContext:fillText on an image's context crashes Aseprite 1.3.18.6.
-- Labels ({ text, color, x, y [, w, h to center in] }) are drawn by the window.
local function surface(src, w, h)
  local d = { out = Image(w, h, ColorMode.RGB), labels = {}, used = {}, W = w, H = h }
  local P, img, out = src.parts, src.image, d.out

  function d.col(id) return src.colors[id] or FALLBACK[id] or Color(255, 0, 255) end
  function d.rect(c, x, y, rw, rh)
    local r = Rectangle(x, y, rw, rh):intersect(out.bounds)
    if r.width > 0 and r.height > 0 then
      out:clear(r, app.pixelColor.rgba(c.red, c.green, c.blue, c.alpha))
    end
  end
  function d.fill(id, x, y, rw, rh) d.rect(d.col(id), x, y, rw, rh) end
  function d.size(id)
    local p = P[id]
    if p then return p.bounds.width, p.bounds.height end
    return 0, 0
  end
  local function blit(srcRect, x, y, bw, bh)
    local piece = Image(img, srcRect)
    if not piece then return end
    if bw ~= piece.width or bh ~= piece.height then piece:resize(bw, bh) end
    out:drawImage(piece, Point(x, y))
  end
  -- A part at its own size; with a width and height, a nine-slice part
  -- stretched to fit (a plain part is stretched as a whole).
  function d.part(id, x, y, pw, ph)
    local p = P[id]
    if not p then return end
    d.used[id] = true
    local b, c = p.bounds, p.center
    if not pw then return blit(b, x, y, b.width, b.height) end
    if not c then return blit(b, x, y, pw, ph) end
    local sx = { 0, c.x, c.x + c.width, b.width }
    local sy = { 0, c.y, c.y + c.height, b.height }
    local dx = { 0, c.x, pw - (b.width - c.x - c.width), pw }
    local dy = { 0, c.y, ph - (b.height - c.y - c.height), ph }
    for j = 1, 3 do
      for i = 1, 3 do
        local sw, sh = sx[i + 1] - sx[i], sy[j + 1] - sy[j]
        local dw, dh = dx[i + 1] - dx[i], dy[j + 1] - dy[j]
        if sw > 0 and sh > 0 and dw > 0 and dh > 0 then
          blit(Rectangle(b.x + sx[i], b.y + sy[j], sw, sh), x + dx[i], y + dy[j], dw, dh)
        end
      end
    end
  end
  function d.icon(id, x, y, bw, bh) -- centered in a box
    local iw, ih = d.size(id)
    d.part(id, x + (bw - iw) // 2, y + (bh - ih) // 2)
  end
  -- A row of parts at their own sizes, centered on a line; returns the end x.
  function d.row(ids, x, y, h, gap)
    for _, id in ipairs(ids) do
      local iw = d.size(id)
      d.icon(id, x, y, iw, h)
      x = x + iw + (gap or 2)
    end
    return x
  end
  function d.text(s, colorId, x, y)
    d.labels[#d.labels + 1] = { text = s, color = d.col(colorId), x = x, y = y }
  end
  function d.textIn(s, colorId, x, y, bw, bh)
    d.labels[#d.labels + 1] = { text = s, color = d.col(colorId), x = x, y = y, w = bw, h = bh }
  end
  -- A tag label: a box in the tag's color, text in black or white to suit.
  -- The window sizes the box to the text; the image gets an estimate.
  function d.tag(s, c, x, y)
    local dark = (c.red * 299 + c.green * 587 + c.blue * 114) / 1000 < 128
    local tc = dark and Color(255, 255, 255) or Color(0, 0, 0)
    d.rect(c, x, y, #s * 5 + 5, 10)
    d.labels[#d.labels + 1] = { text = s, color = tc, bg = c, x = x + 2, y = y + 1 }
  end
  function d.checker(x, y, cw, ch, step)
    step = step or 4
    for yy = 0, ch - 1, step do
      for xx = 0, cw - 1, step do
        local light = ((xx // step) + (yy // step)) % 2 == 0
        d.rect(light and Color(204, 204, 204) or Color(170, 170, 170), x + xx, y + yy,
               math.min(step, cw - xx), math.min(step, ch - yy))
      end
    end
  end
  return d
end

local PAGES = {}
M.PAGES = PAGES
-- Every page is the same size, so switching pages only redraws the canvas.
M.PAGE_W, M.PAGE_H = 240, 176

-- Timeline: every layer state, including selected layers that are hidden,
-- locked or groups, plus tags, onion skin, linked and continuous cels.
PAGES[#PAGES + 1] = { id = "timeline", name = "Timeline", w = M.PAGE_W, h = M.PAGE_H, draw = function(d)
  local TB = 12
  local nameW = 70
  local fx = 3 * TB + nameW
  local frames = 10
  local padX = fx + frames * TB
  d.fill("face", 0, 0, d.W, d.H)

  local function box(x, y, w, state)
    d.part("timeline_" .. (state or "normal"), x, y, w, TB)
  end

  -- Tags, as Aseprite draws them: a label box in the tag's color, and the
  -- tag's brace (the loop range part) under it across its frames.
  d.fill("workspace", fx, 0, d.W - fx, 14)
  d.tag("Walk", Color(0, 0, 0), fx + TB, 0)
  d.part("timeline_loop_range", fx + TB, 10, 5 * TB, 4)
  d.tag("Idle", Color(0, 0, 0), fx + 6 * TB, 0)
  d.part("timeline_loop_range", fx + 6 * TB, 10, 4 * TB, 4)

  -- Header: column icons, gear and onion skin, frame numbers.
  local hy = 14
  local heads = { "timeline_open_eye_normal", "timeline_open_padlock_normal", "timeline_continuous_normal" }
  for i, id in ipairs(heads) do box((i - 1) * TB, hy, TB); d.icon(id, (i - 1) * TB, hy, TB, TB) end
  box(3 * TB, hy, nameW - 2 * TB)
  box(fx - 2 * TB, hy, TB, "hover"); d.icon("timeline_gear_active", fx - 2 * TB, hy, TB, TB)
  box(fx - TB, hy, TB, "active"); d.icon("timeline_onionskin_active", fx - TB, hy, TB, TB)
  for f = 1, frames do
    local x = fx + (f - 1) * TB
    local state = (f >= 2 and f <= 4) and "active" or (f == 6 and "hover" or (f == 8 and "clicked" or nil))
    box(x, hy, TB, state)
    local tc = (state == "active" or state == "clicked") and "timeline_active_text" or "timeline_normal_text"
    d.textIn(tostring(f), tc, x, hy, TB, TB)
  end
  d.part("timeline_onionskin_range", fx, hy, 5 * TB, TB)
  d.part("timeline_drop_frame_deco", fx + 9 * TB - 1, hy)
  d.part("timeline_padding_tr", padX, hy, d.W - padX, TB)

  -- Layers. sel = selected (drawn active); cels: k keyframe, e empty,
  -- c continued (from the left/right/both), l linked, f focused, z z-index.
  local layers = {
    { name = "Background", eye = true, lock = true, cont = true, cels = "kcccekeeee" },
    { name = "Group", eye = true, cont = true, group = "open" },
    { name = "Sketch", eye = false, cont = true, indent = true, cels = "keeekeeeee", hover = true },
    { name = "Ink", eye = true, lock = true, cont = false, indent = true, cels = "kzkkeeeeek" },
    { name = "Color", eye = true, cont = true, sel = true, cels = "klllefeeee" },
    { name = "Hidden", eye = false, lock = true, cont = false, sel = true, cels = "kekcceeeee" },
    { name = "Shapes", eye = true, cont = true, sel = true, group = "open" },
    { name = "Folder", eye = true, cont = true, sel = true, group = "closed" },
    { name = "Old", eye = true, cont = true, group = "closed", clicked = true },
    { name = "Reference", eye = false, cont = true, textOnly = true, cels = "keeeeeeeee" },
  }
  for r, L in ipairs(layers) do
    local y = hy + r * TB
    local a = L.sel
    local s = a and "_active" or "_normal"
    local st = a and "active" or nil
    box(0, y, TB, L.clicked and "clicked" or (a and r == 5 and "active_hover" or st))
    d.icon((L.eye and "timeline_open_eye" or "timeline_closed_eye") .. s, 0, y, TB, TB)
    box(TB, y, TB, st)
    d.icon((L.lock and "timeline_closed_padlock" or "timeline_open_padlock") .. s, TB, y, TB, TB)
    box(2 * TB, y, TB, st)
    d.icon((L.cont and "timeline_continuous" or "timeline_discontinuous") .. s, 2 * TB, y, TB, TB)
    if L.textOnly then d.part("timeline_none", 3 * TB, y, nameW, TB)
    else box(3 * TB, y, nameW, L.hover and "hover" or st) end
    local nx = 3 * TB + 2 + (L.indent and 6 or 0)
    if L.group then
      d.icon("timeline_" .. L.group .. "_group" .. s, nx - 2, y, TB, TB)
      nx = nx + TB - 1
    end
    d.text(L.name, a and "timeline_active_text" or "timeline_normal_text", nx, y + 2)
    for f = 1, frames do
      local x = fx + (f - 1) * TB
      local selCel = a and f >= 2 and f <= 4
      local cs = selCel and "_active" or "_normal"
      box(x, y, TB, selCel and "active" or nil)
      local c = L.cels and L.cels:sub(f, f) or ""
      local nextC = L.cels and L.cels:sub(f + 1, f + 1) or ""
      if c == "k" or c == "z" then
        if nextC == "c" then d.part("timeline_from_right" .. cs, x, y, TB, TB) end
        d.icon("timeline_keyframe" .. cs, x, y, TB, TB)
        if c == "z" then d.part("timeline_zindex", x + TB - 7, y + 1) end
      elseif c == "c" then
        d.part((nextC == "c" and "timeline_from_both" or "timeline_from_left") .. cs, x, y, TB, TB)
      elseif c == "l" then
        local prevL, nextL = L.cels:sub(f - 1, f - 1) == "l", nextC == "l"
        d.icon("timeline_keyframe" .. cs, x, y, TB, TB)
        local link = (prevL and nextL) and "both_links" or (nextL and "right_link" or "left_link")
        d.part("timeline_" .. link .. "_active", x, y, TB, TB)
      elseif c == "e" or c == "f" then
        if c == "f" then d.part("timeline_focused", x, y, TB, TB) end
        d.icon("timeline_empty_frame" .. cs, x, y, TB, TB)
      end
    end
    local pad = (r == #layers) and "timeline_padding_br" or "timeline_padding"
    d.part(pad, padX, y, d.W - padX, TB)
  end
  local by = hy + (#layers + 1) * TB
  d.part("timeline_padding_bl", 0, by, padX, 2)
  -- The gear and onion skin buttons when they're off.
  local oy = by + 2
  d.text("Off", "text", fx - 2 * TB - 18, oy + 2)
  box(fx - 2 * TB, oy, TB); d.icon("timeline_gear", fx - 2 * TB, oy, TB, TB)
  box(fx - TB, oy, TB); d.icon("timeline_onionskin", fx - TB, oy, TB, TB)
  d.part("timeline_drop_layer_deco", 0, hy + 9 * TB - 1, fx, 3)
end }

-- Tools, and the context bar each tool shows.
PAGES[#PAGES + 1] = { id = "tools", name = "Tools", w = M.PAGE_W, h = M.PAGE_H, draw = function(d)
  d.fill("face", 0, 0, d.W, d.H)
  local BH = 16
  -- Button-set items in each state. Neighbors share their border line, as in
  -- Aseprite's own button sets.
  local function set(ids, x, y, states)
    for i, id in ipairs(ids) do
      local iw = math.max(d.size(id) + 6, 14)
      d.part("buttonset_item_" .. (states and states[i] or "normal"), x, y, iw, BH)
      d.icon(id, x, y - 1, iw, BH)
      x = x + iw - 1
    end
    return x + 5
  end
  -- Context bar for a brush tool.
  local y = 2
  local x = 2
  d.part("drop_down_button_left_normal", x, y, 18, BH); d.icon("outline_circle", x, y, 18, BH)
  d.part("drop_down_button_right_normal", x + 18, y, 9, BH); d.icon("icon_arrow_down", x + 18, y, 9, BH)
  x = x + 31
  d.part("sunken_mini_normal", x, y + 2, 20, 12); d.text("1", "textbox_text", x + 3, y + 3)
  d.part("spin_up", x + 14, y + 3); d.part("spin_down", x + 14, y + 9)
  x = x + 24
  x = set({ "ink_simple", "ink_alpha_compositing", "ink_copy_color", "ink_lock_alpha", "ink_shading" }, x, y,
          { "active", "hot", "normal", "pushed", "focused" })
  x = set({ "dynamics", "dynamics_on" }, x, y, { "normal", "hot_focused" })
  set({ "linear_gradient", "radial_gradient" }, x, y, { "active", "normal" })

  -- Context bar for selection and moving.
  y = y + 20; x = 2
  x = set({ "selection_replace", "selection_add", "selection_subtract", "selection_intersect" }, x, y,
          { "active", "normal", "normal", "normal" })
  x = set({ "selection_opaque", "selection_masked" }, x, y, { "active", "normal" })
  local pivots = { "pivot_northwest", "pivot_north", "pivot_northeast", "pivot_west", "pivot_center",
                   "pivot_east", "pivot_southwest", "pivot_south", "pivot_southeast" }
  d.part("buttonset_item_normal", x, y, 16, BH); d.icon("pivot_center", x, y, 16, BH)
  x = x + 20
  x = set({ "drop_pixels_ok", "drop_pixels_ok_selected", "drop_pixels_drop", "drop_pixels_drop_selected",
            "drop_pixels_cancel", "drop_pixels_cancel_selected" }, x, y)
  set({ "tiles", "tiles_manual", "tiles_auto", "tiles_stack" }, x, y, { "normal", "active", "normal", "normal" })

  -- Symmetry and outline options.
  y = y + 20; x = 2
  x = set({ "no_symmetry", "horizontal_symmetry", "vertical_symmetry", "right_diagonal_symmetry",
            "left_diagonal_symmetry" }, x, y, { "normal", "active", "normal", "normal", "normal" })
  x = set({ "outline_circle", "outline_square", "outline_horizontal", "outline_vertical" }, x, y,
          { "active", "normal", "normal", "normal" })
  x = set({ "outline_empty_pixel", "outline_full_pixel" }, x, y, { "normal", "active" })
  d.part("unpinned", x, y + 4); d.part("pinned", x + 10, y + 4)

  -- Drop-down buttons when hovered, focused and pressed.
  y = y + 20; x = 2
  for _, st in ipairs({ "hot", "focused", "selected" }) do
    d.part("drop_down_button_left_" .. st, x, y, 18, BH); d.icon("outline_square", x, y, 18, BH)
    d.part("drop_down_button_right_" .. st, x + 18, y, 9, BH); d.icon("icon_arrow_down", x + 18, y, 9, BH)
    x = x + 31
  end

  -- A selection being moved, with its handles and the pivot grid.
  local sx, sy, sw, sh = 160, 44, 40, 22
  d.fill("editor_face", sx - 8, sy - 6, sw + 16, sh + 12)
  d.checker(sx, sy, sw, sh)
  local hw, hh = d.size("transformation_handle")
  for _, p in ipairs({ { 0, 0 }, { sw // 2, 0 }, { sw, 0 }, { 0, sh // 2 }, { sw, sh // 2 },
                       { 0, sh }, { sw // 2, sh }, { sw, sh } }) do
    d.part("transformation_handle", sx + p[1] - hw // 2, sy + p[2] - hh // 2)
  end
  local pw, ph = d.size("pivot_handle")
  d.part("pivot_handle", sx + sw // 2 - pw // 2, sy + sh // 2 - ph // 2)
  for i, id in ipairs(pivots) do
    d.part(id, 210 + ((i - 1) % 3) * 8, 44 + ((i - 1) // 3) * 8)
  end

  -- The toolbar: every tool, with hot, pushed and last buttons.
  local tools = { "tool_rectangular_marquee", "tool_elliptical_marquee", "tool_lasso", "tool_polygonal_lasso",
    "tool_magic_wand", "tool_pencil", "tool_spray", "tool_eraser", "tool_eyedropper", "tool_hand",
    "tool_move", "tool_zoom", "tool_slice", "tool_paint_bucket", "tool_gradient", "tool_line",
    "tool_curve", "tool_rectangle", "tool_filled_rectangle", "tool_ellipse", "tool_filled_ellipse",
    "tool_contour", "tool_polygon", "tool_text", "tool_blur", "tool_jumble",
    "tool_configuration", "tool_minieditor", "tool_timeline" }
  local tx, ty = 2, 84
  for i, id in ipairs(tools) do
    local col, rowN = (i - 1) % 15, (i - 1) // 15
    local x2, y2 = tx + col * 16, ty + rowN * 16
    local state = (id == "tool_pencil") and "pushed" or ((id == "tool_eraser") and "hot" or "normal")
    if i > #tools - 3 then state = "last" end
    d.part("toolbutton_" .. state, x2, y2, 16, 16)
    d.icon(id, x2, y2, 16, 16)
  end
end }

-- Dialog controls in each state.
PAGES[#PAGES + 1] = { id = "controls", name = "Controls", w = M.PAGE_W, h = M.PAGE_H, draw = function(d)
  d.fill("workspace", 0, 0, d.W, d.H)
  local wx, wy, ww, wh = 2, 2, 150, 172
  d.part("window", wx, wy, ww, wh)
  d.text("Dialog", "window_titlebar_text", wx + 5, wy + 3)
  local bx = wx + ww - 3
  for _, b in ipairs({ { "window_close_icon", "normal" }, { "window_help_icon", "hot" },
                       { "window_center_icon", "selected" }, { "window_play_icon", "normal" },
                       { "window_stop_icon", "normal" } }) do
    local bw, bh = d.size("window_button_" .. b[2])
    bx = bx - bw - 1
    d.part("window_button_" .. b[2], bx, wy + 2)
    d.icon(b[1], bx, wy + 2, bw, bh)
  end
  local x, y = wx + 6, wy + 18
  -- Buttons.
  local bw = 33
  for i, st in ipairs({ "normal", "hot", "focused", "selected" }) do
    d.part("button_" .. st, x + (i - 1) * (bw + 2), y, bw, 15)
    d.textIn(({ "OK", "Hover", "Focus", "Down" })[i],
             st == "selected" and "button_selected_text" or "button_normal_text",
             x + (i - 1) * (bw + 2), y, bw, 14)
  end
  y = y + 18
  -- Check boxes and radio buttons.
  local function choice(kind, st, label, cx, cy, focus)
    if focus then d.part(kind .. "_focus", cx - 2, cy - 1, d.TW or 46, 12) end
    d.part(kind .. "_" .. st, cx, cy + 1)
    d.text(label, st == "disabled" and "disabled" or "text", cx + 11, cy)
  end
  choice("check", "normal", "Off", x, y)
  choice("check", "selected", "On", x + 46, y, true)
  choice("check", "disabled", "Off", x + 92, y)
  y = y + 13
  choice("radio", "normal", "Off", x, y)
  choice("radio", "selected", "On", x + 46, y, true)
  choice("radio", "disabled", "Off", x + 92, y)
  y = y + 14
  -- Separator.
  d.text("Fields", "separator_label", x, y)
  d.part("separator_horz", x + 30, y + 2, 104, 5)
  y = y + 10
  -- Text fields and a combo box.
  d.part("sunken_normal", x, y, 64, 12); d.text("Text", "textbox_text", x + 4, y + 2)
  d.part("sunken_focused", x + 68, y, 64, 12); d.text("Focused", "textbox_text", x + 72, y + 2)
  y = y + 14
  d.part("sunken2_normal", x, y, 64, 14); d.text("Combo", "textbox_text", x + 4, y + 3)
  d.part("button_normal", x + 64, y, 14, 14); d.icon("combobox_arrow_down", x + 64, y, 14, 14)
  d.part("sunken2_focused", x + 82, y, 36, 14)
  d.part("sunken_mini_normal", x + 120, y, 6, 14)
  d.part("sunken_mini_focused", x + 128, y, 6, 14)
  y = y + 16
  -- Every combo box arrow.
  local ax = x
  for _, dir in ipairs({ "down", "up", "left", "right" }) do
    for _, st in ipairs({ "", "_selected", "_disabled" }) do
      d.part("combobox_arrow_" .. dir .. st, ax, y)
      ax = ax + 11
    end
  end
  y = y + 11
  -- Sliders.
  d.part("slider_full", x, y, 50, 12); d.part("slider_empty", x + 50, y, 16, 12)
  d.textIn("75", "button_selected_text", x, y, 66, 12)
  d.part("slider_full_focused", x + 70, y, 30, 12); d.part("slider_empty_focused", x + 100, y, 36, 12)
  d.textIn("50", "button_selected_text", x + 70, y, 66, 12)
  y = y + 14
  d.part("mini_slider_full", x, y, 40, 16); d.part("mini_slider_empty", x + 40, y, 24, 16)
  local tw2 = d.size("mini_slider_thumb")
  d.part("mini_slider_thumb", x + 40 - tw2 // 2, y + 12)
  d.part("mini_slider_full_focused", x + 70, y, 30, 16); d.part("mini_slider_empty_focused", x + 100, y, 36, 16)
  d.part("mini_slider_thumb_focused", x + 100 - tw2 // 2, y + 12)
  y = y + 18
  -- File dialog buttons and icons.
  local fx2 = x
  for _, id in ipairs({ "arrow_circle_cw", "arrow_circle_cw_selected", "newfolder", "newfolder_selected",
                        "list_view", "small_icon_view", "big_icon_view" }) do
    d.part("button_normal", fx2, y, 16, 14); d.icon(id, fx2, y, 16, 14); fx2 = fx2 + 17
  end
  d.row({ "folder_icon_small", "folder_icon_medium" }, fx2 + 2, y, 14)
  y = y + 16
  -- Field icons.
  d.row({ "icon_pos", "icon_size", "icon_selsize", "icon_frame", "icon_clock", "icon_start", "icon_end",
          "icon_angle", "icon_key", "icon_distance", "icon_grid", "icon_save", "icon_save_small" }, x, y, 9, 2)
  y = y + 10
  d.row({ "icon_slice", "icon_aspect_ratio", "icon_delta", "icon_corner_radius", "icon_add", "icon_arrow_down",
          "icon_close", "icon_search", "icon_user_data", "icon_layout", "corner_radius_field" }, x, y, 16, 2)

  -- Right side: a menu, a tooltip, scroll bars, colors, warnings.
  local rx = 156
  d.part("menu", rx, 2, 80, 40)
  d.fill("menuitem_hot_face", rx + 3, 14, 74, 10)
  d.fill("menuitem_highlight_face", rx + 3, 25, 74, 10)
  d.text("New", "menuitem_normal_text", rx + 6, 4)
  d.text("Open", "menuitem_hot_text", rx + 6, 15)
  d.text("Save", "menuitem_highlight_text", rx + 6, 26)
  d.part("tooltip", rx, 50, 80, 18)
  d.part("tooltip_arrow", rx + 20, 44, 14, 10)
  d.text("Tooltip", "text", rx + 6, 54)
  d.part("warning_box", rx, 74)
  d.text("Warning", "text", rx + 14, 74)
  -- Scroll bars: normal, mini, mini hot, see-through on the editor color.
  local sy = 88
  d.part("scrollbar_bg", rx, sy, 12, 50); d.part("scrollbar_thumb", rx, sy + 8, 12, 18)
  d.part("mini_scrollbar_bg", rx + 16, sy, 6, 50); d.part("mini_scrollbar_thumb", rx + 16, sy + 8, 6, 18)
  d.part("mini_scrollbar_bg_hot", rx + 26, sy, 6, 50); d.part("mini_scrollbar_thumb_hot", rx + 26, sy + 8, 6, 18)
  d.fill("editor_face", rx + 36, sy, 24, 50)
  d.part("transparent_scrollbar_bg", rx + 40, sy, 6, 50); d.part("transparent_scrollbar_thumb", rx + 40, sy + 8, 6, 18)
  d.part("transparent_scrollbar_bg_hot", rx + 50, sy, 6, 50)
  d.part("transparent_scrollbar_thumb_hot", rx + 50, sy + 8, 6, 18)
  d.part("separator_vert", rx + 64, sy, 5, 50)
  -- Colors: plain swatches, the selected one, the color wheel marker.
  local cy = 144
  for i, c in ipairs({ { 255, 85, 85 }, { 124, 144, 159 }, { 96, 160, 80 } }) do
    local cx = rx + (i - 1) * 16
    d.rect(Color(c[1], c[2], c[3]), cx + 2, cy + 2, 10, 10)
    d.part(i == 2 and "simple_color_selected" or "simple_color_border", cx, cy, 14, 14)
  end
  for i = 0, 19 do
    d.rect(Color(255 - i * 10, 80 + i * 6, 60 + i * 9), rx + 50 + i, cy, 1, 14)
  end
  d.part("color_wheel_indicator", rx + 58, cy + 5)
end }

-- The main window: tabs, editors, color bar, status bar, home page.
PAGES[#PAGES + 1] = { id = "window", name = "Window", w = M.PAGE_W, h = M.PAGE_H, draw = function(d)
  d.fill("face", 0, 0, d.W, d.H)
  d.text("File Edit Sprite Layer", "text", 4, 1)
  -- The notifications button at the end of the menu bar: no news, then
  -- unread news (red).
  d.fill("flag_normal", d.W - 38, 0, 16, 11); d.part("flag_normal", d.W - 38, 0)
  d.fill("flag_active", d.W - 18, 0, 16, 11); d.part("flag_highlight", d.W - 18, 0)
  local y = 11
  d.fill("workspace", 0, y, d.W, 17)
  -- Tabs: home, active with hovered close, modified, pressed close, filler.
  local x = 0
  d.part("tab_filler", x, y, 2, 12); x = x + 2
  d.part("tab_normal", x, y, 18, 12); d.icon("tab_home_icon_normal", x, y, 18, 12); x = x + 18
  d.part("tab_active", x, y, 64, 12); d.text("sheet.png", "tab_active_text", x + 4, y + 2)
  d.icon("tab_modified_icon_active", x + 50, y, 14, 12)
  x = x + 64
  d.part("tab_normal", x, y, 54, 12); d.text("walk", "tab_normal_text", x + 4, y + 2)
  d.part("tab_icon_bg_hover", x + 40, y); d.icon("tab_close_icon_active", x + 40, y, 14, 12); x = x + 54
  d.part("tab_normal", x, y, 54, 12); d.text("idle", "tab_normal_text", x + 4, y + 2)
  d.part("tab_icon_bg_clicked", x + 40, y); d.icon("tab_close_icon_normal", x + 40, y, 14, 12); x = x + 54
  d.part("tab_filler", x, y, d.W - x - 20, 12)
  d.icon("one_win_icon", d.W - 20, y, 10, 12)
  d.icon("multi_win_icon", d.W - 10, y, 10, 12)
  d.part("tab_bottom_active", 0, y + 12, d.W, 5)

  -- Color bar with palette borders and selections.
  local my = y + 17
  local mh = d.H - my - 9
  d.fill("face", 0, my, 26, mh)
  d.row({ "pal_presets", "pal_options", "pal_sort", "pal_resize" }, 2, my + 1, 6, 1)
  local sw = { { 0, 0, 0 }, { 255, 255, 255 }, { 255, 85, 85 }, { 255, 235, 182 }, { 124, 144, 159 },
               { 101, 85, 97 }, { 96, 160, 80 }, { 80, 120, 200 } }
  for i, c in ipairs(sw) do
    local cx, cy = 3 + ((i - 1) % 2) * 10, my + 9 + ((i - 1) // 2) * 9
    d.rect(Color(c[1], c[2], c[3]), cx, cy, 10, 9)
  end
  d.part("colorbar_selection", 2, my + 8, 12, 11)
  d.part("colorbar_selection_hot", 12, my + 17, 12, 11)
  for i = 0, 3 do d.part("colorbar_" .. i, 2 + (i % 2) * 11, my + 48 + (i // 2) * 11, 11, 11) end
  d.row({ "icon_black", "icon_white", "icon_transparent" }, 1, my + 72, 16, 0)
  d.row({ "icon_rgb", "icon_grayscale", "icon_indexed" }, 1, my + 90, 16, 0)

  -- Two editors: the active one and another view.
  local ex = 26
  local ew = (d.W - ex) // 2
  d.part("editor_selected", ex, my, ew, mh)
  d.fill("editor_face", ex + 3, my + 3, ew - 6, mh - 6)
  d.checker(ex + 14, my + 12, 48, 40)
  d.part("editor_normal", ex + ew, my, d.W - ex - ew, mh)
  d.fill("workspace", ex + ew + 3, my + 3, d.W - ex - ew - 6, mh - 6)
  -- The other view has its own tabs, unfocused: the home tab and a modified one.
  local rtx = ex + ew + 3
  d.part("tab_active", rtx, my + 3, 18, 12); d.icon("tab_home_icon_active", rtx, my + 3, 18, 12)
  d.part("tab_normal", rtx + 18, my + 3, 40, 12); d.text("walk", "tab_normal_text", rtx + 22, my + 5)
  d.icon("tab_modified_icon_normal", rtx + 44, my + 3, 14, 12)
  d.part("tab_bottom_normal", rtx, my + 15, d.W - rtx - 3, 5)
  my = my + 17
  -- The home page's face, and a small Canvas Size anchor grid.
  local hx = ex + ew + 10
  d.row({ "aseprite_face", "aseprite_face_mouse", "aseprite_face_pushed" }, hx, my + 6, 30, 2)
  local anchors = { "canvas_nw", "canvas_n", "canvas_ne", "canvas_w", "canvas_c", "canvas_e",
                    "canvas_sw", "canvas_s", "canvas_se" }
  for i, id in ipairs(anchors) do
    -- A 3x3 button set, neighbors sharing borders, the center one chosen.
    local ax, ay = hx + ((i - 1) % 3) * 15, my + 42 + ((i - 1) // 3) * 15
    d.part(i == 5 and "buttonset_item_active" or "buttonset_item_normal", ax, ay, 16, 16)
    d.icon(id, ax, ay - 1, 16, 16)
  end
  d.part("canvas_empty", hx + 50, my + 42)
  -- The script debugger's buttons.
  d.row({ "debug_continue", "debug_pause", "debug_step_into", "debug_step_over", "debug_step_out",
          "debug_breakpoint" }, hx + 52, my + 50, 8, 2)
  d.part("folder_icon_big", hx + 56, my + 62)

  -- Status bar with the playback buttons.
  d.fill("status_bar_face", 0, d.H - 9, d.W, 9)
  d.text("sheet.png 304x304", "status_bar_text", 4, d.H - 9)
  d.row({ "ani_first", "ani_previous", "ani_play", "ani_stop", "ani_next", "ani_last" },
        d.W - 60, d.H - 9, 9, 3)
end }

-- Every mouse cursor on a checkered canvas.
PAGES[#PAGES + 1] = { id = "cursors", name = "Cursors", w = M.PAGE_W, h = M.PAGE_H, draw = function(d)
  d.checker(0, 0, d.W, d.H, 8)
  local ids = {}
  for name in pairs(d.parts) do
    if name:match("^cursor_") then ids[#ids + 1] = name end
  end
  table.sort(ids)
  for i, id in ipairs(ids) do
    d.part(id, 6 + ((i - 1) % 8) * 29, 8 + ((i - 1) // 8) * 42)
  end
end }

function M.page(id)
  for _, p in ipairs(PAGES) do
    if p.id == id or p.name == id then return p end
  end
  return PAGES[1]
end

-- Draws one page of the preview at 1x. Returns the image, its labels and the
-- set of parts it drew.
function M.render(src, pageId)
  local page = M.page(pageId)
  local d = surface(src, page.w, page.h)
  d.parts = src.parts
  page.draw(d)
  return d.out, d.labels, d.used
end

-- Which page draws each part, first page first.
function M.partPages(src)
  local where = {}
  for _, p in ipairs(PAGES) do
    local _, _, used = M.render(src, p.id)
    for name in pairs(used) do where[name] = where[name] or p.name end
  end
  return where
end

-- The names of the parts whose pixels differ between two renders of a sheet.
function M.changedParts(before, after, parts)
  local names = {}
  if not before or before.width ~= after.width or before.height ~= after.height then return names end
  for name, p in pairs(parts) do
    local a, b = Image(before, p.bounds), Image(after, p.bounds)
    if a and b and not a:isEqual(b) then names[#names + 1] = name end
  end
  table.sort(names)
  return names
end

-- "Not on this page: a, b and 3 more", or "" when there's nothing to say.
function M.missingText(names)
  if #names == 0 then return "" end
  local shown = { names[1], names[2] }
  local t = "Not on this page: " .. table.concat(shown, ", ")
  if #names > 2 then t = t .. " and " .. (#names - 2) .. " more" end
  return t
end

function M.renderScaled(src, zoom, pageId)
  local img = M.render(src, pageId)
  if zoom and zoom > 1 then img:resize(img.width * zoom, img.height * zoom) end
  return img
end

-- Saving a new theme -----------------------------------------------------------

function M.slug(name)
  local s = name:lower():gsub("[^%w]+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
  return s
end

local function jsonString(s)
  return '"' .. tostring(s):gsub('[%c"\\]', function(c)
    if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" end
    return string.format("\\u%04x", c:byte())
  end) .. '"'
end

-- package.json for a one-theme extension. Keeps the source's credits and
-- license, since a theme made from another one is still partly theirs.
function M.packageJson(name, id, source)
  local pkg = source and source.package or {}
  local lines = { "{" }
  local function add(k, v) lines[#lines + 1] = "  " .. jsonString(k) .. ": " .. v .. "," end
  add("name", jsonString(id))
  add("displayName", jsonString(name))
  local based = source and M.displayName(source) or "another theme"
  add("description", jsonString("Made with Theme Editor from " .. based .. "."))
  add("version", jsonString("1.0"))
  if pkg.author then add("author", json.encode(pkg.author)) end
  if pkg.contributors then add("contributors", json.encode(pkg.contributors)) end
  if pkg.license then add("license", jsonString(pkg.license)) end
  add("categories", '[ "Themes" ]')
  lines[#lines + 1] = '  "contributes": { "themes": [ { "id": ' .. jsonString(id) .. ', "path": "." } ] }'
  lines[#lines + 1] = "}"
  return table.concat(lines, "\n") .. "\n"
end

-- What's wrong with this name for a new theme, if anything.
function M.nameProblem(name, extensionsDir)
  if not name or name:match("^%s*$") then return "Give the theme a name." end
  local id = M.slug(name)
  if id == "" then return "Use some letters or numbers in the name." end
  local dir = app.fs.joinPath(extensionsDir or M.userExtensionsDir(), id)
  if app.fs.isDirectory(dir) then
    return "There's already an extension folder called \"" .. id .. "\". Pick another name."
  end
  for _, t in ipairs(M.listThemes()) do
    if t.id == id then return "There's already a theme called \"" .. id .. "\". Pick another name." end
  end
end

-- Copies the sheet's theme into a new extension folder under `name`, and saves
-- the sprite there as its sheet.png (so later saves go to the new theme).
-- Returns the new theme's id and folder.
function M.saveAsNew(spr, name, extensionsDir)
  extensionsDir = extensionsDir or M.userExtensionsDir()
  local problem = M.nameProblem(name, extensionsDir)
  if problem then error(problem, 0) end
  local id = M.slug(name)
  local srcDir = app.fs.filePath(spr.filename)
  local dir = app.fs.joinPath(extensionsDir, id)
  app.fs.makeAllDirectories(dir)

  -- theme.xml with the new name, plus anything it names (fonts) and licenses.
  local xml = readFile(app.fs.joinPath(srcDir, "theme.xml"))
  xml = xml:gsub('(<theme%s+name=")[^"]*(")', function(a, b) return a .. name:gsub("[<>&\"]", "") .. b end, 1)
  writeFile(app.fs.joinPath(dir, "theme.xml"), xml)
  local data = readFile(app.fs.joinPath(srcDir, "sheet.aseprite-data"))
    or '<?xml version="1.0" encoding="utf-8"?>\n<sprite>\n  <slices theme="theme.xml" />\n</sprite>\n'
  writeFile(app.fs.joinPath(dir, "sheet.aseprite-data"), data)
  local source = M.themeForDir(srcDir)
  local copyFrom = { srcDir }
  if source and norm(source.extDir) ~= norm(srcDir) then copyFrom[#copyFrom + 1] = source.extDir end
  for _, from in ipairs(copyFrom) do
    for _, f in ipairs(app.fs.listFiles(from)) do
      local path = app.fs.joinPath(from, f)
      local wanted = f:upper():match("^LICEN[CS]E") or (xml:find(f, 1, true) and f ~= "theme.xml")
      local target = app.fs.joinPath(dir, f)
      if wanted and app.fs.isFile(path) and not app.fs.isFile(target) then
        writeFile(target, readFile(path, "rb"), "wb")
      end
    end
  end
  writeFile(app.fs.joinPath(dir, "package.json"), M.packageJson(name, id, source))
  -- Saving next to sheet.aseprite-data also writes the slices into theme.xml.
  spr:saveAs(app.fs.joinPath(dir, "sheet.png"))
  return id, dir
end

-- Library / command line -------------------------------------------------------

if THEME_EDITOR_AS_LIBRARY then return M end

if not app.isUIAvailable then
  local p = app.params
  local spr = p.sheet and app.open(p.sheet) or app.sprite
  if not spr then return print("Theme Editor: give sheet=path/to/sheet.png") end
  if p.out then
    local img = M.renderScaled(M.source(spr), tonumber(p.zoom) or 1, p.page)
    img:saveAs(p.out)
    print("Theme Editor: preview saved to " .. p.out)
  end
  if p.name then
    local ok, id, dir = pcall(M.saveAsNew, spr, p.name, p.extensions)
    if ok then print("Theme Editor: saved theme " .. id .. " in " .. dir)
    else print("Theme Editor: " .. tostring(id)) end
  end
  return
end

-- Window -------------------------------------------------------------------------

if ThemeEditorDialog then ThemeEditorDialog:close() end

local TITLE = "Theme Editor"
local SETTINGS_FILE = app.fs.joinPath(app.fs.userConfigPath, "theme-editor.txt")
local dlg, bound, boundId, siteId, preview, labels, openDialog, place, watchTimer
local page = M.PAGES[1]

-- The page shown and where the window was: "<page id> <x> <y>".
local function loadSettings()
  pcall(function()
    local f = io.open(SETTINGS_FILE, "r")
    if not f then return end
    local line = f:read("l") or ""
    f:close()
    local id, x, y = line:match("^(%S+)%s+(%-?%d+)%s+(%-?%d+)")
    if id then
      page = M.page(id)
      place = { x = tonumber(x), y = tonumber(y) }
    end
  end)
end

local function saveSettings()
  pcall(function()
    local f = io.open(SETTINGS_FILE, "w")
    if f and place then f:write(page.id, " ", place.x, " ", place.y, "\n"); f:close()
    elseif f then f:close() end
  end)
end

local function sheetSprite()
  local s = app.sprite
  if M.isThemeSheet(s) then return s end
end

local function sheetLabel(spr)
  if not spr then
    local t = M.findTheme(app.preferences.theme.selected)
    if t and M.isBuiltin(t.dir) then return "Built-in theme: Edit Current makes your copy" end
    return "Open a theme's sheet.png"
  end
  local t = M.themeForDir(app.fs.filePath(spr.filename))
  if t then return M.displayName(t) end
  if M.isBuiltin(spr.filename) then return "Built-in theme" end
  return app.fs.fileName(app.fs.filePath(spr.filename))
end

-- Parts edited since the sheet was opened, and which page draws each part,
-- so the window can say where an edit shows (or that it doesn't).
local lastSheet, edited, editedSet, partPage = nil, {}, {}, nil

local function editedText()
  local names = {}
  for _, name in ipairs(edited) do
    local where = partPage and partPage[name]
    if where ~= page.name then names[#names + 1] = where and (name .. " (" .. where .. ")") or name end
  end
  return M.missingText(names)
end

local function redraw()
  local spr = sheetSprite()
  if spr then
    local src = M.source(spr, app.frame)
    preview, labels = M.render(src, page.id)
    for _, name in ipairs(M.changedParts(lastSheet, src.image, src.parts)) do
      partPage = partPage or M.partPages(src)
      if not editedSet[name] then
        editedSet[name] = true
        edited[#edited + 1] = name
      end
    end
    lastSheet = src.image
  else
    preview, labels = nil, nil
  end
  if dlg then
    dlg:modify{ id = "theme", text = sheetLabel(spr) }
    dlg:modify{ id = "missing", text = editedText() }
    dlg:modify{ id = "apply", enabled = spr ~= nil }
    dlg:modify{ id = "saveas", enabled = spr ~= nil }
    dlg:modify{ id = "image", enabled = spr ~= nil }
    dlg:repaint()
  end
end

-- Follow whichever sheet is active, and redraw when it changes.
local function bind()
  local spr = sheetSprite()
  if spr ~= bound then
    if bound and boundId then pcall(function() bound.events:off(boundId) end) end
    bound, boundId = spr, nil
    lastSheet, edited, editedSet, partPage = nil, {}, {}, nil
    if spr then boundId = spr.events:on("change", redraw) end
  end
  redraw()
end

local function unbindAll()
  if bound and boundId then pcall(function() bound.events:off(boundId) end) end
  bound, boundId = nil, nil
  if siteId then app.events:off(siteId); siteId = nil end
end

-- Asks for a name and makes the new theme. Returns its id, or nil.
local function askAndSave(spr, why)
  local ask = Dialog{ title = "Save as New Theme" }
  if why then ask:label{ text = why }:newrow() end
  ask:entry{ id = "name", label = "Name", text = "" }
     :button{ id = "ok", text = "Save", focus = true }
     :button{ id = "cancel", text = "Cancel" }
     :show()
  if not ask.data.ok then return end
  local name = ask.data.name
  local problem = M.nameProblem(name)
  if problem then app.alert{ title = TITLE, text = problem }; return end
  local ok, id = pcall(M.saveAsNew, spr, name)
  if not ok then app.alert{ title = TITLE, text = tostring(id) }; return end
  return id, name
end

local function afterNewTheme(id, name)
  app.alert{ title = TITLE, text = {
    "Saved \"" .. name .. "\" as a new theme.",
    "Keep editing its sheet here and press Apply to see it.",
    "Aseprite finds new themes when it starts, so restart it once",
    "before the first Apply (Apply will remind you)." } }
end

-- Opens the current theme's sheet (or switches to it when it's already open).
-- A built-in theme is only opened when `ask` is set, since it needs a name
-- for the copy first.
local function editCurrent(ask)
  local current = app.preferences.theme.selected
  local t = M.findTheme(current)
  if not t then
    if ask then app.alert{ title = TITLE, text = "Can't find the folder of the theme \"" .. current .. "\"." } end
    return
  end
  local file = app.fs.joinPath(t.dir, "sheet.png")
  if M.isBuiltin(file) and not ask then return end
  local spr
  for _, s in ipairs(app.sprites) do
    if norm(s.filename) == norm(file) then spr = s end
  end
  spr = spr or app.open(file)
  if not spr then return end
  app.sprite = spr
  if M.isBuiltin(file) then
    local id, name = askAndSave(spr, "Built-in themes stay as they are. Name your copy:")
    if id then afterNewTheme(id, name) else spr:close() end
  end
  bind()
end

local function saveAsNew()
  local spr = sheetSprite()
  if not spr then return end
  local id, name = askAndSave(spr)
  if id then afterNewTheme(id, name) end
  bind()
end

local function apply()
  local spr = sheetSprite()
  if not spr then return end
  if M.isBuiltin(spr.filename) then
    return app.alert{ title = TITLE, text = "This is a built-in theme. Use Save as New first." }
  end
  local t = M.themeForDir(app.fs.filePath(spr.filename))
  if not t then
    return app.alert{ title = TITLE, text = "This sheet isn't part of an installed theme. Use Save as New." }
  end
  spr:saveAs(spr.filename)
  local before = app.preferences.theme.selected
  app.preferences.theme.selected = t.id
  app.command.Refresh()
  -- The theme reloads a moment later. If Aseprite doesn't know the theme yet
  -- (made since it started), it falls back to the default theme: put the old
  -- one back and leave the new one to load at the next start.
  local timer
  timer = Timer{ interval = 0.4, ontick = function()
    timer:stop()
    if app.preferences.theme.selected ~= t.id then
      app.preferences.theme.selected = before
      app.command.Refresh()
      local later
      later = Timer{ interval = 0.4, ontick = function()
        later:stop()
        app.preferences.theme.selected = t.id
        app.alert{ title = TITLE, text = {
          "Saved. \"" .. M.displayName(t) .. "\" is new, so Aseprite",
          "needs a restart to load it. It's set as your theme." } }
      end }
      later:start()
    end
  end }
  timer:start()
end

-- The shown page in a new sprite, at the interface's scale.
local function previewImage()
  local spr = sheetSprite()
  if not spr then return end
  local img = M.renderScaled(M.source(spr, app.frame), app.uiScale or 1, page.id)
  local out = Sprite(img.width, img.height, ColorMode.RGB)
  out.filename = "Theme Preview " .. page.name
  out.cels[1].image = img
  app.sprite = spr
  app.sprite = out
  app.refresh()
end

local pageNames = {}
for _, p in ipairs(M.PAGES) do pageNames[#pageNames + 1] = p.name end

openDialog = function()
  dlg = Dialog{ title = TITLE, onclose = function()
    if dlg and dlg.bounds then place = { x = dlg.bounds.x, y = dlg.bounds.y } end
    saveSettings()
    unbindAll()
    if watchTimer then watchTimer:stop() end
    dlg = nil
    ThemeEditorDialog = nil
  end }
  ThemeEditorDialog = dlg
  dlg:label{ id = "theme", text = "" }
     :newrow()
  -- The pages, as one row of radio buttons, each with a key (the & letter).
  local keyed = { timeline = "&Timeline", tools = "Too&ls", controls = "&Controls",
                  window = "&Window", cursors = "C&ursors" }
  for _, p in ipairs(M.PAGES) do
    dlg:radio{ id = "page_" .. p.id, text = keyed[p.id] or p.name, selected = p == page,
               onclick = function() page = p; redraw() end }
  end
  dlg:newrow()
     -- Drawn at the interface's own scale, so parts show at their real size.
     :canvas{ id = "canvas", width = page.w, height = page.h, autoscaling = true,
              hexpand = false, vexpand = false,
              onpaint = function(ev)
                local gc = ev.context
                if preview then
                  gc:drawImage(preview, preview.bounds, Rectangle(0, 0, page.w, page.h))
                  for _, L in ipairs(labels) do
                    local x, y = L.x, L.y
                    if L.w then
                      local m = gc:measureText(L.text)
                      x = x + (L.w - m.width) // 2
                      y = y + (L.h - m.height) // 2
                    end
                    if L.bg then
                      local m = gc:measureText(L.text)
                      gc.color = L.bg
                      gc:fillRect(Rectangle(x - 2, y - 1, m.width + 4, m.height + 2))
                    end
                    gc.color = L.color
                    gc:fillText(L.text, x, y)
                  end
                else
                  gc.color = app.theme.color.face
                  gc:fillRect(Rectangle(0, 0, gc.width, gc.height))
                end
              end }
     :newrow()
     :label{ id = "missing", text = "" }
     :newrow()
     :button{ id = "edit", text = "&Edit Current", onclick = function() editCurrent(true) end }
     :button{ id = "saveas", text = "&Save as New...", onclick = saveAsNew }
     :newrow()
     :button{ id = "apply", text = "&Apply", onclick = apply }
     :button{ id = "image", text = "&Preview Image", onclick = previewImage }
     :button{ id = "close", text = "Close", onclick = function() dlg:close() end }
  bind()
  dlg:show{ wait = false }
  if place then
    local b = dlg.bounds
    dlg.bounds = Rectangle(place.x, place.y, b.width, b.height)
  end
end

loadSettings()
-- Start on the current theme's sheet, unless a theme sheet is already in front.
-- It opens before the window does, so the first page is drawn when it shows.
if not sheetSprite() then editCurrent(false) end
siteId = app.events:on("sitechange", function() if dlg then bind() end end)
openDialog()
-- While the window is open, a timer does what Aseprite won't do for us:
-- - for the first moments, repaints the preview (the canvas isn't painted
--   when the window opens) and retries opening the sheet if it wasn't ready;
-- - follows the page radio buttons, since pressing a radio button's key
--   selects it without running its onclick.
local ticks = 0
watchTimer = Timer{ interval = 0.15, ontick = function()
  if not dlg then watchTimer:stop(); return end
  ticks = ticks + 1
  if ticks <= 10 then
    if not preview then
      if not sheetSprite() then editCurrent(false) end
      bind()
    end
    dlg:repaint()
  end
  for _, p in ipairs(M.PAGES) do
    if dlg.data["page_" .. p.id] and p ~= page then
      page = p
      redraw()
      break
    end
  end
end }
watchTimer:start()
