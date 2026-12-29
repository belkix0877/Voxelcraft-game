#!/usr/bin/env python3
"""The Revolver's inventory icon, in the colours of the long rifle's.

    python3 tools/paint_revolver_icon.py            paints cell 138 (the web version's white square, which nothing here uses) of godot/assets/textures/atlas.png
    python3 tools/paint_revolver_icon.py out.png    only a picture of it, eight times the size
Then run tools/build_atlas_hd.py and import the project.
"""
import sys
from PIL import Image
from paint_rifle_icons import ART, ATLAS, BRASS, BRASS_D, BRASS_L, CELL, GUT, STEEL, STEEL_D, STEEL_L, WOOD, WOOD_D, WOOD_L, draw

DARK = (30, 32, 37)

def revolver(u, v):      # the muzzle at -14.5, the hammer at 6; v grows downwards
    if u < -14.5: return None
    if u < -13.4: return STEEL_D if -4.2 <= v < 0.2 else None                             # the muzzle's ring
    if -12.8 < u < -10.6 and -5.4 <= v < -3.8: return BRASS_L                              # the bead
    if u < -3.6:                                                                          # barrel, and the rod's housing under it
        if -3.8 <= v < -0.2: return STEEL_L if v < -2.6 else STEEL if v < -1.0 else STEEL_D
        return STEEL_D if u > -9.2 and -0.2 <= v < 1.6 else None
    if u < 2.4 and -2.6 <= v < 2.8 and u > -3.0:                                          # the cylinder and its flutes
        if v < -1.7: return STEEL_L
        return DARK if (int((v + 2.6) / 1.35) % 2 == 1 and u < 0.8) else STEEL_L if v < 0.2 else STEEL
    if u < 5.0 and -4.4 <= v < 4.0: return STEEL_L if v < -3.4 else STEEL if v < 2.0 else STEEL_D      # the frame
    if 4.4 < u < 7.6 and -6.0 + (u - 4.4) * 0.35 <= v < -3.2: return STEEL_L if v < -4.6 else STEEL_D  # the hammer
    if 4.0 <= v < 8.0 and -1.6 < u < 3.4: return BRASS if (v >= 6.8 or u < -0.4) else STEEL if 1.0 < u < 2.0 and v < 6.0 else None
    if v >= -1.6:                                                                         # the grip, raked back
        a = u - 3.4 - max(0.0, v - 1.0) * 0.42
        if v > 13.4: return None
        if v > 11.8: return (BRASS_L if a < 2.6 else BRASS_D) if -0.6 <= a < 6.0 else None
        if 0.0 <= a < 5.0 + max(0.0, v - 7) * 0.12: return WOOD_L if a < 1.4 else WOOD if a < 3.6 else WOOD_D
    return None

ICON = (138, draw(revolver, (16.6, 12.6), 0))

if __name__ == "__main__":
    cell, im = ICON
    if len(sys.argv) > 1: im.resize((ART * 8,) * 2, Image.NEAREST).save(sys.argv[1]); sys.exit()
    atlas = Image.open(ATLAS).convert("RGBA")
    at = (cell % 16 * CELL, cell // 16 * CELL)
    atlas.paste(Image.new("RGBA", (CELL, CELL)), at); atlas.paste(im, (at[0] + GUT, at[1] + GUT))
    atlas.save(ATLAS, optimize=True)
