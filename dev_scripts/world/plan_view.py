# -*- coding: utf-8 -*-
"""Плоский план міста з world_layout (для перевірки розкладки без рушія).
python plan_view.py <out.png> [x0 z0 x1 z1 px_per_m]"""
import sys, math
sys.path.insert(0, __file__.rsplit("/", 1)[0].rsplit("\\", 1)[0])
from PIL import Image, ImageDraw, ImageFont
import world_layout as L

out = sys.argv[1]
x0, z0, x1, z1, S = (float(v) for v in sys.argv[2:7]) if len(sys.argv) >= 7 else (-62, -25, 62, 125, 6)
W, H = int((x1 - x0) * S), int((z1 - z0) * S)
im = Image.new("RGB", (W, H), (96, 130, 70))
d = ImageDraw.Draw(im)
try:
    font = ImageFont.truetype("arial.ttf", 11)
except Exception:
    font = ImageFont.load_default()

def P(x, z):
    return ((x - x0) * S, (z - z0) * S)

def hcol(y):
    t = max(0.0, min(1.0, y / 10.0))
    return (int(120 + 90 * t), int(150 + 60 * t), int(90 + 110 * t))

for tid, a, b, c, e, y, f in L.TERRACES:
    d.rectangle([P(a, b), P(c, e)], fill=hcol(y), outline=(40, 40, 40))
    d.text(P(a + 1, b + 1), "%s y=%.1f" % (tid, y), fill=(0, 0, 0), font=font)
for rect in L.COBBLE_RECTS:
    d.rectangle([P(rect[0], rect[1]), P(rect[2], rect[3])], outline=(250, 250, 250))
for r in L.ROADS:
    pts = [P(*p) for p in r[2]]
    d.line(pts, fill=(150, 110, 60), width=max(1, int(r[1] * S)))
for sid, a, b, w, ya, yb in L.STAIRS:
    ax, az = a; bx, bz = b
    dx, dz = bx - ax, bz - az
    l = math.hypot(dx, dz); nx, nz = -dz / l, dx / l
    pts = [P(ax + nx * w / 2, az + nz * w / 2), P(bx + nx * w / 2, bz + nz * w / 2), P(bx - nx * w / 2, bz - nz * w / 2), P(ax - nx * w / 2, az - nz * w / 2)]
    d.polygon(pts, fill=(220, 200, 120), outline=(90, 70, 20))
    d.text(P((ax + bx) / 2, (az + bz) / 2), sid, fill=(0, 0, 0), font=font)
for w in L.WALLS:
    d.line([P(w[0], w[1]), P(w[2], w[3])], fill=(60, 60, 60), width=4)
for name, (cx, cz), yaw, spec in L.HOUSES:
    hw, hd = spec["w"] * 2, spec["d"] * 2          # повні розміри в локальних осях
    a = math.radians(yaw)
    pts = []
    for lx, lz in [(-hw / 2, -hd / 2), (hw / 2, -hd / 2), (hw / 2, hd / 2), (-hw / 2, hd / 2)]:
        wx = cx + lx * math.cos(a) + lz * math.sin(a)
        wz = cz - lx * math.sin(a) + lz * math.cos(a)
        pts.append(P(wx, wz))
    d.polygon(pts, fill=(170, 80, 60), outline=(0, 0, 0))
    # фасад — жовта лінія спереду (локальний +z)
    fx = cx + (hd / 2) * math.sin(a); fz = cz + (hd / 2) * math.cos(a)
    d.ellipse([P(fx - 0.5, fz - 0.5), P(fx + 0.5, fz + 0.5)], fill=(255, 230, 0))
    d.text(P(cx - 3, cz - 1), name, fill=(255, 255, 255), font=font)
for nid, (x, z, ang) in L.NPCS.items():
    d.ellipse([P(x - 0.7, z - 0.7), P(x + 0.7, z + 0.7)], fill=(40, 40, 255))
    d.text(P(x + 1, z - 1), nid, fill=(0, 0, 160), font=font)
fx, fz = L.FOUNTAIN
d.ellipse([P(fx - L.FOUNTAIN_R, fz - L.FOUNTAIN_R), P(fx + L.FOUNTAIN_R, fz + L.FOUNTAIN_R)], fill=(90, 160, 220), outline=(0, 0, 0))
px, pz = L.PORTAL
d.ellipse([P(px - 2, pz - 2), P(px + 2, pz + 2)], fill=(180, 60, 220))
for r in L.SAFE_RECTS:
    d.rectangle([P(r[0], r[1]), P(r[2], r[3])], outline=(255, 0, 0))
im.save(out)
print("plan", W, H)
