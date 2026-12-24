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


def worley(points, ay=1.0):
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
        d = np.sqrt(dx * dx + (dy * ay) ** 2)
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
    """turf hanging about half way down the side, unevenly, so a slope of steps reads as grass from afar, not as
    green and brown stripes (Mike's finding from the menu valleys): long clumps, short bites, a few lone blades"""
    img = _dirt(rng)
    top = t_grass_top(rng)[0]
    S = N / 64.0                                          # sizes are for 64 px; the Realistic set paints at 128
    edge = (29 + 9 * (stretched_noise(4, 1, rng)[0] - 0.5) * 2 + 6 * (stretched_noise(16, 1, rng)[0] - 0.5) * 2) * S
    # a few long clumps hanging well down, wrapping left-right
    for _ in range(4):
        cx = rng.integers(0, N)
        w = int(rng.integers(4, 10) * S)
        drop = rng.integers(8, 16) * S
        for dx in range(-w, w + 1):
            k = 1 - (dx / (w + 0.5)) ** 2
            edge[(cx + dx) % N] += drop * k
    edge = np.clip(edge, 14 * S, 50 * S)
    ys = np.arange(N)
    for x in range(N):
        e = edge[x] + (rng.integers(1, 4) * S if rng.random() < 0.4 else 0)
        grass = ys < e
        shade = np.clip(1.0 - (ys / max(e, 1)) * 0.22, 0.76, 1.0)          # the turf darkens toward its tips
        img[grass, x] = top[grass, x] * shade[grass, None]
        if rng.random() < 0.18:                                           # a lone blade below the turf
            L = int(rng.integers(2, 6) * S)
            sel = (ys >= e) & (ys < e + L)
            img[sel, x] = top[sel, x] * 0.74
            e = e + L
        under = (ys >= e) & (ys < e + 3 * S)                              # damp soil just under the turf
        img[under, x] = img[under, x] * 0.76
    return np.clip(img, 0, 255), None


def t_stone(rng, cracks=True):
    """grey rock with enough grain to read as stone by torchlight (Mike, Dec 24: the first try read as clay in caves)"""
    big = fbm(rng, (2, 4, 8), [1, 0.7, 0.4])
    mid = fbm(rng, (8, 16), [1, 0.7])
    fine = fbm(rng, (16, 32), [1, 0.9])
    strata = stretched_noise(2, 6, rng)                 # faint bands across
    img = colour([128, 127, 124], 0.74 + 0.3 * big + 0.12 * (strata - 0.5) + 0.2 * (mid - 0.5) + 0.22 * (fine - 0.5))
    # cracks along the edges of large and small cells, here and there
    d1, d2, idx = worley(jittered_points(3, rng, 0.9))
    crack = ((d2 - d1) < 0.9) & (fbm(rng, (4, 8)) > 0.5) & cracks    # off for the Realistic set: one crack per block repeats
    img = np.where(crack[..., None], img * 0.72, img)
    e1, e2, _ = worley(jittered_points(6, rng, 0.9))
    chip = ((e2 - e1) < 0.6) & (fbm(rng, (8, 16)) > 0.6) & cracks
    img = np.where(chip[..., None], img * 0.84, img)
    # pits and pale flecks
    for _ in range(140):
        y, x = rng.integers(0, N, 2)
        img[y, x] = img[y, x] * (1.22 if rng.random() < 0.5 else 0.68)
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


def t_oak_log(rng, base=(104, 78, 50), moss=True):
    # bark: deep furrows running up the trunk, ridges between them, all wrapping top to bottom
    ridges = stretched_noise(10, 2, rng) * 0.7 + stretched_noise(20, 4, rng) * 0.3
    fine = fbm(rng, (16, 32), [1, 0.7])
    furrow = np.clip((0.42 - ridges) * 4, 0, 1)
    img = colour(list(base), 0.95 - 0.45 * furrow + 0.18 * (fine - 0.5))
    # lighter flakes on the ridge tops, and a little moss in a few furrows
    top = ridges > 0.62
    img = np.where(top[..., None], img * 1.12, img)
    moss = (furrow > 0.6) & (fbm(rng, (2, 4)) > (0.66 if moss else 9))
    img = np.where(moss[..., None], np.array([86, 104, 52])[None, None, :] * (0.8 + 0.3 * fine[..., None]), img)
    return np.clip(img, 0, 255), None


def t_oak_log_top(rng, wood=(184, 146, 96), bark_fn=None):
    ys, xs = np.mgrid[0:N, 0:N]
    cy = cx = N / 2 - 0.5
    wob = fbm(rng, (4, 8), [1, 0.5])
    S = N / 64.0
    r = (np.sqrt((ys - cy) ** 2 + (xs - cx) ** 2) + wob * 3.0 * S) / S
    rings = 0.5 + 0.5 * np.sin(r * 1.15)
    img = colour(list(wood), 0.86 + 0.14 * rings - 0.1 * (r / N))
    img = np.where((rings > 0.86)[..., None], img * 0.82, img)
    # the bark round the edge, and a few cracks out from the heart
    bark = np.maximum(np.abs(ys - cy), np.abs(xs - cx)) > N / 2 - 4.5 * S
    img = np.where(bark[..., None], (bark_fn or t_oak_log)(rng)[0], img)
    ang = np.arctan2(ys - cy, xs - cx)
    a0 = rng.random() * 2 * math.pi                          # one dry split from the heart outward
    crack = (np.abs(np.angle(np.exp(1j * (ang - a0)))) < 0.05) & (r < 64 * 0.38) & (r > 2)
    img = np.where(crack[..., None], img * 0.72, img)
    return np.clip(img, 0, 255), None


def t_oak_planks(rng, base=(178, 136, 84)):
    ys, xs = np.mgrid[0:N, 0:N]
    rows = 4
    h = N // rows
    plank = ys // h
    tone = 0.86 + 0.22 * rng.random(rows)
    grain = stretched_noise(2, 32, rng) * 0.6 + stretched_noise(4, 64, rng) * 0.4      # long lines along each board
    fine = fbm(rng, (16, 32), [1, 0.6])
    img = colour(list(base), (tone[plank] * (0.88 + 0.22 * grain + 0.08 * (fine - 0.5))))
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


def t_oak_leaves(rng, opaque=False, leaf=(60, 112, 44), deep=(38, 70, 30), needles=False):
    img = np.zeros((N, N, 3))
    alpha = np.zeros((N, N), dtype=np.uint8)
    deep = np.array(deep)
    if opaque:
        img[:] = deep * (0.8 + 0.4 * fbm(rng, (8, 16))[..., None])
        alpha[:] = 255
    clump = fbm(rng, (2, 4), [1, 0.6])                    # leaves gather in clumps, thinner between them
    shapes = _leaf_shapes()
    needle_shapes = [np.ones((1, 5), bool), np.ones((5, 1), bool), np.eye(4, dtype=bool), np.fliplr(np.eye(4, dtype=bool))]
    for _ in range(900):
        y, x = rng.integers(0, N, 2)
        if rng.random() > 0.35 + 0.65 * clump[y, x]:
            continue
        s = shapes[rng.integers(0, len(shapes))] if not needles else needle_shapes[rng.integers(0, len(needle_shapes))]
        k = rng.random()
        c = np.array(leaf) * (0.75 + 0.5 * k) + np.array([10, 8, -6]) * clump[y, x]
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


def t_birch_log(rng):
    # pale bark with dark horizontal marks that wrap top to bottom, peeling a little
    fine = fbm(rng, (8, 16, 32), [0.6, 1, 0.6])
    img = colour([214, 210, 198], 0.9 + 0.14 * (fine - 0.5))
    ys, xs = np.mgrid[0:N, 0:N]
    S = N / 64.0
    for _ in range(14):
        y, x = rng.integers(0, N, 2)
        w = rng.integers(4, 14) * S
        h = rng.integers(1, 3) * S
        dy = np.minimum(np.abs(ys - y), N - np.abs(ys - y))
        dx = np.minimum(np.abs(xs - x), N - np.abs(xs - x))
        mark = (dy < h) & (dx < w / 2) & (fbm(rng, (8, 16)) > 0.3)
        img = np.where(mark[..., None], np.array([46, 42, 38])[None, None, :] * (0.9 + 0.3 * fine[..., None]), img)
    peel = stretched_noise(16, 4, rng) > 0.72
    img = np.where(peel[..., None], img * np.array([1.0, 0.92, 0.8]), img)
    return np.clip(img, 0, 255), None


def t_pine_log(rng):
    # dark, scaly bark: plates between deep cracks
    pts = jittered_points(6, rng, 0.9)
    d1, d2, idx = worley(pts, ay=0.45)                       # plates taller than they are wide
    fine = fbm(rng, (16, 32), [1, 0.7])
    rnd = rng.random(len(pts))
    edge = d2 - d1
    img = colour([84, 58, 40], (0.78 + 0.25 * rnd[idx]) * (0.8 + 0.25 * np.clip(edge / 4, 0, 1)) + 0.1 * (fine - 0.5))
    img = np.where((edge < 1.0)[..., None], img * 0.55, img)
    return np.clip(img, 0, 255), None


def t_snow(rng):
    fine = fbm(rng, (4, 8, 16, 32), [0.6, 0.6, 0.8, 1])
    img = colour([238, 242, 248], 0.94 + 0.08 * (fine - 0.5))
    for _ in range(60):
        y, x = rng.integers(0, N, 2)
        img[y, x] = np.minimum(img[y, x] * 1.06 + 6, 255)        # sparkle
    return np.clip(img, 0, 255), None


def t_snow_side(rng):
    img = _dirt(rng)
    snow = t_snow(rng)[0]
    S = N / 64.0
    edge = (12 + 4 * stretched_noise(8, 1, rng)[0] + 2 * stretched_noise(32, 1, rng)[0]) * S
    ys = np.arange(N)
    for x in range(N):
        e = edge[x] + (rng.integers(2, 5) * S if rng.random() < 0.2 else 0)
        on = ys < e
        img[on, x] = snow[on, x]
        under = (ys >= e) & (ys < e + 2 * S)
        img[under, x] = img[under, x] * 0.75
    return np.clip(img, 0, 255), None


def _ore(rng, ore_cols, size=(2.2, 3.6), count=8, cracks=True):
    """clear nuggets that stand out by torchlight: a dark seat, a bright face and a glint (Mike: the first try was too faint)"""
    img = t_stone(rng, cracks)[0]
    S = N / 64.0
    ys, xs = np.mgrid[0:N, 0:N]
    for _ in range(count):
        cy, cx = rng.integers(0, N, 2)
        for _k in range(rng.integers(3, 6)):                       # each vein is a little cluster of nuggets
            y = cy + rng.normal(0, 3.2) * S
            x = cx + rng.normal(0, 3.2) * S
            r = (size[0] + rng.random() * (size[1] - size[0])) * S
            dy = np.minimum(np.abs(ys - y), N - np.abs(ys - y))
            dx = np.minimum(np.abs(xs - x), N - np.abs(xs - x))
            d = np.sqrt(dx * dx + dy * dy)
            col = np.array(ore_cols[rng.integers(0, len(ore_cols))], float)
            nug = d < r
            img = np.where((d < r + 1.2 * S)[..., None] & ~nug[..., None], img * 0.55, img)    # a dark rim seats it in the rock
            img = np.where(nug[..., None], col[None, None, :] * (1.2 - 0.4 * (d / r))[..., None], img)
            gy, gx = int(round(y - r * 0.4)) % N, int(round(x - r * 0.35)) % N     # one glint, upper left of the nugget
            img[gy, gx] = np.minimum(col * 1.5 + 50, 255)
    return np.clip(img, 0, 255), None


def _bricks(rng, base, mortar, rows=8, per=2, rough=0.14):
    ys, xs = np.mgrid[0:N, 0:N]
    h = N // rows
    w = N // per
    row = ys // h
    off = (row % 2) * (w // 2)
    col = ((xs + off) // w) % per
    cell = row * per + col
    tone = 0.84 + 0.26 * rng.random(rows * per)
    fine = fbm(rng, (16, 32), [1, 0.8])
    chips = fbm(rng, (8, 16)) > 0.72
    img = colour(base, tone[cell] * (0.92 + rough * (fine - 0.5)))
    img = np.where(chips[..., None], img * 0.86, img)
    gap = ((ys % h) == h - 1) | (((xs + off) % w) == w - 1)
    img = np.where(gap[..., None], np.asarray(mortar, float)[None, None, :] * (0.9 + 0.2 * fine[..., None]), img)
    return np.clip(img, 0, 255)


def t_bricks(rng):
    return _bricks(rng, [158, 82, 62], [176, 166, 150], rows=8, per=4), None


def t_stonebrick(rng):
    return _bricks(rng, [124, 122, 118], [80, 78, 74], rows=4, per=2, rough=0.2), None


def t_mossy_cobble(rng):
    img = t_cobble(rng)[0]
    moss = fbm(rng, (2, 4, 8), [1, 0.6, 0.4])
    fine = fbm(rng, (16, 32), [1, 0.8])
    img = np.where((moss > 0.56)[..., None], np.array([78, 112, 52])[None, None, :] * (0.78 + 0.4 * fine[..., None]), img)
    return np.clip(img, 0, 255), None


def t_path_top(rng):
    img = _dirt(rng, warm=1.05) * 1.06
    fine = fbm(rng, (4, 8), [1, 0.6])
    ys, xs = np.mgrid[0:N, 0:N]
    img = img * (0.95 + 0.06 * np.sin(2 * math.pi * xs / N * 2 + fine * 3))[..., None]   # trodden smooth
    tufts = fbm(rng, (8, 16)) > 0.74
    img = np.where(tufts[..., None], np.array([96, 132, 56])[None, None, :] * (0.85 + 0.3 * fine[..., None]), img)
    return np.clip(img, 0, 255), None


def t_sandstone_top(rng):
    return np.clip(t_sand(rng)[0] * np.array([0.96, 0.93, 0.86]), 0, 255), None


def t_sandstone_side(rng):
    ys, xs = np.mgrid[0:N, 0:N]
    bands = stretched_noise(1, 8, rng) * 0.6 + stretched_noise(2, 16, rng) * 0.4      # layers laid down over time
    fine = fbm(rng, (16, 32), [1, 0.8])
    img = colour([206, 182, 128], 0.84 + 0.2 * bands + 0.1 * (fine - 0.5))
    img = np.where(((ys % 21) == 20)[..., None], img * 0.82, img)
    return np.clip(img, 0, 255), None


def t_clay(rng):
    fine = fbm(rng, (4, 8, 16), [0.6, 0.8, 1])
    return np.clip(colour([152, 158, 172], 0.9 + 0.12 * (fine - 0.5)), 0, 255), None


def t_glass(rng):
    img = np.zeros((N, N, 3)) + np.array([206, 226, 232])
    alpha = np.full((N, N), 34, dtype=np.uint8)                  # mostly clear
    frame = np.zeros((N, N), bool)
    frame[:2, :] = True
    frame[-2:, :] = True
    frame[:, :2] = True
    frame[:, -2:] = True
    img[frame] = [232, 240, 244]
    alpha[frame] = 220
    for k in range(3):                                           # two soft streaks of reflection
        for i in range(N):
            for o in (10 + k, 30 + k):
                y = (i + o) % N
                if 2 < i < N - 3 and 2 < y < N - 3:
                    alpha[y, i] = max(alpha[y, i], 70 - k * 15)
                    img[y, i] = [244, 250, 252]
    return img, alpha


def t_ice(rng):
    fine = fbm(rng, (4, 8, 16), [1, 0.7, 0.5])
    d1, d2, idx = worley(jittered_points(3, rng, 0.9))
    img = colour([168, 204, 236], 0.88 + 0.16 * fine)
    img = np.where(((d2 - d1) < 0.8)[..., None], np.minimum(img * 1.12 + 12, 255), img)     # pale fracture lines
    return np.clip(img, 0, 255), None


def t_bedrock(rng):
    return _stones(rng, 6, [[66, 64, 62], [42, 40, 40], [84, 80, 76], [30, 30, 32]], 1.2, [20, 20, 22], grain=0.2), None



# ── crafted blocks (batch 3): faces that have a right way up, framed, made by hand ──
def _frame(w):
    ys, xs = np.mgrid[0:N, 0:N]
    return (ys < w) | (ys >= N - w) | (xs < w) | (xs >= N - w)


def _bevel(mask_w, k=0.12):
    """soft rounding inward from a frame edge, the same on every side (no lit corner)"""
    ys, xs = np.mgrid[0:N, 0:N]
    d = np.minimum(np.minimum(ys, N - 1 - ys), np.minimum(xs, N - 1 - xs)).astype(float)
    return 1.0 - k * np.clip(1 - d / max(mask_w, 1), 0, 1)


def _boards_v(rng, base, cols=4, gap_k=0.55):
    """upright boards, for doors, chest sides and the table's legs"""
    ys, xs = np.mgrid[0:N, 0:N]
    w = N / cols
    board = np.minimum((xs // w).astype(int), cols - 1)
    tone = 0.86 + 0.2 * rng.random(cols)
    grain = stretched_noise(32, 2, rng) * 0.6 + stretched_noise(64, 4, rng) * 0.4
    fine = fbm(rng, (16, 32), [1, 0.6])
    img = colour(base, tone[board] * (0.88 + 0.22 * grain + 0.08 * (fine - 0.5)))
    gap = (np.floor((xs + 1) / w) != np.floor(xs / w)) & (xs < N - 1)
    return np.where(gap[..., None], img * gap_k, img), gap


def _iron(img, mask, fine, base=(92, 92, 96)):
    return np.where(mask[..., None], np.asarray(base, float)[None, None, :] * (0.85 + 0.3 * fine[..., None]), img)


def _rivets(img, pts, col=(150, 150, 156)):
    for (y, x) in pts:
        img[y % N, x % N] = col
        img[(y + 1) % N, x % N] = np.asarray(col) * 0.6
    return img


def t_table_top(rng):
    img = t_oak_planks(rng, (168, 126, 76))[0]
    fr = _frame(4)
    fine = fbm(rng, (16, 32), [1, 0.6])
    img = np.where(fr[..., None], np.array([112, 80, 48])[None, None, :] * (0.85 + 0.25 * fine[..., None]), img)
    ys, xs = np.mgrid[0:N, 0:N]
    grid = (((xs - 4) % 14 == 13) | ((ys - 4) % 14 == 13)) & ~fr & (xs > 4) & (xs < N - 5) & (ys > 4) & (ys < N - 5)
    img = np.where(grid[..., None], img * 0.62, img)                        # the worn working grid
    wear = fbm(rng, (4, 8), [1, 0.6])
    img = np.where(((wear > 0.6) & ~fr)[..., None], img * 1.08, img)        # rubbed paler where hands go
    return np.clip(img * _bevel(4)[..., None], 0, 255), None


def _table_side(rng, tools):
    ys, xs = np.mgrid[0:N, 0:N]
    img = t_oak_planks(rng, (150, 110, 66))[0]
    fine = fbm(rng, (16, 32), [1, 0.6])
    top = ys < 12
    img = np.where(top[..., None], np.array([116, 82, 50])[None, None, :] * (0.85 + 0.25 * fine[..., None]), img)
    img[11, :] = img[11, :] * 0.5
    legs = ((xs < 8) | (xs >= N - 8)) & ~top
    img = np.where(legs[..., None], np.array([104, 74, 44])[None, None, :] * (0.82 + 0.3 * fine[..., None]), img)
    img[:, 7] = img[:, 7] * 0.6
    img[:, N - 8] = img[:, N - 8] * 0.6
    if tools:     # a saw and a hammer hung on pegs
        for x in range(16, 40):
            for y in range(20, 27):
                if y - 20 < (x - 16) * 0.3 + 1:
                    img[y, x] = [176, 180, 186] if y < 26 else [120, 124, 130]
            if x % 2 == 0:
                img[26, x] = [96, 98, 104]
        img[20:28, 12:17] = [118, 72, 40]
        for y in range(34, 54):
            img[y, 46:49] = [112, 76, 44]
        img[32:37, 42:53] = [110, 112, 120]
        img[32, 42:53] = [150, 152, 160]
        for (y, x) in ((19, 30), (31, 47)):
            img[y, x] = [60, 44, 28]
    return np.clip(img, 0, 255), None


def t_furnace_side(rng):
    img = _bricks(rng, [118, 116, 112], [70, 68, 64], rows=4, per=2, rough=0.22)
    soot = fbm(rng, (2, 4), [1, 0.5])
    return np.clip(img * (0.92 + 0.1 * soot[..., None]), 0, 255), None


def t_furnace_top(rng):
    img = t_furnace_side(rng)[0]
    ys, xs = np.mgrid[0:N, 0:N]
    r = np.hypot(ys - 31.5, xs - 31.5)
    plate = r < 14
    fine = fbm(rng, (16, 32), [1, 0.6])
    img = _iron(img, plate, fine, (70, 70, 74))
    vent = plate & (((ys - 18) % 6) < 2) & (np.abs(xs - 31.5) < 9)
    img = np.where(vent[..., None], np.array([22, 20, 20])[None, None, :], img)
    ring = (r >= 13) & (r < 14.5)
    img = np.where(ring[..., None], img * 0.6, img)
    return np.clip(img, 0, 255), None


def _furnace_front(rng, lit):
    img = t_furnace_side(rng)[0]
    ys, xs = np.mgrid[0:N, 0:N]
    cx = 31.5
    arch = ((np.abs(xs - cx) < 16) & (ys > 30) & (ys < 54)) | (np.hypot(xs - cx, ys - 30) < 16) & (ys <= 30) & (ys > 18)
    rim = (((np.abs(xs - cx) < 19) & (ys > 30) & (ys < 57)) | ((np.hypot(xs - cx, ys - 30) < 19) & (ys <= 30) & (ys > 14))) & ~arch
    fine = fbm(rng, (16, 32), [1, 0.6])
    img = np.where(rim[..., None], np.array([150, 146, 138])[None, None, :] * (0.85 + 0.25 * fine[..., None]), img)
    inside = np.array([20, 18, 18], float)[None, None, :] * (0.8 + 0.4 * fine[..., None])
    img = np.where(arch[..., None], inside, img)
    # grate bars across the opening
    bars = arch & (((xs - 18) % 7) < 2) & (ys > 38)
    img = np.where(bars[..., None], np.array([58, 56, 58])[None, None, :], img)
    if lit:
        h = np.clip((ys - 18) / 30.0, 0, 1) ** 0.7
        flick = fbm(rng, (4, 8, 16), [1, 0.7, 0.5])
        fire = arch & (flick * h > 0.2)
        hot = mix([226, 92, 24], [255, 214, 96], np.clip((flick * h - 0.2) * 2.2, 0, 1))
        img = np.where(fire[..., None], hot, img)
        embers = arch & (ys > 48) & (fine > 0.5)
        img = np.where(embers[..., None], np.array([255, 150, 40])[None, None, :] * (0.8 + 0.3 * fine[..., None]), img)
        glow = rim & (ys > 26)
        img = np.where(glow[..., None], img * np.array([1.18, 1.02, 0.9])[None, None, :], img)
    return np.clip(img, 0, 255), None


CHEST_WOOD = (150, 104, 56)


def _chest(rng, face):
    ys, xs = np.mgrid[0:N, 0:N]
    if face == 'top':
        img = t_oak_planks(rng, CHEST_WOOD)[0]
    else:
        img, _ = _boards_v(rng, CHEST_WOOD, cols=1)
        rows = 5
        h = N // rows
        tone = 0.88 + 0.18 * rng.random(rows)
        img = img * tone[np.minimum(ys // h, rows - 1)][..., None]
        img = np.where(((ys % h) == h - 1)[..., None], img * 0.6, img)
    fine = fbm(rng, (16, 32), [1, 0.6])
    bands = _frame(5)
    if face != 'top':
        bands = bands | ((ys >= 22) & (ys < 26))                      # the lid's iron edge
    img = _iron(img, bands, fine)
    corners = ((xs < 12) | (xs >= N - 12)) & ((ys < 12) | (ys >= N - 12))
    img = _iron(img, corners & bands | corners & (np.minimum(np.minimum(xs, N - 1 - xs), np.minimum(ys, N - 1 - ys)) < 9), fine, (108, 108, 114))
    pts = [(2, 2), (2, N - 3), (N - 3, 2), (N - 3, N - 3), (2, 31), (N - 3, 31), (31, 2), (31, N - 3)]
    img = _rivets(img, pts)
    if face == 'front':
        lat = (np.abs(xs - 31.5) < 5) & (ys >= 18) & (ys < 34)
        img = np.where(lat[..., None], np.array([196, 168, 92])[None, None, :] * (0.8 + 0.3 * fine[..., None]), img)
        img[27:30, 30:34] = [40, 34, 26]                              # the keyhole
        img[30, 31:33] = [40, 34, 26]
    return np.clip(img * _bevel(5, 0.08)[..., None], 0, 255), None


def t_bookshelf(rng):
    ys, xs = np.mgrid[0:N, 0:N]
    img = t_oak_planks(rng, (160, 118, 70))[0]
    fine = fbm(rng, (16, 32), [1, 0.6])
    spines = [(132, 48, 40), (58, 86, 130), (64, 108, 60), (150, 120, 60), (96, 58, 104), (176, 160, 130), (48, 48, 52)]
    for top, bot in ((6, 28), (36, 58)):
        img[bot:bot + 5, :] = img[bot:bot + 5, :] * 0.8
        img[top - 1, :] = img[top - 1, :] * 0.55
        x = 2
        while x < N - 2:
            w = int(rng.integers(3, 7))
            hgt = int(rng.integers(bot - top - 8, bot - top))
            if rng.random() < 0.1:                                   # a gap, then a leaning book
                x += w
                continue
            c = np.asarray(spines[int(rng.integers(0, len(spines)))], float) * (0.85 + 0.25 * rng.random())
            x2 = min(x + w, N - 2)
            for yy in range(bot - hgt, bot):
                for xx in range(x, x2):
                    edge = (xx == x) or (xx == x2 - 1)
                    img[yy, xx] = c * (0.7 if edge else 0.92 + 0.12 * fine[yy, xx])
            band = bot - hgt + max(2, hgt // 4)                       # gilt band on the spine
            if rng.random() < 0.6:
                img[band, x + 1:x2 - 1] = [208, 180, 96]
            x = x2 + (1 if rng.random() < 0.3 else 0)
    img[:, :2] = img[:, :2] * 0.6
    img[:, N - 2:] = img[:, N - 2:] * 0.6
    return np.clip(img, 0, 255), None


def t_hay_side(rng):
    ys, xs = np.mgrid[0:N, 0:N]
    straw = stretched_noise(64, 2, rng) * 0.6 + stretched_noise(32, 4, rng) * 0.4
    fine = fbm(rng, (16, 32), [1, 0.8])
    img = colour([206, 168, 62], 0.76 + 0.34 * straw + 0.08 * (fine - 0.5))
    stray = (fine > 0.74) & (straw > 0.6)
    img = np.where(stray[..., None], img * 1.12, img)
    for y0 in (12, 48):                                             # two twine bands, wrapping round the bale
        band = (np.abs(ys - y0) < 3)
        twist = ((xs + ys) % 4) < 2
        img = np.where(band[..., None], np.array([126, 72, 34])[None, None, :] * np.where(twist, 1.0, 0.8)[..., None], img)
    return np.clip(img, 0, 255), None


def t_hay_top(rng):
    ys, xs = np.mgrid[0:N, 0:N]
    fine = fbm(rng, (8, 16, 32), [0.6, 1, 0.8])
    r = np.hypot(ys - 31.5, xs - 31.5)
    a = np.arctan2(ys - 31.5, xs - 31.5)
    swirl = 0.5 + 0.5 * np.sin(r * 0.9 + a * 2 + fine * 4)
    img = colour([200, 160, 58], 0.8 + 0.1 * swirl + 0.2 * (fine - 0.5))
    ends = fine > 0.7                                               # cut straw ends
    img = np.where(ends[..., None], img * 0.78, img)
    for x0 in (12, 48):
        band = (np.abs(xs - x0) < 3)
        img = np.where(band[..., None], np.array([126, 72, 34])[None, None, :] * (0.85 + 0.2 * fine[..., None]), img)
    return np.clip(img, 0, 255), None


def _wool(rng, base):
    ys, xs = np.mgrid[0:N, 0:N]
    fine = fbm(rng, (16, 32), [1, 0.9])
    tufts = worley(jittered_points(10, rng, 0.9))[0] / (N / 10.0)
    knit = 0.5 + 0.5 * np.sin(xs * 2 * np.pi / 4 + np.sin(ys * 2 * np.pi / 8) * 1.6)
    shade = 0.8 + 0.12 * (1 - np.clip(tufts * 1.4, 0, 1)) + 0.05 * knit + 0.08 * (fine - 0.5)
    return np.clip(colour(base, shade), 0, 255), None


def t_ladder(rng):
    ys, xs = np.mgrid[0:N, 0:N]
    img = np.zeros((N, N, 3))
    alpha = np.zeros((N, N), np.uint8)
    wood = (150, 108, 62)
    grain = stretched_noise(32, 2, rng)
    fine = fbm(rng, (16, 32), [1, 0.6])
    rails = (np.abs(xs - 9.5) < 4) | (np.abs(xs - 54.5) < 4)
    rungs = ((ys % 16) >= 6) & ((ys % 16) < 10) & (xs > 9) & (xs < 55)
    wood_px = colour(wood, 0.84 + 0.2 * grain + 0.08 * (fine - 0.5))
    rung_px = colour((166, 122, 72), 0.86 + 0.2 * stretched_noise(2, 32, rng))
    img = np.where(rails[..., None], wood_px, img)
    img = np.where((rungs & ~rails)[..., None], rung_px, img)
    img = np.where(((rungs & ~rails) & (((ys % 16) == 9)))[..., None], img * 0.7, img)
    rope = rails & rungs & (((xs + ys) % 3) == 0)
    img = np.where(rope[..., None], np.array([196, 176, 130])[None, None, :], img)
    for x0 in (5, 13, 50, 58):
        img[:, x0] = img[:, x0] * 0.7
    alpha[rails | rungs] = 255
    return np.clip(img, 0, 255), alpha


def _door(rng, top):
    ys, xs = np.mgrid[0:N, 0:N]
    img, gap = _boards_v(rng, (152, 108, 62), cols=3)
    fine = fbm(rng, (16, 32), [1, 0.6])
    frame = _frame(5)
    img = np.where(frame[..., None], np.array([118, 82, 48])[None, None, :] * (0.85 + 0.25 * fine[..., None]), img)
    alpha = np.full((N, N), 255, np.uint8)
    if top:
        win = (xs > 12) & (xs < 51) & (ys > 10) & (ys < 44)
        cross = win & ((np.abs(xs - 31.5) < 2) | (np.abs(ys - 27) < 2))
        pane = win & ~cross
        img = np.where(pane[..., None], np.array([196, 220, 228])[None, None, :], img)
        alpha[pane] = 70
        img = np.where(cross[..., None], np.array([118, 82, 48])[None, None, :], img)
        img[10, 12:52] = img[10, 12:52] * 0.6
        img[44, 12:52] = img[44, 12:52] * 0.6
        hinge_y = (50, 56)
    else:
        brace = (np.abs((ys - 8) - (xs - 6) * (48 / 52.0)) < 3) & ~frame       # a diagonal brace
        img = np.where(brace[..., None], img * 0.82, img)
        hinge_y = (8, 14)
        r = np.hypot(ys - 26, xs - 50)                                        # ring handle
        ring = (r > 3) & (r < 5.2)
        img = _iron(img, ring, fine, (80, 80, 86))
        img[24:28, 48:52] = [60, 60, 64]
    hinge = (ys >= hinge_y[0]) & (ys < hinge_y[1]) & (xs < 26)
    img = _iron(img, hinge, fine)
    img = _rivets(img, [(hinge_y[0] + 2, 8), (hinge_y[0] + 2, 18)])
    return np.clip(img, 0, 255), alpha


# ── batch 4: the Emberdeep, the Skyreach, metal blocks, farmland, cactus ──
def _wrapd(ys, xs, y, x):
    dy = np.minimum(np.abs(ys - y), N - np.abs(ys - y))
    dx = np.minimum(np.abs(xs - x), N - np.abs(xs - x))
    return np.sqrt(dx * dx + dy * dy)


def t_ashstone(rng):
    big = fbm(rng, (2, 4, 8), [1, 0.7, 0.4])
    fine = fbm(rng, (16, 32), [1, 0.9])
    img = colour([86, 66, 62], 0.76 + 0.3 * big + 0.14 * (fine - 0.5))
    d1, d2, idx = worley(jittered_points(4, rng, 0.9))
    vein = (d2 - d1) < 0.9 * N / 64.0
    glow = vein & (fbm(rng, (4, 8)) > 0.6)                     # a few cracks still hot inside
    img = np.where(vein[..., None], img * 0.62, img)
    img = np.where(glow[..., None], np.array([196, 70, 30])[None, None, :] * (0.8 + 0.3 * fine[..., None]), img)
    return np.clip(img, 0, 255), None


def t_cinder(rng):
    img = _stones(rng, 7, [[78, 54, 48], [64, 44, 40], [92, 62, 52]], 1.1, [30, 22, 20], grain=0.24, round_k=0.14)
    pores = fbm(rng, (32,), [1]) > 0.7                         # little gas holes
    return np.clip(np.where(pores[..., None], img * 0.55, img), 0, 255), None


def t_ember_ore(rng):
    img = t_ashstone(rng)[0]
    ys, xs = np.mgrid[0:N, 0:N]
    for _ in range(6):
        cy, cx = rng.integers(0, N, 2)
        for _k in range(rng.integers(2, 5)):
            d = _wrapd(ys, xs, cy + rng.normal(0, 3), cx + rng.normal(0, 3))
            r = 1.6 + rng.random() * 1.8
            img = np.where(((d < r + 2.4) & (d >= r))[..., None], img * np.array([1.25, 0.95, 0.8])[None, None, :], img)  # warm halo
            img = np.where((d < r)[..., None], mix([255, 222, 110], [232, 96, 22], np.clip(d / r, 0, 1)), img)
    return np.clip(img, 0, 255), None


def t_basalt_side(rng):
    ys, xs = np.mgrid[0:N, 0:N]
    S = N / 64.0
    wob = stretched_noise(1, 8, rng) * 4 * S
    col = ((xs + wob) // (8 * S)).astype(int) % 8
    tone = 0.76 + 0.22 * rng.random(8)
    fine = fbm(rng, (16, 32), [1, 0.8])
    run = stretched_noise(16, 2, rng)
    img = colour([60, 60, 66], tone[col] * (0.9 + 0.14 * run + 0.1 * (fine - 0.5)))
    seam = ((xs + wob) % (8 * S)) < S
    img = np.where(seam[..., None], img * 0.55, img)
    pores = (fbm(rng, (32,), [1]) > 0.72)
    return np.clip(np.where(pores[..., None], img * 0.7, img), 0, 255), None


def t_basalt_top(rng):
    return _stones(rng, 6, [[64, 64, 70], [56, 56, 62], [70, 68, 74]], 1.3, [30, 30, 34], grain=0.18), None


def t_charwood(rng):
    img = t_oak_log(rng, (46, 36, 32), moss=False)[0]
    ys, xs = np.mgrid[0:N, 0:N]
    cracks = stretched_noise(16, 2, rng)
    hot = (cracks > 0.72) & (fbm(rng, (8, 16)) > 0.55)
    flick = fbm(rng, (8, 16), [1, 0.6])
    img = np.where(hot[..., None], mix([150, 40, 16], [255, 150, 50], np.clip((cracks - 0.72) * 5 * flick, 0, 1)), img)
    return np.clip(img, 0, 255), None


def t_charwood_top(rng):
    img = t_oak_log_top(rng, (78, 56, 44), t_charwood)[0]
    return np.clip(img, 0, 255), None


def t_ember_bricks(rng):
    img = _bricks(rng, [132, 46, 34], [38, 20, 16], rows=8, per=4, rough=0.2)
    ys, xs = np.mgrid[0:N, 0:N]
    seep = (((ys % 8) == 7) | ((xs + (ys // 8 % 2) * 8) % 16 == 15)) & (fbm(rng, (4, 8)) > 0.64)
    return np.clip(np.where(seep[..., None], np.array([230, 110, 36])[None, None, :], img), 0, 255), None


def _portal(rng, a, b, spin):
    ys, xs = np.mgrid[0:N, 0:N]
    u = 2 * np.pi * xs / N
    v = 2 * np.pi * ys / N
    swirl = np.sin(u + spin * np.sin(v) + fbm(rng, (2, 4, 8)) * 5) * 0.5 + np.sin(v * 2 - u + fbm(rng, (4, 8)) * 4) * 0.5
    t = swirl * 0.5 + 0.5
    img = mix(a, b, t)
    sparks = fbm(rng, (32,), [1]) > 0.9
    img = np.where(sparks[..., None], np.minimum(img * 1.3 + 30, 255), img)
    return np.clip(img, 0, 255), np.full((N, N), 200, np.uint8)


def t_voidstone(rng):
    big = fbm(rng, (2, 4, 8), [1, 0.7, 0.4])
    fine = fbm(rng, (16, 32), [1, 0.8])
    img = colour([206, 202, 214], 0.82 + 0.18 * big + 0.08 * (fine - 0.5))
    d1, d2, idx = worley(jittered_points(3, rng, 0.9))
    seams = ((d2 - d1) < 0.7 * N / 64.0)
    img = np.where(seams[..., None], img * np.array([0.88, 0.86, 0.96])[None, None, :], img)
    flecks = fbm(rng, (32,), [1]) > 0.9                      # pale shimmer flecks, sparse
    return np.clip(np.where(flecks[..., None], np.array([236, 232, 250])[None, None, :], img), 0, 255), None


SKYMOSS = (150, 112, 196)


def t_skymoss_top(rng):
    fine = fbm(rng, (16, 32), [1, 0.9])
    clumps = fbm(rng, (4, 8), [1, 0.6])
    img = colour(SKYMOSS, 0.74 + 0.26 * clumps + 0.16 * (fine - 0.5))
    buds = fbm(rng, (32,), [1]) > 0.9
    return np.clip(np.where(buds[..., None], np.array([232, 196, 250])[None, None, :], img), 0, 255), None


def t_skymoss_side(rng):
    img = t_voidstone(rng)[0]
    top = t_skymoss_top(rng)[0]
    edge = 24 + 10 * (stretched_noise(4, 1, rng)[0] - 0.5) * 2 + 5 * (stretched_noise(16, 1, rng)[0] - 0.5) * 2
    ys = np.arange(N)
    for x in range(N):
        e = edge[x] + (rng.integers(2, 8) if rng.random() < 0.3 else 0)      # moss trails hang down
        on = ys < e
        img[on, x] = top[on, x] * np.clip(1 - ys[on] / max(e, 1) * 0.2, 0.78, 1)[:, None]
        under = (ys >= e) & (ys < e + 2)
        img[under, x] = img[under, x] * 0.8
    return np.clip(img, 0, 255), None


def t_crystal(rng):
    d1, d2, idx = worley(jittered_points(4, rng, 0.9))
    n = int(idx.max()) + 1
    tone = 0.72 + 0.4 * rng.random(n)
    tilt = rng.random(n) * 2 - 1
    ys, xs = np.mgrid[0:N, 0:N]
    facet = tone[idx] + 0.05 * tilt[idx] * ((xs - ys) / N)
    img = colour([170, 140, 255], facet)
    edge = (d2 - d1) < 1.0
    img = np.where(edge[..., None], np.array([244, 236, 255])[None, None, :], img)
    alpha = np.where(edge, 255, 200).astype(np.uint8)
    return np.clip(img, 0, 255), alpha


def t_aether_ore(rng):
    big = fbm(rng, (2, 4, 8), [1, 0.7, 0.4])
    img = colour([54, 50, 64], 0.8 + 0.3 * big)
    ys, xs = np.mgrid[0:N, 0:N]
    for _ in range(7):
        cy, cx = rng.integers(0, N, 2)
        for _k in range(rng.integers(3, 5)):
            d = _wrapd(ys, xs, cy + rng.normal(0, 3), cx + rng.normal(0, 3))
            r = 2.0 + rng.random() * 2.2
            hue = np.clip(d / r + ((xs - ys) % 7) * 0.02, 0, 1)
            img = np.where((d < r)[..., None], mix([150, 240, 255], [124, 84, 232], hue), img)
            img = np.where(((d >= r) & (d < r + 0.9))[..., None], img * 0.7, img)
    return np.clip(img, 0, 255), None


def _metal_block(rng, base):
    ys, xs = np.mgrid[0:N, 0:N]
    brushed = stretched_noise(64, 2, rng)
    fine = fbm(rng, (16, 32), [1, 0.6])
    img = colour(base, 0.86 + 0.12 * brushed + 0.05 * (fine - 0.5))
    plate = ((xs % 32) == 31) | ((ys % 32) == 31) | ((xs % 32) == 0) | ((ys % 32) == 0)
    img = np.where(plate[..., None], img * 0.72, img)
    for cy in (5, 26, 37, 58):
        for cx in (5, 26, 37, 58):
            d = _wrapd(ys, xs, cy, cx)
            img = np.where((d < 1.6)[..., None], img * 1.18, img)
            img = np.where(((d >= 1.6) & (d < 2.4))[..., None], img * 0.78, img)
    return np.clip(img, 0, 255), None


def t_farmland(rng):
    ys, xs = np.mgrid[0:N, 0:N]
    img = _dirt(rng, warm=0.9) * 0.86
    row = ys % 16
    furrow = row < 4
    ridge = (row >= 6) & (row < 12)
    fine = fbm(rng, (16, 32), [1, 0.6])
    img = np.where(furrow[..., None], img * (0.66 + 0.1 * fine[..., None]), img)
    img = np.where(ridge[..., None], img * 1.08, img)
    damp = fbm(rng, (4, 8), [1, 0.6]) > 0.55
    return np.clip(np.where((damp & furrow)[..., None], img * 0.82, img), 0, 255), None


def t_cactus_side(rng):
    ys, xs = np.mgrid[0:N, 0:N]
    rib = 0.5 + 0.5 * np.cos(2 * np.pi * xs / 16)
    fine = fbm(rng, (16, 32), [1, 0.6])
    img = colour([80, 138, 46], 0.74 + 0.26 * rib + 0.1 * (fine - 0.5))
    for x0 in range(0, N, 16):                               # spine clusters along each rib
        for y0 in range(4, N, 10):
            y = (y0 + (x0 // 16) * 5) % N
            img[y, (x0 + 8) % N] = [236, 228, 180]
            img[(y + 1) % N, (x0 + 7) % N] = [214, 204, 150]
            img[(y + 1) % N, (x0 + 9) % N] = [214, 204, 150]
    return np.clip(img, 0, 255), None


def t_cactus_top(rng):
    ys, xs = np.mgrid[0:N, 0:N]
    r = np.hypot(ys - 31.5, xs - 31.5)
    a = np.arctan2(ys - 31.5, xs - 31.5)
    fine = fbm(rng, (16, 32), [1, 0.6])
    star = 0.5 + 0.5 * np.cos(a * 8)
    img = colour([92, 150, 56], 0.8 + 0.12 * star * np.clip(r / 30, 0, 1) + 0.1 * (fine - 0.5))
    img = np.where((r > 28)[..., None], img * 0.74, img)
    img = np.where((r < 4)[..., None], np.array([232, 220, 150])[None, None, :], img)   # the woolly crown
    return np.clip(img, 0, 255), None


# ── batch 5: plants, torch, lantern, bed, wheat, gunsmith (cut-outs keep the old 16-px layout, four times finer,
#    so the torch and lantern models' UVs still land on the right pixels) ──
def _sprite():
    return np.zeros((N, N, 3)), np.zeros((N, N), np.uint8)


def _blade_px(img, alpha, base, lean, h, w, col, rng):
    for y in range(N - 1, N - 1 - h, -1):
        t = (N - 1 - y) / h
        cx = base + lean * t * t
        half = w * (1 - t * 0.85)
        for x in range(int(cx - half - 1), int(cx + half + 2)):
            if 0 <= x < N and abs(x - cx) < half:
                k = 0.62 + 0.5 * t + (0.06 if x < cx else -0.04)
                img[y, x] = np.asarray(col) * k
                alpha[y, x] = 255


def t_tall_grass(rng):
    img, alpha = _sprite()
    for i in range(16):
        base = 3 + i * 3.7 + rng.random() * 2
        col = np.array([96, 158, 70]) * (0.85 + 0.3 * rng.random())
        _blade_px(img, alpha, base, (rng.random() - 0.5) * 16, int(rng.integers(30, 60)), 1.8 + rng.random() * 1.2, col, rng)
    return np.clip(img, 0, 255), alpha


def _flower(rng, petal, centre):
    img, alpha = _sprite()
    ys, xs = np.mgrid[0:N, 0:N]
    stem = (np.abs(xs - 31.5) < 1.6) & (ys > 28)
    img[stem] = [62, 124, 44]
    img[stem & (xs < 31.5)] = [74, 146, 52]
    alpha[stem] = 255
    for (cx, cy, rx) in ((22, 46, 7), (41, 52, 6)):
        leaf = ((xs - cx) / rx) ** 2 + ((ys - cy) / 2.6) ** 2 < 1
        img[leaf] = np.array([78, 150, 52]) * (0.8 + 0.25 * (xs[leaf] < cx))[:, None]
        alpha[leaf] = 255
    dx, dy = xs - 31.5, ys - 21
    d = np.hypot(dx, dy)
    a = np.arctan2(dy, dx)
    pr = 12.5 + np.cos(a * 5) * 3.2
    pet = d < pr
    k = 0.72 + (1 - d / pr) * 0.35 - 0.12 * (np.cos(a * 5) > 0.93)
    img[pet] = np.asarray(petal, float) * k[pet][:, None]
    alpha[pet] = 255
    c = d < 4.8
    img[c] = np.asarray(centre, float) * (0.9 + 0.2 * (dy[c] < 0))[:, None]
    for _ in range(8):                                            # pollen flecks in the centre
        y, x = 21 + rng.integers(-3, 4), 31 + rng.integers(-3, 4)
        img[y, x] = np.minimum(np.asarray(centre, float) * 1.4 + 30, 255)
    return np.clip(img, 0, 255), alpha


def _twig(img, alpha, x0, y0, x1, y1, w0, col):
    L = int(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 1
    for i in range(L):
        t = i / max(L - 1, 1)
        x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
        w = w0 * (1 - t * 0.6)
        for yy in range(int(y - w), int(y + w) + 1):
            for xx in range(int(x - w), int(x + w) + 1):
                if 0 <= xx < N and 0 <= yy < N and (xx - x) ** 2 + (yy - y) ** 2 <= w * w:
                    img[yy, xx] = np.asarray(col) * (0.8 + 0.3 * (1 - yy / N))
                    alpha[yy, xx] = 255


def t_dead_bush(rng):
    img, alpha = _sprite()
    col = [124, 86, 46]
    for seg in ((31, 63, 31, 38, 2.2), (31, 44, 14, 16, 1.6), (31, 40, 51, 12, 1.6), (20, 28, 10, 24, 1.1),
                (42, 26, 54, 28, 1.1), (31, 36, 35, 12, 1.4), (24, 22, 27, 10, 0.9)):
        _twig(img, alpha, *seg, col)
    return np.clip(img, 0, 255), alpha


def _sapling(rng, leaf, trunk):
    img, alpha = _sprite()
    _twig(img, alpha, 31.5, 63, 31.5, 34, 2.0, trunk)
    ys, xs = np.mgrid[0:N, 0:N]
    v = np.hypot(xs - 31.5, (ys - 22) * 1.15)
    n = fbm(rng, (8, 16), [1, 0.7])
    crown = (v < 19) & (n > 0.32 - (19 - v) * 0.02)
    img[crown] = (np.asarray(leaf, float) * (0.66 + 0.5 * n[crown] - v[crown] * 0.008)[:, None])
    alpha[crown] = 255
    return np.clip(img, 0, 255), alpha


def t_pine_sapling(rng):
    img, alpha = _sprite()
    _twig(img, alpha, 31.5, 63, 31.5, 46, 2.0, [74, 52, 32])
    ys, xs = np.mgrid[0:N, 0:N]
    tier = (ys - 6) % 14
    wdt = ((ys - 6) / 40.0) * 18 * (0.55 + tier / 28.0)
    n = fbm(rng, (16, 32), [1, 0.7])
    tree = (ys >= 6) & (ys < 48) & (np.abs(xs - 31.5) < wdt)
    img[tree] = np.array([60, 110, 74]) * (0.7 + 0.25 * (tier[tree] < 4) + 0.2 * n[tree])[:, None]
    alpha[tree] = 255
    return np.clip(img, 0, 255), alpha


def t_torch(rng):
    img, alpha = _sprite()
    ys, xs = np.mgrid[0:N, 0:N]
    stick = (xs >= 28) & (xs < 36) & (ys >= 36)
    grain = stretched_noise(32, 4, rng)
    img[stick] = np.array([122, 85, 48]) * (0.78 + 0.3 * grain[stick] - 0.12 * (xs[stick] >= 33))[:, None]
    alpha[stick] = 255
    wrap = (xs >= 28) & (xs < 36) & (ys >= 32) & (ys < 38)                # cloth wrap under the flame
    img[wrap] = np.array([70, 50, 36]) * (0.9 + 0.2 * ((ys[wrap] + xs[wrap]) % 3 == 0))[:, None]
    alpha[wrap] = 255
    head = (xs >= 28) & (xs < 36) & (ys >= 22) & (ys < 32)                # the flame on the torch's head
    t = (ys - 22) / 10.0
    flame = mix([255, 246, 176], [255, 150, 40], np.clip(t, 0, 1))
    img[head] = flame[head]
    img[head & (np.abs(xs - 31.5) < 1.6) & (ys < 28)] = [255, 252, 220]
    alpha[head] = 255
    return np.clip(img, 0, 255), alpha


def t_lantern(rng):
    img, alpha = _sprite()
    ys, xs = np.mgrid[0:N, 0:N]
    iron = np.array([52, 52, 58], float)
    hook = (xs >= 28) & (xs < 36) & (ys >= 20) & (ys < 28) & ~((xs >= 30) & (xs < 34) & (ys >= 22) & (ys < 26))
    img[hook] = iron
    alpha[hook] = 255
    body = (xs >= 20) & (xs < 44) & (ys >= 28) & (ys < 64)
    frame = body & ((xs < 23) | (xs >= 41) | (ys < 32) | (ys >= 60) | (np.abs(xs - 31.5) < 1.2) & False)
    glow = body & ~frame
    r = np.hypot(xs - 31.5, ys - 46)
    img[glow] = mix([255, 244, 186], [255, 196, 80], np.clip(r / 14.0, 0, 1))[glow]
    img[frame] = iron * (0.9 + 0.25 * (ys[frame] < 32))[:, None]
    bars = glow & ((xs == 27) | (xs == 36))
    img[bars] = iron * 1.1
    alpha[body] = 255
    return np.clip(img, 0, 255), alpha


BED_RED = (183, 58, 50)


def t_bed_top(rng):
    ys, xs = np.mgrid[0:N, 0:N]
    fine = fbm(rng, (16, 32), [1, 0.6])
    quilt = (((xs + ys) % 16) == 0) | (((xs - ys) % 16) == 0)
    img = colour(BED_RED, 0.94 + 0.1 * (fine - 0.5))
    img = np.where(quilt[..., None], img * 0.76, img)
    pillow = (ys < 20) & (xs >= 4) & (xs < N - 4)
    puff = 0.9 + 0.1 * np.cos((ys - 10) / 10.0 * np.pi / 2) * np.cos((xs - 31.5) / 28.0 * np.pi / 2)
    img = np.where(pillow[..., None], np.array([236, 230, 218])[None, None, :] * (puff + 0.06 * (fine - 0.5))[..., None], img)
    img = np.where(((ys >= 20) & (ys < 22))[..., None], img * 0.7, img)        # the blanket's turned-down edge
    img[:, :2] = img[:, :2] * 0.8
    img[:, N - 2:] = img[:, N - 2:] * 0.8
    return np.clip(img, 0, 255), None


def t_bed_side(rng):
    ys, xs = np.mgrid[0:N, 0:N]
    img = np.zeros((N, N, 3))
    alpha = np.zeros((N, N), np.uint8)
    fine = fbm(rng, (16, 32), [1, 0.6])
    blanket = (ys >= 28) & (ys < 48)
    img = np.where(blanket[..., None], colour(BED_RED, 0.92 + 0.1 * (fine - 0.5) - 0.12 * ((xs % 16) == 0)), img)
    img[28] = np.array(BED_RED) * 1.1
    img[47] = np.array(BED_RED) * 0.7
    frame = ys >= 48
    img = np.where(frame[..., None], colour((150, 108, 62), 0.82 + 0.2 * stretched_noise(2, 32, rng)), img)
    img[48] = img[48] * 1.12
    alpha[blanket | frame] = 255
    return np.clip(img, 0, 255), alpha


def _wheat(rng, stage):
    img, alpha = _sprite()
    col = [[76, 170, 48], [106, 166, 48], [168, 164, 54], [216, 180, 80]][stage]
    hgt = [20, 36, 48, 56][stage]
    ys, xs = np.mgrid[0:N, 0:N]
    for x0 in range(2, N, 8):
        lean = (rng.random() - 0.5) * 3
        h = hgt - int(rng.integers(0, 6))
        for y in range(N - 1, N - 1 - h, -1):
            t = (N - 1 - y) / max(h, 1)
            x = int(round(x0 + 2 + lean * t))
            for xx in (x, x + 1):
                if 0 <= xx < N:
                    img[y, xx] = np.asarray(col) * (0.78 + 0.3 * t + (0.06 if xx == x else -0.04))
                    alpha[y, xx] = 255
            if 0.2 < t < 0.6 and (y - x0) % 9 == 0:                  # a leaf off the stalk
                for k in range(1, 5):
                    xx = x + 1 + k if (x0 // 8) % 2 else x - k
                    yy = y + k // 2
                    if 0 <= xx < N and 0 <= yy < N:
                        img[yy, xx] = np.asarray(col) * 0.85
                        alpha[yy, xx] = 255
            if stage == 3 and t > 0.7:                                # ripe ears: plump grains either side
                for xx in (x - 1, x + 2):
                    if 0 <= xx < N and (y % 3) != 0:
                        img[y, xx] = np.array([234, 200, 96]) * (0.85 + 0.2 * t)
                        alpha[y, xx] = 255
    return np.clip(img, 0, 255), alpha


def _gunsmith(rng, face):
    ys, xs = np.mgrid[0:N, 0:N]
    fine = fbm(rng, (16, 32), [1, 0.6])
    steel = np.array([116, 120, 128], float)
    if face == 'top':
        img = t_oak_planks(rng, (150, 108, 62))[0]
        img = np.where(_frame(4)[..., None], img * 0.62, img)
        mat = (xs >= 10) & (xs < 54) & (ys >= 12) & (ys < 50)
        img = np.where(mat[..., None], np.array([54, 70, 60])[None, None, :] * (0.85 + 0.25 * fine[..., None]), img)   # a green work mat
        # a pistol laid out in pieces: barrel, grip, spring
        img[24:28, 16:40] = steel
        img[24, 16:40] = steel * 1.25
        img[28:38, 34:40] = [110, 76, 44]
        img[40:42, 18:30] = steel * 0.9
        for x in range(18, 30, 2):
            img[39, x] = steel * 1.2
        return np.clip(img, 0, 255), None
    img, _ = _boards_v(rng, (138, 98, 56), cols=4)
    top = ys < 10
    img = np.where(top[..., None], steel[None, None, :] * (0.85 + 0.25 * fine[..., None]), img)
    img[9] = img[9] * 0.6
    if face == 'side':                                            # a rack of tools
        img[22:26, 14:50] = [62, 64, 70]
        for x0, h in ((18, 22), (28, 16), (40, 20)):
            img[26:26 + h, x0:x0 + 3] = [84, 56, 30]
            img[26:26 + h, x0] = [110, 76, 44]
            img[26 + h:26 + h + 5, x0 - 3:x0 + 6] = steel
            img[26 + h, x0 - 3:x0 + 6] = steel * 1.25
    else:                                                         # a vice on the front
        img[18:30, 20:44] = steel * 1.05
        img[18, 20:44] = steel * 1.3
        img[30:42, 26:38] = steel * 0.7
        img[34:36, 12:52] = [70, 72, 78]
        img[32:38, 10:14] = [120, 84, 48]
        img[32:38, 50:54] = [120, 84, 48]
    return np.clip(img * _bevel(3, 0.1)[..., None], 0, 255), None


def t_glowcap(rng):
    """three glowing mushrooms of the Emberdeep, stalks pale, caps hot at the rim and pale in the middle"""
    img, alpha = _sprite()
    ys, xs = np.mgrid[0:N, 0:N]
    for (cx, cy, cr) in ((20, 36, 10), (42, 28, 8), (31, 46, 6.5)):
        stalk = (np.abs(xs - cx) < 2.2) & (ys > cy) & (ys < N)
        img[stalk] = np.array([206, 176, 146]) * (0.85 + 0.2 * (xs[stalk] < cx))[:, None]
        alpha[stalk] = 255
        d = np.hypot((xs - cx) * 0.8, (ys - cy) * 1.3)
        cap = (ys <= cy + 1) & (d < cr)
        img[cap] = mix([255, 226, 130], [236, 116, 38], np.clip(d / cr, 0, 1))[cap]
        spots = cap & (fbm(rng, (16, 32), [1, 0.6]) > 0.7)
        img[spots] = [255, 244, 200]
        alpha[cap] = 255
    return np.clip(img, 0, 255), alpha

PAINTERS = {
    'grass_top': t_grass_top, 'grass_side': t_grass_side, 'dirt': t_dirt, 'stone': t_stone, 'cobble': t_cobble,
    'sand': t_sand, 'gravel': t_gravel, 'oak_log': t_oak_log, 'oak_log_top': t_oak_log_top,
    'oak_planks': t_oak_planks, 'oak_leaves': t_oak_leaves, 'oak_leaves_o': lambda r: t_oak_leaves(r, True),
    'snow': t_snow, 'snow_side': t_snow_side,
    'birch_log': t_birch_log, 'birch_log_top': lambda r: t_oak_log_top(r, (214, 190, 140), t_birch_log),
    'birch_planks': lambda r: t_oak_planks(r, (206, 182, 128)),
    'birch_leaves': lambda r: t_oak_leaves(r, False, (98, 140, 56), (54, 84, 34)),
    'birch_leaves_o': lambda r: t_oak_leaves(r, True, (98, 140, 56), (54, 84, 34)),
    'pine_log': t_pine_log, 'pine_log_top': lambda r: t_oak_log_top(r, (170, 128, 84), t_pine_log),
    'pine_planks': lambda r: t_oak_planks(r, (128, 92, 58)),
    'pine_leaves': lambda r: t_oak_leaves(r, False, (44, 88, 52), (24, 50, 32), True),
    'pine_leaves_o': lambda r: t_oak_leaves(r, True, (44, 88, 52), (24, 50, 32), True),
    'coal_ore': lambda r: _ore(r, [[26, 24, 24], [40, 38, 38]], (2.4, 3.8), 9),
    'iron_ore': lambda r: _ore(r, [[208, 166, 132], [184, 140, 110]]),
    'gold_ore': lambda r: _ore(r, [[252, 214, 76], [232, 180, 44]], (1.8, 3.0)),
    'diamond_ore': lambda r: _ore(r, [[110, 238, 232], [178, 252, 248]], (1.8, 2.8), 6),
    'bricks': t_bricks, 'stonebrick': t_stonebrick, 'mossy_cobble': t_mossy_cobble, 'path_top': t_path_top,
    'sandstone_top': t_sandstone_top, 'sandstone_side': t_sandstone_side, 'clay': t_clay, 'glass': t_glass,
    'ice': t_ice, 'bedrock': t_bedrock,
    'table_top': t_table_top, 'table_side': lambda r: _table_side(r, False), 'table_front': lambda r: _table_side(r, True),
    'furnace_side': t_furnace_side, 'furnace_top': t_furnace_top,
    'furnace_front': lambda r: _furnace_front(r, False), 'furnace_lit': lambda r: _furnace_front(r, True),
    'chest_top': lambda r: _chest(r, 'top'), 'chest_side': lambda r: _chest(r, 'side'), 'chest_front': lambda r: _chest(r, 'front'),
    'bookshelf': t_bookshelf, 'hay_side': t_hay_side, 'hay_top': t_hay_top,
    'wool_white': lambda r: _wool(r, [232, 230, 224]), 'wool_red': lambda r: _wool(r, [181, 51, 44]),
    'wool_yellow': lambda r: _wool(r, [230, 194, 46]), 'wool_blue': lambda r: _wool(r, [55, 86, 168]),
    'ladder': t_ladder, 'door_bottom': lambda r: _door(r, False), 'door_top': lambda r: _door(r, True),
    'ashstone': t_ashstone, 'cinder': t_cinder, 'ember_ore': t_ember_ore, 'basalt_side': t_basalt_side, 'basalt_top': t_basalt_top,
    'charwood': t_charwood, 'charwood_top': t_charwood_top, 'ember_bricks': t_ember_bricks,
    'ember_portal': lambda r: _portal(r, [255, 110, 30], [255, 220, 120], 2.0),
    'voidstone': t_voidstone, 'skymoss_top': t_skymoss_top, 'skymoss_side': t_skymoss_side, 'crystal': t_crystal,
    'bloom_leaves': lambda r: t_oak_leaves(r, False, (196, 130, 214), (120, 70, 150)),
    'bloom_leaves_o': lambda r: t_oak_leaves(r, True, (196, 130, 214), (120, 70, 150)),
    'sky_portal': lambda r: _portal(r, [60, 30, 140], [190, 160, 255], -2.0), 'aether_ore': t_aether_ore,
    'iron_block': lambda r: _metal_block(r, [216, 216, 216]), 'gold_block': lambda r: _metal_block(r, [243, 207, 58]),
    'diamond_block': lambda r: _metal_block(r, [95, 224, 220]),
    'farmland': t_farmland, 'cactus_side': t_cactus_side, 'cactus_top': t_cactus_top,
    'glowcap': t_glowcap, 'tall_grass': t_tall_grass, 'red_flower': lambda r: _flower(r, (212, 50, 44), (58, 26, 16)),
    'yellow_flower': lambda r: _flower(r, (242, 210, 60), (200, 138, 26)), 'blue_flower': lambda r: _flower(r, (74, 122, 224), (244, 240, 208)),
    'dead_bush': t_dead_bush, 'oak_sapling': lambda r: _sapling(r, (77, 143, 58), (106, 74, 42)),
    'birch_sapling': lambda r: _sapling(r, (124, 173, 76), (216, 212, 200)), 'pine_sapling': t_pine_sapling,
    'torch': t_torch, 'lantern': t_lantern, 'bed_top': t_bed_top, 'bed_side': t_bed_side,
    'wheat0': lambda r: _wheat(r, 0), 'wheat1': lambda r: _wheat(r, 1), 'wheat2': lambda r: _wheat(r, 2), 'wheat3': lambda r: _wheat(r, 3),
    'gunsmith_top': lambda r: _gunsmith(r, 'top'), 'gunsmith_side': lambda r: _gunsmith(r, 'side'), 'gunsmith_front': lambda r: _gunsmith(r, 'front'),
}
# tiles that show one way up (a turf edge on top): the game must not flip these up-down
UPRIGHT = {'grass_side', 'snow_side', 'table_side', 'table_front', 'furnace_front', 'furnace_lit', 'chest_side',
           'chest_front', 'bookshelf', 'hay_side', 'ladder', 'door_bottom', 'door_top', 'skymoss_side',
           'glowcap', 'tall_grass', 'red_flower', 'yellow_flower', 'blue_flower', 'dead_bush', 'oak_sapling', 'birch_sapling',
           'pine_sapling', 'torch', 'lantern', 'bed_side', 'wheat0', 'wheat1', 'wheat2', 'wheat3', 'gunsmith_side', 'gunsmith_front'}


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
