-- Writes a flat 16x16 test tile (grass row over dirt) to app.params.out.
local s = Sprite(16, 16, ColorMode.RGB)
local img = Image(16, 16, ColorMode.RGB)
local grass = app.pixelColor.rgba(90, 170, 60, 255)
local dirt = app.pixelColor.rgba(120, 80, 50, 255)
for y = 6, 15 do
  for x = 0, 15 do img:drawPixel(x, y, (y < 8) and grass or dirt) end
end
s.cels[1].image = img
s:saveAs(app.params.out)
