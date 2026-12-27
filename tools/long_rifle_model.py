#!/usr/bin/env python3
"""The long rifle's 3D model, in the format of godot/assets/data/gun_models.json (see entities/gun_model.gd):
barrel toward -z, the grip at the origin, metres at true size. Writes tools/out/long_rifle_model.json for Joe to put
under models["longrifle"] (or whatever kind guns.json gives it), and a side and top preview PNG.
Old-school: a full wooden stock with brass bands, a long round barrel, iron sights, a turned-down bolt.
The brass scope is kept apart in "scope_parts", so the game can show it only with a scope fitted.
Run: python3 tools/long_rifle_model.py [out_dir]
"""
import json, math, os, sys

def box(a, b, c, t="body", **kw): return dict(t=t, s="box", a=a, b=b, c=c, **kw)
def bev(a, b, c, e, t="body"): return dict(t=t, s="bev", a=a, b=b, c=c, bev=e)
def cyl(y, r, z0, z1, c, t="body"): return dict(t=t, s="cyl", at=[0, y], r=r, a=[0, 0, z0], b=[0, 0, z1], c=c)

BY = 0.034                     # the barrel's centre line
parts = [
    # the barrel and its muzzle
    cyl(BY, 0.0095, -1.0, -0.15, "dark"),
    cyl(BY, 0.0112, -1.0, -0.986, "metal"),
    box([-0.0025, BY + 0.009, -0.992], [0.0025, BY + 0.019, -0.982], "brass"),        # front sight bead
    box([-0.007, BY + 0.009, -0.205], [-0.0025, BY + 0.018, -0.195], "dark"),          # rear sight, two leaves
    box([0.0025, BY + 0.009, -0.205], [0.007, BY + 0.018, -0.195], "dark"),
    # the receiver and the bolt
    bev([-0.017, 0.006, -0.16], [0.017, 0.05, 0.035], "metal", 0.006),
    box([0.017, 0.034, -0.03], [0.04, 0.041, -0.021], "metal"),                        # bolt arm, out to the right
    box([0.036, 0.022, -0.033], [0.048, 0.036, -0.018], "brass"),                      # its knob, turned down
    # the forestock, ending short of the muzzle, with two brass bands and a dark cap
    bev([-0.0185, -0.024, -0.80], [0.0185, BY + 0.002, -0.15], "wood", 0.008),
    box([-0.0195, -0.026, -0.81], [0.0195, BY + 0.004, -0.80], "woodDark"),
    box([-0.0205, -0.027, -0.625], [0.0205, BY + 0.012, -0.612], "brass"),
    box([-0.0205, -0.027, -0.405], [0.0205, BY + 0.012, -0.392], "brass"),
    # trigger and guard
    box([-0.004, -0.042, -0.07], [0.004, -0.036, 0.025], "brass"),
    box([-0.004, -0.042, -0.07], [0.004, -0.008, -0.064], "brass"),
    box([-0.0025, -0.03, -0.034], [0.0025, 0.004, -0.028], "metal", tilt=12),
    # the wrist and the butt, dropping a little, with a comb for the cheek and a brass plate
    box([-0.016, -0.04, 0.03], [0.016, 0.03, 0.16], "wood", tilt=-10),
    bev([-0.02, -0.07, 0.15], [0.02, 0.034, 0.37], "wood", 0.011),                      # the butt's upper half
    bev([-0.021, -0.104, 0.22], [0.021, -0.06, 0.37], "wood", 0.01),                     # and its toe, so it tapers to the wrist
    box([-0.0165, 0.032, 0.17], [0.0165, 0.043, 0.33], "woodDark"),                      # the comb for the cheek
    box([-0.022, -0.106, 0.37], [0.022, 0.036, 0.382], "brass"),
]
scope = [
    box([-0.004, 0.05, -0.245], [0.004, 0.074, -0.228], "dark"),
    box([-0.004, 0.05, -0.085], [0.004, 0.074, -0.068], "dark"),
    cyl(0.085, 0.0115, -0.31, -0.02, "brass"),
    cyl(0.085, 0.0155, -0.36, -0.31, "brass"),
    cyl(0.085, 0.0165, -0.365, -0.358, "dark"),
    cyl(0.085, 0.0135, -0.02, 0.025, "brass"),
    cyl(0.085, 0.0145, 0.02, 0.028, "dark"),
]
model = {"muzzle": [0, BY, -1.0], "sight": BY + 0.018, "fore": [0, -0.012, -0.47],
         "ads_z": -0.36, "ads_sight": 0.085, "parts": parts, "scope_parts": scope}

out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "out")
os.makedirs(out, exist_ok=True)
with open(os.path.join(out, "long_rifle_model.json"), "w") as f: json.dump(model, f, indent=1)

# ── preview: side (x = z, y = y) and top (x = z, y = x) views, painted far to near ──
try:
    from PIL import Image, ImageDraw
except ImportError:
    sys.exit(0)
cols = json.load(open(os.path.join(os.path.dirname(__file__), "..", "godot", "assets", "data", "gun_models.json")))["colors"]
S, W, H = 900, 1400, 700
im = Image.new("RGB", (W, H), (34, 36, 44)); d = ImageDraw.Draw(im)
def P(z, v, oy): return (int(W * 0.72 + z * S), int(oy - v * S))
def rect(a, b, col, oy, view, tilt=0):
    if view == "side":
        pts = [(a[2], a[1]), (b[2], a[1]), (b[2], b[1]), (a[2], b[1])]
        if tilt:
            t = math.radians(tilt); cz, cy = (a[2] + b[2]) / 2, b[1]
            pts = [(cz + (z - cz) * math.cos(t) - (y - cy) * math.sin(t), cy + (z - cz) * math.sin(t) + (y - cy) * math.cos(t)) for z, y in pts]
    else:
        pts = [(a[2], a[0]), (b[2], a[0]), (b[2], b[0]), (a[2], b[0])]
    d.polygon([P(z, v, oy) for z, v in pts], fill=cols[col], outline=(20, 20, 24))
for view, oy, key in (("side", 260, lambda p: -p["a"][0]), ("top", 560, lambda p: p.get("at", [0, p["a"][1]])[1] if p["s"] == "cyl" else p["a"][1])):
    for p in sorted(parts + scope, key=key):
        if p["s"] == "cyl":
            y, r = p["at"][1], p["r"]
            a, b = [-r, y - r, p["a"][2]], [r, y + r, p["b"][2]]
            rect(a, b, p["c"], oy, view)
        else:
            rect(p["a"], p["b"], p["c"], oy, view, p.get("tilt", 0) if view == "side" else 0)
    d.text((20, oy - 200), view + " (1 px = %.1f mm)" % (1000 / S), fill=(200, 200, 210))
d.line([P(-1.0, -0.2, 640), P(0.382, -0.2, 640)], fill=(160, 160, 170)); d.text((20, 610), "length %.2f m" % 1.382, fill=(200, 200, 210))
im.save(os.path.join(out, "long_rifle_preview.png"))
print("wrote", out)
