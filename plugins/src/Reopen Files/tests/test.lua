-- Headless tests for Reopen Files (the list logic; events need the UI).
local dir = app.params.dir
local M = dofile(dir .. "/../Reopen Files.lua")

local ok, err = pcall(function()
  local function check(cond, msg) if not cond then error(msg, 2) end end

  local a, b, c = { filename = "/x/a.aseprite" }, { filename = "Sprite-0001" }, { filename = "/x/c.aseprite" }
  local exists = { ["/x/a.aseprite"] = true, ["/x/c.aseprite"] = true }
  local isFile = function(p) return exists[p] == true end

  local paths, idx = M.collect({ a, b, c }, c, isFile)
  check(#paths == 2 and paths[1] == "/x/a.aseprite" and paths[2] == "/x/c.aseprite", "unsaved sprite skipped")
  check(idx == 2, "active index counts only saved files")
  paths, idx = M.collect({ a, b }, b, isFile)
  check(#paths == 1 and idx == 0, "active unsaved sprite gives 0")
  paths = M.collect({}, nil, isFile)
  check(#paths == 0, "empty list")

  local round = M.decode(M.encode({ "/x/a b.aseprite", "/y/ü.aseprite" }))
  check(#round == 2 and round[2] == "/y/ü.aseprite", "encode/decode round trip")
  check(#M.decode(nil) == 0 and #M.decode("") == 0, "decode empty")

  local opened = {}
  local open = function(p) opened[#opened + 1] = p; return { path = p } end
  exists["/x/gone.aseprite"] = nil
  local front = M.restore({ "/x/a.aseprite", "/x/gone.aseprite", "/x/c.aseprite" }, 1, isFile, open)
  check(#opened == 2 and opened[2] == "/x/c.aseprite", "missing file skipped")
  check(front.path == "/x/a.aseprite", "saved active file comes to the front")
  front = M.restore({ "/x/a.aseprite", "/x/c.aseprite" }, 0, isFile, open)
  check(front.path == "/x/c.aseprite", "falls back to the last opened")
  front = M.restore({ "/x/a.aseprite" }, 1, isFile, function() error("boom") end)
  check(front == nil, "open failure tolerated")
end)

if not ok then print("FAILED: " .. tostring(err)) else print("All reopen files tests passed") end
