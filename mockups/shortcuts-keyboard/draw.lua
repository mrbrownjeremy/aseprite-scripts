-- Draws the mockup from Aseprite's own theme art and fonts. Run through make.sh.
local P = app.params
local M = 2 -- image pixels per interface pixel

local function load(path)
  local s = app.open(path)
  if s.colorMode ~= ColorMode.RGB then app.command.ChangePixelFormat{ format = "rgb" } end
  local i = Image(s.width, s.height, ColorMode.RGB)
  i:drawSprite(s, 1)
  s:close()
  return i
end
local sheet = load(P.theme .. "/sheet.png")
local pc, rgba = app.pixelColor, app.pixelColor.rgba
local function hex(h) return rgba(tonumber(h:sub(1, 2), 16), tonumber(h:sub(3, 4), 16), tonumber(h:sub(5, 6), 16)) end

local f = io.open(P.data); local items = json.decode(f:read("a")); f:close()

local C = { text = hex"000000", dim = hex"968275", face = hex"d3cbbe", white = hex"ffffff", sel = hex"ff5555",
            blue = hex"2c4c91", title = hex"7c909f", board = hex"655561", space = hex"7d929e", light = hex"c6c6c6" }

local U, V = 62, 56              -- one key
local BX, BY = 22, 80            -- the keyboard's top left
local W, H = math.floor(14.5 * U) + BX * 2, 590
local img = Image(W, H, ColorMode.RGB)

local function rect(x, y, w, h, c)
  for j = math.max(0, y), math.min(H, y + h) - 1 do for i = math.max(0, x), math.min(W, x + w) - 1 do img:drawPixel(i, j, c) end end
end
local function part(sx, sy, w, h, x, y)
  for j = 0, h - 1 do for i = 0, w - 1 do
    local c = sheet:getPixel(sx + i, sy + j)
    if pc.rgbaA(c) > 0 then img:drawPixel(x + i, y + j, c) end
  end end
end
local function nine(p, x, y, w, h)
  local sx, sy, w1, w2, w3, h1, h2, h3 = table.unpack(p)
  local function at(i, n, a, b, c) if i < a then return i elseif i >= n - c then return a + b + i - (n - c) else return a + (i - a) % b end end
  for j = 0, h - 1 do for i = 0, w - 1 do
    local c = sheet:getPixel(sx + at(i, w, w1, w2, w3), sy + at(j, h, h1, h2, h3))
    if pc.rgbaA(c) > 0 then img:drawPixel(x + i, y + j, c) end
  end end
end
local BUTTON, HOT, DOWN = { 48, 0, 4, 6, 4, 4, 6, 6 }, { 64, 0, 4, 6, 4, 4, 6, 6 }, { 64, 16, 4, 6, 4, 4, 6, 6 }
local ITEM, ITEMON = { 96, 16, 3, 10, 3, 3, 8, 5 }, { 112, 16, 3, 10, 3, 3, 8, 5 }
local SUNKEN, WINDOW = { 0, 32, 4, 4, 4, 4, 4, 4 }, { 0, 0, 3, 7, 3, 15, 4, 5 }
local SBG, STHUMB = { 64, 144, 5, 6, 5, 5, 6, 5 }, { 64, 160, 5, 6, 5, 5, 6, 5 }

-- Fonts: a grid of 11 pixel cells, each glyph boxed in white.
local function font(name, height)
  local i = load(P.fonts .. "/" .. name)
  return { height = height, glyph = function(ch)
    local n = ch - 32
    local x, y, w = n % 16 * 11 + 1, n // 16 * 11 + 1, 0
    while x + w < i.width and i:getPixel(x + w, y) ~= C.white do w = w + 1 end
    return i, x, y, w
  end }
end
local big, mini = font("aseprite_font.png", 7), font("aseprite_mini.png", 5)
-- The fonts have no symbols for the modifiers, so these are drawn to match.
local SYMBOL = {
  Cmd = { "##.##", ".###.", ".#.#.", ".###.", "##.##" }, Alt = { "##.##", "..#..", "..#..", "...#.", "...##" },
  Ctrl = { "..#..", ".#.#.", "#...#", ".....", "....." }, Shift = { "..#..", ".#.#.", "##.##", ".#.#.", ".###." },
  Space = { ".....", ".....", "#...#", "#...#", "#####" },
}
local function width(s, fo) local w = 0; for k = 1, #s do local _, _, _, gw = fo.glyph(s:byte(k)); w = w + gw end return w end
local function text(s, x, y, c, fo)
  fo = fo or big
  for k = 1, #s do
    local i, gx, gy, gw = fo.glyph(s:byte(k))
    for b = 0, fo.height - 1 do for a = 0, gw - 1 do
      local p = i:getPixel(gx + a, gy + b)
      if pc.rgbaA(p) > 0 and p ~= C.white then img:drawPixel(x + a, y + b, c) end
    end end
    x = x + gw
  end
  return x
end
local function fit(s, w, fo) if width(s, fo) <= w then return s end
  while #s > 1 and width(s .. "..", fo) > w do s = s:sub(1, -2) end return (s:gsub("%s+$", "")) .. ".." end
local function wrap(s, w, fo)
  local lines, line = {}, ""
  for word in s:gsub("%-(%l)", "- %1"):gmatch("%S+") do
    local try = line == "" and word or line .. " " .. word
    if line ~= "" and width(try, fo) > w then lines[#lines + 1] = line; line = word else line = try end
  end
  lines[#lines + 1] = line
  if #lines > 2 then lines = { lines[1], fit(lines[2] .. " " .. lines[3], w, fo) } end
  for k, l in ipairs(lines) do lines[k] = fit(l, w, fo) end
  return lines
end
local function symbol(m, x, y, c)
  for j, row in ipairs(SYMBOL[m]) do for i = 1, #row do if row:sub(i, i) == "#" then img:drawPixel(x + i - 1, y + j - 1, c) end end end
  return x + 6
end

local TOOL = { rectangular_marquee = {144,0}, elliptical_marquee = {160,0}, lasso = {176,0}, magic_wand = {208,0}, pencil = {144,16},
  spray = {160,16}, eraser = {144,32}, eyedropper = {160,32}, hand = {176,32}, move = {192,32}, slice = {224,32}, paint_bucket = {144,48},
  gradient = {160,48}, line = {144,64}, rectangle = {144,80}, filled_rectangle = {160,80}, ellipse = {176,80}, filled_ellipse = {192,80},
  contour = {144,96}, text = {144,112} }

-- Shortcuts by key, as they are while drawing on the canvas.
local byKey = {}
for _, it in ipairs(items) do
  if it.key ~= "" and (it.context == "Any" or it.context == "Normal") and it.section ~= "actions" then
    local k = ({ ["{"] = "[", ["}"] = "]" })[it.key] or it.key -- how Aseprite saves them with Shift
    byKey[k] = byKey[k] or {}
    table.insert(byKey[k], it)
  end
end
for _, list in pairs(byKey) do
  table.sort(list, function(a, b)
    if #a.mods ~= #b.mods then return #a.mods < #b.mods end
    local x, y = table.concat(a.mods, "+"), table.concat(b.mods, "+")
    if x ~= y then return x < y end
    return a.id > b.id
  end)
end

local SELECTED = "C"
local function key(legend, id, x, y, w, h, mod)
  h = h or 1
  local list = id and byKey[id] or {}
  local here, others = {}, {}
  for _, it in ipairs(list) do table.insert(#it.mods == 0 and here or others, it) end
  local kx, ky = BX + math.floor(x * U) + 1, BY + math.floor(y * V) + (h < 1 and 0 or 1)
  local kw, kh = math.floor((x + w) * U) - math.floor(x * U) - 2, math.floor((y + h) * V) - math.floor(y * V) - (h < 1 and 1 or 2)
  local on = id == SELECTED
  nine(on and DOWN or #here > 0 and HOT or BUTTON, kx, ky, kw, kh)
  local ink, dim = on and C.white or C.text, on and C.light or #here == 0 and hex"5f4f45" or C.dim
  local tx, ty, room = kx + 5, ky + 5, kw - 9
  if h < 1 then
    local ex = text(legend, tx, ky + 8, dim, mini)
    if here[1] then text(fit(here[1].short, room - (ex - tx) - 2, mini), ex + 2, ky + 8, ink, mini) end
    return
  end
  if here[1] then
    local first = here[1]
    for _, it in ipairs(here) do if it.id:find("^filled_") then first = it end end
    for _, l in ipairs(wrap(first.short, room, big)) do text(l, tx, ty, ink); ty = ty + 8 end
  end
  -- Tool pictures, both of them where two tools share the key.
  local icons = {}
  for _, it in ipairs(here) do if TOOL[it.id] then table.insert(icons, 1, TOOL[it.id]) end end
  local ix = kx + kw - 3
  for _, t in ipairs(icons) do ix = ix - 16; part(t[1], t[2], 16, 16, ix, ky + kh - 21) end
  ty = ty + 1
  local shown = 0
  for _, it in ipairs(others) do
    if ty + 5 > ky + kh - 17 then break end
    local ex, r = tx, room
    if #icons > 0 and ty + 6 > ky + kh - 20 then r = ix - tx - 1 end
    for _, m in ipairs(it.mods) do ex = symbol(m, ex, ty, dim) end
    if r - (ex - tx) < 14 then break end
    text(fit(it.short, r - (ex - tx) - 1, mini), ex + 1, ty, dim, mini)
    ty = ty + 7; shown = shown + 1
  end
  local ly = ky + kh - 14
  local ex = tx
  if mod then ex = symbol(mod, tx, ly + 1, C.text) + 2 end
  ex = text(legend, ex, ly, mod and C.text or on and C.white or C.blue)
  if #others > shown then text("+" .. #others - shown, ex + 4, ly + 2, dim, mini) end
end

-- The window
rect(0, 0, W, H, C.board)
nine(WINDOW, 6, 6, W - 12, H - 12)
text("Aseprite Shortcuts", 13, 12, C.white)
part(16, 0, 9, 11, W - 20, 9); part(16, 11, 5, 6, W - 18, 11)

local function button(label, x, y, w, style) nine(style or BUTTON, x, y, w, 18); text(label, x + (w - width(label, big)) // 2, y + 5, style == DOWN and C.white or C.text); return x + w end
local function check(label, x, y, on)
  part(48, on and 80 or 64, 8, 8, x, y); return text(label, x + 11, y + 1, C.text) + 12
end
local x = BX - 5
nine(ITEMON, x, 30, 58, 17); text("Keyboard", x + 8, 35, C.white)
nine(ITEM, x + 57, 30, 34, 17); text("List", x + 57 + 9, 35, C.text)
x = x + 104
text("Context:", x, 35, C.text); x = x + 42
nine(SUNKEN, x, 30, 92, 17); text("Normal", x + 6, 35, C.text); nine(BUTTON, x + 90, 30, 16, 18); part(100, 148, 9, 8, x + 94, 34)
x = x + 120
x = check("Keep Cmd on", x, 34, false)
x = check("Number pad", x, 34, false)
local r = W - BX + 5
for _, b in ipairs{ { "Reset", 40 }, { "Export", 42 }, { "Import", 42 } } do r = r - b[2]; button(b[1], r, 30, b[2]); r = r - 1 end
r = r - 118
nine(SUNKEN, r, 30, 112, 17); text("Search", r + 6, 35, C.dim)
text("Drag a shortcut to another key, or click a key to see all of its shortcuts. Hold ", BX - 4, 57, C.text)
do
  local hx = BX - 4 + width("Drag a shortcut to another key, or click a key to see all of its shortcuts. Hold ", big)
  for _, m in ipairs{ "Cmd", "Alt", "Ctrl", "Shift", "Space" } do hx = symbol(m, hx, 58, C.text) + 3 end
  text("to see what they do.", hx + 1, 57, C.text)
end

-- The keyboard
rect(BX - 6, BY - 6, math.floor(14.5 * U) + 12, 6 * V + 12, C.text)
rect(BX - 5, BY - 5, math.floor(14.5 * U) + 10, 6 * V + 10, C.board)
key("esc", "Esc", 0, 0, 1.5)
for n = 1, 12 do key("F" .. n, "F" .. n, 0.5 + n, 0, 1) end
key("", nil, 13.5, 0, 1)
local function row(chars, x, y) for ch in chars:gmatch("%S+") do key(ch, ch, x, y, 1); x = x + 1 end end
row("~ 1 2 3 4 5 6 7 8 9 0 - =", 0, 1); key("delete", "Backspace", 13, 1, 1.5)
key("tab", "Tab", 0, 2, 1.5); row("Q W E R T Y U I O P [ ] \\", 1.5, 2)
key("caps lock", nil, 0, 3, 1.75); row("A S D F G H J K L ; '", 1.75, 3); key("return", "Enter", 12.75, 3, 1.75)
key("shift", nil, 0, 4, 2.25, 1, "Shift"); row("Z X C V B N M , . /", 2.25, 4); key("shift", nil, 12.25, 4, 2.25, 1, "Shift")
key("fn", nil, 0, 5, 1); key("ctrl", nil, 1, 5, 1, 1, "Ctrl"); key("alt", nil, 2, 5, 1, 1, "Alt"); key("cmd", nil, 3, 5, 1.25, 1, "Cmd")
key("space", "Space", 4.25, 5, 5, 1, "Space"); key("cmd", nil, 9.25, 5, 1.25, 1, "Cmd"); key("alt", nil, 10.5, 5, 1, 1, "Alt")
key("<", "Left", 11.5, 5.5, 1, 0.5); key("^", "Up", 12.5, 5, 1, 0.5); key("v", "Down", 12.5, 5.5, 1, 0.5); key(">", "Right", 13.5, 5.5, 1, 0.5)

-- The lists
local LY = BY + 6 * V + 14
local function list(title, head2, x, w, rows, selected, scroll, col)
  text(title, x, LY, C.blue); rect(x + width(title, big) + 4, LY + 4, w - width(title, big) - 4, 1, C.dim)
  local y, n = LY + 12, 8
  nine(SUNKEN, x, y, w, n * 11 + 19)
  text("Action", x + 6, y + 5, C.dim); text(head2, x + col, y + 5, C.dim)
  for k = 1, math.min(n - 0, #rows) do
    local ry = y + 6 + k * 11
    if k > n then break end
    if k == selected then rect(x + 3, ry - 2, w - (scroll and 16 or 6), 11, C.sel) end
    local c = k == selected and C.white or C.text
    text(fit(rows[k][1], col - 12, big), x + 6, ry, c); text(rows[k][2], x + col, ry, c)
  end
  if scroll then
    nine(SBG, x + w - 14, y + 2, 12, n * 11 + 14); nine(STHUMB, x + w - 14, y + 2, 12, math.floor((n * 11 + 14) * n / #rows))
  end
end
local rows = {}
for _, it in ipairs(byKey[SELECTED]) do
  local m = table.concat(it.mods, "+"); rows[#rows + 1] = { it.name, (m ~= "" and m .. "+" or "") .. it.key }
end
local half = math.floor(14.5 * U / 2)
list("Shortcuts on " .. SELECTED .. " (" .. #rows .. ")", "Key", BX - 5, half, rows, 1, #rows > 8, 270)
local wheel = {}
for _, it in ipairs(items) do
  if it.section == "wheel" or it.section == "drag" then
    local m = table.concat(it.mods, "+")
    wheel[#wheel + 1] = { it.name, (m ~= "" and m .. " + " or "") .. (it.section == "wheel" and "Wheel" or "Drag") }
  end
end
list("Mouse wheel and drag", "Hold", BX + half + 5, half, wheel, 0, #wheel > 8, 270)

local by = H - 33
button("Undo", BX - 5, by, 40); button("Redo", BX + 36, by, 40)
button("Cancel", W - BX - 45, by, 50); button("OK", W - BX - 96, by, 50)

img:resize(W * M, H * M)
img:saveAs(P.out)
