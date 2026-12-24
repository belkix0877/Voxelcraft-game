#!/usr/bin/env python3
"""Makes godot/assets/look/clouds.png, the map the sky's clouds are built from: a tile that repeats without a seam.
Red   how much cloud stands here, evenly spread from 0 to 1, so "half the sky covered" is simply everything above 0.5:
      large banks broken into rounded heaps of several sizes.
Green finer heaps, which nibble at the edges.
Blue  thin high streaks combed out by the wind.
All worked out from random points and waves: nothing drawn, nothing borrowed."""
import os
import numpy as np
from PIL import Image
N = 1024
rng = np.random.default_rng(29)
y, x = np.mgrid[0:N, 0:N] / N

def waves(lo, hi, slope, stretch=(1.0, 1.0)):
    """smooth noise that repeats: random waves, lo..hi of them across the tile"""
    f = np.fft.fftfreq(N, 1.0 / N)
    ky, kx = np.meshgrid(f, f, indexing="ij")
    k = np.hypot(kx * stretch[0], ky * stretch[1])
    a = np.where((k >= lo) & (k <= hi), np.maximum(k, 1e-6) ** -slope, 0.0)
    h = np.fft.ifft2(a * np.exp(2j * np.pi * rng.random((N, N)))).real
    return (h - h.mean()) / h.std()

def heaps(cells):
    """round heaps: 1 in the middle of each, falling to 0 where two meet"""
    pts = rng.random((cells, cells, 2))
    cx, cy = np.floor(x * cells).astype(int), np.floor(y * cells).astype(int)
    best = np.full((N, N), 9.0)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            p = pts[(cy + dy) % cells, (cx + dx) % cells]
            d = (cx + dx + p[..., 0] - x * cells) ** 2 + (cy + dy + p[..., 1] - y * cells) ** 2
            best = np.minimum(best, d)
    return np.clip(1.0 - best, 0, 1)

def even(h):
    """spreads the values evenly over 0..1"""
    r = np.empty(N * N)
    r[np.argsort(h, axis=None)] = np.linspace(0, 1, N * N)
    return r.reshape(N, N)

# bend the grid a little, so the heaps aren't perfect circles
bx, by = waves(3, 20, 1.8) * 0.006, waves(3, 20, 1.8) * 0.006
x, y = (x + bx) % 1.0, (y + by) % 1.0
body = even(0.62 * waves(2, 9, 1.3) + 2.1 * heaps(11) + 1.05 * heaps(23) + 0.5 * heaps(47) + 0.2 * heaps(97))
fine = even(heaps(61) + 0.55 * heaps(127) + 0.25 * heaps(211))
streak = even(waves(3, 160, 1.25, (0.22, 1.0)) + 0.9 * waves(2, 6, 1.0)) ** 2
p = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", "godot", "assets", "look", "clouds.png"))
im = np.clip(np.stack([body, fine, streak], -1), 0, 1) * 255 + 0.5
Image.fromarray(im.astype("uint8")).save(p, optimize=True)
print("wrote", p, os.path.getsize(p) // 1024, "KB")
