#!/usr/bin/env python3
"""The long rifle's sounds, made from recordings the game already has (all CC0, see docs/SOUND_CREDITS.md):
  gun_longrifle   the shot: the crack of the Sidearm's recording, the Scattergun's body slowed down, and the first
                  third of a second of an explosion under it, low, for the weight
  rifle_roll      the same shot coming back off the land, played outdoors only (autoload/audio.gd)
  bolt_open       the bolt lifted and drawn back: the first stroke of the pump, higher, with a metal tick before it
  bolt_close      pushed home and turned down: the second stroke, then the click of the firing pin's spring

    python3 tools/build_rifle_sounds.py [out_dir]        # default: godot/assets/sounds

Needs Python 3 with NumPy and SciPy, and ffmpeg. The same every time (fixed random seed).
"""
import os, sys
import numpy as np
from scipy.signal import butter, sosfilt, fftconvolve
sys.path.insert(0, os.environ.get("TOOLS", os.path.dirname(os.path.abspath(__file__))))
from build_godot_sounds import OUT, SR, encode, load, trim, fade, level

rng = np.random.default_rng(1862)
def take(name, i, rate=1.0): return load(os.path.join(OUT, "%s_%d.mp3" % (name, i)), rate)
def filt(x, hz, kind, order=2): return sosfilt(butter(order, hz, kind, fs=SR, output="sos"), x)
def onset(x):      # from just before the shot itself
    return x[max(0, int(np.argmax(np.abs(x) > np.abs(x).max() * 0.35)) - 40):]
def unit(x): return x / np.abs(x).max()
def mix(n, *layers):
    out = np.zeros(int(n * SR))
    for x, at, g in layers:
        a = int(at * SR); m = min(len(x), len(out) - a)
        out[a:a + m] += x[:m] * g
    return out
def fall(x, t):    # dies away with time constant t (seconds)
    return x * np.exp(-np.arange(len(x)) / SR / t)

def shot(k):
    crack = unit(filt(onset(take("gun_sidearm", k)), 700, "highpass"))
    body = unit(onset(take("gun_scatter", k, [0.80, 0.84, 0.78][k])))
    t = np.arange(len(body)) / SR      # that recording has a wall coming back at a quarter second, which here would be a second bang
    body *= np.where(t < 0.1, 1.0, np.exp(-(t - 0.1) / 0.11))
    low = unit(fall(filt(onset(take("boom", [0, 2, 0][k], [1.25, 1.2, 1.35][k])), 170, "lowpass"), 0.11))
    x = mix(1.0, (crack, 0.0, 0.75), (body, 0.0015, 1.0), (low, 0.004, 0.9))
    return np.tanh(unit(x) * 1.7)

def land(seed):    # the way back from the land around: many slopes, each smeared, and duller and fainter the further off it is
    r = np.random.default_rng(seed); n = int(2.9 * SR); out = np.zeros(n)
    for d in np.sort(r.uniform(0.10, 1.9, 46)):
        a = int(d * SR); m = min(int(r.uniform(0.14, 0.42) * SR), n - a)
        burst = r.standard_normal(m) * np.sin(np.linspace(0, np.pi, m)) ** 1.5 / np.sqrt(m)
        out[a:a + m] += filt(burst, 2400 * np.exp(-d * 1.2) + 240, "lowpass") * np.exp(-d * 1.7) * r.uniform(0.35, 1.0)
    return out

def main():
    out = sys.argv[1] if len(sys.argv) > 1 else OUT
    os.makedirs(out, exist_ok=True)
    shots = [shot(k) for k in range(3)]
    for k, x in enumerate(shots):
        encode(fade(level(x, -11.5, -0.6), 0.0005, 0.25), os.path.join(out, "gun_longrifle_%d.mp3" % k))
        roll = filt(fftconvolve(x, land(40 + k))[: int(3.2 * SR)], 70, "highpass")
        encode(fade(level(roll, -27.0, -8.0), 0.02, 0.9), os.path.join(out, "rifle_roll_%d.mp3" % k))
    pump = [take("pump", 0, r) for r in (1.12, 1.18)]
    for k, p in enumerate(pump):
        # the pump's two strokes: before and after its quiet middle
        e = np.sqrt(np.convolve(p ** 2, np.ones(1024) / 1024, "same")); lo, hi = int(len(p) * 0.35), int(len(p) * 0.6)
        cut = lo + int(np.argmin(e[lo:hi]))
        tick = unit(filt(take("metal", [0, 2][k], 1.3), 500, "highpass"))
        spring = unit(take("dryfire", 0, [0.92, 1.0][k]))
        a = mix(0.42, (tick, 0.0, 0.35), (unit(p[:cut]), 0.07, 0.9))
        b = mix(0.42, (unit(p[cut:]), 0.0, 1.0), (spring, 0.17, 0.4))
        for name, x in (("bolt_open", a), ("bolt_close", b)):
            encode(fade(level(filt(x, 160, "highpass"), -15.5), 0.002, 0.06), os.path.join(out, "%s_%d.mp3" % (name, k)))

if __name__ == "__main__":
    main()
