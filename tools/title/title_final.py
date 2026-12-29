"""Highloam title picture, finished version of draft A ("the road out"): sunrise over rolling hills, a block path from your
feet to the far mountains, one traveller setting out. Pixel art at 640x360, scaled 3x to 1920x1080. Original art."""
import math, random, sys
from PIL import Image, ImageDraw
sys.path.insert(0, "/tmp/jscripts")
OUT = sys.argv[1]
W, H, K = 640, 360, 3
R = random.Random(42)

def lerp(a, b, t): t = max(0, min(1, t)); return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))
def shade(c, f): return tuple(max(0, min(255, int(v * f))) for v in c)

im = Image.new("RGBA", (W, H)); px = im.load(); dr = ImageDraw.Draw(im)
SUN = (412, 214)
# sky: night blue at the top through rose to warm gold at the horizon, banded in whole pixels for the pixel-art look
stops = [(0, (40, 58, 118)), (0.22, (86, 86, 150)), (0.42, (214, 132, 122)), (0.56, (252, 186, 128)), (0.66, (255, 222, 160)), (1, (255, 236, 196))]
for y in range(H):
    t = y / H
    for i in range(len(stops) - 1):
        if stops[i][0] <= t <= stops[i + 1][0]: c = lerp(stops[i][1], stops[i + 1][1], (t - stops[i][0]) / (stops[i + 1][0] - stops[i][0]))
    for x in range(W):
        d = math.hypot(x - SUN[0], (y - SUN[1]) * 1.4)
        g = max(0.0, 1 - d / 260) ** 2
        px[x, y] = lerp(c, (255, 240, 200), g * 0.55) + (255,)
# a few stars left in the top of the sky
for _ in range(40):
    x, y = R.randrange(W), R.randrange(60)
    px[x, y] = (230, 230, 255, 255) if R.random() < .5 else (170, 180, 230, 255)
# sun: a stepped disc with a bright core, and soft rays
rays = Image.new("RGBA", (W, H), (0, 0, 0, 0)); rd = ImageDraw.Draw(rays)
for k in range(9):
    a = math.radians(-160 + k * 17)
    p2 = (SUN[0] + math.cos(a) * 420, SUN[1] + math.sin(a) * 420)
    p3 = (SUN[0] + math.cos(a + 0.05) * 420, SUN[1] + math.sin(a + 0.05) * 420)
    rd.polygon([SUN, p2, p3], fill=(255, 236, 190, 26))
im.alpha_composite(rays); dr = ImageDraw.Draw(im)
for r, col in ((46, (255, 214, 150)), (40, (255, 226, 168)), (33, (255, 238, 190)), (25, (255, 246, 214)), (16, (255, 252, 236))):
    for y in range(-r, r + 1, 2):
        w = int(math.sqrt(max(0, r * r - y * y)) // 2 * 2)
        dr.rectangle([SUN[0] - w, SUN[1] + y, SUN[0] + w, SUN[1] + y + 1], fill=col)
# clouds: flat blocky strips lit from below
def cloud(x, y, w, h, lit, dark):
    for i in range(0, w, 6):
        hh = h - (2 if (i // 6) % 3 == 0 else 0)
        dr.rectangle([x + i, y + (h - hh), x + i + 5, y + h], fill=dark)
        dr.rectangle([x + i, y + h - 1, x + i + 5, y + h], fill=lit)
cloud(60, 92, 120, 8, (255, 196, 160), (196, 140, 150)); cloud(500, 112, 96, 6, (255, 200, 166), (186, 136, 152))
cloud(250, 130, 70, 5, (255, 214, 176), (214, 160, 156)); cloud(540, 150, 60, 4, (255, 220, 180), (220, 168, 160))

def ridge(base, amp, seed, col, step=4, rough=1.0, snow=None, lit=None):
    rnd = random.Random(seed); ph = [rnd.random() * 6 for _ in range(4)]
    hs = []
    for x in range(0, W + step, step):
        v = base - amp * (0.5 * math.sin(x / 90 + ph[0]) + 0.28 * math.sin(x / 41 + ph[1]) + 0.14 * rough * math.sin(x / 17 + ph[2]) + 0.08 * rough * math.sin(x / 7 + ph[3]))
        hs.append(int(v // step) * step)
    for i, y in enumerate(hs):
        x = i * step
        dr.rectangle([x, y, x + step - 1, H], fill=col)
        if lit: dr.rectangle([x, y, x + step - 1, y + step // 2], fill=lit)
        if snow and y < snow: dr.rectangle([x, y, x + step - 1, y + step - 1], fill=(250, 236, 236))
    return hs

def mist(y0, y1, col, a0, a1):
    o = Image.new("RGBA", (W, H), (0, 0, 0, 0)); od = ImageDraw.Draw(o)
    for y in range(y0, y1):
        od.line([0, y, W, y], fill=col + (int(a0 + (a1 - a0) * (y - y0) / max(1, y1 - y0)),))
    im.alpha_composite(o)

# far mountains with snow on the peaks, then two bands of hills, mist between
ridge(214, 52, 7, (152, 122, 156), step=4, rough=1.4, snow=180, lit=(186, 150, 170))
mist(170, 240, (255, 214, 182), 20, 150)
dr = ImageDraw.Draw(im)
ridge(236, 22, 11, (128, 118, 148), step=4, lit=(160, 140, 160))
mist(210, 262, (255, 222, 190), 0, 130)
dr = ImageDraw.Draw(im)
h1 = ridge(262, 18, 3, (102, 132, 82), step=4, lit=(150, 176, 104))
mist(246, 290, (255, 226, 196), 0, 60)
dr = ImageDraw.Draw(im)
h2 = ridge(300, 18, 5, (70, 112, 60), step=4, lit=(118, 160, 78))

# blocks of grass texture on the near field: darker and lighter tufts in a grid
for y in range(300, H, 4):
    for x in range(0, W, 4):
        if y >= h2[x // 4] + 4 and R.random() < 0.22:
            c = px[x, y][:3]; dr.rectangle([x, y, x + 3, y + 3], fill=shade(c, 0.9 if R.random() < .5 else 1.08))
# the near field darkens toward the bottom
o = Image.new("RGBA", (W, H), (0, 0, 0, 0)); od = ImageDraw.Draw(o)
for y in range(300, H): od.line([0, y, W, y], fill=(20, 40, 20, int(80 * (y - 300) / 60)))
im.alpha_composite(o); dr = ImageDraw.Draw(im)

# the path: block slabs of packed earth, from the bottom middle toward the far hills under the sun
pts = []
for i in range(80):
    t = i / 79
    x = 300 + 70 * math.sin(t * 3.2 + 0.4) * (1 - t) ** 1.2 + 110 * t
    y = H - t * 106
    w = 46 * (1 - t) ** 1.3 + 3
    pts.append((x, y, w, t))
for x, y, w, t in pts:
    c = lerp((168, 136, 92), (236, 204, 160), t)
    x0, x1 = int((x - w / 2) // 2 * 2), int((x + w / 2) // 2 * 2)
    dr.rectangle([x0, int(y) - 2, x1, int(y)], fill=c)
    if t < 0.6: dr.rectangle([x0, int(y) - 2, x0 + 1, int(y)], fill=shade(c, 0.82)); dr.rectangle([x1 - 1, int(y) - 2, x1, int(y)], fill=shade(c, 0.82))
for i in range(0, 50, 3):   # a few stones set into the near path
    x, y, w, t = pts[i]
    sx = int(x + (R.random() - .5) * w * .6)
    dr.rectangle([sx, int(y) - 2, sx + 3, int(y)], fill=(150, 140, 128))

def tree(x, y, s, leaf, trunk, lit):
    dr.rectangle([x - s // 8, y - s, x + s // 8, y], fill=trunk)
    dr.rectangle([x - s // 2, y - s - s // 2, x + s // 2, y - s // 3], fill=leaf)
    dr.rectangle([x - s // 3, y - s - s // 2 - s // 3, x + s // 3, y - s - s // 2], fill=leaf)
    dr.rectangle([x - s // 2, y - s - s // 2, x + s // 2, y - s - s // 2 + 1], fill=lit)
    dr.rectangle([x - s // 3, y - s - s // 2 - s // 3, x + s // 3, y - s - s // 2 - s // 3 + 1], fill=lit)
    dr.rectangle([x + s // 6, y - s - s // 2, x + s // 2, y - s // 3], fill=shade(leaf, 0.82))
# a far village: tiny roofs with smoke, on the second hills near the path's end
for i, x in enumerate((452, 462, 474, 486)):
    y = h1[x // 4] - 1 - (i % 2) * 2
    dr.rectangle([x, y - 4, x + 7, y], fill=(236, 220, 196)); dr.rectangle([x - 1, y - 6, x + 8, y - 4], fill=(168, 84, 62))
for k in range(6): dr.rectangle([466 + (k % 2), h1[466 // 4] - 10 - k * 5, 467 + (k % 2) + k // 2, h1[466 // 4] - 9 - k * 5 + k // 2], fill=(246, 236, 230))
for x in (90, 120, 520, 560): tree(x, h1[x // 4] + 2, 12, (84, 120, 70), (96, 70, 46), (134, 168, 96))
for x in (26, 70, 560, 604): tree(x, h2[x // 4] + 3, 30, (52, 94, 50), (86, 58, 36), (98, 146, 72))
tree(150, h2[150 // 4] + 3, 22, (58, 100, 54), (86, 58, 36), (104, 150, 76))
# birds over the far hills
for x, y in ((360, 120), (372, 114), (384, 124)):
    dr.point((x, y), fill=(70, 52, 72)); dr.point((x - 1, y - 1), fill=(70, 52, 72)); dr.point((x + 1, y - 1), fill=(70, 52, 72))

# the traveller on the path, from behind: hood, cloak, a pack with a bedroll, a walking staff and a lantern
tx, ty = int(pts[14][0]) - 3, int(pts[14][1])
dr.rectangle([tx - 1, ty - 22, tx + 8, ty - 6], fill=(58, 74, 118))           # cloak
dr.rectangle([tx + 7, ty - 22, tx + 8, ty - 6], fill=(42, 54, 92))
dr.rectangle([tx, ty - 6, tx + 2, ty], fill=(60, 48, 40)); dr.rectangle([tx + 5, ty - 6, tx + 7, ty - 1], fill=(60, 48, 40))   # legs, one stepping
dr.rectangle([tx + 1, ty - 29, tx + 6, ty - 22], fill=(74, 92, 140))           # hood
dr.rectangle([tx + 1, ty - 19, tx + 7, ty - 10], fill=(126, 90, 52))           # pack
dr.rectangle([tx, ty - 22, tx + 8, ty - 20], fill=(176, 72, 58))               # bedroll
dr.rectangle([tx - 4, ty - 26, tx - 3, ty], fill=(150, 116, 74))               # staff
dr.rectangle([tx + 9, ty - 13, tx + 11, ty - 9], fill=(255, 214, 120)); dr.point((tx + 10, ty - 14), fill=(80, 60, 40))   # lantern
glow = Image.new("RGBA", (W, H), (0, 0, 0, 0)); gd = ImageDraw.Draw(glow)
for r in range(14, 0, -2): gd.ellipse([tx + 10 - r, ty - 11 - r, tx + 10 + r, ty - 11 + r], fill=(255, 200, 110, 10))
im.alpha_composite(glow)

big = im.resize((W * K, H * K), Image.NEAREST)
from make_titles import wordmark
mark = wordmark(22, (242, 234, 214), (156, 124, 98), (255, 252, 240), (60, 30, 50, 110))
big.alpha_composite(mark, ((W * K - mark.width) // 2, 86))
big.convert("RGB").save(f"{OUT}/highloam-title.png", optimize=True)
# the same picture without the name, for the game's menu to lay its own title over
im.resize((W * K, H * K), Image.NEAREST).convert("RGB").save(f"{OUT}/highloam-title-no-name.png", optimize=True)
print("ok")
