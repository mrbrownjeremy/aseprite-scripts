---------------------------------------------------------------
-- Change Color Property
--
-- A small window with one row of color swatches. Clicking one
-- sets the timeline color of the selected layers or cels (or the
-- active cel when nothing is selected). The last swatch, with a
-- slash through it, clears the color.
--
-- While the window is open, the swatches matching the selection's
-- current colors look pressed in, and the window's title says what
-- is selected ("Color for 3 layers"). Running the script again
-- closes the window.
---------------------------------------------------------------

if not app.isUIAvailable then return end

-- Running the script again while its window is open closes the window.
-- Scripts share one Lua state in Aseprite, so a global remembers it.
if ChangeColorPropertyDialog then
	local open = ChangeColorPropertyDialog
	ChangeColorPropertyDialog = nil
	open:close()
	return
end

local choices = {
	{ name="Red",    color=Color{ r=254, g=91,  b=89,  a=255 } },
	{ name="Orange", color=Color{ r=247, g=165, b=69,  a=255 } },
	{ name="Yellow", color=Color{ r=243, g=206, b=82,  a=255 } },
	{ name="Green",  color=Color{ r=106, g=205, b=91,  a=255 } },
	{ name="Blue",   color=Color{ r=87,  g=185, b=242, a=255 } },
	{ name="Violet", color=Color{ r=209, g=134, b=223, a=255 } },
	{ name="None",   color=Color{ r=0,   g=0,   b=0,   a=0   } },
}

-- Swatch size, in UI pixels.
local SIZE = 16

-- What a click will change: the selected layers or cels, or else the
-- active cel. Returns the list and what the items are ("layer" or "cel").
local function selection()
	if not app.sprite then return {}, "cel" end
	if app.range.type == RangeType.CELS then
		return app.range.cels, "cel"
	elseif app.range.type == RangeType.LAYERS then
		return app.range.layers, "layer"
	end
	return { app.cel }, "cel"
end

local function sameColor(a, b)
	if a.alpha == 0 or b.alpha == 0 then return a.alpha == b.alpha end
	return a.red == b.red and a.green == b.green and a.blue == b.blue and a.alpha == b.alpha
end

-- Which swatches match the selection, and the window title. Kept between
-- updates so the window only redraws when one of them changes.
local marked, info, signature = {}, "", nil

local function readSelection()
	local list, kind = selection()
	local parts = { kind, #list }
	marked = {}
	for _, item in ipairs(list) do
		local c = item.color
		parts[#parts + 1] = string.format("%d,%d,%d,%d", c.red, c.green, c.blue, c.alpha)
		for i, choice in ipairs(choices) do
			if sameColor(c, choice.color) then marked[i] = true end
		end
	end
	if not app.sprite then
		info = "Color for no sprite"
	elseif #list == 0 then
		info = "Color for empty cel"
	else
		info = "Color for " .. #list .. " " .. kind .. (#list == 1 and "" or "s")
	end
	return table.concat(parts, ";")
end

local dlg

-- Redraws the window if the selection or its colors changed.
local function update()
	local s = readSelection()
	if s ~= signature then
		signature = s
		dlg:modify{ title = info }
		dlg:repaint()
	end
end

local function setColor(color)
	local list = selection()
	if #list == 0 then return end
	app.transaction("Change Color", function()
		for _, item in ipairs(list) do item.color = color end
	end)
	app.refresh()
	update()
end

local held -- index of the swatch being pressed

-- Where the window was last left, kept in a small file in Aseprite's
-- settings folder so it survives restarts. Aseprite may ask once before
-- letting the script read or write it.
local POS_FILE = app.fs.joinPath(app.fs.userConfigPath, "change-color-property-position.txt")

local function loadPosition()
	local ok, x, y = pcall(function()
		local f = io.open(POS_FILE, "r")
		if not f then return nil end
		local x, y = f:read("n", "n")
		f:close()
		return x, y
	end)
	if ok and x and y then return math.floor(x), math.floor(y) end
end

local savedX, savedY = loadPosition()

local function savePosition(b)
	if b.x == savedX and b.y == savedY then return end
	savedX, savedY = b.x, b.y
	pcall(function()
		local f = io.open(POS_FILE, "w")
		if f then f:write(b.x, " ", b.y, "\n"); f:close() end
	end)
end

-- Aseprite tells scripts when the active sprite, layer or frame changes,
-- but not when a timeline selection grows, so the window also checks a
-- few times a second while it's open.
local timer, siteListener, resizeListener

dlg = Dialog{
	title = "Change Color",
	onclose = function()
		ChangeColorPropertyDialog = nil
		savePosition(dlg.bounds)
		if timer then timer:stop() end
		if siteListener then app.events:off(siteListener) end
		if resizeListener then app.window.events:off(resizeListener) end
	end,
}

-- Aseprite's buttons can only show text, so each swatch is a small
-- canvas drawn with the theme's own button art.
for i, choice in ipairs(choices) do
	dlg:canvas{
		id = "swatch" .. i,
		width = SIZE, height = SIZE,
		hexpand = false, vexpand = false,
		onpaint = function(ev)
			local gc = ev.context
			local pushed = i == held or marked[i]
			gc:drawThemeRect(pushed and "buttonset_item_pushed" or "buttonset_item_normal",
				Rectangle(0, 0, SIZE, SIZE))
			local inner = Rectangle(3, 3, SIZE - 6, SIZE - 7)
			if choice.color.alpha > 0 then
				gc.color = choice.color
				gc:fillRect(inner)
			else
				-- "None": an empty box with a slash through it.
				gc.color = pushed and app.theme.color.button_selected_text
					or app.theme.color.button_normal_text
				gc:strokeRect(inner)
				for d = 0, inner.width - 1 do
					gc:fillRect(Rectangle(inner.x + inner.width - 1 - d,
						inner.y + d * inner.height // inner.width, 1, 1))
				end
			end
		end,
		onmousedown = function(ev)
			if ev.button ~= MouseButton.LEFT then return end
			held = i
			dlg:repaint()
			setColor(choice.color)
		end,
		onmouseup = function()
			held = nil
			dlg:repaint()
		end,
	}
end

signature = readSelection()
dlg:modify{ title = info }
siteListener = app.events:on("sitechange", update)
timer = Timer{ interval = 0.25, ontick = function()
	update()
	savePosition(dlg.bounds)
end }
timer:start()

ChangeColorPropertyDialog = dlg
dlg:show{ wait = false }

-- Moves the window to x, y, or as near as fits inside Aseprite's main window.
local function place(x, y)
	local b = dlg.bounds
	local nx = math.max(0, math.min(x, app.window.width - b.width))
	local ny = math.max(0, math.min(y, app.window.height - b.height))
	if nx ~= b.x or ny ~= b.y then
		dlg.bounds = Rectangle(nx, ny, b.width, b.height)
	end
end

-- Put the window back where it was, and keep it reachable if the main window
-- shrinks while it's open (switching displays, for example).
if savedX then place(savedX, savedY) end
resizeListener = app.window.events:on("resize", function()
	place(dlg.bounds.x, dlg.bounds.y)
end)
