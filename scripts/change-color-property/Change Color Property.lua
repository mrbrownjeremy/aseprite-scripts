---------------------------------------------------------------
-- Change Color Property
--
-- A small window with one row of color swatches. Clicking one
-- sets the timeline color of the selected layers or cels (or the
-- active cel when nothing is selected). The last swatch, with a
-- slash through it, clears the color.
--
-- While the window is open, the swatches matching the selection's
-- current colors look pressed in, and a line underneath says what
-- is selected ("3 layers", "1 cel").
---------------------------------------------------------------

if not app.isUIAvailable then return end

local choices = {
	{ name="Red",    color=Color{ r=254, g=91,  b=89,  a=255 } },
	{ name="Orange", color=Color{ r=247, g=165, b=69,  a=255 } },
	{ name="Yellow", color=Color{ r=243, g=206, b=82,  a=255 } },
	{ name="Green",  color=Color{ r=106, g=205, b=91,  a=255 } },
	{ name="Blue",   color=Color{ r=87,  g=185, b=242, a=255 } },
	{ name="Violet", color=Color{ r=209, g=134, b=223, a=255 } },
	{ name="None",   color=Color{ r=0,   g=0,   b=0,   a=0   } },
}

-- Swatch size, and the height of the line of text under the swatches, in UI pixels.
local SIZE, TEXT_H = 16, 12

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

-- Which swatches match the selection, and the text line. Kept between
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
		info = "No sprite"
	elseif #list == 0 then
		info = "No cel here"
	else
		info = #list .. " " .. kind .. (#list == 1 and "" or "s")
	end
	return table.concat(parts, ";")
end

local dlg

-- Redraws the window if the selection or its colors changed.
local function update()
	local s = readSelection()
	if s ~= signature then
		signature = s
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

-- Aseprite tells scripts when the active sprite, layer or frame changes,
-- but not when a timeline selection grows, so the window also checks a
-- few times a second while it's open.
local timer, siteListener

dlg = Dialog{
	title = "Change Color",
	onclose = function()
		if timer then timer:stop() end
		if siteListener then app.events:off(siteListener) end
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

dlg:newrow()
dlg:canvas{
	id = "info",
	height = TEXT_H, vexpand = false,
	onpaint = function(ev)
		local gc = ev.context
		gc.color = app.theme.color.text
		gc:fillText(info, 0, (gc.height - gc:measureText(info).height) // 2)
	end,
}

signature = readSelection()
siteListener = app.events:on("sitechange", update)
timer = Timer{ interval = 0.25, ontick = update }
timer:start()

dlg:show{ wait = false }
