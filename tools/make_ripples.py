#!/usr/bin/env python3
"""Makes godot/assets/look/ripples.png, the surface of the water: a tile that repeats without a seam. Red and green are
the slope of the surface (0.5 = flat), blue is its height (used for foam). Waves of many lengths and directions, all of
them whole numbers of waves across the tile, with random starts: nothing drawn, nothing borrowed."""
import os
import numpy as np
from PIL import Image
N = 256
rng = np.random.default_rng(11)
y, x = np.mgrid[0:N, 0:N] / N * 2 * np.pi
h = np.zeros((N, N))
for _ in range(150):
    kx, ky = rng.integers(-22, 23, 2)
    k = np.hypot(kx, ky)
    if k < 2.0: continue
    wind = 0.45 + 0.55 * abs(kx * 0.86 + ky * 0.5) / k          # more waves run with the wind than across it
    h += wind * k ** -1.15 * np.sin(kx * x + ky * y + rng.uniform(0, 2 * np.pi))
h = (h - h.mean()) / h.std()
h = np.sign(h) * np.abs(h) ** 0.9 + 0.12 * h * np.abs(h)        # crests a little sharper than troughs
gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)); gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0))
s = 0.5 / np.percentile(np.abs(np.stack([gx, gy])), 99.5)
im = np.stack([0.5 + gx * s, 0.5 + gy * s, np.clip(0.5 + h / 6, 0, 1)], -1)
p = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", "godot", "assets", "look", "ripples.png"))
Image.fromarray((np.clip(im, 0, 1) * 255 + 0.5).astype("uint8")).save(p); print("wrote", p)
