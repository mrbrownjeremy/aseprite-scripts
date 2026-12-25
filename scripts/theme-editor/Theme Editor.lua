-- Theme Editor
-- Edit the current theme's sheet.png with a live preview of the interface, then
-- save it as your own theme and switch to it.
--
-- Aseprite already loads a theme sheet's parts (icons, button frames...) as
-- slices when you open it, and writes moved or resized slices back to theme.xml
-- when you save. This window adds the rest:
--   Edit Current   opens the sheet of the theme you're using. The built-in
--                  themes are never changed: you're asked for a name and get
--                  your own copy first.
--   Save as New    copies the open sheet's theme into a new theme (an
--                  extension folder in Aseprite's settings) under a new name.
--   Apply          saves the sheet and reloads the theme, so the real
--                  interface shows your changes. A theme made in this session
--                  needs one restart of Aseprite before it can load.
--   Preview Image  puts the preview in a new sprite.
-- The preview redraws each time the sheet changes.
--
-- From the command line:
--   aseprite -b --script-param sheet=path/to/sheet.png --script-param out=preview.png \
--     [--script-param zoom=2] --script "Theme Editor.lua"
--   aseprite -b --script-param sheet=path/to/sheet.png --script-param name="My Theme" \
--     [--script-param extensions=folder] --script "Theme Editor.lua"
-- The first draws the preview to a PNG; the second saves the sheet as a new
-- theme (into Aseprite's extensions folder unless `extensions` names another).
--
-- https://github.com/mrbrownjeremy/aseprite-scripts

local M = {}

M.W, M.H = 256, 200 -- preview size at 1x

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

-- Draws a mock Aseprite window, built only from the sheet's parts and the
-- theme's colors, into a new 1x RGB image. Returns the image and its labels
-- ({ text, color, x, y [, w, h to center in] }), which the window draws on top.
-- Plain image copies only: GraphicsContext:fillText on an image's context
-- crashes Aseprite 1.3.18.6, so the image never goes through a context.
function M.render(src)
  local out = Image(M.W, M.H, ColorMode.RGB)
  local labels, used = {}, {}
  local P, img = src.parts, src.image

  local function col(id) return src.colors[id] or FALLBACK[id] or Color(255, 0, 255) end
  local function px(c) return app.pixelColor.rgba(c.red, c.green, c.blue, c.alpha) end
  local function rect(c, x, y, w, h)
    local r = Rectangle(x, y, w, h):intersect(out.bounds)
    if r.width > 0 and r.height > 0 then out:clear(r, px(c)) end
  end
  local function fill(id, x, y, w, h) rect(col(id), x, y, w, h) end
  local function size(id)
    local p = P[id]
    if p then return p.bounds.width, p.bounds.height end
    return 0, 0
  end
  local function blit(srcRect, x, y, w, h)
    local piece = Image(img, srcRect)
    if not piece then return end
    if w ~= piece.width or h ~= piece.height then piece:resize(w, h) end
    out:drawImage(piece, Point(x, y))
  end
  -- A part at its own size; with w/h, a nine-slice part stretched to fit.
  local function part(id, x, y, w, h)
    local p = P[id]
    if not p then return end
    used[id] = true
    local b, c = p.bounds, p.center
    if not w or not c then
      blit(b, x, y, b.width, b.height)
      return
    end
    local sx = { 0, c.x, c.x + c.width, b.width }
    local sy = { 0, c.y, c.y + c.height, b.height }
    local dx = { 0, c.x, w - (b.width - c.x - c.width), w }
    local dy = { 0, c.y, h - (b.height - c.y - c.height), h }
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
  local function icon(id, x, y, w, h) -- centered in a box
    local iw, ih = size(id)
    part(id, x + (w - iw) // 2, y + (h - ih) // 2)
  end
  local function text(s, colorId, x, y)
    labels[#labels + 1] = { text = s, color = col(colorId), x = x, y = y }
  end
  local function textIn(s, colorId, x, y, w, h)
    labels[#labels + 1] = { text = s, color = col(colorId), x = x, y = y, w = w, h = h }
  end

  local W, H = M.W, M.H

  -- Menu bar and tabs.
  fill("face", 0, 0, W, H)
  text("File Edit Sprite Layer Frame View", "text", 4, 1)
  local tabY = 11
  fill("workspace", 0, tabY, W, 17)
  part("tab_active", 2, tabY, 70, 12)
  text("sheet.png", "tab_active_text", 8, tabY + 2)
  icon("tab_close_icon_active", 60, tabY, 10, 12)
  part("tab_normal", 72, tabY, 58, 12)
  text("untitled", "tab_normal_text", 78, tabY + 2)
  icon("tab_modified_icon_normal", 118, tabY, 10, 12)
  part("tab_bottom_active", 0, tabY + 12, W, 5)

  -- Timeline height, so the editor knows where to stop.
  local TB = 12
  local rows = 4
  local tlH = TB * (rows + 1) + 2
  local tlY = H - 9 - tlH
  local midY, midH = tabY + 17, tlY - (tabY + 17)

  -- Color bar on the left.
  local cbW = 26
  fill("face", 0, midY, cbW, midH)
  local swatches = { {0,0,0}, {255,255,255}, {255,85,85}, {255,235,182}, {124,144,159},
                     {101,85,97}, {96,160,80}, {80,120,200}, {230,180,60}, {150,130,117} }
  for i, c in ipairs(swatches) do
    local cx, cy = 3 + ((i - 1) % 2) * 10, midY + 3 + ((i - 1) // 2) * 9
    rect(Color(c[1], c[2], c[3]), cx, cy, 10, 9)
  end
  part("colorbar_selection", 2, midY + 2, 12, 11)
  local fgY = midY + midH - 22
  rect(Color(0, 0, 0), 4, fgY, 12, 10)
  rect(Color(255, 255, 255), 10, fgY + 8, 12, 10)

  -- Tools on the right.
  local tbW = 20
  local tbX = W - tbW
  fill("face", tbX, midY, tbW, midH)
  local tools = { "tool_rectangular_marquee", "tool_lasso", "tool_magic_wand", "tool_pencil",
                  "tool_eraser", "tool_eyedropper", "tool_paint_bucket", "tool_line",
                  "tool_rectangle", "tool_text", "tool_move" }
  local ty = midY
  for _, id in ipairs(tools) do
    if ty + 16 > midY + midH then break end
    part(id == "tool_pencil" and "toolbutton_hot" or "toolbutton_normal", tbX + 1, ty, 18, 16)
    icon(id, tbX + 1, ty, 18, 16)
    ty = ty + 16
  end

  -- Editor, with the sprite and a dialog on top.
  local edX, edW = cbW, tbX - cbW
  part("editor_selected", edX, midY, edW, midH)
  fill("editor_face", edX + 3, midY + 3, edW - 6, midH - 6)
  local sw, sh = 48, 40
  local sx, sy = edX + 12, midY + 10
  fill("editor_sprite_border", sx - 1, sy - 1, sw + 2, sh + 2)
  for yy = 0, sh - 1, 4 do
    for xx = 0, sw - 1, 4 do
      local light = ((xx // 4) + (yy // 4)) % 2 == 0
      rect(light and Color(204, 204, 204) or Color(170, 170, 170), sx + xx, sy + yy, 4, 4)
    end
  end
  rect(Color(255, 85, 85), sx + 14, sy + 12, 20, 16)
  part("mini_scrollbar_bg", edX + edW - 9, midY + 4, 6, midH - 12)
  part("mini_scrollbar_thumb", edX + edW - 9, midY + 14, 6, 20)

  local wx, wy, ww, wh = edX + 70, midY + 4, 120, 90
  part("window", wx, wy, ww, wh)
  text("Options", "window_titlebar_text", wx + 5, wy + 3)
  part("window_button_normal", wx + ww - 12, wy + 2)
  local bw, bh = size("window_button_normal")
  icon("window_close_icon", wx + ww - 12, wy + 2, bw, bh)
  local cx, cy = wx + 6, wy + 18
  part("check_selected", cx, cy + 2)
  text("Onion skin", "text", cx + 12, cy)
  cy = cy + 12
  part("radio_selected", cx, cy + 2)
  text("Light", "text", cx + 12, cy)
  part("radio_normal", cx + 50, cy + 2)
  text("Dark", "text", cx + 62, cy)
  cy = cy + 12
  part("sunken_normal", cx, cy, 70, 12)
  text("Layer 1", "textbox_text", cx + 4, cy + 2)
  part("combobox_arrow_down", cx + 74, cy + 2)
  cy = cy + 14
  part("slider_full", cx, cy, 50, 12)
  part("slider_empty", cx + 50, cy, 58, 12)
  textIn("50", "button_selected_text", cx, cy, 108, 12)
  cy = cy + 15
  part("button_focused", cx, cy, 50, 15)
  textIn("OK", "button_normal_text", cx, cy, 50, 14)
  part("button_normal", cx + 56, cy, 50, 15)
  textIn("Cancel", "button_normal_text", cx + 56, cy, 50, 14)

  -- Timeline: a header row, then one row per layer.
  fill("face", 0, tlY, W, tlH)
  local frames = 9
  local nameW = 64
  local function box(x, y, w, active)
    part(active and "timeline_active" or "timeline_normal", x, y, w, TB)
  end
  local hy = tlY + 1
  local headIcons = { "timeline_open_eye_normal", "timeline_open_padlock_normal",
                      "timeline_continuous_normal" }
  for i, id in ipairs(headIcons) do
    box((i - 1) * TB, hy, TB); icon(id, (i - 1) * TB, hy, TB, TB)
  end
  box(3 * TB, hy, nameW - TB * 2)
  local gx = 3 * TB + nameW - TB * 2
  box(gx, hy, TB); icon("timeline_gear", gx, hy, TB, TB)
  box(gx + TB, hy, TB); icon("timeline_onionskin", gx + TB, hy, TB, TB)
  local fx = 3 * TB + nameW
  for f = 1, frames do
    local x = fx + (f - 1) * TB
    box(x, hy, TB, f == 2)
    textIn(tostring(f), f == 2 and "timeline_active_text" or "timeline_normal_text", x, hy, TB, TB)
  end

  local layers = {
    { name = "Group", eye = true, lock = false, cont = true, group = "open" },
    { name = "Layer 1", eye = true, lock = false, cont = true, indent = true, active = true,
      cels = { 1, 2, 3, 4 } },
    { name = "Hidden", eye = false, lock = true, cont = false, indent = true, cels = { 1, 5 } },
    { name = "Folder", eye = true, lock = false, cont = true, group = "closed" },
  }
  for r, L in ipairs(layers) do
    local y = hy + r * TB
    local a = L.active
    local s = a and "_active" or "_normal"
    box(0, y, TB, a); icon((L.eye and "timeline_open_eye" or "timeline_closed_eye") .. s, 0, y, TB, TB)
    box(TB, y, TB, a); icon((L.lock and "timeline_closed_padlock" or "timeline_open_padlock") .. s, TB, y, TB, TB)
    box(2 * TB, y, TB, a); icon((L.cont and "timeline_continuous" or "timeline_discontinuous") .. s, 2 * TB, y, TB, TB)
    box(3 * TB, y, nameW, a)
    local nx = 3 * TB + 2 + (L.indent and 6 or 0)
    if L.group then
      icon("timeline_" .. L.group .. "_group" .. s, nx - 2, y, TB, TB)
      nx = nx + TB - 1
    end
    text(L.name, a and "timeline_active_text" or "timeline_normal_text", nx, y + 2)
    local has = {}
    for _, f in ipairs(L.cels or {}) do has[f] = true end
    for f = 1, frames do
      local x = fx + (f - 1) * TB
      local sel = a and f == 2
      box(x, y, TB, sel)
      if a and f == 3 then part("timeline_focused", x, y, TB, TB) end -- under the mouse
      if has[f] then
        icon("timeline_keyframe" .. (sel and "_active" or "_normal"), x, y, TB, TB)
      elseif L.cels and not L.group then
        icon("timeline_empty_frame" .. (sel and "_active" or "_normal"), x, y, TB, TB)
      end
    end
  end

  -- Status bar.
  fill("status_bar_face", 0, H - 9, W, 9)
  text("Pencil: 1px", "status_bar_text", 4, H - 9)
  for i, id in ipairs({ "ani_first", "ani_previous", "ani_play", "ani_next", "ani_last" }) do
    icon(id, W - 60 + (i - 1) * 9, H - 9, 9, 9)
  end
  return out, labels, used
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

-- "Not in preview: a, b and 3 more", or "" when there's nothing to say.
function M.missingText(names)
  if #names == 0 then return "" end
  local shown = { names[1], names[2] }
  local t = "Not in preview: " .. table.concat(shown, ", ")
  if #names > 2 then t = t .. " and " .. (#names - 2) .. " more" end
  return t
end

function M.renderScaled(src, zoom)
  local img = M.render(src)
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
    local img = M.renderScaled(M.source(spr), tonumber(p.zoom) or 1)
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
local dlg, bound, boundId, siteId, preview, labels, zoom, openDialog, place
local reopening = false

local function loadSettings()
  local ok, z, x, y = pcall(function()
    local f = io.open(SETTINGS_FILE, "r")
    if not f then return end
    local z, x, y = f:read("n", "n", "n")
    f:close()
    return z, x, y
  end)
  if ok and z then
    zoom = math.max(1, math.min(3, math.floor(z)))
    if x and y then place = { x = math.floor(x), y = math.floor(y) } end
  end
end

local function saveSettings()
  pcall(function()
    local f = io.open(SETTINGS_FILE, "w")
    if f then
      f:write(zoom, " ", place and place.x or "", " ", place and place.y or "", "\n")
      f:close()
    end
  end)
end

local function sheetSprite()
  local s = app.sprite
  if M.isThemeSheet(s) then return s end
end

local function sheetLabel(spr)
  if not spr then return "Open a theme's sheet.png" end
  local t = M.themeForDir(app.fs.filePath(spr.filename))
  if t then return M.displayName(t) end
  if M.isBuiltin(spr.filename) then return "Built-in theme" end
  return app.fs.fileName(app.fs.filePath(spr.filename))
end

-- Edited parts the preview doesn't draw, so the window can name them.
local lastSheet, missing, missingSet = nil, {}, {}

local function redraw()
  local spr = sheetSprite()
  if spr then
    local src = M.source(spr, app.frame)
    local used
    preview, labels, used = M.render(src)
    for _, name in ipairs(M.changedParts(lastSheet, src.image, src.parts)) do
      if not used[name] and not missingSet[name] then
        missingSet[name] = true
        missing[#missing + 1] = name
      end
    end
    lastSheet = src.image
  else
    preview, labels = nil, nil
  end
  if dlg then
    dlg:modify{ id = "theme", text = sheetLabel(spr) }
    dlg:modify{ id = "missing", text = M.missingText(missing) }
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
    lastSheet, missing, missingSet = nil, {}, {}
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

local function editCurrent()
  local current = app.preferences.theme.selected
  local t = M.findTheme(current)
  if not t then
    return app.alert{ title = TITLE, text = "Can't find the folder of the theme \"" .. current .. "\"." }
  end
  local file = app.fs.joinPath(t.dir, "sheet.png")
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

local function previewImage()
  local spr = sheetSprite()
  if not spr then return end
  local img = M.renderScaled(M.source(spr, app.frame), zoom)
  local out = Sprite(img.width, img.height, ColorMode.RGB)
  out.filename = "Theme Preview"
  out.cels[1].image = img
  app.sprite = spr
  app.sprite = out
  app.refresh()
end

openDialog = function()
  dlg = Dialog{ title = TITLE, onclose = function()
    if dlg and dlg.bounds then place = { x = dlg.bounds.x, y = dlg.bounds.y } end
    saveSettings()
    if not reopening then unbindAll(); ThemeEditorDialog = nil end
  end }
  ThemeEditorDialog = dlg
  dlg:label{ id = "theme", text = "" }
     :newrow()
     :label{ id = "missing", text = "" }
     :newrow()
     :canvas{ id = "canvas", width = M.W * zoom, height = M.H * zoom, autoscaling = false,
              hexpand = false, vexpand = false,
              onpaint = function(ev)
                local gc = ev.context
                if preview then
                  gc:drawImage(preview, preview.bounds, Rectangle(0, 0, M.W * zoom, M.H * zoom))
                  for _, L in ipairs(labels) do
                    local x, y = L.x * zoom, L.y * zoom
                    if L.w then
                      local m = gc:measureText(L.text)
                      x = x + (L.w * zoom - m.width) // 2
                      y = y + (L.h * zoom - m.height) // 2
                    end
                    gc.color = L.color
                    gc:fillText(L.text, x, y)
                  end
                else
                  gc.color = app.theme.color.face
                  gc:fillRect(Rectangle(0, 0, gc.width, gc.height))
                  gc.color = app.theme.color.text
                  gc:fillText("Open a theme sheet, or press Edit Current.", 8, 8)
                end
              end }
     :newrow()
     :combobox{ id = "zoom", label = "Zoom", option = zoom .. "x", options = { "1x", "2x", "3x" },
                onchange = function()
                  local z = tonumber(dlg.data.zoom:sub(1, 1))
                  if z == zoom then return end
                  zoom = z
                  place = { x = dlg.bounds.x, y = dlg.bounds.y }
                  reopening = true
                  dlg:close()
                  reopening = false
                  openDialog()
                end }
     :newrow()
     :button{ id = "edit", text = "Edit Current", onclick = editCurrent }
     :button{ id = "saveas", text = "Save as New...", onclick = saveAsNew }
     :newrow()
     :button{ id = "apply", text = "Apply", onclick = apply }
     :button{ id = "image", text = "Preview Image", onclick = previewImage }
     :button{ id = "close", text = "Close", onclick = function() dlg:close() end }
  bind()
  dlg:show{ wait = false }
  if place then
    local b = dlg.bounds
    dlg.bounds = Rectangle(place.x, place.y, b.width, b.height)
  end
end

zoom = 2
loadSettings()
siteId = app.events:on("sitechange", function() if dlg then bind() end end)
openDialog()
