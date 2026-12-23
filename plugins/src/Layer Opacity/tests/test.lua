-- Headless tests for Layer Opacity. Restores the user's setting afterwards.
local dir = app.params.dir
local M = dofile(dir .. "/../Layer Opacity.lua")
local exp = app.preferences.experimental
local original = exp.nonactive_layers_opacity
local originalPreview = exp.nonactive_layers_opacity_preview

local ok, err = pcall(function()
  local function check(cond, msg) if not cond then error(msg, 2) end end

  check(M.set(49) == 49 and M.get() == 49, "set 49")
  exp.nonactive_layers_opacity_preview = 200
  M.set(50)
  check(exp.nonactive_layers_opacity_preview == 200, "Preview window setting untouched")
  check(M.set(-5) == 0, "clamps below 0")
  check(M.set(999) == 255, "clamps above 255")

  local store = {}
  M.set(80)
  check(M.switch(store) == 255 and store.dim == 80, "switch to full remembers 80")
  check(M.switch(store) == 80, "switch back to 80")
  local fresh = {}
  M.set(255)
  check(M.switch(fresh) == 128, "switch with nothing remembered uses 128")

  -- A window left at the far right of a big display comes back inside a smaller one.
  local x, y = M.fit(1955, 71, 238, 80, 1728, 1051)
  check(x == 1490 and y == 71, "off the right edge")
  x, y = M.fit(-300, 2000, 238, 80, 1728, 1051)
  check(x == 0 and y == 971, "off the left and bottom edges")
  x, y = M.fit(100, 200, 238, 80, 1728, 1051)
  check(x == 100 and y == 200, "already inside: not moved")
  x, y = M.fit(50, 50, 238, 80, 200, 60)
  check(x == 0 and y == 0, "main window smaller than the window")

  -- The extension registers both commands in the View menu.
  local cmds = {}
  local fake = { preferences = {} }
  function fake:newCommand(t) cmds[t.id] = t end
  init(fake)
  check(cmds.NonactiveLayerOpacityWindow and cmds.SwitchNonactiveLayerOpacity, "commands registered")
  M.set(255)
  cmds.SwitchNonactiveLayerOpacity.onclick()
  check(M.get() == 128, "switch command works")
end)

exp.nonactive_layers_opacity = original
exp.nonactive_layers_opacity_preview = originalPreview
if not ok then print("FAILED: " .. tostring(err)) else print("All layer opacity tests passed") end
