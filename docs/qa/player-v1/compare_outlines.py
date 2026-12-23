"""Compare two runs of player_poses.gd: python3 compare_outlines.py OLD NEW [picture.png]
For each pose and side: how much of the two outlines overlap (100 = the same), and the change in size in blocks.
The picture shows both: grey where they agree, red where only the old one is, green where only the new one is."""
import json, sys
from PIL import Image, ImageChops
a, b = sys.argv[1:3]
ja, jb = (json.load(open(d + "/outlines.json")) for d in (a, b))
ma, mb = (Image.open(d + "/masks.png").convert("L") for d in (a, b))
w, h = ja["cell"]
low = 100.0
for k, v in ja["poses"].items():
    n = jb["poses"].get(k)
    if n is None:
        print(f"{k:28} missing in the new run"); continue
    x, y = v["cell"]; u, z = n["cell"]
    ca, cb = ma.crop((x, y, x + w, y + h)), mb.crop((u, z, u + w, z + h))
    both = ImageChops.multiply(ca, cb).histogram()[255]; either = ImageChops.lighter(ca, cb).histogram()[255]
    s = 100.0 * both / max(either, 1); low = min(low, s)
    if s < 99.95:
        print(f"{k:28} {s:5.1f}%  wide {n['wide'] - v['wide']:+.3f}  tall {n['tall'] - v['tall']:+.3f}")
print(f"{len(ja['poses'])} outlines, least overlap {low:.1f}%")
if len(sys.argv) > 3:
    only_a, only_b, both = ImageChops.subtract(ma, mb), ImageChops.subtract(mb, ma), ImageChops.multiply(ma, mb).point(lambda v: v // 2)
    Image.merge("RGB", (ImageChops.add(both, only_a), ImageChops.add(both, only_b), both)).save(sys.argv[3])
