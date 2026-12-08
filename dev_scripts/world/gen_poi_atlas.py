# -*- coding: utf-8 -*-
"""Спільна текстура реквізиту світу (копиці, опудало, намети, вогнища, стяги…) і колосся пшениці.
Одна текстура на все — отже один матеріал і один виклик малювання на шматок.

gen_poi_atlas.py <корінь проєкту>
  assets/textures/world/poi_atlas.png  (512×512, плитки 8×8 по 64 px — номери в TILES)
  assets/textures/world/wheat_card.png (256×256, прозоре тло)"""
import math
import random
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

TILE = 64
GRID = 8
TILES = ["straw", "straw_dark", "canvas", "hide", "hide_dark", "wood", "wood_dark", "bark",
         "log_end", "burlap", "rope", "iron", "stone", "stone_dark", "soil", "bone",
         "red", "blue", "green", "black", "gold", "leaf", "leaf_light", "cabbage",
         "pumpkin", "stem", "ember", "dark", "skin", "flower", "herb", "meat"]


def noise(rng, size, amp, scale):
    small = max(2, size // scale)
    a = np.array([[rng.uniform(-1, 1) for _ in range(small)] for _ in range(small)], dtype=np.float32)
    img = Image.fromarray(((a + 1) * 127.5).astype(np.uint8)).resize((size, size), Image.BICUBIC)
    return (np.asarray(img, dtype=np.float32) / 127.5 - 1.0) * amp


def base(rng, color, grain=9.0, blot=10.0):
    a = np.zeros((TILE, TILE, 3), dtype=np.float32)
    a[:] = color
    n = noise(rng, TILE, grain, 2) + noise(rng, TILE, blot, 12)
    a += n[..., None]
    return a


def to_img(a):
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGB")


def strokes(img, rng, colors, count, length, width, angle, spread):
    d = ImageDraw.Draw(img)
    for _ in range(count):
        x = rng.uniform(-4, TILE + 4)
        y = rng.uniform(-4, TILE + 4)
        a = math.radians(angle + rng.uniform(-spread, spread))
        ln = rng.uniform(length * 0.6, length * 1.3)
        d.line([(x, y), (x + math.cos(a) * ln, y + math.sin(a) * ln)], fill=rng.choice(colors), width=width)
    return img


def tile(name):
    rng = random.Random(hash(name) & 0xffff)
    rng.seed(sum(ord(c) * (i + 7) for i, c in enumerate(name)))
    if name in ("straw", "straw_dark"):
        k = 1.0 if name == "straw" else 0.74
        img = to_img(base(rng, np.array([206, 164, 72]) * k))
        cols = [tuple(int(v * k) for v in c) for c in [(240, 205, 105), (178, 134, 52), (255, 224, 132), (150, 108, 40)]]
        return strokes(img, rng, cols, 150, 13, 1, 90, 24)
    if name == "canvas":
        img = to_img(base(rng, (222, 211, 184), 6, 7))
        d = ImageDraw.Draw(img)
        for i in range(0, TILE, 4):
            d.line([(i, 0), (i, TILE)], fill=(212, 200, 172), width=1)
            d.line([(0, i), (TILE, i)], fill=(214, 202, 175), width=1)
        return img
    if name in ("hide", "hide_dark"):
        col = (170, 128, 84) if name == "hide" else (104, 76, 54)
        img = to_img(base(rng, col, 8, 18))
        return strokes(img, rng, [tuple(max(0, v - 26) for v in col), tuple(min(255, v + 20) for v in col)], 60, 3, 1, 90, 90)
    if name in ("wood", "wood_dark"):
        col = np.array([150, 104, 62]) if name == "wood" else np.array([104, 72, 46])
        img = to_img(base(rng, col, 6, 6))
        cols = [tuple(int(v * 0.74) for v in col), tuple(min(255, int(v * 1.18)) for v in col)]
        return strokes(img, rng, cols, 70, 24, 1, 90, 3)
    if name == "bark":
        img = to_img(base(rng, (96, 66, 44), 12, 12))
        return strokes(img, rng, [(62, 42, 28), (128, 92, 62), (52, 34, 22)], 90, 10, 2, 90, 10)
    if name == "log_end":
        img = to_img(base(rng, (196, 152, 98), 5, 5))
        d = ImageDraw.Draw(img)
        c = TILE / 2.0
        d.ellipse([0, 0, TILE - 1, TILE - 1], outline=(92, 62, 40), width=5)
        for r in (24, 18, 12, 7):
            d.ellipse([c - r, c - r, c + r, c + r], outline=(160, 116, 72), width=2)
        d.ellipse([c - 2, c - 2, c + 2, c + 2], fill=(120, 82, 50))
        d.line([(c, c), (c + 20, c - 9)], fill=(130, 90, 56), width=1)
        return img
    if name == "burlap":
        img = to_img(base(rng, (168, 134, 88), 10, 8))
        d = ImageDraw.Draw(img)
        for i in range(0, TILE, 5):
            d.line([(i, 0), (i, TILE)], fill=(146, 114, 72), width=1)
            d.line([(0, i), (TILE, i)], fill=(150, 118, 76), width=1)
        return img
    if name == "rope":
        img = to_img(base(rng, (188, 158, 104), 5, 5))
        return strokes(img, rng, [(146, 118, 74), (214, 186, 128)], 60, 9, 2, 45, 4)
    if name == "iron":
        img = to_img(base(rng, (74, 74, 82), 7, 9))
        return strokes(img, rng, [(104, 104, 114), (52, 52, 58)], 26, 6, 1, 20, 90)
    if name in ("stone", "stone_dark"):
        col = (150, 147, 140) if name == "stone" else (96, 94, 92)
        img = to_img(base(rng, col, 12, 20))
        return strokes(img, rng, [tuple(max(0, v - 24) for v in col)], 22, 5, 1, 30, 90)
    if name == "soil":
        img = to_img(base(rng, (104, 72, 48), 16, 12))
        d = ImageDraw.Draw(img)
        for _ in range(60):
            x, y = rng.uniform(0, TILE), rng.uniform(0, TILE)
            r = rng.uniform(1, 2.4)
            d.ellipse([x - r, y - r, x + r, y + r], fill=rng.choice([(128, 92, 62), (80, 54, 36)]))
        return img
    if name == "bone":
        return to_img(base(rng, (222, 212, 184), 6, 10))
    if name in ("red", "blue", "green", "black", "gold"):
        col = {"red": (168, 44, 36), "blue": (46, 78, 150), "green": (62, 118, 62), "black": (44, 38, 46),
               "gold": (214, 164, 56)}[name]
        img = to_img(base(rng, col, 6, 9))
        return strokes(img, rng, [tuple(max(0, v - 16) for v in col)], 18, 20, 1, 90, 5)
    if name in ("leaf", "leaf_light"):
        col = (70, 122, 48) if name == "leaf" else (116, 168, 70)
        img = to_img(base(rng, col, 8, 12))
        return strokes(img, rng, [tuple(min(255, v + 34) for v in col), tuple(max(0, v - 20) for v in col)], 24, 14, 1, 70, 40)
    if name == "cabbage":
        img = to_img(base(rng, (150, 190, 108), 6, 12))
        return strokes(img, rng, [(196, 222, 156), (118, 160, 82)], 30, 14, 1, 90, 55)
    if name == "pumpkin":
        img = to_img(base(rng, (226, 122, 34), 6, 12))
        return strokes(img, rng, [(196, 96, 22), (244, 150, 52)], 30, 26, 2, 90, 3)
    if name == "stem":
        return to_img(base(rng, (96, 110, 48), 9, 9))
    if name == "ember":
        img = to_img(base(rng, (255, 124, 32), 20, 20))
        d = ImageDraw.Draw(img)
        for _ in range(26):
            x, y = rng.uniform(0, TILE), rng.uniform(0, TILE)
            d.ellipse([x - 3, y - 3, x + 3, y + 3], fill=rng.choice([(255, 206, 80), (140, 44, 16)]))
        return img
    if name == "dark":
        return to_img(base(rng, (22, 16, 14), 3, 4))
    if name == "skin":
        return to_img(base(rng, (214, 168, 122), 5, 8))
    if name == "flower":
        return to_img(base(rng, (240, 204, 60), 8, 8))
    if name == "herb":
        return to_img(base(rng, (132, 104, 160), 12, 8))
    if name == "meat":
        img = to_img(base(rng, (148, 52, 44), 8, 12))
        return strokes(img, rng, [(206, 140, 120)], 14, 18, 2, 90, 20)
    raise ValueError(name)


def atlas():
    sheet = Image.new("RGB", (TILE * GRID, TILE * GRID), (255, 0, 255))
    for i, name in enumerate(TILES):
        sheet.paste(tile(name), ((i % GRID) * TILE, (i // GRID) * TILE))
    return sheet


def wheat(size=256):
    """Жмут колосся: стебла з нахилом, зверху — зернистий колос з остюками."""
    s = size * 2
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    rng = random.Random(7)
    stalks = []
    for k in range(46):
        x0 = s * 0.5 + rng.uniform(-s * 0.34, s * 0.34)
        lean = rng.uniform(-0.13, 0.13) * s + (x0 - s * 0.5) * 0.18
        top = rng.uniform(0.06, 0.34) * s
        stalks.append((top, x0, lean, rng.random()))
    stalks.sort(reverse=True)
    for top, x0, lean, shade in stalks:
        col = (int(176 + 40 * shade), int(142 + 38 * shade), int(52 + 22 * shade), 255)
        base_col = (int(130 + 30 * shade), int(128 + 26 * shade), int(50 + 14 * shade), 255)
        x1 = x0 + lean
        mx = x0 + lean * 0.3
        my = (s + top) * 0.5
        d.line([(x0, s), (mx, my)], fill=base_col, width=7)
        d.line([(mx, my), (x1, top + s * 0.12)], fill=col, width=6)
        # листок
        if shade > 0.55:
            d.line([(mx, my), (mx + (36 if shade > 0.78 else -36), my - 44)], fill=base_col, width=6)
        # колос: пари зерен уздовж осі
        ax = (x1 - mx) / max(1.0, my - top)
        for g in range(6):
            gy = top + s * 0.13 - g * s * 0.019
            gx = x1 + ax * (s * 0.12 - g * s * 0.019) * 0.4
            ear = (int(220 + 35 * shade), int(176 + 40 * shade), int(66 + 30 * shade), 255)
            for side in (-1, 1):
                d.ellipse([gx + side * 6 - 6, gy - 11, gx + side * 6 + 6, gy + 9], fill=ear)
                d.line([(gx + side * 8, gy - 6), (gx + side * 20, gy - 34)], fill=(236, 204, 108, 255), width=2)
        d.ellipse([x1 + ax * 4 - 5, top - 6, x1 + ax * 4 + 5, top + 14], fill=(244, 208, 96, 255))
    # темніший низ — глибина поля
    a = np.asarray(img).astype(np.float32).copy()
    grade = np.clip(np.linspace(1.12, 0.62, s), 0, 1.12)[:, None]
    a[..., :3] *= grade[..., None]
    img = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")
    img = img.resize((size, size), Image.LANCZOS)
    # жорсткіший край прозорості (альфа-відсікання), щоб стебла не зникали на відстані
    a = np.asarray(img).copy()
    alpha = a[..., 3].astype(np.float32)
    a[..., 3] = np.where(alpha > 70, 255, 0).astype(np.uint8)
    # прозорі пікселі — золотавого кольору, щоб мип-рівні не темніли
    clear = a[..., 3] == 0
    a[clear, 0], a[clear, 1], a[clear, 2] = 196, 160, 66
    return Image.fromarray(a, "RGBA")


def main():
    root = sys.argv[1].replace("\\", "/").rstrip("/")
    out = root + "/assets/textures/world/"
    atlas().save(out + "poi_atlas.png")
    wheat().save(out + "wheat_card.png")
    print("записано poi_atlas.png і wheat_card.png у", out)


if __name__ == "__main__":
    main()
