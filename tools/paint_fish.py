#!/usr/bin/env python3
"""The things of fishing as small voxel models (docs/design/FISHING.md): fish, the hand line, its float, a worm.

A model is a grid of voxels, x across, y up, z from its nose (0, looking to -z) to its tail. A fish bends at its two cuts
(z of the first voxel behind each). Whoever draws a better one changes its function here and runs both:
    python3 -I tools/paint_fish.py [--preview OUT.png]     writes godot/assets/fish.json
    python3 tools/build_atlas_hd.py                        puts the colours in the atlas, then import the project
"""
import json, os, sys

PAL = {
    "olive": (72, 66, 34), "olive_d": (42, 40, 24), "buff": (188, 154, 88), "buff_l": (212, 184, 122), "cream": (236, 222, 186), "spot": (48, 42, 32),
    "red": (196, 74, 46), "fin": (170, 112, 54), "eye": (22, 20, 22), "iris": (224, 186, 92), "gill": (150, 116, 66),
    "steel": (92, 108, 112), "silver": (188, 200, 204), "silver_l": (222, 230, 232), "bar": (134, 150, 154), "belly": (244, 246, 242), "rust": (206, 98, 58),
    "slate": (54, 58, 78), "slate_d": (36, 38, 54), "slate_l": (86, 92, 116), "pale": (138, 144, 160), "glass": (206, 246, 226), "glass_l": (242, 255, 246),
    "roast": (176, 112, 54), "roast_d": (112, 64, 30), "roast_l": (212, 152, 82),
    "wood": (132, 92, 54), "wood_l": (164, 120, 74), "wood_d": (92, 62, 36), "cord": (206, 194, 160), "cord_d": (166, 152, 118),
    "amber": (232, 146, 38), "amber_l": (255, 196, 92), "amber_d": (176, 96, 22), "quill": (240, 236, 222), "tip": (188, 44, 34), "hook": (120, 126, 134),
    "worm": (206, 126, 116), "worm_l": (232, 160, 148), "worm_d": (164, 90, 84), "band": (222, 178, 158),
    "cork": (196, 150, 98), "cork_d": (160, 116, 72), "brass": (206, 164, 82), "brass_d": (148, 110, 48),
    # (added by John for the seven other fish, the boot and the weed; new colours only at the end, so the old letters stay)
    "bronze": (150, 112, 54), "sun": (238, 188, 62), "sun_d": (204, 128, 40), "blue": (64, 124, 186),
    "frost": (196, 222, 234), "frost_l": (234, 246, 252), "frost_d": (134, 162, 188), "storm": (128, 206, 255),
    "leather": (92, 60, 38), "weed": (66, 108, 54),
}
SHINE = ("glass", "glass_l", "storm")                     # these catch what light there is, and stay bright at night
NAMES = list(PAL)
LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
assert len(NAMES) <= len(LETTERS)


class Grid:
    def __init__(self, w, h, l, cuts=()):
        self.w, self.h, self.l, self.cuts, self.v = w, h, l, list(cuts), {}

    def put(self, x, y, z, c):
        if c and 0 <= x < self.w and 0 <= y < self.h and 0 <= z < self.l: self.v[x, y, z] = c

    def out(self):
        return {"size": [self.w, self.h, self.l], "cuts": self.cuts,
                "layers": ["".join(LETTERS[NAMES.index(self.v[x, y, z])] if (x, y, z) in self.v else "." for z in range(self.l) for x in range(self.w)) for y in range(self.h)]}


def body(high, wide, coat, fins, l=26, tail=5, nose=0.32):
    """A fish: high and wide its body at the thickest, coat(z, up, side) its colour (up -1 belly .. 1 back), fins its fins' colour"""
    h, w = high + 6, wide + 4
    g, mid, cx = Grid(w, h, l, (int(l * 0.42), l - tail - 3)), h // 2, (w - 1) / 2
    long = l - tail
    for z in range(long):
        t = (z + 0.5) / long
        thick = (t / nose) ** 0.55 if t < nose else 1.0 - 0.74 * ((t - nose) / (1 - nose)) ** 1.5
        hh, ww = max(0.8, high / 2 * thick), max(0.5, wide / 2 * thick ** 0.8)
        for y in range(h):
            up = (y + 0.5 - mid) / hh
            for x in range(w):
                side = (x - cx) / ww
                if up * up + side * side <= 1.08: g.put(x, y, z, coat(z, up, side))
    c = int(cx)
    for z in range(long - 1, l):                                   # the tail, forked
        k = z - long + 1
        for y in range(mid - 1 - k * high // 10, mid + 1 + k * high // 10):
            if not (z == l - 1 and abs(y + 0.5 - mid) < 1.2): g.put(c, y, z, fins)
    top = mid + (high + 1) // 2
    for i in range(6): g.put(c, top - (1 if i > 3 else 0), int(long * 0.42) + i, fins); g.put(c, top + 1, int(long * 0.42) + i, fins if i in (1, 2, 3) else None)
    for i in range(3): g.put(c, mid - (high + 1) // 2 + (1 if i == 2 else 0), int(long * 0.66) + i, fins)      # beneath, behind
    for side in (-1, 1):                                          # the side fins, set low behind the gills
        for i in range(3): g.put(int(cx + side * (wide / 2 + (1 if i else 0.4)) + 0.5), mid - 2, int(long * 0.32) + i, fins)
    return g, mid, c


def eyes(g, y, z, white, black):
    for side in (0, g.w - 1):
        rng = range(g.w) if side == 0 else range(g.w - 1, -1, -1)
        for x in rng:
            if (x, y, z) in g.v:
                g.put(x, y, z, black)
                for a, b in ((0, 1), (0, -1), (1, 0)):
                    if (x, y + b, z + a) in g.v and white: g.put(x, y + b, z + a, white)
                break


def trout():
    spots = {(6, 1), (8, 0), (9, 2), (11, 1), (13, 2), (14, 0), (16, 1), (18, 2), (19, 0)}
    reds = {(10, 0), (13, 0), (17, 0)}
    def coat(z, up, side):
        if up > 0.55: return "olive_d" if z % 3 == 0 else "olive"
        row = int((up + 0.4) * 2.6)
        if up < -0.55: return "cream"
        if z == 5: return "gill"
        if (z, row) in reds: return "red"
        return "spot" if (z, row) in spots else "olive" if up > 0.25 else "buff" if up > -0.15 else "buff_l"
    g, mid, c = body(6, 4, coat, "fin"); eyes(g, mid + 1, 2, "iris", "eye"); return g


def perch():
    def coat(z, up, side):
        if up > 0.6: return "steel"
        if up < -0.6: return "belly"
        if z == 5: return "steel"
        return "bar" if z % 4 == 1 and up > -0.2 and z > 6 else "silver" if up > 0.0 else "silver_l"
    g, mid, c = body(8, 3, coat, "rust", nose=0.36); eyes(g, mid + 1, 2, None, "eye"); return g


def glasseye():
    def coat(z, up, side):
        if up > 0.3: return "slate_d"
        if up < -0.6: return "pale"
        return "slate_l" if (z * 5 + int(up * 7)) % 7 == 0 else "slate"
    g, mid, c = body(6, 4, coat, "slate_l", nose=0.24)
    for z in (2, 3): eyes(g, mid + 1, z, None, "glass_l"); eyes(g, mid, z, None, "glass")
    return g


def cooked():
    g, mid, c = body(6, 4, lambda z, up, side: "roast_d" if z % 5 == 2 and up > -0.3 else "roast_l" if up < -0.4 else "roast", "roast_d"); eyes(g, mid + 1, 2, None, "eye"); return g


def line():
    """a wooden frame, two horns at each end, the line wound round its waist, the float hanging by it"""
    g = Grid(3, 20, 14)
    for y in range(1, 19):
        for z in (3, 9): g.put(1, y, z, "wood_l" if z == 3 else "wood"); g.put(1, y, z + 1, "wood_d")
    for z in range(3, 11):
        for y in (4, 14): g.put(1, y, z, "wood_l"); g.put(1, y - 1, z, "wood_d")
    for y in range(5, 13):
        for z in range(2, 12):
            for x in (0, 2): g.put(x, y, z, "cord" if y % 2 else "cord_d")
        for z in (2, 11): g.put(1, y, z, "cord_d")
    for y, c in ((9, "cord"), (8, "cord"), (7, "tip"), (6, "amber_l"), (5, "amber"), (4, "amber"), (3, "amber_d"), (2, "hook")): g.put(1, y, 12, c)
    for y in (4, 5): g.put(1, y, 13, "amber"); g.put(0, y, 12, "amber_l"); g.put(2, y, 12, "amber_l")
    return g


def bob():
    """the float: an amber bead on a quill, its tip red"""
    g = Grid(5, 13, 5)
    for y in range(13): g.put(2, y, 2, "tip" if y > 9 else "quill" if y > 6 else "wood_d")
    for y, r in ((2, 1.0), (3, 1.6), (4, 2.3), (5, 2.3), (6, 1.6), (7, 1.0)):
        for x in range(5):
            for z in range(5):
                if (x - 2) ** 2 + (z - 2) ** 2 <= r * r: g.put(x, y, z, "amber_l" if y > 5 else "amber" if y > 3 else "amber_d")
    return g


def worm():
    path = [(2, 1), (3, 1), (4, 2), (5, 3), (6, 4), (7, 4), (8, 3), (9, 2), (10, 2), (11, 3), (12, 4), (13, 5)]
    g = Grid(2, 8, 16)
    for i, (z, y) in enumerate(path):
        c = "band" if i in (4, 5) else "worm" if i % 2 else "worm_l"
        for x in (0, 1): g.put(x, y, z, "worm_d"); g.put(x, y + 1, z, c)
    return g


def rod():
    """tip first: a tapering stem with amber rings for the line, a brass reel under it, a cork grip with an amber knob"""
    g = Grid(5, 8, 60, (12, 23, 34, 45))
    for z in range(56):
        g.put(2, 5, z, "wood_l" if z % 11 else "amber_l")
        if z > 24: g.put(2, 4, z, "wood_d")
    for z in (0, 11, 22, 33): g.put(2, 4, z, "amber"); g.put(2, 3, z, "amber_d") if z else None
    for z in range(48, 59):                                       # the grip
        for x in (1, 2, 3):
            for y in (4, 5, 6):
                if x == 2 or y == 5: g.put(x, y, z, "cork" if (z + y) % 3 else "cork_d")
    for x, y in ((2, 5), (1, 5), (3, 5), (2, 4), (2, 6)): g.put(x, y, 59, "amber_l" if y > 4 else "amber")
    for y in range(4):                                            # the reel: brass cheeks, the line between
        for z in range(43, 48):
            if (y in (0, 3)) and z in (43, 47): continue
            for x in (1, 3): g.put(x, y, z, "brass" if y > 1 else "brass_d")
            g.put(2, y, z, "cord" if y % 2 else "cord_d")
    g.put(4, 1, 45, "brass_d"); g.put(4, 1, 44, "amber")          # its handle
    return g


# ── the seven other fish of FISHING.md, the old boot and the tangled weed (John) ──

def carp():
    """Mud Carp: deep, bronze, big scales in rows, a barbel at each corner of the mouth"""
    def coat(z, up, side):
        if up > 0.6: return "olive_d"
        if up < -0.55: return "buff_l"
        if z == 5: return "gill"
        scale = (z + int((up + 1) * 3)) % 3 == 0 and z > 6
        return "olive_d" if scale and up > -0.1 else "bronze" if up > 0.0 else "buff"
    g, mid, c = body(8, 5, coat, "bronze", nose=0.38)
    eyes(g, mid + 1, 3, "iris", "eye")
    for x in (c - 2, c + 2):
        for z, y in ((0, mid - 1), (1, mid - 2), (1, mid - 3)): g.put(x, y, z, "olive_d")
    return g


def reedpike():
    """Reedpike: long and lean, a long flat snout, pale bars on green; it waits still at a reed edge"""
    def coat(z, up, side):
        if up > 0.55: return "olive_d"
        if up < -0.5: return "cream"
        if z == 7: return "gill"
        bar = z > 8 and (z * 2 + int((up + 1) * 2.5)) % 5 == 0
        return "buff_l" if bar else "olive" if up > -0.1 else "buff"
    g, mid, c = body(4, 3, coat, "olive", nose=0.18)
    for z in range(0, 3): g.put(c, mid, z, "olive_d"); g.put(c, mid - 1, z, "cream")     # the duck-bill jaw
    eyes(g, mid + 1, 4, "iris", "eye")
    return g


def sunfin():
    """Sunfin: a round, deep little fish of the warm south, golden with a blue cheek and orange fins"""
    def coat(z, up, side):
        if up > 0.55: return "sun_d"
        if up < -0.55: return "cream"
        if 3 <= z <= 5 and -0.2 < up < 0.35: return "blue"
        return "sun" if (z + int(up * 4)) % 4 else "sun_d"
    g, mid, c = body(10, 3, coat, "rust", nose=0.42)
    eyes(g, mid + 2, 2, None, "eye")
    return g


def frostling():
    """Frostling: slender and pale as the ice it lives under, with a glitter of frost along its flanks"""
    def coat(z, up, side):
        if up > 0.5: return "frost_d"
        if up < -0.5: return "frost_l"
        return "frost_l" if (z * 7 + int((up + 1) * 5)) % 9 == 0 else "frost"
    g, mid, c = body(5, 3, coat, "frost_d", nose=0.28)
    eyes(g, mid + 1, 2, None, "eye")
    return g


def stormback():
    """Stormback: dark as a thundercloud, with a streak of light along its back that shows in the storm it rises in"""
    def coat(z, up, side):
        if 0.35 < up <= 0.65 and 4 < z < 20 and (z // 2) % 2 == 0: return "storm"
        if up > 0.3: return "slate_d"
        if up < -0.55: return "pale"
        return "slate"
    g, mid, c = body(6, 4, coat, "slate_d", nose=0.3)
    eyes(g, mid + 1, 2, "pale", "eye")
    return g


def pebble():
    """Pebble Fish: small and round-nosed, speckled like the shallow sand it lies on"""
    def coat(z, up, side):
        if up < -0.55: return "belly"
        k = (z * 13 + int((up + 1) * 7) * 5 + int((side + 1) * 3)) % 7
        return "spot" if k == 0 else "steel" if k in (1, 2) else "pale"
    g, mid, c = body(5, 4, coat, "steel", nose=0.45)
    eyes(g, mid + 1, 2, None, "eye")
    return g


def boot():
    """an old boot, the honest miss: worn leather, a dark sole, a lace hole or two"""
    g = Grid(5, 10, 13)
    for z in range(13):
        for x in range(5):
            g.put(x, 0, z, "wood_d")                                           # the sole
            top = 3 if z < 8 else 9
            for y in range(1, top + 1):
                if x in (0, 4) or z in (0, 12) or y == top or z >= 8 and (x in (1, 3) or z in (8, 12)):
                    g.put(x, y, z, "leather" if (x + y + z) % 5 else "roast_d")
    for y in (5, 7): g.put(2, y, 8, "cord_d")                                  # the laces
    g.put(2, 3, 0, "roast_d")
    return g


def creel():
    """a wicker basket for the catch: bulging, a flat lid with a hole in it, a leather strap and a brass pin"""
    g = Grid(9, 13, 15)
    for y in range(9):
        out = 0 if 2 <= y <= 5 else 1                                          # (it bulges)
        for x in range(out, 9 - out):
            for z in range(out, 15 - out):
                if y and out + 1 < x < 7 - out and out < z < 14 - out and x not in (out, 8 - out): continue
                weave = (x + z) // 2 + y
                g.put(x, y, z, "cork_d" if weave % 2 else "cork")
    for x in range(9):
        for z in range(15): g.put(x, 9, z, "wood_l" if (z + x) % 3 else "cork")                      # the lid
    for x in (3, 4, 5):
        for z in (6, 7, 8): g.put(x, 9, z, "spot")                             # and its hole
    for z in range(15): g.put(0, 9, z, "wood"); g.put(8, 9, z, "wood")
    for y in range(3, 10):
        for x in (0, 8): g.put(x, y, 3, "leather"); g.put(x, y, 11, "leather")
    for x in range(9): g.put(x, 10, 3, "leather"); g.put(x, 10, 11, "leather")
    for x in (0, 8): g.put(x, 6, 3, "brass"); g.put(x, 6, 11, "brass")
    for z in range(4, 11): g.put(4, 11 + (1 if 5 < z < 9 else 0), z, "leather")                      # a handle
    g.put(4, 10, 4, "leather"); g.put(4, 10, 10, "leather")
    return g


def weed():
    """a tangle of weed off the bed, hanging from the hook"""
    g = Grid(5, 12, 7)
    strands = [(1, 1, 0.9), (2, 3, -0.7), (3, 2, 0.6), (2, 5, -0.5)]
    for x0, z0, bend in strands:
        for y in range(12):
            z = int(z0 + bend * (y % 5 - 2) * 0.8) % 7
            x = min(4, max(0, x0 + (1 if y % 4 == 0 else 0)))
            g.put(x, y, z, "weed" if y % 3 else "olive_d")
    return g


MODELS = {"rod": rod, "trout": trout, "perch": perch, "glasseye": glasseye, "cooked": cooked, "line": line, "float": bob, "worm": worm,
          "carp": carp, "reedpike": reedpike, "sunfin": sunfin, "frostling": frostling, "stormback": stormback,
          "pebble": pebble, "boot": boot, "weed": weed, "creel": creel}

if __name__ == "__main__":
    here = os.path.dirname(os.path.abspath(__file__))
    made = {n: f() for n, f in MODELS.items()}
    if "--preview" in sys.argv:
        from PIL import Image
        im = Image.new("RGB", (4 * 270, 3 * 220), (70, 96, 110))
        rows = (len(made) + 3) // 4
        im = Image.new("RGB", (4 * 270, rows * 220), (70, 96, 110))
        for i, g in enumerate(made.values()):
            for (x, y, z), c in sorted(g.v.items(), key=lambda q: -q[0][0]):      # from its left
                k = 9 if g.l < 30 else 4; im.paste(PAL[c], (i % 4 * 270 + 10 + z * k, i // 4 * 220 + 205 - (y + 1) * k, i % 4 * 270 + 10 + z * k + k, i // 4 * 220 + 205 - y * k))
        im.save(sys.argv[sys.argv.index("--preview") + 1])
    json.dump({"palette": [PAL[n] for n in NAMES], "shine": [i for i, n in enumerate(NAMES) if n in SHINE], "models": {n: g.out() for n, g in made.items()}}, open(os.path.join(here, "..", "godot", "assets", "fish.json"), "w"), separators=(",", ":"))
