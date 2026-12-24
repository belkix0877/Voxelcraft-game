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
SINGLE = {'door_top', 'door_bottom', 'ladder'}     # never beside itself in a way that must meet


def upright():
    spec = importlib.util.spec_from_file_location('hd', os.path.join(HERE, 'paint_blocks_hd.py'))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m.UPRIGHT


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
    Image.fromarray(out).save(os.path.join(TEX, 'atlas_hd.png'), optimize=True)
    json.dump(done, open(os.path.join(HERE, '..', 'godot', 'assets', 'data', 'tiles_hd.json'), 'w'))
    print('%d of %d tiles at 64 px' % (len(done), len([n for n in names if n])))


if __name__ == '__main__':
    main()
