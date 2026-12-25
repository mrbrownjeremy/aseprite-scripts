-- Headless tests for Theme Editor. Run with:
--   scripts/theme-editor/tests/run.sh
-- Needs a temp folder (tmp=) holding a copy of a theme: tmp/src/sheet.png,
-- theme.xml, sheet.aseprite-data. run.sh makes it from the installed default theme.

THEME_EDITOR_AS_LIBRARY = true
local dir, tmp = app.params.dir, app.params.tmp
local M = dofile(dir .. "/../Theme Editor.lua")

local failures = 0
local function check(name, cond, msg)
  if not cond then
    failures = failures + 1
    print("FAIL " .. name .. ": " .. (msg or ""))
  end
end
local function read(p)
  local f = io.open(p, "r"); if not f then return nil end
  local s = f:read("a"); f:close(); return s
end

-- Slugs for theme ids.
check("slug", M.slug("My Dark Theme!") == "my-dark-theme", M.slug("My Dark Theme!"))
check("slug edges", M.slug("  -- Hi -- ") == "hi", M.slug("  -- Hi -- "))
check("name empty", M.nameProblem("   ", tmp) ~= nil)
check("name symbols", M.nameProblem("!!!", tmp) ~= nil)

-- The built-in themes are found, and recognized as built-in.
local builtin = M.builtinExtensionsDir()
check("builtin dir", builtin ~= nil, "no data/extensions next to Aseprite")
local def = M.findTheme("default", { builtin })
check("default theme", def ~= nil and M.isBuiltin(def.dir), def and def.dir)
check("user dir not builtin", not M.isBuiltin(M.userExtensionsDir()))

-- Opening the sheet loads its parts as slices.
local src = app.fs.joinPath(tmp, "src")
local spr = app.open(app.fs.joinPath(src, "sheet.png"))
check("is sheet", M.isThemeSheet(spr))
local s = M.source(spr)
check("parts", s.parts.window and s.parts.window.center, "window part missing or not nine-slice")
check("colors", s.colors.face ~= nil, "no face color read")

-- Every page draws something from the sheet, at the asked zoom.
for _, page in ipairs(M.PAGES) do
  local img = M.renderScaled(s, 2, page.id)
  check("size " .. page.id, img.width == page.w * 2 and img.height == page.h * 2, img.width .. "x" .. img.height)
  check("drawn " .. page.id, not img:isPlain())
  if app.params.out then img:saveAs(app.fs.joinPath(app.params.out, page.id .. ".png")) end
end

-- Between them, the pages show nearly every part of the sheet.
local where = M.partPages(s)
local total, shown, left = 0, 0, {}
for name in pairs(s.parts) do
  total = total + 1
  if where[name] then shown = shown + 1 else left[#left + 1] = name end
end
table.sort(left)
check("coverage", shown >= total - 2, shown .. " of " .. total .. " parts; not shown: " .. table.concat(left, ", "))
check("active hidden layer", where.timeline_closed_eye_active == "Timeline")

-- Editing an icon shows up in the preview.
local eye = s.parts.timeline_open_eye_normal.bounds
local before = M.render(s)
app.transaction(function()
  local c = spr.cels[1]
  local im = c.image:clone()
  local px = spr.colorMode == ColorMode.INDEXED and 1 or app.pixelColor.rgba(255, 0, 255)
  for y = eye.y - c.position.y, eye.y - c.position.y + eye.height - 1 do
    for x = eye.x - c.position.x, eye.x - c.position.x + eye.width - 1 do im:drawPixel(x, y, px) end
  end
  c.image = im
end)
local after = M.render(M.source(spr))
check("edit shows", not before:isEqual(after), "preview unchanged after editing the eye icon")

-- Which parts an edit touched, and which of those the preview leaves out.
local _, _, used = M.render(s)
check("eye used", used.timeline_open_eye_normal, "the preview should draw the open eye")
check("focused used", used.timeline_focused, "the preview should draw the focused cel")
local changed = M.changedParts(s.image, M.source(spr).image, s.parts)
local hasEye = false
for _, n in ipairs(changed) do if n == "timeline_open_eye_normal" then hasEye = true end end
check("changed parts", hasEye, table.concat(changed, ","))
check("missing text", M.missingText({ "a", "b", "c", "d" }) == "Not on this page: a, b and 2 more",
  M.missingText({ "a", "b", "c", "d" }))
check("missing none", M.missingText({}) == "")

-- Save as New: a new extension folder with package.json, theme.xml (renamed,
-- with moved slices written back), the sheet and the license.
for _, sl in ipairs(spr.slices) do
  if sl.name == "spin_up" then sl.bounds = Rectangle(1, 2, 5, 3) end
end
local ext = app.fs.joinPath(tmp, "extensions")
app.fs.makeAllDirectories(ext)
local id, out = M.saveAsNew(spr, "Test Theme 1", ext)
check("id", id == "test-theme-1", id)
for _, f in ipairs({ "package.json", "theme.xml", "sheet.png", "sheet.aseprite-data", "LICENSE.txt" }) do
  check("file " .. f, app.fs.isFile(app.fs.joinPath(out, f)), "missing")
end
local pkg = json.decode(read(app.fs.joinPath(out, "package.json")))
check("package", pkg.displayName == "Test Theme 1" and pkg.contributes.themes[1].id == id
  and pkg.contributes.themes[1].path == ".", "bad package.json")
local xml = read(app.fs.joinPath(out, "theme.xml"))
check("theme name", xml:find('<theme name="Test Theme 1"', 1, true) ~= nil)
check("slice written", xml:find('<part id="spin_up" x="1" y="2" w="5" h="3"/>', 1, true) ~= nil,
  "moved slice not in the new theme.xml")
check("source untouched", read(app.fs.joinPath(src, "theme.xml")):find('id="spin_up" x="1"', 1, true) == nil)
check("sprite moved", app.fs.normalizePath(spr.filename) == app.fs.normalizePath(app.fs.joinPath(out, "sheet.png")))
local t = M.themeForDir(out, { ext })
check("theme found", t and t.id == id)
check("taken", M.nameProblem("Test Theme 1", ext) ~= nil)

-- GraphicsContext:fillText on an image's context crashes Aseprite 1.3.18.6, so
-- the only context the script may use is the window canvas's (ev.context).
local code = read(dir .. "/../Theme Editor.lua")
local _, contexts = code:gsub("[%w_]+%.context", "")
local _, canvas = code:gsub("ev%.context", "")
check("no image context", contexts == canvas, "the script draws through an image's context")

if failures == 0 then print("All theme editor tests passed") end
