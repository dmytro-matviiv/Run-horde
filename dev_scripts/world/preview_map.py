# -*- coding: utf-8 -*-
"""Швидкий перегляд карти світу зверху: тіньовий рельєф + колір ґрунту (+ об'єкти).
python preview_map.py <тека world_gen> <вихід.png> [x0 z0 x1 z1 px_на_м]"""
import json, os, sys
import numpy as np
from PIL import Image, ImageDraw

src = sys.argv[1]
out = sys.argv[2]
if len(sys.argv) > 7:
    x0, z0, x1, z1, ppm = [float(v) for v in sys.argv[3:8]]
else:
    x0, z0, x1, z1, ppm = -256, -256, 256, 256, 2.0

H = np.fromfile(os.path.join(src, "height.f32"), dtype=np.float32).reshape(513, 513)
ctrl = np.asarray(Image.open(os.path.join(src, "control.png")).convert("RGBA"), dtype=np.float32) / 255.0
CS = ctrl.shape[0]

W = int((x1 - x0) * ppm)
Hh = int((z1 - z0) * ppm)
xs = x0 + (np.arange(W) + 0.5) / ppm
zs = z0 + (np.arange(Hh) + 0.5) / ppm
PX, PZ = np.meshgrid(xs, zs)


def samp(a, px, pz, n, half=256.0, size=512.0):
    u = np.clip((px + half) / size * (n - 1 if a.shape[0] == 513 else n) , 0, (n - 1) - 1e-3)
    v = np.clip((pz + half) / size * (n - 1 if a.shape[0] == 513 else n), 0, (n - 1) - 1e-3)
    iu = u.astype(int); iv = v.astype(int)
    fu = u - iu; fv = v - iv
    if a.ndim == 2:
        return (a[iv, iu] * (1 - fu) + a[iv, iu + 1] * fu) * (1 - fv) + (a[iv + 1, iu] * (1 - fu) + a[iv + 1, iu + 1] * fu) * fv
    fu = fu[..., None]; fv = fv[..., None]
    return (a[iv, iu] * (1 - fu) + a[iv, iu + 1] * fu) * (1 - fv) + (a[iv + 1, iu] * (1 - fu) + a[iv + 1, iu + 1] * fu) * fv


h = samp(H, PX, PZ, 513)
c = samp(ctrl, PX, PZ, CS)
# нахил/тінь від сонця з північного заходу
gz, gx = np.gradient(H, 1.0)
gxs = samp(gx, PX, PZ, 513)
gzs = samp(gz, PX, PZ, 513)
light = np.array([-0.55, 0.65, -0.52])
nx, ny, nz = -gxs * 1.2, np.ones_like(gxs), -gzs * 1.2
nl = np.sqrt(nx * nx + ny * ny + nz * nz)
lam = (nx * light[0] + ny * light[1] + nz * light[2]) / nl
lam = np.clip(lam * 0.9 + 0.25, 0.15, 1.1)

grass = np.array([0.30, 0.46, 0.20])
dirt = np.array([0.52, 0.40, 0.26])
rock = np.array([0.46, 0.45, 0.44])
cob = np.array([0.55, 0.52, 0.47])
snow = np.array([0.93, 0.95, 0.98])
col = np.ones(PX.shape + (3,)) * grass
col = col * (1 - c[..., 0:1]) + dirt * c[..., 0:1]
col = col * (1 - c[..., 1:2]) + rock * c[..., 1:2]
col = col * (1 - c[..., 2:3]) + cob * c[..., 2:3]
col = col * (1 - c[..., 3:4]) + snow * c[..., 3:4]
# трохи світліші висоти
col = col * (0.85 + 0.0035 * np.clip(h, 0, 60))[..., None]
col = col * lam[..., None]
img = Image.fromarray((np.clip(col, 0, 1) * 255).astype(np.uint8))

wj = os.path.join(src, "world.json")
if os.path.exists(wj) and "--no-obj" not in sys.argv:
    data = json.load(open(wj, encoding="utf-8"))
    d = ImageDraw.Draw(img)

    def tp(x, z):
        return ((x - x0) * ppm, (z - z0) * ppm)

    for hs in data.get("houses", []):
        px, pz = tp(*hs["pos"])
        d.rectangle([px - 3, pz - 3, px + 3, pz + 3], outline=(255, 220, 80))
    for n in data.get("npcs", []):
        px, pz = tp(*n["pos"])
        d.ellipse([px - 3, pz - 3, px + 3, pz + 3], fill=(80, 200, 255))
img.save(out)
print("ok", img.size)
