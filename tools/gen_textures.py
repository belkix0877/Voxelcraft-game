#!/usr/bin/env python3
"""Procedurally generate 16x16 pixel-art block textures for Voxelcraft.

Each texture is a 16x16 PNG saved into assets/textures/. The textures are
deterministic (seeded) so builds are reproducible. They are intentionally
simple, Minecraft-style pixel art.
"""
import os
import random
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "textures")
os.makedirs(OUT, exist_ok=True)

SIZE = 16


def clamp(v):
    return max(0, min(255, int(v)))


def shade(color, amount):
    return tuple(clamp(c + amount) for c in color[:3]) + ((color[3],) if len(color) > 3 else ())


def noisy(base, variance, rnd):
    return tuple(clamp(c + rnd.randint(-variance, variance)) for c in base)


def new_img():
    return Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 255))


def fill_noise(base, variance, seed):
    rnd = random.Random(seed)
    img = new_img()
    px = img.load()
    for y in range(SIZE):
        for x in range(SIZE):
            px[x, y] = noisy(base, variance, rnd) + (255,)
    return img


def save(img, name):
    img.save(os.path.join(OUT, name + ".png"))
    print("texture:", name)


def gen_grass_top():
    img = fill_noise((86, 162, 60), 22, "grass_top")
    save(img, "grass_top")


def gen_grass_side():
    # dirt base with grass overlay on top few rows
    img = fill_noise((134, 96, 67), 18, "grass_side")
    px = img.load()
    rnd = random.Random("grass_side_overlay")
    for x in range(SIZE):
        h = 3 + rnd.randint(0, 3)
        for y in range(h):
            px[x, y] = noisy((86, 162, 60), 20, rnd) + (255,)
    save(img, "grass_side")


def gen_dirt():
    save(fill_noise((134, 96, 67), 18, "dirt"), "dirt")


def gen_stone():
    save(fill_noise((128, 128, 128), 16, "stone"), "stone")


def gen_cobblestone():
    img = fill_noise((120, 120, 120), 10, "cobble")
    px = img.load()
    rnd = random.Random("cobble2")
    for _ in range(26):
        x = rnd.randint(0, SIZE - 3)
        y = rnd.randint(0, SIZE - 3)
        c = noisy((110, 110, 110), 24, rnd)
        for dx in range(rnd.randint(1, 3)):
            for dy in range(rnd.randint(1, 3)):
                if x + dx < SIZE and y + dy < SIZE:
                    px[x + dx, y + dy] = c + (255,)
    save(img, "cobblestone")


def gen_sand():
    save(fill_noise((219, 207, 142), 12, "sand"), "sand")


def gen_gravel():
    img = fill_noise((128, 122, 120), 22, "gravel")
    save(img, "gravel")


def gen_snow():
    save(fill_noise((240, 245, 250), 8, "snow"), "snow")


def gen_log_top():
    img = fill_noise((160, 130, 85), 10, "log_top")
    px = img.load()
    cx = cy = SIZE / 2 - 0.5
    for y in range(SIZE):
        for x in range(SIZE):
            d = ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5
            ring = int(d) % 2
            base = (150, 118, 75) if ring == 0 else (128, 98, 60)
            px[x, y] = base + (255,)
    save(img, "log_top")


def gen_log_side():
    img = new_img()
    px = img.load()
    rnd = random.Random("log_side")
    for x in range(SIZE):
        for y in range(SIZE):
            streak = (x % 4 < 2)
            base = (110, 80, 50) if streak else (95, 68, 42)
            px[x, y] = noisy(base, 10, rnd) + (255,)
    save(img, "log_side")


def gen_planks():
    img = new_img()
    px = img.load()
    rnd = random.Random("planks")
    for y in range(SIZE):
        plank = y // 4
        base = (181, 144, 89) if plank % 2 == 0 else (171, 134, 79)
        for x in range(SIZE):
            c = noisy(base, 9, rnd)
            if y % 4 == 0:
                c = shade(c + (255,), -30)[:3]
            px[x, y] = c + (255,)
    save(img, "planks")


def gen_leaves():
    img = new_img()
    px = img.load()
    rnd = random.Random("leaves")
    for y in range(SIZE):
        for x in range(SIZE):
            base = (54, 122, 44)
            c = noisy(base, 28, rnd)
            px[x, y] = c + (255,)
    save(img, "leaves")


def gen_water():
    save(fill_noise((54, 96, 196), 14, "water"), "water")


def gen_bedrock():
    img = fill_noise((58, 58, 58), 26, "bedrock")
    save(img, "bedrock")


def gen_ore(base_rock, ore_color, name, seed):
    img = fill_noise(base_rock, 14, seed)
    px = img.load()
    rnd = random.Random(seed + "_ore")
    for _ in range(10):
        x = rnd.randint(1, SIZE - 2)
        y = rnd.randint(1, SIZE - 2)
        px[x, y] = ore_color + (255,)
        if rnd.random() > 0.4:
            px[x + rnd.choice([-1, 1]), y] = shade(ore_color + (255,), -20)
        if rnd.random() > 0.4:
            px[x, y + rnd.choice([-1, 1])] = shade(ore_color + (255,), -20)
    save(img, name)


def gen_glass():
    img = Image.new("RGBA", (SIZE, SIZE), (210, 235, 245, 70))
    px = img.load()
    for i in range(SIZE):
        px[i, 0] = (235, 245, 250, 200)
        px[0, i] = (235, 245, 250, 200)
        px[i, SIZE - 1] = (180, 200, 210, 200)
        px[SIZE - 1, i] = (180, 200, 210, 200)
    # diagonal glint
    for i in range(SIZE):
        if i < SIZE:
            px[i, i] = (255, 255, 255, 120)
    save(img, "glass")


def gen_brick():
    img = new_img()
    px = img.load()
    rnd = random.Random("brick")
    mortar = (200, 200, 195)
    for y in range(SIZE):
        for x in range(SIZE):
            row = y // 4
            offset = 0 if row % 2 == 0 else 4
            is_mortar = (y % 4 == 0) or ((x + offset) % 8 == 0)
            base = mortar if is_mortar else (150, 60, 45)
            px[x, y] = noisy(base, 8, rnd) + (255,)
    save(img, "brick")


def gen_solid(name, color, variance=8):
    save(fill_noise(color, variance, name), name)


def gen_crafting_top():
    img = gen_planks_base("craft_top")
    px = img.load()
    rnd = random.Random("craft_top_grid")
    for i in range(SIZE):
        px[i, 1] = (60, 45, 25, 255)
        px[1, i] = (60, 45, 25, 255)
    for gx in (5, 10):
        for i in range(SIZE):
            px[gx, i] = (90, 70, 40, 255)
    for gy in (5, 10):
        for i in range(SIZE):
            px[i, gy] = (90, 70, 40, 255)
    save(img, "crafting_top")


def gen_planks_base(seed):
    img = new_img()
    px = img.load()
    rnd = random.Random(seed)
    for y in range(SIZE):
        plank = y // 4
        base = (181, 144, 89) if plank % 2 == 0 else (171, 134, 79)
        for x in range(SIZE):
            px[x, y] = noisy(base, 9, rnd) + (255,)
    return img


def gen_crafting_side():
    img = gen_planks_base("craft_side")
    px = img.load()
    # draw tools/grid look
    for x in range(2, 14):
        px[x, 2] = (80, 60, 35, 255)
    for x in range(3, 8):
        px[x, 4] = (120, 90, 50, 255)
    save(img, "crafting_side")


def gen_furnace_side():
    img = fill_noise((110, 110, 110), 12, "furnace_side")
    save(img, "furnace_side")


def gen_furnace_front():
    img = fill_noise((110, 110, 110), 12, "furnace_front")
    px = img.load()
    for y in range(8, 13):
        for x in range(5, 11):
            px[x, y] = (40, 40, 40, 255)
    # ember
    for y in range(10, 13):
        for x in range(6, 10):
            px[x, y] = (200, 90, 30, 255)
    save(img, "furnace_front")


def gen_furnace_top():
    img = fill_noise((100, 100, 100), 12, "furnace_top")
    px = img.load()
    for i in range(3, 13):
        px[i, 3] = (60, 60, 60, 255)
        px[i, 12] = (60, 60, 60, 255)
        px[3, i] = (60, 60, 60, 255)
        px[12, i] = (60, 60, 60, 255)
    save(img, "furnace_top")


def gen_tnt_side():
    img = new_img()
    px = img.load()
    rnd = random.Random("tnt")
    for y in range(SIZE):
        for x in range(SIZE):
            if 6 <= y <= 9:
                base = (220, 220, 215)
            else:
                base = (180, 40, 35)
            px[x, y] = noisy(base, 8, rnd) + (255,)
    save(img, "tnt_side")


def gen_pumpkin():
    img = new_img()
    px = img.load()
    rnd = random.Random("pumpkin")
    for y in range(SIZE):
        for x in range(SIZE):
            base = (216, 127, 35) if (x % 4 != 0) else (180, 100, 25)
            px[x, y] = noisy(base, 10, rnd) + (255,)
    save(img, "pumpkin_side")


def gen_glowstone():
    img = fill_noise((220, 190, 90), 24, "glowstone")
    save(img, "glowstone")


def gen_obsidian():
    img = fill_noise((30, 24, 42), 14, "obsidian")
    save(img, "obsidian")


def gen_clay():
    save(fill_noise((159, 164, 177), 10, "clay"), "clay")


def gen_wool(name, color):
    save(fill_noise(color, 6, name), name)


def gen_cactus():
    img = fill_noise((58, 120, 50), 10, "cactus")
    px = img.load()
    for i in range(SIZE):
        px[1, i] = shade(px[1, i], 22)
        px[SIZE - 2, i] = shade(px[SIZE - 2, i], -22)
    save(img, "cactus_side")


def gen_ice():
    img = fill_noise((140, 190, 235), 12, "ice")
    save(img, "ice")


def gen_sandstone():
    img = new_img()
    px = img.load()
    rnd = random.Random("sandstone")
    for y in range(SIZE):
        for x in range(SIZE):
            base = (215, 200, 140)
            if y % 5 == 0:
                base = (195, 180, 120)
            px[x, y] = noisy(base, 6, rnd) + (255,)
    save(img, "sandstone")


def main():
    gen_grass_top()
    gen_grass_side()
    gen_dirt()
    gen_stone()
    gen_cobblestone()
    gen_sand()
    gen_gravel()
    gen_snow()
    gen_log_top()
    gen_log_side()
    gen_planks()
    gen_leaves()
    gen_water()
    gen_bedrock()
    gen_glass()
    gen_brick()
    gen_crafting_top()
    gen_crafting_side()
    gen_furnace_side()
    gen_furnace_front()
    gen_furnace_top()
    gen_tnt_side()
    gen_pumpkin()
    gen_glowstone()
    gen_obsidian()
    gen_clay()
    gen_cactus()
    gen_ice()
    gen_sandstone()
    gen_ore((128, 128, 128), (60, 60, 60), "coal_ore", "coal")
    gen_ore((128, 128, 128), (200, 150, 110), "iron_ore", "iron")
    gen_ore((128, 128, 128), (250, 215, 70), "gold_ore", "gold")
    gen_ore((128, 128, 128), (95, 215, 225), "diamond_ore", "diamond")
    gen_ore((128, 128, 128), (210, 70, 60), "redstone_ore", "redstone")
    gen_ore((128, 128, 128), (70, 220, 110), "emerald_ore", "emerald")
    gen_solid("oak_top", (160, 130, 85))
    gen_wool("wool_white", (235, 235, 235))
    gen_wool("wool_red", (190, 60, 55))
    gen_wool("wool_blue", (60, 90, 190))
    gen_wool("wool_green", (70, 160, 70))
    gen_wool("wool_yellow", (220, 200, 70))
    gen_wool("wool_black", (40, 40, 40))
    print("done")


if __name__ == "__main__":
    main()
