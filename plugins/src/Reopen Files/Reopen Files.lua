-- Reopen Files: an Aseprite extension that reopens the files that were open
-- when you last quit, in the same order, with the same one in front.
--
-- While you work it keeps a list of the open files that exist on disk (in the
-- extension's preferences). At startup, if Aseprite was started with nothing
-- open, it opens that list. Sprites that were never saved have no file, so
-- they can't come back. Files that were moved or deleted are skipped.

local M = {}

-- Commands after which the list is brought up to date.
local TRACKED = {
  OpenFile = true, SaveFile = true, SaveFileAs = true, SaveFileCopyAs = true,
  CloseFile = true, CloseAllFiles = true, NewFile = true, Exit = true,
}

-- The paths of `sprites` that are files on disk, in order, plus the index of
-- `active` among them (0 if it isn't one). `isFile` is app.fs.isFile.
function M.collect(sprites, active, isFile)
  local paths, activeIndex = {}, 0
  for _, sprite in ipairs(sprites) do
    local name = sprite.filename
    if name and name ~= "" and isFile(name) then
      paths[#paths + 1] = name
      if sprite == active then activeIndex = #paths end
    end
  end
  return paths, activeIndex
end

-- Plugin preferences hold plain values, so the list is stored as one string.
function M.encode(paths) return table.concat(paths, "\n") end

function M.decode(text)
  local paths = {}
  for line in tostring(text or ""):gmatch("[^\n]+") do paths[#paths + 1] = line end
  return paths
end

-- Opens each path that is still a file; returns the sprite for `activeIndex`
-- (an index into `paths`) or the last one opened. `open` is app.open.
function M.restore(paths, activeIndex, isFile, open)
  local active, last
  for i, path in ipairs(paths) do
    if isFile(path) then
      local ok, sprite = pcall(open, path)
      if ok and sprite then
        last = sprite
        if i == activeIndex then active = sprite end
      end
    end
  end
  return active or last
end

local quitting = false  -- Exit was chosen and may still be cancelled
local restoring = false -- the list is being reopened; don't overwrite it yet

local function save(store)
  if quitting or restoring then return end
  local paths, activeIndex = M.collect(app.sprites, app.sprite, app.fs.isFile)
  store.files = M.encode(paths)
  store.active = activeIndex
end

function init(plugin)
  local store = plugin.preferences

  -- Only at startup: if something is already open (files given on the command
  -- line, or the extension was just installed), leave it alone.
  if app.isUIAvailable and #app.sprites == 0 and store.files and store.files ~= "" then
    restoring = true
    local timer
    timer = Timer{
      interval = 0.5,
      ontick = function()
        timer:stop()
        local front = M.restore(M.decode(store.files), store.active or 0,
                                app.fs.isFile, app.open)
        if front then app.sprite = front end
        restoring = false
        save(store)
      end,
    }
    timer:start()
  end

  if not app.isUIAvailable then return end

  app.events:on("beforecommand", function(ev)
    if ev.name == "Exit" then quitting = true end
  end)
  app.events:on("aftercommand", function(ev)
    if ev.name == "Exit" then quitting = false end -- cancelled
    if TRACKED[ev.name] then save(store) end
  end)
  app.events:on("sitechange", function()
    if #app.sprites > 0 then save(store) end
  end)
end

function exit(plugin) end

return M
