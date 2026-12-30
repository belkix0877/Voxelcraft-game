#!/usr/bin/env python3
"""The flintlock's sounds, made from recordings the game already has, all CC0 (docs/SOUND_CREDITS.md):
  gun_flintlock   the shot: black powder pushes more than it cracks, so the Scattergun's body slowed down, an explosion's first half
                  second and a low knock (made here) under it, the edge of both shotgun and Sidearm, and the hiss of it burning out
  flint_strike    the flint falls on the steel: a hard click, metal scraped, the powder in the pan catching
  flint_fizz      only the pan burns: that, and it hisses out
  flint_half      the cock drawn halfway: one heavy click
  flint_cock      ...and all the way: two
  flint_powder    grains running down the barrel
  flint_rod       the rod drawn out of its pipes;  flint_rod_in  and put back
  flint_ram       the ball driven down on the powder: wood on lead, in a tube
  flint_prime     a pinch of powder into the pan
  flint_lid       the lid snapped shut over it

    python3 tools/build_flintlock_sounds.py [out_dir]     # default: godot/assets/sounds

Needs Python 3 with NumPy and SciPy, and ffmpeg.
"""
import os, sys
import numpy as np
sys.path.insert(0, os.environ.get("TOOLS", os.path.dirname(os.path.abspath(__file__))))
from build_godot_sounds import OUT, SR, encode, fade, level
from build_rifle_sounds import take, filt, onset, unit, mix, fall
from build_revolver_sounds import strokes

LOUD = -10.8      # the shot (the long rifle: -14.8, the Scattergun: -16.1)

def click(r): return unit(onset(take("dryfire", 0, r)))
def ting(i, r): return unit(filt(onset(take("metal", i, r)), 1400, "highpass"))
def hiss(k, r, long):      # powder burning: the fizz, bright
    x = filt(take("fizz", k, r), 1800, "highpass")[: int(long * SR)]
    return unit(fade(x, 0.004, long * 0.6))

def punch(k):      # what you feel in the chest: a low knock that drops as the smoke leaves the barrel
    t = np.arange(int(0.42 * SR)) / SR
    pitch = 62 + [118, 108, 128][k] * np.exp(-t / 0.028)
    return unit(np.sin(2 * np.pi * np.cumsum(pitch) / SR) * np.minimum(1.0, t / 0.0015) * np.exp(-t / 0.026))

def shot(k):      # (the player, Dec 30: "make the fire a bit louder and impactful": the punch, a harder edge, and it rolls away)
    crack = unit(fall(filt(onset(take("gun_sidearm", k, 0.86)), 900, "highpass"), 0.030))
    edge = unit(fall(filt(onset(take("gun_scatter", k, 1.0)), 1500, "highpass"), 0.022))
    body = unit(onset(take("gun_scatter", k, [0.70, 0.74, 0.68][k])))
    t = np.arange(len(body)) / SR
    body *= np.clip((0.145 - t) / 0.06, 0.0, 1.0) ** 1.5      # (gone before the recording's own pump clicks, at 0.15 and 0.33 s)
    boom = filt(onset(take("boom", [2, 0, 1][k], [1.05, 1.0, 1.12][k])), 230, "lowpass")
    low = unit(fall(boom, 0.16))
    away = unit(fall(filt(onset(take("boom", [1, 2, 0][k], 0.9)), 700, "lowpass"), 0.34))
    x = mix(1.35, (crack, 0.0, 1.0), (edge, 0.0, 0.95), (body, 0.0, 1.0), (low, 0.006, 1.0), (punch(k), 0.001, 0.50), (away, 0.030, 0.42),
        (hiss(0, 0.8, 0.8), 0.05, 0.07))
    return np.tanh(unit(x) * 2.3)

# how loud each take is to the ear over its loudest eighth of a second, so that the three don't differ
def even(x, want, top):
    k = x - 0.0
    w = int(0.125 * SR); k = filt(k, 60, "highpass"); k = k + 0.58 * filt(k, 1700, "highpass")
    most = max(np.sqrt(np.mean(k[i:i + w] ** 2)) for i in range(0, len(k) - w, SR // 100))
    x = x * 10 ** (want / 20) / most
    over = np.abs(x).max() / 10 ** (top / 20)
    return np.tanh(x / 10 ** (top / 20)) * 10 ** (top / 20) if over > 1.0 else x

def grains(seed, long, how_many, rate):      # single grains, out of a step on gravel
    rng = np.random.default_rng(seed)
    src = filt(np.concatenate([take("step_gravel", i, rate) for i in range(3)]), 2200, "highpass")
    parts = []
    for i in range(how_many):
        a = int(rng.uniform(0, len(src) - 0.02 * SR)); g = fade(src[a:a + int(rng.uniform(0.004, 0.016) * SR)], 0.0005, 0.003)
        at = long * (i + rng.uniform()) / how_many
        parts.append((g / (np.abs(src).max()), at, (0.4 + 0.6 * rng.uniform()) * np.sin(np.pi * min(0.98, 0.06 + at / long * 0.92)) ** 0.5))
    return unit(mix(long + 0.03, *parts))

def main():
    out = sys.argv[1] if len(sys.argv) > 1 else OUT
    os.makedirs(out, exist_ok=True)
    def put(name, k, x, loud, tail=0.05): encode(fade(level(x, loud), 0.001, tail), os.path.join(out, "%s_%d.mp3" % (name, k)))
    for k in range(3): encode(fade(even(shot(k), LOUD, -1.0), 0.0003, 0.45), os.path.join(out, "gun_flintlock_%d.mp3" % k))
    for k in range(2):
        strike = mix(0.20, (click([0.95, 1.02][k]), 0.0, 0.9), (fall(ting([1, 3][k], 1.7), 0.03), 0.004, 0.6), (hiss(0, [1.15, 1.25][k], 0.16), 0.012, 0.45))
        put("flint_strike", k, filt(strike, 300, "highpass"), -15.5)
        put("flint_fizz", k, mix(0.75, (hiss(0, [0.95, 1.05][k], 0.70), 0.0, 1.0), (fall(ting([2, 0][k], 1.5), 0.05), 0.0, 0.15)), -19.0, 0.3)
        put("flint_half", k, filt(mix(0.14, (click([0.82, 0.88][k]), 0.0, 0.9), (fall(ting([0, 2][k], 1.3), 0.02), 0.002, 0.3)), 220, "highpass"), -17.0)
        put("flint_cock", k, filt(mix(0.22, (click([0.98, 1.05][k]), 0.0, 0.5), (click([0.74, 0.79][k]), 0.075, 1.0), (fall(ting([3, 1][k], 1.25), 0.025), 0.077, 0.35)), 200, "highpass"), -16.0)
        put("flint_powder", k, grains(11 + k, 0.36, 130, 1.5), -22.0)
        a, b = strokes([0.98, 1.05][k])
        wood = lambda i, r: unit(onset(take("step_wood", i, r)))
        put("flint_rod", k, filt(mix(0.30, (filt(a, 900, "highpass"), 0.0, 0.7), (fall(ting([1, 0][k], 1.1), 0.05), 0.16, 0.25)), 500, "highpass"), -20.0, 0.1)
        put("flint_rod_in", k, filt(mix(0.24, (filt(b, 700, "highpass"), 0.0, 0.55), (fall(wood(k, 1.7), 0.03), 0.10, 0.7)), 400, "highpass"), -20.0)
        put("flint_prime", k, grains(31 + k, 0.13, 40, 1.8), -25.0)
        put("flint_lid", k, filt(mix(0.16, (fall(ting([2, 1][k], 1.15), 0.035), 0.0, 0.8), (click([1.15, 1.22][k]), 0.0, 0.7)), 450, "highpass"), -17.5)
    for k in range(3):
        thump = unit(onset(take("dig_wood", k, [1.25, 1.18, 1.32][k])))
        put("flint_ram", k, mix(0.20, (fall(filt(thump, 900, "lowpass"), 0.035), 0.0, 0.9), (fall(unit(onset(take("shell", k, 0.85))), 0.03), 0.001, 0.35)), -17.0)

if __name__ == "__main__":
    main()
