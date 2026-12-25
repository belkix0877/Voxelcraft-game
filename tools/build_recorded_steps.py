#!/usr/bin/env python3
"""Cuts the sounds the player chose by ear from real recordings: footsteps on stone, wood and metal, one real gun for
each weapon, arrow hits, explosions, a clap of thunder overhead, stones shifting far off in a cave, and the rare noises
that make a dark cave feel as if you're not alone.

    python3 tools/build_recorded_steps.py <cache_dir> [out_dir] [all]     # out_dir: godot/assets/sounds unless given

Only what the player has picked is written (PICKED); with "all", the ones still waiting for the player's ear too: steps on
metal and another sidearm (he kept the old ones for now). When one is picked, add it here, and its recording to RECORDED in
build_godot_sounds.py.

Everything comes from archive.org (fetched when missing) and from break_stone, door_close, dig_wood and step_gravel in
godot/assets/sounds. What the player taught us: plain recordings beat layered ones; one take is one clean hit.
Needs Python 3 with NumPy and SciPy, ffmpeg, curl and unzip.
"""
import glob, os, subprocess, sys
import numpy as np
from scipy.signal import butter, iirpeak, lfilter, sosfilt
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_godot_sounds import IA, OUT, SR, encode, fetch

PICKED = ("step_stone", "cave_stones", "step_wood", "arrow_hit", "gun_repeater", "gun_scatter", "boom", "thunder_near", "unseen")
HOP = 220                       # 5 ms: how finely loudness is looked at
GUNS = "the-free-firearm-sound-effects-library-by-still-north-media"

def read(path):
    raw = subprocess.run(["ffmpeg", "-v", "quiet", "-i", path, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).astype(np.float64)

def shipped(name): return read(os.path.join(OUT, name + ".mp3"))
def loud(x, hop=HOP): return np.sqrt((x[:len(x) // hop * hop].reshape(-1, hop) ** 2).mean(1) + 1e-12)
def low_cut(x, hz, order=2): return sosfilt(butter(order, hz, "highpass", fs=SR, output="sos"), x)
def high_cut(x, hz, order=2): return sosfilt(butter(order, hz, "lowpass", fs=SR, output="sos"), x)
def pitch(x, r): return np.interp(np.arange(0, len(x), r), np.arange(len(x)), x)
def one(x): return x / np.abs(x).max()
def press(x, k): return np.tanh(one(x) * k) / np.tanh(k)

def fade(x, ms):
    y = x.copy(); n = min(len(y), int(ms * SR / 1000)); k = int(.0008 * SR)
    y[-n:] *= np.cos(np.linspace(0, np.pi / 2, n)) ** 2; y[:k] *= np.linspace(0, 1, k)
    return y

def level(x, db, ceil=.89):     # the loudest 50 ms at db, no peak over the ceiling
    x = x * 10 ** (db / 20) / loud(x, SR // 20).max()
    return x * min(1.0, ceil / np.abs(x).max())

def onset(x, pre=3, share=.12): return x[max(0, int(np.argmax(np.abs(x) > share * np.abs(x).max())) - int(pre * SR / 1000)):]

def at(x, t, secs, pre=.003):   # from the loudest moment within 35 ms of t
    a = int((t - .035) * SR); j = a + int(np.abs(x[a:a + int(.07 * SR)]).argmax()) - int(pre * SR)
    return x[j:j + int(secs * SR)]

def pick(x, low, centre, dies, n, secs, db, over, before, second=.33):
    """The n clearest single hits: they stand out, nothing just before, no second hit in the same take."""
    x = low_cut(x, low); e = loud(x); found = []
    for i in range(60, len(e) - 90):
        bg = np.median(e[i - 60:i + 80])
        if e[i] != e[i - 25:i + 30].max() or e[i] < over * bg or e[i - 12:i - 3].max() > before * e[i]: continue
        if e[i + (12 if secs > .15 else 6):i + int(secs * 200) - 2].max() > second * e[i]: continue
        y = x[i * HOP - int(.004 * SR):i * HOP + int((secs - .004) * SR)]
        P = np.abs(np.fft.rfft(y[:int(.12 * SR)] * np.hanning(int(.12 * SR)))) ** 2; F = np.fft.rfftfreq(int(.12 * SR), 1 / SR)
        c = np.exp((np.log(F[1:]) * P[1:]).sum() / P[1:].sum()); gone = np.where(e[i:i + 80] < .1 * e[i])[0]
        if centre[0] < c < centre[1] and len(gone) and dies[0] <= gone[0] * 5 <= dies[1]: found.append((e[i] / bg, y))
    found.sort(key=lambda f: -f[0]); assert len(found) >= n, (len(found), n)
    return [level(fade(y, secs * 400), db) for _, y in found[:n]]

def room(secs, bright, dark=110, seed=17):   # a big empty place
    n = int(secs * SR); return low_cut(high_cut(np.random.default_rng(seed).standard_normal(n) * np.exp(-6.9 * np.arange(n) / n), bright, 1), dark)

def far(x, wet, r):             # lost in that place: mostly what the walls give back
    L = len(x) + len(r); N = 2 ** int(np.ceil(np.log2(L))); w = np.fft.irfft(np.fft.rfft(x, N) * np.fft.rfft(r, N), N)[:L]
    y = one(w) * np.abs(x).max() * wet; y[:len(x)] += x * (1 - wet)
    return y

def behind(x, db, ms=260):      # a slight reverb: the step itself, untouched, with a small room after it
    r = room(ms / 1000, 3000, 180, 4); r[:int(.007 * SR)] = 0; L = len(x) + len(r); N = 2 ** int(np.ceil(np.log2(L)))
    w = np.fft.irfft(np.fft.rfft(x, N) * np.fft.rfft(r, N), N)[:L]; w *= np.abs(x).max() / np.abs(w).max() * 10 ** (db / 20); w[:len(x)] += x
    return fade(w, 120)

def row(secs, *parts):          # (sound, seconds, dB)
    y = np.zeros(int(secs * SR))
    for x, t, db in parts: a = int(t * SR); x = x[:len(y) - a]; y[a:a + len(x)] += x * 10 ** (db / 20)
    return y

def iron(step, i):              # a light clang on a real step: an iron plate's notes, which don't belong together
    st = np.pad(step, (0, int(.5 * SR)))[:int(.5 * SR)]; ring = np.zeros(len(st)); q = (1, .95, 1.06, .9, 1.02, .97)[i % 6]
    for k, (hz, ms, g) in enumerate(((690, 330, 1), (1130, 260, .8), (1870, 200, .6), (2790, 140, .4))):
        w = hz * q * (1 + .012 * ((i * 7 + k * 3) % 5 - 2)); b, a = iirpeak(w, w * np.pi * ms / 1000 / 6.9 * 1.7, fs=SR); ring += g * one(lfilter(b, a, st))
    return level(fade(one(st) + .35 * one(ring), 200), -20.5)

def gun(x, times, secs, low, db, rate):
    return [pitch(level(press(fade(at(low_cut(x, low), t, secs), secs * 600), 1.6), db), rate) for t in times]

def blast(x, t, rate, secs=2.6):   # a shot in the open, slowed until it's huge
    y = one(pitch(at(low_cut(x, 25), t, secs * rate, .002), rate)); e = np.convolve(loud(y, 882), np.ones(5) / 5, "same")
    g = np.interp(np.arange(len(y)), np.arange(len(e)) * 882 + 441, (np.maximum(e, .01) / e.max()) ** -.3); g[:int(.05 * SR)] = np.minimum(g[:int(.05 * SR)], 1.2)
    y = fade(press(y * g, 2.2), 1500); return level(y + 1.6 * high_cut(y, 130), -8.5)

def main():
    cache = sys.argv[1]; out = sys.argv[2] if len(sys.argv) > 2 else OUT; os.makedirs(out, exist_ok=True)
    tape = lambda slug: read(glob.glob(os.path.join(fetch(cache, "aporee_" + slug), "*.mp3"))[0])
    lib = os.path.join(cache, "firearms")
    if not glob.glob(lib + "/**/*.wav", recursive=True):
        os.makedirs(lib, exist_ok=True); z = os.path.join(lib, "lib.zip")
        subprocess.run(["curl", "-sL", "--max-time", "900", "-o", z, f"{IA}/download/{GUNS}/Prepared%20SFX%20Library.zip"], check=True); subprocess.run(["unzip", "-q", "-o", z, "-d", lib], check=True); os.remove(z)
    shot = lambda name: read(glob.glob(f"{lib}/**/{name}", recursive=True)[0])
    S = {}
    lane = tape("63152_72660"); bridge = tape("37135_42540"); cats = tape("47995_54581")
    S["step_stone"] = pick(lane, 150, (400, 1700), (10, 120), 12, .2, -20, 5, .2)
    old = [shipped(f"step_wood_{k}") for k in range(8)]                 # the steps on wood he liked, and the last bit of a wooden room behind them
    if max(map(len, old)) < .38 * SR: S["step_wood"] = [behind(x, -9) for x in old]          # (already done otherwise)
    S["step_metal"] = [iron(s, i) for i, s in enumerate(S["step_stone"][:10])]
    S["arrow_hit"] = pick(bridge, 200, (450, 1600), (5, 30), 6, .14, -18, 12, .08, .2)
    S["gun_sidearm"] = gun(shot("X_39P.wav"), (1.407, 6.445, 10.666), .5, 120, -18, 1.07)
    S["gun_repeater"] = gun(shot("C_28P.wav"), (.609, 3.263, 6.026, 9.159), .35, 50, -16.5, .8)
    S["gun_scatter"] = gun(shot("N_26P.wav"), (.788, 4.57, 7.942), 1.1, 35, -13, .88)
    S["boom"] = [blast(shot(f), t, r) for f, t, r in (("N_26P.wav", .788, .36), ("N_26P.wav", 4.57, .42), ("K_22P.wav", 7.443, .38), ("O_17P.wav", 3.702, .40))]
    t = tape("65306_75425")[int(43.8 * SR):int(52.8 * SR)]; t = low_cut(t, 28) + 1.8 * low_cut(t, 900, 1); S["thunder_near"] = [level(press(fade(t, 2500), 1.6), -9)]
    # a cave: a stone shifting far away
    deep = room(2.8, 1400, 20, 3); rock = [one(high_cut(pitch(one(onset(shipped(f"break_stone_{k}"))), .6), 900)) for k in range(6)]
    S["cave_stones"] = [level(fade(far(row(1.6, (rock[i], 0, 0), *([(rock[(i + 2) % 6], .35 + .08 * i, -7)] if i % 3 else [])), 1, deep), 900), -26) for i in range(6)]
    # not alone: each of these is its own small story, and all of them are far off and rare
    hall = room(3.5, 2200); near = room(1.8, 2600, 150, 8); U = []
    cry = lambda t, s, r, top, wet: far(one(high_cut(pitch(low_cut(cats[int(t * SR):int((t + s) * SR)], 210), r), top)), wet, hall)
    U.append(cry(8.12, 3.2, .62, 3200, .65)); U.append(cry(6.5, 1.3, .55, 2600, .7)); U.append(cry(45.46, 1.3, .5, 2200, .68))     # two cats wailing at each other
    g = pitch(low_cut(tape("19492_22637")[int(86.0 * SR):int(89.4 * SR)], 45), .78); k = int(.25 * SR); g[:k] *= np.linspace(0, 1, k) ** 1.5
    g = np.tanh(one(low_cut(fade(g, 500), 80, 1)) * 3); g = low_cut(high_cut(g + 2.6 * low_cut(g, 420), 2000), 90)
    U.append(far(one(g), .68, hall))                                                                                                  # a buffalo growling on the prairie, a long way down
    U.append(far(one(high_cut(pitch(low_cut(tape("70147_81709")[int(1.0 * SR):int(2.4 * SR)], 300), .5), 1800)), .85, hall))          # a fox's scream, from very deep down
    wood = [one(high_cut(pitch(onset(shipped(f"dig_wood_{k}")), .62), 1500)) for k in range(3)]
    U.append(far(row(3.2, (wood[0], 0, 0), (wood[1], .52, -2), (wood[0], 1.95, -5)), .6, near))                                        # knock, knock … knock
    U.append(far(one(high_cut(pitch(onset(shipped("door_close_1")), .6), 1300)), .8, hall))                                            # somebody shut a door, where there is none
    r = np.random.default_rng(4); grit = [one(low_cut(onset(shipped(f"break_stone_{k}"))[:int(.05 * SR)], 900)) for k in range(6)]; t = 0.0; roll = []
    for i in range(9): roll.append((pitch(grit[i % 6], r.uniform(.75, 1.15)), t, -i * 1.6 + r.uniform(-2, 2))); t += .42 * .83 ** i + .02
    U.append(far(row(2.6, *roll), .88, room(3.6, 1700, 150, 21)))                                                                      # a pebble kicked loose, a long way off in a big cave
    drag = [one(high_cut(low_cut(pitch(shipped(f"step_gravel_{k}"), .5), 120), 1400)) for k in range(4)]
    U.append(far(row(4.4, (drag[0], 0, -3), (drag[1], 1.15, 0), (drag[2], 2.5, -4)), .6, near))                                         # something heavy dragged, a bit at a time
    U.append(far(high_cut(pitch(low_cut(fade(tape("46305_52604")[int(175.0 * SR):int(177.2 * SR)], 400), 220), .72), 3600), .5, hall)[:int(5.8 * SR)])    # a hut's door, moving by itself
    S["unseen"] = [level(fade(u, 900), {3: -29, 7: -34}.get(i, -26)) for i, u in enumerate(U)]
    # (your own steps going on after you've stopped are step_stone itself, a little behind you: no files of their own)
    for name, takes in S.items():
        if name not in PICKED and "all" not in sys.argv[3:]: continue
        for f in glob.glob(os.path.join(out, name + "_[0-9]*.mp3")): os.remove(f)
        for i, y in enumerate(takes): encode(y, os.path.join(out, f"{name}_{i}.mp3"))
        print(f"{name:13s} {len(takes):2d} takes, loudest 50 ms", " ".join(f"{20 * np.log10(loud(y, SR // 20).max()):.0f}" for y in takes), "| seconds", " ".join(f"{len(y) / SR:.1f}" for y in takes))

if __name__ == "__main__":
    main()
