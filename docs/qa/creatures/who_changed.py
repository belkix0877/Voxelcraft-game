"""Which models use the skin pixels that changed: python3 who_changed.py OLD_characters.png NEW_characters.png characters.json"""
import json, sys
import numpy as np
from PIL import Image
a, b = (np.array(Image.open(f).convert("RGBA")) for f in sys.argv[1:3])
rows = max(a.shape[0], b.shape[0]); a, b = (np.pad(i, ((0, rows - i.shape[0]), (0, 0), (0, 0))) for i in (a, b))   # an older, shorter skin: its rows still line up
d = (a != b).any(2); c = json.load(open(sys.argv[3])); S = np.array([d.shape[1], d.shape[0]])
def mark(o, m):
    if isinstance(o, dict):
        if "uv" in o:
            uv = np.array(o["uv"], float).reshape(-1, 2); uv[:, 1] = 1 - uv[:, 1]
            for i in range(0, len(uv), 4):
                q = uv[i:i + 4] * S; x0, y0 = np.floor(q.min(0)).astype(int); x1, y1 = np.ceil(q.max(0)).astype(int); m[y0:y1, x0:x1] = True
        else:
            for v in o.values(): mark(v, m)
    elif isinstance(o, list):
        for v in o: mark(v, m)
left = d.copy()
for name, node in list(c["geo"].items()) + [("armour", c["armor"])]:
    m = np.zeros_like(d); mark(node, m)
    if (d & m).any(): print(f"{name}: {int((d & m).sum())} pixels changed")
    left &= ~m
print(f"used by no model (edge padding): {int(left.sum())}")
