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
    Image.fromarray(out).save(os.path.join(TEX, 'atlas_hd.png'), optimize=True)
    json.dump(done, open(os.path.join(HERE, '..', 'godot', 'assets', 'data', 'tiles_hd.json'), 'w'))
    print('%d of %d tiles at 64 px' % (len(done), len([n for n in names if n])))


if __name__ == '__main__':
    main()
