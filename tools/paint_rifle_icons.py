#!/usr/bin/env python3
"""The inventory icons of the Long Rifle and its Brass Scope (John's colours and shapes, drawn for an icon's 32 px).

    python3 tools/paint_rifle_icons.py            paints cells 142 and 143 of godot/assets/textures/atlas.png
    python3 tools/paint_rifle_icons.py out.png    only a picture of both, eight times the size
Then run tools/build_atlas_hd.py and import the project.
"""
import math, os, sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ATLAS = os.path.join(HERE, "..", "godot", "assets", "textures", "atlas.png")
CELL, GUT, ART = 64, 16, 32
WOOD, WOOD_L, WOOD_D = (122, 82, 48), (156, 108, 64), (88, 56, 28)
STEEL, STEEL_L, STEEL_D = (70, 76, 84), (128, 137, 148), (42, 45, 51)
BRASS, BRASS_L, BRASS_D = (184, 146, 70), (232, 200, 124), (122, 92, 42)
GLASS, LINE = (143, 247, 239), (26, 25, 30)


def draw(shape, middle, degrees):
    """shape(along, across) -> a colour or None, along the thing from its middle, turned by so many degrees"""
    im = Image.new("RGBA", (ART, ART)); px = im.load()
    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    for y in range(ART):
        for x in range(ART):
            dx, dy = x + 0.5 - middle[0], y + 0.5 - middle[1]
            col = shape(dx * c + dy * s, dy * c - dx * s)
            if col: px[x, y] = col + (255,)
    done = im.copy().load()
    for y in range(ART):
        for x in range(ART):
            if done[x, y][3]: continue
            if any(0 <= x + i < ART and 0 <= y + j < ART and done[x + i, y + j][3] for i, j in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                px[x, y] = LINE + (255,)
    return im


def rifle(u, v):      # the muzzle at -18, the butt plate at 18; v grows downwards
    if u < -18 or u > 17.6: return None
    if 1.6 < u < 5.2 and 2.6 <= v < 3.7: return BRASS                                       # the trigger guard
    if 3.4 < u < 5.2 and -3.2 <= v < -1.7: return BRASS_L                                   # the bolt's knob
    if u > 16.2: return (BRASS_L if v < 0 else BRASS) if -1.4 <= v < 5.6 else None          # the butt plate
    if u > 5.0:                                                                             # wrist and butt
        k = max(0.0, u - 8.2)
        top, low = min(-0.9 + (u - 5.0) * 0.25, 0.2) - min(k, 3.0) * 0.42, 2.1 + k * 0.42
        return None if v < top or v >= low else WOOD_L if v < top + 1.1 else WOOD_D if v > low - 1.0 else WOOD
    if u > -1.4 and -1.9 <= v < 2.3: return STEEL_L if v < -0.8 else STEEL if v < 1.2 else STEEL_D       # the receiver
    if u > -13.2 and -0.1 <= v < 2.2:                                                       # the forestock, two bands
        return (BRASS_L if v < 0.9 else BRASS) if -5.6 < u < -4.3 or -10.6 < u < -9.3 else WOOD_L if v < 0.9 else WOOD_D
    if -1.5 <= v < 0.0 or (u < -13 and v < 0.6 and v >= -1.5): return STEEL_L if v < -0.6 else STEEL     # the barrel
    return BRASS_L if -17.4 < u < -16.2 and -2.5 <= v < -1.5 else None                             # its bead


def scope(u, v):      # the wide end at -13, the eyepiece at 13
    a = abs(v)
    if u < -13 or u > 13: return None
    r = 4.3 if u < -7.0 else 3.5 if u > 8.6 else 2.7
    if a >= r:                                                                              # two mounts, and the knob
        return STEEL_D if r <= v < 5.3 and (-4.6 < u < -1.8 or 3.6 < u < 6.4) else BRASS_D if -4.3 < v < 0 and -0.6 < u < 2.0 else None
    if u < -11.6: return GLASS
    if u > 11.8 or -7.0 <= u < -5.9 or 7.4 < u <= 8.6: return BRASS_D
    return BRASS_L if v < -r * 0.3 else BRASS if v < r * 0.45 else BRASS_D


ICONS = [(142, draw(rifle, (15.6, 14.4), 36)), (143, draw(scope, (16, 15.4), 36))]

if __name__ == "__main__":
    if len(sys.argv) > 1:
        sheet = Image.new("RGBA", (ART * 16 + 16, ART * 8), (60, 60, 70, 255))
        for i, (_, im) in enumerate(ICONS): sheet.alpha_composite(im.resize((ART * 8,) * 2, Image.NEAREST), (i * (ART * 8 + 16), 0))
        sheet.save(sys.argv[1]); sys.exit()
    atlas = Image.open(ATLAS).convert("RGBA")
    for cell, im in ICONS:
        at = (cell % 16 * CELL, cell // 16 * CELL)
        atlas.paste(Image.new("RGBA", (CELL, CELL)), at); atlas.paste(im, (at[0] + GUT, at[1] + GUT))
    atlas.save(ATLAS, optimize=True)
