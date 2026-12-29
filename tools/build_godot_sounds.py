#!/usr/bin/env python3
"""Builds Highloam's real-recording sound effects and ambience for the Godot game from CC0 / CC-BY packs on
OpenGameArt and field recordings on archive.org, replacing the synthesized ones (tools/synth_sounds.py) one by one.

    python3 tools/build_godot_sounds.py <cache_dir>        # builds everything from the recordings in cache_dir
    python3 tools/build_godot_sounds.py <cache_dir> sheep spider    # only these; the others and their credits stay

For each recipe below: find the pack (cache_dir/<slug>/), unpack it, cut takes from the named files
(split at silences where asked), trim, fade, match the loudness of the sound it replaces (so the mix and the
volumes in godot/assets/data/audio.json stay right), limit peaks, and write godot/assets/sounds/<name>_<n>.mp3
(one-shots) or amb_<name>.ogg (seamless loops, crossfaded). Then docs/SOUND_CREDITS.md is rewritten.
Needs Python 3 with NumPy and SciPy, ffmpeg, curl, unzip and 7z (p7zip).

Only recordings on archive.org are fetched by this tool. opengameart.org asks automated tools to stay away (robots.txt),
so a person downloads those in a browser, into cache_dir/<slug>/; the tool says which page when one is missing.
"""
import glob, html, json, os, re, subprocess, sys, urllib.parse
import numpy as np
from scipy.signal import butter, lfilter, sosfilt

SR = 44100
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "godot", "assets", "sounds")
OGA = "https://opengameart.org"
IA = "https://archive.org"          # slugs that start with "aporee_": field recordings from the radio aporee sound map

# slug -> (title, author, license) as listed on the recording's page (checked when the sounds were chosen)
PACKS = {
    "pig-sfx-pack": ("Pig SFX Pack", "Vinrax", "CC-BY 3.0"),
    "crow": ("Crow", "fvcalderan", "CC0"),
    "crow-caw": ("Crow caw", "zeroisnotnull", "CC0"),
    "insect-or-alien-scream-short": ("Insect or alien scream (short)", "qubodup", "CC0"),
    "sheep-baa": ("Sheep Baa", "AntumDeluge", "CC0"),
    "sheep-sound-bleats-yo-frankie": ("Sheep Sound Bleats (Yo Frankie!)", "Lamoot", "CC-BY 3.0"),
    "insect-sounds": ("Insect Sounds", "fvcalderan", "CC0"),
    "spider-chattering": ("Spider Chattering", "spookymodem", "CC-BY 3.0"),
    "bones-rattle": ("Bones rattle", "congusbongus", "CC0"),
    "bones-2": ("Bones 2", "AntumDeluge", "CC0"),
    "tiny-vicious-creature": ("Tiny vicious creature", "Darsycho", "CC0"),
    "80-cc0-rpg-sfx": ("80 CC0 RPG SFX", "rubberduck", "CC0"),
    "80-cc0-creture-sfx-2": ("80 CC0 creture SFX #2", "rubberduck", "CC0"),
    "monster-or-beast-sounds": ("Monster or beast sounds", "pauliuw", "CC0"),
    "big-scary-troll-sounds": ("Big scary troll sounds", "Darsycho", "CC0"),
    "zombie-skeleton-monster-voice-effects": ("Zombie / Skeleton / Monster Voice Effects", "ArcadeParty", "CC0"),
    "7-eating-crunches": ("7 Eating Crunches", "StarNinjas", "CC0"),
    "medieval-sound-effects-weapon-textures": ("Medieval sound effects - Weapon Textures", "MedicineStorm", "CC0"),
    "thunder-lightning-ambience-field-recording": ("Thunder & lightning ambience (field recording)", "Gregor Quendel", "CC-BY 4.0"),
    "ambient-bird-sounds": ("Ambient Bird Sounds", "isaiah658", "CC0"),
    "bird-chirping-sounds": ("Bird chirping sounds", "syncopika", "CC0"),
    "crickets-ambient-noise-loopable": ("Crickets Ambient Noise - loopable", "Wolfgang_", "CC0"),
    "wind1": ("wind1", "Luke.RUSTLTD", "CC0"),
    "rain-loopable": ("Rain (loopable)", "Ylmir", "CC0"),
    "amb-rain-loop-2": ("AMB Rain Loop 2", "Kresiek The Furry", "CC0"),
    "rain-on-window-loop": ("Rain on Window Loop", "alxl", "CC0"),
    "dripping-water-loop": ("Dripping water loop", "qubodup", "CC0"),
    "swamp-environment-audio": ("Swamp Environment Audio", "LokiF", "CC0"),
    "fire-crackling": ("Fire Crackling", "AntumDeluge", "CC0"),
    "stream-sounds": ("Stream Sounds", "kurt", "CC-BY 3.0"),
    "steam-release-sounds": ("Steam release sounds", "bart", "CC0"),
    "fireball-1": ("Fireball", "diligentcircle (from Julien Matthey)", "CC0"),
    "3-pop-sounds": ("3 Pop Sounds", "wubitog", "CC0"),
    "bell-dingschimes": ("Bell dings/chimes", "PWL", "CC0"),
    "5-hit-sounds-dying": ("5 Hit Sounds + Dying", "TinyWorlds", "CC0"),
    "huh": ("huh?", "TinyWorlds", "CC0"),
    "greeting-sounds-by-emopreben": ("Greeting sounds", "EmoPreben", "CC0"),
    "40-cc0-water-splash-slime-sfx": ("40 CC0 water / splash / slime SFX", "rubberduck", "CC0"),
    "aporee_32209_37006": ("48400 Les Bondons, France - Hungry cows", "Vincent Duseigne", "CC-BY 3.0"),
    "aporee_46484_52792": ("Autumn rain falls onto knotweed leaves", "Peter Cusack", "Public domain"),
    "aporee_52843_60375": ("Burning Laurel Leaves, Bredenbury", "david.j.pitt", "Public domain"),
    "aporee_60408_69386": ("Colonel's House (fireplace), close-up", "Piotrek Zyla", "Public domain"),
    "aporee_68550_79418": ("Rain under the roof (a house in the woods)", "collettivocromocinque", "Public domain"),
    "aporee_56335_64422": ("Rain at night inside a van at White Horse Hill Campsite", "Jimmy Solórzano", "CC-BY 3.0"),
    "aporee_24947_28941": ("The rain knocks on the roof of the tent", "Nikolaj Terent'ev", "CC-BY 3.0"),
}

# what the game uses from tools/build_recorded_steps.py, all from archive.org: used for, title, author, licence, item
# (its other sounds are listed there, and move here once the player has picked them)
RECORDED = [
    ("Footsteps on stone", "The sound of footsteps crushing fallen leaves", "isyizhou", "Public domain", "aporee_63152_72660"),
    ("Footsteps on metal", "Climbing the fire tower (sound recording by Tyler Boggs)", "Kay Westhues", "Public domain", "aporee_43754_49808"),
    ("Arrow hits", "Footsteps on a wooden bridge", "Felix BLUME", "Public domain", "aporee_37135_42540"),
    ("Repeater, scattergun, explosions", "The Free Firearm Sound Effects Library", "Still North Media", "CC0", "the-free-firearm-sound-effects-library-by-still-north-media"),
    ("Thunder overhead", "Thunder and rain", "johnmagner", "Public domain", "aporee_65306_75425"),
    ("Cries far off in a cave", "Cats wailing", "bradley.davies90", "Public domain", "aporee_47995_54581"),
    ("A growl far off in a cave", "Buffalos in the tall-grass prairie in Oklahoma", "Felix BLUME", "Public domain", "aporee_19492_22637"),
    ("A scream from deep down", "Fox screaming during the night", "Felix BLUME", "Public domain", "aporee_70147_81709"),
    ("A door where there is none", "Huts door", "alas23/sala", "Public domain", "aporee_46305_52604"),
]

# Each recipe: out name, kind ("takes" one-shots or "loop"), the loudness (active RMS, dBFS) of the sound it
# replaces, and sources: (pack, file glob inside the pack, how): how = "whole" | "split" (cut at silences) |
# (start_s, dur_s). Options: n (takes wanted), dur (min, max seconds per take), hp (high-pass Hz), lp (low-pass Hz),
# rate (playback-rate variants, for more takes from few recordings), loop_len (seconds, loops), press (rounds off the
# highest peaks), win and pre (seconds kept of a "peaks" event, and how much of that comes before its loudest moment),
# make (loops: a function that mixes the loop from its sources, for what a cut alone can't do).
RECIPES = [
    # ── creatures ──
    {"out": "pig", "ref": -13.3, "src": [("pig-sfx-pack", "pig_idle*.mp3", "split")], "dur": (0.15, 1.0), "n": 5, "hp": 90},
    {"out": "pig_hurt", "ref": -13.3, "src": [("pig-sfx-pack", "pig_hit*.mp3", "whole")], "n": 2, "hp": 90, "rate": [1.0, 1.08]},
    # real cows calling for their breakfast (the first ones were somebody mooing, and the player heard it); a blow gets a short cry
    {"out": "cow", "ref": -13.1, "src": [("aporee_32209_37006", "*.mp3", (a, d)) for a, d in ((240.24, 1.6), (248.62, 2.12), (159.3, 2.2), (279.15, 2.25), (155.0, 2.4), (6.85, 1.65))], "n": 6, "hp": 60},
    {"out": "cow_hurt", "ref": -13.1, "src": [("aporee_32209_37006", "*.mp3", (a, d)) for a, d in ((16.25, 1.4), (229.78, 1.05))], "n": 2, "hp": 60},
    # a flock, not one sheep: four animals, and a cry of its own when hurt
    {"out": "sheep", "ref": -20.5, "src": [("sheep-baa", "*.flac", "whole")] + [("sheep-sound-bleats-yo-frankie", f, "whole")
                                              for f in ("sheep1.flac", "sheep2.flac", "sheepBleet.flac")], "n": 4, "hp": 150},
    {"out": "sheep_hurt", "ref": -20.5, "src": [("sheep-sound-bleats-yo-frankie", "sheepHit.flac", "whole")], "n": 2, "rate": [1.0, 1.1], "hp": 150},
    # the spider: dry chattering when it's about, a hiss as it bites or leaps
    {"out": "spider", "ref": -16.9, "src": [("spider-chattering", "*.wav", (a, d)) for a, d in ((0.45, 0.7), (1.3, 0.55), (2.0, 0.8), (2.95, 0.6), (3.6, 0.7))], "n": 5, "hp": 400, "press": 14},
    {"out": "spider_attack", "ref": -16.9, "src": [("insect-sounds", f, "whole") for f in ("insect1.ogg", "insect5.ogg")], "n": 2, "hp": 300},
    {"out": "spider_leap", "ref": -16.9, "src": [("insect-sounds", f, "whole") for f in ("insect0.ogg", "insect2.ogg")], "n": 2, "hp": 300},
    {"out": "spider_hurt", "ref": -16.9, "src": [("insect-or-alien-scream-short", "*.flac", "whole")], "n": 2, "rate": [1.15, 1.3], "hp": 400},
    {"out": "spider_death", "ref": -16.9, "src": [("insect-or-alien-scream-short", "*.flac", "whole")], "n": 1, "rate": [0.8], "hp": 200},
    {"out": "skeleton", "ref": -17.5, "src": [("bones-rattle", "*.ogg", "rattle"), ("bones-2", "bones-2.wav", "whole")], "n": 5, "hp": 200},
    {"out": "skeleton_hurt", "ref": -17.5, "src": [("bones-rattle", "*.ogg", "whole")], "n": 4, "hp": 200},
    {"out": "skeleton_death", "ref": -17.5, "src": [("bones-2", "bones-2.wav", "whole")], "n": 2, "rate": [1.0, 0.85], "hp": 150},
    {"out": "zombie_hurt", "ref": -21.5, "src": [("zombie-skeleton-monster-voice-effects", "*/zombieYell*.wav", "whole")], "dur": (0.15, 1.4), "n": 5, "hp": 80},
    {"out": "zombie_death", "ref": -21.5, "src": [("zombie-skeleton-monster-voice-effects", "*/zombieDeath*.wav", "whole")], "dur": (0.2, 2.2), "n": 4, "hp": 80},
    {"out": "imp", "ref": -10.4, "src": [("tiny-vicious-creature", "*.ogg", "split")], "dur": (0.18, 1.0), "n": 6, "hp": 150},
    {"out": "imp_hurt", "ref": -12.0, "src": [("80-cc0-rpg-sfx", "creature_hurt_0*.ogg", "whole")], "n": 3, "rate": [1.25], "hp": 150},
    {"out": "imp_death", "ref": -12.0, "src": [("80-cc0-rpg-sfx", "creature_die_0*.ogg", "whole")], "n": 2, "rate": [1.2], "hp": 150},
    # the Void Wyrm's bolts (the first stalker's voice)
    {"out": "void_bolt", "ref": -15.0, "src": [("80-cc0-creture-sfx-2", "weird_0*.ogg", "whole")], "dur": (0.2, 2.0), "n": 6, "hp": 60},
    # the stalker, a storm heron: a crow's caw played slow is a heron's croak; its beak clatters when it sees you
    {"out": "stalker", "ref": -15.0, "src": [("crow", "*.ogg", "whole"), ("crow-caw", "*.wav", "whole")], "rate": [0.56, 0.66], "n": 4, "hp": 90},
    {"out": "stalker_attack", "ref": -15.0, "src": [("crow", "*.ogg", "whole"), ("crow-caw", "*.wav", "whole")], "rate": [0.86], "n": 2, "hp": 120},
    {"out": "stalker_hurt", "ref": -15.0, "src": [("crow", "*.ogg", "whole")], "rate": [1.0, 1.12], "n": 2, "hp": 150},
    {"out": "stalker_death", "ref": -15.0, "src": [("crow", "*.ogg", "whole")], "rate": [0.42], "n": 1, "hp": 60},
    {"out": "stalker_clatter", "ref": -17.0, "src": [("bones-rattle", "*", "clatter")], "n": 3, "hp": 500, "press": 3},
    {"out": "roar", "ref": -16.0, "src": [("big-scary-troll-sounds", "troll-roars*.ogg", "split"),
                                          ("monster-or-beast-sounds", "*/Beast Growl*.wav", "whole"),
                                          ("monster-or-beast-sounds", "*/Demon Growl.wav", "whole")], "dur": (0.5, 3.0), "n": 7, "hp": 40},
    {"out": "villager", "ref": -12.1, "src": [("huh", "huh.wav", "whole"),
                                              ("greeting-sounds-by-emopreben", "*/Greeting0[5-7].wav", "whole"),
                                              ("greeting-sounds-by-emopreben", "*/Greeting08.wav", "split")], "dur": (0.25, 1.3), "n": 8, "hp": 90},
    # ── the player and items ──
    {"out": "eat", "ref": -17.4, "src": [("7-eating-crunches", "*.ogg", "split")], "dur": (0.12, 0.9), "n": 7, "hp": 120},
    {"out": "death", "ref": -12.6, "src": [("zombie-skeleton-monster-voice-effects", "*/humanDeath*.wav", "whole"),
                                           ("5-hit-sounds-dying", "*/ogg/die1.ogg", "whole")], "dur": (0.2, 2.0), "n": 3, "hp": 80},
    {"out": "bow", "ref": -13.4, "src": [("medieval-sound-effects-weapon-textures", "*English Longbow Shoot.wav", (0.0, 0.8)),
                                         ("medieval-sound-effects-weapon-textures", "*Scythian Recurve Shoot.wav", (0.15, 0.8))], "dur": (0.1, 1.2), "n": 4, "rate": [1.0, 1.06], "hp": 100},
    {"out": "bow_draw", "ref": -16.0, "src": [("medieval-sound-effects-weapon-textures", "*English Longbow Draw.wav", (0.0, 9.0)),
                                              ("medieval-sound-effects-weapon-textures", "*Scythian Recurve Draw.wav", (0.0, 9.0))], "dur": (0.2, 2.0), "chop": 0.9, "n": 3, "hp": 100},
    {"out": "pop", "ref": -11.0, "src": [("3-pop-sounds", "*/pop[123].ogg", "whole")], "n": 6, "rate": [1.0, 1.15], "hp": 150},
    {"out": "chime", "ref": -12.9, "src": [("bell-dingschimes", "*.wav", "whole")], "dur": (0.2, 2.5), "n": 4},
    {"out": "fizz", "ref": -16.5, "src": [("steam-release-sounds", "*/steam*.wav", "whole")], "dur": (0.15, 1.4), "n": 5, "hp": 300},
    {"out": "fireball", "ref": -14.5, "src": [("fireball-1", "*.wav", "whole"),
                                              ("80-cc0-rpg-sfx", "spell_fire_0*.ogg", "whole")], "dur": (0.15, 1.6), "n": 6, "hp": 60},
    {"out": "shell", "ref": -14.5, "src": [("80-cc0-rpg-sfx", "item_coins_0*.ogg", "split")], "dur": (0.04, 0.6), "n": 4, "rate": [1.3], "hp": 800},
    {"out": "ollie", "ref": -16.7, "src": [("80-cc0-rpg-sfx", "wood_0*.ogg", "split")], "dur": (0.05, 0.5), "n": 4, "rate": [1.1], "hp": 120},
    # ── nature ──
    {"out": "thunder", "ref": -20.0, "src": [("thunder-lightning-ambience-field-recording", "*.mp3", "peaks")], "n": 5, "hp": 25},
    # the same storm from miles off: only the low roll of it gets this far. (The recording is all distant thunder, so the
    # near and the far sound much alike in tone: these are longer, and swell before they roll)
    {"out": "thunder_far", "ref": -20.0, "src": [("thunder-lightning-ambience-field-recording", "*.mp3", "peaks")], "n": 4, "hp": 25, "lp": 260, "rate": [0.8], "win": 9.0, "pre": 1.4},
    {"out": "bird", "ref": -12.0, "src": [("ambient-bird-sounds", "*.ogg", "split"), ("bird-chirping-sounds", "*.wav", "split")], "dur": (0.3, 2.6), "n": 8, "hp": 900},
    {"out": "cricket", "ref": -13.6, "src": [("crickets-ambient-noise-loopable", "*.mp3", (0.0, 11.4))], "chop": 1.6, "n": 5, "hp": 1500},
    {"out": "drip", "ref": -11.6, "src": [("dripping-water-loop", "*.flac", "split")], "dur": (0.04, 0.6), "n": 6, "hp": 200},
    # ── ambience loops (amb_<name>.ogg) ──
    # the rain falls in layers, and world/soundscape.gd says how much of each: the open air (two stretches of one very
    # steady recording; 71 and 43 seconds only line up again after 50 minutes, so a long storm never repeats), what it
    # hits outside (leaves, bare stone, water) and the roof over you. The player chose the leaves and the roofs by ear:
    # nothing recorded near metal (a gutter, a tin barn: it rings at fixed notes), and no steep cut (it sounds like water)
    # Their levels are set by ear-weighted loudness, all near -18.5 LUFS, so the mix alone decides how loud each is
    {"out": "rain", "kind": "loop", "ref": -20.1, "src": [("amb-rain-loop-2", "*.flac", (452.0, 73.0))], "loop_len": 71.0, "hp": 60, "press": 1.2},
    {"out": "rain_b", "kind": "loop", "ref": -20.1, "src": [("amb-rain-loop-2", "*.flac", (526.0, 45.0))], "loop_len": 43.0, "hp": 60, "press": 1.2},
    {"out": "rain_leaves", "kind": "loop", "ref": -19.7, "src": [("aporee_46484_52792", "*.mp3", (190.0, 41.0))], "loop_len": 37.0, "make": lambda x: under_leaves(x)},
    {"out": "rain_stone", "kind": "loop", "ref": -21.5, "src": [("amb-rain-loop-2", "*.flac", (480.0, 33.0))], "loop_len": 31.0, "hp": 2200, "press": 1.5},
    {"out": "rain_water", "kind": "loop", "ref": -21.3, "src": [("rain-loopable", "*/2.ogg", (0.0, 26.0)), ("rain-on-window-loop", "*.wav", (0.0, 10.0))],
        "loop_len": 29.0, "layer": True, "seamless": True, "hp": 1800},
    {"out": "rain_roof_wood", "kind": "loop", "ref": -18.6, "src": [("aporee_56335_64422", "*.mp3", (8.0, 57.0)), ("aporee_68550_79418", "*.mp3", (3.0, 57.0)),
        ("aporee_24947_28941", "*.mp3", (60.0, 36.0))], "loop_len": 53.0, "make": lambda van, house, tent: wooden_roof(van, house, tent)},
    {"out": "rain_roof_stone", "kind": "loop", "ref": -19.2, "src": [("aporee_56335_64422", "*.mp3", (70.0, 51.0)), ("aporee_68550_79418", "*.mp3", (3.0, 51.0))],
        "loop_len": 47.0, "make": lambda van, house: stone_roof(van, house)},
    # a tree alight: a bonfire of green leaves and branches, and logs in a grate close by (the player's pick of three)
    {"out": "fire", "kind": "loop", "ref": -21.0, "src": [("aporee_52843_60375", "*.mp3", (8.0, 15.0)), ("aporee_60408_69386", "*.mp3", (8.0, 15.0))],
        "loop_len": 12.0, "make": lambda leaves, logs: tree_fire(leaves, logs)},
    {"out": "wind", "kind": "loop", "ref": -15.8, "src": [("wind1", "wind1.wav", (5.0, 34.0))], "loop_len": 30.0, "hp": 30},
    {"out": "lava", "kind": "loop", "ref": -15.3, "src": [("swamp-environment-audio", "*/bubbling_2.ogg", (2.0, 10.6)),
                                                          ("swamp-environment-audio", "*/bubbling_1.ogg", (0.3, 6.1)),
                                                          ("fire-crackling", "fire-1.wav", (0.0, 2.8))], "loop_len": 16.0, "layer": True, "hp": 40},
    {"out": "stream", "kind": "loop", "ref": -15.3, "src": [("stream-sounds", "*/stream1.ogg", (0.0, 31.8))], "loop_len": 28.0},
]
# the synthesized takes each recipe replaces (deleted once its new takes are written)
REPLACES = {"pig": "syn_pig", "cow": "syn_cow", "spider": "syn_spider", "skeleton": "syn_skeleton", "imp": "syn_imp",
            "villager": "syn_villager", "eat": "syn_eat", "death": "syn_death", "bow": "syn_bow", "pop": "syn_pop",
            "chime": "syn_chime", "fizz": "syn_fizz", "fireball": "syn_fireball", "shell": "syn_shell", "ollie": "syn_ollie",
            "thunder": "syn_thunder", "bird": "syn_bird", "cricket": "syn_cricket", "drip": "syn_drip"}


def sh(*a):
    return subprocess.run(list(a), capture_output=True)


def page_of(slug):
    return f"{IA}/details/{slug}" if slug.startswith("aporee_") else f"{OGA}/content/{slug}"


def fetch(cache, slug):
    d = os.path.join(cache, slug)
    if os.path.isdir(d) and os.listdir(d):
        return d
    if not slug.startswith("aporee_"):
        sys.exit(f"Missing recording: please download it in a browser from {page_of(slug)} into {d}/")
    os.makedirs(d)
    files = [f["name"] for f in json.loads(sh("curl", "-sL", "--max-time", "60", f"{IA}/metadata/{slug}").stdout)["files"]]
    f = [n for n in files if n.lower().endswith(".mp3")][0]
    sh("curl", "-sL", "--max-time", "600", "-o", os.path.join(d, f), f"{IA}/download/{slug}/{urllib.parse.quote(f)}")
    return d


def unpack(d):
    x = os.path.join(d, "x")
    if not os.path.isdir(x):
        for a in glob.glob(os.path.join(d, "*")):
            if a.lower().endswith((".zip", ".7z", ".rar")):
                sh("7z", "x", "-y", "-o" + x, a)


def load(path, rate=1.0):
    # rate < 1 plays slower and lower (a different voice from the same recording)
    af = f"asetrate={int(SR * rate)},aresample={SR}" if rate != 1.0 else "anull"
    raw = sh("ffmpeg", "-v", "quiet", "-i", path, "-af", af, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-").stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def highpass(x, hz):
    if not hz:
        return x
    # 2nd-order Butterworth high-pass: takes rumble and handling noise out
    b, a = butter(2, hz / (SR / 2), "highpass")
    return lfilter(b, a, x)


def lowpass(x, hz):
    if not hz:
        return x
    b, a = butter(2, hz / (SR / 2), "lowpass")
    return lfilter(b, a, x)


def envelope(x, hop=256):
    n = len(x) // hop
    return np.sqrt(np.mean(x[: n * hop].reshape(n, hop) ** 2, axis=1) + 1e-12), hop


def split(x, thr_db=-34, min_gap=0.1):
    e, hop = envelope(x)
    if len(e) == 0:
        return []
    on = 20 * np.log10(e / e.max()) > thr_db
    segs, start, gap = [], None, 0
    for i, v in enumerate(on):
        if v:
            start = i if start is None else start
            gap = 0
        elif start is not None:
            gap += 1
            if gap * hop / SR > min_gap:
                segs.append((start * hop, (i - gap + 1) * hop))
                start, gap = None, 0
    if start is not None:
        segs.append((start * hop, len(e) * hop))
    return [x[max(0, a - int(0.01 * SR)): min(len(x), b + int(0.04 * SR))] for a, b in segs]


def trim(x, thr_db=-42):
    e, hop = envelope(x)
    if len(e) == 0:
        return x
    on = np.where(20 * np.log10(e / e.max()) > thr_db)[0]
    if len(on) == 0:
        return x
    a = max(0, on[0] * hop - int(0.008 * SR))
    b = min(len(x), (on[-1] + 1) * hop + int(0.03 * SR))
    return x[a:b]


def fade(x, fin=0.004, fout=None):
    x = x.copy()
    n_in = min(len(x) // 4, int(fin * SR))
    n_out = min(len(x) // 3, int((fout if fout is not None else min(0.12, len(x) / SR * 0.2)) * SR))
    if n_in:
        x[:n_in] *= np.linspace(0, 1, n_in)
    if n_out:
        x[-n_out:] *= np.linspace(1, 0, n_out) ** 1.5
    return x


def press(x, k):
    # sharp clicks leave a recording quiet however high its peaks: round them off, so the rest comes up
    return np.tanh(x / np.abs(x).max() * k) if k else x


def level(x, ref_db, peak_db=-1.5):
    e, _ = envelope(x)
    act = e[e > e.max() * 0.1]
    rms = np.sqrt(np.mean(act ** 2)) if len(act) else 1e-9
    g = 10 ** (ref_db / 20) / rms
    pk = np.abs(x).max() * g
    lim = 10 ** (peak_db / 20)
    if pk > lim:
        g *= lim / pk
    return x * g


def peaks(x, n, win=5.0, pre=0.35):
    # the n loudest events at least `win` apart (thunder claps in a long field recording)
    e, hop = envelope(x, 2048)
    order = np.argsort(e)[::-1]
    picks = []
    for i in order:
        t = i * hop
        if all(abs(t - p) > win * SR for p in picks):
            picks.append(t)
        if len(picks) == n:
            break
    return [x[max(0, int(t - pre * SR)): int(t + (win - pre) * SR)] for t in sorted(picks)]


def rattle(clicks, rng):
    # a skeleton's rattle: 3–5 bone clicks in quick, uneven succession
    k = rng.integers(3, 6)
    out = np.zeros(int(0.6 * SR))
    t = 0
    for _ in range(k):
        c = clicks[rng.integers(len(clicks))] * rng.uniform(0.6, 1.0)
        if t + len(c) > len(out):
            break
        out[t:t + len(c)] += c
        t += int(rng.uniform(0.045, 0.11) * SR)
    return out[: t + int(0.15 * SR)]


def clatter(clicks, rng):
    # a big bird's beak: one dry knock, over and over, speeding up and dying away (a stork's greeting, a heron's threat)
    c = clicks[rng.integers(len(clicks))]
    c = c[: int(0.05 * SR)] * np.linspace(1, 0, min(len(c), int(0.05 * SR))) ** 2
    k = int(rng.integers(11, 15))
    out = np.zeros(int(1.6 * SR))
    t = 0
    for i in range(k):
        g = rng.uniform(0.8, 1.0) * min(1.0, 0.5 + i * 0.15) * (1.0 if i < k - 5 else (k - i) / 6)
        out[t:t + len(c)] += c * g
        t += int((0.092 - 0.035 * min(1.0, i / 7)) * rng.uniform(0.94, 1.06) * SR)
    return out[: t + int(0.05 * SR)]


def encode(x, path):
    pcm = np.clip(x, -1, 1).astype(np.float32).tobytes()
    if path.endswith(".ogg"):
        args = ["-c:a", "libvorbis", "-q:a", "5"]
    else:
        args = ["-c:a", "libmp3lame", "-q:a", "3"]
    p = subprocess.run(["ffmpeg", "-v", "quiet", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", *args, path], input=pcm)
    assert p.returncode == 0, path


def files_of(cache, pack, pattern):
    d = fetch(cache, pack)
    unpack(d)
    hits = sorted(set(glob.glob(os.path.join(d, pattern)) + glob.glob(os.path.join(d, "x", pattern)) +
                      glob.glob(os.path.join(d, "x", "*", pattern)) + glob.glob(os.path.join(d, "**", pattern), recursive=True)))
    hits = [h for h in hits if "__MACOSX" not in h and not h.endswith("preview.wav")]
    assert hits, f"{pack}: nothing matches {pattern}"
    return hits


def candidates(cache, r, rng):
    lo, hi = r.get("dur", (0.05, 1e9 if r.get("kind") == "loop" else 4.0))
    out = []
    for rate in r.get("rate", [1.0]):
        for pack, pattern, how in r["src"]:
            for f in files_of(cache, pack, pattern):
                x = lowpass(highpass(load(f, rate), r.get("hp", 0)), r.get("lp", 0))
                if how == "whole":
                    parts = [trim(x)]
                elif how == "split":
                    parts = [trim(p) for p in split(x)]
                elif how == "peaks":
                    parts = peaks(x, r["n"], r.get("win", 5.0), r.get("pre", 0.35))
                elif how == "rattle":
                    clicks = [trim(load(c)) for c in files_of(cache, pack, pattern)]
                    parts = [rattle(clicks, rng) for _ in range(r["n"])]
                    out += [(pack, p) for p in parts]
                    break
                elif how == "clatter":
                    # single hits, cut at their attack and brightened: played a third faster they're beak, not bone
                    clicks = []
                    for c in files_of(cache, pack, pattern):
                        if c.lower().endswith((".ogg", ".wav", ".flac", ".mp3")):
                            y = highpass(load(c, 1.35), r.get("hp", 0))
                            top = int(np.argmax(np.abs(y)))
                            clicks.append(y[max(0, top - 60): top + int(0.06 * SR)])
                    out += [(pack, clatter(clicks, rng)) for _ in range(r["n"])]
                    break
                else:
                    a, dur = how
                    seg = x[int(a * SR): int((a + dur) * SR)]
                    if "chop" in r:
                        step = int(r["chop"] * SR)
                        parts = [seg[i:i + step] for i in range(0, len(seg) - step + 1, step)]
                    else:
                        parts = [seg]
                    parts = [trim(q) for q in parts]
                for p in parts:
                    if how in ("peaks", "rattle", "clatter") or lo <= len(p) / SR <= hi:
                        out.append((pack, p))
    return out


def pick(cands, n):
    # spread the picks over the candidates, louder ones first within each stretch
    if len(cands) <= n:
        return cands
    idx = np.linspace(0, len(cands), n + 1).astype(int)
    out = []
    for a, b in zip(idx[:-1], idx[1:]):
        group = cands[a:b]
        out.append(max(group, key=lambda c: np.sqrt(np.mean(c[1] ** 2))))
    return out


# ── rain on leaves and on the roof over you ──
def even(x):
    return x / np.sqrt(np.mean(x ** 2))


def cut_low(x, hz, order=2):
    return sosfilt(butter(order, hz, "highpass", fs=SR, output="sos"), x)


def soften(x, k=5.0):
    # rounds off only what stands k times over the level: single loud drops
    return np.tanh(even(x) / k) * k


def through(x, mid, slope):
    # what a roof lets in: from mid Hz up, `slope` dB less with every octave. It never cuts off: that sounds like water
    f = np.fft.rfftfreq(len(x), 1 / SR)
    gain = np.maximum(-slope * 0.5 * np.log2(1 + (f / mid) ** 2), -34)
    return np.fft.irfft(np.fft.rfft(x) * 10 ** (gain / 20), len(x))


def in_room(x, secs, wet, bright):
    # the room answers: a few early bounces, then a short tail
    n = int(secs * SR)
    tail = np.random.default_rng(5).standard_normal(n) * np.exp(-6.9 * np.arange(n) / n)
    tail = sosfilt(butter(1, bright, "lowpass", fs=SR, output="sos"), tail)
    tail /= np.sqrt(np.sum(tail ** 2))
    for ms, g in ((7, 0.5), (12, -0.4), (19, 0.33), (27, 0.25)):
        tail[int(ms * SR / 1000)] += g
    w = np.fft.irfft(np.fft.rfft(x, len(x) + n) * np.fft.rfft(tail, len(x) + n))[:len(x)]
    return x + wet * w * np.sqrt(np.mean(x ** 2) / np.mean(w ** 2))


def under_leaves(x):
    y = sosfilt(butter(2, 9000, "lowpass", fs=SR, output="sos"), cut_low(x, 260, 4))
    return soften(y)[SR:]                  # (the first second is the filters settling)


def tree_fire(leaves, logs):
    n = min(len(leaves), len(logs))
    even_db = lambda x: x / np.sqrt(np.mean(x ** 2)) * 10 ** (-21 / 20)
    x = 0.8 * even_db(highpass(leaves[:n], 90)) + 0.75 * even_db(highpass(logs[:n], 70))
    return np.tanh(even_db(x) / 0.9) * 0.9


def wooden_roof(van, house, tent):
    # a deep drum, and heavy taps: rain knocking on a tent, played slower
    tent = np.interp(np.arange(0, len(tent), 0.62), np.arange(len(tent)), tent)
    n = min(len(van), len(house), len(tent))
    drum = even(cut_low(van[:n], 90)) + 0.5 * even(cut_low(house[:n], 70))
    drum = soften(in_room(through(drum, 1000, 5), 0.2, 0.15, 3000))
    return soften(even(drum) + 0.95 * even(through(cut_low(tent[:n], 140), 1100, 4)))[SR:]


def stone_roof(van, house):
    # thick stone: a hush, no taps, and a harder room round you
    hush = even(cut_low(house, 70)) + 0.3 * even(cut_low(van, 90))
    return soften(in_room(through(hush, 650, 6.5), 0.7, 0.3, 2500))[SR:]


def make_loop(parts, length, layer, seamless=False):
    if seamless:                  # each layer becomes a loop of its own first, so a short one doesn't click as it comes round
        parts = [(k, make_loop([(k, p)], len(p) / SR / 1.2 - 0.01, False)) for k, p in parts]
    n = int(length * SR)
    xf = int(min(2.0, length / 6) * SR)
    if layer:
        out = np.zeros(n + xf)
        for _, p in parts:
            reps = np.tile(p, int(np.ceil((n + xf) / len(p))))[: n + xf]
            out += reps / max(1e-9, np.sqrt(np.mean(p ** 2)))
    else:
        out = np.concatenate([p for _, p in parts])[: n + xf]
        if len(out) < n + xf:
            out = np.tile(out, 2)[: n + xf]
    # seamless: the tail fades into the head (equal power)
    t = np.linspace(0, np.pi / 2, xf)
    head = out[:xf] * np.sin(t) + out[n:n + xf] * np.cos(t)
    return np.concatenate([head, out[xf:n]])


def main():
    cache = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, ".sound_cache")
    os.makedirs(cache, exist_ok=True)
    rng = np.random.default_rng(7)
    used = {}
    only = set(sys.argv[2:])
    if only:                      # what the other sounds are credited to stays as the page has it
        slugs = {v[0]: k for k, v in PACKS.items()}
        for row in open(os.path.join(ROOT, "docs", "SOUND_CREDITS.md")).read().splitlines():
            c = [x.strip() for x in row.strip("| ").split("|")]
            if len(c) == 5 and c[1] in slugs:
                keep = {n for n in c[0].split(", ") if n not in only}
                if keep:
                    used[slugs[c[1]]] = keep
    for r in RECIPES:
        if only and r["out"] not in only:
            continue
        cands = candidates(cache, r, rng)
        for pack, _ in cands:
            used.setdefault(pack, set()).add(r["out"])
        if r.get("kind") == "loop":
            if "make" in r:
                cands = [("mix", r["make"](*[p for _, p in cands]))]
            x = make_loop(cands, r["loop_len"], r.get("layer", False), r.get("seamless", False))
            x = level(press(x, r.get("press", 0)), r["ref"], -1.0)
            path = os.path.join(OUT, f"amb_{r['out']}.ogg")
            encode(x, path)
            print(f"{r['out']:14s} loop {len(x) / SR:5.1f}s")
            continue
        takes = pick(cands, r["n"])
        assert takes, r["out"]
        for old in glob.glob(os.path.join(OUT, f"{r['out']}_[0-9]*.mp3")):      # (not spider_hurt_0 for "spider")
            os.remove(old)
        for i, (_, x) in enumerate(takes):
            encode(level(press(fade(x), r.get("press", 0)), r["ref"]), os.path.join(OUT, f"{r['out']}_{i}.mp3"))
        print(f"{r['out']:14s} {len(takes)} takes  {', '.join(f'{len(x) / SR:.2f}s' for _, x in takes)}")
        old = REPLACES.get(r["out"])
        if old:
            for f in glob.glob(os.path.join(OUT, f"{old}_[0-9]*.mp3")) + glob.glob(os.path.join(OUT, f"{old}_[0-9]*.mp3.import")):
                os.remove(f)
    credits(used)


def credits(used):
    lines = ["# Sound credits", "",
             "Every sound effect and ambience loop in Highloam is a real recording released under **CC0**, into the public",
             "domain, or under **CC-BY** (free to use with credit). CC-BY recordings are credited below as their licences",
             "ask; CC0 ones are listed too, with thanks. The recordings were cut, trimmed, levelled and looped by",
             "`tools/build_godot_sounds.py` (and, for the packs in the second table, by the web version's",
             "`legacy-web/tools/build_sounds.py`). The music is our own: see the end of this page.", "",
             "| Used for | Pack | Author | Licence | Source |", "|---|---|---|---|---|"]
    for slug in sorted(used, key=lambda s: PACKS[s][0].lower()):
        title, author, lic = PACKS[slug]
        lines.append(f"| {', '.join(sorted(used[slug]))} | {title} | {author} | {lic} | {page_of(slug)} |")
    lines += ["", "Cut by `tools/build_recorded_steps.py`:", "", "| Used for | Recording | Author | Licence | Source |", "|---|---|---|---|---|"]
    lines += [f"| {use} | {title} | {author} | {lic} | {IA}/details/{item} |" for use, title, author, lic, item in RECORDED]
    legacy = os.path.join(ROOT, "legacy-web", "game", "data", "SOUND_CREDITS.md")
    lines += ["", "Recorded for the web version and still used (footsteps, digging, breaking, placing, doors, hits,",
              "explosions, splashes, slimes, shamblers, sheep, menu clicks, gunshots, reloads); all CC0:", ""]
    if os.path.exists(legacy):
        rows = [l for l in open(legacy).read().splitlines() if l.startswith("| ") and "Used for" not in l]
        lines += ["| Used for | Pack | Author | Source |", "|---|---|---|---|"] + rows
    lines += ["",
              "The long rifle's own sounds (`gun_longrifle`, `rifle_roll`, `bolt_open`, `bolt_close`) are put together from recordings",
              "listed on this page. CC0: gunshots, repeater and scattergun, explosions, shotgun pump, metal and gun clicks.",
              "CC-BY 4.0: `rifle_roll` is made from Gregor Quendel's far thunder (Thunder & lightning ambience), cut, darkened and",
              "evened out.",
              "`tools/build_rifle_sounds.py` makes them.",
              "",
              "The revolver's own sounds (`gun_revolver` and the six that begin with `rev_`) are put together from CC0 recordings listed",
              "on this page: gunshots, explosions, shotgun pump, shells, metal and gun clicks. `tools/build_revolver_sounds.py` makes them.",
              "", "## Music", "",
              "The eleven pieces in `godot/assets/music` (First Light, Campfire Road, Over the Horizon, Lantern Night, Dew on the",
              "Loam, Stillwater, Old Stone, The Long Field, Rain on the Roof, Home Before Dark, Far Lights) are original and were",
              "**made with AI**: written note by note by Claude for Highloam, and picked by the player. No melody or finished",
              "recording of anybody else was used. `tools/music` holds every note and how to make them again.",
              "They're played on recorded instruments from two sample sets, both **CC0** (no credit needed; thank you!), and on",
              "sounds made from sine waves by the same scripts:", "",
              "| Used for | Sample set | Author | Licence | Source |", "|---|---|---|---|---|",
              "| Strings, horn, woodwinds, harp, bells, percussion | VSCO 2 Community Edition | Versilian Studios | CC0 | https://github.com/sgossner/VSCO-2-CE |",
              "| Piano, nylon guitar | Meta Open Sound | Meta | CC0 | https://github.com/facebookincubator/Meta-open-sound |", "",
              "The six older piano pieces (`music_0` to `music_5`, heard in worlds only) come from `tools/synth_sounds.py`.",
              "", "For a store that asks about AI-made content (Steam does): the music above is."]
    path = os.path.join(ROOT, "docs", "SOUND_CREDITS.md")
    open(path, "w").write("\n".join(lines) + "\n")
    print("wrote", path)


if __name__ == "__main__":
    main()
