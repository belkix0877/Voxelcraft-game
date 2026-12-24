#!/usr/bin/env python3
"""Lays two sets of pictures side by side: pairs.py BEFORE_FOLDER AFTER_FOLDER OUT.jpg [spot,spot...] [width of each]
Left is before, right is after. Prints how much each spot changed (0 = the same picture, 1 = as different as can be)."""
import json, os, sys
from PIL import Image, ImageChops, ImageDraw, ImageStat
a, b, out = sys.argv[1:4]
names = sys.argv[4].split(",") if len(sys.argv) > 4 and sys.argv[4] else [n[:-4] for n in sorted(os.listdir(a)) if n.endswith(".png") and os.path.exists(os.path.join(b, n))]
W = int(sys.argv[5]) if len(sys.argv) > 5 else 800
rows = []
for n in names:
    x, y = (Image.open(os.path.join(d, n + ".png")).convert("RGB") for d in (a, b))
    diff = sum(ImageStat.Stat(ImageChops.difference(x, y.resize(x.size))).mean) / 3 / 255
    print(f"{n:12s} changed {diff:.3f}")
    H = round(x.height * W / x.width)
    row = Image.new("RGB", (W * 2 + 6, H), "white")
    row.paste(x.resize((W, H), Image.LANCZOS), (0, 0)); row.paste(y.resize((W, H), Image.LANCZOS), (W + 6, 0))
    d = ImageDraw.Draw(row); d.text((8, 6), n + "  before", fill="yellow"); d.text((W + 14, 6), "after", fill="yellow")
    rows.append(row)
sheet = Image.new("RGB", (rows[0].width, sum(r.height + 6 for r in rows)), "white")
y = 0
for r in rows:
    sheet.paste(r, (0, y)); y += r.height + 6
sheet.save(out, quality=88)
