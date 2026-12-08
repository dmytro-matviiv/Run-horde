# Порівняння землі «Висока» (8 вибірок) і «Низька» (2 вибірки) без вікна: рахує обидва шейдери
# numpy для клаптика світу згори. python terrain_preview.py <корінь> <out.png> [x z]
import sys, os
import numpy as np
from PIL import Image, ImageDraw

root, out = sys.argv[1], sys.argv[2]
cx = float(sys.argv[3]) if len(sys.argv) > 3 else 0.0
cz = float(sys.argv[4]) if len(sys.argv) > 4 else 70.0
TEX = os.path.join(root, "assets", "textures", "world")
SPAN, RES = 44.0, 660   # метрів і пікселів (15 px/м — як на екрані телефона)

def lin(a):
    return np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)

def srgb(x):
    x = np.clip(x, 0.0, 1.0)
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * x ** (1 / 2.4) - 0.055)

def tex(name, color=True, tile_m=6.0):
    img = Image.open(os.path.join(TEX, name + ".png")).convert("RGBA")
    # мип-рівень: щоб на піксель припадало ~1 тексель
    want = max(8, int(round(tile_m * RES / SPAN)))
    if want < img.width:
        img = img.resize((want, want), Image.BOX)
    # телефон (Compatibility): шейдер бачить кольори в sRGB як є
    return np.asarray(img, np.float32) / 255.0

def sample(a, u, v, wrap=True):
    h, w = a.shape[:2]
    x = u * w - 0.5
    y = v * h - 0.5
    x0 = np.floor(x).astype(int)
    y0 = np.floor(y).astype(int)
    fx = (x - x0)[..., None]
    fy = (y - y0)[..., None]
    def at(ix, iy):
        if wrap:
            return a[np.mod(iy, h), np.mod(ix, w)]
        return a[np.clip(iy, 0, h - 1), np.clip(ix, 0, w - 1)]
    return (at(x0, y0) * (1 - fx) * (1 - fy) + at(x0 + 1, y0) * fx * (1 - fy)
            + at(x0, y0 + 1) * (1 - fx) * fy + at(x0 + 1, y0 + 1) * fx * fy)

def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)

def grade(c, sat):
    l = c @ np.array([0.3, 0.59, 0.11], np.float32)
    return np.maximum(l[..., None] * (1 - sat) + c * sat, 0.0)

def mix(a, b, t):
    return a + (b - a) * t[..., None]

xs = cx - SPAN / 2 + (np.arange(RES) + 0.5) * SPAN / RES
zs = cz - SPAN / 2 + (np.arange(RES) + 0.5) * SPAN / RES
px, pz = np.meshgrid(xs, zs)
cuv = ((px + 256) / 512, (pz + 256) / 512)

control = tex("control", False, 512)
c = sample(control, cuv[0], cuv[1], wrap=False)
tint_img = np.asarray(Image.open(os.path.join(TEX, "tint.png")).convert("RGB"), np.float32) / 255.0
tint = sample(tint_img, cuv[0], cuv[1], wrap=False)
detail = tex("detail", False, 52)
snow = np.array([0.9, 0.93, 0.97], np.float32)

# --- повний ---
n1 = sample(detail, px * 0.019, pz * 0.019)[..., 0]
n2 = sample(detail, px * 0.083 + 0.37, pz * 0.083 + 0.71)[..., 0]
g = sample(tex("grass", True, 6.25), px * 0.16, pz * 0.16)[..., :3]
g2 = sample(tex("grass", True, 16.9), pz * 0.16 * 0.37 + 0.31, -px * 0.16 * 0.37 + 0.17)[..., :3]
grass = mix(g, g2, 0.3 + 0.35 * n1)
grass = grade(grass, 1.12) * np.array([1.0, 0.99, 0.8]) * (0.84 + 0.32 * n2)[..., None]
dirt = grade(sample(tex("dirt", True, 5.0), px * 0.2, pz * 0.2)[..., :3], 1.3) * np.array([1.06, 0.97, 0.82]) * (0.88 + 0.24 * n1)[..., None]
rock = grade(sample(tex("rock", True, 9.0), px * 0.11, pz * 0.11)[..., :3], 1.6) * np.array([1.14, 1.0, 0.82]) * (0.85 + 0.3 * n2)[..., None]
cobble = grade(sample(tex("cobble", True, 3.33), px * 0.3, pz * 0.3)[..., :3], 1.7) * np.array([1.18, 1.02, 0.78])
d = smooth(0.4, 0.6, c[..., 0] + (n2 - 0.5) * 0.35)
r = smooth(0.35, 0.65, c[..., 1] + (n2 - 0.5) * 0.25)
k = smooth(0.4, 0.6, c[..., 2] + (n1 - 0.5) * 0.14)
sn = smooth(0.3, 0.7, c[..., 3] + (n1 - 0.5) * 0.3)
full = mix(mix(mix(grass, dirt, d), rock, r), cobble, k)
full = mix(full, snow * (0.92 + 0.08 * n2)[..., None], sn) * tint * 2.0

# --- легкий: шум — у вершинах сітки 1 м, мип 3 ---
small = np.asarray(Image.open(os.path.join(TEX, "detail.png")).convert("RGB").resize((32, 32), Image.BOX), np.float32) / 255.0
vx = np.floor(px)
vz = np.floor(pz)
def vnoise(sx, ox, oz):
    out_ = 0
    for dx in (0, 1):
        for dz in (0, 1):
            u = (vx + dx) * sx + ox
            v = (vz + dz) * sx + oz
            w = (np.where(dx == 1, px - vx, 1 - (px - vx))) * (np.where(dz == 1, pz - vz, 1 - (pz - vz)))
            out_ = out_ + sample(small, u, v)[..., 0] * w
    return out_
ln1 = vnoise(0.019, 0.0, 0.0)
ln2 = vnoise(0.083, 0.37, 0.71)
pack = tex("ground_pack", False, 6.25)
t = sample(pack, px * 0.16, pz * 0.16) * 2.0
m = t * np.stack([0.78 + 0.44 * ln2, 0.88 + 0.24 * ln1, 0.85 + 0.3 * ln2, np.ones_like(ln1)], -1)
colors = {"grass": (0.3314, 0.5558, 0.1318), "dirt": (0.551, 0.36, 0.1702), "rock": (0.5425, 0.4252, 0.3065), "cobble": (0.5786, 0.4531, 0.2789)}
dry = np.array((0.437, 0.578, 0.142), np.float32)
base = mix(np.broadcast_to(np.array(colors["grass"], np.float32), px.shape + (3,)), np.broadcast_to(dry, px.shape + (3,)), smooth(0.45, 0.85, ln1))
col = base * m[..., 0][..., None]
d = smooth(0.4, 0.6, c[..., 0] + (ln2 - 0.5) * 0.35)
r = smooth(0.35, 0.65, c[..., 1] + (ln2 - 0.5) * 0.25)
k = smooth(0.4, 0.6, c[..., 2] + (ln1 - 0.5) * 0.14)
sn = smooth(0.3, 0.7, c[..., 3] + (ln1 - 0.5) * 0.3)
col = mix(col, np.array(colors["dirt"], np.float32) * m[..., 1][..., None], d)
col = mix(col, np.array(colors["rock"], np.float32) * m[..., 2][..., None], r)
col = mix(col, np.array(colors["cobble"], np.float32) * m[..., 3][..., None], k)
col = mix(col, np.broadcast_to(snow, col.shape), sn)
lite = col * tint * 2.0

def to_img(a):
    # рушій переводить ALBEDO в лінійний, освітлює (~0.9) і повертає в sRGB
    return Image.fromarray((srgb(lin(np.clip(a, 0.0, 1.0)) * 0.9) * 255).astype(np.uint8))

sheet = Image.new("RGB", (RES * 2 + 12, RES + 28), (20, 20, 24))
sheet.paste(to_img(full), (0, 28))
sheet.paste(to_img(lite), (RES + 12, 28))
draw = ImageDraw.Draw(sheet)
draw.text((8, 8), "FULL (8 samples)", fill=(255, 255, 255))
draw.text((RES + 20, 8), "LITE (2 samples)", fill=(255, 255, 255))
sheet.save(out)
print("preview", out)
