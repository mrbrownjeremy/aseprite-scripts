-- Prints the folder of Aseprite's built-in extensions (for run.sh).
THEME_EDITOR_AS_LIBRARY = true
local M = dofile(app.params.dir .. "/../Theme Editor.lua")
print(M.builtinExtensionsDir())
