#!/usr/bin/env python3
"""Paints the Realistic preset's block textures at 128 px: a colour picture and a height picture per block.

    python3 -I tools/paint_blocks_real.py [out_dir]

Writes <out_dir>/<name>.png (colour, RGB) and <out_dir>/<name>_height.png (grey, white = high), plus _preview.png.
Default out_dir: godot/assets/textures/blocks_real (it holds a .gdignore until Alex wires it in).
The colour comes from the same painters as the 64 px tiles (tools/paint_blocks_hd.py), run at 128 px, so the two
looks match; the height is built from the same shapes: mortar and board gaps sit low, stones and pebbles stand up,
bark furrows are deep, sand ripples are gentle. Every picture repeats cleanly at all four edges, like the 64 px tiles.
Our own art, made only from code here.
"""
import os
import sys
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import paint_blocks_hd as hd  # noqa: E402

R = 128
hd.N = R    # every helper in paint_blocks_hd reads N when it runs, so this paints at 128 px


def lum(img):
    return (img[..., 0] * 0.3 + img[..., 1] * 0.59 + img[..., 2] * 0.11) / 255.0


def blur(h, k=1):
    """a small box blur that wraps, so the height is smooth but still tiles"""
    out = h.copy()
    for _ in range(k):
        out = (out + np.roll(out, 1, 0) + np.roll(out, -1, 0) + np.roll(out, 1, 1) + np.roll(out, -1, 1)) / 5.0
    return out


def norm(h):
    h = h - h.min()
    return h / max(h.max(), 1e-6)


def seed(name):
    return np.random.default_rng(sum((i + 1) * ord(c) for i, c in enumerate(name)) * 7919 % (2 ** 31))


def detail(img, rng, k=0.14, flecks=0):
    """the finest grain, which the 64 px painters leave to the pixel size: noise at 2 to 4 px and a scatter of flecks"""
    fine = hd.fbm(rng, (32, 64), [1, 0.8])
    img = img * (1 + k * (fine - 0.5))[..., None]
    for _ in range(flecks):
        y, x = rng.integers(0, R, 2)
        img[y, x] = img[y, x] * (1.2 if rng.random() < 0.5 else 0.7)
    return img, fine


def stone():
    img = hd.t_stone(seed('stone'))[0]
    img, fine = detail(img, seed('stone_d'), 0.2, 500)
    h = 0.45 * hd.fbm(seed('stone_h'), (2, 4, 8), [1, 0.7, 0.4]) + 0.35 * lum(img) + 0.2 * fine
    return img, blur(h, 1)


def bricks():
    img = hd._bricks(seed('bricks'), [158, 82, 62], [176, 166, 150], rows=8, per=4)
    img, _ = detail(img, seed('bricks_d'), 0.16, 300)
    ys, xs = np.mgrid[0:R, 0:R]
    hrow, w = R // 8, R // 4
    off = ((ys // hrow) % 2) * (w // 2)
    gap = ((ys % hrow) >= hrow - 2) | (((xs + off) % w) >= w - 2)
    # each brick slightly domed, its edges rounded down into the mortar
    dy = np.minimum(ys % hrow, hrow - 2 - ys % hrow) / (hrow / 2.0)
    dx = np.minimum((xs + off) % w, w - 2 - (xs + off) % w) / (w / 2.0)
    dome = np.clip(np.minimum(dy, dx) * 3, 0, 1) ** 0.5
    h = np.where(gap, 0.12, 0.7 + 0.25 * dome + 0.08 * (hd.fbm(seed('bricks_h'), (16, 32)) - 0.5))
    return img, blur(h, 1)


def planks():
    img = hd.t_oak_planks(seed('oak_planks'))[0]
    img = img * (1 + 0.1 * (hd.stretched_noise(2, 128, seed('planks_d')) - 0.5))[..., None]     # fine grain lines
    ys, xs = np.mgrid[0:R, 0:R]
    hrow = R // 4
    gap = (ys % hrow) >= hrow - 2
    grain = hd.stretched_noise(4, 64, seed('planks_h'))
    cup = 1 - 0.15 * (((ys % hrow) / (hrow - 2.0)) - 0.5) ** 2 * 4      # boards cup a little across their width
    h = np.where(gap, 0.05, 0.7 * cup + 0.18 * grain + 0.1 * lum(img))
    return img, blur(h, 1)


def bark():
    rng = seed('oak_log')
    img = hd.t_oak_log(rng)[0]
    img, _ = detail(img, seed('bark_d'), 0.16, 0)
    ridges = hd.stretched_noise(20, 2, seed('bark_h')) * 0.6 + hd.stretched_noise(40, 4, seed('bark_h2')) * 0.4
    h = 0.6 * ridges + 0.4 * lum(img)
    return img, blur(h, 1)


def dirt():
    img = hd._dirt(seed('dirt'))
    rng = seed('dirt_d')
    img, fine = detail(img, rng, 0.18, 300)
    d1, d2, idx = hd.worley(hd.jittered_points(18, rng, 1.0))      # small pebbles that stand up from the soil
    rnd = rng.random(18 * 18)
    peb = (d1 < 1.6) & (rnd[idx] < 0.18)
    img = np.where(peb[..., None], np.array([150, 124, 96])[None, None, :] * (0.7 + 0.5 * rnd[idx])[..., None] * (1.08 - d1[..., None] * 0.12), img)
    h = 0.4 * hd.fbm(seed('dirt_h'), (4, 8, 16), [1, 0.7, 0.5]) + 0.3 * lum(img) + 0.15 * fine + 0.35 * np.where(peb, 1 - d1 / 1.6, 0)
    return img, blur(h, 1)


def sand():
    img = hd.t_sand(seed('sand'))[0]
    ys, xs = np.mgrid[0:R, 0:R]
    ripple = np.sin(2 * np.pi * (2 * xs + 3 * ys) / R + 2.0 * hd.value_noise(4, seed('sand_h')))
    img, fine = detail(img, seed('sand_d'), 0.12, 400)
    h = 0.5 + 0.12 * ripple + 0.25 * (fine - 0.5) + 0.15 * (lum(img) - 0.5)
    return img, blur(h, 1)


BLOCKS = {'stone': stone, 'bricks': bricks, 'oak_planks': planks, 'oak_log': bark, 'dirt': dirt, 'sand': sand}


def main():
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(root, 'godot', 'assets', 'textures', 'blocks_real')
    os.makedirs(out, exist_ok=True)
    if out.endswith('blocks_real') and not os.path.exists(os.path.join(out, '.gdignore')):
        open(os.path.join(out, '.gdignore'), 'w').close()
    prev = Image.new('RGB', (len(BLOCKS) * (R + 8) + 8, 2 * R + 24), (52, 52, 52))
    for k, (name, fn) in enumerate(BLOCKS.items()):
        img, h = fn()
        img = np.clip(np.round(img), 0, 255).astype(np.uint8)
        hh = (norm(h) * 255).astype(np.uint8)
        Image.fromarray(img, 'RGB').save(os.path.join(out, name + '.png'))
        Image.fromarray(hh, 'L').save(os.path.join(out, name + '_height.png'))
        prev.paste(Image.fromarray(img, 'RGB'), (8 + k * (R + 8), 8))
        prev.paste(Image.fromarray(hh, 'L').convert('RGB'), (8 + k * (R + 8), R + 16))
    prev.save(os.path.join(out, '_preview.png'))
    print('wrote %d blocks (colour + height) to %s' % (len(BLOCKS), out))


if __name__ == '__main__':
    main()
