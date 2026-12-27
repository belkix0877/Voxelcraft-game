#!/usr/bin/env python3
"""The long rifle's inventory icon: a 64x64 cell in the look of the Sidearm, Repeater and Scattergun icons (atlas cells
232 to 234): side view, muzzle to the left, one-pixel dark outline, light from above.
  python3 tools/paint_long_rifle_icon.py out.png            writes the icon alone (and a 4x preview beside it)
  python3 tools/paint_long_rifle_icon.py --cell N           paints it into atlas cell N of godot/assets/textures/atlas.png,
                                                            only if that cell is empty
"""
import sys, os
from PIL import Image

WOOD, WOOD_L, WOOD_D = (122, 82, 48), (150, 104, 62), (85, 53, 25)
STEEL, STEEL_L, STEEL_D = (52, 56, 62), (110, 118, 128), (34, 36, 40)
BRASS, BRASS_L, BRASS_D = (172, 138, 70), (204, 174, 108), (118, 90, 42)
LINE = (28, 28, 34)

def icon():
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0)); px = im.load()
    def put(x, y, c):
        if 0 <= x < 64 and 0 <= y < 64: px[x, y] = c + (255,)
    def row(x0, x1, y, c):
        for x in range(x0, x1 + 1): put(x, y, c)
    # barrel, muzzle at x=2, on rows 29-30
    row(2, 40, 29, STEEL_L); row(2, 40, 30, STEEL)
    put(2, 28, BRASS_L)                                   # front sight bead
    put(3, 29, STEEL_L); put(3, 30, STEEL_D)
    # forestock under the barrel, rows 31-33, ending short of the muzzle, with two brass bands
    for y, c in ((31, WOOD_L), (32, WOOD), (33, WOOD_D)): row(11, 40, y, c)
    for bx in (19, 28):
        for y in range(29, 34): put(bx, y, BRASS if y > 29 else BRASS_L)
    put(11, 31, WOOD_D); put(11, 32, WOOD_D)
    # receiver, rows 28-32
    for y, c in ((28, STEEL_L), (29, STEEL_L), (30, STEEL), (31, STEEL), (32, STEEL_D)): row(41, 47, y, c)
    put(45, 33, BRASS_L); put(45, 34, BRASS)              # bolt knob, turned down
    # trigger guard and trigger
    row(42, 47, 35, BRASS); put(42, 34, BRASS); put(45, 33, BRASS_L); put(44, 34, STEEL_L)
    # wrist, sloping down to the butt
    for i, x in enumerate(range(48, 53)):
        top = 30 + i // 2
        for y in range(top, top + 3): put(x, y, WOOD_L if y == top else WOOD)
    # butt, rows 30-37 at the plate, tapering toward the wrist; comb on top; brass plate at the end
    for x in range(53, 62):
        top = 30 if x > 54 else 31
        bot = 35 + (x - 53) * 2 // 4
        for y in range(top, bot + 1): put(x, y, WOOD_L if y == top else WOOD_D if y == bot else WOOD)
    row(55, 60, 29, WOOD_D)
    for y in range(29, 38): put(62, y, BRASS if y not in (29, 37) else BRASS_D)
    # brass scope on two dark mounts, rows 24-26
    put(39, 27, STEEL_D); put(45, 27, STEEL_D)
    row(37, 47, 25, BRASS); row(37, 47, 24, BRASS_L); row(37, 47, 26, BRASS_D)
    for y in (23, 24, 25, 26, 27): put(35, y, BRASS if y in (24, 25, 26) else BRASS_D); put(36, y, BRASS_L if y < 25 else BRASS)
    put(34, 24, STEEL_D); put(34, 25, STEEL_D); put(34, 26, STEEL_D)
    put(48, 24, BRASS_D); put(48, 25, BRASS); put(48, 26, BRASS_D)
    # outline: any empty pixel next to a filled one
    a = im.copy(); ap = a.load()
    for y in range(64):
        for x in range(64):
            if ap[x, y][3]: continue
            if any(0 <= x + dx < 64 and 0 <= y + dy < 64 and ap[x + dx, y + dy][3] and ap[x + dx, y + dy][:3] != LINE
                   for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                px[x, y] = LINE + (255,)
    return im

if __name__ == "__main__":
    art = icon()
    if "--cell" in sys.argv:
        t = int(sys.argv[sys.argv.index("--cell") + 1])
        f = os.path.join(os.path.dirname(__file__), "..", "godot", "assets", "textures", "atlas.png")
        atlas = Image.open(f).convert("RGBA"); cx, cy = (t % 16) * 64, (t // 16) * 64
        if any(atlas.getpixel((x, y))[3] for x in range(cx, cx + 64) for y in range(cy, cy + 64)):
            sys.exit("cell %d is in use" % t)
        atlas.paste(art, (cx, cy)); atlas.save(f); print("painted cell", t)
    else:
        out = sys.argv[1] if len(sys.argv) > 1 else "long_rifle_icon.png"
        art.save(out)
        prev = Image.new("RGBA", (64 * 4 * 4, 64 * 4), (40, 40, 48, 255))
        atlas = Image.open(os.path.join(os.path.dirname(__file__), "..", "godot", "assets", "textures", "atlas.png")).convert("RGBA")
        for i, t in enumerate((232, 233, 234)):
            cx, cy = (t % 16) * 64, (t // 16) * 64
            prev.alpha_composite(atlas.crop((cx, cy, cx + 64, cy + 64)).resize((256, 256), Image.NEAREST), (i * 256, 0))
        prev.alpha_composite(art.resize((256, 256), Image.NEAREST), (768, 0))
        prev.save(out.replace(".png", "_beside_others.png")); print("wrote", out)
