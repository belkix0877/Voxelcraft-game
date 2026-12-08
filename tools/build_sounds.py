#!/usr/bin/env python3
"""Builds game/data/sounds.js from CC0 recordings (see game/data/SOUND_CREDITS.md).

usage: python3 tools/build_sounds.py <folder with the extracted packs>

Each entry: game sound name -> source files (globs, relative to the packs folder), optional
ffmpeg filter, loudness target (dB RMS over the sound itself), max length and variant count.
Every sound is trimmed to its first event, faded out, levelled and encoded as mono MP3
(plays everywhere, including Safari), then embedded as base64 so it loads from file://.
"""
import base64, glob, json, os, subprocess, sys
import numpy as np

SR = 32000
P = sys.argv[1] if len(sys.argv) > 1 else '.'
OUT = os.path.join(os.path.dirname(__file__), '..', 'game', 'data', 'sounds.js')

# name: (globs, filter, rms dB, max seconds, max variants)
MAP = {
    # footsteps by surface
    'step_stone':  (['Fantozzi-footsteps/**/Fantozzi-Stone*.ogg'], 'highpass=f=90', -19, 0.35, 6),
    'step_sand':   (['Fantozzi-footsteps/**/Fantozzi-Sand*.ogg'], 'highpass=f=120', -21, 0.35, 6),
    'step_grass':  (['Fantozzi-footsteps/**/Fantozzi-Sand*.ogg'], 'highpass=f=150,lowpass=f=2600', -21, 0.32, 6),
    'step_gravel': (['corsica_s-walking_in_snow/**/*gravel_0[1-9].flac', 'corsica_s-walking_in_snow/**/*gravel_1*.flac'], 'highpass=f=100', -20, 0.38, 6),
    'step_snow':   (['corsica_s-walking_in_snow/**/*gravel_and_ice_*.flac'], 'highpass=f=100,lowpass=f=3200', -22, 0.38, 6),
    'step_wood':   (['RPGsounds_Kenney/**/footstep0*.ogg'], 'highpass=f=80', -18, 0.3, 8),
    # digging and breaking
    'dig_wood':    (['independent_nu_ljudbank-wood_crack_hit_destruction/**/impactwood*.flac'], 'highpass=f=80', -18, 0.3, 8),
    'dig_stone':   (['sfx_breaking_and_falling/**/bfh1_hit_*.ogg'], 'highpass=f=120', -19, 0.3, 8),
    'break_wood':  (['independent_nu_ljudbank-wood_crack_hit_destruction/**/crack*.flac'], 'highpass=f=80', -16, 0.38, 6),
    'break_stone': (['sfx_breaking_and_falling/**/bfh1_rock_breaking_*.ogg', 'sfx_breaking_and_falling/**/bfh1_rock_falling_*.ogg'], 'highpass=f=80', -16, 0.7, 6),
    'break_glass': (['sfx_breaking_and_falling/**/bfh1_glass_breaking_*.ogg'], 'highpass=f=200', -17, 0.9, 5),
    'place_wood':  (['independent_nu_ljudbank-wood_crack_hit_destruction/**/impactwood1*.flac'], 'highpass=f=80', -17, 0.25, 5),
    'place_stone': (['sfx_breaking_and_falling/**/bfh1_hit_0*.ogg'], 'highpass=f=100', -18, 0.25, 5),
    'metal':       (['sfx_breaking_and_falling/**/bfh1_metal_hit_*.ogg'], 'highpass=f=150', -19, 0.6, 5),
    # world
    'door_open':   (['RPGsounds_Kenney/**/doorOpen_*.ogg'], '', -18, 0.9, 2),
    'door_close':  (['RPGsounds_Kenney/**/doorClose_*.ogg'], '', -18, 0.9, 4),
    'splash':      (['water-splash-slime-sfx/**/splash_*.ogg'], 'highpass=f=80', -18, 1.0, 6),
    'slime':       (['water-splash-slime-sfx/**/slime_*.ogg'], '', -20, 0.5, 6),
    'boom':        (['100-CC0-SFX_0/**/explosion.ogg', '25-CC0-bang-sfx/**/cannon_*.ogg'], '', -14, 1.8, 4),
    'click':       (['UI_SFX_Set/**/click[1-5].wav'], '', -22, 0.15, 5),
    'cloth':       (['RPGsounds_Kenney/**/cloth*.ogg'], '', -22, 0.5, 4),
    # combat
    'hit':         (['independent_nu_ljudbank-hits_and_punches/**/hit*.flac'], 'highpass=f=70', -16, 0.3, 8),
    'zombie':      (['monster_-_starninjas/**/monster.*.ogg'], 'highpass=f=70', -20, 1.4, 8),
    'sheep':       (['sheep_baa.ogg'], 'highpass=f=150', -21, 1.2, 1),
    # guns
    'gun_sidearm': (['guns/**/Walther PPQ/*.wav', 'guns/**/1911/*.wav', 'guns/**/Ruger Mark III/*.wav', 'guns/**/Bersa/*.wav', 'guns/**/Smith & Wesson 642/*.wav'], 'highpass=f=60', -12, 0.7, 4),
    'gun_repeater':(['guns/**/AR-15/*.wav', 'guns/**/AK-47/*.wav', 'guns/**/SKS/*.wav', 'guns/**/PPSh/*.wav'], 'highpass=f=60', -12, 0.45, 4),
    'gun_scatter': (['guns/**/Mossberg/*.wav', 'guns/**/Nova/*.wav', 'guns/**/Model 12/*.wav'], 'highpass=f=50', -11, 0.9, 4),
    'pump':        (['shotgunsounds/**/Rack.mp3'], '', -17, 0.7, 1),
    'magout':      (['RPGsounds_Kenney/**/metalLatch.ogg'], 'highpass=f=200', -20, 0.4, 1),
    'magin':       (['RPGsounds_Kenney/**/metalClick.ogg', 'RPGsounds_Kenney/**/beltHandle*.ogg'], 'highpass=f=200', -20, 0.4, 3),
    'dryfire':     (['RPGsounds_Kenney/**/metalClick.ogg'], 'highpass=f=300', -22, 0.2, 1),
}

def load(f):
    raw = subprocess.run(['ffmpeg', '-v', 'quiet', '-i', f, '-ac', '1', '-ar', str(SR), '-f', 'f32le', '-'], capture_output=True).stdout
    return np.frombuffer(raw, np.float32).astype(np.float64)

# sounds with a loud attack and a long quiet tail (gunshots, explosions, doors): keep the
# whole maxlen instead of stopping at the first near-silence
FULL = {'gun_sidearm', 'gun_repeater', 'gun_scatter', 'boom', 'break_glass', 'door_open', 'door_close', 'pump', 'zombie', 'sheep', 'splash', 'break_stone', 'break_wood'}

def first_event(x, maxlen, full=False):
    pk = np.abs(x).max() + 1e-9
    env = np.convolve(np.abs(x), np.ones(int(SR * 0.008)) / (SR * 0.008), 'same')
    on = np.where(env > pk * 0.05)[0]
    if not len(on): return None
    a = max(0, on[0] - int(SR * 0.004))
    quiet, b, need = 0, len(x), int(SR * 0.07)
    for i in (range(0) if full else range(on[0], len(x))):
        quiet = quiet + 1 if env[i] < pk * 0.02 else 0
        if quiet >= need: b = i - need + int(SR * 0.03); break
    b = min(b, a + int(SR * maxlen))
    y = x[a:b].copy()
    fade = min(len(y) // 3, int(SR * 0.04))
    if fade > 0: y[-fade:] *= np.linspace(1, 0, fade) ** 2
    return y

def encode(y):
    raw = subprocess.run(['ffmpeg', '-v', 'quiet', '-f', 'f32le', '-ar', str(SR), '-ac', '1', '-i', '-', '-c:a', 'libmp3lame', '-q:a', '5', '-f', 'mp3', '-'],
                         input=y.astype(np.float32).tobytes(), capture_output=True).stdout
    return base64.b64encode(raw).decode()

bank, total = {}, 0
for name, (globs, filt, rms_db, maxlen, n) in MAP.items():
    files = sorted({f for g in globs for f in glob.glob(os.path.join(P, g), recursive=True)})
    out = []
    for f in files:
        if len(out) >= n: break
        if filt:
            raw = subprocess.run(['ffmpeg', '-v', 'quiet', '-i', f, '-af', filt, '-ac', '1', '-ar', str(SR), '-f', 'f32le', '-'], capture_output=True).stdout
            x = np.frombuffer(raw, np.float32).astype(np.float64)
        else: x = load(f)
        if not len(x): continue
        y = first_event(x, maxlen, name in FULL)
        if y is None or len(y) < SR * 0.03: continue
        if name.startswith('gun_'):   # one clean shot: little energy 80-350 ms after the crack
            att = np.sqrt((y[:int(SR * 0.02)] ** 2).mean()) + 1e-9
            body = np.sqrt((y[int(SR * 0.08):int(SR * 0.35)] ** 2).mean()) if len(y) > SR * 0.1 else 0
            if body / att > 0.12: continue
        rms = np.sqrt((y ** 2).mean()) + 1e-9
        y *= 10 ** (rms_db / 20) / rms
        pk = np.abs(y).max()
        if pk > 0.7: y *= 0.7 / pk   # headroom: MP3 encoding overshoots peaks
        b64 = encode(y)
        check = subprocess.run(['ffmpeg', '-v', 'quiet', '-i', '-', '-f', 'f32le', '-'], input=base64.b64decode(b64), capture_output=True).stdout
        if len(check) < SR * 0.03 * 4: continue   # encoder produced nothing usable
        out.append(b64)
    if not out: print('!! nothing for', name); continue
    bank[name] = out
    size = sum(len(s) for s in out); total += size
    print(f'{name:13s} {len(out)} variants {size / 1024:6.1f} KB')

with open(OUT, 'w') as fh:
    fh.write('// Voxelcraft data: recorded sound effects (CC0, see SOUND_CREDITS.md). Generated by tools/build_sounds.py.\n')
    fh.write('// Mono MP3, base64. Plain data only — sounds missing here are synthesized live (11_audio.js).\n')
    fh.write("VC.data('sounds', " + json.dumps(bank, separators=(',', ':')) + ');\n')
print(f'total {total / 1024:.0f} KB base64 -> {OUT}')
