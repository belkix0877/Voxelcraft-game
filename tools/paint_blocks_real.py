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
    img = hd.t_stone(seed('stone'), cracks=False)[0]           # no cracks: one per block repeated across a cave floor (Mike)
    img, fine = detail(img, seed('stone_d'), 0.2, 500)
    h = 0.45 * hd.fbm(seed('stone_h'), (2, 4, 8), [1, 0.7, 0.4]) + 0.35 * lum(img) + 0.2 * fine
    return img, blur(h, 1)


def bricks_of(name, base, mortar, rows, per, mortar_px):
    img = hd._bricks(seed(name), base, mortar, rows=rows, per=per)
    img, _ = detail(img, seed(name + '_d'), 0.16, 300)
    ys, xs = np.mgrid[0:R, 0:R]
    hrow, w = R // rows, R // per
    off = ((ys // hrow) % 2) * (w // 2)
    gap = ((ys % hrow) >= hrow - 3) | (((xs + off) % w) >= w - 3)              # mortar 3 px wide at 128 (Alex)
    mfine = hd.fbm(seed(name + '_m'), (32, 64), [1, 0.8])
    img = np.where(gap[..., None], np.asarray(mortar_px, float)[None, None, :] * (0.88 + 0.22 * mfine[..., None]), img)
    # each brick slightly domed, its edges rounded down into the mortar
    dy = np.minimum(ys % hrow, hrow - 3 - ys % hrow) / (hrow / 2.0)
    dx = np.minimum((xs + off) % w, w - 3 - (xs + off) % w) / (w / 2.0)
    dome = np.clip(np.minimum(dy, dx) * 3, 0, 1) ** 0.5
    h = np.where(gap, 0.12, 0.7 + 0.25 * dome + 0.08 * (hd.fbm(seed(name + '_h'), (16, 32)) - 0.5))
    return img, blur(h, 1)


def bricks():
    return bricks_of('bricks', [158, 82, 62], [176, 166, 150], 8, 4, (196, 188, 172))


def planks_of(name, base):
    img = hd.t_oak_planks(seed(name), base)[0]
    img = img * (1 + 0.1 * (hd.stretched_noise(2, 128, seed(name + '_d')) - 0.5))[..., None]     # fine grain lines
    ys, xs = np.mgrid[0:R, 0:R]
    hrow = R // 4
    gap = (ys % hrow) >= hrow - 2
    grain = hd.stretched_noise(4, 64, seed(name + '_h'))
    cup = 1 - 0.15 * (((ys % hrow) / (hrow - 2.0)) - 0.5) ** 2 * 4      # boards cup a little across their width
    L = lum(img)
    joint = L < 0.62 * np.median(L)                                     # the boards' end joints and nail holes sink too
    h = np.where(gap | joint, 0.08, 0.7 * cup + 0.18 * grain + 0.1 * L)
    return img, blur(h, 1)


def planks():
    return planks_of('oak_planks', (178, 136, 84))


def bark():
    rng = seed('oak_log')
    img = hd.t_oak_log(rng)[0]
    img, _ = detail(img, seed('bark_d'), 0.16, 0)
    return img, bark_height(img)


def bark_height(img):
    """the bark's own plates and furrows, from its picture: plates stand up, furrows sink (Alex: keep the 64 px plates)"""
    L = blur(lum(img), 1)
    return blur(0.85 * norm(L) + 0.15 * hd.fbm(seed('bark_h'), (32, 64), [1, 0.7]), 1)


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



# ── second set (Alex's list, most seen first) ──
def from_hd(name, fn, k=0.16, flecks=200, smooth=1, shape=None):
    img = fn(seed(name))[0]
    img, fine = detail(img, seed(name + '_d'), k, flecks)
    h = 0.75 * norm(blur(lum(img), smooth)) + 0.25 * fine
    if shape is not None:
        h = shape(img, h)
    return img, blur(h, 1)


def grass_top():
    img = hd.t_grass_top(seed('grass_top'))[0]
    img, fine = detail(img, seed('grass_top_d'), 0.2, 600)
    blades = hd.fbm(seed('grass_top_b'), (32, 64), [1, 1])
    return img, blur(0.5 * norm(lum(img)) + 0.5 * blades, 1)


def grass_side():
    img = hd.t_grass_side(seed('grass_side'))[0]
    img, fine = detail(img, seed('grass_side_d'), 0.16, 300)
    g = img[..., 1] > img[..., 0] * 1.15                                   # the turf stands proud of the soil
    h = np.where(g, 0.7 + 0.3 * fine, 0.3 + 0.4 * norm(lum(img)) * 0.6)
    return img, blur(h, 1)


def ore(name, cols, size, count):
    """nuggets on the very same stone as stone.png, grain and all, so an ore block shows no square edge (Mike)"""
    base = stone()[0]
    keep = hd.t_stone
    hd.t_stone = lambda rng, cracks=True: (base.copy(), None)       # _ore paints its nuggets onto this
    try:
        img = hd._ore(seed(name), cols, size, count)[0]
    finally:
        hd.t_stone = keep
    nug = np.abs(img - base).sum(axis=2) > 40                              # nuggets stand up out of the rock
    h = stone()[1] * 0.75 + 0.35 * nug
    return img, blur(h, 1)


def voidstone():
    img = hd.t_voidstone(seed('voidstone'))[0]
    img, fine = detail(img, seed('voidstone_d'), 0.1, 100)
    seam = lum(img) < np.percentile(lum(img), 8)                           # the cracks between its plates sit low
    h = np.where(seam, 0.1, 0.6 * norm(blur(lum(img), 2)) + 0.3 * fine)
    return img, blur(h, 1)


def basalt_side():
    img = hd.t_basalt_side(seed('basalt_side'))[0]
    img, fine = detail(img, seed('basalt_side_d'), 0.14, 200)
    L = lum(img)
    seam = L < np.percentile(L, 12)
    h = np.where(seam, 0.0, 0.55 + 0.35 * norm(blur(L, 2)) + 0.1 * fine)  # strong columns: deep joints between
    return img, blur(h, 1)


def snow():
    img = hd.t_snow(seed('snow'))[0]
    img, fine = detail(img, seed('snow_d'), 0.06, 0)
    h = 0.6 * hd.fbm(seed('snow_h'), (2, 4, 8), [1, 0.6, 0.3]) + 0.4 * fine
    return img, blur(h, 2)


SECOND = {
    'grass_side': grass_side, 'grass_top': grass_top,
    'cobble': lambda: from_hd('cobble', hd.t_cobble, 0.16, 300, 2),
    'gravel': lambda: from_hd('gravel', hd.t_gravel, 0.18, 400, 1),
    'birch_log': lambda: (lambda im: (im, bark_height(im)))(detail(hd.t_birch_log(seed('birch_log'))[0], seed('birch_log_d'), 0.12, 0)[0]),
    'pine_log': lambda: (lambda im: (im, bark_height(im)))(detail(hd.t_pine_log(seed('pine_log'))[0], seed('pine_log_d'), 0.16, 0)[0]),
    'oak_log_top': lambda: from_hd('oak_log_top', hd.t_oak_log_top, 0.12, 0, 1),
    'birch_log_top': lambda: from_hd('birch_log_top', lambda r: hd.t_oak_log_top(r, (214, 190, 140), hd.t_birch_log), 0.12, 0, 1),
    'pine_log_top': lambda: from_hd('pine_log_top', lambda r: hd.t_oak_log_top(r, (170, 128, 84), hd.t_pine_log), 0.12, 0, 1),
    'birch_planks': lambda: planks_of('birch_planks', (206, 182, 128)),
    'pine_planks': lambda: planks_of('pine_planks', (128, 92, 58)),
    'stonebrick': lambda: bricks_of('stonebrick', [124, 122, 118], [80, 78, 74], 4, 2, (96, 94, 90)),
    'sandstone_side': lambda: from_hd('sandstone_side', hd.t_sandstone_side, 0.14, 200, 2),
    'sandstone_top': lambda: from_hd('sandstone_top', hd.t_sandstone_top, 0.12, 300, 2),
    'snow': snow,
    'coal_ore': lambda: ore('coal_ore', [[26, 24, 24], [40, 38, 38]], (2.4, 3.8), 9),
    'iron_ore': lambda: ore('iron_ore', [[208, 166, 132], [184, 140, 110]], (2.2, 3.6), 8),
    'gold_ore': lambda: ore('gold_ore', [[252, 214, 76], [232, 180, 44]], (1.8, 3.0), 8),
    'diamond_ore': lambda: ore('diamond_ore', [[110, 238, 232], [178, 252, 248]], (1.8, 2.8), 6),
}

def sink_veins(img, h):
    """the Emberdeep's hot cracks are deep, though they're bright"""
    vein = (img[..., 0] > img[..., 1] * 1.7) | (lum(img) < 0.22)
    return np.where(vein, 0.05, h)


def ashstone():
    """hot cracks bright and wide again at 128 px (Alex), and sunk"""
    img = hd.t_ashstone(seed('ashstone'))[0]
    img, fine = detail(img, seed('ashstone_d'), 0.16, 300)
    hot = img[..., 0] > img[..., 1] * 1.7
    glow = blur(hot.astype(float), 2) > 0.15                                 # a halo round each hot crack
    img = np.where(glow[..., None] & ~hot[..., None], img * np.array([1.25, 0.9, 0.75])[None, None, :], img)
    img = np.where(hot[..., None], np.array([255, 120, 40])[None, None, :] * (0.85 + 0.3 * fine[..., None]), img)
    h = sink_veins(img, 0.75 * norm(blur(lum(img), 1)) + 0.25 * fine)
    return np.clip(img, 0, 255), blur(h, 1)


# third set (Alex's "more later" list; the table and furnace tops keep 64 px: their parts are drawn at fixed sizes)
THIRD = {
    'snow_side': lambda: from_hd('snow_side', hd.t_snow_side, 0.12, 200, 1),
    'mossy_cobble': lambda: from_hd('mossy_cobble', hd.t_mossy_cobble, 0.16, 300, 2),
    'basalt_side': basalt_side,
    'basalt_top': lambda: from_hd('basalt_top', hd.t_basalt_top, 0.14, 200, 2),
    'ashstone': ashstone,
    'voidstone': voidstone,
    'clay': lambda: from_hd('clay', hd.t_clay, 0.1, 100, 2),
    'furnace_side': lambda: bricks_of('furnace_side', [118, 116, 112], [70, 68, 64], 4, 2, (82, 80, 76)),
}


BLOCKS = {'stone': stone, 'bricks': bricks, 'oak_planks': planks, 'oak_log': bark, 'dirt': dirt, 'sand': sand}
BLOCKS.update(SECOND)
BLOCKS.update(THIRD)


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
