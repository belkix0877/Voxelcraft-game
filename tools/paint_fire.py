"""The fire's pictures (Dec 24, John): a 4-frame flame (64 x 256, see-through, frames one above the other, looping)
and burnt bark, side and end, for what a fire leaves of a tree trunk or a log block.
Run: python3 -I tools/paint_fire.py   (writes into godot/assets/textures/blocks_hd/)"""
import os
import sys
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import paint_blocks_hd as hd  # noqa: E402

N = hd.N
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'godot', 'assets', 'textures', 'blocks_hd')


def _scroll(field, dy):
    return np.roll(field, -dy, axis=0)


def flame(rng, frames=4):
    """frames one above the other; each frame moves the flame's noise up a quarter of the tile, so frame 4 runs into 1"""
    ys, xs = np.mgrid[0:N, 0:N]
    u = (xs + 0.5) / N - 0.5
    h = (ys + 0.5) / N                                   # 0 at the top, 1 at the bottom
    tongues = hd.stretched_noise(8, 4, rng) * 0.65 + hd.stretched_noise(16, 8, rng) * 0.35   # columns of flame that rise and fall
    flick = hd.fbm(rng, (4, 8, 16), [1, 0.6, 0.35])
    out = []
    for f in range(frames):
        dy = f * N // frames
        t = _scroll(tongues, dy)
        k = _scroll(flick, dy)
        sway = (k - 0.5) * 0.12 * (1 - h)                 # the tips lean a little, the base stays put
        width = 0.47 * np.clip(h, 0.02, 1) ** 0.4
        body = np.clip(1 - np.abs(u - sway) / width, 0, 1)
        heat = body ** 0.7 * (0.25 + 1.15 * t ** 1.4) * (0.5 + 0.5 * h) - (1 - h) * 0.36 + (k - 0.5) * 0.2
        heat = np.where(h > 0.9, np.maximum(heat, body * 0.9), heat)   # a solid bed of flame along the bottom
        rgba = np.zeros((N, N, 4))
        bands = [(0.82, (255, 246, 196, 255)), (0.62, (255, 214, 92, 255)), (0.42, (250, 146, 40, 245)),
                 (0.24, (214, 74, 22, 220)), (0.1, (150, 34, 14, 150))]
        for lim, col in reversed(bands):
            rgba = np.where((heat > lim)[..., None], np.array(col, float)[None, None, :], rgba)
        out.append(rgba)
    return np.clip(np.concatenate(out, axis=0), 0, 255).astype(np.uint8)


def charred_side(rng):
    """burnt bark (Alex's ask): the oak bark's own long upright furrows, gone matt black, grey ash on the ridges,
    and a few of the deepest cracks still glowing a dull red"""
    base = hd.t_oak_log(rng, (40, 35, 32), moss=False)[0]          # the oak's own bark, gone black
    lum = base.mean(axis=2)
    lo, hi = np.percentile(lum, 12), np.percentile(lum, 80)
    ridge = np.clip((lum - lo) / max(1.0, hi - lo), 0, 1)              # 0 deep in a furrow, 1 on a ridge top
    fine = hd.fbm(rng, (16, 32), [1, 0.7])
    img = hd.colour([46, 41, 38], 0.42 + 0.7 * ridge + 0.12 * (fine - 0.5))
    # charring splits the ridges across into short blocks: a thin dark line every few pixels up each ridge
    ys, xs = np.mgrid[0:N, 0:N]
    offs = rng.integers(0, 7, size=N // 3 + 2)[xs // 3]
    step = rng.integers(6, 10, size=N // 3 + 2)[xs // 3]
    nick = (((ys + offs) % step) == 0) & (ridge > 0.45)
    img = np.where(nick[..., None], img * 0.42, img)
    ash = (ridge > 0.84) & (fine > 0.58) & ~nick
    img = np.where(ash[..., None], hd.colour([98, 94, 90], 0.85 + 0.3 * (fine - 0.5)), img)
    spots = hd.fbm(rng, (4, 8, 16), [1, 0.6, 0.4])
    glow = (ridge < 0.22) & (spots > np.percentile(spots, 93))            # a few embers deep in the furrows
    heat = np.clip((spots - np.percentile(spots, 93)) * 14, 0, 1)
    img = np.where(glow[..., None], hd.mix([92, 22, 10], [170, 54, 20], heat), img)
    return np.clip(img, 0, 255)


def charred_end(rng):
    """the cut end: dark burnt wood with its rings still showing, a black char rim, splits out from the heart"""
    img = hd.t_oak_log_top(rng, (58, 44, 36), lambda r: (charred_side(r), None))[0]
    ys, xs = np.mgrid[0:N, 0:N]
    c = N / 2 - 0.5
    r = np.sqrt((ys - c) ** 2 + (xs - c) ** 2) / N
    img = img * (0.62 + 0.38 * np.clip(1 - r * 1.6, 0, 1))[..., None]   # darker toward the burnt rim
    ang = np.arctan2(ys - c, xs - c)
    a_start = rng.random() * 2 * np.pi
    for i in range(5):                                    # splits from the heart that charring opens, spread round it
        a0 = a_start + i * 2 * np.pi / 5 + (rng.random() - 0.5) * 0.7
        reach = 0.22 + rng.random() * 0.2
        split = (np.abs(np.angle(np.exp(1j * (ang - a0)))) < 0.03 + r * 0.05) & (r > 0.04) & (r < reach)
        img = np.where(split[..., None], np.array([12, 10, 9])[None, None, :], img)
    return np.clip(img, 0, 255)


def main():
    rng = np.random.default_rng(2412)
    Image.fromarray(flame(rng), 'RGBA').save(os.path.join(OUT, 'fire.png'))
    Image.fromarray(charred_side(np.random.default_rng(2413)).astype(np.uint8), 'RGB').save(os.path.join(OUT, 'burnt_bark.png'))
    Image.fromarray(charred_end(np.random.default_rng(2414)).astype(np.uint8), 'RGB').save(os.path.join(OUT, 'burnt_bark_top.png'))
    print('wrote fire.png (64x256), burnt_bark.png, burnt_bark_top.png')


if __name__ == '__main__':
    main()
