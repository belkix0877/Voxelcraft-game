#!/usr/bin/env python3
"""Lays the Realistic preset's block pictures (tools/paint_blocks_real.py) under each other in one picture, colour in RGB
and height in alpha: godot/assets/textures/blocks_real.png, 128 px wide. world/real_blocks.gd cuts it up again.

    python3 tools/build_blocks_real.py       (then import the project once)

ORDER is what counts: it has to be RealBlocks.TILES, and a test fails when the picture doesn't fit the two folders.
"""
import os
import re
import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'godot')
SRC = os.path.join(ROOT, 'assets', 'textures', 'blocks_real')
N = 128
# whole hillsides show these: broad light and dark patches would repeat with every block and draw a grid, so they go
EVEN = {'stone', 'dirt', 'sand', 'grass_top', 'gravel', 'snow', 'sandstone_top', 'clay'}


def evened(rgb, high, by=None):
    """colour and height without what's broader than about a sixth of the tile (wrapping round, so it still repeats).
    by: take off what is broad in this other picture instead (the ores lie in the very stone round them)"""
    f = np.fft.fftfreq(N)
    low = np.exp(-(f[:, None] ** 2 + f[None, :] ** 2) * 2 * (np.pi * 11.0) ** 2)
    def broad(x): return np.fft.ifft2(np.fft.fft2(x) * low).real
    from_rgb, from_high = by or (rgb, high)
    lum = from_rgb @ np.array([0.30, 0.55, 0.15])
    rgb = rgb * (lum.mean() / np.maximum(broad(lum), 1.0))[..., None]
    b = broad(from_high)
    return np.clip(rgb, 0, 255).astype(np.uint8), np.clip(high - (b - b.mean()) * 0.7, 0, 255).astype(np.uint8)


def order():
    src = open(os.path.join(ROOT, 'world', 'real_blocks.gd'), encoding='utf-8').read()
    return re.findall(r'^\t"(\w+)":', src, re.M)


def picture(name):
    return [np.array(Image.open(os.path.join(SRC, name + end)).convert(mode).resize((N, N))).astype(float)
            for end, mode in (('.png', 'RGB'), ('_height.png', 'L'))]


def main():
    rows = []
    for name in order():
        rgb, high = picture(name)
        if name in EVEN: rgb, high = evened(rgb, high)
        elif name.endswith('_ore'): rgb = evened(rgb, high, picture('stone'))[0].astype(float)      # (their heights are on a scale of their own)
        rgb, high = rgb.astype(np.uint8), high.astype(np.uint8)
        rows.append(np.dstack([rgb, high]))
    Image.fromarray(np.vstack(rows), 'RGBA').save(os.path.join(ROOT, 'assets', 'textures', 'blocks_real.png'))
    print('%d blocks' % len(rows))


if __name__ == '__main__':
    main()
