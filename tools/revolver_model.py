#!/usr/bin/env python3
"""The revolver's 3D model, in the format of godot/assets/data/gun_models.json (see entities/gun_model.gd): our own drawing, an old
octagon barrel, a steel frame with brass on it and a wooden grip, no make's gun. Run: python3 tools/revolver_model.py

Parts that move (player/gun_hands.gd): cyl (the cylinder, turning about "cyl_axis" and swinging out to the left about "crane"),
crane (its arm and rod), rod (what pushes the empties out), hammer, trigger. "chamber": how far a round sits from the cylinder's
axis; "round_z": the middle of a round in it."""
import json, math, os
P = []
def box(t, a, b, c, tilt=0):
    d = dict(t=t, s="box", a=a, b=b, c=c)
    if tilt: d["tilt"] = tilt
    P.append(d)
def bev(t, a, b, c, e): P.append(dict(t=t, s="bev", a=a, b=b, c=c, bev=e))
def cyl(t, x, y, r, z0, z1, c): P.append(dict(t=t, s="cyl", at=[round(x, 5), round(y, 5)], r=r, a=[0, 0, z0], b=[0, 0, z1], c=c))
AX = 0.0420                       # the cylinder's axis
R = 0.0215
CH = 0.0136                       # the chambers' circle
Z0, Z1 = -0.1080, -0.0560         # the cylinder
BY = AX + CH                      # the barrel looks into the top chamber
# barrel: eight-sided, a rib on it, the rod's housing beneath
bev("body", [-0.0115, BY - 0.0115, -0.3000], [0.0115, BY + 0.0115, -0.1080], "metal", 0.0066)
bev("body", [-0.0125, BY - 0.0125, -0.3060], [0.0125, BY + 0.0125, -0.2960], "dark", 0.0072)
cyl("body", 0, BY, 0.0052, -0.3066, -0.3055, "grip")
box("body", [-0.0035, BY + 0.0110, -0.2960], [0.0035, BY + 0.0135, -0.1080], "dark")
bev("body", [-0.0075, 0.0290, -0.2150], [0.0075, 0.0480, -0.1130], "metal", 0.0035)
box("body", [-0.0018, BY + 0.0120, -0.2960], [0.0018, BY + 0.0245, -0.2820], "dark")
box("body", [-0.0022, BY + 0.0215, -0.2960], [0.0022, BY + 0.0248, -0.2930], "brass")
# the frame round the cylinder's window
box("body", [-0.0110, 0.0660, -0.1140], [0.0110, 0.0745, -0.0300], "metal")
box("body", [-0.0110, 0.0060, -0.1180], [0.0110, 0.0190, -0.0300], "metal")
bev("body", [-0.0120, 0.0100, -0.1200], [0.0120, 0.0720, -0.1085], "metal", 0.0035)
bev("body", [-0.0135, 0.0020, -0.0540], [0.0135, 0.0700, -0.0180], "metal", 0.0050)
box("body", [-0.0125, 0.0060, -0.0200], [0.0125, 0.0420, 0.0080], "metal")
box("body", [-0.0142, 0.0280, -0.0470], [-0.0130, 0.0400, -0.0290], "brass")        # the catch
for x in (-0.0125, 0.0125): cyl("body", x * 0.93, 0.0130, 0.0032, -0.1010, -0.0990, "brass")
box("body", [-0.0075, 0.0740, -0.0420], [-0.0022, 0.0805, -0.0340], "dark")
box("body", [0.0022, 0.0740, -0.0420], [0.0075, 0.0805, -0.0340], "dark")
# trigger and guard
box("body", [-0.0050, -0.0310, -0.0840], [0.0050, 0.0080, -0.0780], "brass")
box("body", [-0.0050, -0.0330, -0.0800], [0.0050, -0.0275, -0.0200], "brass")
box("trigger", [-0.0032, -0.0220, -0.0520], [0.0032, 0.0040, -0.0450], "metal", 14)
# hammer, its spur back over the grip
box("hammer", [-0.0050, 0.0300, -0.0170], [0.0050, 0.0640, -0.0060], "dark")
box("hammer", [-0.0056, 0.0590, -0.0120], [0.0056, 0.0650, 0.0140], "metal")
# the grip: wood, wider at the foot, a brass cap
box("body", [-0.0130, -0.0960, -0.0270], [0.0130, 0.0080, 0.0200], "metal", -10)
box("body", [-0.0205, -0.0560, -0.0230], [0.0205, 0.0020, 0.0170], "wood", -10)
box("body", [-0.0215, -0.0920, -0.0210], [0.0215, -0.0480, 0.0190], "wood", -12)
box("body", [-0.0220, -0.0990, -0.0215], [0.0220, -0.0910, 0.0200], "brass", -12)
for x in (-0.0212, 0.0212): cyl("body", x * 0.99, -0.0300, 0.0045, -0.0020, 0.0070, "brass")
# the cylinder with its flutes and chambers
cyl("cyl", 0, AX, R, Z0, Z1, "metal")
cyl("cyl", 0, AX, R + 0.0004, Z1 - 0.0070, Z1 - 0.0045, "dark")
for i in range(6):
    a = math.radians(60 * i); b = math.radians(60 * i + 30)
    x, y = CH * math.sin(a), AX + CH * math.cos(a)
    cyl("cyl", x, y, 0.0056, Z1 - 0.0002, Z1 + 0.0005, "grip")
    cyl("cyl", x, y, 0.0052, Z0 - 0.0005, Z0 + 0.0002, "grip")
    fx, fy = (R - 0.0012) * math.sin(b), AX + (R - 0.0012) * math.cos(b)
    cyl("cyl", fx, fy, 0.0032, Z0 - 0.0002, Z0 + 0.0300, "dark")
cyl("cyl", 0, AX, 0.0045, Z1, Z1 + 0.0016, "light")
box("crane", [-0.0060, 0.0100, -0.1180], [0.0060, AX, -0.1088], "metal")
cyl("crane", 0, AX, 0.0040, -0.1700, -0.1080, "light")
cyl("rod", 0, AX, 0.0050, -0.1780, -0.1690, "dark")
model = dict(muzzle=[0, round(BY, 5), -0.306], sight=round(BY + 0.0245, 5), fore=None, ads_z=-0.40, trigger_travel=0.005, hammer_turn=-42,
             cyl_axis=[0, AX, 0], crane=[-0.0040, 0.0100, 0], crane_turn=88, chamber=CH, round_z=-0.0745, rod_travel=0.020, parts=P)
def fmt(o, ind=0):
    if isinstance(o, dict):
        if "c" in o and "a" in o: return json.dumps(o)
        return "{\n" + ",\n".join(" " * (ind + 1) + json.dumps(k) + ": " + fmt(v, ind + 1) for k, v in o.items()) + "\n" + " " * ind + "}"
    if isinstance(o, list) and o and isinstance(o[0], (dict, list)): return "[\n" + ",\n".join(" " * (ind + 1) + fmt(v, ind + 1) for v in o) + "\n" + " " * ind + "]"
    return json.dumps(o)
F = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "godot", "assets", "data", "gun_models.json")
if __name__ == "__main__":
    d = json.load(open(F)); d["models"]["revolver"] = model
    open(F, "w").write(fmt(d) + "\n")
