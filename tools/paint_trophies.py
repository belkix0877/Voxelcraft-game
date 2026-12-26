#!/usr/bin/env python3
"""The four rival trophies (John, Dec 26, for Mike's named rivals): small voxel models on a plinth.

Each trophy is a 12 x 12 x 12 grid of voxels, a voxel being 1/24 of a block, so a trophy is half a block each way.
x runs left to right, y up, z from back (0) to front (11); the face looks to +z.

Writes:
  godot/assets/trophies.json   the models: palette and voxels, ready to mesh (Mike wires them)
  --preview OUT.png            a sheet of all four, turned three ways, for looking at (kept out of the repo)

Run: python3 -I tools/paint_trophies.py [--preview /path/sheet.png]
"""
import json
import math
import os
import sys

N = 12
SCALE = 1.0 / 24.0

# ── the palette: every colour a trophy uses, by name ─────────────────────────────────────────────────────────────
PAL = {
    # the plinth: dark oak with a brass plate on its front
    "oak": (92, 62, 38), "oak_hi": (118, 82, 50), "oak_lo": (64, 42, 26), "brass": (214, 168, 74), "brass_lo": (150, 108, 40),
    # zombie: grey-green flesh, milky eyes, a dark mouth, the scar pale and stitched
    "zflesh": (140, 146, 138), "zflesh_hi": (162, 168, 156), "zflesh_lo": (108, 114, 106), "zrot": (96, 112, 84),
    "zsocket": (78, 82, 74), "zeye": (214, 222, 208), "zpupil": (150, 160, 150), "zmouth": (40, 30, 28), "zteeth": (196, 184, 150),
    "scar": (206, 140, 132), "stitch": (52, 36, 30),
    # skeleton: aged bone, deep sockets, a crack and an old nick
    "bone": (214, 204, 176), "bone_hi": (232, 224, 200), "bone_lo": (172, 160, 130), "socket": (34, 28, 24),
    "crack": (96, 84, 66),
    # spider: dark chitin, glossy fang tips, red eyes
    "chitin": (52, 42, 40), "chitin_hi": (82, 68, 62), "chitin_lo": (34, 28, 26), "fang": (226, 214, 190),
    "fang_tip": (250, 244, 228), "seye": (196, 34, 30), "seye_hi": (255, 120, 96), "notch": (130, 108, 92),
    # bog slime: marsh jelly round a light, a mossy cap
    "jelly": (98, 150, 84), "jelly_hi": (138, 186, 108), "jelly_lo": (70, 116, 62), "glow": (232, 236, 150),
    "moss": (74, 102, 46), "moss_hi": (104, 134, 60), "seyeball": (236, 240, 224), "spupil": (28, 34, 24),
    "seam": (40, 66, 38),
}
NAMES = list(PAL)


def grid():
    return [[[None] * N for _ in range(N)] for _ in range(N)]   # g[x][y][z]


def put(g, x, y, z, c):
    if 0 <= x < N and 0 <= y < N and 0 <= z < N:
        g[x][y][z] = c


def plinth(g):
    """A low dark-oak plinth two voxels high, the full 12 x 12, with a chamfered top edge and a brass plate in front."""
    for x in range(N):
        for z in range(N):
            edge = x in (0, N - 1) or z in (0, N - 1)
            put(g, x, 0, z, "oak_lo")
            put(g, x, 1, z, "oak" if not edge else "oak_hi")
    for x in (0, N - 1):                                   # the corners stepped in, so it doesn't read as a plain slab
        for z in (0, N - 1):
            g[x][1][z] = None
    for x in range(3, 9):                                  # the brass plate where the name belongs
        put(g, x, 1, N - 1, "brass" if x not in (3, 8) else "brass_lo")
        put(g, x, 0, N - 1, "brass_lo")


def ellipsoid(g, cx, cy, cz, rx, ry, rz, col, y_min=2):
    for x in range(N):
        for y in range(y_min, N):
            for z in range(N):
                if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 + ((z + 0.5 - cz) / rz) ** 2 <= 1.0:
                    put(g, x, y, z, col)


def shade_top(g, base, hi, lo):
    """Light from above: the highest voxel of each column of a colour gets the light shade, the lowest the dark one."""
    for x in range(N):
        for z in range(N):
            ys = [y for y in range(N) if g[x][y][z] == base]
            if ys:
                g[x][max(ys)][z] = hi
                if len(ys) > 2:
                    g[x][min(ys)][z] = lo


def front(g, x, y):
    """The front-most filled z at (x, y), or -1."""
    for z in range(N - 1, -1, -1):
        if g[x][y][z] is not None:
            return z
    return -1


def zombie():
    g = grid()
    plinth(g)
    # the head: a block a little taller than wide, sitting on the plinth, cheeks fallen in
    for x in range(2, 10):
        for y in range(2, 11):
            for z in range(2, 10):
                put(g, x, y, z, "zflesh")
    for y in (2, 3):                                        # the jaw is narrower than the skull
        for z in range(2, 10):
            g[2][y][z] = None
            g[9][y][z] = None
    for x in range(2, 10):                                  # the top's back corners rounded
        g[x][10][2] = None
    g[2][10][9] = None
    g[9][10][9] = None
    shade_top(g, "zflesh", "zflesh_hi", "zflesh_lo")
    # rot patches on the crown and one cheek
    for x, y, z in ((3, 10, 5), (4, 10, 6), (6, 10, 3), (7, 10, 4), (9, 6, 6), (9, 5, 7), (9, 7, 5)):
        put(g, x, y, z, "zrot")
    F = 9                                                   # the face is the plane z = 9
    # milky eyes in dark, sunken rims, each pupil looking a different way
    for x0 in (2, 6):
        for x in range(x0, x0 + 4):
            put(g, x, 8, F, "zsocket")
            put(g, x, 5, F, "zflesh_lo")
        put(g, x0, 7, F, "zsocket")
        put(g, x0, 6, F, "zflesh_lo")
        put(g, x0 + 3, 7, F, "zsocket")
        put(g, x0 + 3, 6, F, "zflesh_lo")
        for x in (x0 + 1, x0 + 2):
            put(g, x, 7, F, "zeye")
            put(g, x, 6, F, "zeye")
    put(g, 4, 6, F, "zpupil")
    put(g, 7, 7, F, "zpupil")
    # the nose, two dark slits
    put(g, 5, 5, F, "zmouth")
    put(g, 6, 5, F, "zmouth")
    # the hanging jaw: open, teeth along the top
    for x in range(3, 9):
        put(g, x, 3, F, "zmouth")
        put(g, x, 4, F, "zteeth" if x % 2 == 0 else "zmouth")
    for x in range(3, 9):
        put(g, x, 2, F, "zflesh_lo")
    # THE SCAR: from above the right eye down across the nose to the left of the mouth, stitched
    for x, y in ((8, 10), (7, 9), (9, 9), (9, 8), (9, 7), (9, 6), (8, 5), (7, 4)):
        put(g, x, y, F, "scar")
    for x, y in ((8, 9), (9, 10), (8, 7), (8, 6)):           # stitches across it
        put(g, x, y, F, "stitch")
    return g


def skeleton():
    g = grid()
    plinth(g)
    # the cranium: a rounded dome on top of a squarer face
    ellipsoid(g, 6.0, 7.2, 5.6, 4.2, 3.4, 4.3, "bone", y_min=5)
    for x in range(2, 10):
        for y in range(4, 8):
            for z in range(2, 10):
                put(g, x, y, z, "bone")
    for x in range(3, 9):                                   # the upper jaw, narrower, under the face
        for y in range(2, 4):
            for z in range(4, 10):
                put(g, x, y, z, "bone")
    shade_top(g, "bone", "bone_hi", "bone_lo")
    F = 9
    # deep sockets: two voxels in, dark at the back
    for x0 in (3, 6):
        for x in range(x0, x0 + 3):
            for y in (5, 6):
                put(g, x, y, F, None)
                put(g, x, y, F - 1, "socket")
    # the nose: a dark notch, wider at the bottom
    put(g, 5, 4, F, "socket")
    put(g, 6, 4, F, "socket")
    put(g, 5, 5, F, "bone_lo")
    put(g, 6, 5, F, "bone_lo")
    # teeth: a row of bone with dark gaps, upper and lower
    for x in range(3, 9):
        put(g, x, 3, F, "bone_hi" if x % 2 else "socket")
        put(g, x, 2, F, "bone" if x % 2 else "socket")
    # THE SCAR: an old crack from the crown down the left side of the forehead into the socket, and a nick out of
    # the right brow
    for x, y, z in ((5, 10, 6), (4, 10, 7), (4, 9, 8), (3, 8, 9), (3, 7, 9)):
        top = max([yy for yy in range(N) if g[x][yy][z] is not None] or [y])
        put(g, x, min(y, top), z, "crack")
    put(g, 8, 7, F, "crack")
    put(g, 9, 7, F, None)
    return g


def spider():
    g = grid()
    plinth(g)
    # the front of the head: a low dome of chitin
    ellipsoid(g, 6.0, 3.4, 5.0, 4.6, 2.6, 4.2, "chitin", y_min=2)
    shade_top(g, "chitin", "chitin_hi", "chitin_lo")
    # eight eyes in two rows, two big ones in front
    for x, y, z, c in ((4, 5, 7, "seye"), (7, 5, 7, "seye"), (5, 5, 8, "seye_hi"), (6, 5, 8, "seye_hi"),
                       (3, 4, 8, "seye"), (8, 4, 8, "seye"), (4, 4, 9, "seye"), (7, 4, 9, "seye")):
        put(g, x, y, z, c)
    # the two fangs: dark chitin hooks that rise from the front, curl forward and down, glossy only at the points
    path = [(3, 9), (4, 9), (5, 10), (6, 10), (7, 10), (7, 11), (6, 11), (5, 11)]
    for side, x0 in ((-1, 4), (1, 7)):
        for i, (y, z) in enumerate(path):
            col = "chitin_hi" if i < len(path) - 2 else ("fang" if i == len(path) - 2 else "fang_tip")
            put(g, x0, y, z, col)
            if i < 4:                                        # thicker at the root, on the inner side
                put(g, x0 - side, y, z, "chitin")
    # THE SCAR: a notch taken out of the right fang, and a pale healed line across the dome
    put(g, 7, 6, 10, "notch")
    put(g, 7, 7, 10, None)
    for x, y, z in ((2, 4, 5), (3, 5, 5), (4, 5, 4), (5, 6, 4), (6, 6, 4), (7, 6, 5)):
        top = max([yy for yy in range(N) if g[x][yy][z] is not None] or [y])
        put(g, x, top, z, "notch")
    return g


def slime():
    g = grid()
    plinth(g)
    # a lump of jelly, slumped: wider than tall
    ellipsoid(g, 6.0, 4.4, 6.0, 5.2, 3.2, 5.0, "jelly", y_min=2)
    shade_top(g, "jelly", "jelly_hi", "jelly_lo")
    # the light inside shows through the front low down
    for x, y in ((5, 3), (6, 3), (5, 4), (6, 4)):
        z = front(g, x, y)
        if z >= 0:
            put(g, x, y, z, "glow")
    # a mossy cap on top, ragged
    for x in range(N):
        for z in range(N):
            ys = [y for y in range(N) if g[x][y][z] in ("jelly_hi",)]
            if ys and ((x - 6) ** 2 + (z - 5.5) ** 2) <= 9.5:
                y = max(ys)
                put(g, x, y, z, "moss" if (x + z) % 3 else "moss_hi")
                if (x * 7 + z * 3) % 5 == 0:
                    put(g, x, y + 1, z, "moss_hi")
    # two eyes, set wide, one higher than the other
    for (x, y) in ((3, 5), (8, 5)):
        z = front(g, x, y)
        put(g, x, y, z, "seyeball")
        put(g, x, y + 1, z, "seyeball")
    put(g, 4, 5, front(g, 4, 5), "spupil")
    put(g, 8, 6, front(g, 8, 6), "spupil")
    # THE SCAR: a dark healed seam from the cap down the left side, where something once cut it open
    for x, y in ((3, 7), (2, 6), (3, 6), (2, 5), (3, 4), (2, 3)):
        z = front(g, x, y)
        if z >= 0:
            put(g, x, y, z, "seam")
    return g


TROPHIES = {"zombie": zombie, "skeleton": skeleton, "spider": spider, "slime": slime}


def encode(g):
    """Voxels as a flat string, x fastest, then z, then y: '.' empty, else a letter that indexes the palette list."""
    out = []
    for y in range(N):
        row = []
        for z in range(N):
            for x in range(N):
                c = g[x][y][z]
                row.append("." if c is None else chr(ord("A") + NAMES.index(c)) if NAMES.index(c) < 26 else chr(ord("a") + NAMES.index(c) - 26))
        out.append("".join(row))
    return out


def write_json(path):
    data = {"about": "Rival trophies by John (tools/paint_trophies.py). Voxels per layer, y from 0 up; each layer is z rows of x.",
            "size": [N, N, N], "voxel": SCALE, "front": "+z",
            "palette": [list(PAL[n]) for n in NAMES], "names": NAMES,
            "trophies": {k: encode(f()) for k, f in TROPHIES.items()}}
    with open(path, "w") as fh:
        json.dump(data, fh, indent=1)
        fh.write("\n")


# ── a small renderer for looking at them: each voxel a cube, painter's order, three shades ──────────────────────────
def render(g, yaw_deg, px=9):
    from PIL import Image, ImageDraw
    W = H = int(px * N * 2.0)
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    a = math.radians(yaw_deg)
    ca, sa = math.cos(a), math.sin(a)
    tilt = 0.55
    def proj(x, y, z):
        x -= N / 2; z -= N / 2
        rx = x * ca + z * sa
        rz = -x * sa + z * ca
        return (W / 2 + rx * px, H * 0.62 - y * px * 0.95 + rz * px * tilt), rz
    faces = []
    for x in range(N):
        for y in range(N):
            for z in range(N):
                c = g[x][y][z]
                if c is None:
                    continue
                col = PAL[c]
                def empty(dx, dy, dz):
                    X, Y, Z = x + dx, y + dy, z + dz
                    return not (0 <= X < N and 0 <= Y < N and 0 <= Z < N) or g[X][Y][Z] is None
                cube = {"top": ((0, 1, 0), [(0, 1, 0), (1, 1, 0), (1, 1, 1), (0, 1, 1)], 1.0),
                        "front": ((0, 0, 1), [(0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1)], 0.82),
                        "back": ((0, 0, -1), [(0, 0, 0), (1, 0, 0), (1, 1, 0), (0, 1, 0)], 0.62),
                        "right": ((1, 0, 0), [(1, 0, 0), (1, 0, 1), (1, 1, 1), (1, 1, 0)], 0.7),
                        "left": ((-1, 0, 0), [(0, 0, 0), (0, 0, 1), (0, 1, 1), (0, 1, 0)], 0.7)}
                for name, (n, quad, sh) in cube.items():
                    if not empty(*n):
                        continue
                    nz = -n[0] * sa + n[2] * ca
                    if name != "top" and nz <= 0.01:
                        continue
                    pts = [proj(x + qx, y + qy, z + qz) for qx, qy, qz in quad]
                    depth = sum(p[1] for p in pts) / 4 + y * 0.001
                    faces.append((depth, [p[0] for p in pts], tuple(int(v * sh) for v in col)))
    faces.sort(key=lambda f: f[0])
    for _, pts, col in faces:
        d.polygon(pts, fill=col + (255,), outline=tuple(max(0, v - 18) for v in col) + (255,))
    return img.crop(img.getbbox())


def preview(path):
    from PIL import Image
    tiles = []
    for k, f in TROPHIES.items():
        g = f()
        tiles.append([render(g, yaw) for yaw in (-30, 0, 35)])
    cw = max(t.width for row in tiles for t in row) + 24
    ch = max(t.height for row in tiles for t in row) + 24
    sheet = Image.new("RGBA", (cw * 3, ch * len(tiles)), (54, 58, 66, 255))
    for r, row in enumerate(tiles):
        for c, t in enumerate(row):
            sheet.alpha_composite(t, (c * cw + (cw - t.width) // 2, r * ch + (ch - t.height) // 2))
    sheet.save(path)


if __name__ == "__main__":
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
    write_json(os.path.join(root, "godot", "assets", "trophies.json"))
    if "--preview" in sys.argv:
        preview(sys.argv[sys.argv.index("--preview") + 1])
    print("wrote godot/assets/trophies.json")
