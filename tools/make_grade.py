#!/usr/bin/env python3
"""Makes the game's film grade, godot/assets/look/grade.png: a 32 x 32 x 32 table of colours as 32 slices side by side
(red across, green down, blue from slice to slice). The picture's last pass looks every colour up in it.
Use grade(rgb array 0..1) on a screenshot to try a change without starting the game: make_grade.py IN.png OUT.png"""
import sys, os
import numpy as np
from PIL import Image
LUM = np.array([0.2126, 0.7152, 0.0722])

def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

def grade(c):
    c = np.asarray(c, float)
    r, g, b = c[..., 0], c[..., 1], c[..., 2]
    # living greens: neon grass leans to olive and gives up some colour
    green = smooth(0.02, 0.30, g - np.maximum(r, b))[..., None]
    l = (c @ LUM)[..., None]
    olive = np.stack([r + 0.20 * (g - r), g * 0.93, b * 0.92], -1)
    c = c * (1 - green) + (l + (olive - l) * 0.90) * green
    # pure blues lean to sea-green and calm down
    blue = smooth(0.12, 0.50, b - np.maximum(r, g))[..., None]
    r, g, b = c[..., 0], c[..., 1], c[..., 2]
    l = (c @ LUM)[..., None]
    sea = np.stack([r, g + 0.16 * (b - g), b * 0.94], -1)
    c = c * (1 - blue) + (l + (sea - l) * 0.86) * blue
    # film: a toe that keeps black black, more contrast in the middle, a soft shoulder
    l = (c @ LUM)[..., None]
    lc = np.clip(l, 0, 1)
    s = lc + 0.62 * lc * (1 - lc) * (lc - 0.40)
    c = c * (0.75 * s / np.maximum(l, 1e-4) + 0.25) + (s - l) * 0.25
    # split tone: cool shadows, warm lights (brightness kept)
    l = np.clip((c @ LUM)[..., None], 0, 1)
    cool = np.array([0.955, 1.005, 1.075]); warm = np.array([1.022, 1.0, 0.955])
    t = cool / (cool @ LUM) * (1 - smooth(0.05, 0.6, l)) + warm / (warm @ LUM) * smooth(0.05, 0.6, l)
    sat = np.max(c, -1, keepdims=True) - np.min(c, -1, keepdims=True)
    k = 0.9 * (1 - smooth(0.80, 1.0, l)) * (0.45 + 0.55 * smooth(0.0, 0.15, sat))      # greys and whites stay nearly neutral
    return np.clip(c * (1 + (t - 1) * k), 0, 1)

def table(n=32):
    # the engine reads the table without a half-step offset: entry i sits at (i + 0.5) / n, and the ends hold
    v = (np.arange(n) + 0.5) / n; v[0] = 0.25 / n; v[-1] = 1.0
    b, g, r = np.meshgrid(v, v, v, indexing="ij")
    return grade(np.stack([r, g, b], -1))

if __name__ == "__main__":
    if len(sys.argv) == 3:
        im = np.asarray(Image.open(sys.argv[1]).convert("RGB")) / 255.0
        Image.fromarray((grade(im) * 255 + 0.5).astype("uint8")).save(sys.argv[2])
    else:
        t = table(); n = len(t)
        out = np.concatenate([t[i] for i in range(n)], axis=1)
        p = os.path.join(os.path.dirname(__file__), "..", "godot", "assets", "look", "grade.png")
        Image.fromarray((out * 255 + 0.5).astype("uint8")).save(p); print("wrote", os.path.normpath(p))
