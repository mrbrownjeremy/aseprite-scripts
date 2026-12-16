---------------------------------------------------------------
-- Change Color Property
--
-- A small window with one row of color swatches. Clicking one
-- sets the timeline color of the selected layers or cels (or the
-- active cel when nothing is selected). The last swatch, with a
-- slash through it, clears the color.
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

-- Swatch size, in UI pixels.
local SIZE = 16

local function setColor(color)
	local list
	if app.range.type == RangeType.CELS then
		list = app.range.cels
	elseif app.range.type == RangeType.LAYERS then
		list = app.range.layers
	elseif app.cel then
		list = { app.cel }
	end
	if not list then return end

	app.transaction("Change Color", function()
		for _, item in ipairs(list) do item.color = color end
	end)
	app.refresh()
end

local held -- index of the swatch being pressed

local dlg = Dialog("Change Color")

-- Aseprite's buttons can only show text, so each swatch is a small
-- canvas drawn with the theme's own button art.
for i, choice in ipairs(choices) do
	dlg:canvas{
		id = "swatch" .. i,
		width = SIZE, height = SIZE,
		hexpand = false, vexpand = false,
		onpaint = function(ev)
			local gc = ev.context
			gc:drawThemeRect(i == held and "buttonset_item_pushed" or "buttonset_item_normal",
				Rectangle(0, 0, SIZE, SIZE))
			local inner = Rectangle(3, 3, SIZE - 6, SIZE - 7)
			if choice.color.alpha > 0 then
				gc.color = choice.color
				gc:fillRect(inner)
			else
				-- "None": an empty box with a slash through it.
				gc.color = app.theme.color.button_normal_text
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

dlg:show{ wait = false }
