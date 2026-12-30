#!/usr/bin/env python3
"""The Flintlock's inventory icon, in the colours of the long rifle's.

    python3 tools/paint_flintlock_icon.py            paints cell 97 (leaves without holes, which nothing here uses) of godot/assets/textures/atlas.png
    python3 tools/paint_flintlock_icon.py out.png    only a picture of it, eight times the size
Then run tools/build_atlas_hd.py and import the project.
"""
import sys
from PIL import Image
from paint_rifle_icons import ART, ATLAS, BRASS, BRASS_D, BRASS_L, CELL, GUT, STEEL, STEEL_D, STEEL_L, WOOD, WOOD_D, WOOD_L, draw

FLINT = (58, 54, 60)

def pistol(u, v):      # the muzzle at -14.5, the butt at 12; v grows downwards
    if u < -14.5: return None
    if 0.4 < u < 4.2 and -7.4 <= v < -2.2:                                                 # the cock, its jaws forward with the flint
        if v < -5.4: return FLINT if u < 1.5 else STEEL_L if v < -6.4 else STEEL
        return STEEL if 2.0 < u < 3.9 else None
    if -2.8 < u < -1.4 and -6.6 <= v < -2.2: return STEEL_L                                # the steel over the pan
    if u < 3.0 and -2.4 <= v < 0.0: return (STEEL_L if v < -1.5 else STEEL) if u > -13.4 else (STEEL_L if v < -1.2 else STEEL_D)
    if u < -12.0: return BRASS if 0.0 <= v < 2.4 and u > -13.2 else None
    if u < -3.4 and 0.0 <= v < 2.4: return WOOD_L if v < 1.0 else WOOD
    if u < -4.0 and 2.4 <= v < 3.4: return BRASS_L if -11.0 < u < -9.4 or -7.0 < u < -5.4 else WOOD_D      # the rod in its pipes
    if -3.4 <= u < 4.6 and 0.0 <= v < 3.8:                                                 # the lock's plate in the wood
        return STEEL_L if -2.6 < u < 3.0 and 0.4 <= v < 2.0 else WOOD if v < 2.8 else WOOD_D
    if 3.8 <= v < 7.4 and -2.6 < u < 3.0: return BRASS if (v >= 6.4 or u < -1.6) else STEEL if 0.2 < u < 1.2 and v < 5.6 else None
    if v >= -1.6:                                                                          # the grip, one curve, and the butt
        if v > 12.6: return None
        a = u - 3.0 - 4.6 * min(1.0, max(0.0, v + 1.6) / 10.0) ** 0.75
        if v > 10.0: return (BRASS_L if a < 2.0 else BRASS if a < 4.0 else BRASS_D) if -1.4 <= a < 5.8 else None
        if -0.4 <= a < 4.6: return WOOD_L if a < 0.9 else WOOD if a < 3.0 else WOOD_D
    return None

ICON = (97, draw(pistol, (16.4, 13.4), 0))

if __name__ == "__main__":
    cell, im = ICON
    if len(sys.argv) > 1: im.resize((ART * 8,) * 2, Image.NEAREST).save(sys.argv[1]); sys.exit()
    atlas = Image.open(ATLAS).convert("RGBA")
    at = (cell % 16 * CELL, cell // 16 * CELL)
    atlas.paste(Image.new("RGBA", (CELL, CELL)), at); atlas.paste(im, (at[0] + GUT, at[1] + GUT))
    atlas.save(ATLAS, optimize=True)
