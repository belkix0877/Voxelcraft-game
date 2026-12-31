#!/usr/bin/env python3
"""The flintlock pistol's 3D model, in the format of godot/assets/data/gun_models.json (see entities/gun_model.gd): our own drawing, a
belt pistol as many were made two hundred and more years ago, no maker's. Run: python3 tools/flintlock_model.py

Parts that move (player/gun_hands.gd): hammer (the cock with its flint, turning about "lock", drawn as it stands when it has struck),
lid (the pan's lid and the steel the flint strikes, one piece, turning about "lid"; drawn shut), rod (under the barrel, "rod_out" metres
till it's clear and "rod_up" from there to the bore), trigger. "pan": where the powder goes. The powder horn and the ball are drawn too, "horn" and "ball"."""
import json, math
from revolver_model import F, fmt
P = []
def r5(v): return [round(x, 5) for x in v]
def box(t, a, b, c, tilt=0):
    d = dict(t=t, s="box", a=r5(a), b=r5(b), c=c)
    if tilt: d["tilt"] = tilt
    P.append(d)
def bev(t, a, b, c, e): P.append(dict(t=t, s="bev", a=r5(a), b=r5(b), c=c, bev=e))
def cyl(t, x, y, r, z0, z1, c): P.append(dict(t=t, s="cyl", at=[round(x, 5), round(y, 5)], r=r, a=[0, 0, round(z0, 5)], b=[0, 0, round(z1, 5)], c=c))
BY, MZ = 0.0540, -0.2900           # the bore's middle, the muzzle
# barrel: eight-sided at the breech, round before it, with rings; swamped a little at the muzzle
bev("body", [-0.0135, BY - 0.0135, -0.1250], [0.0135, BY + 0.0135, -0.0160], "metal", 0.0078)
cyl("body", 0, BY, 0.0120, -0.2800, -0.1250, "metal")
cyl("body", 0, BY, 0.0136, -0.1300, -0.1245, "light")
cyl("body", 0, BY, 0.0130, -0.1400, -0.1370, "light")
cyl("body", 0, BY, 0.0136, MZ, -0.2780, "metal")
cyl("body", 0, BY, 0.0078, MZ - 0.0006, MZ + 0.0004, "grip")
box("body", [-0.0016, BY + 0.0130, -0.2860], [0.0016, BY + 0.0185, -0.2780], "brass")           # the bead
box("body", [-0.0110, BY - 0.0090, -0.0170], [0.0110, BY + 0.0110, 0.0040], "metal")            # breech plug and its tang
box("body", [-0.0060, BY + 0.0040, 0.0030], [0.0060, BY + 0.0095, 0.0260], "metal", 12)
# the stock: under the barrel, up both its sides, a brass cap at its end
bev("body", [-0.0165, 0.0230, -0.2580], [0.0165, 0.0520, -0.1200], "wood", 0.0060)
bev("body", [-0.0175, 0.0230, -0.2660], [0.0175, 0.0530, -0.2560], "brass", 0.0062)
bev("body", [-0.0185, 0.0080, -0.1220], [0.0185, 0.0560, -0.0100], "wood", 0.0060)
box("body", [-0.0190, 0.0350, -0.0980], [-0.0180, 0.0470, -0.0280], "brass")                    # the side plate, left
cyl("body", -0.0185, 0.0410, 0.0036, -0.0920, -0.0880, "light")
cyl("body", -0.0185, 0.0410, 0.0036, -0.0360, -0.0320, "light")
# the rod's pipes, under the stock's end; the rod runs on into it
for z in (-0.2520, -0.1780): cyl("body", 0, 0.0190, 0.0072, z, z + 0.0160, "brass")
box("body", [-0.0060, 0.0160, -0.1240], [0.0060, 0.0260, -0.1000], "wood")
# guard and trigger
box("body", [-0.0055, -0.0310, -0.0860], [0.0055, 0.0100, -0.0800], "brass", -8)
box("body", [-0.0055, -0.0330, -0.0800], [0.0055, -0.0275, -0.0060], "brass")
box("body", [-0.0050, 0.0050, -0.1080], [0.0050, 0.0100, -0.0780], "brass")
box("trigger", [-0.0030, -0.0220, -0.0500], [0.0030, 0.0080, -0.0440], "metal", 14)
# the grip: one curve of wood down from the breech to a round brass butt, a brass band down its back
y, z = 0.0520, -0.0160
for tilt, long, deep, wide in ((-34, 0.0260, 0.0410, 0.0172), (-23, 0.0240, 0.0395, 0.0170), (-13, 0.0240, 0.0385, 0.0170), (-6, 0.0240, 0.0385, 0.0174), (0, 0.0220, 0.0395, 0.0184), (6, 0.0140, 0.0420, 0.0197)):
    box("body", [-wide, y - long - 0.0050, z - deep / 2], [wide, y, z + deep / 2], "wood", tilt)
    box("body", [-0.0045, y - long - 0.0030, z + deep / 2 - 0.0020], [0.0045, y, z + deep / 2 + 0.0014], "brass", tilt)
    y -= long * math.cos(math.radians(tilt)); z -= long * math.sin(math.radians(tilt))
bev("body", [-0.0225, y - 0.0160, z - 0.0240], [0.0225, y + 0.0020, z + 0.0250], "brass", 0.0100)
box("body", [-0.0200, y + 0.0010, z - 0.0215], [0.0200, y + 0.0060, z + 0.0225], "brass")
box("body", [-0.0130, y - 0.0200, z - 0.0150], [0.0130, y - 0.0150, z + 0.0160], "brass")
# the lock, right: its plate, the pan, the spring before it
bev("body", [0.0170, 0.0270, -0.1130], [0.0212, 0.0500, -0.0040], "light", 0.0020)
box("body", [0.0170, 0.0310, -0.0050], [0.0208, 0.0450, 0.0120], "light")
PAN = [0.0250, 0.0530, -0.0660]
box("body", [0.0180, 0.0455, -0.0770], [0.0330, 0.0500, -0.0550], "metal")
box("body", [0.0305, 0.0490, -0.0770], [0.0330, 0.0530, -0.0550], "metal")
for z in (-0.0770, -0.0570): box("body", [0.0180, 0.0490, z], [0.0330, 0.0530, z + 0.0020], "metal")
box("body", [0.0190, 0.0495, -0.0750], [0.0305, 0.0502, -0.0570], "grip")
box("body", [0.0212, 0.0300, -0.1090], [0.0262, 0.0340, -0.0740], "metal")
box("body", [0.0212, 0.0330, -0.0800], [0.0262, 0.0460, -0.0760], "metal")
# lid and steel, one piece: the lid over the pan, the steel standing up at its back
LID = [0.0255, 0.0520, -0.0820]
box("lid", [0.0195, 0.0525, -0.0830], [0.0335, 0.0565, -0.0545], "light")
box("lid", [0.0185, 0.0550, -0.0630], [0.0345, 0.0900, -0.0575], "light", -9)
box("lid", [0.0195, 0.0880, -0.0590], [0.0335, 0.0935, -0.0510], "light")
cyl("lid", 0.0255, 0.0510, 0.0040, -0.0850, -0.0795, "metal")
# the cock, as it stands when it has struck: a swan's neck, the jaws with the flint in leather, the screw and the spur the thumb takes
LOCK = [0.0250, 0.0400, -0.0260]
cyl("hammer", LOCK[0], LOCK[1], 0.0085, LOCK[2] - 0.0085, LOCK[2] + 0.0085, "metal")
box("hammer", [0.0215, 0.0400, -0.0360], [0.0295, 0.0620, -0.0200], "metal", 16)
box("hammer", [0.0215, 0.0560, -0.0330], [0.0295, 0.0760, -0.0200], "metal", -16)
box("hammer", [0.0180, 0.0690, -0.0430], [0.0335, 0.0730, -0.0150], "metal")
box("hammer", [0.0180, 0.0805, -0.0420], [0.0335, 0.0845, -0.0170], "metal")
box("hammer", [0.0195, 0.0730, -0.0440], [0.0320, 0.0805, -0.0180], "tan")
box("hammer", [0.0205, 0.0745, -0.0560], [0.0310, 0.0790, -0.0420], "dark")
box("hammer", [0.0240, 0.0845, -0.0330], [0.0275, 0.0960, -0.0280], "light")
box("hammer", [0.0215, 0.0930, -0.0345], [0.0300, 0.0965, -0.0265], "light")
box("hammer", [0.0020, 0.0660, -0.0160], [0.0290, 0.0715, -0.0030], "metal")
# the rod
RY = 0.0190
cyl("rod", 0, RY, 0.0043, -0.2860, -0.0800, "woodDark")
cyl("rod", 0, RY, 0.0064, -0.2960, -0.2830, "brass")
model = dict(muzzle=[0, BY, MZ], sight=round(BY + 0.0185, 5), fore=None, ads_z=-0.42, ads_turn=[10, 8, -20], trigger_travel=0.005, hammer_turn=-62, half=0.45,
             lock=LOCK, lid=LID, lid_turn=-78, pan=PAN, rod_out=0.225, rod_up=round(BY - RY, 5), rod_in=0.190, rod_head=[0, RY, -0.2900], parts=P)
# a horn, held along its length: the wide end at +z with its wooden plug, a brass nozzle at -z. Its middle line lies 0.022 over the palm
P = []
def ring(z0, z1, y, r, c): cyl("horn", 0, y, r, z0, z1, c)
ring(0.0600, 0.0680, 0.0260, 0.0225, "woodDark")
ring(0.0530, 0.0610, 0.0260, 0.0240, "brass")
for i in range(7):
    t = i / 7.0
    ring(0.0530 - 0.0230 * (i + 1), 0.0530 - 0.0230 * i, 0.0255 - 0.0040 * t + 0.0230 * t * t, 0.0228 - 0.0150 * t, "horn" if i % 2 else "hornDark")
ring(-0.1160, -0.1070, 0.0445, 0.0092, "brass")
ring(-0.1420, -0.1150, 0.0465, 0.0050, "brass")
horn = P
if __name__ == "__main__":
    d = json.load(open(F))
    d["models"]["flintlock"] = model
    d["horn"] = horn
    d["colors"].update(horn="#d8c49a", hornDark="#c4a978"); d["shine"].update(horn=0.45, hornDark=0.40)
    open(F, "w").write(fmt(d) + "\n")
