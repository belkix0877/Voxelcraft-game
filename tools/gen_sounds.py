#!/usr/bin/env python3
"""Procedurally generate short WAV sound effects for Voxelcraft.

Uses only the standard library `wave` + `math` modules so it works anywhere.
Outputs mono 16-bit PCM WAVs into assets/sounds/.
"""
import math
import os
import random
import struct
import wave

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sounds")
os.makedirs(OUT, exist_ok=True)
RATE = 22050


def write_wav(name, samples):
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        frames = bytearray()
        for s in samples:
            v = max(-1.0, min(1.0, s))
            frames += struct.pack("<h", int(v * 32767))
        w.writeframes(bytes(frames))
    print("sound:", name, "%.2fs" % (len(samples) / RATE))


def env(i, n, attack=0.01, release=0.2):
    a = int(n * attack)
    r = int(n * release)
    if i < a:
        return i / max(1, a)
    if i > n - r:
        return max(0.0, (n - i) / max(1, r))
    return 1.0


def noise_burst(dur, base_freq, decay, color=1.0, vol=0.6, seed=0):
    n = int(RATE * dur)
    rnd = random.Random(seed)
    out = []
    last = 0.0
    for i in range(n):
        white = rnd.uniform(-1, 1)
        # simple low-pass to "color" the noise (thuddy vs sharp)
        last = last + (white - last) * color
        amp = math.exp(-decay * i / n)
        tone = math.sin(2 * math.pi * base_freq * i / RATE) * 0.25
        out.append((last + tone) * amp * vol * env(i, n))
    return out


def tone(dur, freq, vol=0.4, harmonics=(1.0, 0.3, 0.15), decay=3.0, attack=0.01):
    n = int(RATE * dur)
    out = []
    for i in range(n):
        t = i / RATE
        s = 0.0
        for k, amp in enumerate(harmonics, start=1):
            s += amp * math.sin(2 * math.pi * freq * k * t)
        amp = math.exp(-decay * i / n)
        out.append(s * vol * amp * env(i, n, attack))
    return out


def sweep(dur, f0, f1, vol=0.4, decay=2.0):
    n = int(RATE * dur)
    out = []
    phase = 0.0
    for i in range(n):
        frac = i / n
        f = f0 + (f1 - f0) * frac
        phase += 2 * math.pi * f / RATE
        amp = math.exp(-decay * i / n)
        out.append(math.sin(phase) * vol * amp * env(i, n))
    return out


def main():
    # Block break / dig sounds (earthy)
    write_wav("dig_grass", noise_burst(0.22, 180, 4.0, color=0.3, vol=0.55, seed=1))
    write_wav("dig_dirt", noise_burst(0.22, 140, 4.0, color=0.25, vol=0.55, seed=2))
    write_wav("dig_stone", noise_burst(0.20, 90, 5.0, color=0.5, vol=0.55, seed=3))
    write_wav("dig_wood", noise_burst(0.20, 220, 5.0, color=0.4, vol=0.55, seed=4))
    write_wav("dig_sand", noise_burst(0.22, 120, 4.0, color=0.2, vol=0.5, seed=5))
    write_wav("dig_glass", noise_burst(0.25, 600, 7.0, color=0.8, vol=0.6, seed=6))

    # Place block (short thud)
    write_wav("place", noise_burst(0.16, 160, 6.0, color=0.3, vol=0.5, seed=7))

    # Footstep
    write_wav("step", noise_burst(0.12, 130, 8.0, color=0.25, vol=0.35, seed=8))

    # UI click
    write_wav("click", tone(0.08, 880, vol=0.3, harmonics=(1.0,), decay=6.0))

    # Player hurt
    write_wav("hurt", sweep(0.25, 380, 140, vol=0.45, decay=3.0))

    # Splash / water
    write_wav("splash", noise_burst(0.4, 300, 2.5, color=0.6, vol=0.45, seed=9))

    # Mob ambient (zombie-ish growl)
    write_wav("zombie", sweep(0.55, 160, 90, vol=0.4, decay=1.2))
    # Mob hurt
    write_wav("mob_hurt", sweep(0.2, 500, 200, vol=0.4, decay=4.0))

    # Eat / craft success
    write_wav("eat", noise_burst(0.3, 200, 3.0, color=0.3, vol=0.35, seed=11))
    write_wav("craft", tone(0.18, 660, vol=0.3, harmonics=(1.0, 0.5), decay=4.0))

    # Level up / pickup
    write_wav("pickup", tone(0.14, 990, vol=0.3, harmonics=(1.0, 0.4), decay=5.0))

    # Explosion (TNT)
    write_wav("explode", noise_burst(0.8, 60, 1.5, color=0.15, vol=0.9, seed=13))

    print("done")


if __name__ == "__main__":
    main()
