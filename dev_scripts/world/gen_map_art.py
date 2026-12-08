# -*- coding: utf-8 -*-
"""КАРТА СВІТУ (малюнок): живописна карта 1024×1024 (2 px на метр), північ угорі.
Береться з даних генератора світу (висоти, ліс, ґрунт, дороги, будинки міста) й малюється як на картах Albion Online:
підсвічений рельєф, густі ліси крапками, гори зі снігом, болото зі ставками, дороги, місто з кольоровими дахами, значки місць.
  python gen_map_art.py [тека world_gen] [вихід.png]     (спершу gen_world.py)"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = sys.argv[1] if len(sys.argv) > 1 else "D:/RuneHorde_work/world_gen"
OUT = sys.argv[2] if len(sys.argv) > 2 else os.path.join(HERE, "..", "..", "assets", "ui", "map", "world_map.png")
N = 1024
S = 2.0            # пікселів на метр
HALF = 256.0
RNG = np.random.default_rng(77)


def px(x, z):
    return ((x + HALF) * S, (z + HALF) * S)


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def noise(seed, cells, octaves=3):
    """Значеннєвий шум 0..1 на N×N."""
    rng = np.random.default_rng(seed)
    total = np.zeros((N, N), dtype=np.float32)
    amp, norm = 1.0, 0.0
    c = cells
    for _ in range(octaves):
        g = rng.random((int(c) + 2, int(c) + 2)).astype(np.float32)
        im = Image.fromarray(g, mode="F").resize((N, N), Image.BICUBIC)
        total += amp * np.asarray(im, dtype=np.float32)
        norm += amp
        amp *= 0.5
        c *= 2.1
    return np.clip(total / norm, 0, 1)


def upscale(a):
    return np.asarray(Image.fromarray(a.astype(np.float32), mode="F").resize((N, N), Image.BICUBIC), dtype=np.float32)


def col(r, g, b):
    return np.array([r, g, b], dtype=np.float32)


def blend(base, color, w):
    return base * (1 - w[..., None]) + color[None, None, :] * w[..., None]


ROOF = {"terracotta": (200, 100, 68), "red": (190, 56, 50), "orange": (225, 140, 56), "brown": (128, 92, 66),
        "blue": (76, 114, 184), "green": (76, 140, 114), "slate": (106, 118, 140), "purple": (140, 96, 158)}


def main():
    H = upscale(np.load(os.path.join(SRC, "height.npy")))
    forest = upscale(np.load(os.path.join(SRC, "forest.npy")))
    ctrl = np.asarray(Image.open(os.path.join(SRC, "control.png")).convert("RGBA"), dtype=np.float32) / 255.0
    world = json.load(open(os.path.join(SRC, "world.json"), encoding="utf-8"))
    dirt, rock_c, cobble, snow_c = ctrl[..., 0], ctrl[..., 1], ctrl[..., 2], ctrl[..., 3]

    gz, gx = np.gradient(H, 1.0 / S)
    slope = np.hypot(gx, gz)
    n1 = noise(1, 9)
    n2 = noise(2, 40)
    n3 = noise(3, 140)

    # ---- основа: луки двох відтінків
    img = np.zeros((N, N, 3), dtype=np.float32)
    meadow_a, meadow_b = col(0.66, 0.80, 0.40), col(0.52, 0.70, 0.34)
    img[:] = meadow_a
    img = blend(img, meadow_b, smooth(0.35, 0.7, n1))
    # висока трава на пагорбах трохи темніша
    img = blend(img, col(0.42, 0.60, 0.30), smooth(8, 30, H) * 0.6)
    # ліс
    f = np.clip(forest, 0, 1) ** 0.85
    img = blend(img, col(0.24, 0.46, 0.26), smooth(0.12, 0.6, f) * 0.92)
    # болото: каламутна зелень і ставки
    zd = {z["id"]: z for z in world["zones"]}
    X = (np.arange(N) + 0.5) / S - HALF
    XX, ZZ = np.meshgrid(X, X)
    sw = zd["swamp"]
    swamp_w = 1.0 - smooth(sw["r"] * 0.55, sw["r"] * 1.0, np.hypot(XX - sw["x"], ZZ - sw["z"]) + 9.0 * (n2 - 0.5))
    img = blend(img, col(0.44, 0.56, 0.40), swamp_w * 0.85)
    water = (H < np.percentile(H[swamp_w > 0.5], 38)) & (swamp_w > 0.45) if (swamp_w > 0.5).any() else np.zeros_like(H, bool)
    water_f = np.asarray(Image.fromarray((water * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.6)), dtype=np.float32) / 255.0
    img = blend(img, col(0.38, 0.62, 0.78), water_f)
    # ґрунт, скеля, бруківка, сніг
    img = blend(img, col(0.80, 0.66, 0.44), np.clip(dirt, 0, 1) * 0.95)
    rock_w = np.clip(np.maximum(rock_c, smooth(0.5, 0.95, slope) * 0.9), 0, 1)
    rock_col = col(0.64, 0.58, 0.50)
    img = blend(img, rock_col, rock_w * 0.92)
    img = blend(img, col(0.86, 0.80, 0.70), np.clip(cobble, 0, 1))
    img = blend(img, col(0.95, 0.97, 1.0), np.clip(snow_c, 0, 1) * 0.95)
    # дрібна «акварельна» нерівність кольору
    img *= (0.94 + 0.12 * n3)[..., None]

    # ---- освітлення рельєфу (світло з північного заходу)
    k = 1.5
    nx, ny, nz = -gx * k, np.ones_like(gx), -gz * k
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    L = np.array([-0.55, 0.72, -0.42])
    L /= np.linalg.norm(L)
    sh = np.clip((nx * L[0] + ny * L[1] + nz * L[2]) / ln, 0, 1)
    shade = 0.62 + 0.62 * sh
    img *= shade[..., None]
    img = np.clip(img, 0, 1)

    im = Image.fromarray((img * 255).astype(np.uint8), "RGB").convert("RGBA")
    dr = ImageDraw.Draw(im, "RGBA")

    # ---- ліс крапками-кронами (як на ігрових картах)
    step = 5
    for gy in range(0, N, step):
        for gxp in range(0, N, step):
            fv = f[gy, gxp]
            if fv < 0.32 or RNG.random() > fv * 1.15:
                continue
            if cobble[gy, gxp] > 0.2 or dirt[gy, gxp] > 0.5 or rock_w[gy, gxp] > 0.6:
                continue
            cx = gxp + RNG.uniform(-2.2, 2.2)
            cy = gy + RNG.uniform(-2.2, 2.2)
            r = RNG.uniform(2.6, 4.3)
            tone = RNG.uniform(0.85, 1.12)
            base = (int(34 * tone), int(88 * tone), int(44 * tone), 255)
            dr.ellipse([cx - r + 0.8, cy - r + 1.2, cx + r + 0.8, cy + r + 1.2], fill=(18, 52, 28, 150))
            dr.ellipse([cx - r, cy - r, cx + r, cy + r], fill=base)
            dr.ellipse([cx - r * 0.55 - 0.6, cy - r * 0.55 - 0.9, cx + r * 0.2, cy + r * 0.2], fill=(int(86 * tone), int(150 * tone), int(70 * tone), 200))

    # ---- дороги: темний контур і світла середина
    for rd in world["roads"]:
        pts = [px(*p) for p in rd["pts"]]
        w = max(rd["width"] * S * 0.62, 3.0)
        trail = rd["style"] == "trail"
        dr.line(pts, fill=(96, 66, 40, 200), width=int(w + 3), joint="curve")
        dr.line(pts, fill=(214, 182, 126, 255) if not trail else (196, 164, 112, 255), width=int(w), joint="curve")

    # ---- поля ферми
    for (x0, z0, x1, z1) in world["fields"]:
        a, b = px(x0, z0), px(x1, z1)
        dr.rectangle([a, b], fill=(196, 160, 92, 255), outline=(110, 84, 46, 255))
        y = a[1] + 3
        while y < b[1] - 1:
            dr.line([(a[0] + 2, y), (b[0] - 2, y)], fill=(138, 160, 70, 255), width=2)
            y += 6

    # ---- місто: тераси, мури, сходи, будинки, фонтан, портал
    for t in world["terraces"]:
        a, b = px(t["x0"], t["z0"]), px(t["x1"], t["z1"])
        dr.rectangle([a, b], fill=(222, 208, 182, 90), outline=(120, 112, 100, 150), width=1)
    for w in world["walls"]:
        dr.line([px(*w["a"]), px(*w["b"])], fill=(110, 104, 98, 255), width=3)
    for s in world["stairs"]:
        a, b = np.array(s["a"], dtype=float), np.array(s["b"], dtype=float)
        d = b - a
        ln_ = float(np.hypot(*d))
        u = d / ln_
        lat = np.array([-u[1], u[0]])
        for i in range(8):
            c = a + d * (i + 0.5) / 8
            p0 = px(*(c + lat * s["w"] * 0.5))
            p1 = px(*(c - lat * s["w"] * 0.5))
            dr.line([p0, p1], fill=(240, 236, 226, 255), width=1)
    for h in world["houses"]:
        spec = h["spec"]
        blocks = spec["blocks"]
        main_b = blocks[0]
        ox = (main_b["x"] + main_b["w"] * 0.5) * 2.0
        oz = (main_b["z"] + main_b["d"] * 0.5) * 2.0
        yaw = math.radians(h["yaw"])
        roof = ROOF.get(spec.get("pal", {}).get("roof", "terracotta"), (200, 100, 68))
        for b in blocks:
            if b.get("roof") == "none":
                continue
            lcx = (b["x"] + b["w"] * 0.5) * 2.0 - ox
            lcz = (b["z"] + b["d"] * 0.5) * 2.0 - oz
            cx = h["pos"][0] + lcx * math.cos(yaw) + lcz * math.sin(yaw)
            cz = h["pos"][1] - lcx * math.sin(yaw) + lcz * math.cos(yaw)
            hx, hz = b["w"], b["d"]
            corners = []
            for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                lx, lz = sx * hx, sz * hz
                corners.append(px(cx + lx * math.cos(yaw) + lz * math.sin(yaw), cz - lx * math.sin(yaw) + lz * math.cos(yaw)))
            if b.get("roof") == "tower":
                dr.polygon(corners, fill=roof + (255,), outline=(70, 50, 40, 255))
                c = px(cx, cz)
                dr.ellipse([c[0] - 3, c[1] - 3, c[0] + 3, c[1] + 3], fill=(150, 150, 160, 255))
            else:
                dr.polygon(corners, fill=roof + (255,), outline=(74, 48, 36, 255))
                # гребінь: світла лінія вздовж довгої осі
                ridge_z = bool(b["d"] >= b["w"])
                if b.get("ridge") == "x":
                    ridge_z = False
                elif b.get("ridge") == "z":
                    ridge_z = True
                if ridge_z:
                    p0 = px(cx + (0 * math.cos(yaw) + (-hz) * math.sin(yaw)), cz - (0) + (-hz) * math.cos(yaw))
                    p1 = px(cx + (hz) * math.sin(yaw), cz + hz * math.cos(yaw))
                else:
                    p0 = px(cx - hx * math.cos(yaw), cz + hx * math.sin(yaw))
                    p1 = px(cx + hx * math.cos(yaw), cz - hx * math.sin(yaw))
                dr.line([p0, p1], fill=(255, 240, 220, 150), width=1)
    # ---- міський мур з вежами: темний контур, світлий камінь, зубці
    for w in world.get("town_wall", []):
        a, b = px(*w["a"]), px(*w["b"])
        dr.line([a, b], fill=(58, 50, 46, 255), width=9)
        dr.line([a, b], fill=(176, 168, 156, 255), width=5)
        length = math.hypot(b[0] - a[0], b[1] - a[1])
        for i in range(1, int(length // 9)):
            t = i * 9 / length
            cx, cy = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
            dr.rectangle([cx - 1.2, cy - 1.2, cx + 1.2, cy + 1.2], fill=(224, 216, 202, 255))
    for t in world.get("towers", []):
        c = px(t["x"], t["z"])
        r = 7.0 if t["kind"] == "gate" else 6.0
        dr.ellipse([c[0] - r, c[1] - r, c[0] + r, c[1] + r], fill=(188, 180, 168, 255), outline=(58, 50, 46, 255), width=2)
        dr.ellipse([c[0] - r * 0.45, c[1] - r * 0.45, c[0] + r * 0.45, c[1] + r * 0.45], fill=(170, 74, 56, 255))
    fx, fz = world["fountain"]["pos"][0], world["fountain"]["pos"][1]
    c = px(fx, fz)
    dr.ellipse([c[0] - 8, c[1] - 8, c[0] + 8, c[1] + 8], fill=(104, 170, 220, 255), outline=(240, 240, 236, 255), width=2)
    pp = px(world["portal"]["pos"][0], world["portal"]["pos"][1])
    dr.ellipse([pp[0] - 9, pp[1] - 9, pp[0] + 9, pp[1] + 9], outline=(150, 110, 220, 255), width=3)
    dr.ellipse([pp[0] - 4, pp[1] - 4, pp[0] + 4, pp[1] + 4], fill=(190, 150, 255, 255))

    # ---- значки місць (мальовані прямо на карті)
    pads = world["pads"]
    pad_pos = {}
    for p in pads:
        if isinstance(p, dict):
            pad_pos[p.get("id", "")] = (p["pos"][0], p["pos"][-1]) if "pos" in p else (p["x"], p["z"])
    draw_pois(dr, pad_pos, world)

    # ---- кінцева обробка: насиченість, пляма по краях, папір
    out = np.asarray(im.convert("RGB"), dtype=np.float32) / 255.0
    lum = (out * np.array([0.3, 0.59, 0.11])).sum(-1, keepdims=True)
    out = np.clip(lum + (out - lum) * 1.12, 0, 1)
    e = np.minimum(np.minimum(np.arange(N), N - 1 - np.arange(N))[None, :], np.minimum(np.arange(N), N - 1 - np.arange(N))[:, None])
    vig = 0.80 + 0.20 * smooth(0, 70, e.astype(np.float32))
    out *= vig[..., None]
    out *= (0.97 + 0.06 * noise(9, 300, 1))[..., None]
    final = Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), "RGB")
    os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
    final.save(OUT, optimize=True)
    print("карта світу:", os.path.abspath(OUT), final.size)


def tri(dr, c, w, h, fill, outline=(60, 40, 30, 255)):
    dr.polygon([(c[0], c[1] - h), (c[0] + w, c[1] + h * 0.5), (c[0] - w, c[1] + h * 0.5)], fill=fill, outline=outline)


def house(dr, c, w, h, roof=(190, 70, 56, 255), wall=(236, 220, 190, 255)):
    dr.rectangle([c[0] - w, c[1] - h * 0.2, c[0] + w, c[1] + h], fill=wall, outline=(70, 50, 40, 255))
    dr.polygon([(c[0] - w - 2, c[1] - h * 0.2), (c[0], c[1] - h * 1.2), (c[0] + w + 2, c[1] - h * 0.2)], fill=roof, outline=(70, 40, 34, 255))


def draw_pois(dr, pos, world):
    def at(name, dx=0.0, dz=0.0):
        p = pos.get(name)
        return None if p is None else px(p[0] + dx, p[1] + dz)

    if (c := at("farm")) is not None:
        house(dr, c, 9, 8, (176, 60, 50, 255))
        house(dr, (c[0] + 20, c[1] + 6), 6, 6, (150, 96, 60, 255))
    if (c := at("windmill")) is not None:
        dr.polygon([(c[0] - 5, c[1] + 8), (c[0] + 5, c[1] + 8), (c[0] + 3, c[1] - 6), (c[0] - 3, c[1] - 6)], fill=(240, 232, 212, 255), outline=(70, 50, 40, 255))
        for a in (0.6, 2.17, 3.74, 5.31):
            dr.line([(c[0], c[1] - 6), (c[0] + 13 * math.cos(a), c[1] - 6 + 13 * math.sin(a))], fill=(250, 244, 228, 255), width=3)
        dr.ellipse([c[0] - 2, c[1] - 8, c[0] + 2, c[1] - 4], fill=(120, 80, 50, 255))
    if (c := at("manor")) is not None:
        dr.rectangle([c[0] - 22, c[1] - 14, c[0] + 22, c[1] + 16], outline=(120, 112, 100, 255), width=2)
        house(dr, c, 12, 9, (84, 112, 170, 255), (238, 226, 200, 255))
    if (c := at("hunter")) is not None:
        house(dr, c, 6, 5, (120, 86, 60, 255))
    if (c := at("glade")) is not None:
        for k in range(7):
            a = k * math.tau / 7
            dr.ellipse([c[0] + 15 * math.cos(a) - 3, c[1] + 15 * math.sin(a) - 4, c[0] + 15 * math.cos(a) + 3, c[1] + 15 * math.sin(a) + 3], fill=(170, 170, 176, 255), outline=(70, 70, 80, 255))
        dr.ellipse([c[0] - 4, c[1] - 4, c[0] + 4, c[1] + 4], fill=(120, 200, 120, 255), outline=(40, 90, 50, 255))
    if (c := at("orc")) is not None:
        for dx, dz in ((-12, 4), (10, 6), (0, -10)):
            tri(dr, (c[0] + dx, c[1] + dz), 7, 8, (150, 70, 46, 255))
        dr.ellipse([c[0] - 3, c[1] - 1, c[0] + 3, c[1] + 5], fill=(255, 170, 40, 255))
    if (c := at("minegate")) is not None:
        dr.rectangle([c[0] - 8, c[1] - 6, c[0] + 8, c[1] + 8], fill=(120, 114, 108, 255), outline=(50, 46, 44, 255))
        dr.ellipse([c[0] - 5, c[1] - 4, c[0] + 5, c[1] + 10], fill=(26, 22, 24, 255))
    if (c := at("graveyard")) is not None:
        for dx, dz in ((-14, -6), (-5, 6), (5, -4), (14, 7), (-12, 10), (12, -12)):
            dr.line([(c[0] + dx, c[1] + dz - 5), (c[0] + dx, c[1] + dz + 4)], fill=(210, 210, 216, 255), width=2)
            dr.line([(c[0] + dx - 3, c[1] + dz - 2), (c[0] + dx + 3, c[1] + dz - 2)], fill=(210, 210, 216, 255), width=2)
        dr.rectangle([c[0] - 7, c[1] - 14, c[0] + 7, c[1] - 3], fill=(176, 176, 186, 255), outline=(60, 60, 70, 255))
    if (c := at("witch")) is not None:
        house(dr, c, 6, 5, (110, 70, 130, 255), (210, 190, 160, 255))
        dr.ellipse([c[0] + 10, c[1] + 2, c[0] + 17, c[1] + 9], fill=(90, 190, 90, 255), outline=(30, 70, 30, 255))
    if (c := at("bandits")) is not None:
        dr.rectangle([c[0] - 22, c[1] - 18, c[0] + 22, c[1] + 18], outline=(110, 76, 46, 255), width=3)
        tri(dr, (c[0] - 7, c[1] + 2), 7, 8, (170, 60, 50, 255))
        tri(dr, (c[0] + 8, c[1] - 2), 6, 7, (150, 90, 56, 255))
    if (c := at("pass")) is not None:
        dr.rectangle([c[0] - 18, c[1] - 8, c[0] - 8, c[1] + 10], fill=(150, 146, 140, 255), outline=(50, 46, 44, 255))
        dr.rectangle([c[0] + 8, c[1] - 8, c[0] + 18, c[1] + 10], fill=(150, 146, 140, 255), outline=(50, 46, 44, 255))
        dr.arc([c[0] - 9, c[1] - 6, c[0] + 9, c[1] + 12], 180, 360, fill=(50, 46, 44, 255), width=3)
    if (c := at("den")) is not None:
        dr.ellipse([c[0] - 9, c[1] - 6, c[0] + 9, c[1] + 7], fill=(40, 32, 34, 255), outline=(90, 80, 74, 255), width=2)
    if (c := at("crossroads")) is not None:
        dr.line([(c[0], c[1] - 8), (c[0], c[1] + 6)], fill=(110, 76, 46, 255), width=3)
        dr.rectangle([c[0] - 7, c[1] - 8, c[0] + 7, c[1] - 3], fill=(196, 150, 90, 255), outline=(80, 56, 36, 255))
    if (c := at("outpost")) is not None:
        dr.rectangle([c[0] - 8, c[1] - 8, c[0] + 8, c[1] + 8], fill=(160, 156, 150, 255), outline=(60, 56, 54, 255), width=2)
        dr.rectangle([c[0] - 3, c[1] - 3, c[0] + 3, c[1] + 3], fill=(96, 120, 92, 255))
    # каменярня: темна яма
    q = None
    for z in world["zones"]:
        if z["id"] == "quarry":
            q = px(z["x"], z["z"])
    if q is not None:
        dr.ellipse([q[0] - 22, q[1] - 14, q[0] + 22, q[1] + 14], outline=(88, 80, 74, 255), width=3)


if __name__ == "__main__":
    main()
