"""Three title-screen drafts and a logo sheet for Highloam, drawn as pixel art at 480x270 and scaled 4x.
Drafts only, for the player to pick from: none goes in the game or the public repo until they choose."""
import math, random, sys
from PIL import Image, ImageDraw, ImageFilter
OUT = sys.argv[1] if __name__ == "__main__" else None
W, H, K = 480, 270, 4

GLYPH = {  # 6 wide, 7 tall, a heavy block face
 "H": ["##..##","##..##","##..##","######","##..##","##..##","##..##"],
 "I": ["######","..##..","..##..","..##..","..##..","..##..","######"],
 "G": [".#####","##....","##....","##.###","##..##","##..##",".#####"],
 "L": ["##....","##....","##....","##....","##....","##....","######"],
 "O": [".####.","##..##","##..##","##..##","##..##","##..##",".####."],
 "A": [".####.","##..##","##..##","######","##..##","##..##","##..##"],
 "M": ["##...##","###.###","#######","##.#.##","##...##","##...##","##...##"],
}
def lerp(a, b, t): return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))

def wordmark(cell, face, side, top, shadow, gap=1):
    """the name in blocks: each pixel of a glyph is a cell x cell cube, with a lit top, a dark side and a drop shadow"""
    word = "HIGHLOAM"
    d = max(2, cell // 2)
    widths = [len(GLYPH[ch][0]) * cell for ch in word]
    w = sum(widths) + (len(word) - 1) * gap * cell + d + 4; h = 7 * cell + d + 4
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0)); dr = ImageDraw.Draw(im)
    cubes = []
    ox = 0
    for i, ch in enumerate(word):
        if i: ox += widths[i - 1] + gap * cell
        for y, rowd in enumerate(GLYPH[ch]):
            for x, c in enumerate(rowd):
                if c == "#": cubes.append((ox + x * cell, y * cell))
    for x, y in cubes: dr.rectangle([x + d + 2, y + d + 2, x + cell + d + 1, y + cell + d + 1], fill=shadow)
    for x, y in cubes: dr.polygon([(x + cell, y), (x + cell + d, y + d), (x + cell + d, y + cell + d), (x + cell, y + cell)], fill=side); dr.polygon([(x, y + cell), (x + cell, y + cell), (x + cell + d, y + cell + d), (x + d, y + cell + d)], fill=side)
    for x, y in cubes:
        dr.rectangle([x, y, x + cell - 1, y + cell - 1], fill=face)
        dr.line([x, y, x + cell - 1, y], fill=top)
    return im

def sky(im, stops):
    dr = ImageDraw.Draw(im)
    for y in range(H):
        t = y / H
        for i in range(len(stops) - 1):
            if stops[i][0] <= t <= stops[i + 1][0]:
                u = (t - stops[i][0]) / (stops[i + 1][0] - stops[i][0]); c = lerp(stops[i][1], stops[i + 1][1], u)
        dr.line([0, y, W, y], fill=c)

def ridge(im, base, amp, seed, col, top, step=4, rough=1.0):
    """a blocky hill line: heights in whole blocks, columns step wide, a lit top row"""
    rnd = random.Random(seed); dr = ImageDraw.Draw(im)
    ph = [rnd.random() * 6 for _ in range(3)]
    hs = []
    for x in range(0, W + step, step):
        v = base - amp * (0.55 * math.sin(x / 70 + ph[0]) + 0.3 * math.sin(x / 31 + ph[1]) + 0.15 * rough * math.sin(x / 13 + ph[2]))
        hs.append(int(v // step) * step)
    for i, y in enumerate(hs):
        x = i * step
        dr.rectangle([x, y, x + step - 1, H], fill=col)
        dr.rectangle([x, y, x + step - 1, y + 1], fill=top)
    return hs

def tree(dr, x, y, s, leaf, leafd, trunk):
    dr.rectangle([x - s // 6, y - s, x + s // 6, y], fill=trunk)
    dr.rectangle([x - s // 2, y - s - s // 2, x + s // 2, y - s // 2], fill=leaf)
    dr.rectangle([x - s // 3, y - s - s // 2 - s // 3, x + s // 3, y - s - s // 2], fill=leaf)
    dr.rectangle([x - s // 2, y - s // 2 - 2, x + s // 2, y - s // 2], fill=leafd)

def fog(im, y0, y1, col, a0, a1):
    o = Image.new("RGBA", (W, H), (0, 0, 0, 0)); dr = ImageDraw.Draw(o)
    for y in range(y0, y1):
        t = (y - y0) / max(1, y1 - y0); dr.line([0, y, W, y], fill=col + (int(a0 + (a1 - a0) * t),))
    im.alpha_composite(o)

def finish(im, mark, my, name, sub=None):
    big = im.resize((W * K, H * K), Image.NEAREST)
    m = mark
    big.alpha_composite(m, ((W * K - m.width) // 2, my))
    if sub:
        sm = wordmark_sub(sub)
        big.alpha_composite(sm, ((W * K - sm.width) // 2, my + m.height + 18))
    big.convert("RGB").save(f"{OUT}/{name}.png", optimize=True)

def wordmark_sub(text):
    # a small pixel caption under the name, in a 3x5 font
    F = {"A":".#.#.###.##.#","S":"####..##..###","O":"####.##.##.###"}
    return Image.new("RGBA", (1, 1))

if __name__ == "__main__":
    # ── Draft A: "The road out" ── sunrise over rolling hills, a path from your feet to far mountains
    im = Image.new("RGBA", (W, H)); sky(im, [(0, (54, 78, 140)), (0.38, (232, 150, 110)), (0.55, (255, 214, 150)), (1, (255, 230, 180))])
    dr = ImageDraw.Draw(im)
    sx, sy = 300, 150
    for r in range(70, 0, -6): dr.ellipse([sx - r, sy - r, sx + r, sy + r], fill=lerp((255, 214, 150), (255, 244, 210), 1 - r / 70))
    dr.rectangle([sx - 14, sy - 14, sx + 13, sy + 13], fill=(255, 250, 228))
    for i, (c, t) in enumerate([((150, 120, 150), (176, 146, 168)), ((120, 110, 140), (150, 132, 156))]):
        ridge(im, 150 + i * 14, 26 - i * 6, 10 + i, c, t, step=4)
    fog(im, 130, 180, (255, 220, 180), 0, 120)
    h1 = ridge(im, 192, 20, 3, (92, 128, 76), (128, 168, 92), step=4)
    fog(im, 170, 210, (255, 225, 190), 0, 60)
    h2 = ridge(im, 232, 16, 5, (64, 104, 56), (100, 150, 70), step=4)
    dr = ImageDraw.Draw(im)
    # the path: tan blocks narrowing toward the far hills, from the bottom middle toward the sun
    for i in range(40):
        t = i / 39; x = int(220 + 60 * math.sin(t * 3.0) * (1 - t) + 70 * t); y = int(H - t * 80); w = int(26 * (1 - t) + 2)
        dr.rectangle([x - w // 2, y - 3, x + w // 2, y], fill=lerp((176, 146, 100), (220, 190, 150), t))
    for x in (40, 70, 380, 420, 455): tree(dr, x, h2[x // 4] + 2, 22, (54, 96, 50), (40, 74, 40), (88, 60, 36))
    for x in (130, 160, 350): tree(dr, x, h1[x // 4] + 2, 12, (72, 112, 64), (58, 92, 52), (100, 72, 46))
    # the traveller, small, on the path, pack on the back, facing away
    px, py = 262, 250
    dr.rectangle([px, py - 14, px + 5, py], fill=(54, 70, 110)); dr.rectangle([px + 1, py - 19, px + 4, py - 15], fill=(204, 160, 120))
    dr.rectangle([px - 2, py - 13, px, py - 6], fill=(120, 84, 48)); dr.rectangle([px + 6, py - 10, px + 7, py + 2], fill=(150, 120, 80))
    mark = wordmark(22, (238, 232, 214), (150, 128, 104), (255, 252, 240), (40, 30, 40, 120))
    finish(im, mark, 90, "draft-A-the-road-out")

    # ── Draft B: "Seats by the fire" ── dusk on a hilltop camp, four log seats, one taken, three free for friends
    im = Image.new("RGBA", (W, H)); sky(im, [(0, (18, 22, 48)), (0.45, (60, 56, 104)), (0.7, (196, 110, 96)), (1, (230, 150, 100))])
    dr = ImageDraw.Draw(im); rnd = random.Random(7)
    for _ in range(90):
        x, y = rnd.randrange(W), rnd.randrange(int(H * 0.45)); dr.point((x, y), fill=(255, 255, 230) if rnd.random() < .3 else (180, 190, 230))
    dr.rectangle([60, 40, 67, 47], fill=(240, 236, 210)); dr.rectangle([64, 40, 67, 47], fill=(180, 176, 160))   # the moon, a block
    ridge(im, 190, 24, 21, (50, 46, 80), (70, 64, 104), step=4)
    fog(im, 160, 215, (200, 120, 110), 0, 70)
    h = ridge(im, 236, 10, 23, (34, 46, 40), (50, 70, 52), step=4)
    dr = ImageDraw.Draw(im)
    fx, fy = 240, 238
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0)); gd = ImageDraw.Draw(glow)
    for r in range(90, 0, -6): gd.ellipse([fx - r * 1.6, fy - r, fx + r * 1.6, fy + r * 0.6], fill=(255, 150, 60, int(5 + 40 * (1 - r / 90))))
    im.alpha_composite(glow); dr = ImageDraw.Draw(im)
    dr.rectangle([fx - 8, fy - 2, fx + 8, fy + 1], fill=(90, 70, 60))
    for c, (x0, y0, x1, y1) in [((255, 120, 40), (-6, -10, 6, -2)), ((255, 190, 80), (-4, -15, 4, -6)), ((255, 240, 170), (-2, -19, 2, -11))]:
        dr.rectangle([fx + x0, fy + y0, fx + x1, fy + y1], fill=c)
    seats = [(-60, 4), (52, 4), (-30, 18), (26, 18)]
    for i, (dx, dy) in enumerate(seats):
        x, y = fx + dx, fy + dy
        dr.rectangle([x - 12, y - 4, x + 12, y + 1], fill=(126, 86, 52)); dr.rectangle([x - 12, y - 4, x + 12, y - 3], fill=(196, 130, 74))
        dr.rectangle([x - 12, y - 4, x - 10, y + 1], fill=(170, 126, 80))
    # the one seat taken: a traveller sitting, pack and lantern beside them
    x, y = fx - 60, fy
    dr.rectangle([x - 4, y - 20, x + 3, y - 5], fill=(60, 74, 112)); dr.rectangle([x - 3, y - 26, x + 2, y - 21], fill=(214, 168, 124))
    dr.rectangle([x + 3, y - 12, x + 9, y - 6], fill=(60, 74, 112))
    dr.rectangle([x - 18, y - 14, x - 12, y - 4], fill=(120, 84, 48)); dr.rectangle([x + 16, y - 10, x + 19, y - 5], fill=(255, 210, 120))
    tree(dr, 70, h[70 // 4] + 2, 26, (28, 52, 40), (20, 40, 32), (50, 36, 26)); tree(dr, 420, h[420 // 4] + 2, 30, (28, 52, 40), (20, 40, 32), (50, 36, 26))
    mark = wordmark(22, (255, 226, 176), (176, 108, 70), (255, 244, 214), (10, 8, 20, 150))
    finish(im, mark, 120, "draft-B-seats-by-the-fire")

    # ── Draft C: "Over the ridge" ── from a high ridge at golden hour, the whole valley ahead: river, a village's smoke, far peaks
    im = Image.new("RGBA", (W, H)); sky(im, [(0, (98, 150, 210)), (0.5, (190, 210, 220)), (1, (250, 220, 170))])
    for i, (c, t) in enumerate([((150, 170, 196), (230, 240, 250)), ((120, 140, 170), (210, 222, 236))]):
        hs = ridge(im, 120 + i * 18, 40 - i * 10, 31 + i, c, t, step=4, rough=1.6)
    fog(im, 110, 170, (250, 230, 190), 0, 120)
    hv = ridge(im, 186, 10, 33, (110, 150, 84), (140, 180, 100), step=4)
    dr = ImageDraw.Draw(im)
    # the river, winding blocks of light
    for i in range(60):
        t = i / 59; x = int(80 + t * 330 + 30 * math.sin(t * 9)); y = int(176 + t * 30); w = int(4 + t * 14)
        dr.rectangle([x, y, x + w, y + 2], fill=lerp((200, 220, 230), (120, 170, 200), t))
    # a village: little block houses with roofs, smoke rising
    for i, x in enumerate((300, 316, 334, 350, 322)):
        y = 192 + (i % 2) * 4
        dr.rectangle([x, y - 6, x + 10, y], fill=(220, 200, 170)); dr.rectangle([x - 1, y - 9, x + 11, y - 6], fill=(150, 70, 50))
    for k, (ox, sz) in enumerate(((0, 2), (1, 2), (-1, 3), (1, 3), (0, 4))): dr.rectangle([322 + ox * 2, 180 - k * 6, 322 + ox * 2 + sz, 180 - k * 6 + sz], fill=(236, 236, 236))
    # the valley floor darkens toward you, then the near ridge in blocks, where you stand
    fog(im, 196, H, (60, 96, 50), 0, 200)
    dr = ImageDraw.Draw(im)
    steps = [(0, 206), (24, 206), (48, 202), (72, 202), (96, 206), (120, 210), (144, 214), (168, 220), (192, 228), (210, 240), (222, 256)]
    for i, (x, y) in enumerate(steps):
        x1 = steps[i + 1][0] if i + 1 < len(steps) else 232
        dr.rectangle([x, y, x1 - 1, H], fill=(96, 88, 82)); dr.rectangle([x, y + 6, x1 - 1, y + 9], fill=(84, 76, 72))
        dr.rectangle([x, y, x1 - 1, y + 3], fill=(104, 150, 74)); dr.rectangle([x, y, x1 - 1, y], fill=(140, 186, 96))
        dr.rectangle([x1 - 2, y + 4, x1 - 1, H], fill=(70, 64, 62))
    fx, fy = 120, 210
    dr.rectangle([fx, fy - 15, fx + 5, fy], fill=(140, 54, 50)); dr.rectangle([fx + 1, fy - 20, fx + 4, fy - 16], fill=(196, 150, 110))
    dr.rectangle([fx - 3, fy - 13, fx - 1, fy - 5], fill=(110, 80, 46)); dr.rectangle([fx + 6, fy - 22, fx + 7, fy], fill=(140, 110, 72))
    dr.rectangle([fx + 5, fy - 25, fx + 9, fy - 22], fill=(255, 220, 130))
    for x, y in ((20, 206), (60, 202)): tree(dr, x, y, 20, (60, 104, 56), (46, 82, 44), (90, 62, 38))
    mark = wordmark(22, (252, 248, 236), (110, 130, 160), (255, 255, 255), (30, 40, 70, 110))
    finish(im, mark, 70, "draft-C-over-the-ridge")

    # ── Logo sheet: the name alone, light and dark, with a small block emblem (a hill, a sun, a path) ──
    sheet = Image.new("RGB", (1920, 1080), (238, 232, 220)); dr = ImageDraw.Draw(sheet)
    dr.rectangle([0, 540, 1920, 1080], fill=(28, 30, 40))
    def emblem(cx, cy, s, dark):
        e = Image.new("RGBA", (16, 16), (0, 0, 0, 0)); d = ImageDraw.Draw(e)
        d.rectangle([5, 1, 10, 6], fill=(255, 200, 110)); d.rectangle([7, 0, 8, 7], fill=(255, 200, 110)); d.rectangle([4, 3, 11, 4], fill=(255, 200, 110))
        d.polygon([(0, 15), (0, 10), (4, 7), (8, 9), (12, 6), (15, 8), (15, 15)], fill=(92, 128, 76) if not dark else (110, 156, 90))
        d.rectangle([7, 11, 8, 15], fill=(214, 184, 140)); d.rectangle([8, 9, 9, 11], fill=(214, 184, 140))
        e = e.resize((16 * s, 16 * s), Image.NEAREST); sheet.paste(e, (cx - 8 * s, cy - 8 * s), e)
    for dark, y in ((False, 0), (True, 540)):
        m = wordmark(26, (60, 52, 46) if not dark else (240, 234, 220), (140, 116, 92) if not dark else (130, 116, 100), (110, 96, 84) if not dark else (255, 255, 250), (0, 0, 0, 40) if not dark else (0, 0, 0, 120))
        emblem(960, y + 140, 9, dark)
        sheet.paste(m, ((1920 - m.width) // 2, y + 250), m)
    sheet.save(f"{OUT}/logo-sheet.png", optimize=True)
    print("ok")
