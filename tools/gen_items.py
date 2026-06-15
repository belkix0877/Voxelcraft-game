#!/usr/bin/env python3
"""Generate 16x16 item icons (materials + tools) into assets/textures/.

Tools are drawn as a wooden handle plus a head shape tinted by tier so all
16 tool variants are visually distinct.
"""
import os
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "textures")
os.makedirs(OUT, exist_ok=True)
S = 16


def save(img, name):
    img.save(os.path.join(OUT, name + ".png"))
    print("item:", name)


def blank():
    return Image.new("RGBA", (S, S), (0, 0, 0, 0))


def draw_material(name, color, shape="lump"):
    img = blank()
    d = ImageDraw.Draw(img)
    if shape == "lump":
        d.ellipse([3, 4, 12, 13], fill=color + (255,))
        d.ellipse([5, 6, 9, 10], fill=tuple(min(255, c + 40) for c in color) + (255,))
    elif shape == "ingot":
        d.polygon([(3, 11), (5, 6), (12, 6), (10, 11)], fill=color + (255,))
        d.line([(5, 6), (12, 6)], fill=tuple(min(255, c + 50) for c in color) + (255,))
    elif shape == "gem":
        d.polygon([(8, 2), (13, 7), (8, 14), (3, 7)], fill=color + (255,))
        d.polygon([(8, 2), (10, 7), (8, 14), (6, 7)], fill=tuple(min(255, c + 50) for c in color) + (255,))
    elif shape == "dust":
        for (x, y) in [(5, 6), (8, 5), (10, 8), (6, 10), (9, 11), (7, 8)]:
            d.rectangle([x, y, x + 1, y + 1], fill=color + (255,))
    save(img, name)


def draw_stick():
    img = blank()
    d = ImageDraw.Draw(img)
    d.line([(11, 3), (5, 12)], fill=(120, 80, 40, 255), width=2)
    save(img, "stick")


def draw_food(name, color, leaf=False):
    img = blank()
    d = ImageDraw.Draw(img)
    d.ellipse([3, 4, 12, 13], fill=color + (255,))
    d.ellipse([5, 6, 8, 9], fill=tuple(min(255, c + 40) for c in color) + (255,))
    if leaf:
        d.line([(8, 4), (8, 1)], fill=(90, 60, 30, 255), width=1)
        d.ellipse([8, 1, 12, 4], fill=(70, 160, 70, 255))
    save(img, name)


TIER_COLORS = {
    "wood": (150, 110, 60),
    "stone": (130, 130, 130),
    "iron": (220, 220, 225),
    "diamond": (95, 215, 225),
}


def draw_tool(tier, kind):
    img = blank()
    d = ImageDraw.Draw(img)
    head = TIER_COLORS[tier] + (255,)
    handle = (120, 80, 40, 255)
    # handle from bottom-left to upper-right
    if kind == "sword":
        d.line([(4, 12), (11, 5)], fill=head, width=2)
        d.line([(3, 13), (5, 11)], fill=handle, width=2)  # grip
        d.line([(5, 9), (8, 12)], fill=(90, 90, 90, 255), width=1)  # guard
    else:
        d.line([(5, 12), (10, 6)], fill=handle, width=2)  # handle
        if kind == "pickaxe":
            d.arc([6, 1, 15, 8], 200, 340, fill=head, width=2)
        elif kind == "axe":
            d.polygon([(9, 3), (14, 4), (13, 8), (9, 7)], fill=head)
        elif kind == "shovel":
            d.ellipse([8, 2, 14, 8], fill=head)
    save(img, "%s_%s" % (tier, kind))


def main():
    draw_stick()
    draw_material("coal", (40, 40, 40), "lump")
    draw_material("iron", (200, 150, 110), "lump")  # raw iron
    draw_material("iron_ingot", (210, 210, 215), "ingot")
    draw_material("gold_ingot", (245, 210, 70), "ingot")
    draw_material("diamond", (95, 215, 225), "gem")
    draw_material("redstone", (210, 50, 40), "dust")
    draw_material("emerald", (60, 210, 100), "gem")
    draw_food("apple", (210, 50, 50), leaf=True)
    draw_food("bread", (190, 140, 70))
    draw_food("porkchop", (200, 120, 110))
    for tier in ("wood", "stone", "iron", "diamond"):
        for kind in ("pickaxe", "axe", "shovel", "sword"):
            draw_tool(tier, kind)
    print("done")


if __name__ == "__main__":
    main()
