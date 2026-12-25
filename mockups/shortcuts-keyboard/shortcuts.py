#!/usr/bin/env python3
"""Works out which Aseprite shortcuts are in effect: the defaults, then extensions, then the user's file.
Prints JSON. Follows KeyboardShortcuts::importFile and Key::shortcuts in Aseprite 1.3.18.6."""
import glob, json, os, re, sys
import xml.etree.ElementTree as ET

HOME = os.path.expanduser("~/Library/Application Support")
DATA = HOME + "/Steam/steamapps/common/Aseprite/Aseprite.app/Contents/Resources/data"
USER = HOME + "/Aseprite"
SECTIONS = [("commands", "command"), ("tools", "tool"), ("quicktools", "tool"), ("actions", "action"),
            ("wheel", "action"), ("drag", "action")]
MODS = ["Ctrl", "Cmd", "Alt", "Shift", "Space"]


def parse(text):
    """'Cmd+Shift+=' -> (modifiers, key). A shortcut of only modifiers has no key."""
    mods, rest = [], text
    while True:
        m = re.match(r"(Ctrl|Cmd|Alt|Shift|Space)\+(?=.)", rest)
        if not m:
            break
        mods.append(m[1]); rest = rest[m.end():]
    if rest in MODS and rest != "Space":
        mods.append(rest); rest = ""
    names = {"Plus Pad": "+ Pad", "Minus Pad": "- Pad", "`": "~"}
    return (tuple(m for m in MODS if m in mods), names.get(rest, rest))


keys = {}


def load(root, source):
    for section, attr in SECTIONS:
        for k in root.findall(f"{section}/key"):
            params = tuple(sorted((p.get("name"), p.get("value")) for p in k.findall("param")))
            context = k.get("context", "Any")
            entry = keys.setdefault((section, k.get(attr), params, context), {"adds": [], "dels": []})
            text = k.get("mac") or k.get("shortcut")
            if text is None:
                continue
            shortcut = parse(text)

            def erase(e, lists):
                for name in lists:
                    e[name] = [x for x in e[name] if x != (source, shortcut)]

            if k.get("removed") == "true":
                erase(entry, ("adds", "dels"))
                entry["dels"].append((source, shortcut))
            else:
                entry["adds"].append((source, shortcut))
                if source:
                    erase(entry, ("dels",))
                    # A new shortcut takes its key from the others in the same context. Tools can share one.
                    for (s, name, p, c), other in keys.items():
                        if other is entry or c != context or (s == section == "tools"):
                            continue
                        if {s, section} & {"actions", "wheel", "drag"}:
                            continue
                        if shortcut in effective(other):
                            erase(other, ("adds", "dels"))
                            other["dels"].append((source, shortcut))


def effective(e):
    out = [s for src, s in e["adds"] if src == 0]
    for level in (1, 2):
        gone = [s for src, s in e["dels"] if src == level]
        out = [s for s in out if s not in gone]
        out += [s for src, s in e["adds"] if src == level]
    return list(dict.fromkeys(out))


load(ET.parse(DATA + "/gui.xml").getroot().find("keyboard"), 0)
for f in sorted(glob.glob(USER + "/extensions/*/*.aseprite-keys")):
    load(ET.parse(f).getroot(), 1)
load(ET.parse(USER + "/user.aseprite-keys").getroot(), 2)


# Names: Aseprite's own, from en.ini, shortened where a key has little room.
strings, group = {}, ""
for line in open(DATA + "/strings/en.ini", encoding="utf-8"):
    if m := re.match(r"\[(\w+)\]", line):
        group = m[1]
    elif m := re.match(r"(\w+) = (.*)", line):
        strings[f"{group}.{m[1]}"] = m[2].replace("&", "")

SHORT = {"GotoPreviousFrameWithSameTag": "Prev Tag Frame", "GotoNextFrameWithSameTag": "Next Tag Frame",
         "GotoPreviousLayer": "Prev Layer", "GotoNextLayer": "Next Layer", "GotoPreviousFrame": "Prev Frame",
         "GotoNextFrame": "Next Frame", "GotoFirstFrameInTag": "First in Tag", "GotoLastFrameInTag": "Last in Tag",
         "GotoFirstFrame": "First Frame", "GotoLastFrame": "Last Frame", "GotoNextTab": "Next Tab",
         "GotoPreviousTab": "Prev Tab", "ContiguousFill": "Contig. Fill", "MaskContent": "Mask Content",
         "ToggleTimelineThumbnails": "Thumbs", "ShowOnionSkin": "Onion Skin", "TogglePreview": "Preview",
         "FullscreenPreview": "Full Preview", "ConvolutionMatrix": "Convol. Matrix", "PaletteEditor": "Edit Palette",
         "Cancel": "Cancel", "PlayAnimation": "Play", "Timeline": "Timeline", "Screenshot": "Screen-shot",
         "FrameProperties": "Frame Props", "LayerProperties": "Layer Props", "InvertMask": "Invert Sel.",
         "NewSpriteFromSelection": "New from Sel.", "HueSaturation": "Hue/Sat.", "ScrollCenter": "Center Canvas",
         "ToggleWorkspaceLayout": "Layout", "ToggleOtherLayersOpacity": "Other Layers", "PlayPreviewAnimation": "Play Preview",
         "AdvancedMode": "Advanced", "RunCommand": "Run Command", "Options": "Prefs", "rectangular_marquee": "Rect Marquee",
         "elliptical_marquee": "Ellip. Marquee", "filled_rectangle": "Rectangles", "filled_ellipse": "Ellipses",
         "hand": "Hand (held)", "magic_wand": "Wand (held)"}
FULL = {"ShowSelectionEdges": "Show Selection Edges", "ToggleTilesMode": "Toggle Tiles Mode", "CenterX": "Center X",
        "CenterY": "Center Y", "SelectContent": "Select Content", "ToggleWorkspaceLayout": "Toggle Workspace Layout",
        "PaletteEditor": "Palette Editor", "Scroll": "Scroll", "Timeline": "Switch Timeline", "Center": "Center",
        "CenterXWeighted": "Center X (weighted)", "CenterYWeighted": "Center Y (weighted)"}


def names(section, name, p):
    """(full name, name for a key)"""
    if section in ("tools", "quicktools"):
        full = strings.get("tools." + name, strings.get(f"tools.{name}_tool", name))
        short = SHORT.get(name, full.replace(" Tool", ""))
        return full + (" (quick)" if section == "quicktools" else ""), short
    if section in ("wheel", "drag", "actions"):
        snake = re.sub(r"(?<=[a-z])(?=[A-Z])", "_", name).lower()
        for k in (snake, "change_" + snake, {"HScroll": "scroll_horizontally"}.get(name, "")):
            if "keyboard_shortcuts." + k in strings:
                full = strings["keyboard_shortcuts." + k]
                return full, full
        return name, name
    if name == "RunScript":
        full = os.path.basename(p["filename"]).removesuffix(".lua")
        return "Run Script: " + full, full
    if name == "ChangeBrush":
        c = p["change"]
        if c == "custom":
            return f"Custom Brush #{p['slot']}", f"Brush #{p['slot']}"
        t = {"decrement-size": "Smaller Brush", "increment-size": "Larger Brush", "decrement-angle": "Angle -",
             "increment-angle": "Angle +", "flip-x": "Flip Brush H", "flip-y": "Flip Brush V", "flip-d": "Flip Brush D",
             "rotate-90cw": "Rotate Brush"}[c]
        return "Change Brush: " + t, t
    if name == "ChangeColor":
        return ("Next Color", "Next Color") if "inc" in p["change"] else ("Previous Color", "Prev Color")
    if name == "Zoom":
        t = "Zoom " + (p.get("action") or p["percentage"] + "%"); return t, t
    if name == "LayerOpacity":
        t = f"{round(int(p['opacity']) / 2.55)}%"; return "Set Layer Opacity to " + t, "Opacity " + t
    if name == "SetInkType":
        t = p["type"].replace("-", " ").title(); return "Set Ink Type: " + t, t + " Ink"
    if name == "ModifySelection":
        t = p["modifier"].title() + " Selection"; return t, t
    if name == "MoveMask":
        return f"Move Selection Content {p['direction']} (wrap)", "Shift " + p["direction"]
    if name == "ShowMenu":
        t = p["menu"].replace("_menu", "").title() + " Menu"; return "Show Menu: " + t, t
    if name == "NewFrame":
        t = {"empty": "New Empty Frame", "celcopies": "Duplicate Cels", "cellinked": "Duplicate Linked Cels"}.get(p.get("content"), "New Frame")
        return t, {"New Empty Frame": "Empty Frame", "Duplicate Cels": "Dup. Cels", "Duplicate Linked Cels": "Linked Cels"}.get(t, t)
    if name == "NewLayer":
        t = "New " + ("Group" if "group" in p else "Tilemap" if "tilemap" in p else "Layer")
        if "reference" in p: t = "New Reference Layer"
        for k, v in {"viaCopy": " via Copy", "viaCut": " via Cut", "fromClipboard": " from Clipboard", "before": " Below"}.items():
            if k in p: t += v
        return t, t
    if name == "AddColor":
        t = "Add " + ("Foreground" if p["source"] == "fg" else "Background") + " Color"; return t, "Add " + p["source"].upper() + " Color"
    if name == "TilesetMode":
        return "Tileset Mode: Manual", "Manual Tiles"
    if name == "Flip":
        return f"Flip Selection {p['orientation']}ly".title(), "Flip " + p["orientation"].title()
    full = FULL.get(name) or strings.get("commands." + name, name)
    return full, SHORT.get(name, full)


result = []
for (s, n, p, c), e in keys.items():
    full, short = names(s, n, dict(p))
    for m, k in effective(e):
        result.append({"section": s, "id": n, "name": full, "short": short, "context": c, "mods": list(m), "key": k})
json.dump(result, sys.stdout, indent=1)
