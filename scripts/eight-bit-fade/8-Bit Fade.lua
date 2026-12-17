-- 8-Bit Fade
-- Fades the selected frame in from black or out to black the way 8-bit consoles did,
-- by stepping red, green and blue through a few levels at different moments instead
-- of all together (the Sega Master System has 4 levels per channel). Every step is a
-- new frame, copied from the selected frame, so the sprite gets as many frames as the
-- fade needs.
--
-- Styles:
--   uniform     all three channels step together (Castle of Illusion)
--   sequential  one channel finishes, then the next (Ninja Gaiden)
--   cyclic      one level of each channel in turn (Master of Darkness)
--   priority    each color starts with the first channel it contains (Phantasy Star)
-- The channel order (blue, green, red by default) applies to the last three.
--
-- Use: select a frame (or a range of frames: the fade in goes on the first, the fade
-- out on the last), run File > Scripts > 8-Bit Fade, pick the options, OK.
-- With "Fade the existing frames" on, no frames are added: the fade is applied to the
-- frames of the animation as they are (the selected frames, or all of them if only one
-- is selected), each keeping its own artwork.
-- Needs an RGB sprite. Layers that are hidden are left alone.
--
-- From the command line:
--   aseprite -b art.aseprite --script-param style=cyclic --script-param fade=in \
--     --script "8-Bit Fade.lua" --save-as faded.aseprite
-- Params: fade (in|out|both), style (uniform|sequential|cyclic|priority),
--         order (bgr|brg|gbr|grb|rbg|rgb; first letter moves first when fading in),
--         existing (true|false: fade the existing frames instead of adding any),
--         levels (4|8|16), black (true|false: include the all-black frame),
--         timing (copies|duration), duration (ms per frame, with timing=duration),
--         copies (frames per step; each keeps the frame's own duration).
--
-- https://github.com/mrbrownjeremy/aseprite-scripts

local M = {}

M.STYLES = { "uniform", "sequential", "cyclic", "priority" }
M.STYLE_NAMES = {
  uniform = "Uniform (Castle of Illusion)",
  sequential = "Sequential (Ninja Gaiden)",
  cyclic = "Cyclic (Master of Darkness)",
  priority = "Priority (Phantasy Star)",
}
M.ORDERS = { "bgr", "brg", "gbr", "grb", "rbg", "rgb" }
M.LEVELS = { 4, 8, 16 }

local CHANNEL = { r = 1, g = 2, b = 3 }
local CHANNEL_NAME = { r = "Red", g = "Green", b = "Blue" }

function M.orderChannels(order)
  local t = {}
  for i = 1, 3 do t[i] = CHANNEL[order:sub(i, i)] end
  return t
end

function M.orderName(order)
  local t = {}
  for i = 1, 3 do t[i] = CHANNEL_NAME[order:sub(i, i)] end
  return table.concat(t, ", ")
end

-- 8-bit channel value <-> level (0 .. levels-1).
function M.levelOf(v, levels) return math.floor(v * (levels - 1) / 255 + 0.5) end
function M.valueOf(l, levels) return math.floor(l * 255 / (levels - 1) + 0.5) end

-- Each step is a list of the channels (1 red, 2 green, 3 blue) that move up one level.
local function globalSteps(style, ch, levels)
  local steps, n = {}, levels - 1
  if style == "uniform" then
    for _ = 1, n do steps[#steps + 1] = { 1, 2, 3 } end
  elseif style == "sequential" then
    for _, c in ipairs(ch) do
      for _ = 1, n do steps[#steps + 1] = { c } end
    end
  else -- cyclic
    for _ = 1, n do
      for _, c in ipairs(ch) do steps[#steps + 1] = { c } end
    end
  end
  return steps
end

-- Priority: only channels the color contains take turns, the first in `ch` first.
-- A color with fewer channels finishes sooner and then holds.
local function prioritySteps(target, ch, levels)
  local present = {}
  for _, c in ipairs(ch) do
    if target[c] > 0 then present[#present + 1] = c end
  end
  local steps = {}
  for _ = 1, levels - 1 do
    for _, c in ipairs(present) do steps[#steps + 1] = { c } end
  end
  while #steps < 3 * (levels - 1) do steps[#steps + 1] = {} end
  return steps
end

local function statesFor(target, steps)
  local cur = { 0, 0, 0 }
  local states = { { 0, 0, 0 } }
  for _, st in ipairs(steps) do
    for _, c in ipairs(st) do
      if cur[c] < target[c] then cur[c] = cur[c] + 1 end
    end
    states[#states + 1] = { cur[1], cur[2], cur[3] }
  end
  return states
end

-- The fade-in of a list of colors, each { r, g, b } in levels. Returns frames, where
-- frames[1] is all black, the last is every color at its target, and frames[j][i] is
-- color i at that moment, { r, g, b } in levels. Steps in which no color changes are
-- left out, so an image without blue has no blue steps.
function M.fade(targets, style, order, levels)
  local ch = M.orderChannels(order)
  local shared = style ~= "priority" and globalSteps(style, ch, levels)
  local per, total = {}, 0
  for i, t in ipairs(targets) do
    per[i] = statesFor(t, shared or prioritySteps(t, ch, levels))
    total = #per[i] - 1
  end
  local frames = { {} }
  for i = 1, #targets do frames[1][i] = per[i][1] end
  for k = 1, total do
    local changed = false
    for i = 1, #targets do
      local a, b = per[i][k], per[i][k + 1]
      if a[1] ~= b[1] or a[2] ~= b[2] or a[3] ~= b[3] then changed = true; break end
    end
    if changed then
      local f = {}
      for i = 1, #targets do f[i] = per[i][k + 1] end
      frames[#frames + 1] = f
    end
  end
  return frames
end

-- The order the steps play in. `mode` is "in", "out" or "both" (in, then out). Entries are numbers
-- (a state of M.fade's result) or "original" for the untouched frame.
function M.playback(stateCount, mode, withBlack)
  local last = stateCount - 1 -- the states before the full-color one
  local first = withBlack and 1 or 2
  local list = {}
  if mode == "in" or mode == "both" then
    for j = first, last do list[#list + 1] = j end
  end
  list[#list + 1] = "original"
  if mode == "out" or mode == "both" then
    for j = last, first, -1 do list[#list + 1] = j end
  end
  return list
end

local function levelKey(l) return l[1] * 1024 + l[2] * 32 + l[3] end

-- Image layers that show up (the layer and every group above it are visible).
local function visibleImageLayers(sprite)
  local out = {}
  local function walk(layers, parentVisible)
    for _, l in ipairs(layers) do
      local vis = parentVisible and l.isVisible
      if l.isGroup then
        walk(l.layers, vis)
      elseif vis and l.isImage and not l.isReference then
        out[#out + 1] = l
      end
    end
  end
  walk(sprite.layers, true)
  return out
end

-- What a fade of this frame works on: its cels on visible image layers.
function M.sources(sprite, frameNumber)
  local out = {}
  for _, layer in ipairs(visibleImageLayers(sprite)) do
    local cel = layer:cel(frameNumber)
    if cel then
      out[#out + 1] = { layer = layer, image = Image(cel.image), position = cel.position,
                        opacity = cel.opacity, zIndex = cel.zIndex }
    end
  end
  return out
end

-- The distinct colors (as levels) in the sources: targets list and key -> index.
function M.colorsOf(sources, levels)
  local targets, index = {}, {}
  local cache = {}
  local pc = app.pixelColor
  for _, s in ipairs(sources) do
    for it in s.image:pixels() do
      local v = it()
      if not cache[v] and pc.rgbaA(v) > 0 then
        local l = { M.levelOf(pc.rgbaR(v), levels), M.levelOf(pc.rgbaG(v), levels),
                    M.levelOf(pc.rgbaB(v), levels) }
        local key = levelKey(l)
        if not index[key] then
          targets[#targets + 1] = l
          index[key] = #targets
        end
        cache[v] = index[key]
      end
    end
  end
  return targets, index
end

-- A copy of `img` with every color replaced by its state in `frame`.
function M.render(img, frame, index, levels)
  local pc = app.pixelColor
  local out = Image(img)
  local cache = {}
  for it in out:pixels() do
    local v = it()
    local a = pc.rgbaA(v)
    if a > 0 then
      local nv = cache[v]
      if not nv then
        local l = { M.levelOf(pc.rgbaR(v), levels), M.levelOf(pc.rgbaG(v), levels),
                    M.levelOf(pc.rgbaB(v), levels) }
        local s = frame[index[levelKey(l)]]
        nv = pc.rgba(M.valueOf(s[1], levels), M.valueOf(s[2], levels),
                     M.valueOf(s[3], levels), a)
        cache[v] = nv
      end
      it(nv)
    end
  end
  return out
end

-- Works out the fade of a frame without changing anything. Returns a plan, or nil and
-- a message.
function M.plan(sprite, frameNumber, p)
  if sprite.colorMode ~= ColorMode.RGB then
    return nil, "8-Bit Fade needs an RGB sprite. Use Sprite > Color Mode > RGB Color first."
  end
  local sources = M.sources(sprite, frameNumber)
  if #sources == 0 then return nil, "This frame has nothing visible to fade." end
  local targets, index = M.colorsOf(sources, p.levels)
  if #targets == 0 then return nil, "This frame has nothing visible to fade." end
  local states = M.fade(targets, p.style, p.order, p.levels)
  if #states < 2 then return nil, "This frame is all black, so there is nothing to fade." end
  local list = M.playback(#states, p.fade, p.black)
  local copies = p.timing == "copies" and math.max(1, p.copies) or 1
  return { sources = sources, index = index, states = states, list = list,
           copies = copies, frames = #list * copies,
           duration = p.timing == "copies" and sprite.frames[frameNumber].duration * 1000 or p.duration }
end

-- Puts an independent cel with `img` in layer/frame. Copied frames can share their cel
-- with the original (linked cels), and changing a shared cel would change both.
local function replaceCel(sprite, s, fn, img)
  local old = s.layer:cel(fn)
  if old then sprite:deleteCel(old) end
  local cel = sprite:newCel(s.layer, fn, Image(img), s.position)
  cel.opacity = s.opacity
  cel.zIndex = s.zIndex
end

-- Adds the frames and fades them. One undo step. Returns the first frame of the fade.
function M.apply(sprite, frameNumber, plan, levels)
  local first
  app.transaction("8-Bit Fade", function()
    for _ = 2, plan.frames do sprite:newFrame(frameNumber) end
    -- Rendered once per state; cels get their own copy of it.
    local rendered = {}
    for i = 0, plan.frames - 1 do
      local item = plan.list[i // plan.copies + 1]
      local fn = frameNumber + i
      if item ~= "original" then
        rendered[item] = rendered[item] or {}
        for si, s in ipairs(plan.sources) do
          local img = rendered[item][si]
          if not img then
            img = M.render(s.image, plan.states[item], plan.index, levels)
            rendered[item][si] = img
          end
          replaceCel(sprite, s, fn, img)
        end
      else
        if i > 0 or plan.list[1] ~= "original" then
          for _, s in ipairs(plan.sources) do replaceCel(sprite, s, fn, s.image) end
        end
      end
      sprite.frames[fn].duration = plan.duration / 1000
    end
    first = sprite.frames[frameNumber]
  end)
  return first
end

-- Fading frames that already exist instead of adding frames. Frames firstF..lastF keep
-- their own artwork; a fade in changes the first frames, a fade out the last ones
-- (both for "both"). Each step takes `copies` frames. If there are fewer frames than
-- steps, some steps are skipped. Returns a plan, or nil and a message.
local function frameStates(list, copies, available)
  local n = #list
  local maxSteps = math.max(1, available // copies)
  local picked = {}
  if n <= maxSteps then
    picked = list
  else
    for m = 1, maxSteps do
      picked[m] = list[maxSteps == 1 and 1 or 1 + math.floor((m - 1) * (n - 1) / (maxSteps - 1) + 0.5)]
    end
  end
  local out = {}
  for _, j in ipairs(picked) do
    for _ = 1, copies do
      if #out < available then out[#out + 1] = j end
    end
  end
  return out
end

function M.planExisting(sprite, firstF, lastF, p)
  if sprite.colorMode ~= ColorMode.RGB then
    return nil, "8-Bit Fade needs an RGB sprite. Use Sprite > Color Mode > RGB Color first."
  end
  local perFrame, all = {}, {}
  for fn = firstF, lastF do
    perFrame[fn] = M.sources(sprite, fn)
    for _, src in ipairs(perFrame[fn]) do all[#all + 1] = src end
  end
  local targets, index = M.colorsOf(all, p.levels)
  if #targets == 0 then return nil, "These frames have nothing visible to fade." end
  local states = M.fade(targets, p.style, p.order, p.levels)
  if #states < 2 then return nil, "These frames are all black, so there is nothing to fade." end
  local list = {}
  for j = p.black and 1 or 2, #states - 1 do list[#list + 1] = j end
  local copies = math.max(1, p.copies or 1)
  local n = lastF - firstF + 1
  local inAvail = p.fade == "in" and n or p.fade == "both" and n // 2 or 0
  local outAvail = p.fade == "out" and n or p.fade == "both" and n // 2 or 0
  local assign, changed = {}, 0
  for k, j in ipairs(frameStates(list, copies, inAvail)) do
    assign[firstF + k - 1] = j
    changed = changed + 1
  end
  local rev = {}
  for i = #list, 1, -1 do rev[#rev + 1] = list[i] end
  local outs = frameStates(rev, copies, outAvail)
  for k, j in ipairs(outs) do
    assign[lastF - #outs + k] = j
    changed = changed + 1
  end
  return { perFrame = perFrame, assign = assign, states = states, index = index,
           changed = changed }
end

function M.applyExisting(sprite, plan, levels)
  app.transaction("8-Bit Fade", function()
    for fn, j in pairs(plan.assign) do
      for _, src in ipairs(plan.perFrame[fn]) do
        replaceCel(sprite, src, fn, M.render(src.image, plan.states[j], plan.index, levels))
      end
    end
  end)
end

if FADE_AS_LIBRARY then return M end

---------------------------------------------------------------------------
-- Command line and dialog

local function boolParam(v, default)
  if v == nil then return default end
  return v == "true" or v == "1"
end

local function oneOf(v, list)
  for _, s in ipairs(list) do if s == v then return true end end
  return false
end

if not app.sprite then
  if app.isUIAvailable then app.alert("Open a sprite first.") end
  return
end

local sprite = app.sprite
local frameNumber = app.frame and app.frame.frameNumber or 1
local params = app.params
local defaultMs = math.floor(sprite.frames[frameNumber].duration * 1000 + 0.5)

-- Where the fades go. With two or more frames selected in the timeline, a fade in
-- goes on the first of them and a fade out on the last. Otherwise both use the
-- current frame.
local firstF, lastF = frameNumber, frameNumber
if app.range and #app.range.frames > 1 then
  firstF, lastF = math.huge, 0
  for _, f in ipairs(app.range.frames) do
    firstF = math.min(firstF, f.frameNumber)
    lastF = math.max(lastF, f.frameNumber)
  end
end

-- The fades to make, last frame first so the frame numbers of the others hold.
local function targets(mode)
  if mode == "both" and firstF ~= lastF then
    return { { mode = "out", frame = lastF }, { mode = "in", frame = firstF } }
  elseif mode == "out" then
    return { { mode = "out", frame = lastF } }
  end
  return { { mode = mode, frame = firstF } }
end

-- The frames "existing frames" mode works on: the selection, or else every frame.
local spanFirst, spanLast = firstF, lastF
if firstF == lastF then spanFirst, spanLast = 1, #sprite.frames end

local function run(p)
  if p.existing then
    local plan, err = M.planExisting(sprite, spanFirst, spanLast, p)
    if not plan then
      if app.isUIAvailable then app.alert(err) else print(err) end
      return
    end
    M.applyExisting(sprite, plan, p.levels)
    app.refresh()
    return
  end
  local plans = {}
  for i, t in ipairs(targets(p.fade)) do
    local q = {}
    for k, v in pairs(p) do q[k] = v end
    q.fade = t.mode
    local plan, err = M.plan(sprite, t.frame, q)
    if not plan then
      if app.isUIAvailable then app.alert(err) else print(err) end
      return
    end
    plans[i] = { plan = plan, frame = t.frame }
  end
  local first
  app.transaction("8-Bit Fade", function()
    for _, x in ipairs(plans) do
      local f = M.apply(sprite, x.frame, x.plan, p.levels)
      first = first or f
    end
  end)
  if app.isUIAvailable then app.frame = sprite.frames[firstF] end
  app.refresh()
end

local function paramsFromCommandLine()
  local style = params.style or "cyclic"
  local order = params.order or "bgr"
  local levels = tonumber(params.levels) or 4
  if not oneOf(style, M.STYLES) then error("style must be one of " .. table.concat(M.STYLES, ", ")) end
  if not oneOf(order, M.ORDERS) then error("order must be one of " .. table.concat(M.ORDERS, ", ")) end
  if not oneOf(levels, M.LEVELS) then error("levels must be 4, 8 or 16") end
  return { fade = oneOf(params.fade, { "in", "out", "both" }) and params.fade or "in", style = style, order = order,
           levels = levels, black = boolParam(params.black, true),
           existing = boolParam(params.existing, false),
           timing = params.timing or "copies",
           duration = params.timing == "duration" and tonumber(params.duration) or defaultMs,
           copies = tonumber(params.copies) or 1 }
end

if not app.isUIAvailable or params.style or params.fade then
  run(paramsFromCommandLine())
  return
end

if sprite.colorMode ~= ColorMode.RGB then
  app.alert("8-Bit Fade needs an RGB sprite. Use Sprite > Color Mode > RGB Color first.")
  return
end

local dlg = Dialog("8-Bit Fade")
local FADE_OPTIONS = { "In, from black", "Out, to black", "In, then out" }
local FADE_MODES = { "in", "out", "both" }
local TIMING_OPTIONS = { "Repeat each step", "Change the frame duration" }
local styleNames, levelNames, orderNames = {}, {}, {}
for _, s in ipairs(M.STYLES) do styleNames[#styleNames + 1] = M.STYLE_NAMES[s] end
for _, l in ipairs(M.LEVELS) do
  levelNames[#levelNames + 1] = l == 4 and "4 (Master System)" or tostring(l)
end
for _, o in ipairs(M.ORDERS) do orderNames[#orderNames + 1] = M.orderName(o) end

local function indexOf(list, v)
  for i, s in ipairs(list) do if s == v then return i end end
end

local function fromDialog()
  local d = dlg.data
  local copies = d.timing == TIMING_OPTIONS[1]
  return { fade = FADE_MODES[indexOf(FADE_OPTIONS, d.fade)],
           style = M.STYLES[indexOf(styleNames, d.style)],
           order = M.ORDERS[indexOf(orderNames, d.order)],
           levels = M.LEVELS[indexOf(levelNames, d.levels)],
           black = d.black, existing = d.existing,
           timing = (copies or d.existing) and "copies" or "duration",
           duration = copies and defaultMs or math.max(1, math.floor(d.duration + 0.5)),
           copies = math.max(1, math.floor(d.copies + 0.5)) }
end

-- Counting frames means going through the pixels, so remember it per set of choices.
local counts = {}
local function update()
  local p = fromDialog()
  local d = dlg.data
  dlg:modify{ id = "order", visible = p.style ~= "uniform" }
  dlg:modify{ id = "copies", visible = p.timing == "copies" }
  dlg:modify{ id = "duration", visible = p.timing == "duration" }
  dlg:modify{ id = "timing", visible = not p.existing }
  if p.existing then
    local key = table.concat({ p.style, p.order, p.levels, tostring(p.black), p.fade, p.copies,
      spanFirst, spanLast }, "|")
    if not counts[key] then
      local plan = M.planExisting(sprite, spanFirst, spanLast, p)
      counts[key] = plan and plan.changed or 0
    end
    dlg:modify{ id = "where", text = string.format("Fade %s across frames %d to %d", p.fade == "both" and "in and out" or p.fade, spanFirst, spanLast) }
    dlg:modify{ id = "info", text = counts[key] == 0 and "Nothing to fade."
      or string.format("%d frames change, none added", counts[key]) }
    return
  end
  local frames, seconds, where = 0, 0, {}
  for _, t in ipairs(targets(p.fade)) do
    local key = table.concat({ p.style, p.order, p.levels, tostring(p.black), t.mode, t.frame }, "|")
    if not counts[key] then
      local plan = M.plan(sprite, t.frame, { fade = t.mode, style = p.style, order = p.order,
        levels = p.levels, black = p.black, timing = "duration", copies = 1, duration = 1 })
      counts[key] = plan and #plan.list or 0
    end
    local n = counts[key] * (p.timing == "copies" and p.copies or 1)
    frames = frames + n
    local ms = p.timing == "copies" and sprite.frames[t.frame].duration * 1000 or p.duration
    seconds = seconds + n * ms / 1000
    where[#where + 1] = string.format("%s on frame %d", t.mode == "both" and "in and out" or t.mode, t.frame)
  end
  dlg:modify{ id = "where", text = "Fade " .. table.concat(where, ", ") }
  local text = frames == 0 and "Nothing to fade."
    or string.format("%d frames, %.2f s in all", frames, seconds)
  dlg:modify{ id = "info", text = text }
end

dlg:combobox{ id = "fade", label = "Fade", options = FADE_OPTIONS, option = FADE_OPTIONS[1],
           onchange = update }
dlg:label{ id = "where", text = " " }
dlg:combobox{ id = "style", label = "Style", options = styleNames, option = styleNames[3],
           onchange = update }
dlg:combobox{ id = "order", label = "Order", options = orderNames, option = orderNames[1],
           onchange = update }
dlg:combobox{ id = "levels", label = "Levels", options = levelNames, option = levelNames[1],
           onchange = update }
dlg:check{ id = "black", text = "Include the all-black frame", selected = true,
           onclick = update }
dlg:newrow()
dlg:check{ id = "existing", text = "Fade the existing frames (add none)", selected = false,
           onclick = update }
dlg:separator{ text = "Timing" }
dlg:combobox{ id = "timing", label = "More time by", options = TIMING_OPTIONS,
           option = TIMING_OPTIONS[1], onchange = update }
dlg:number{ id = "copies", label = "Frames per step", text = "1", decimals = 0,
            onchange = update }
dlg:number{ id = "duration", label = "Frame (ms)", text = tostring(defaultMs), decimals = 0,
            visible = false, onchange = update }
dlg:label{ id = "info", text = " " }
dlg:button{ id = "ok", text = "Fade", focus = true }
dlg:button{ id = "cancel", text = "Cancel" }

update()
dlg:show()
if dlg.data.ok then run(fromDialog()) end
