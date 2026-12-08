# -*- coding: utf-8 -*-
"""ГЕНЕРАТОР СВІТУ «Долина Прихистку».
python gen_world.py <вихідна тека>
Виходи (у вихідній теці):
  height.f32     — висоти 513x513 (float32, рядок = z від -256, стовпець = x від -256), 1 м
  control.png    — карта ґрунту 1024x1024 RGBA: R земля/шлях, G скеля, B бруківка, A сніг
  tint.f32       — множник кольору вершин 513x513 (тінь лісу, плями)
  placements.json — об'єкти за видами, поки без Godot-специфіки
  world.json     — будинки, сходи, мури, жителі, дороги, зони
Усе детерміноване (seed)."""
import json, math, os, sys
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import world_layout as L
from worldgen_lib import *

OUT = sys.argv[1] if len(sys.argv) > 1 else "D:/RuneHorde_work/world_gen"
os.makedirs(OUT, exist_ok=True)


# ------------------------------------------------------------------ РЕЛЬЄФ
# Майданчики POI: id, x, z, радіус рівної площадки, розмиття
PADS = [
    ("farm", -102, 96, 20, 12), ("manor", 108, 52, 20, 12), ("hunter", -66, -2, 9, 8),
    ("glade", -118, -78, 13, 10), ("orc", 150, -100, 15, 10), ("minegate", 138, -122, 8, 8),
    ("graveyard", 8, -108, 20, 12), ("witch", 118, 150, 9, 8), ("bandits", -194, 30, 20, 12),
    ("pass", 0, -190, 14, 14), ("den", -158, -108, 11, 8), ("crossroads", 75, 59, 7, 7),
    ("windmill", -80, 112, 8, 8), ("outpost", 2, 205, 13, 10),
]


def pads_protect():
    """1 — поруч із точкою інтересу (там гори приглушені), 0 — далеко."""
    prot = np.zeros_like(X)
    for pid, x, z, r, f in PADS:
        d = np.hypot(X - x, Z - z)
        prot = np.maximum(prot, 1.0 - smoothstep(r * 1.1, r * 1.1 + 55.0, d))
    return prot


def natural_height():
    r = np.sqrt((X / 236.0) ** 2 + (Z / 236.0) ** 2)
    rn = r * (1.0 + 0.12 * fbm(3, 150, 2))
    rim = smoothstep(0.72, 1.05, rn)
    rolling = 7.5 * fbm(1, 110, 4, 0.5) + 1.3 * fbm(2, 26, 3)
    # біля міста спокійніше, у лісі й за містом — жвавіше
    calm = 1.0 - 0.7 * (1.0 - smoothstep(30, 110, np.hypot(X, Z - 70)))
    h = rolling * calm
    ridge = 0.65 * ridged(5, 190, 3) + 0.35 * ridged(7, 85, 3)
    prot = pads_protect()
    mount = 46.0 * rim ** 1.35 * (0.4 + 0.6 * ridge)
    north = smoothstep(-130, -245, Z) * 30.0 * (0.4 + 0.6 * ridged(6, 120, 3))
    h = h + (mount + north) * (1.0 - 0.9 * prot)
    # м'яке обмеження верхівок
    h = np.where(h > 55.0, 55.0 + (h - 55.0) * 0.45, h)
    # широкий пагорб під містом (тераси сидять у ньому)
    h = h + 9.4 * np.exp(-((X / 64.0) ** 2 + ((Z - 8.0) / 80.0) ** 2))
    # лісисті пагорби на північному заході
    h = h + 6.0 * np.exp(-(((X + 105) / 70.0) ** 2 + ((Z + 55) / 60.0) ** 2)) * (0.6 + 0.4 * fbm(8, 40, 3))
    # пологі горби на лугах
    h = h + 3.5 * np.exp(-(((X - 40) / 40.0) ** 2 + ((Z - 150) / 28.0) ** 2))
    h = h + 4.5 * np.exp(-(((X + 70) / 36.0) ** 2 + ((Z - 40) / 30.0) ** 2))
    return h.astype(np.float32)


def apply_terraces(H):
    """Тераса — плоский прямокутник; назовні висота плавно (або круто, RISER) переходить у навколишню.
    Профіль — добуток двох одновимірних спадів (по x і по z), тому уступ-мур не «тече» за кут."""
    for tid, x0, z0, x1, z1, y, feather in L.TERRACES:
        fn, fe, fs, fw = feather if isinstance(feather, (tuple, list)) else (feather,) * 4
        ox = np.maximum(np.maximum(x0 - X, X - x1), 0.0)
        oz = np.maximum(np.maximum(z0 - Z, Z - z1), 0.0)
        fx = np.where(X < x0, fw, fe)
        fz = np.where(Z < z0, fn, fs)
        mask = (1.0 - smoothstep(0.0, fx, ox)) * (1.0 - smoothstep(0.0, fz, oz))
        H = H * (1 - mask) + y * mask
    return H


def apply_stairs(H):
    for sid, a, b, w, ya, yb in L.STAIRS:
        ax, az = a
        bx, bz = b
        dx, dz = bx - ax, bz - az
        ln = math.hypot(dx, dz)
        ux, uz = dx / ln, dz / ln
        t = ((X - ax) * ux + (Z - az) * uz) / ln
        lat = np.abs(-(X - ax) * uz + (Z - az) * ux)
        inside = (t >= -0.001) & (t <= 1.001)
        mask = np.where(inside, 1.0 - smoothstep(w * 0.5 - 0.2, w * 0.5 + 0.7, lat), 0.0)
        ramp = ya + (yb - ya) * np.clip(t, 0, 1)
        H = H * (1 - mask) + ramp * mask
    return H


def apply_dais(H):
    """Кругле узвишшя під порталом: рівний верх і похилий схил, по якому йдуть сходинки."""
    x, z, r_top, r_base, rise = L.DAIS
    d = np.hypot(X - x, Z - z)
    ramp = 1.0 - np.clip((d - r_top) / (r_base - r_top), 0.0, 1.0)
    return H + ramp * rise


def road_profile(H, poly, window=14.0):
    """Висоти вздовж дороги: природні, згладжені рухомим середнім."""
    pts = resample(poly, 2.0)
    hs = np.array([float(sample(H, x, z)) for x, z in pts])
    k = max(int(window / 2.0), 1)
    sm = np.convolve(np.pad(hs, (k, k), mode="edge"), np.ones(2 * k + 1) / (2 * k + 1), mode="valid")
    # обмеження ухилу ~ 0.28
    for i in range(1, len(sm)):
        sm[i] = np.clip(sm[i], sm[i - 1] - 0.56, sm[i - 1] + 0.56)
    for i in range(len(sm) - 2, -1, -1):
        sm[i] = np.clip(sm[i], sm[i + 1] - 0.56, sm[i + 1] + 0.56)
    return pts, sm


ROAD_FEATHER = {"south": 9.0, "east": 8.0, "west": 8.0, "north": 16.0, "ne_road": 9.0}


def apply_roads(H):
    for rid, width, pts, style in L.ROADS:
        poly = catmull(pts, 10)
        rp, hp = road_profile(H, poly)
        feather = ROAD_FEATHER.get(rid, 5.0)
        mask, idx, dist = raster_polyline(rp, width, feather)
        i0 = np.clip(np.floor(idx).astype(int), 0, len(hp) - 1)
        i1 = np.clip(i0 + 1, 0, len(hp) - 1)
        f = idx - np.floor(idx)
        target = hp[i0] * (1 - f) + hp[i1] * f
        # дорога — плоска вздовж ширини, береги м'яко підтягуються
        H = H * (1 - mask) + target * mask
    return H


def apply_pads(H):
    for pid, x, z, r, f in PADS:
        d = np.hypot(X - x, Z - z)
        inner = d < r
        target = float(np.mean(H[inner])) if np.any(inner) else float(sample(H, x, z))
        feather = max(f, r * 1.5)
        mask = 1.0 - smoothstep(r, r + feather, d)
        H = H * (1 - mask) + target * mask
    return H


def apply_features(H):
    """Каменярня (ступінчата яма), болото (низина), озерце-мочар."""
    # каменярня: ступінчата яма
    d = np.hypot((X - 120.0) / 22.0, (Z + 78.0) / 16.0)
    depth = 1.0 - smoothstep(0.35, 1.0, d)
    stepped = np.floor(depth * 3.0 + 0.2) / 3.0
    pit = (0.6 * depth + 0.4 * stepped) * -7.5
    H = H + pit * (d < 1.0)
    # болото: тиха низина зі смужками
    dd = np.hypot(X - 125.0, Z - 155.0)
    low = (1.0 - smoothstep(25, 60, dd))
    H = H * (1 - 0.8 * low) + (0.35 + 0.35 * fbm(11, 14, 2)) * 0.8 * low
    return H


# ------------------------------------------------------------------ КАРТА ҐРУНТУ
CS = 1024                       # розмір карти ґрунту, текселів
TEXEL = SIZE / CS               # 0.5 м
cx = (np.arange(CS) + 0.5) * TEXEL - HALF
CX, CZ = np.meshgrid(cx, cx)


def rect_soft(x0, z0, x1, z1, soft=0.6, wobble=None):
    sd = sd_rect(CX, CZ, x0, z0, x1, z1)
    if wobble is not None:
        sd = sd + wobble
    return 1.0 - smoothstep(-soft, soft, sd)


def slope_tan(H):
    gz, gx = np.gradient(H, 1.0)
    return np.sqrt(gx * gx + gz * gz)


def upscale(a, size):
    im = Image.fromarray(a.astype(np.float32), mode="F").resize((size, size), Image.BICUBIC)
    return np.asarray(im, dtype=np.float32)


def build_control(H):
    tan1 = slope_tan(H)
    tan = upscale(tan1, CS)
    Hc = upscale(H, CS)
    wob = 0.35 * upscale(fbm(21, 6, 2), CS) + 0.18 * upscale(fbm(22, 2.2, 2), CS)
    dirt = np.zeros((CS, CS), dtype=np.float32)
    cobble = np.zeros((CS, CS), dtype=np.float32)
    rock = np.zeros((CS, CS), dtype=np.float32)
    # дороги
    for rid, width, pts, style in L.ROADS:
        poly = resample(catmull(pts, 10), 1.5)
        m, _, _ = raster_polyline(poly, width, 1.4, coords=(CX, CZ))
        # край дороги розмитий шумом
        edge = np.clip(m + wob * 0.9 * (m > 0.02) * (m < 0.98), 0, 1)
        dirt = np.maximum(dirt, edge * (0.85 if style == "trail" else 1.0))
    # бруківка міста: прямокутники вулиць і круглі площі (рівні краї, лише ледь нерівні)
    for rect in L.COBBLE_RECTS:
        cobble = np.maximum(cobble, rect_soft(*rect, soft=0.4, wobble=wob * 0.35))
    for x, z, r in L.COBBLE_DISCS:
        d = np.hypot(CX - x, CZ - z) + wob * 0.35
        cobble = np.maximum(cobble, 1.0 - smoothstep(r - 0.4, r + 0.4, d))
    # майданчики: витоптана земля плямами
    for pid, x, z, r, f in PADS:
        d = np.hypot(CX - x, CZ - z)
        patch = 1.0 - smoothstep(r * 0.55, r * 0.85, d + wob * 2.0)
        dirt = np.maximum(dirt, patch * 0.65)
    # поля ферми: ґрунт під ріллею
    for (x0, z0, x1, z1) in FIELDS:
        dirt = np.maximum(dirt, rect_soft(x0, z0, x1, z1, soft=0.5, wobble=wob * 0.5) * 0.92)
    # цвинтар і табори: голіша земля
    # скеля: круті схили, високі місця, дно каменярні
    rock_slope = smoothstep(0.55, 0.95, tan)
    rock_high = smoothstep(34.0, 52.0, Hc + wob * 6.0) * 0.8
    qd = np.hypot((CX - 120.0) / 24.0, (CZ + 78.0) / 18.0)
    rock_q = (1.0 - smoothstep(0.55, 1.0, qd)) * 0.9
    rock = np.maximum(np.maximum(rock_slope, rock_high), rock_q)
    # у місті скеля й земля під бруківкою не потрібні
    # сніг
    snow = smoothstep(46.0, 60.0, Hc + wob * 8.0) * (1.0 - smoothstep(0.7, 1.1, tan))
    dirt = dirt * (1 - cobble)
    ctrl = np.stack([dirt, rock, cobble, snow], -1)
    return (np.clip(ctrl, 0, 1) * 255 + 0.5).astype(np.uint8)


FIELDS = [
    (-122, 72, -108, 90), (-127, 104, -114, 124), (-98, 116, -78, 132), (-84, 70, -70, 86),
]
# що росте на кожному полі FIELDS і напрям рядків ("x" — рядки вздовж осі X)
CROPS = [("wheat", "x"), ("cabbage", "z"), ("wheat", "x"), ("pumpkin", "z")]


# ------------------------------------------------------------------ КОЛІР ЗЕМЛІ (tint) І ЛІС
_ZWARP = fbm(61, 55, 3)


def zone_weight(zid, soft=0.35):
    for z in L.ZONES:
        if z[0] == zid:
            d = np.hypot(X - z[1], Z - z[2]) + 16.0 * _ZWARP
            return 1.0 - smoothstep(z[3] * (1.0 - soft), z[3] * (1.0 + soft * 0.4), d)
    return np.zeros_like(X)


def forest_field(H):
    """0..1: щільність лісу. Ліс шепотіння + плями на пагорбах і схилах гір, без міста, доріг, майданчиків."""
    base = (vnoise(41, 62, 0.4) * 0.65 + vnoise(42, 28, 1.1) * 0.35)
    patches = smoothstep(0.50, 0.66, base)
    forest = np.maximum(zone_weight("forest", 0.3) * 0.95, patches * 0.8)
    forest = np.maximum(forest, zone_weight("graveyard", 0.2) * 0.25)
    # передгір'я: ялини на схилах рами
    r = np.sqrt((X / 236.0) ** 2 + (Z / 236.0) ** 2)
    foothill = smoothstep(0.62, 0.78, r) * (1.0 - smoothstep(0.96, 1.1, r)) * smoothstep(0.35, 0.55, vnoise(43, 40, 0.8))
    forest = np.maximum(forest, foothill * 0.9)
    # без лісу: місто, поля ферми, луки біля міста, майданчики, дороги, висока скеля, сніг, болото
    town = 1.0 - smoothstep(82.0, 104.0, np.hypot(X * 1.08, (Z - 47.0) * 0.92) + 8.0 * _ZWARP)
    forest = forest * (1.0 - town)
    forest = forest * (1.0 - zone_weight("farm", 0.1) * 0.9) * (1.0 - zone_weight("manor", 0.1) * 0.85)
    forest = forest * (1.0 - zone_weight("meadow", 0.2) * 0.7) * (1.0 - zone_weight("swamp", 0.1) * 0.5)
    for pid, x, z, r2, f in PADS:
        d = np.hypot(X - x, Z - z) + 4.0 * _ZWARP
        forest = forest * (smoothstep(r2 * 0.8, r2 * 1.3, d))
    for rid, width, pts, style in L.ROADS:
        poly = resample(catmull(pts, 10), 2.0)
        m, _, _ = raster_polyline(poly, width + 5.0, 4.0)
        forest = forest * (1.0 - m)
    tan = slope_tan(H)
    forest = forest * (1.0 - smoothstep(0.55, 0.85, tan)) * (1.0 - smoothstep(38.0, 52.0, H))
    return forest.astype(np.float32)


def build_tint(H, forest):
    """Множник кольору землі 512x512 (0.5 = без змін): ліс темніший, луки теплі, болото каламутне."""
    mid = np.ones(X.shape + (3,), dtype=np.float32) * 0.5
    noise = (vnoise(51, 16, 0.3) - 0.5) * 0.10 + (vnoise(52, 5, 1.2) - 0.5) * 0.05
    t = mid + noise[..., None]
    meadow = zone_weight("meadow", 0.4) + zone_weight("farm", 0.4) * 0.8 + zone_weight("manor", 0.4) * 0.8
    meadow = np.clip(meadow, 0, 1)
    t = t + meadow[..., None] * np.array([0.05, 0.03, -0.05], dtype=np.float32)
    t = t - forest[..., None] * np.array([0.14, 0.07, 0.15], dtype=np.float32)
    sw = zone_weight("swamp", 0.35)
    t = t + sw[..., None] * np.array([-0.07, -0.03, -0.10], dtype=np.float32)
    gy = zone_weight("graveyard", 0.3)
    t = t + gy[..., None] * np.array([-0.06, -0.05, -0.02], dtype=np.float32)
    # сухіші плями на пагорбах
    dry = smoothstep(0.62, 0.78, vnoise(53, 34, 0.9)) * (1.0 - forest)
    t = t + dry[..., None] * np.array([0.07, 0.02, -0.07], dtype=np.float32)
    return (np.clip(t, 0, 1) * 255 + 0.5).astype(np.uint8)


def export_world_json(H):
    def gy(x, z):
        return round(float(sample(H, x, z)), 3)

    data = {
        "size": SIZE, "half": HALF, "grid": NS,
        "terraces": [dict(id=t[0], x0=t[1], z0=t[2], x1=t[3], z1=t[4], y=t[5]) for t in L.TERRACES],
        "stairs": [dict(id=s[0], a=list(s[1]), b=list(s[2]), w=s[3], ya=s[4], yb=s[5]) for s in L.STAIRS],
        "walls": [dict(id=w[0], a=[w[1], w[2]], b=[w[3], w[4]], n=[w[5], w[6]]) for w in L.WALLS],
        "houses": [dict(name=h[0], pos=list(h[1]), yaw=h[2], spec=h[3], y=gy(*h[1])) for h in L.HOUSES],
        "fountain": dict(pos=list(L.FOUNTAIN), r=L.FOUNTAIN_R, y=gy(*L.FOUNTAIN)),
        "portal": dict(pos=list(L.PORTAL), y=gy(*L.PORTAL)),
        "spawn": dict(pos=list(L.SPAWN), y=gy(*L.SPAWN)),
        "home_chest": dict(pos=list(L.HOME_CHEST), y=gy(*L.HOME_CHEST)),
        "npcs": [dict(id=k, pos=[v[0], v[1]], yaw=v[2], y=gy(v[0], v[1])) for k, v in L.NPCS.items()],
        "safe_rects": [list(r) for r in L.SAFE_RECTS],
        "roads": [dict(id=r[0], width=r[1], style=r[3], pts=[list(p) for p in resample(catmull(r[2], 10), 3.0)]) for r in L.ROADS],
        "zones": [dict(id=z[0], x=z[1], z=z[2], r=z[3], name=z[4], lv0=z[5], lv1=z[6]) for z in L.ZONES],
        "pads": [dict(id=p[0], x=p[1], z=p[2], r=p[3], y=gy(p[1], p[2])) for p in PADS],
        "fields": [list(f) for f in FIELDS],
        "town_props": {
            "anvil": list(L.ANVIL), "cauldron": list(L.CAULDRON), "camp_fire": list(L.CAMP_FIRE),
            "tavern_tables": [list(t) for t in L.TAVERN_TABLES], "well": list(L.WELL), "lamps": [list(l) for l in L.LAMPS],
        },
        "dais": dict(zip(("x", "z", "r_top", "r_base", "rise"), L.DAIS)),
        "town_wall": [dict(a=[w[0], w[1]], b=[w[2], w[3]]) for w in L.TOWN_WALL],
        "towers": [dict(x=t[0], z=t[1], kind=t[2]) for t in L.TOWERS],
        "gates": [dict(id=g[0], x=g[1], z=g[2], axis=g[3]) for g in L.GATES],
        "stalls": [dict(x=s[0], z=s[1], yaw=s[2], color=s[3], goods=s[4]) for s in L.STALLS],
        "halls": [dict(id=k, x=v[0], z=v[1], w=v[2], d=v[3], y=gy(v[0], v[1])) for k, v in L.HALLS.items()],
    }
    with open(os.path.join(OUT, "world.json"), "w", encoding="utf-8") as fh:
        json.dump(data, fh, ensure_ascii=False, indent=1)
    export_layout_gd(H)


def export_layout_gd(H):
    """Те, що потрібне грі під час роботи: станції жителів, портал, місце появи, зони, безпечні прямокутники."""
    def v3(x, z):
        return [round(x, 3), round(float(sample(H, x, z)), 3), round(z, 3)]

    d = {
        "spawn": v3(*L.SPAWN),
        "portal": v3(*L.PORTAL),
        "home_chest": v3(*L.HOME_CHEST),
        "fountain": v3(*L.FOUNTAIN),
        "anvil": v3(*L.ANVIL),
        "cauldron": v3(*L.CAULDRON),
        "camp_fire": v3(*L.CAMP_FIRE),
        "npcs": {k: {"pos": v3(v[0], v[1]), "yaw": v[2]} for k, v in L.NPCS.items()},
        "safe_rects": [list(r) for r in L.SAFE_RECTS],
        "folk_walks": [[v3(x, z) for x, z in walk] for walk in L.FOLK_WALKS],
        "folk_spots": [dict(pos=v3(s[0], s[1]), yaw=s[2], what=s[3]) for s in L.FOLK_SPOTS],
        "guard_posts": [dict(pos=v3(g[0], g[1]), yaw=g[2]) for g in L.GUARD_POSTS],
        "stations": [dict(id=s[0], pos=v3(s[1], s[2]), label=s[3], action=s[4]) for s in L.STATIONS],
        "zones": [dict(id=z[0], x=z[1], z=z[2], r=z[3], name=z[4], lv0=z[5], lv1=z[6]) for z in L.ZONES],
        "pads": {p[0]: v3(p[1], p[2]) for p in PADS},
        "pad_r": {p[0]: p[3] for p in PADS},
    }
    text = "# АВТОМАТИЧНО: dev_scripts/world/gen_world.py (export_layout_gd). Не правити руками.\n"
    text += "class_name WorldLayoutData\nextends RefCounted\n\n"
    text += "const DATA := " + json.dumps(d, ensure_ascii=False, indent=1) + "\n"
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "scripts", "world", "world_layout_data.gd")
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(text)


# ------------------------------------------------------------------ ГОЛОВНА
def main():
    print("рельєф...")
    H = natural_height()
    H = apply_features(H)
    H = apply_roads(H)
    H = apply_pads(H)
    H = apply_terraces(H)
    H = apply_stairs(H)
    H = apply_dais(H)
    H = H.astype(np.float32)
    H.tofile(os.path.join(OUT, "height.f32"))
    np.save(os.path.join(OUT, "height.npy"), H)
    print("висоти: min %.1f max %.1f" % (H.min(), H.max()))
    print("карта ґрунту...")
    ctrl = build_control(H)
    Image.fromarray(ctrl, "RGBA").save(os.path.join(OUT, "control.png"))
    forest = forest_field(H)
    np.save(os.path.join(OUT, "forest.npy"), forest)
    tint = build_tint(H, forest)
    Image.fromarray(tint, "RGB").save(os.path.join(OUT, "tint.png"))
    export_world_json(H)
    hn = (np.clip((H + 2) / 60.0, 0, 1) * 255).astype(np.uint8)
    Image.fromarray(hn).resize((1024, 1024)).save(os.path.join(OUT, "height_preview.png"))
    fn = (forest * 255).astype(np.uint8)
    Image.fromarray(fn).resize((1024, 1024)).save(os.path.join(OUT, "forest_preview.png"))
    print("готово")


if __name__ == "__main__":
    main()
