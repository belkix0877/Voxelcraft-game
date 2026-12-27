#!/usr/bin/env python3
"""Step 3 of "Better in the hand" (docs/design/WEAPONS.md on claude/joe-weapon-feel): the Sidearm and the Repeater redrawn
with their moving parts apart, and the first-person hand in four shapes. Same format as godot/assets/data/gun_models.json
(see entities/gun_model.gd): barrel toward -z, grip at the origin, metres at true size; a part is
{t: tag, s: box | bev | cyl, a, b, c: colour, bev, tilt, r, at}.

Tags: body (never moves), slide, hammer, trigger, handle (the Repeater's charging handle), mag (moves with the magazine;
its "round" part is the brass on top, showing it's loaded), case (a spent case stuck in the port, shown only while jammed). Each gun keeps today's muzzle, sight, fore and magazine place,
so nothing that already uses them has to change.

The hands are in arm_mesh()'s own frame and size (gun_model.gd): the hand points along -z from the cuff, x across the
back of the hand. Colours "skin", "skinDark", "shirt", "cuff" are the player's look colours (MobModel.characters().look),
not the guns' palette. Four shapes, swapped, not bent: grip (round a pistol grip), fore (under a fore-end, palm up),
pinch (thumb and two fingers, for a round or a shell), flat (open, for a magazine's base or a slide).

Writes tools/out/gun_art_v2.json ({"models": {...}, "hands": {...}}) and a side-view preview of each.
Run: python3 tools/gun_art_v2.py [out_dir]
"""
import json, math, os, sys

def box(a, b, c, t="body", **kw): return dict(t=t, s="box", a=a, b=b, c=c, **kw)
def bev(a, b, c, e, t="body"): return dict(t=t, s="bev", a=a, b=b, c=c, bev=e)
def cyl(y, r, z0, z1, c, t="body", x=0.0): return dict(t=t, s="cyl", at=[x, y], r=r, a=[0, 0, z0], b=[0, 0, z1], c=c)

# ── Sidearm: polymer frame, steel slide with serrations and a port, exposed hammer, a magazine that shows its top round ──
SY0, SY1 = 0.03, 0.075          # the slide, as today's top block
side = [
    # slide: the long top part that runs back when it fires and stays back when empty
    bev([-0.021, SY0, -0.2], [0.021, SY1, 0.02], "metal", 0.006, t="slide"),
    box([-0.0215, SY0 + 0.004, -0.2], [0.0215, SY0 + 0.009, -0.06], "dark", t="slide"),                # the slide's lower edge line
    box([0.0212, 0.05, -0.078], [0.0226, 0.068, -0.03], "dark", t="slide"),                            # ejection port, right side
    box([-0.003, SY1, -0.19], [0.003, SY1 + 0.011, -0.179], "light", t="slide"),                        # front sight, a white dot
    box([-0.012, SY1, 0.0], [-0.003, SY1 + 0.013, 0.012], "dark", t="slide"),                           # rear sight, two posts
    box([0.003, SY1, 0.0], [0.012, SY1 + 0.013, 0.012], "dark", t="slide"),
    *[box([-0.0218, 0.04, z], [0.0218, 0.07, z + 0.0018], "dark", t="slide") for z in (0.002, 0.0065, 0.011, 0.0155)],   # rear serrations
    *[box([-0.0218, 0.04, z], [0.0218, 0.07, z + 0.0018], "dark", t="slide") for z in (-0.185, -0.18, -0.175)],           # front serrations
    # barrel: its muzzle seen at the slide's front, and its hood in the port
    cyl(0.052, 0.0068, -0.205, -0.19, "dark"),
    box([0.009, 0.056, -0.075], [0.0205, 0.069, -0.034], "brass"),                                       # barrel hood, catches the light
    # frame: polymer, with a rail underneath and a trigger guard
    bev([-0.02, 0.0, -0.17], [0.02, SY0 + 0.002, 0.004], "poly", 0.005),
    box([-0.015, -0.008, -0.165], [0.015, 0.001, -0.1], "poly"),
    *[box([-0.0155, -0.0095, z], [0.0155, -0.006, z + 0.006], "dark") for z in (-0.16, -0.148, -0.136, -0.124, -0.112)],
    box([-0.006, -0.032, -0.082], [0.006, 0.0, -0.075], "poly"),
    box([-0.006, -0.032, -0.08], [0.006, -0.026, -0.02], "poly"),
    box([-0.0215, 0.016, -0.06], [-0.0195, 0.024, -0.03], "metal"),                                     # slide stop, left side
    # trigger, moves back a few millimetres
    box([-0.0035, -0.024, -0.054], [0.0035, 0.0, -0.047], "metal", t="trigger", tilt=12),
    # hammer, rides back as the slide runs and falls on the shot
    box([-0.006, 0.034, 0.02], [0.006, 0.062, 0.03], "dark", t="hammer"),
    box([-0.0065, 0.056, 0.026], [0.0065, 0.064, 0.036], "metal", t="hammer"),
    # grip: raked, with panels of texture and a beavertail
    box([-0.021, -0.102, -0.03], [0.021, 0.002, 0.024], "poly", tilt=-8),
    box([-0.0225, -0.09, -0.022], [0.0225, -0.012, 0.017], "grip", tilt=-8),
    *[box([-0.0228, y, -0.018], [0.0228, y + 0.004, 0.013], "poly", tilt=-8) for y in (-0.08, -0.064, -0.048, -0.032)],
    box([-0.014, 0.018, 0.018], [0.014, 0.03, 0.04], "poly"),                                            # beavertail
    # magazine: steel body, a base plate, and the top round in brass
    box([-0.017, -0.112, -0.022], [0.017, -0.02, 0.014], "dark", t="mag", tilt=-8),
    box([-0.019, -0.121, -0.026], [0.019, -0.11, 0.019], "poly", t="mag", tilt=-8),
    dict(box([-0.0045, -0.022, -0.02], [0.0045, -0.013, 0.008], "brass", t="mag", tilt=-8), round=True),
    # a spent case caught in the port when it jams: shown only then, standing half out of the right side
    box([0.014, 0.055, -0.066], [0.03, 0.067, -0.05], "brass", t="case"),
    box([0.028, 0.0555, -0.0655], [0.031, 0.0665, -0.0505], "dark", t="case"),
]
sidearm = {"muzzle": [0, 0.052, -0.21], "sight": 0.086, "fore": None, "slide_travel": 0.045, "hammer_turn": -55, "trigger_travel": 0.004,
           "parts": side}

# ── Repeater: upper and lower receiver, a vented handguard, charging handle on the right, a curved magazine with its round ──
rep = [
    # upper receiver, with the rail on top as a few long teeth (fewer triangles than one box per tooth)
    bev([-0.028, 0.03, -0.25], [0.028, 0.072, 0.1], "dark", 0.008),
    box([-0.012, 0.072, -0.24], [0.012, 0.079, 0.08], "dark"),
    *[box([-0.0132, 0.079, z], [0.0132, 0.085, z + 0.008], "dark") for z in [ -0.235 + i * 0.032 for i in range(10)]],
    box([0.0282, 0.04, -0.105], [0.0296, 0.062, -0.06], "dark"),                                         # ejection port cover
    box([0.0282, 0.064, -0.02], [0.0298, 0.07, 0.03], "metal"),                                          # forward assist plate
    # lower receiver, steel, with the magazine well, release button and trigger guard
    bev([-0.026, -0.005, -0.2], [0.026, 0.032, 0.05], "metal", 0.006),
    box([-0.024, -0.03, -0.185], [0.024, 0.0, -0.095], "dark"),
    box([0.024, -0.012, -0.09], [0.0285, -0.002, -0.08], "dark"),                                        # magazine release
    box([-0.005, -0.036, -0.09], [0.005, -0.03, -0.01], "dark"),
    box([-0.005, -0.036, -0.012], [0.005, -0.002, -0.006], "dark"),
    # handguard, polymer, with vent slots both sides
    bev([-0.031, -0.012, -0.46], [0.031, 0.068, -0.25], "poly", 0.013),
    *[box([s * 0.0313 - (0.0006 if s > 0 else 0), 0.018, z], [s * 0.0313 + (0.0006 if s < 0 else 0), 0.045, z + 0.024], "dark")
      for s in (-1, 1) for z in (-0.44, -0.395, -0.35, -0.305)],
    # barrel, gas block and front sight, muzzle device with slots
    cyl(0.038, 0.011, -0.575, -0.46, "metal"),
    box([-0.014, 0.022, -0.5], [0.014, 0.056, -0.48], "dark"),
    box([-0.003, 0.056, -0.496], [0.003, 0.104, -0.488], "dark"),
    box([-0.0085, 0.094, -0.497], [-0.003, 0.104, -0.487], "dark"),                                      # sight ears
    box([0.003, 0.094, -0.497], [0.0085, 0.104, -0.487], "dark"),
    cyl(0.038, 0.015, -0.6, -0.57, "dark"),
    *[box([-0.0152, 0.046, z], [0.0152, 0.05, z + 0.004], "grip") for z in (-0.596, -0.588, -0.58)],   # slots on the brake's top
    # rear sight
    box([-0.012, 0.085, 0.035], [-0.004, 0.11, 0.06], "dark"),
    box([0.004, 0.085, 0.035], [0.012, 0.11, 0.06], "dark"),
    box([-0.02, 0.056, 0.08], [0.02, 0.064, 0.096], "dark"),
    # pistol grip with texture, the buffer tube and the stock
    box([-0.019, -0.105, -0.005], [0.019, 0.0, 0.04], "poly", tilt=-18),
    *[box([-0.0195, y, 0.0], [0.0195, y + 0.004, 0.034], "grip", tilt=-18) for y in (-0.09, -0.074, -0.058)],
    cyl(0.03, 0.013, 0.1, 0.25, "dark"),
    bev([-0.024, -0.04, 0.15], [0.024, 0.04, 0.33], "poly", 0.012),
    box([-0.0245, -0.03, 0.2], [0.0245, 0.0, 0.28], "grip"),                                             # cheek pad
    box([-0.026, -0.045, 0.33], [0.026, 0.044, 0.345], "grip"),
    # trigger
    box([-0.003, -0.03, -0.056], [0.003, -0.005, -0.05], "metal", t="trigger", tilt=10),
    # charging handle: the T at the back of the upper, pulled straight back on a reload from empty
    box([-0.007, 0.06, 0.1], [0.007, 0.07, 0.118], "dark", t="handle"),
    box([-0.022, 0.061, 0.112], [0.022, 0.069, 0.122], "dark", t="handle"),
    # magazine: two straight pieces make the curve, a base plate, and the top round in brass
    box([-0.017, -0.09, -0.172], [0.017, 0.0, -0.108], "dark", t="mag"),
    box([-0.017, -0.168, -0.168], [0.017, -0.088, -0.104], "dark", t="mag", tilt=12),
    box([-0.0175, -0.1, -0.17], [0.0175, -0.094, -0.106], "metal", t="mag"),
    box([-0.019, -0.176, -0.172], [0.019, -0.166, -0.1], "poly", t="mag", tilt=12),
    dict(box([-0.005, -0.002, -0.166], [0.005, 0.006, -0.12], "brass", t="mag"), round=True),
    # a spent case caught in the open port cover when it jams: shown only then
    box([0.024, 0.044, -0.096], [0.043, 0.057, -0.072], "brass", t="case"),
    box([0.041, 0.0445, -0.0955], [0.044, 0.0565, -0.0725], "dark", t="case"),
]
repeater = {"muzzle": [0, 0.038, -0.6], "sight": 0.112, "fore": [0, -0.005, -0.32], "handle_travel": 0.06, "trigger_travel": 0.004,
            "parts": rep}

# ── Hands, in arm_mesh()'s frame: sleeve and cuff as today, then the hand in one of four shapes ──
ARM = [bev([-0.075, -0.075, -0.06], [0.075, 0.075, 0.34], "shirt", 0.02), bev([-0.08, -0.08, 0.08], [0.08, 0.08, 0.2], "cuff", 0.02)]
def palm(): return [bev([-0.064, -0.05, -0.2], [0.064, 0.05, -0.06], "skin", 0.016)]
def fingers_curled():      # four fingers wrapped round something below the palm, knuckles forward
    f = []
    for i, x in enumerate((-0.048, -0.016, 0.016, 0.048)):
        f.append(box([x - 0.014, -0.05, -0.235 + i * 0.004], [x + 0.014, 0.03, -0.2], "skin"))
        f.append(box([x - 0.014, -0.11, -0.226 + i * 0.004], [x + 0.014, -0.05, -0.19], "skinDark"))
    return f
def thumb(over=True):
    return [box([-0.09, -0.01, -0.21], [-0.064, 0.03, -0.12], "skin"), box([-0.092, -0.02 if over else -0.06, -0.25], [-0.066, 0.025, -0.205], "skinDark")]
hands = {
    "grip": ARM + palm() + fingers_curled() + thumb(),
    "fore": ARM + palm() + [box([x - 0.014, 0.05, -0.26], [x + 0.014, 0.09, -0.2], "skin") for x in (-0.048, -0.016, 0.016, 0.048)]
            + [box([x - 0.014, 0.09, -0.27], [x + 0.014, 0.11, -0.24], "skinDark") for x in (-0.048, -0.016, 0.016, 0.048)] + thumb(over=False),
    "pinch": ARM + palm() + [box([-0.03, -0.02, -0.3], [0.0, 0.02, -0.2], "skin"), box([0.004, -0.02, -0.29], [0.034, 0.02, -0.2], "skin"),
              box([0.036, -0.06, -0.22], [0.064, 0.02, -0.19], "skinDark"), box([-0.07, -0.03, -0.285], [-0.036, 0.01, -0.2], "skin")],
    "flat": ARM + palm() + [box([x - 0.014, -0.045, -0.33], [x + 0.014, 0.035, -0.2], "skin") for x in (-0.048, -0.016, 0.016, 0.048)]
            + [box([-0.1, -0.03, -0.22], [-0.064, 0.02, -0.13], "skin")],
}

out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "out")
os.makedirs(out, exist_ok=True)
with open(os.path.join(out, "gun_art_v2.json"), "w") as f:
    json.dump({"models": {"sidearm": sidearm, "repeater": repeater}, "hands": hands}, f, indent=1)

def tris(parts):
    n = 0
    for p in parts: n += {"box": 12, "bev": 44, "cyl": 48}[p["s"]]
    return n
for k, m in (("sidearm", sidearm), ("repeater", repeater)): print(k, len(m["parts"]), "parts,", tris(m["parts"]), "triangles about")
for k, h in hands.items(): print("hand", k, tris(h), "triangles about")

try:
    from PIL import Image, ImageDraw
except ImportError:
    sys.exit(0)
cols = json.load(open(os.path.join(os.path.dirname(__file__), "..", "godot", "assets", "data", "gun_models.json")))["colors"]
cols.update({"skin": "#d9a47c", "skinDark": "#b9855e", "shirt": "#2f7f74", "cuff": "#25665d"})
TAGC = {"case": (255, 255, 255), "slide": (90, 200, 255), "hammer": (255, 120, 90), "trigger": (255, 220, 80), "handle": (180, 120, 255), "mag": (120, 255, 140)}
def render(parts, S, W, H, ox, oy, name, view="side", label=None):
    im = Image.new("RGB", (W, H), (34, 36, 44)); d = ImageDraw.Draw(im)
    def P(u, v): return (int(ox + u * S), int(oy - v * S))
    key = (lambda p: -(p["a"][0] if p["s"] != "cyl" else -p["r"])) if view == "side" else (lambda p: (p["at"][1] if p["s"] == "cyl" else p["a"][1]))
    for p in sorted(parts, key=key):
        if p["s"] == "cyl":
            y, r = p["at"][1], p["r"]; a, b = [-r, y - r, p["a"][2]], [r, y + r, p["b"][2]]
        else: a, b = p["a"], p["b"]
        if view == "side":
            pts = [(a[2], a[1]), (b[2], a[1]), (b[2], b[1]), (a[2], b[1])]
            if p.get("tilt"):
                t = math.radians(p["tilt"]); cz, cy = (a[2] + b[2]) / 2, b[1]
                pts = [(cz + (z - cz) * math.cos(t) - (y - cy) * math.sin(t), cy + (z - cz) * math.sin(t) + (y - cy) * math.cos(t)) for z, y in pts]
        else:
            pts = [(a[2], -a[0]), (b[2], -a[0]), (b[2], -b[0]), (a[2], -b[0])]
        d.polygon([P(u, v) for u, v in pts], fill=cols.get(p["c"], "#888"), outline=TAGC.get(p["t"], (16, 16, 20)))
    d.text((10, 10), (("hand: " + label + " (side view, fingers down)") if label else name + "  (outlines: slide blue, hammer red, trigger yellow, handle purple, magazine green)"), fill=(210, 210, 220))
    im.save(os.path.join(out, name + ".png"))
render(side, 3000, 1000, 520, 700, 300, "sidearm_v2_side")
render(rep, 1400, 1400, 600, 900, 340, "repeater_v2_side")
sheet = Image.new("RGB", (1600, 420), (34, 36, 44))
for i, (k, h) in enumerate(hands.items()):
    render(h, 900, 400, 420, 300, 150, "_h", view="side", label=k); im = Image.open(os.path.join(out, "_h.png")); ImageDraw.Draw(im).text((10, 400), k, fill=(255, 255, 255))
    sheet.paste(im, (i * 400, 0))
os.remove(os.path.join(out, "_h.png")); sheet.save(os.path.join(out, "hands_v2_side.png"))
print("wrote", out)
