"""The fire's pictures (Dec 24, John): a 4-frame flame (64 x 256, see-through, frames one above the other, looping)
and a charred log, side and end, for what a fire leaves of a tree trunk or a log block.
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
    """a burnt trunk: deep black with the square checks that charred wood splits into, grey ash on the raised blocks"""
    ys, xs = np.mgrid[0:N, 0:N]
    S = N / 64.0
    rows = []
    y = 0
    while y < N:                                          # rows of checks, 5 to 9 px tall, wrapping top to bottom
        hgt = int(rng.integers(5, 10) * S)
        rows.append((y, min(N, y + hgt)))
        y += hgt
    crack = np.zeros((N, N), bool)
    dome = np.zeros((N, N))
    for (a, b) in rows:
        crack[a, :] = True
        x = int(rng.integers(0, 8 * S))
        while x < N + 12 * S:                             # each row split at its own places across
            w = int(rng.integers(6, 13) * S)
            x0, x1 = x, x + w
            for xx in range(x0, x1):
                cx = xx % N
                fy = (ys[a:b, cx] - a) / max(1, b - a - 1)
                fx = (xx - x0) / max(1, w - 1)
                dome[a:b, cx] = 1 - ((fy - 0.4) ** 2 + (fx - 0.45) ** 2) * 2.2
            crack[a:b, x1 % N] = True
            x = x1
    fine = hd.fbm(rng, (16, 32), [1, 0.6])
    img = hd.colour([30, 26, 24], 0.65 + 0.5 * np.clip(dome, 0, 1) + 0.25 * (fine - 0.5))
    ash = (dome > 0.62) & (hd.fbm(rng, (4, 8)) > 0.66) & (fine > 0.45)
    img = np.where(ash[..., None], hd.colour([92, 88, 84], 0.8 + 0.3 * fine), img)
    sheen = (dome > 0.78) & (fine > 0.62)                   # the glassy shine charcoal has
    img = np.where(sheen[..., None], img * 1.35, img)
    img = np.where(crack[..., None], np.array([10, 8, 8])[None, None, :], img)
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
    Image.fromarray(charred_side(np.random.default_rng(2413)).astype(np.uint8), 'RGB').save(os.path.join(OUT, 'charred_log.png'))
    Image.fromarray(charred_end(np.random.default_rng(2414)).astype(np.uint8), 'RGB').save(os.path.join(OUT, 'charred_log_top.png'))
    print('wrote fire.png (64x256), charred_log.png, charred_log_top.png')


if __name__ == '__main__':
    main()
