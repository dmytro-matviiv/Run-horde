# -*- coding: utf-8 -*-
"""План ділянки світу для розстановки споруд: тіньовий рельєф, ізолінії, дороги, поля, майданчики, жителі.
  python -I poi_plan.py <out.png> <cx> <cz> <піврозмір_м> [px_на_м=8] [src=D:/RuneHorde_work/world_gen]
Сітка — через 10 м, підписи — світові координати (x — схід, z — південь)."""
import math, os, re, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import world_layout as L
from worldgen_lib import catmull, resample

out = sys.argv[1]
cx, cz, half = float(sys.argv[2]), float(sys.argv[3]), float(sys.argv[4])
S = float(sys.argv[5]) if len(sys.argv) > 5 and "=" not in sys.argv[5] else 8.0
opts = dict(a.split("=", 1) for a in sys.argv[4:] if "=" in a)
SRC = opts.get("src", "D:/RuneHorde_work/world_gen")

H = np.fromfile(os.path.join(SRC, "height.f32"), dtype=np.float32).reshape(513, 513)


def hgt(x, z):
    fx, fz = x + 256.0, z + 256.0
    i0, j0 = int(math.floor(fx)), int(math.floor(fz))
    i0 = max(0, min(511, i0)); j0 = max(0, min(511, j0))
    tx, tz = fx - i0, fz - j0
    a = H[j0, i0]; b = H[j0, i0 + 1]; c = H[j0 + 1, i0]; d = H[j0 + 1, i0 + 1]
    return (a * (1 - tx) + b * tx) * (1 - tz) + (c * (1 - tx) + d * tx) * tz


x0, z0, x1, z1 = cx - half, cz - half, cx + half, cz + half
W, Ht = int((x1 - x0) * S), int((z1 - z0) * S)
xs = x0 + (np.arange(W) + 0.5) / S
zs = z0 + (np.arange(Ht) + 0.5) / S
fx = xs + 256.0
fz = zs + 256.0
i0 = np.clip(np.floor(fx).astype(int), 0, 511)
j0 = np.clip(np.floor(fz).astype(int), 0, 511)
tx = (fx - i0)[None, :]
tz = (fz - j0)[:, None]
a = H[j0[:, None], i0[None, :]]
b = H[j0[:, None], i0[None, :] + 1]
c = H[j0[:, None] + 1, i0[None, :]]
d = H[j0[:, None] + 1, i0[None, :] + 1]
G = (a * (1 - tx) + b * tx) * (1 - tz) + (c * (1 - tx) + d * tx) * tz

# тіньовий рельєф (світло з північного заходу)
gz, gx = np.gradient(G, 1.0 / S)
shade = np.clip(0.62 + (-gx * 0.5 - gz * 0.5) * 0.9, 0.25, 1.0)
base = np.array([128, 160, 96], dtype=np.float32)
img = (base[None, None, :] * shade[:, :, None]).astype(np.uint8)
im = Image.fromarray(img, "RGB")
dr = ImageDraw.Draw(im)
try:
    font = ImageFont.truetype("arial.ttf", 12)
except Exception:
    font = ImageFont.load_default()


def P(x, z):
    return ((x - x0) * S, (z - z0) * S)


# ізолінії: кожен метр світло, кожні 5 м темніше
lv = np.floor(G).astype(int)
edge = np.zeros(G.shape, dtype=bool)
edge[:-1, :] |= lv[:-1, :] != lv[1:, :]
edge[:, :-1] |= lv[:, :-1] != lv[:, 1:]
px = np.array(im)
five = (lv % 5 == 0)
px[edge & ~five] = (px[edge & ~five] * 0.82).astype(np.uint8)
px[edge & five] = (px[edge & five] * 0.55).astype(np.uint8)
im = Image.fromarray(px, "RGB")
dr = ImageDraw.Draw(im)

# поля
try:
    gen = open(os.path.join(HERE, "gen_world.py"), encoding="utf-8").read()
    m = re.search(r"FIELDS = \[(.*?)\]\n", gen, re.S)
    fields = re.findall(r"\(\s*(-?\d+),\s*(-?\d+),\s*(-?\d+),\s*(-?\d+)\)", m.group(1))
    for f in fields:
        fx0, fz0, fx1, fz1 = (float(v) for v in f)
        dr.rectangle([P(fx0, fz0), P(fx1, fz1)], outline=(140, 90, 40), width=2)
        dr.text(P(fx0 + 1, fz0 + 1), "поле", fill=(110, 60, 20), font=font)
    m = re.search(r"PADS = \[(.*?)\n\]", gen, re.S)
    for pid, px_, pz_, pr, pf in re.findall(r'\("(\w+)",\s*(-?\d+),\s*(-?\d+),\s*(\d+),\s*(\d+)\)', m.group(1)):
        ax, az, ar = float(px_), float(pz_), float(pr)
        dr.ellipse([P(ax - ar, az - ar), P(ax + ar, az + ar)], outline=(255, 255, 255), width=2)
        dr.text(P(ax - ar + 1, az - ar + 1), "майданчик %s r=%d" % (pid, ar), fill=(255, 255, 255), font=font)
except Exception as e:
    print("поля/майданчики:", e)

# дороги
for rid, width, pts, style in L.ROADS:
    poly = resample(catmull(pts, 10), 1.0)
    line = [P(float(p[0]), float(p[1])) for p in poly]
    dr.line(line, fill=(170, 130, 80), width=max(2, int(width * S)))
    dr.line(line, fill=(120, 85, 50), width=1)

# жителі
try:
    src = open(os.path.join(HERE, "..", "..", "scripts", "world", "world_npcs.gd"), encoding="utf-8").read()
    for nid, nx, nz in re.findall(r'&"(\w+)": \{"pos": Vector3\((-?[\d.]+), 0, (-?[\d.]+)\)', src):
        nx, nz = float(nx), float(nz)
        dr.ellipse([P(nx - 0.5, nz - 0.5), P(nx + 0.5, nz + 0.5)], fill=(40, 60, 255), outline=(255, 255, 255))
        dr.text(P(nx + 0.8, nz - 0.8), nid, fill=(10, 20, 150), font=font)
except Exception as e:
    print("жителі:", e)

# сітка 10 м
gx0 = int(math.ceil(x0 / 10.0)) * 10
gz0 = int(math.ceil(z0 / 10.0)) * 10
for gxv in range(gx0, int(x1) + 1, 10):
    dr.line([P(gxv, z0), P(gxv, z1)], fill=(255, 255, 255, 60), width=1)
    dr.text((P(gxv, z0)[0] + 2, 2), str(gxv), fill=(0, 0, 0), font=font)
for gzv in range(gz0, int(z1) + 1, 10):
    dr.line([P(x0, gzv), P(x1, gzv)], fill=(255, 255, 255, 60), width=1)
    dr.text((2, P(x0, gzv)[1] + 1), str(gzv), fill=(0, 0, 0), font=font)

im.save(out)
print("план", W, Ht, "висота від %.1f до %.1f" % (G.min(), G.max()))
