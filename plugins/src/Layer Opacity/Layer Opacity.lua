-- Layer Opacity: an Aseprite extension that puts the "Opacity for non-active
-- layers" setting (Edit > Preferences > Experimental) in a small window you can
-- leave open, and adds a command to switch it on and off.
--
-- Adds to the View menu:
--   View > Non-active Layer Opacity...   opens the window
--   View > Switch Non-active Layer Opacity   flips between full (255) and the
--                                             last value below full
-- Both can get a shortcut in Edit > Keyboard Shortcuts (search "non-active").
--
-- Changes take effect at once in every open sprite. The value is Aseprite's own
-- preference, so the Preferences dialog shows the same number.

local M = {}

local FULL = 255
local DEFAULT_DIM = 128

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

-- Saves the window's place as a plain table (plugin preferences can't hold a
-- Rectangle).
local function saveBounds(store, dlg)
  local b = dlg.bounds
  store.bounds = { x = b.x, y = b.y, width = b.width, height = b.height }
end

local function showWindow(store)
  if dialog then
    -- Already open: close it and open it again in the same place, which brings
    -- it to the front with the current value.
    saveBounds(store, dialog)
    dialog:close()
  end

  local dlg
  dlg = Dialog{
    title = "Non-active Layers",
    onclose = function()
      if dialog == dlg then
        saveBounds(store, dlg)
        dialog = nil
      end
    end,
  }
  dialog = dlg

  local function apply(value)
    value = M.set(value)
    if value < FULL then store.dim = value end
    dlg:modify{ id = "opacity", value = value }
  end

  dlg:slider{
    id = "opacity",
    label = "Opacity:",
    min = 0,
    max = FULL,
    value = M.get(),
    onchange = function() apply(dlg.data.opacity) end,
  }
  dlg:newrow()
  dlg:button{ text = "0", onclick = function() apply(0) end }
  dlg:button{ text = "64", onclick = function() apply(64) end }
  dlg:button{ text = "128", onclick = function() apply(128) end }
  dlg:button{ text = "192", onclick = function() apply(192) end }
  dlg:button{ text = "255", onclick = function() apply(FULL) end }
  dlg:separator()
  dlg:button{
    text = "Switch",
    onclick = function()
      M.switch(store)
      dlg:modify{ id = "opacity", value = M.get() }
    end,
  }
  dlg:button{ text = "Close", onclick = function() dlg:close() end }

  local b = store.bounds
  if b then
    dlg:show{ wait = false, bounds = Rectangle(b.x, b.y, b.width, b.height) }
  else
    dlg:show{ wait = false }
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
      if dialog then dialog:modify{ id = "opacity", value = M.get() } end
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
