#!/usr/bin/env python3
"""Fishing art, first set (docs/design/FISHING.md): the hand line on its wooden frame, the amber float, and three fish:
the Brook Trout (rivers), the Silver Perch (lakes) and the Glasseye (night). Alex builds fishing; this is the art he asked
for first, in his order.

Same part format as godot/assets/data/gun_models.json (entities/gun_model.gd), metres at true size:
a part is {t: tag, s: box | cyl, a, b, c: colour name, tilt?, r?, at?}; colours are looked up in this file's "palette".
- hand_line: held like a tool, the frame's middle at the origin, its long side along -z. Tags: frame (never moves),
  wound (the line on the frame, made thinner as line pays out: scale it in x and y about the frame's middle), knob.
- float: its middle at the origin, the waterline at y = 0 (so it floats right if it's put at the water's height).
  Tags: body, tip (the bright top that shows above water), stem.
- fish: nose toward -z, the eye on both sides, belly at y = 0, length as named in "length". Tags: body (stays),
  tail (sways about its "hinge" z), fin_d (back fin, folds), fin_p (the pair under the belly, wave), eye (both eyes;
  the Glasseye's are marked "glow", to catch your light at night).
Writes tools/out/fishing_art.json, side-view previews and a sheet of 32 px icons in 64 px cells (as atlas.png's cells).
Run: python3 tools/fishing_art.py [out_dir]
"""
import json, os, sys
from PIL import Image, ImageDraw

PALETTE = {
    "wood": "#8a5a32", "woodDark": "#5e3b1f", "woodLight": "#b07a46", "line": "#e8e2cf", "lineShade": "#b9b09a",
    "amber": "#e39b2a", "amberDark": "#a8641a", "amberTip": "#ffd36a", "stem": "#3a2a1c",
    "troutBack": "#5b6a3a", "troutSide": "#8f9658", "troutBelly": "#e8dcc0", "troutRed": "#c8452e", "troutSpot": "#e6d39a",
    "troutFin": "#a65a36", "finEdge": "#f2eee0",
    "perchBack": "#59656b", "perchSide": "#b9c3c6", "perchBelly": "#eef1ee", "perchBar": "#7d878b", "perchFin": "#d06a2a",
    "glassBack": "#1f2a3a", "glassSide": "#3a4b5f", "glassBelly": "#8d9aa8", "glassFin": "#2b3746", "glassEye": "#d8f0ff",
    "eye": "#16120e", "eyeRing": "#d9c27a",
}

def box(a, b, c, t="body", **kw): return dict(t=t, s="box", a=[round(v, 4) for v in a], b=[round(v, 4) for v in b], c=c, **kw)
def cyl(y, r, z0, z1, c, t="body", x=0.0): return dict(t=t, s="cyl", at=[x, y], r=r, a=[0, 0, z0], b=[0, 0, z1], c=c)

# ── the hand line: an H-shaped wooden frame with line wound on its waist ──
hand_line = {"parts": [
    box([-0.012, -0.045, -0.09], [0.012, 0.045, -0.072], "wood", t="frame"),           # front bar
    box([-0.012, -0.045, 0.072], [0.012, 0.045, 0.09], "wood", t="frame"),             # back bar
    box([-0.008, -0.02, -0.075], [0.008, 0.02, 0.075], "woodDark", t="frame"),         # the waist the line is wound on
    box([-0.0125, -0.047, -0.091], [0.0125, -0.043, 0.091], "woodLight", t="frame"),   # worn edges
    box([-0.0125, 0.043, -0.091], [0.0125, 0.047, 0.091], "woodLight", t="frame"),
    box([-0.012, -0.03, -0.07], [0.012, 0.03, 0.07], "line", t="wound"),                # the line, full
    *[box([-0.0122, y, -0.07], [0.0122, y + 0.003, 0.07], "lineShade", t="wound") for y in (-0.024, -0.012, 0.0, 0.012, 0.024)],
    box([-0.004, 0.045, -0.098], [0.004, 0.06, -0.09], "woodDark", t="knob"),          # where the line leaves the frame
], "line_from": [0, 0.06, -0.094], "full_line_m": 18}

# ── the amber float: a spindle with a bright tip above the water and a dark stem below ──
float_m = {"parts": [
    cyl(0.006, 0.009, -0.002, 0.002, "amber"),                    # (a cylinder lies along z; the float stands, so its
    box([-0.007, -0.012, -0.007], [0.007, 0.012, 0.007], "amber"),   #  body is boxes stepped like a spindle instead)
    box([-0.009, -0.006, -0.009], [0.009, 0.006, 0.009], "amber"),
    box([-0.005, -0.02, -0.005], [0.005, -0.012, 0.005], "amberDark"),
    box([-0.0035, 0.012, -0.0035], [0.0035, 0.026, 0.0035], "amberTip", t="tip"),
    box([-0.0012, -0.048, -0.0012], [0.0012, -0.02, 0.0012], "stem", t="stem"),
], "waterline": 0.0}
float_m["parts"].pop(0)   # (the cylinder was only a note)

def fish(length, sections, back, side, belly, fin, *, marks=(), eye_c="eye", glow=False, fork=0.45, dorsal=(0.3, 0.55), dorsal_c=None):
    """sections: [(z0, z1, half_width, height)] as fractions of length, nose first; the belly at y = 0."""
    L = length
    parts = []
    for (z0, z1, hw, h) in sections:
        za, zb = -L * 0.5 + z0 * L, -L * 0.5 + z1 * L
        H, W = h * L, hw * L
        parts.append(box([-W, H * 0.62, za], [W, H, zb], back))                 # back
        parts.append(box([-W * 1.02, H * 0.22, za], [W * 1.02, H * 0.62, zb], side))   # flank, a touch wider
        parts.append(box([-W * 0.9, 0.0, za], [W * 0.9, H * 0.22, zb], belly))  # belly
    parts += [p for p in marks(L) ] if callable(marks) else []
    # eyes, on both sides, a third of the head's height down from the top
    z0, z1, hw, h = sections[1]
    ez = -L * 0.5 + (z0 + (z1 - z0) * 0.35) * L
    ey = h * L * 0.62
    er = max(0.004, L * (0.04 if glow else 0.022))
    for s in (-1, 1):
        x = s * hw * L * 1.03
        parts.append(dict(box([min(x, x + s * 0.002), ey - er, ez - er], [max(x, x + s * 0.002), ey + er, ez + er], "eyeRing", t="eye")))
        parts.append(dict(box([min(x, x + s * 0.003), ey - er * 0.6, ez - er * 0.6], [max(x, x + s * 0.003), ey + er * 0.6, ez + er * 0.6], eye_c, t="eye"), **({"glow": True} if glow else {})))
    # tail: a short wrist, then a forked fin built of steps so each lobe sweeps back and out (no tilt needed)
    zt = -L * 0.5 + sections[-1][1] * L
    th = sections[-1][3] * L
    mid = th * 0.5
    parts.append(box([-L * 0.01, mid - th * 0.3, zt], [L * 0.01, mid + th * 0.3, zt + L * 0.03], side, t="tail"))
    for k in range(4):
        z0 = zt + L * (0.025 + k * 0.025)
        reach = th * 0.28 + L * fork * 0.09 * (k + 1) / 4
        inner = th * 0.28 * (1.0 - k / 3.5) if k < 3 else th * 0.05
        parts.append(box([-L * 0.005, mid + inner, z0], [L * 0.005, mid + reach, z0 + L * 0.028], fin, t="tail"))
        parts.append(box([-L * 0.005, mid - reach, z0], [L * 0.005, mid - inner, z0 + L * 0.028], fin, t="tail"))
    # back fin: stepped, tall at the front and sloping back; the pair under the belly
    fc = dorsal_c or fin
    za, zb = -L * 0.5 + dorsal[0] * L, -L * 0.5 + dorsal[1] * L
    top = max(s[3] for s in sections) * L * 0.97
    n = 4
    for k in range(n):
        a = za + (zb - za) * k / n
        parts.append(box([-L * 0.005, top, a], [L * 0.005, top + L * 0.075 * (1 - k / (n + 1)), a + (zb - za) / n], fc, t="fin_d"))
    parts.append(box([-L * 0.0055, top + L * 0.06, za], [L * 0.0055, top + L * 0.075, za + (zb - za) / n], "finEdge", t="fin_d"))
    for s in (-1, 1):
        x0 = s * L * 0.03
        parts.append(box([min(x0, x0 + s * L * 0.04), -L * 0.025, -L * 0.1], [max(x0, x0 + s * L * 0.04), L * 0.01, -L * 0.05], fin, t="fin_p"))
    return {"length": L, "hinge": round(zt, 4), "parts": parts}

def trout_marks(L):
    out = []
    for i, (z, y) in enumerate([(-0.18, 0.11), (-0.1, 0.13), (-0.02, 0.115), (0.06, 0.12), (0.13, 0.105), (-0.14, 0.085), (0.0, 0.09), (0.1, 0.085)]):
        c = "troutRed" if i % 3 == 1 else "troutSpot"
        for s in (-1, 1):
            x = s * L * 0.066
            out.append(box([min(x, x + s * 0.002), y * L, z * L], [max(x, x + s * 0.002), y * L + L * 0.014, z * L + L * 0.014], c))
    for s in (-1, 1):   # the red fringe along the lower flank, the fall colour of a brook trout
        x = s * L * 0.064
        out.append(box([min(x, x + s * 0.002), L * 0.035, -L * 0.2], [max(x, x + s * 0.002), L * 0.045, L * 0.2], "troutRed"))
    return out

def perch_marks(L):
    out = []
    for z in (-0.12, -0.05, 0.02, 0.09, 0.16):
        for s in (-1, 1):
            x = s * L * 0.075
            out.append(box([min(x, x + s * 0.002), L * 0.08, z * L], [max(x, x + s * 0.002), L * 0.2, z * L + L * 0.025], "perchBar"))
    return out

models = {
    "hand_line": hand_line,
    "float": float_m,
    "brook_trout": fish(0.3, [(0.0, 0.05, 0.03, 0.1), (0.05, 0.12, 0.048, 0.15), (0.12, 0.25, 0.062, 0.19), (0.25, 0.5, 0.066, 0.21), (0.5, 0.68, 0.058, 0.18), (0.68, 0.8, 0.044, 0.14), (0.8, 0.87, 0.028, 0.1)],
                        "troutBack", "troutSide", "troutBelly", "troutFin", marks=trout_marks, fork=0.3),
    "silver_perch": fish(0.22, [(0.0, 0.06, 0.035, 0.13), (0.06, 0.15, 0.058, 0.22), (0.15, 0.33, 0.074, 0.29), (0.33, 0.55, 0.076, 0.31), (0.55, 0.7, 0.062, 0.25), (0.7, 0.8, 0.045, 0.18), (0.8, 0.87, 0.028, 0.12)],
                         "perchBack", "perchSide", "perchBelly", "perchFin", marks=perch_marks, fork=0.45, dorsal=(0.18, 0.64), dorsal_c="perchBar"),
    "glasseye": fish(0.4, [(0.0, 0.05, 0.03, 0.1), (0.05, 0.14, 0.048, 0.145), (0.14, 0.36, 0.06, 0.18), (0.36, 0.6, 0.058, 0.185), (0.6, 0.75, 0.046, 0.15), (0.75, 0.84, 0.032, 0.11), (0.84, 0.9, 0.022, 0.08)],
                     "glassBack", "glassSide", "glassBelly", "glassFin", eye_c="glassEye", glow=True, fork=0.5, dorsal=(0.35, 0.58)),
}

# ── a simple side view (z across, y up), nearest x drawn last ──
def side_view(model, px_per_m, pad=12, flip=False):
    ps = [p for p in model["parts"] if p["s"] == "box"]
    zs = [v for p in ps for v in (p["a"][2], p["b"][2])]; ys = [v for p in ps for v in (p["a"][1], p["b"][1])]
    z0, z1, y0, y1 = min(zs), max(zs), min(ys), max(ys)
    W = int((z1 - z0) * px_per_m) + pad * 2; H = int((y1 - y0) * px_per_m) + pad * 2
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    for p in sorted(ps, key=lambda p: max(p["a"][0], p["b"][0])):
        za, zb = sorted((p["a"][2], p["b"][2])); ya, yb = sorted((p["a"][1], p["b"][1]))
        X0 = pad + (za - z0) * px_per_m; X1 = pad + (zb - z0) * px_per_m
        Y0 = H - pad - (yb - y0) * px_per_m; Y1 = H - pad - (ya - y0) * px_per_m
        d.rectangle([X0, Y0, max(X0, X1 - 1), max(Y0, Y1 - 1)], fill=PALETTE[p["c"]])
    return im

def icon(model, diag=False):
    im = side_view(model, 1000, pad=0)
    if diag:
        im = im.rotate(35, expand=True, resample=Image.NEAREST)
        im = im.crop(im.getbbox())
    im.thumbnail((30, 30), Image.NEAREST)
    cell = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    art = Image.new("RGBA", (32, 32), (0, 0, 0, 0)); art.paste(im, ((32 - im.width) // 2, (32 - im.height) // 2), im)
    # a dark outline, as the other icons have
    out = Image.new("RGBA", (32, 32), (0, 0, 0, 0)); px = art.load(); po = out.load()
    for x in range(32):
        for y in range(32):
            if px[x, y][3] == 0 and any(0 <= x + dx < 32 and 0 <= y + dy < 32 and px[x + dx, y + dy][3] > 0
                                        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                po[x, y] = (28, 20, 14, 255)
    out.alpha_composite(art)
    cell.paste(out, (16, 16), out)
    return cell

def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "out")
    os.makedirs(out_dir, exist_ok=True)
    with open(os.path.join(out_dir, "fishing_art.json"), "w") as f:
        json.dump({"palette": PALETTE, "models": models}, f, indent=1)
    names = ["hand_line", "float", "brook_trout", "silver_perch", "glasseye"]
    sheet = Image.new("RGBA", (64 * len(names), 64), (0, 0, 0, 0))
    for i, n in enumerate(names):
        sheet.paste(icon(models[n], diag=n not in ("hand_line", "float")), (64 * i, 0))
        side_view(models[n], 1800 if n != "float" else 6000).save(os.path.join(out_dir, f"fishing_{n}_side.png"))
    sheet.save(os.path.join(out_dir, "fishing_icons.png"))
    print("wrote", out_dir, {n: len(models[n]["parts"]) for n in names})

if __name__ == "__main__":
    main()
