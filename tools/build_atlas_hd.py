#!/usr/bin/env python3
"""Builds the game's texture atlas at twice the detail: godot/assets/textures/atlas_hd.png (2048 px).

    python3 tools/build_atlas_hd.py          (about two seconds; then import the project once)

Same layout as atlas.png (16 columns; a cell is the tile with a gutter of half its size around it), so every texture
coordinate, a fraction of the atlas, stays as it is. A tile that has a 64 px version in assets/textures/blocks_hd (painted
by tools/paint_blocks_hd.py) takes that one; everything else (icons, plants, cracks) is its 32 px art doubled, which looks
exactly as before. Run it after tools/paint_items.js or tools/paint_blocks_hd.py: a test fails when it's out of date.

The gutter keeps neighbours from bleeding in when distant blocks are read from smaller copies (mip levels). A tile that
repeats has its own other side there, so blocks run on into each other; one that has a top and a bottom only does so
sideways.
"""
import importlib.util
import json
import os
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
TEX = os.path.join(HERE, '..', 'godot', 'assets', 'textures')
COLS, CELL, GUT, ART = 16, 64, 16, 32       # atlas.png
# ragged sprigs that stick out of the crowns of trees (chunk_mesher.gd _tuft), cut from the leaves' own tile: tile -> the free
# cell they go in, which they fill whole. Keep in step with Blocks.TUFTS
TUFTS = {9: 117, 35: 118, 40: 119, 96: 120}
IVY = {121: 'full', 122: 'tip'}                   # what climbs old walls (world/overgrowth.gd), painted here from nothing
BURNT = {123: 'top', 124: 'side'}                 # burnt ground (world/scars.gd), painted over the dirt
BARK = {125: 'burnt_bark', 126: 'burnt_bark_top'}  # a burnt trunk (world/wildfire.gd), painted by paint_fire.py
SKYGLASS = 127                                    # what the polar lights leave (world/skyglass.gd), painted here from nothing
TROPHY_COLOURS = 245                              # the item whose empty rim holds the colours of the beasts' trophies
                                                  # (paint_trophies.py): 4 px squares, 32 in a row, along its top
FISH_COLOURS = 246                                # and the next one's, those of the things of fishing (paint_fish.py)
SINGLE = {'door_top', 'door_bottom', 'ladder'}     # never beside itself in a way that must meet


def upright():
    spec = importlib.util.spec_from_file_location('hd', os.path.join(HERE, 'paint_blocks_hd.py'))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m.UPRIGHT


def tuft(leaf, seed):
    """a spray of the tile's own leaves: thick in the middle, loose at the rim, darker inside"""
    n = CELL * 2
    rng = np.random.default_rng(seed)
    if (leaf[..., 3] > 127).mean() < 0.6:                # needles: thin on a block, too thin on a sprig
        back = np.roll(leaf, (17, 29), (0, 1))
        leaf = np.where(leaf[..., 3:] > 127, leaf, back)
    t = np.tile(leaf, (2, 2, 1)).astype(float)
    yy, xx = np.mgrid[0:n, 0:n].astype(float)
    pts = rng.random((420, 2)) * n                       # clusters of leaves; each stays or goes as a whole
    near = ((yy[..., None] - pts[:, 0]) ** 2 + (xx[..., None] - pts[:, 1]) ** 2).argmin(-1)
    c = n / 2
    a = np.arctan2(pts[:, 0] - c, pts[:, 1] - c)
    lobes = 1.0 + 0.14 * np.sin(3 * a + seed) + 0.09 * np.sin(5 * a + seed * 2.3)
    r = np.hypot(pts[:, 0] - c, pts[:, 1] - c) / (c * 0.93 * lobes)
    keep = r + rng.random(len(pts)) * 0.42 < 1.0
    keep &= np.hypot(pts[:, 0] - c, pts[:, 1] - c) < c - 7
    t[..., 3] *= keep[near]
    rr = np.hypot(yy - c, xx - c) / c
    t[..., :3] *= (0.74 + 0.34 * np.clip(rr, 0, 1))[..., None]
    return np.clip(t, 0, 255).astype(np.uint8)


def ivy(kind, seed):
    """five-pointed leaves on climbing stems. full: a wall of it, meeting itself on every side; tip: where it is still
    climbing, a few runners that thin out upwards. The biome's own green is laid over it, as over the oaks' leaves"""
    n = ART * 2
    rng = np.random.default_rng(seed)
    out = np.zeros((n, n, 4), float)
    yy, xx = np.mgrid[0:n, 0:n].astype(float)
    lanes = [(9, 0.9), (24, 1.9), (39, 3.1), (54, 4.4)]
    tops = [10, 26, 4, 34]

    def lane_x(k, y):
        x, ph = lanes[k]
        return x + 3.2 * np.sin(2 * np.pi * y / n + ph) + 1.6 * np.sin(4 * np.pi * y / n + ph * 2)

    for k in range(4):                                   # the stems
        top = 0 if kind == 'full' else tops[k]
        for y in range(top, n):
            x = int(round(lane_x(k, y))) % n
            out[y, x] = (92, 84, 52, 255)
            out[y, (x + 1) % n] = (70, 62, 38, 255)
    leaves = []
    for i in range(108 if kind == 'full' else 130):
        k = int(rng.integers(4))
        y = rng.random() * n
        spread = 7.5 if kind == 'full' else 5.0
        if kind == 'tip':
            t = (y - tops[k]) / (n - tops[k])
            if t < 0 or rng.random() > 0.25 + 0.75 * t:
                continue
            spread *= 0.45 + 0.75 * t
        leaves.append((rng.random(), lane_x(k, y) + rng.normal() * spread * 0.62, y, rng.normal() * 0.7, rng.uniform(3.4, 5.6)))
    for depth, cx, cy, turn, size in sorted(leaves):     # the lower ones first, and darker
        for ox in (-n, 0, n):
            for oy in ((-n, 0, n) if kind == 'full' else (0,)):
                dx, dy = xx - cx - ox, yy - cy - oy
                r = np.hypot(dx, dy)
                if r.min() > size * 1.3:
                    continue
                a = np.arctan2(dx, dy) - turn            # 0 = its tip, hanging down
                lobe = 0.62 + 0.38 * np.abs(np.cos(a * 2.5)) ** 0.8
                lobe *= np.where(np.abs(a) < 0.6, 1.12, 1.0)
                inside = r < size * lobe
                shadow = np.hypot(dx - 0.6, dy - 1.4) < size * lobe * 1.02
                keep = shadow & ~inside & (out[..., 3] > 0)
                out[keep, :3] *= 0.80
                lum = 0.62 + 0.40 * depth
                lum = lum * (1.0 + 0.16 * (-dx - dy) / size)        # the light comes from the upper left
                vein = np.abs(np.sin(a * 2.5)) < 0.20
                lum = np.where(vein & (r > size * 0.15), lum * 1.18, lum)
                lum = np.where(r > size * lobe - 0.9, lum * 0.82, lum)
                warm = rng.random() * 0.12
                for c, v in enumerate((78 + 60 * warm, 124, 52)):
                    out[..., c] = np.where(inside, v * lum, out[..., c])
                out[..., 3] = np.where(inside, 255, out[..., 3])
    t = np.clip(out, 0, 255).astype(np.uint8)
    g = GUT * 2
    pad = np.pad(t, ((0, 0), (g, g), (0, 0)), 'wrap')
    if kind == 'full':
        return np.pad(pad, ((g, g), (0, 0), (0, 0)), 'wrap')
    pad = np.pad(pad, ((g, g), (0, 0), (0, 0)), 'edge')
    pad[:g] = 0
    return pad


def burnt(kind, dirt, seed):
    """charred ground: the soil itself nearly black, drifts of grey ash in it, burnt stubble, and on the sides a black crust
    that runs down into the dirt"""
    n = ART * 2
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:n, 0:n].astype(float)

    def cloud(waves, seed2):                             # a soft noise that meets itself on every side
        r = np.random.default_rng(seed2)
        f = np.zeros((n, n))
        for w in waves:
            for _ in range(5):
                a, b = r.integers(-w, w + 1, 2)
                f += np.sin(2 * np.pi * (a * xx + b * yy) / n + r.random() * 6.283) / w ** 0.7
        return (f - f.min()) / (f.max() - f.min())

    t = dirt[..., :3].astype(float)
    lum = t.mean(-1, keepdims=True)
    rel = lum / lum.mean()
    char = np.array([43, 37, 34], float) * (0.35 + 0.65 * rel) * (0.80 + 0.45 * cloud([2, 3, 5], seed)[..., None])
    ash = np.clip((cloud([4, 5, 7], seed + 1) + 0.55 * cloud([9, 13], seed + 2) - 0.92) * 2.6, 0, 1)
    ash *= 0.65 + 0.35 * rng.random((n, n))
    grey = np.array([138, 133, 128], float) * (0.72 + 0.28 * rel)
    out = char + (grey - char) * (ash * 0.50)[..., None]
    if kind == 'top':
        for _ in range(64):                              # stubble: short black strokes, each with a pale burnt tip
            x, y, a, ln = rng.random() * n, rng.random() * n, rng.random() * 6.283, rng.integers(3, 7)
            for k in range(ln):
                px, py = int(x + np.cos(a) * k) % n, int(y + np.sin(a) * k) % n
                out[py, px] = (20, 17, 16) if k < ln - 1 else (104, 92, 80)
        for _ in range(16):                              # flakes of ash
            x, y = rng.integers(0, n, 2)
            out[y, x] = out[y, (x + 1) % n] = (176, 172, 168)
    else:
        edge = 11 + 6 * np.sin(2 * np.pi * xx / n * 2 + 1.0) * 0.5 + 5 * np.sin(2 * np.pi * xx / n * 5 + 2.2) * 0.5
        edge = np.floor((edge + rng.random(n)[None, :] * 4) / 2) * 2
        soot = np.clip(1.0 - (yy - edge) / 16.0, 0, 1) * 0.45
        out = np.where((yy < edge)[..., None], out * 0.92, t * (1.0 - soot[..., None]))
    out = np.dstack([np.clip(out, 0, 255), np.full((n, n), 255.0)]).astype(np.uint8)
    g = GUT * 2
    if kind == 'top':
        return np.pad(out, ((g, g), (g, g), (0, 0)), 'wrap')
    return np.pad(np.pad(out, ((0, 0), (g, g), (0, 0)), 'wrap'), ((g, g), (0, 0), (0, 0)), 'edge')


def skyglass(seed):
    """a pane of the polar lights: folds of sea green and violet frozen in clear glass, holes between them, a pale rim"""
    n = ART * 2
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:n, 0:n].astype(float) / n
    bend = 0.10 * np.sin(2 * np.pi * xx + 0.6) + 0.05 * np.sin(4 * np.pi * xx + 2.0)
    u = (yy + bend) * 3.0
    band = np.abs((u % 1.0) - 0.5) * 2                   # 0 in the middle of a fold, 1 between two
    ray = np.repeat(rng.random(n // 2), 2)[None, :] * 0.35 + 0.65
    foot = (u % 1.0)[..., None]
    col = np.array([34, 196, 142.0]) * foot + np.array([104, 66, 222.0]) * (1 - foot)
    col = col * (ray * (1.12 - 0.45 * band))[..., None]
    alpha = np.where(band + 0.30 * rng.random((n, n)) * (1 - ray) < 0.80, 255.0, 0.0)
    rim = np.minimum(np.minimum(xx, 1 - xx - 1 / n), np.minimum(yy, 1 - yy - 1 / n)) < 2 / n
    col[rim] = (120, 226, 200)
    alpha[rim] = 255
    for k in range(9):                                   # a glint, as on the plain glass
        col[13 - k, 5 + k] = col[12 - k, 5 + k] = (214, 250, 240)
        alpha[13 - k, 5 + k] = alpha[12 - k, 5 + k] = 255
    out = np.dstack([np.clip(col, 0, 255), alpha]).astype(np.uint8)
    g = GUT * 2
    return np.pad(out, ((g, g), (g, g), (0, 0)), 'wrap')


def leafy(cell):
    """a see-through pixel gets the average colour of the others, so the smaller copies don't darken at the holes"""
    solid = cell[..., 3] > 127
    if solid.any() and not solid.all():
        cell[~solid, :3] = cell[solid][:, :3].mean(0)
    return cell


def main():
    old = np.asarray(Image.open(os.path.join(TEX, 'atlas.png')).convert('RGBA'))
    out = old.repeat(2, 0).repeat(2, 1).copy()
    names = json.load(open(os.path.join(HERE, '..', 'godot', 'assets', 'data', 'tiles.json')))['names']
    up = upright()
    done = []
    for i, name in enumerate(names):
        p = os.path.join(TEX, 'blocks_hd', '%s.png' % name)
        if not name or not os.path.exists(p):
            continue
        t = np.asarray(Image.open(p).convert('RGBA'))
        assert t.shape == (ART * 2, ART * 2, 4), (name, t.shape)
        g = GUT * 2
        if name in SINGLE:
            t = np.pad(t, ((g, g), (g, g), (0, 0)), 'edge')
        elif name in up:
            t = np.pad(np.pad(t, ((0, 0), (g, g), (0, 0)), 'wrap'), ((g, g), (0, 0), (0, 0)), 'edge')
        else:
            t = np.pad(t, ((g, g), (g, g), (0, 0)), 'wrap')
        y, x = (i // COLS) * CELL * 2, (i % COLS) * CELL * 2
        out[y:y + CELL * 2, x:x + CELL * 2] = t
        done.append(i)
    for leaf, cell in TUFTS.items():
        def at(i):
            return slice((i // COLS) * CELL * 2, (i // COLS + 1) * CELL * 2), slice((i % COLS) * CELL * 2, (i % COLS + 1) * CELL * 2)
        assert not old[(cell // COLS) * CELL:(cell // COLS + 1) * CELL, (cell % COLS) * CELL:(cell % COLS + 1) * CELL, 3].any(), 'cell %d is taken' % cell
        g = GUT * 2
        out[at(leaf)] = leafy(out[at(leaf)])
        out[at(cell)] = leafy(tuft(out[at(leaf)][g:-g, g:-g], leaf))
    for cell, kind in IVY.items():
        assert not old[(cell // COLS) * CELL:(cell // COLS + 1) * CELL, (cell % COLS) * CELL:(cell % COLS + 1) * CELL, 3].any(), 'cell %d is taken' % cell
        y, x = (cell // COLS) * CELL * 2, (cell % COLS) * CELL * 2
        out[y:y + CELL * 2, x:x + CELL * 2] = leafy(ivy(kind, cell))
    for cell, kind in BURNT.items():
        assert not old[(cell // COLS) * CELL:(cell // COLS + 1) * CELL, (cell % COLS) * CELL:(cell % COLS + 1) * CELL, 3].any(), 'cell %d is taken' % cell
        g, d = GUT * 2, names.index('dirt')
        y, x = (d // COLS) * CELL * 2 + g, (d % COLS) * CELL * 2 + g
        dirt = out[y:y + ART * 2, x:x + ART * 2]
        y, x = (cell // COLS) * CELL * 2, (cell % COLS) * CELL * 2
        out[y:y + CELL * 2, x:x + CELL * 2] = burnt(kind, dirt, 88)
    for cell, name in BARK.items():
        assert not old[(cell // COLS) * CELL:(cell // COLS + 1) * CELL, (cell % COLS) * CELL:(cell % COLS + 1) * CELL, 3].any(), 'cell %d is taken' % cell
        g = GUT * 2
        t = np.asarray(Image.open(os.path.join(TEX, 'blocks_hd', '%s.png' % name)).convert('RGBA'))
        y, x = (cell // COLS) * CELL * 2, (cell % COLS) * CELL * 2
        out[y:y + CELL * 2, x:x + CELL * 2] = np.pad(t, ((g, g), (g, g), (0, 0)), 'wrap')
    y, x = (SKYGLASS // COLS) * CELL * 2, (SKYGLASS % COLS) * CELL * 2
    assert not old[y // 2:y // 2 + CELL, x // 2:x // 2 + CELL, 3].any(), 'cell %d is taken' % SKYGLASS
    out[y:y + CELL * 2, x:x + CELL * 2] = leafy(skyglass(90))
    for cell, file in ((TROPHY_COLOURS, 'trophies.json'), (FISH_COLOURS, 'fish.json')):
        y, x = (cell // COLS) * CELL * 2, (cell % COLS) * CELL * 2
        pal = json.load(open(os.path.join(TEX, '..', file)))['palette']
        assert len(pal) <= 64 and not out[y:y + 8, x:x + CELL * 2, 3].any(), 'the rim of cell %d is taken' % cell
        for i, c in enumerate(pal):
            out[y + i // 32 * 4:y + i // 32 * 4 + 4, x + i % 32 * 4:x + i % 32 * 4 + 4] = (*c[:3], 255)
    Image.fromarray(out).save(os.path.join(TEX, 'atlas_hd.png'), optimize=True)
    json.dump(done, open(os.path.join(HERE, '..', 'godot', 'assets', 'data', 'tiles_hd.json'), 'w'))
    print('%d of %d tiles at 64 px' % (len(done), len([n for n in names if n])))


if __name__ == '__main__':
    main()
