#!/usr/bin/env python3
"""Paints the 1.2.0 block tiles at 64 px (twice today's 32 px), one PNG per tile.

    python3 tools/paint_blocks_hd.py [out_dir] [--only name,name]

Writes <out_dir>/<name>.png for each tile (names as in godot/assets/data/tiles.json), plus
<out_dir>/_preview.png (every tile, large) and <out_dir>/_hillside.png (each tile repeated 8 x 8 with the
game's planned mirroring, every other column flipped left-right and every other row flipped up-down), so any grid
or seam shows before the game sees the tiles. Default out_dir: godot/assets/textures/blocks_hd (it holds a .gdignore,
so Godot leaves the folder alone until the 2048 atlas is built from it).

Rules for every tile (Alex's shader mirrors tiles by row and column, so edges always meet):
  - each tile repeats cleanly at all four edges: everything is painted from noise and shapes that wrap round;
  - no light painted in from one side: shapes get soft shading from their own middle out, never a lit top-left edge;
  - deterministic: the same seed gives the same tiles, so a re-run changes nothing unless the painter changed.
Our own art, made only from code here.
"""
import os
import sys
import math
import numpy as np
from PIL import Image

N = 64  # tile size in pixels


# ── noise that wraps at the tile's edges ──
def _lattice(period, rng):
    return rng.random((period, period))


def value_noise(period, rng):
    """smooth value noise on a period x period lattice, sampled at N x N, wrapping at the edges (0..1)"""
    g = _lattice(period, rng)
    c = np.arange(N) * period / N
    i0 = np.floor(c).astype(int)
    f = c - i0
    f = f * f * (3 - 2 * f)
    i1 = (i0 + 1) % period
    i0 %= period
    a = g[np.ix_(i0, i0)]
    b = g[np.ix_(i0, i1)]
    cc = g[np.ix_(i1, i0)]
    d = g[np.ix_(i1, i1)]
    fy = f[:, None]
    fx = f[None, :]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (cc * (1 - fx) + d * fx) * fy


def fbm(rng, periods=(2, 4, 8, 16, 32), gains=None):
    gains = gains or [0.5 ** k for k in range(len(periods))]
    out = np.zeros((N, N))
    for p, g in zip(periods, gains):
        out += value_noise(p, rng) * g
    return out / sum(gains)


def stretched_noise(px, py, rng):
    """value noise with px lattice cells across and py down (wraps both ways): long marks along one axis"""
    g = rng.random((py, px))
    cy = np.arange(N) * py / N
    cx = np.arange(N) * px / N
    y0 = np.floor(cy).astype(int)
    x0 = np.floor(cx).astype(int)
    fy = cy - y0
    fx = cx - x0
    fy = (fy * fy * (3 - 2 * fy))[:, None]
    fx = (fx * fx * (3 - 2 * fx))[None, :]
    y1 = (y0 + 1) % py
    x1 = (x0 + 1) % px
    a = g[np.ix_(y0 % py, x0 % px)]
    b = g[np.ix_(y0 % py, x1)]
    c = g[np.ix_(y1, x0 % px)]
    d = g[np.ix_(y1, x1)]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def worley(points):
    """for each pixel: distance to the nearest and second nearest point, and the nearest's index (wrapping)"""
    ys, xs = np.mgrid[0:N, 0:N]
    d1 = np.full((N, N), 1e9)
    d2 = np.full((N, N), 1e9)
    idx = np.zeros((N, N), dtype=int)
    for k, (py, px) in enumerate(points):
        dy = np.abs(ys - py)
        dx = np.abs(xs - px)
        dy = np.minimum(dy, N - dy)
        dx = np.minimum(dx, N - dx)
        d = np.sqrt(dx * dx + dy * dy)
        closer = d < d1
        d2 = np.where(closer, d1, np.minimum(d2, d))
        idx = np.where(closer, k, idx)
        d1 = np.where(closer, d, d1)
    return d1, d2, idx


def jittered_points(cells, rng, jitter=0.8):
    s = N / cells
    pts = []
    for j in range(cells):
        for i in range(cells):
            pts.append(((j + 0.5 + (rng.random() - 0.5) * jitter) * s, (i + 0.5 + (rng.random() - 0.5) * jitter) * s))
    return pts


def mix(a, b, t):
    t = np.asarray(t)[..., None] if np.ndim(t) else t
    return np.asarray(a, float) * (1 - t) + np.asarray(b, float) * t


def colour(base, shade):
    """base RGB times a per-pixel shade field"""
    return np.clip(np.asarray(base, float)[None, None, :] * shade[..., None], 0, 255)


def stamp(img, alpha, cy, cx, shape, rgb, a=255):
    """paints a small boolean shape centred at (cy, cx), wrapping round the edges"""
    h, w = shape.shape
    for y in range(h):
        for x in range(w):
            if shape[y, x]:
                yy = int(cy - h // 2 + y) % N
                xx = int(cx - w // 2 + x) % N
                img[yy, xx] = rgb
                if alpha is not None:
                    alpha[yy, xx] = a


# ── the tiles ──
def t_grass_top(rng):
    big = fbm(rng, (2, 4), [1, 0.6])
    fine = fbm(rng, (8, 16, 32), [1, 0.7, 0.5])
    base = mix([92, 142, 54], [118, 158, 58], big)            # patches: deeper and yellower greens
    img = base * (0.86 + 0.26 * fine)[..., None]
    # blades: short strokes in lighter and darker greens, every which way
    for _ in range(420):
        y, x = rng.integers(0, N, 2)
        ln = rng.integers(2, 5)
        ang = rng.random() * math.pi
        light = rng.random() < 0.55
        c = np.array([128, 176, 70]) if light else np.array([66, 108, 40])
        c = c * (0.9 + rng.random() * 0.2)
        for k in range(ln):
            yy = int(round(y + math.sin(ang) * k)) % N
            xx = int(round(x + math.cos(ang) * k)) % N
            img[yy, xx] = img[yy, xx] * 0.35 + c * 0.65
    # a few dark gaps where soil shows, and the odd clover
    for _ in range(40):
        y, x = rng.integers(0, N, 2)
        img[y, x] = img[y, x] * 0.62
    return np.clip(img, 0, 255), None


def _dirt(rng, warm=1.0):
    big = fbm(rng, (2, 4, 8), [1, 0.6, 0.4])
    fine = fbm(rng, (16, 32), [1, 0.8])
    img = colour([118 * warm, 84, 56], 0.82 + 0.22 * big + 0.12 * (fine - 0.5))
    # small stones and dark crumbs, shaded from their own middle
    d1, d2, idx = worley(jittered_points(9, rng, 1.0))
    rnd = rng.random(81)
    pebble = (d1 < 1.4) & (rnd[idx] < 0.16)
    tone = 0.75 + 0.5 * rnd[idx]
    peb_c = np.array([150, 124, 96])[None, None, :] * tone[..., None] * (1.06 - d1[..., None] * 0.12)
    img = np.where(pebble[..., None], peb_c, img)
    crumb = (d1 < 1.1) & (rnd[idx] > 0.8)
    img = np.where(crumb[..., None], img * 0.6, img)
    # a few root fibres
    for _ in range(3):
        y, x = rng.integers(0, N, 2)
        ang = rng.random() * math.pi
        for k in range(rng.integers(6, 12)):
            yy = int(y + math.sin(ang) * k + math.sin(k * 0.7) * 1.2) % N
            xx = int(x + math.cos(ang) * k) % N
            img[yy, xx] = img[yy, xx] * 0.72
    return np.clip(img, 0, 255)


def t_dirt(rng):
    return _dirt(rng), None


def t_grass_side(rng):
    img = _dirt(rng)
    # the turf: a grass band at the top with blades hanging over the dirt at different lengths (wraps left-right)
    top = t_grass_top(rng)[0]
    edge = 9 + 5 * stretched_noise(8, 1, rng)[0] + 3 * stretched_noise(32, 1, rng)[0]
    ys = np.arange(N)[:, None]
    for x in range(N):
        e = edge[x]
        if rng.random() < 0.35:
            e += rng.integers(2, 6)   # a blade hanging lower
        grass = ys[:, 0] < e
        shade = np.clip(1.0 - (ys[:, 0] / max(e, 1)) * 0.18, 0.8, 1.0)
        img[grass, x] = top[grass, x] * shade[grass, None]
        # the soil just under the turf is darker and damp
        under = (ys[:, 0] >= e) & (ys[:, 0] < e + 3)
        img[under, x] = img[under, x] * 0.78
    return np.clip(img, 0, 255), None


def t_stone(rng):
    big = fbm(rng, (2, 4, 8), [1, 0.7, 0.4])
    fine = fbm(rng, (16, 32), [1, 0.9])
    strata = stretched_noise(2, 6, rng)                 # faint bands across
    img = colour([128, 127, 124], 0.8 + 0.2 * big + 0.1 * (strata - 0.5) + 0.12 * (fine - 0.5))
    # hairline cracks along the edges of large cells, low contrast
    d1, d2, idx = worley(jittered_points(3, rng, 0.9))
    crack = ((d2 - d1) < 0.7) & (fbm(rng, (4, 8)) > 0.58)          # only here and there along the cell edges
    img = np.where(crack[..., None], img * 0.88, img)
    # mineral flecks, light and dark
    for _ in range(70):
        y, x = rng.integers(0, N, 2)
        img[y, x] = img[y, x] * (1.18 if rng.random() < 0.5 else 0.78)
    return np.clip(img, 0, 255), None


def _stones(rng, cells, base_cols, gap, gap_col, grain=0.1, round_k=0.11):
    pts = jittered_points(cells, rng, 0.95)
    d1, d2, idx = worley(pts)
    n = len(pts)
    pick = rng.integers(0, len(base_cols), n)
    tone = 0.82 + 0.3 * rng.random(n)
    cols = np.array(base_cols, float)[pick] * tone[:, None]
    fine = fbm(rng, (16, 32), [1, 0.8])
    edge = d2 - d1                                        # 0 at a boundary
    inner = np.clip(edge / (N / cells * 0.5), 0, 1)
    shade = 0.7 + 0.36 * np.power(inner, 0.6) + grain * (fine - 0.5)     # rounded: brighter in each stone's middle
    img = cols[idx] * shade[..., None]
    mortar = edge < gap
    img = np.where(mortar[..., None], np.asarray(gap_col, float)[None, None, :] * (0.85 + 0.3 * fine[..., None]), img)
    return np.clip(img, 0, 255)


def t_cobble(rng):
    return _stones(rng, 5, [[132, 130, 126], [114, 112, 108], [144, 140, 132], [106, 103, 99], [124, 118, 108]], 1.4, [70, 67, 63],
                   grain=0.14), None


def t_gravel(rng):
    return _stones(rng, 9, [[128, 124, 120], [104, 100, 98], [150, 140, 128], [92, 86, 82], [136, 120, 104]], 0.9, [62, 58, 54],
                   grain=0.06), None


def t_sand(rng):
    big = fbm(rng, (2, 4), [1, 0.5])
    fine = fbm(rng, (16, 32), [0.6, 1.0])
    ys, xs = np.mgrid[0:N, 0:N]
    ripple = np.sin(2 * math.pi * (2 * xs + 3 * ys) / N + 2.0 * value_noise(4, rng))     # wraps: whole waves per tile
    img = colour([219, 200, 150], 0.9 + 0.08 * big + 0.03 * ripple + 0.1 * (fine - 0.5))
    for _ in range(90):
        y, x = rng.integers(0, N, 2)
        r = rng.random()
        img[y, x] = img[y, x] * (0.78 if r < 0.6 else 1.12)
    return np.clip(img, 0, 255), None


def t_oak_log(rng):
    # bark: deep furrows running up the trunk, ridges between them, all wrapping top to bottom
    ridges = stretched_noise(10, 2, rng) * 0.7 + stretched_noise(20, 4, rng) * 0.3
    fine = fbm(rng, (16, 32), [1, 0.7])
    furrow = np.clip((0.42 - ridges) * 4, 0, 1)
    img = colour([104, 78, 50], 0.95 - 0.45 * furrow + 0.18 * (fine - 0.5))
    # lighter flakes on the ridge tops, and a little moss in a few furrows
    top = ridges > 0.62
    img = np.where(top[..., None], img * 1.12, img)
    moss = (furrow > 0.6) & (fbm(rng, (2, 4)) > 0.66)
    img = np.where(moss[..., None], np.array([86, 104, 52])[None, None, :] * (0.8 + 0.3 * fine[..., None]), img)
    return np.clip(img, 0, 255), None


def t_oak_log_top(rng):
    ys, xs = np.mgrid[0:N, 0:N]
    cy = cx = N / 2 - 0.5
    wob = fbm(rng, (4, 8), [1, 0.5])
    r = np.sqrt((ys - cy) ** 2 + (xs - cx) ** 2) + wob * 3.0
    rings = 0.5 + 0.5 * np.sin(r * 1.15)
    img = colour([184, 146, 96], 0.86 + 0.14 * rings - 0.1 * (r / N))
    img = np.where((rings > 0.86)[..., None], img * 0.82, img)
    # the bark round the edge, and a few cracks out from the heart
    bark = np.maximum(np.abs(ys - cy), np.abs(xs - cx)) > N / 2 - 4.5
    img = np.where(bark[..., None], t_oak_log(rng)[0], img)
    ang = np.arctan2(ys - cy, xs - cx)
    a0 = rng.random() * 2 * math.pi                          # one dry split from the heart outward
    crack = (np.abs(np.angle(np.exp(1j * (ang - a0)))) < 0.05) & (r < N * 0.38) & (r > 2)
    img = np.where(crack[..., None], img * 0.72, img)
    return np.clip(img, 0, 255), None


def t_oak_planks(rng):
    ys, xs = np.mgrid[0:N, 0:N]
    rows = 4
    h = N // rows
    plank = ys // h
    tone = 0.86 + 0.22 * rng.random(rows)
    grain = stretched_noise(2, 32, rng) * 0.6 + stretched_noise(4, 64, rng) * 0.4      # long lines along each board
    fine = fbm(rng, (16, 32), [1, 0.6])
    img = colour([178, 136, 84], (tone[plank] * (0.88 + 0.22 * grain + 0.08 * (fine - 0.5))))
    # gaps between boards, and one butt joint per board at its own place (wrapping)
    gap = (ys % h) == h - 1
    img = np.where(gap[..., None], img * 0.55, img)
    joints = rng.integers(0, N, rows)
    for r in range(rows):
        j = joints[r]
        sel = (plank == r) & ((xs == j) | (xs == (j + 1) % N))
        img = np.where((sel & (xs == j))[..., None], img * 0.6, img)
        # nails either side of the joint
        for nx in ((j - 3) % N, (j + 4) % N):
            for ny in (r * h + 3, r * h + h - 5):
                img[ny, nx] = img[ny, nx] * 0.5
    # a knot or two
    for _ in range(2):
        y, x = rng.integers(0, N, 2)
        r_ = np.sqrt(np.minimum(np.abs(ys - y), N - np.abs(ys - y)) ** 2 + np.minimum(np.abs(xs - x), N - np.abs(xs - x)) ** 2)
        img = np.where((r_ < 2.2)[..., None] & ~gap[..., None], img * 0.7, img)
    return np.clip(img, 0, 255), None


def _leaf_shapes():
    shapes = []
    for w, h in ((5, 3), (4, 3), (6, 3), (3, 5), (3, 4), (5, 4)):
        yy, xx = np.mgrid[0:h, 0:w]
        e = ((yy - (h - 1) / 2) / (h / 2)) ** 2 + ((xx - (w - 1) / 2) / (w / 2)) ** 2
        shapes.append(e <= 1.0)
    return shapes


def t_oak_leaves(rng, opaque=False):
    img = np.zeros((N, N, 3))
    alpha = np.zeros((N, N), dtype=np.uint8)
    deep = np.array([38, 70, 30])
    if opaque:
        img[:] = deep * (0.8 + 0.4 * fbm(rng, (8, 16))[..., None])
        alpha[:] = 255
    clump = fbm(rng, (2, 4), [1, 0.6])                    # leaves gather in clumps, thinner between them
    shapes = _leaf_shapes()
    for _ in range(900):
        y, x = rng.integers(0, N, 2)
        if rng.random() > 0.35 + 0.65 * clump[y, x]:
            continue
        s = shapes[rng.integers(0, len(shapes))]
        k = rng.random()
        c = np.array([60, 112, 44]) * (0.75 + 0.5 * k) + np.array([10, 8, -6]) * clump[y, x]
        stamp(img, alpha, y, x, s, c)
        # a darker vein or edge on some leaves, painted symmetric
        if rng.random() < 0.4:
            img[int(y) % N, int(x) % N] = c * 0.7
    if not opaque:
        # a few twigs show through the gaps
        for _ in range(5):
            y, x = rng.integers(0, N, 2)
            ang = rng.random() * math.pi
            for k in range(rng.integers(4, 8)):
                yy = int(y + math.sin(ang) * k) % N
                xx = int(x + math.cos(ang) * k) % N
                if alpha[yy, xx] == 0:
                    img[yy, xx] = [86, 64, 40]
                    alpha[yy, xx] = 255
    return np.clip(img, 0, 255), alpha


PAINTERS = {
    'grass_top': t_grass_top, 'grass_side': t_grass_side, 'dirt': t_dirt, 'stone': t_stone, 'cobble': t_cobble,
    'sand': t_sand, 'gravel': t_gravel, 'oak_log': t_oak_log, 'oak_log_top': t_oak_log_top,
    'oak_planks': t_oak_planks, 'oak_leaves': t_oak_leaves, 'oak_leaves_o': lambda r: t_oak_leaves(r, True),
}
# tiles that show one way up (a turf edge on top): the game must not flip these up-down
UPRIGHT = {'grass_side'}


def paint(name):
    seed = sum((i + 1) * ord(c) for i, c in enumerate(name)) * 7919 % (2 ** 31)
    rgb, alpha = PAINTERS[name](np.random.default_rng(seed))
    rgb = np.clip(np.round(rgb), 0, 255).astype(np.uint8)
    if alpha is None:
        return Image.fromarray(rgb, 'RGB').convert('RGBA')
    out = np.dstack([rgb, alpha])
    return Image.fromarray(out, 'RGBA')


def hillside(tile, name, reps=8, mirror=False):
    """the tile repeated as the game draws it: plainly (the tiles wrap, so no seam), or with every other column
    mirrored left-right and every other row up-down (mirror=True, to compare: it shows a kaleidoscope)"""
    sheet = Image.new('RGBA', (N * reps, N * reps), (90, 140, 200, 255))
    for j in range(reps):
        for i in range(reps):
            t = tile
            if mirror and i % 2:
                t = t.transpose(Image.FLIP_LEFT_RIGHT)
            if mirror and j % 2 and name not in UPRIGHT:
                t = t.transpose(Image.FLIP_TOP_BOTTOM)
            sheet.alpha_composite(t, (i * N, j * N))
    return sheet


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
    out = args[0] if args else os.path.join(root, 'godot', 'assets', 'textures', 'blocks_hd')
    only = None
    if '--only' in sys.argv:
        only = sys.argv[sys.argv.index('--only') + 1].split(',')
    os.makedirs(out, exist_ok=True)
    names = [n for n in PAINTERS if only is None or n in only]
    tiles = {}
    for n in names:
        tiles[n] = paint(n)
        tiles[n].save(os.path.join(out, n + '.png'))
    # previews: each tile large, then a small hillside of each
    big = 3
    prev = Image.new('RGBA', (len(names) * (N * big + 8) + 8, N * big + 16), (52, 52, 52, 255))
    for k, n in enumerate(names):
        prev.alpha_composite(tiles[n].resize((N * big, N * big), Image.NEAREST), (8 + k * (N * big + 8), 8))
    prev.save(os.path.join(out, '_preview.png'))
    reps = 4
    hs = Image.new('RGBA', (len(names) * (N * reps + 8) + 8, N * reps + 16), (52, 52, 52, 255))
    for k, n in enumerate(names):
        hs.alpha_composite(hillside(tiles[n], n, reps), (8 + k * (N * reps + 8), 8))
    hs.save(os.path.join(out, '_hillside.png'))
    hm = Image.new('RGBA', hs.size, (52, 52, 52, 255))
    for k, n in enumerate(names):
        hm.alpha_composite(hillside(tiles[n], n, reps, mirror=True), (8 + k * (N * reps + 8), 8))
    hm.save(os.path.join(out, '_hillside_mirrored.png'))
    print('wrote %d tiles to %s' % (len(names), out))


if __name__ == '__main__':
    main()
