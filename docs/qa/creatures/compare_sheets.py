"""Old and new creature sheets side by side: python3 compare_sheets.py OLD NEW OUTFILE model [model ...]
OLD and NEW are folders made by creature_sheet.gd. Old on the left, new on the right, poses down the side."""
import json, sys
from PIL import Image, ImageDraw
old, new, out, names = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
a, b = (json.load(open(f + "/numbers.json")) for f in (old, new))
blocks = []
for n in names:
    l, r = (Image.open(f"{f}/{n}.png").convert("RGB") for f in (old, new))
    im = Image.new("RGB", (90 + l.width + 12 + r.width, 24 + max(l.height, r.height)), (24, 26, 30)); d = ImageDraw.Draw(im)
    im.paste(l, (90, 24)); im.paste(r, (102 + l.width, 24))
    for x, w, s in ((90, "OLD", a[n]), (102 + l.width, "NEW", b[n])):
        d.text((x, 6), f"{n}  {w}  {s['triangles']} triangles, {s['parts']} parts, {s['animate_us']} us to animate", fill="white")
    for i, p in enumerate(b[n]["poses"]): d.text((6, 24 + i * 200 + 90), p, fill="white")
    blocks.append(im)
sheet = Image.new("RGB", (max(i.width for i in blocks), sum(i.height for i in blocks)), (24, 26, 30)); y = 0
for i in blocks: sheet.paste(i, (0, y)); y += i.height
sheet.save(out, quality=85)
