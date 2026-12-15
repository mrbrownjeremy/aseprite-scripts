-- Layer Opacity: an Aseprite extension that puts the "Opacity for non-active
-- layers" setting (Edit > Preferences > Experimental) in a small window of preset
-- buttons you can leave open, and adds a command to switch it on and off.
--
-- Adds to the View menu:
--   View > Non-active Layer Opacity...   opens the window: buttons 0 1 2 3 F
--                                        (opacity 0, 32, 64, 128, 255)
--   View > Switch Non-active Layer Opacity   flips between full (255) and the
--                                             last value below full
-- Both can get a shortcut in Edit > Keyboard Shortcuts (search "non-active").
--
-- Changes take effect at once in every open sprite. The value is Aseprite's own
-- preference, so the Preferences dialog shows the same number.

local M = {}

local FULL = 255
local DEFAULT_DIM = 128
-- The window's buttons, in order: what each says and the opacity it sets.
-- Steps count up from 0; F is full (other layers look normal).
local PRESETS = {
  { text = "0", value = 0 },
  { text = "1", value = 32 },
  { text = "2", value = 64 },
  { text = "3", value = 128 },
  { text = "F", value = 255 },
}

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

  for _, preset in ipairs(PRESETS) do
    dlg:button{
      text = preset.text,
      onclick = function()
        M.set(preset.value)
        if preset.value < FULL then store.dim = preset.value end
      end,
    }
  end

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
