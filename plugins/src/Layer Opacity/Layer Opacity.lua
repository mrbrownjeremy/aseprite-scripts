-- Layer Opacity: an Aseprite extension that puts the "Opacity for non-active
-- layers" setting (Edit > Preferences > Experimental) in a small window of preset
-- buttons you can leave open, and adds a command to switch it on and off.
--
-- Adds to the View menu:
--   View > Non-active Layer Opacity...   opens the window (0, 32, 64, 128, 255)
--   View > Switch Non-active Layer Opacity   flips between full (255) and the
--                                             last value below full
-- Both can get a shortcut in Edit > Keyboard Shortcuts (search "non-active").
--
-- Changes take effect at once in every open sprite. The value is Aseprite's own
-- preference, so the Preferences dialog shows the same number.

local M = {}

local FULL = 255
local DEFAULT_DIM = 128
local PRESETS = { 0, 32, 64, 128, 255 }

-- Reads Aseprite's current setting (0 to 255).
function M.get()
  return app.preferences.experimental.nonactive_layers_opacity
end

-- Sets Aseprite's setting and redraws. The editor reads nonactive_layers_opacity;
-- preview windows read the _preview copy, which the Preferences dialog also keeps
-- in step, so both are set.
function M.set(value)
  value = math.max(0, math.min(FULL, math.floor((tonumber(value) or FULL) + 0.5)))
  local exp = app.preferences.experimental
  exp.nonactive_layers_opacity = value
  exp.nonactive_layers_opacity_preview = value
  if app.isUIAvailable then app.refresh() end
  return value
end

-- Flips between full opacity and the last value below full (remembered in
-- `store`, a table saved between sessions). Returns the new value.
function M.switch(store)
  local current = M.get()
  if current < FULL then
    store.dim = current
    return M.set(FULL)
  end
  return M.set(store.dim or DEFAULT_DIM)
end

local dialog -- the open window, if any

-- The color the swatches and strip fade, standing in for layer pixels.
local INK = { r = 32, g = 36, b = 56 }

-- Light and dark gray squares, like Aseprite's transparent background.
function M.paintChecker(gc, rect)
  local CELL = 4
  for y = 0, rect.height - 1, CELL do
    for x = 0, rect.width - 1, CELL do
      local light = ((x // CELL) + (y // CELL)) % 2 == 0
      gc.color = light and Color(204, 204, 204) or Color(153, 153, 153)
      gc:fillRect(Rectangle(rect.x + x, rect.y + y,
        math.min(CELL, rect.width - x), math.min(CELL, rect.height - y)))
    end
  end
end

-- Saves the window's place as a plain table (plugin preferences can't hold a
-- Rectangle).
local function saveBounds(store, dlg)
  local b = dlg.bounds
  store.bounds = { x = b.x, y = b.y, width = b.width, height = b.height }
end

local function showWindow(store)
  if dialog then
    -- Already open: close it and open it again in the same place, which brings
    -- it to the front.
    saveBounds(store, dialog)
    dialog:close()
  end

  local dlg
  dlg = Dialog{
    title = "Non-active Layer Opacity",
    onclose = function()
      if dialog == dlg then
        saveBounds(store, dlg)
        dialog = nil
      end
    end,
  }
  dialog = dlg

  local function pick(value)
    M.set(value)
    if value < FULL then store.dim = value end
    dlg:repaint()
  end

  -- Demo: two ways to show the presets without numbers, one above the other.

  -- 1. Fading swatches: one button per preset, a dark square over a
  -- checkerboard at that opacity. The current setting's button is pressed in.
  local SWATCH = 14
  for _, value in ipairs(PRESETS) do
    dlg:canvas{
      width = SWATCH + 8, height = SWATCH + 6, hexpand = false, vexpand = false,
      onpaint = function(ev)
        local gc, on = ev.context, M.get() == value
        gc:drawThemeRect(on and "buttonset_item_pushed" or "buttonset_item_normal",
          Rectangle(0, 0, gc.width, gc.height))
        local x0, y0 = (gc.width - SWATCH) // 2, (gc.height - SWATCH) // 2
        M.paintChecker(gc, Rectangle(x0, y0, SWATCH, SWATCH))
        gc.color = Color{ r = INK.r, g = INK.g, b = INK.b, a = value }
        gc:fillRect(Rectangle(x0, y0, SWATCH, SWATCH))
      end,
      onmousedown = function(ev)
        if ev.button == MouseButton.LEFT then pick(value) end
      end,
    }
  end
  dlg:newrow()

  -- 3. Strip: clear to solid, with a tick at each preset and a marker under the
  -- current setting (also for values set in Preferences). A click picks the
  -- nearest tick.
  local BAR, MARK = 10, 4
  local stripWidth = 1
  local function xFor(value, w) return 2 + math.floor((w - 5) * value / FULL + 0.5) end
  dlg:canvas{
    height = BAR + MARK + 4, vexpand = false,
    onpaint = function(ev)
      local gc = ev.context
      stripWidth = gc.width
      local bar = Rectangle(2, 1, gc.width - 4, BAR)
      M.paintChecker(gc, bar)
      for i = 0, bar.width - 1 do
        local a = math.floor(FULL * i / math.max(1, bar.width - 1) + 0.5)
        gc.color = Color{ r = INK.r, g = INK.g, b = INK.b, a = a }
        gc:fillRect(Rectangle(bar.x + i, bar.y, 1, bar.height))
      end
      gc.color = app.theme.color.text
      gc:strokeRect(Rectangle(bar.x - 1, bar.y - 1, bar.width + 2, bar.height + 2))
      for _, value in ipairs(PRESETS) do
        gc:fillRect(Rectangle(xFor(value, gc.width), bar.y + bar.height + 1, 1, 2))
      end
      -- Marker: a small triangle pointing up at the current value.
      local x, y = xFor(M.get(), gc.width), bar.y + bar.height + 1
      for row = 0, MARK - 1 do
        gc:fillRect(Rectangle(x - row, y + row, row * 2 + 1, 1))
      end
    end,
    onmousedown = function(ev)
      if ev.button ~= MouseButton.LEFT then return end
      local best, bestDist = PRESETS[1], math.huge
      for _, value in ipairs(PRESETS) do
        local d = math.abs(xFor(value, stripWidth) - ev.x)
        if d < bestDist then best, bestDist = value, d end
      end
      pick(best)
    end,
  }

  dlg:show{ wait = false }
  -- Reopen where it was last left, at its own natural size.
  local b = store.bounds
  if b then
    local size = dlg.bounds
    dlg.bounds = Rectangle(b.x, b.y, size.width, size.height)
  end
end

function init(plugin)
  local store = plugin.preferences

  plugin:newCommand{
    id = "NonactiveLayerOpacityWindow",
    title = "Non-active Layer Opacity...",
    group = "view_extras",
    onclick = function() showWindow(store) end,
  }

  plugin:newCommand{
    id = "SwitchNonactiveLayerOpacity",
    title = "Switch Non-active Layer Opacity",
    group = "view_extras",
    onclick = function()
      M.switch(store)
      if dialog then dialog:repaint() end
    end,
  }
end

function exit(plugin)
  if dialog then
    saveBounds(plugin.preferences, dialog)
    dialog:close()
  end
end

return M
