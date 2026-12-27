#!/usr/bin/env python3
"""The long rifle's 3D model, in the format of godot/assets/data/gun_models.json (see entities/gun_model.gd):
barrel toward -z, the grip at the origin, metres at true size. Writes it there, under models["longrifle"].
Old-school: a full wooden stock with brass bands, a long round barrel, iron sights, a turned-down bolt.
The brass scope is kept apart in "scope_parts", so the game can show it only with a scope fitted. The bolt is a part of
its own ("bolt"): it turns about bolt_axis and slides back (player/player_view.gd).
Run: python3 tools/long_rifle_model.py [preview.png]        (the preview needs Pillow)
"""
import json, math, os, sys

def box(a, b, c, t="body", **kw): return dict(t=t, s="box", a=a, b=b, c=c, **kw)
def bev(a, b, c, e, t="body"): return dict(t=t, s="bev", a=a, b=b, c=c, bev=e)
def cyl(y, r, z0, z1, c, t="body"): return dict(t=t, s="cyl", at=[0, y], r=r, a=[0, 0, z0], b=[0, 0, z1], c=c)

BY = 0.034                     # the barrel's centre line
SIGHT = 0.068                  # the line you look along
BOLT = 0.0375                  # the bolt's, and what it turns about
parts = [
    # the barrel and its muzzle
    cyl(BY, 0.0095, -1.0, -0.15, "dark"),
    cyl(BY, 0.0112, -1.0, -0.986, "metal"),
    # the sights stand tall, so the eye clears the comb and the bolt: a blade on a ramp with a brass bead, and a notch
    box([-0.004, BY + 0.007, -0.994], [0.004, BY + 0.015, -0.955], "dark"),
    box([-0.0013, BY + 0.015, -0.988], [0.0013, SIGHT - 0.004, -0.966], "dark"),
    box([-0.0022, SIGHT - 0.004, -0.988], [0.0022, SIGHT, -0.978], "brass"),
    box([-0.0095, BY + 0.007, -0.222], [0.0095, SIGHT - 0.010, -0.19], "dark"),
    box([-0.0095, SIGHT - 0.010, -0.2], [-0.0046, SIGHT, -0.193], "dark"),
    box([0.0046, SIGHT - 0.010, -0.2], [0.0095, SIGHT, -0.193], "dark"),
    # the receiver and the bolt
    bev([-0.017, 0.006, -0.16], [0.017, 0.05, 0.035], "metal", 0.006),
    box([0.002, 0.036, -0.118], [0.0178, 0.0506, -0.036], "dark"),                     # the open port on its right
    cyl(BOLT, 0.0078, -0.112, 0.043, "light", "bolt"),                                 # the bolt, seen in the port and when drawn back
    cyl(BOLT, 0.0092, 0.036, 0.05, "metal", "bolt"),                                   # its cap
    box([0.006, 0.034, -0.03], [0.04, 0.041, -0.021], "light", "bolt"),                # bolt arm, out to the right
    box([0.036, 0.022, -0.033], [0.048, 0.036, -0.018], "brass", "bolt"),              # its knob, turned down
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
model = {"muzzle": [0, BY, -1.0], "sight": SIGHT, "fore": [0, -0.012, -0.47], "bolt_axis": [0, BOLT, 0], "bolt_knob": [0.042, 0.029, -0.026],
         "ads_z": -0.24, "ads_sight": round(SIGHT + 0.0015, 4), "parts": parts, "scope_parts": scope}

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "..", "godot", "assets", "data", "gun_models.json")
data = json.load(open(DATA)); data["models"]["longrifle"] = model
with open(DATA, "w") as f: f.write(json.dumps(data, indent=1, ensure_ascii=False))
print("wrote", os.path.normpath(DATA))
if len(sys.argv) < 2: sys.exit(0)

# ── preview: side (x = z, y = y) and top (x = z, y = x) views, painted far to near ──
from PIL import Image, ImageDraw
cols = data["colors"]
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
im.save(sys.argv[1])
