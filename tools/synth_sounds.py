#!/usr/bin/env python3
"""Renders Voxelcraft's synthesized sounds to MP3 files for the Godot version.

The browser version made these sounds live with WebAudio (legacy-web/game/js/11_audio.js): filtered-noise bursts,
pitch-swept tones, voice-like formants, ambient noise loops and a sparse generative piano. This script
ports the same recipes and renders several varied takes of each, so the Godot game plays them like its
recorded sounds (assets/sounds/<name>_<n>.mp3, mapped by assets/data/audio.json).

    python3 tools/synth_sounds.py [out_dir]        # default: godot/assets/sounds

Needs Python 3 with NumPy and SciPy, and ffmpeg.
"""
import math
import os
import random
import subprocess
import sys
import tempfile
import wave
import zlib

import numpy as np
from scipy.signal import lfilter

SR = 44100
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "godot", "assets", "sounds")


# ── primitives (ported from 11_audio.js) ──
def biquad(kind, f, q):
    """RBJ cookbook biquad coefficients (b, a) — same filter types WebAudio's BiquadFilterNode uses."""
    f = min(max(f, 10.0), SR * 0.49)
    w = 2 * math.pi * f / SR
    cw, sw = math.cos(w), math.sin(w)
    alpha = sw / (2 * max(q, 1e-4))
    if kind == "lowpass":
        b = [(1 - cw) / 2, 1 - cw, (1 - cw) / 2]
    elif kind == "highpass":
        b = [(1 + cw) / 2, -(1 + cw), (1 + cw) / 2]
    else:  # bandpass, constant 0 dB peak gain (WebAudio's bandpass)
        b = [alpha, 0, -alpha]
    a = [1 + alpha, -2 * cw, 1 - alpha]
    return np.array(b) / a[0], np.array(a) / a[0]


def envelope(n, attack, vol, dur_samples):
    """linear ramp to vol over `attack`, then exponential fall to 0.0008 at the end (WebAudio ramps)."""
    t = np.arange(n) / SR
    env = np.empty(n)
    a = max(attack, 1e-4)
    rise = t < a
    env[rise] = vol * t[rise] / a
    d = max(dur_samples / SR - a, 1e-4)
    k = np.log(0.0008 / max(vol, 1e-6)) / d
    env[~rise] = vol * np.exp(k * (t[~rise] - a))
    return env


class Buf:
    def __init__(self, seconds):
        self.x = np.zeros(int(seconds * SR) + SR)

    def add(self, t, sig):
        i = int(t * SR)
        if i >= len(self.x):
            return
        j = min(len(self.x), i + len(sig))
        self.x[i:j] += sig[: j - i]

    def burst(self, t, dur, kind, freq, q, vol, attack=0.004):
        n = int((dur + 0.05) * SR)
        noise = np.random.uniform(-1, 1, n)
        b, a = biquad(kind, freq, q)
        self.add(t, lfilter(b, a, noise) * envelope(n, attack, vol, int(dur * SR)))

    def tone(self, t, dur, kind, f0, f1, vol, attack=0.005):
        n = int((dur + 0.05) * SR)
        tt = np.arange(n) / SR
        f1 = max(20.0, f1)
        if f0 != f1:
            freq = f0 * (f1 / f0) ** np.clip(tt / dur, 0, 1)
        else:
            freq = np.full(n, f0)
        ph = 2 * np.pi * np.cumsum(freq) / SR
        if kind == "sine":
            w = np.sin(ph)
        elif kind == "square":
            w = np.sign(np.sin(ph))
        elif kind == "sawtooth":
            w = 2 * ((ph / (2 * np.pi)) % 1.0) - 1
        else:  # triangle
            w = 2 * np.abs(2 * ((ph / (2 * np.pi)) % 1.0) - 1) - 1
        self.add(t, w * envelope(n, attack, vol, int(dur * SR)))

    def grains(self, t, n, span, kind, f0, f1, q, vol):
        for _ in range(n):
            self.burst(t + random.random() * span, 0.008 + random.random() * 0.025, kind,
                       f0 + random.random() * (f1 - f0), q, vol * (0.4 + random.random() * 0.8), 0.001)

    def body(self, t, dur, freqs, q, vol):
        for f in freqs:
            self.burst(t, dur, "bandpass", f * (0.94 + random.random() * 0.12), q, vol, 0.001)

    def formant(self, t, dur, f0, f1, formants, vol, vib=0.0):
        n = int((dur + 0.05) * SR)
        tt = np.arange(n) / SR
        freq = f0 * (f1 / f0) ** np.clip(tt / dur, 0, 1)
        if vib:
            freq = freq + f0 * 0.05 * np.sin(2 * np.pi * vib * tt)
        saw = 2 * ((np.cumsum(freq) / SR) % 1.0) - 1
        out = np.zeros(n)
        for f, q, amp in formants:
            b, a = biquad("bandpass", f, q)
            out += lfilter(b, a, saw) * amp
        # gain: up to vol by 40 ms, hold until 60%, then exponential fall
        env = np.empty(n)
        rise = tt < 0.04
        env[rise] = vol * tt[rise] / 0.04
        hold = (tt >= 0.04) & (tt < dur * 0.6)
        env[hold] = vol
        fall = tt >= dur * 0.6
        d = max(dur * 0.4, 1e-3)
        env[fall] = vol * np.exp(np.log(0.0008 / vol) / d * (tt[fall] - dur * 0.6))
        self.add(t, out * env)

    def piano(self, t, f, dur, vol):
        n = int((dur + 0.1) * SR)
        tt = np.arange(n) / SR
        env = np.empty(n)
        r = tt < 0.008
        env[r] = vol * tt[r] / 0.008
        m = (tt >= 0.008) & (tt < 0.4)
        env[m] = vol * np.exp(np.log(0.3) / (0.4 - 0.008) * (tt[m] - 0.008))
        l = tt >= 0.4
        env[l] = vol * 0.3 * np.exp(np.log(0.0005 / (vol * 0.3)) / max(dur - 0.4, 0.1) * (tt[l] - 0.4))
        sig = np.zeros(n)
        for mul, kind, v in ((1, "triangle", 1.0), (2, "sine", 0.35), (3.01, "sine", 0.12)):
            ff = f * mul * 2 ** ((random.random() - 0.5) * 6 / 1200)
            ph = 2 * np.pi * ff * tt
            w = np.sin(ph) if kind == "sine" else 2 * np.abs(2 * ((ph / (2 * np.pi)) % 1.0) - 1) - 1
            sig += w * v
        self.add(t, sig * env)


def reverb(x, seconds=2.4, wet=0.35):
    n = int(seconds * SR)
    ir = np.random.uniform(-1, 1, n) * np.exp(-np.arange(n) / SR * 3.0 / seconds)
    b, a = biquad("lowpass", 3500, 0.7)
    ir = lfilter(b, a, ir)
    ir /= np.sqrt(np.sum(ir ** 2))
    L = len(x) + n
    tail = np.fft.irfft(np.fft.rfft(x, L) * np.fft.rfft(ir, L), L)
    out = np.concatenate([x, np.zeros(n)]) * (1 - wet) + tail * wet
    return out


# ── the sounds (recipes from 11_audio.js play()) ──
def r(a, b):
    return a + random.random() * (b - a)


SOUNDS = {
    "pop": (0.2, lambda s: s.tone(0, 0.07, "sine", r(600, 800), 1300, 0.22)),
    "eat": (0.7, lambda s: [s.burst(i * 0.13, 0.08, "bandpass", 2500, 1, 0.4) for i in range(4)]),
    "fizz": (0.5, lambda s: s.burst(0, 0.35, "highpass", 4000, 0.6, 0.35)),
    "swim": (0.45, lambda s: s.burst(0, 0.3, "lowpass", 900, 0.6, 0.18, 0.08)),
    "chime": (1.6, lambda s: [s.tone(i * 0.12, 1.2, "sine", 523 * 2 ** (n / 12), 523 * 2 ** (n / 12), 0.1) for i, n in enumerate((0, 4, 7))]),
    "death": (1.1, lambda s: s.tone(0, 0.9, "sawtooth", 220, 70, 0.2)),
    "pig": (0.7, lambda s: [(s.formant(i * 0.17, 0.13, r(160, 200), 110, [(500, 5, 1), (1300, 6, 0.5)], 0.35),
                            s.burst(i * 0.17, 0.1, "bandpass", 700, 3, 0.12)) for i in range(random.choice((2, 3)))]),
    "cow": (1.3, lambda s: s.formant(0, 1.1, 128, 96, [(420, 5, 1), (800, 6, 0.6), (2400, 8, 0.15)], 0.4, 4)),
    "bow": (0.35, lambda s: (s.tone(0, 0.18, "triangle", 320, 140, 0.18), s.burst(0, 0.12, "bandpass", 1800, 1.5, 0.15))),
    "skeleton": (0.45, lambda s: [s.body(i * 0.05 + random.random() * 0.02, 0.03, [r(900, 1500), 2200], 12, 0.25) for i in range(5)]),
    "imp": (0.5, lambda s: (s.formant(0, 0.35, r(420, 500), 600, [(900, 6, 1), (2200, 8, 0.4)], 0.22, 9), s.burst(0, 0.2, "bandpass", 1800, 2, 0.1))),
    "fireball": (0.7, lambda s: (s.burst(0, 0.5, "bandpass", 700, 0.8, 0.4, 0.05), s.tone(0, 0.4, "sawtooth", 160, 60, 0.12))),
    "roll": (0.25, lambda s: s.burst(0, 0.14, "bandpass", r(380, 460), 1.2, 0.25, 0.02)),
    "ollie": (0.2, lambda s: (s.body(0, 0.05, [900, 2400], 10, 0.6), s.body(0.03, 0.05, [600, 1700], 9, 0.4))),
    "land": (0.25, lambda s: (s.body(0, 0.06, [500, 1300], 8, 0.7), s.burst(0, 0.1, "lowpass", 500, 0.8, 0.4, 0.004))),
    "slide": (0.3, lambda s: (s.burst(0, 0.08, "bandpass", 2600, 2, 0.35, 0.01), s.body(0.1, 0.05, [1200, 2600], 10, 0.5))),
    "shell": (0.15, lambda s: s.body(0, 0.05, [800, 1700], 8, 0.45)),
    "villager": (0.6, lambda s: s.formant(0, 0.42, r(190, 230), 150, [(560, 5, 1), (1250, 6, 0.45)], 0.26, 4)),
    "spider": (0.7, lambda s: (s.burst(0, 0.45, "highpass", 3600, 0.8, 0.28, 0.06), s.grains(0.1, 10, 0.35, "bandpass", 1500, 2600, 4, 0.3))),
    "drip": (0.2, lambda s: s.tone(0, 0.12, "sine", 1600, 900, 0.05)),
    "thunder": (3.4, lambda s: (s.burst(0, 0.4, "lowpass", 900, 0.5, 0.9),
                                [s.burst(0.2 + i * 0.35 + random.random() * 0.2, 1.2, "lowpass", r(160, 260), 0.6, 0.7, 0.08) for i in range(6)])),
    "bird": (0.9, lambda s: bird(s)),
    "cricket": (0.5, lambda s: cricket(s)),
}


def bird(s):
    base, notes, t = r(2200, 4400), random.randint(2, 6), 0.02
    for _ in range(notes):
        f = base * r(0.85, 1.25)
        s.tone(t, r(0.07, 0.12), "sine", f, f * (1.35 if random.random() < 0.5 else 0.75), 0.6, 0.004)
        t += r(0.09, 0.17)


def cricket(s):
    f = r(4200, 4800)
    for i in range(random.randint(3, 5)):
        s.tone(0.02 + i * 0.055, 0.03, "sine", f, f, 0.8, 0.002)


TAKES = {"thunder": 3, "bird": 6, "cricket": 4, "cow": 3, "death": 2, "chime": 1}


def loop_noise(kind, freq, q, seconds=8.0):
    """a seamless filtered-noise loop: filter a longer stretch and crossfade its tail into its head."""
    n, xf = int(seconds * SR), int(1.0 * SR)
    noise = np.random.uniform(-1, 1, n + xf + SR)
    b, a = biquad(kind, freq, q)
    y = lfilter(b, a, noise)[SR:]
    head, tail = y[:xf], y[n:n + xf]
    fade = np.linspace(0, 1, xf)
    y = y[:n].copy()
    y[:xf] = head * fade + tail * (1 - fade)
    return y


LOOPS = {"amb_wind": ("lowpass", 420, 0.8), "amb_cave": ("lowpass", 110, 1.2), "amb_rain": ("bandpass", 2600, 0.4),
         "amb_lava": ("lowpass", 300, 1.0), "amb_stream": ("bandpass", 1300, 0.5)}


def music_piece(seed):
    """one stretch of the web version's sparse generative piano (updateMusic)"""
    random.seed(seed)
    np.random.seed(seed)
    scales = [[0, 2, 4, 7, 9], [0, 3, 5, 7, 10], [0, 2, 5, 7, 9]]
    scale = random.choice(scales)
    root = random.choice([196, 220, 174.6, 207.6])
    beat, bars = r(0.62, 0.87), random.randint(12, 19)
    s = Buf(bars * beat * 4 + 6)

    def note(deg, octave):
        return root * 2 ** octave * 2 ** (scale[deg % 5] / 12 + deg // 5)

    t, deg = 0.5, random.randint(0, 4)
    for b in range(bars):
        chord = [0, 3, 1, 4][b % 4]
        for i, k in enumerate((0, 2, 4)):
            s.piano(t + i * 0.02, note(chord + k, -1), 3.2, 0.05)
        for st in range(4):
            if random.random() < 0.55:
                deg = max(-2, min(9, deg + random.choice((-2, -1, -1, 0, 1, 1, 2))))
                s.piano(t + st * beat + (beat / 2 if random.random() < 0.2 else 0), note(deg, 1), 2.2, 0.075)
        t += beat * 4
    return reverb(s.x[: int((t + 3.5) * SR)], 2.6, 0.38)


def write_mp3(path, x, peak=0.89, bitrate="96k"):
    """writes MP3 (or Ogg Vorbis when the path ends in .ogg — gapless, so loops don't click)"""
    m = np.max(np.abs(x)) or 1.0
    x = np.clip(x / m * peak, -1, 1)
    pcm = (x * 32767).astype(np.int16)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        wav = tmp.name
    with wave.open(wav, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    codec = ["-c:a", "libvorbis", "-q:a", "4"] if path.endswith(".ogg") else ["-b:a", bitrate]
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav] + codec + [path], check=True)
    os.unlink(wav)


def trim(x):
    nz = np.nonzero(np.abs(x) > 1e-4)[0]
    return x[: nz[-1] + int(0.03 * SR)] if len(nz) else x


def main():
    os.makedirs(OUT, exist_ok=True)
    made = 0
    for name, (length, fn) in SOUNDS.items():
        for k in range(TAKES.get(name, 4)):
            seed = zlib.crc32(("%s:%d" % (name, k)).encode())   # stable across runs
            random.seed(seed)
            np.random.seed(seed % (2 ** 31))
            s = Buf(length)
            fn(s)
            write_mp3(os.path.join(OUT, "syn_%s_%d.mp3" % (name, k)), trim(s.x))
            made += 1
    for name, (kind, f, q) in LOOPS.items():
        np.random.seed(len(name))
        write_mp3(os.path.join(OUT, "%s.ogg" % name), loop_noise(kind, f, q), peak=0.7)
        made += 1
    for k in range(6):
        write_mp3(os.path.join(OUT, "music_%d.mp3" % k), music_piece(1000 + k), peak=0.8, bitrate="112k")
        made += 1
    print("wrote %d files to %s" % (made, os.path.abspath(OUT)))


if __name__ == "__main__":
    main()
