#!/usr/bin/env python3
"""The revolver's sounds, made from recordings the game already has, all CC0 (docs/SOUND_CREDITS.md):
  gun_revolver   the shot: the Sidearm's crack over the Scattergun's body, faster and cut short, and a little of an explosion below
  rev_open       the catch, and the cylinder swinging out: a click, then the first stroke of the shotgun's pump, high and short
  rev_eject      the rod, and empties falling: a click and brass on brass
  rev_round      a round dropped into its chamber
  rev_shut       the cylinder home: the pump's second stroke, high, and the catch
  rev_cock       the hammer drawn back: two clicks, the second one the sear's
  rev_turn       a cylinder wrenched round on a stuck case: metal, then its ratchet

    python3 tools/build_revolver_sounds.py [out_dir]     # default: godot/assets/sounds

Needs Python 3 with NumPy and SciPy, and ffmpeg.
"""
import os, sys
import numpy as np
sys.path.insert(0, os.environ.get("TOOLS", os.path.dirname(os.path.abspath(__file__))))
from build_godot_sounds import OUT, SR, encode, fade, level
from build_rifle_sounds import take, filt, onset, unit, mix, fall

def shot(k):
    crack = unit(filt(onset(take("gun_sidearm", k, 0.92)), 500, "highpass"))
    body = unit(onset(take("gun_scatter", k, [1.12, 1.18, 1.08][k])))
    t = np.arange(len(body)) / SR
    body *= np.where(t < 0.06, 1.0, np.exp(-(t - 0.06) / 0.05))
    low = unit(fall(filt(onset(take("boom", [2, 0, 2][k], 1.5)), 200, "lowpass"), 0.07))
    return np.tanh(unit(mix(0.75, (crack, 0.0, 0.9), (body, 0.001, 0.8), (low, 0.003, 0.55))) * 1.6)

def strokes(rate):
    p = take("pump", 0, rate)
    e = np.sqrt(np.convolve(p ** 2, np.ones(1024) / 1024, "same")); lo, hi = int(len(p) * 0.35), int(len(p) * 0.6)
    cut = lo + int(np.argmin(e[lo:hi]))
    return unit(p[:cut]), unit(p[cut:])

def main():
    out = sys.argv[1] if len(sys.argv) > 1 else OUT
    os.makedirs(out, exist_ok=True)
    def put(name, k, x, loud, tail=0.05): encode(fade(level(x, loud), 0.001, tail), os.path.join(out, "%s_%d.mp3" % (name, k)))
    for k in range(3): encode(fade(level(shot(k), -12.0, -0.6), 0.0005, 0.2), os.path.join(out, "gun_revolver_%d.mp3" % k))
    click = lambda r: unit(onset(take("dryfire", 0, r)))
    ting = lambda i, r: unit(filt(onset(take("metal", i, r)), 1200, "highpass"))
    for k in range(2):
        a, b = strokes([1.55, 1.65][k])
        put("rev_open", k, filt(mix(0.26, (click([1.25, 1.35][k]), 0.0, 0.8), (a, 0.035, 0.6)), 300, "highpass"), -17.0)
        put("rev_shut", k, filt(mix(0.26, (b, 0.0, 0.8), (click([1.1, 1.18][k]), 0.05, 0.8)), 220, "highpass"), -15.5)
        put("rev_cock", k, filt(mix(0.20, (click([1.5, 1.6][k]), 0.0, 0.55), (click([1.15, 1.22][k]), 0.055, 0.9)), 350, "highpass"), -18.0)
        put("rev_eject", k, mix(0.55, (click(1.3), 0.0, 0.7), *[(fall(ting([0, 2, 3, 1, 4][(i + k) % 5], 1.5 + 0.17 * ((i * 3 + k) % 4)), 0.045), 0.05 + [0.0, 0.05, 0.085, 0.16, 0.22, 0.30][i] , [0.7, 0.5, 0.6, 0.4, 0.45, 0.25][i]) for i in range(6)]), -19.0, 0.12)
        put("rev_turn", k, filt(mix(0.42, (unit(onset(take("metal", [1, 3][k], 0.9))), 0.0, 0.7), *[(click(1.6 + 0.05 * i), 0.10 + 0.055 * i, 0.5) for i in range(4)]), 250, "highpass"), -17.0)
    for k in range(3):
        put("rev_round", k, filt(mix(0.16, (fall(unit(onset(take("shell", k, 1.55))), 0.05), 0.0, 0.8), (fall(ting(k, 1.9), 0.02), 0.012, 0.35)), 400, "highpass"), -18.5)

if __name__ == "__main__":
    main()
