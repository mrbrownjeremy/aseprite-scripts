-- Headless tests for 8-Bit Fade. Run with scripts/eight-bit-fade/tests/run.sh
FADE_AS_LIBRARY = true
local M = dofile(app.params.dir .. "/../8-Bit Fade.lua")
local pc = app.pixelColor
local failures = 0
local function check(name, cond, msg)
  if not cond then failures = failures + 1; print("FAIL " .. name .. ": " .. (msg or "")) end
end
local function str(frames, i)
  local t = {}
  for j, f in ipairs(frames) do t[j] = f[i][1] .. f[i][2] .. f[i][3] end
  return table.concat(t, " ")
end

-- White, 4 levels, blue first.
local white = { { 3, 3, 3 } }
check("uniform", str(M.fade(white, "uniform", "bgr", 4), 1) == "000 111 222 333",
      str(M.fade(white, "uniform", "bgr", 4), 1))
check("sequential", str(M.fade(white, "sequential", "bgr", 4), 1)
  == "000 001 002 003 013 023 033 133 233 333", str(M.fade(white, "sequential", "bgr", 4), 1))
check("cyclic", str(M.fade(white, "cyclic", "bgr", 4), 1)
  == "000 001 011 111 112 122 222 223 233 333", str(M.fade(white, "cyclic", "bgr", 4), 1))
check("rygar order", str(M.fade(white, "sequential", "rgb", 4), 1)
  == "000 100 200 300 310 320 330 331 332 333", str(M.fade(white, "sequential", "rgb", 4), 1))

-- Priority: seafoam (0,3,2) starts with blue, orange (3,2,0) with green, red (3,0,0) with red.
local cols = { { 0, 3, 2 }, { 3, 2, 0 }, { 3, 0, 0 } }
local f = M.fade(cols, "priority", "bgr", 4)
check("priority first step", f[2][1][3] == 1 and f[2][2][2] == 1 and f[2][3][1] == 1,
      "first step should move blue, green, red respectively")
check("priority ends at target", f[#f][1][2] == 3 and f[#f][2][1] == 3 and f[#f][3][1] == 3)

-- Idle steps are dropped: no blue anywhere means no blue-only steps.
local g = M.fade({ { 3, 3, 0 } }, "sequential", "bgr", 4)
check("idle steps dropped", #g == 7, "got " .. #g .. " states: " .. str(g, 1))

-- Playback order.
local function join(l) local t = {} for i, v in ipairs(l) do t[i] = tostring(v) end return table.concat(t, ",") end
check("fade in", join(M.playback(4, "in", true)) == "1,2,3,original", join(M.playback(4, "in", true)))
check("fade in no black", join(M.playback(4, "in", false)) == "2,3,original")
check("fade out", join(M.playback(4, "out", true)) == "original,3,2,1")
check("fade out no black", join(M.playback(4, "out", false)) == "original,3,2")

-- Whole sprite: two layers, one hidden, one transparent pixel.
local WHITE = pc.rgba(255, 255, 255, 255)
local s = Sprite(4, 4, ColorMode.RGB)
local img = Image(4, 4, ColorMode.RGB)
for x = 0, 3 do img:drawPixel(x, 0, WHITE) end
s.cels[1].image = img
local p = { fade = "in", style = "uniform", order = "bgr", levels = 4, black = true,
            timing = "duration", copies = 1, duration = 80 }
local plan = M.plan(s, 1, p)
check("plan", plan and plan.frames == 4, "frames " .. tostring(plan and plan.frames))
M.apply(s, 1, plan, 4)
check("frame count", #s.frames == 4, "got " .. #s.frames)
local function px(f, x, y) return s.layers[1]:cel(f).image:getPixel(x, y) end
check("black first", px(1, 0, 0) == pc.rgba(0, 0, 0, 255))
check("level 1", px(2, 0, 0) == pc.rgba(85, 85, 85, 255), tostring(px(2, 0, 0)))
check("original last", px(4, 0, 0) == WHITE)
check("transparent stays", pc.rgbaA(px(2, 0, 3)) == 0)
check("duration", math.abs(s.frames[3].duration - 0.08) < 1e-6)
-- Undo restores the single frame.
app.undo()
check("undo", #s.frames == 1, "got " .. #s.frames)

-- Fade out, repeat each step 2x: 4 states x 2 frames.
local s2 = Sprite(4, 4, ColorMode.RGB)
s2.cels[1].image = Image(img)
local plan2 = M.plan(s2, 1, { fade = "out", style = "uniform", order = "bgr", levels = 4,
  black = true, timing = "copies", copies = 2, duration = 50 })
M.apply(s2, 1, plan2, 4)
check("copies count", #s2.frames == 8, "got " .. #s2.frames)
local function px2(f) return s2.layers[1]:cel(f).image:getPixel(0, 0) end
check("out starts original", px2(1) == WHITE and px2(2) == WHITE)
check("out ends black", px2(7) == pc.rgba(0, 0, 0, 255) and px2(8) == pc.rgba(0, 0, 0, 255))
check("out middle", px2(3) == pc.rgba(170, 170, 170, 255), tostring(px2(3)))
-- A linked copy of the original must not have been changed with the others.
check("original untouched", px2(1) == WHITE and px2(2) == WHITE)

check("both", join(M.playback(4, "both", true)) == "1,2,3,original,3,2,1", join(M.playback(4, "both", true)))

-- Linked cels: frame 1 and 2 share a cel; fading frame 1 must leave frame 2 as it was.
local s4 = Sprite(4, 4, ColorMode.RGB)
s4.cels[1].image = Image(img)
s4:newFrame(1)
app.range.frames = { s4.frames[1], s4.frames[2] }
app.command.LinkCels()
local linked = s4.layers[1]:cel(2).image:getPixel(0, 0) == WHITE
local plan4 = M.plan(s4, 1, p)
M.apply(s4, 1, plan4, 4)
-- Frames 1-4 are the fade, 5 is the old frame 2.
check("linked: fade starts black", s4.layers[1]:cel(1).image:getPixel(0, 0) == pc.rgba(0, 0, 0, 255))
check("linked: last is original", s4.layers[1]:cel(4).image:getPixel(0, 0) == WHITE)
check("linked: old frame 2 untouched", s4.layers[1]:cel(5).image:getPixel(0, 0) == WHITE)
check("linked: count", #s4.frames == 5, "got " .. #s4.frames)
print("linked setup worked: " .. tostring(linked))

-- Both fades on two frames: out after the last, in before the first, one undo step.
local s5 = Sprite(4, 4, ColorMode.RGB)
s5.cels[1].image = Image(img)
s5:newFrame(1)
local pin = { fade = "in", style = "uniform", order = "bgr", levels = 4, black = true,
              timing = "copies", copies = 1 }
local pout = {}
for k, v in pairs(pin) do pout[k] = v end
pout.fade = "out"
local planOut = M.plan(s5, 2, pout)
local planIn = M.plan(s5, 1, pin)
app.transaction("test", function()
  M.apply(s5, 2, planOut, 4)
  M.apply(s5, 1, planIn, 4)
end)
check("two-frame count", #s5.frames == 8, "got " .. #s5.frames) -- 4 in (3 new+orig) + 4 out
check("in first black", s5.layers[1]:cel(1).image:getPixel(0, 0) == pc.rgba(0, 0, 0, 255))
check("in ends original", s5.layers[1]:cel(4).image:getPixel(0, 0) == WHITE)
check("out starts original", s5.layers[1]:cel(5).image:getPixel(0, 0) == WHITE)
check("out ends black", s5.layers[1]:cel(8).image:getPixel(0, 0) == pc.rgba(0, 0, 0, 255))
app.undo()
check("one undo", #s5.frames == 2, "got " .. #s5.frames)

-- Existing frames: 6 frames, each with its own white pixel (x = frame - 1), frames 5 and 6 linked.
local s6 = Sprite(8, 2, ColorMode.RGB)
s6.cels[1].image = Image(8, 2, ColorMode.RGB)
s6.cels[1].image:drawPixel(0, 0, WHITE)
for f = 2, 6 do
  s6:newEmptyFrame(f)
  local im = Image(8, 2, ColorMode.RGB)
  im:drawPixel(f - 1, 0, WHITE)
  s6:newCel(s6.layers[1], f, im, Point(0, 0))
end
local function v6(f, x) return s6.layers[1]:cel(f).image:getPixel(x, 0) end
local function base(fade, copies)
  return { fade = fade, style = "uniform", order = "bgr", levels = 4, black = true,
           timing = "copies", copies = copies or 1 }
end
local ex = M.planExisting(s6, 1, 6, base("in"))
check("existing: changed", ex and ex.changed == 3, tostring(ex and ex.changed))
M.applyExisting(s6, ex, 4)
check("existing: frames kept", #s6.frames == 6)
check("existing: first black, own art", v6(1, 0) == pc.rgba(0, 0, 0, 255))
check("existing: second dim", v6(2, 1) == pc.rgba(85, 85, 85, 255), tostring(v6(2, 1)))
check("existing: fourth untouched", v6(4, 3) == WHITE)
check("existing: sixth untouched", v6(6, 5) == WHITE)
app.undo()
check("existing: undo", v6(1, 0) == WHITE)

-- Out on the last frames, and both ends of 6 frames (3 + 3, 3 steps each).
local exo = M.planExisting(s6, 1, 6, base("out"))
M.applyExisting(s6, exo, 4)
check("out: last black", v6(6, 5) == pc.rgba(0, 0, 0, 255))
check("out: before last dim", v6(5, 4) == pc.rgba(85, 85, 85, 255), tostring(v6(5, 4)))
check("out: 4th is 170", v6(4, 3) == pc.rgba(170, 170, 170, 255), tostring(v6(4, 3)))
check("out: 3rd untouched", v6(3, 2) == WHITE)
app.undo()
local exb = M.planExisting(s6, 1, 6, base("both"))
check("both: changed", exb.changed == 6, tostring(exb.changed))
M.applyExisting(s6, exb, 4)
check("both: first black", v6(1, 0) == pc.rgba(0, 0, 0, 255))
check("both: last black", v6(6, 5) == pc.rgba(0, 0, 0, 255))
app.undo()
-- Fewer frames than steps: 2 frames, 3 steps, fade in keeps first and last of them.
local exs = M.planExisting(s6, 1, 2, base("in"))
check("sampled: 2 frames", exs.changed == 2 and exs.assign[1] == 1 and exs.assign[2] == 3,
      tostring(exs.assign[1]) .. "," .. tostring(exs.assign[2]))
-- Two frames per step.
local ex2 = M.planExisting(s6, 1, 6, base("in", 2))
check("copies per step", ex2.changed == 6 and ex2.assign[1] == 1 and ex2.assign[2] == 1 and ex2.assign[3] == 2)

-- Indexed sprites are refused.
local s3 = Sprite(2, 2, ColorMode.INDEXED)
local plan3, err = M.plan(s3, 1, p)
check("indexed refused", plan3 == nil and err ~= nil)

if failures == 0 then print("All fade tests passed") else print(failures .. " failures"); os.exit(1) end
