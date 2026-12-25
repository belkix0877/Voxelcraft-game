#!/usr/bin/env python3
"""Brings the takes of one sound closer together in loudness, so digging or eating doesn't jump up and down.

    python3 tools/even_takes.py dig_stone place_stone ...        # names in godot/assets/sounds, without _0.mp3

Only the level changes, never the sound itself: a take further than 1.5 dB from the middle of its set is moved to
1.5 dB from it. A set with a take that can't be raised that far comes down as a whole. Takes that are close enough already aren't touched, so running it twice changes nothing.
Needs Python 3 with NumPy and SciPy, and ffmpeg.
"""
import glob, os, sys
import numpy as np
from scipy.signal import butter, sosfilt
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_godot_sounds import OUT, SR, encode
from build_recorded_steps import read

ROOM = 1.5      # dB a take may differ from the middle of its set

def heard(x):   # dB of the loudest 50 ms, without the deep bass the ear hardly weighs
    y = np.pad(sosfilt(butter(1, 300, "highpass", fs=SR, output="sos"), x), (0, SR // 20)); n = SR // 20
    k = lambda z: np.sqrt((z[:len(z) // n * n].reshape(-1, n) ** 2).mean(1) + 1e-12).max()
    return 20 * np.log10(max(k(y), k(y[n // 2:])))

def main():
    for name in sys.argv[1:]:
        files = sorted(glob.glob(os.path.join(OUT, name + "_[0-9]*.mp3"))); takes = [read(f) for f in files]
        was = [heard(x) for x in takes]; now = []
        # (a take with a sharp peak can't be raised as far as the others: then the loud ones come down to meet it)
        most = [db + 20 * np.log10(.97 / np.abs(x).max()) for x, db in zip(takes, was)]
        mid = min(float(np.median(was)), min(most) + ROOM)
        for f, x, db in zip(files, takes, was):
            want = float(np.clip(db, mid - ROOM, mid + ROOM)); g = min(10 ** ((want - db) / 20), .97 / np.abs(x).max())
            if abs(want - db) > .3 and abs(20 * np.log10(g)) > .3: encode(x * g, f); db += 20 * np.log10(g)
            now.append(db)
        print(f"{name:12s} spread {max(was) - min(was):.1f} -> {max(now) - min(now):.1f} dB")

if __name__ == "__main__":
    main()
