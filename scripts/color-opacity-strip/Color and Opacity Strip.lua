---------------------------------------------------------------
-- Color and Opacity Strip
--
-- Change Color Property and Non-active Layer Opacity in one long,
-- single-row window. On the left, seven swatches set the timeline
-- color of the selected layers or cels (or the active cel). On the
-- right, 0 1 2 3 F set Aseprite's "Opacity for non-active layers"
-- to 0, 32, 64, 128 or 255 (full).
--
-- Swatches matching the selection's colors, and the button matching
-- the current opacity, look pressed in. Running the script again
-- closes the window.
---------------------------------------------------------------

if not app.isUIAvailable then return end

-- Scripts share one Lua state in Aseprite, so a global remembers the open window.
if ColorOpacityStripDialog then
	local open = ColorOpacityStripDialog
	ColorOpacityStripDialog = nil
	open:close()
	return
end

local colors = {
	Color{ r=254, g=91,  b=89,  a=255 }, -- red
	Color{ r=247, g=165, b=69,  a=255 }, -- orange
	Color{ r=243, g=206, b=82,  a=255 }, -- yellow
	Color{ r=106, g=205, b=91,  a=255 }, -- green
	Color{ r=87,  g=185, b=242, a=255 }, -- blue
	Color{ r=209, g=134, b=223, a=255 }, -- violet
	Color{ r=0,   g=0,   b=0,   a=0   }, -- none
}

local opacities = {
	{ text="0", value=0 },
	{ text="1", value=32 },
	{ text="2", value=64 },
	{ text="3", value=128 },
	{ text="F", value=255 },
}

-- Sizes in UI pixels: each button, the space between buttons, and the space
-- between the two groups.
local SIZE, GAP, GROUP_GAP = 16, 1, 8

-- Every button in the strip, left to right.
local buttons = {}
local stripWidth = 0
for _, color in ipairs(colors) do
	buttons[#buttons + 1] = { x=stripWidth, color=color }
	stripWidth = stripWidth + SIZE + GAP
end
stripWidth = stripWidth - GAP + GROUP_GAP
for _, o in ipairs(opacities) do
	buttons[#buttons + 1] = { x=stripWidth, text=o.text, opacity=o.value }
	stripWidth = stripWidth + SIZE + GAP
end
stripWidth = stripWidth - GAP

-- What a swatch will change: the selected layers or cels, or else the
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

local dlg
local title, signature = "", nil
local held -- the button being pressed

-- Works out which buttons look pressed in, and the window title. Returns a
-- string that changes whenever either does.
local function readState()
	local list, kind = selection()
	local opacity = app.preferences.experimental.nonactive_layers_opacity
	local parts = {}
	for i, b in ipairs(buttons) do
		b.marked = b.opacity == opacity
		if b.color then
			for _, item in ipairs(list) do
				if sameColor(item.color, b.color) then b.marked = true end
			end
		end
		parts[i] = b.marked and "1" or "0"
	end
	if not app.sprite then
		title = "Color for no sprite"
	elseif #list == 0 then
		title = "Color for empty cel"
	else
		title = "Color for " .. #list .. " " .. kind .. (#list == 1 and "" or "s")
	end
	title = title .. " --- Layer opacity"
	return title .. table.concat(parts)
end

-- Redraws the window if something it shows has changed.
local function update()
	local s = readState()
	if s ~= signature then
		signature = s
		dlg:modify{ title = title }
		dlg:repaint()
	end
end

local function press(b)
	if b.opacity then
		-- The editor's own setting, as in Preferences; the Preview window's is
		-- left alone.
		app.preferences.experimental.nonactive_layers_opacity = b.opacity
	else
		local list = selection()
		if #list == 0 then return end
		app.transaction("Change Color", function()
			for _, item in ipairs(list) do item.color = b.color end
		end)
	end
	app.refresh()
	update()
end

local function paint(ev)
	local gc = ev.context
	for _, b in ipairs(buttons) do
		local pushed = b == held or b.marked
		gc:drawThemeRect(pushed and "buttonset_item_pushed" or "buttonset_item_normal",
			Rectangle(b.x, 0, SIZE, SIZE))
		gc.color = pushed and app.theme.color.button_selected_text
			or app.theme.color.button_normal_text
		local inner = Rectangle(b.x + 3, 3, SIZE - 6, SIZE - 7)
		if b.text then
			local size = gc:measureText(b.text)
			gc:fillText(b.text, b.x + (SIZE - size.width + 1) // 2, (SIZE - 1 - size.height + 1) // 2)
		elseif b.color.alpha > 0 then
			gc.color = b.color
			gc:fillRect(inner)
		else
			-- "None": an empty box with a slash through it.
			gc:strokeRect(inner)
			for d = 0, inner.width - 1 do
				gc:fillRect(Rectangle(inner.x + inner.width - 1 - d,
					inner.y + d * inner.height // inner.width, 1, 1))
			end
		end
	end
end

-- Where the window was last left, kept in a small file in Aseprite's settings
-- folder so it survives restarts. Aseprite may ask once before letting the
-- script read or write it.
local POS_FILE = app.fs.joinPath(app.fs.userConfigPath, "color-opacity-strip-position.txt")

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

-- Moves the window to x, y, or as near as fits inside Aseprite's main window.
local function place(x, y)
	local b = dlg.bounds
	local nx = math.max(0, math.min(x, app.window.width - b.width))
	local ny = math.max(0, math.min(y, app.window.height - b.height))
	if nx ~= b.x or ny ~= b.y then
		dlg.bounds = Rectangle(nx, ny, b.width, b.height)
	end
end

local timer, siteListener, resizeListener

signature = readState()
dlg = Dialog{
	title = title,
	resizeable = false,
	onclose = function()
		ColorOpacityStripDialog = nil
		savePosition(dlg.bounds)
		if timer then timer:stop() end
		if siteListener then app.events:off(siteListener) end
		if resizeListener then app.window.events:off(resizeListener) end
	end,
}

-- One canvas for the whole strip, so the buttons sit tight together.
dlg:canvas{
	id = "strip",
	width = stripWidth, height = SIZE,
	hexpand = false, vexpand = false,
	onpaint = paint,
	onmousedown = function(ev)
		if ev.button ~= MouseButton.LEFT then return end
		for _, b in ipairs(buttons) do
			if ev.x >= b.x and ev.x < b.x + SIZE and ev.y >= 0 and ev.y < SIZE then
				held = b
				dlg:repaint()
				press(b)
				return
			end
		end
	end,
	onmouseup = function()
		held = nil
		dlg:repaint()
	end,
}

ColorOpacityStripDialog = dlg
dlg:show{ wait = false }

-- Reopen where it was left, and keep it reachable if the main window shrinks
-- while it's open (switching displays, for example).
if savedX then place(savedX, savedY) end
resizeListener = app.window.events:on("resize", function()
	place(dlg.bounds.x, dlg.bounds.y)
end)

-- Aseprite doesn't tell scripts when a timeline selection grows or a preference
-- changes, so the window also checks a few times a second while it's open.
siteListener = app.events:on("sitechange", update)
timer = Timer{ interval = 0.25, ontick = function()
	update()
	savePosition(dlg.bounds)
end }
timer:start()
