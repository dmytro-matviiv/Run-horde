"""Медальйони жителів: python -I -X utf8 npc_portraits.py <renders> <out> [ring.png]

renders — те, що пише npc_portraits_render.py (<id>.png + <id>.meta.json).
Обличчя в усіх одного розміру, очі на одній лінії; фон і золоте кільце — ті самі.
"""
import json
import math
import os
import sys
from PIL import Image, ImageDraw

SRC, OUT = sys.argv[1], sys.argv[2]
RING = sys.argv[3] if len(sys.argv) > 3 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "portrait_ring.png")
SIZE = 256
SCALE = 4                # малюємо вчетверо більшим — краї гладкі
INNER = 105.0            # внутрішній радіус кільця
EYE_AT = (128.0, 104.0)  # де очі на медальйоні
PPM = 540.0              # точок на метр (обличчя в усіх однакове)
PPM_MIN = 420.0          # високі капелюхи й роги — трохи менше, щоб влізли
TOP_AT = 27.0            # вище за це убір ховається під кільцем


def background():
    big = SIZE * SCALE
    bg = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    draw = ImageDraw.Draw(bg)
    centre, edge = (106, 60, 100), (74, 37, 69)
    steps = 120
    for k in range(steps, -1, -1):
        t = k / steps
        r = (INNER + 1.0) * SCALE * t
        color = tuple(int(round(a + (b - a) * t ** 1.3)) for a, b in zip(centre, edge))
        c = big / 2.0
        draw.ellipse([c - r, c - r, c + r, c + r], fill=color + (255,))
    return bg


def compose(name):
    meta = json.load(open(os.path.join(SRC, name + ".meta.json")))
    render = Image.open(os.path.join(SRC, name + ".png")).convert("RGBA")
    # Масштаб за обличчям; якщо убір вищий — зменшуємо й трохи опускаємо очі.
    crown = (meta["eye_y"] - meta["top_y"]) / meta["ppm"]  # м над очима
    ppm = PPM
    eye_y = EYE_AT[1]
    if eye_y - crown * ppm < TOP_AT:
        eye_y = min(TOP_AT + crown * ppm, 122.0)
        ppm = max(min(ppm, (eye_y - TOP_AT) / crown), PPM_MIN)
    k = ppm / meta["ppm"] * SCALE
    size = max(int(round(512 * k)), 1)
    head = render.resize((size, size), Image.LANCZOS)
    big = background()
    at = (int(round(EYE_AT[0] * SCALE - meta["centre_x"] * k)), int(round(eye_y * SCALE - meta["eye_y"] * k)))
    layer = Image.new("RGBA", big.size, (0, 0, 0, 0))
    layer.paste(head, at)
    # Низ: якщо тіло в кадрі закінчилось раніше за кільце, тягнемо останній рядок.
    bottom = at[1] + size
    if bottom < big.size[1]:
        row = layer.crop((0, bottom - 3, big.size[0], bottom - 2))
        layer.paste(row.resize((big.size[0], big.size[1] - bottom + 3)), (0, bottom - 3))
    mask = Image.new("L", big.size, 0)
    r = (INNER + 1.0) * SCALE
    c = big.size[0] / 2.0
    ImageDraw.Draw(mask).ellipse([c - r, c - r, c + r, c + r], fill=255)
    clipped = Image.new("RGBA", big.size, (0, 0, 0, 0))
    clipped.paste(layer, (0, 0), mask)
    big.alpha_composite(clipped)
    result = big.resize((SIZE, SIZE), Image.LANCZOS)
    result.alpha_composite(Image.open(RING).convert("RGBA"))
    result.save(os.path.join(OUT, name + ".png"), optimize=True)


os.makedirs(OUT, exist_ok=True)
names = sorted(f[:-10] for f in os.listdir(SRC) if f.endswith(".meta.json"))
for n in names:
    compose(n)
print("медальйонів:", len(names))
