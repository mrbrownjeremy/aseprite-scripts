# 8-Bit Fade

Fades the selected frame in from black, or out to black, the way 8-bit consoles did. The
Sega Master System could only show 4 levels each of red, green and blue, so games
stepped the channels at different moments to make the fade look smoother. This script
copies the selected frame once per step and sets each copy's colors for that step.

**File → Scripts → 8-Bit Fade** (needs an RGB sprite).

## Options

| Option | What it does |
| --- | --- |
| Fade | **In** goes from black to the frame, which stays as the last frame. **Out** goes from the frame, which stays first, to black. |
| Style | **Uniform** (Castle of Illusion): all three channels step together, 3 steps. **Sequential** (Ninja Gaiden): one channel finishes, then the next. **Cyclic** (Master of Darkness): one level of each channel in turn, less blue tint than sequential. **Priority** (Phantasy Star): every color starts with the first channel it contains, so colors without blue still start moving right away. |
| Order | Which channel moves first when fading in (Blue, Green, Red by default; fading out runs the other way). Sequential, cyclic and priority use it. Try Red first for a red sunset. |
| Levels | 4 (Master System), 8 or 16 levels per channel. |
| Include the all-black frame | The start of a fade in, or the end of a fade out. |
| More time by | **Change the frame duration** sets every new frame to the duration you give. **Repeat each step** makes 2, 3, … frames per step (each at the duration you give). |

The window shows how many frames the fade makes and how long it runs. Steps in which
nothing changes (for example blue steps in an image with no blue) are skipped.

Only visible image layers change. Transparent pixels stay transparent. Intermediate
steps use the colors rounded to the chosen levels; the original frame keeps its exact
colors. The whole fade is one undo step.

## Command line

```sh
aseprite -b art.aseprite --script-param style=cyclic --script-param fade=in \
  --script "8-Bit Fade.lua" --save-as faded.aseprite
```

Params: `fade` (in|out), `style`, `order` (bgr, brg, gbr, grb, rbg or rgb), `levels`
(4|8|16), `black` (true|false), `timing` (duration|copies), `duration` (ms per frame),
`copies` (frames per step).

## Tests

`scripts/eight-bit-fade/tests/run.sh`. The dialog itself can't be tested headless.
