"""Highloam title picture with movement (for Ron to judge; NOT in the game or the repo until he says yes).
Splits title_final.py's sunrise road into layers: sky and sun, clouds that drift, the land, chimney smoke that rises,
birds that cross, the lantern's flicker. Writes a 60 s seamless loop, 1920x1080 at 24 fps, and a still of frame 0.
Run: python3 title_anim.py OUT_DIR             the clip and a still
     python3 title_anim.py OUT_DIR --layers    only the layers at 640x360 (scale them 3x with nearest filtering):
       sky.png (sky, stars, sun), land.png (all the land, clear above), glow.png (the lantern's glow, alpha-modulated
       for the flicker), wordmark.png (at 1920x1080 scale), clouds.json (each cloud's box, colours, laps per minute),
       anim.json (smoke and bird positions, periods). The game can draw these itself; the clip shows how they move."""
import math, os, subprocess, sys
from PIL import Image, ImageDraw
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = sys.argv[1]
LAYERS = "--layers" in sys.argv
SRC = open(os.path.join(HERE, "title_final.py")).read()
W, H, K, FPS, LOOP = 640, 360, 3, 24, 60.0

def run(src, name):
    g = {"__name__": name}
    sys.argv = ["x", "/tmp/tanim"]
    exec(compile(src, name, "exec"), g)
    return g

# 1) the sky and the sun alone: stop before the clouds are drawn
sky_src = SRC.split("# clouds: flat blocky strips lit from below")[0]
sky = run(sky_src, "sky")["im"].copy()

# 2) the land alone: everything from the ridges on, over a clear picture, without birds, smoke, glow or the name
land_src = SRC
land_src = land_src.replace(SRC[SRC.index("# sky: night blue"):SRC.index("# clouds: flat blocky")], "")
land_src = land_src.replace("cloud(60, 92, 120, 8,", "pass  # cloud(60, 92, 120, 8,").replace("cloud(250, 130, 70, 5,", "pass  # cloud(250, 130, 70, 5,")
land_src = land_src.replace("for k in range(6): dr.rectangle([466", "for k in range(0): dr.rectangle([466")
bird_block = SRC[SRC.index("# birds over the far hills"):SRC.index("# the traveller on the path")]
land_src = land_src.replace(bird_block, "")
land_src = land_src.replace("im.alpha_composite(glow)", "GLOW = glow")
land_src = land_src.split("big = im.resize")[0]
g = run(land_src, "land")
land, glow, h1 = g["im"].copy(), g["GLOW"], g["h1"]
smoke_x, smoke_y = 466, h1[466 // 4] - 10

sys.path.insert(0, HERE)
from make_titles import wordmark
mark = wordmark(22, (242, 234, 214), (156, 124, 98), (255, 252, 240), (60, 30, 50, 110))

CLOUDS = [  # x, y, w, h, lit, dark, laps per loop (whole numbers, so the loop is seamless)
    (60, 92, 120, 8, (255, 196, 160), (196, 140, 150), 1), (500, 112, 96, 6, (255, 200, 166), (186, 136, 152), 1),
    (250, 130, 70, 5, (255, 214, 176), (214, 160, 156), 2), (540, 150, 60, 4, (255, 220, 180), (220, 168, 160), 2)]

def cloud(d, x, y, w, h, lit, dark):
    for i in range(0, w, 6):
        hh = h - (2 if (i // 6) % 3 == 0 else 0)
        d.rectangle([x + i, y + (h - hh), x + i + 5, y + h], fill=dark)
        d.rectangle([x + i, y + h - 1, x + i + 5, y + h], fill=lit)

def frame(t):
    f = t / LOOP
    im = sky.copy(); d = ImageDraw.Draw(im)
    for (x, y, w, h, lit, dark, laps) in CLOUDS:
        span = W + w
        xx = int(x + f * laps * span) % span - w      # wraps: leaves on the right, comes back on the left
        cloud(d, xx, y, w, h, lit, dark)
    im.alpha_composite(land); d = ImageDraw.Draw(im)
    # smoke: puffs rise from the chimney, lean with the breeze and thin out, one every 0.8 s
    for k in range(8):
        a = ((t / 0.8) + k) % 8 / 8.0
        px_ = smoke_x + int(a * 10 + math.sin((t + k) * 1.3) * 1.2)
        py_ = smoke_y - int(a * 34)
        s = 1 + int(a * 3)
        alpha = int(230 * (1 - a))
        d.rectangle([px_, py_, px_ + s, py_ + s], fill=(246, 236, 230, alpha))
    # birds: three cross the sky once a loop, wings up and down
    for j, (bx, by) in enumerate(((360, 120), (372, 114), (384, 124))):
        x = int(bx + f * (W + 60)) % (W + 60) - 30
        y = by + int(math.sin(t * 0.9 + j) * 2)
        up = int(t * 5 + j) % 2
        c = (70, 52, 72, 255)
        d.point((x, y), fill=c); d.point((x - 1, y - 1 + up), fill=c); d.point((x + 1, y - 1 + up), fill=c)
    # the lantern's glow, flickering softly (periods that fit the loop)
    k = 0.82 + 0.12 * math.sin(t * 2 * math.pi / 1.5) + 0.06 * math.sin(t * 2 * math.pi / 0.6)
    gl = glow.copy(); gl.putalpha(gl.getchannel("A").point(lambda v: int(v * k)))
    im.alpha_composite(gl)
    big = im.resize((W * K, H * K), Image.NEAREST)
    big.alpha_composite(mark, ((W * K - mark.width) // 2, 86))
    return big.convert("RGB")

if LAYERS:
    import json
    sky.save(os.path.join(OUT, "sky.png")); land.save(os.path.join(OUT, "land.png")); glow.save(os.path.join(OUT, "glow.png"))
    mark.save(os.path.join(OUT, "wordmark.png"))
    json.dump({"loop_s": LOOP, "clouds": [dict(x=c[0], y=c[1], w=c[2], h=c[3], lit=c[4], dark=c[5], laps=c[6]) for c in CLOUDS],
               "smoke": {"x": smoke_x, "y": smoke_y, "puff_every_s": 0.8, "rise_px": 34, "drift_px": 10},
               "birds": {"start": [[360, 120], [372, 114], [384, 124]], "laps": 1, "flap_hz": 2.5},
               "lantern": {"periods_s": [1.5, 0.6], "amounts": [0.12, 0.06], "base": 0.82},
               "wordmark_at_1080p": [int((W * K - mark.width) // 2), 86]}, open(os.path.join(OUT, "anim.json"), "w"), indent=1)
    print("layers written"); sys.exit(0)
frame(0).save(os.path.join(OUT, "highloam-title-moving-still.png"))
n = int(LOOP * FPS)
p = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W*K}x{H*K}", "-r", str(FPS),
                      "-i", "-", "-c:v", "libx264", "-preset", "medium", "-crf", "20", "-pix_fmt", "yuv420p", "-movflags", "+faststart",
                      os.path.join(OUT, "highloam-title-moving.mp4")], stdin=subprocess.PIPE)
for i in range(n):
    p.stdin.write(frame(i / FPS).tobytes())
p.stdin.close(); p.wait()
print("ok", n, "frames")
