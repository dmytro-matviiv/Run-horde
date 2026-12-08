# -*- coding: utf-8 -*-
"""РОЗСТАНОВКА РОСЛИННОСТІ відкритого світу: дерева, кущі, каміння, квіти, трава → veg.json (+ veg_preview.png).
python gen_veg.py [тека world_gen]      (спершу gen_world.py: потрібні height.f32, forest.npy, control.png, world.json)
Детерміновано (seed). Види й їх параметри — у veg_species.py; зону, схил, дорогу й майданчики враховано тут,
а перевірку «не в будинку / не в реквізиті» робить Godot-фаза (veg_phase.gd) на готових даних міста."""
import json, math, os, sys
import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import world_layout as L
import worldgen_lib as W
from worldgen_lib import X, Z, SIZE, HALF, smoothstep, vnoise, raster_polyline, resample, catmull, sd_rect, sample
import gen_world as G
from veg_species import SPECIES

OUT = G.OUT
RNG = np.random.default_rng(20261206)
EDGE = 5.0


def load():
    H = np.fromfile(os.path.join(OUT, "height.f32"), dtype=np.float32).reshape(W.NS, W.NS)
    forest = np.load(os.path.join(OUT, "forest.npy"))
    ctrl = np.asarray(Image.open(os.path.join(OUT, "control.png")), dtype=np.float32) / 255.0
    world = json.load(open(os.path.join(OUT, "world.json"), encoding="utf-8"))
    return H, forest, ctrl, world


H, FOREST, CTRL, WORLD = load()
TAN = G.slope_tan(H)
ZW = {z[0]: G.zone_weight(z[0]) for z in L.ZONES}


def at(a, x, z):
    return sample(a, x, z)


def ctrl_at(ch, x, z):
    """Карта ґрунту (1024², 0.5 м): канал ch у точках."""
    i = np.clip(((np.asarray(x) + HALF) * 2.0).astype(int), 0, 1023)
    j = np.clip(((np.asarray(z) + HALF) * 2.0).astype(int), 0, 1023)
    return CTRL[j, i, ch]


# ------------------------------------------------------------------ маски «нічого не росте»
def road_mask(extra):
    m = np.zeros_like(X)
    for rid, width, pts, style in L.ROADS:
        poly = resample(catmull(pts, 10), 2.0)
        mm, _, _ = raster_polyline(poly, width + extra, 2.0)
        m = np.maximum(m, mm)
    return m


ROAD_WIDE = road_mask(7.0)      # для дерев: 3.5 м від краю
ROAD_MID = road_mask(3.0)       # для кущів і каміння
ROAD_NARROW = road_mask(0.6)    # для трави й квітів


def town_mask(margin):
    d = np.full_like(X, 1e9)
    for r in L.SAFE_RECTS:
        d = np.minimum(d, sd_rect(X, Z, *r))
    return 1.0 - smoothstep(margin - 1.5, margin, d)


TOWN_TREES = town_mask(8.0)
TOWN_LOW = town_mask(1.0)


def pads_mask(extra):
    m = np.zeros_like(X)
    for pid, x, z, r, f in G.PADS:
        d = np.hypot(X - x, Z - z)
        m = np.maximum(m, 1.0 - smoothstep(r + extra - 2.0, r + extra, d))
    return m


PADS_TREE = pads_mask(2.5)
PADS_LOW = pads_mask(0.0)


def fields_mask(extra):
    m = np.zeros_like(X)
    for (x0, z0, x1, z1) in G.FIELDS:
        d = sd_rect(X, Z, x0, z0, x1, z1)
        m = np.maximum(m, 1.0 - smoothstep(extra - 1.0, extra, d))
    return m


FIELDS_M = fields_mask(3.0)

MEADOWISH = np.clip(ZW["meadow"] + ZW["farm"] * 0.8 + ZW["manor"] * 0.8 + 0.18 * (1.0 - FOREST) * (1.0 - TOWN_TREES), 0, 1)
NOISE_A = vnoise(81, 23, 0.7)
NOISE_B = vnoise(82, 9, 1.9)
NOISE_C = vnoise(83, 47, 0.2)


# ------------------------------------------------------------------ допоміжне
def grid_points(spacing, jitter=0.8):
    pts = W.poisson_grid(RNG, -HALF + EDGE, -HALF + EDGE, HALF - EDGE, HALF - EDGE, spacing, jitter)
    return np.array(pts, dtype=np.float64)


def keep(pts, prob):
    return pts[RNG.random(len(pts)) < np.clip(prob, 0.0, 1.0)]


def pick(n, names, weights):
    w = np.array(weights, dtype=np.float64)
    w = w / w.sum()
    return RNG.choice(len(names), size=n, p=w)


def mk(pts, names_idx, names, scale_range, extra_scale=None):
    """Записи [x, z, yaw, scale, нахил x°, нахил z°] за видами."""
    result = {}
    for k, name in enumerate(names):
        sel = pts[names_idx == k]
        if len(sel) == 0:
            continue
        sp = SPECIES[name]
        lo, hi = sp["scale"]
        rows = []
        for x, z in sel:
            s = RNG.uniform(lo, hi)
            if extra_scale is not None:
                s *= extra_scale(x, z)
            tilt = sp.get("tilt", 0.0)
            rows.append([round(float(x), 2), round(float(z), 2), round(float(RNG.uniform(0, math.tau)), 3), round(float(s), 3),
                         round(float(RNG.uniform(-tilt, tilt)), 1), round(float(RNG.uniform(-tilt, tilt)), 1)])
        result.setdefault(name, []).extend(rows)
    return result


INST = {}


def add(res):
    for k, rows in res.items():
        INST.setdefault(k, []).extend(rows)


# ------------------------------------------------------------------ дерева
def tree_ok(x, z):
    """Де взагалі можна дереву: схил, висота, дорога, місто, майданчики, поля."""
    slope = smoothstep(0.62, 0.40, at(TAN, x, z))
    high = 1.0 - smoothstep(38.0, 50.0, at(H, x, z))
    free = (1.0 - at(ROAD_WIDE, x, z)) * (1.0 - at(TOWN_TREES, x, z)) * (1.0 - at(PADS_TREE, x, z)) * (1.0 - at(FIELDS_M, x, z))
    cob = 1.0 - smoothstep(0.1, 0.4, ctrl_at(2, x, z))
    return slope * high * free * cob


def forest_trees():
    pts = grid_points(6.4, 0.66)
    x, z = pts[:, 0], pts[:, 1]
    dens = at(FOREST, x, z) ** 0.85
    pts = keep(pts, dens * 1.15 * tree_ok(x, z))
    x, z = pts[:, 0], pts[:, 1]
    alt = at(H, x, z)
    pine_p = np.clip(0.30 + 0.5 * smoothstep(8.0, 30.0, alt) + 0.35 * at(ZW["forest"], x, z) + 0.4 * at(ZW["pass"], x, z), 0.0, 0.92)
    dead_p = np.clip(0.85 * at(ZW["graveyard"], x, z) + 0.30 * at(ZW["swamp"], x, z) + 0.12 * at(ZW["quarry"], x, z), 0, 0.9)
    twist_p = np.clip(0.10 * at(ZW["swamp"], x, z) + 0.08 * at(ZW["graveyard"], x, z), 0, 0.3)
    names = ["pine5", "pine4", "pine2", "pine1", "oak4", "oak5", "oak3", "dead1", "dead3", "dead2", "twist2", "twist3"]
    base = np.array([0.34, 0.22, 0.24, 0.20, 0.38, 0.34, 0.28, 0.35, 0.40, 0.25, 0.5, 0.5])
    idx = np.zeros(len(pts), dtype=int)
    for i in range(len(pts)):
        r = RNG.random()
        if r < dead_p[i]:
            idx[i] = pick(1, names[7:10], base[7:10])[0] + 7
        elif r < dead_p[i] + twist_p[i]:
            idx[i] = pick(1, names[10:12], base[10:12])[0] + 10
        elif RNG.random() < pine_p[i]:
            idx[i] = pick(1, names[0:4], base[0:4])[0]
        else:
            idx[i] = pick(1, names[4:7], base[4:7])[0] + 4
    add(mk(pts, idx, names, None))


def scatter_trees():
    """Поодинокі дерева на луках, біля ферми й маєтку, по пагорбах: ледь помітні, але світ не голий."""
    pts = grid_points(13.0, 0.85)
    x, z = pts[:, 0], pts[:, 1]
    meadow = at(MEADOWISH, x, z)
    forest = at(FOREST, x, z)
    prob = (0.07 + 0.34 * meadow) * (1.0 - forest) * (0.5 + NOISE_A[(np.clip(z + HALF, 0, 512)).astype(int), (np.clip(x + HALF, 0, 512)).astype(int)])
    pts = keep(pts, prob * tree_ok(x, z) * 1.4)
    names = ["oak4", "oak5", "oak3", "pine5"]
    idx = pick(len(pts), names, [0.38, 0.32, 0.2, 0.1])
    add(mk(pts, idx, names, None))


def special_trees():
    """Мертві дерева й покручені: цвинтар, болото, каменярня; рідкі «пам'ятні» дерева."""
    pts = grid_points(9.0, 0.8)
    x, z = pts[:, 0], pts[:, 1]
    prob = 0.55 * at(ZW["graveyard"], x, z) + 0.30 * at(ZW["swamp"], x, z) + 0.12 * at(ZW["quarry"], x, z) + 0.05 * at(ZW["pass"], x, z)
    pts = keep(pts, prob * tree_ok(x, z))
    names = ["dead1", "dead3", "dead2", "twist2", "twist3"]
    x, z = pts[:, 0], pts[:, 1]
    tw = 0.15 * at(ZW["swamp"], x, z) + 0.08 * at(ZW["graveyard"], x, z)
    idx = np.array([pick(1, names[3:5], [1, 1])[0] + 3 if RNG.random() < tw[i] else pick(1, names[0:3], [0.35, 0.4, 0.25])[0] for i in range(len(pts))])
    add(mk(pts, idx, names, None))


# ------------------------------------------------------------------ каміння, кущі, квіти, трава
def rocks():
    pts = grid_points(8.5, 0.85)
    x, z = pts[:, 0], pts[:, 1]
    tan = at(TAN, x, z)
    prob = (0.05 + 0.65 * smoothstep(0.28, 0.75, tan) + 0.55 * at(ZW["quarry"], x, z) + 0.30 * at(ZW["pass"], x, z)
            + 0.15 * smoothstep(20.0, 42.0, at(H, x, z)) + 0.08 * at(ZW["bandits"], x, z) + 0.06 * at(ZW["forest"], x, z))
    free = (1.0 - at(ROAD_MID, x, z)) * (1.0 - at(TOWN_TREES, x, z)) * (1.0 - at(PADS_TREE, x, z)) * (1.0 - at(FIELDS_M, x, z))
    free = free * (1.0 - smoothstep(0.1, 0.4, ctrl_at(2, x, z)))
    pts = keep(pts, prob * free)
    names = ["rock1", "rock2", "rock3"]
    idx = pick(len(pts), names, [1, 1, 1])
    q = at(ZW["quarry"], pts[:, 0], pts[:, 1])

    def extra(x_, z_):
        return 0.55 + 1.9 * RNG.random() ** 2.2 + 0.9 * float(at(ZW["quarry"], x_, z_))
    add(mk(pts, idx, names, None, extra_scale=extra))


def bushes():
    pts = grid_points(5.2, 0.85)
    x, z = pts[:, 0], pts[:, 1]
    prob = 0.05 + 0.26 * at(FOREST, x, z) + 0.2 * at(MEADOWISH, x, z) * (0.4 + NOISE_B[(np.clip(z + HALF, 0, 512)).astype(int), (np.clip(x + HALF, 0, 512)).astype(int)])
    free = (1.0 - at(ROAD_MID, x, z)) * (1.0 - at(TOWN_TREES, x, z)) * (1.0 - at(PADS_TREE, x, z)) * (1.0 - at(FIELDS_M, x, z))
    free = free * smoothstep(0.6, 0.35, at(TAN, x, z)) * (1.0 - smoothstep(0.1, 0.4, ctrl_at(2, x, z))) * (1.0 - smoothstep(0.3, 0.6, ctrl_at(1, x, z)))
    pts = keep(pts, prob * free * (1.0 - at(ZW["graveyard"], x, z) * 0.7))
    names = ["bush", "bushf", "bushr"]
    m = at(MEADOWISH, pts[:, 0], pts[:, 1])
    idx = np.array([1 if RNG.random() < 0.10 + 0.25 * m[i] else (2 if RNG.random() < 0.04 else 0) for i in range(len(pts))])
    add(mk(pts, idx, names, None))


def flowers():
    centers = grid_points(6.0, 0.9)
    x, z = centers[:, 0], centers[:, 1]
    patchy = smoothstep(0.50, 0.70, NOISE_B[(np.clip(z + HALF, 0, 512)).astype(int), (np.clip(x + HALF, 0, 512)).astype(int)])
    prob = at(MEADOWISH, x, z) * (0.25 + 0.9 * patchy) * (1.0 - at(FOREST, x, z))
    free = (1.0 - at(ROAD_NARROW, x, z)) * (1.0 - at(TOWN_TREES, x, z) * 0.0) * (1.0 - at(FIELDS_M, x, z))
    free = free * smoothstep(0.55, 0.3, at(TAN, x, z)) * (1.0 - smoothstep(0.25, 0.6, ctrl_at(0, x, z))) * (1.0 - smoothstep(0.1, 0.4, ctrl_at(2, x, z)))
    centers = keep(centers, prob * free * 0.9)
    rows3, rows4 = [], []
    for cx, cz in centers:
        n = int(RNG.integers(3, 7))
        spec = "flower3" if RNG.random() < 0.5 else "flower4"
        for _ in range(n):
            px = cx + RNG.normal(0, 1.3)
            pz = cz + RNG.normal(0, 1.3)
            if at(ROAD_NARROW, px, pz) > 0.2 or at(FIELDS_M, px, pz) > 0.3:
                continue
            row = [round(float(px), 2), round(float(pz), 2), round(float(RNG.uniform(0, math.tau)), 3), round(float(RNG.uniform(0.8, 1.2)), 3),
                   round(float(RNG.uniform(-8, 8)), 1), round(float(RNG.uniform(-8, 8)), 1)]
            (rows3 if spec == "flower3" else rows4).append(row)
    if rows3:
        INST.setdefault("flower3", []).extend(rows3)
    if rows4:
        INST.setdefault("flower4", []).extend(rows4)


def grass():
    pts = grid_points(3.3, 0.85)
    x, z = pts[:, 0], pts[:, 1]
    prob = (0.22 + 0.5 * at(MEADOWISH, x, z)) * (1.0 - 0.45 * at(FOREST, x, z)) * (0.55 + 0.9 * NOISE_C[(np.clip(z + HALF, 0, 512)).astype(int), (np.clip(x + HALF, 0, 512)).astype(int)])
    free = (1.0 - at(ROAD_NARROW, x, z)) * (1.0 - at(FIELDS_M, x, z)) * smoothstep(0.6, 0.35, at(TAN, x, z))
    free = free * (1.0 - smoothstep(0.3, 0.6, ctrl_at(0, x, z))) * (1.0 - smoothstep(0.1, 0.4, ctrl_at(2, x, z))) * (1.0 - smoothstep(0.3, 0.6, ctrl_at(1, x, z)))
    free = free * (1.0 - at(TOWN_LOW, x, z))
    pts = keep(pts, prob * free * (1.0 - at(ZW["graveyard"], x, z) * 0.6))
    names = ["grass_t", "grass_w"]
    idx = pick(len(pts), names, [0.6, 0.4])
    add(mk(pts, idx, names, None))


def floor_cover():
    pts = grid_points(3.8, 0.85)
    x, z = pts[:, 0], pts[:, 1]
    f = at(FOREST, x, z) + 0.35 * at(ZW["swamp"], x, z) + 0.15 * at(ZW["graveyard"], x, z)
    free = (1.0 - at(ROAD_MID, x, z)) * (1.0 - at(TOWN_TREES, x, z)) * (1.0 - at(PADS_TREE, x, z)) * (1.0 - at(FIELDS_M, x, z))
    free = free * smoothstep(0.65, 0.4, at(TAN, x, z)) * (1.0 - smoothstep(0.3, 0.6, ctrl_at(1, x, z))) * (1.0 - smoothstep(0.1, 0.4, ctrl_at(2, x, z)))
    pts = keep(pts, np.clip(f, 0, 1) * 0.55 * free)
    names = ["fern", "plant1", "clover", "mush"]
    x, z = pts[:, 0], pts[:, 1]
    sw = at(ZW["swamp"], x, z) + at(ZW["graveyard"], x, z)
    idx = np.array([pick(1, names, [0.5, 0.22, 0.13, 0.05 + 0.35 * sw[i]])[0] for i in range(len(pts))])
    add(mk(pts, idx, names, None))



# ------------------------------------------------------------------ сад міста
# Прикрашаємо Прихисток: дерева-«солітери» на галявинах, кущі під стінами будинків, квіти по боках входів,
# травинки на газонах. Усе, що сіло на бруківку, дорогу, сходи, мур, у будинок чи реквізит, відсіє
# Godot-фаза (is_occupied), тому тут важливі лише «людські» відступи: двері, жителі, ліхтарі, фонтан.
def _house_rects():
    """Прямокутники всіх блоків усіх будинків: (центр x, z, поворот, піввісь x, піввісь z) у метрах."""
    out = []
    for name, pos, yaw, spec in L.HOUSES:
        blocks = spec["blocks"]
        main = blocks[0]
        ox = (main["x"] + main["w"] * 0.5) * 2.0
        oz = (main["z"] + main["d"] * 0.5) * 2.0
        a = math.radians(yaw)
        for b in blocks:
            lx = (b["x"] + b["w"] * 0.5) * 2.0 - ox
            lz = (b["z"] + b["d"] * 0.5) * 2.0 - oz
            out.append((pos[0] + lx * math.cos(a) + lz * math.sin(a), pos[1] - lx * math.sin(a) + lz * math.cos(a), a, float(b["w"]), float(b["d"])))
    for cx, cz, w, d in L.HALLS.values():
        out.append((cx, cz, 0.0, w * 0.5, d * 0.5))
    return out


HR = _house_rects()
KEEP = ([(v[0], v[1], 4.0) for v in L.NPCS.values()]
        + [(L.GUARD_AT[0], L.GUARD_AT[1], 3.6), (L.SPAWN[0], L.SPAWN[1], 3.8), (L.HOME_CHEST[0], L.HOME_CHEST[1], 2.6),
           (L.CAMP_FIRE[0], L.CAMP_FIRE[1], 4.6), (L.WELL[0], L.WELL[1], 3.4), (L.ANVIL[0], L.ANVIL[1], 3.2),
           (L.CAULDRON[0], L.CAULDRON[1], 3.2), (L.FOUNTAIN[0], L.FOUNTAIN[1], L.FOUNTAIN_R + 4.0), (L.PORTAL[0], L.PORTAL[1], 18.0)]
        + [(t[0], t[1], 3.2) for t in L.TAVERN_TABLES] + [(p_[0], p_[1], 1.7) for p_ in L.LAMPS]
        + [(s[0], s[1], 3.0) for s in L.STALLS] + [(g[0], g[1], 2.0) for g in L.GUARD_POSTS] + [(t[0], t[1], 4.0) for t in L.TOWERS])


def seg_dist(px, pz, ax, az, bx, bz):
    dx, dz = bx - ax, bz - az
    t = 0.0 if dx == 0 and dz == 0 else max(0.0, min(1.0, ((px - ax) * dx + (pz - az) * dz) / (dx * dx + dz * dz)))
    return math.hypot(px - (ax + t * dx), pz - (az + t * dz))


def house_clear(x, z, side, back, front):
    """Поза зоною будинків (запас збоку, ззаду й особливо перед фасадом +Z, де двері)."""
    for cx, cz, yaw, hw, hd in HR:
        dx, dz = x - cx, z - cz
        c, s = math.cos(yaw), math.sin(yaw)
        lx = dx * c - dz * s
        lz = dx * s + dz * c
        if -hw - side <= lx <= hw + side and -hd - back <= lz <= hd + front:
            return False
    return True


def garden_clear(x, z, tree):
    for kx, kz, kr in KEEP:
        if math.hypot(x - kx, z - kz) < kr + (1.6 if tree else 0.0):
            return False
    for sid, (x0, z0), (x1, z1), w, h0, h1 in L.STAIRS:
        if seg_dist(x, z, x0, z0, x1, z1) < w * 0.5 + (4.0 if tree else 2.2):
            return False
    for wid, x0, z0, x1, z1, nx, nz in L.WALLS:
        if seg_dist(x, z, x0, z0, x1, z1) < (3.4 if tree else 1.8):
            return False
    for x0, z0, x1, z1 in L.TOWN_WALL:
        if seg_dist(x, z, x0, z0, x1, z1) < (3.8 if tree else 1.6):
            return False
    return True


def town_trees():
    pts = grid_points(8.2, 0.85)
    x, z = pts[:, 0], pts[:, 1]
    pts = pts[at(TOWN_TREES, x, z) > 0.6]
    pts = np.array([p for p in pts if garden_clear(p[0], p[1], True) and house_clear(p[0], p[1], 3.4, 3.4, 6.5)], dtype=np.float64).reshape(-1, 2)
    if len(pts) == 0:
        return
    x, z = pts[:, 0], pts[:, 1]
    n = NOISE_B[(np.clip(z + HALF, 0, 512)).astype(int), (np.clip(x + HALF, 0, 512)).astype(int)]
    prob = (0.30 + 0.55 * smoothstep(0.45, 0.7, n)) * tree_ok_garden(x, z)
    pts = keep(pts, prob)
    names = ["oak4", "oak5", "oak3"]
    idx = pick(len(pts), names, [0.4, 0.34, 0.26])
    add(mk(pts, idx, names, None, extra_scale=lambda x_, z_: RNG.uniform(0.72, 0.95)))
    print("сад міста: дерев", len(pts))


def tree_ok_garden(x, z):
    slope = smoothstep(0.62, 0.40, at(TAN, x, z))
    free = (1.0 - at(ROAD_WIDE, x, z)) * (1.0 - at(PADS_TREE, x, z))
    cob = 1.0 - smoothstep(0.1, 0.4, ctrl_at(2, x, z))
    return slope * free * cob


def town_bushes():
    """Живопліт-«фундамент»: кущі вздовж бокових і задньої стін будинків, під вікнами."""
    rows = {"bush": [], "bushf": []}
    for cx, cz, yaw, hw, hd in HR:
        c, s = math.cos(yaw), math.sin(yaw)

        def world(lx, lz):
            return cx + lx * c + lz * s, cz - lx * s + lz * c
        spots = []
        off = 1.75
        n_back = max(1, int((2 * hw - 1.2) / 2.5) + 1)
        for k in range(n_back):
            lx = -hw + 0.8 + (2 * hw - 1.6) * (k / max(n_back - 1, 1))
            spots.append(world(lx, -hd - off))
        n_side = max(1, int((2 * hd - 1.8) / 2.5) + 1)
        for k in range(n_side):
            lz = -hd + 0.9 + (2 * hd - 3.2) * (k / max(n_side - 1, 1))
            spots.append(world(-hw - off, lz))
            spots.append(world(hw + off, lz))
        for px, pz in spots:
            px += RNG.uniform(-0.25, 0.25)
            pz += RNG.uniform(-0.25, 0.25)
            if RNG.random() > 0.82:
                continue
            if at(TOWN_TREES, px, pz) < 0.5 or not garden_clear(px, pz, False):
                continue
            if ctrl_at(2, px, pz) > 0.3 or at(ROAD_MID, px, pz) > 0.3 or at(TAN, px, pz) > 0.5:
                continue
            if not house_clear(px, pz, -0.3, -0.3, -0.3) and False:
                continue
            kind = "bushf" if RNG.random() < 0.3 else "bush"
            rows[kind].append([round(px, 2), round(pz, 2), round(float(RNG.uniform(0, math.tau)), 3), round(float(RNG.uniform(0.75, 1.05)), 3),
                               round(float(RNG.uniform(-3, 3)), 1), round(float(RNG.uniform(-3, 3)), 1)])
    for k, v in rows.items():
        if v:
            INST.setdefault(k, []).extend(v)
    print("сад міста: кущів", sum(len(v) for v in rows.values()))


def town_flowers():
    """Клумби по боках входів: куточки квітів перед фасадом біля кутів будинку."""
    rows3, rows4 = [], []
    for cx, cz, yaw, hw, hd in HR:
        c, s = math.cos(yaw), math.sin(yaw)
        for side in (-1.0, 1.0):
            lx = side * (hw + 1.45)
            lz = hd + 1.3
            bx = cx + lx * c + lz * s
            bz = cz - lx * s + lz * c
            if at(TOWN_TREES, bx, bz) < 0.5 or ctrl_at(2, bx, bz) > 0.25 or ctrl_at(0, bx, bz) > 0.4 or at(ROAD_NARROW, bx, bz) > 0.2:
                continue
            if not garden_clear(bx, bz, False):
                continue
            spec = "flower3" if RNG.random() < 0.5 else "flower4"
            for _ in range(int(RNG.integers(3, 6))):
                px = bx + RNG.normal(0, 0.55)
                pz = bz + RNG.normal(0, 0.55)
                row = [round(float(px), 2), round(float(pz), 2), round(float(RNG.uniform(0, math.tau)), 3), round(float(RNG.uniform(0.9, 1.3)), 3),
                       round(float(RNG.uniform(-6, 6)), 1), round(float(RNG.uniform(-6, 6)), 1)]
                (rows3 if spec == "flower3" else rows4).append(row)
    if rows3:
        INST.setdefault("flower3", []).extend(rows3)
    if rows4:
        INST.setdefault("flower4", []).extend(rows4)
    print("сад міста: квітів", len(rows3) + len(rows4))


def town_grass():
    pts = grid_points(2.9, 0.9)
    x, z = pts[:, 0], pts[:, 1]
    pts = pts[at(TOWN_TREES, x, z) > 0.5]
    keep_pts = []
    for px, pz in pts:
        if ctrl_at(2, px, pz) > 0.2 or ctrl_at(0, px, pz) > 0.35 or ctrl_at(1, px, pz) > 0.4:
            continue
        if at(ROAD_NARROW, px, pz) > 0.2 or at(TAN, px, pz) > 0.5 or not house_clear(px, pz, 1.0, 1.0, 2.2):
            continue
        keep_pts.append((px, pz))
    pts = np.array(keep_pts, dtype=np.float64).reshape(-1, 2)
    if len(pts) == 0:
        return
    x, z = pts[:, 0], pts[:, 1]
    n = NOISE_C[(np.clip(z + HALF, 0, 512)).astype(int), (np.clip(x + HALF, 0, 512)).astype(int)]
    pts = keep(pts, 0.34 * (0.5 + 0.9 * n))
    names = ["grass_t", "grass_w"]
    idx = pick(len(pts), names, [0.6, 0.4])
    add(mk(pts, idx, names, None))
    print("сад міста: трави", len(pts))


def town_street_trees():
    """Тінисті дерева на майданах і провулках (як у Albion): рідко, з відступом від будинків, сходів і жителів."""
    # квартали, сади обабіч алеї та смуга вздовж південного муру
    zones = [(-52.0, -18.0, -12.0, 40.0), (12.0, -18.0, 52.0, 40.0), (-52.0, 70.0, -14.0, 112.0), (24.0, 70.0, 52.0, 112.0),
             (-24.0, 24.0, -10.0, 42.0), (10.0, 32.0, 24.0, 42.0)]
    cand = []
    for (x0, z0, x1, z1) in zones:
        gx = x0
        while gx <= x1:
            gz = z0
            while gz <= z1:
                cand.append((gx + RNG.uniform(-1.2, 1.2), gz + RNG.uniform(-1.2, 1.2)))
                gz += 3.0
            gx += 3.0
    order = RNG.permutation(len(cand))
    chosen = []
    for i in order:
        x, z = cand[i]
        if ctrl_at(2, x, z) > 0.2:
            continue                                   # на бруківці дерев не садимо
        if not (garden_clear(x, z, True) and house_clear(x, z, 2.6, 2.6, 4.2)):
            continue
        if math.hypot(x - L.FOUNTAIN[0], z - L.FOUNTAIN[1]) < 12.5:
            continue
        if any(math.hypot(x - cx, z - cz) < 11.0 for cx, cz in chosen):
            continue
        if any(math.hypot(x - lx, z - lz) < 2.2 for lx, lz in L.LAMPS):
            continue
        chosen.append((x, z))
    if not chosen:
        return
    pts = np.array(chosen, dtype=np.float64)
    names = ["oak4", "oak5", "oak3"]
    idx = pick(len(pts), names, [0.4, 0.34, 0.26])
    add(mk(pts, idx, names, None, extra_scale=lambda x_, z_: RNG.uniform(0.55, 0.75)))
    print("міські дерева на майданах:", len(pts))


def town_garden():
    town_trees()
    town_street_trees()
    town_bushes()
    town_flowers()
    town_grass()


# ------------------------------------------------------------------ поля
def crops():
    """Рядки культур на полях ферми з земляною грядкою під кожним рядком (власний генератор випадковості,
    щоб решта рослинності лишалась на тих самих місцях)."""
    rng = np.random.default_rng(515)
    spec = {"wheat": ("crop_wheat", 0.95, 0.7, 0.14), "cabbage": ("crop_cabbage", 1.1, 0.8, 0.07),
            "pumpkin": ("crop_pumpkin", 1.4, 1.2, 0.28)}
    for (x0, z0, x1, z1), (culture, along) in zip(G.FIELDS, G.CROPS):
        name, gap, step, jitter = spec[culture]
        lo, hi = SPECIES[name]["scale"]
        tilt = SPECIES[name]["tilt"]
        across = (z1 - z0 - 1.6) if along == "x" else (x1 - x0 - 1.6)
        run = (x1 - x0 - 1.6) if along == "x" else (z1 - z0 - 1.6)
        for r in range(int(across // gap) + 1):
            off = 0.8 + r * gap
            for i in range(int(run // step) + 1):
                t = 0.8 + i * step
                u, v = (t, off) if along == "x" else (off, t)
                INST.setdefault(name, []).append([
                    round(float(x0 + u + rng.uniform(-jitter, jitter)), 2), round(float(z0 + v + rng.uniform(-jitter, jitter)), 2),
                    round(float(rng.uniform(0, math.tau)), 3), round(float(rng.uniform(lo, hi)), 3),
                    round(float(rng.uniform(-tilt, tilt)), 1), round(float(rng.uniform(-tilt, tilt)), 1)])
            pieces = int(math.ceil(run / 1.64))
            for i in range(pieces):
                t = 0.8 + (i + 0.5) * run / pieces
                u, v = (t, off) if along == "x" else (off, t)
                INST.setdefault("crop_furrow", []).append(
                    [round(float(x0 + u), 2), round(float(z0 + v), 2), 0.0 if along == "x" else 1.571, 1.0, 0.0, 0.0])


# ------------------------------------------------------------------ палітри шматків
# Скільки видів з групи вживається в одному шматку 32 м: менше різних мешів — менше викликів малювання.
GROUPS = [
    (["pine5", "pine4", "pine2", "pine1"], [0.34, 0.22, 0.24, 0.20], 2),
    (["oak4", "oak5", "oak3"], [0.38, 0.34, 0.28], 2),
    (["dead1", "dead3", "dead2"], [0.35, 0.4, 0.25], 2),
    (["twist2", "twist3"], [0.5, 0.5], 1),
    (["rock1", "rock2", "rock3"], [1, 1, 1], 2),
    (["flower3", "flower4"], [1, 1], 1),
    (["fern", "plant1", "clover", "mush"], [0.5, 0.22, 0.13, 0.15], 2),
]


def apply_palettes():
    global INST
    cell_of = lambda x, z: (int((x + HALF) // 32), int((z + HALF) // 32))
    for names, weights, keep_n in GROUPS:
        by_cell = {}
        for n in names:
            for row in INST.get(n, []):
                by_cell.setdefault(cell_of(row[0], row[1]), []).append(row)
        for n in names:
            INST[n] = []
        w = np.array(weights, dtype=np.float64)
        for cell, rows in by_cell.items():
            # палітра: keep_n видів (з урахуванням ваги), решта виключається
            k = min(keep_n, len(names))
            chosen = RNG.choice(len(names), size=k, replace=False, p=w / w.sum())
            pw = w[chosen] / w[chosen].sum()
            for row in rows:
                INST[names[chosen[RNG.choice(k, p=pw)]]].append(row)
    INST = {k: v for k, v in INST.items() if v}


# ------------------------------------------------------------------ вихід
COLORS = {"tree": (30, 90, 40), "rock": (140, 140, 140), "bush": (70, 140, 60), "ground": (150, 190, 90), "crop": (214, 178, 70)}


def preview():
    base = np.zeros((1024, 1024, 3), dtype=np.float32) + np.array([110, 150, 80], dtype=np.float32)
    for ch, col in ((0, (150, 120, 80)), (1, (120, 120, 125)), (2, (170, 160, 150))):
        a = CTRL[..., ch:ch + 1]
        base = base * (1 - a) + np.array(col, dtype=np.float32) * a
    img = Image.fromarray(base.astype(np.uint8), "RGB")
    d = ImageDraw.Draw(img)
    for name, rows in INST.items():
        kind = SPECIES[name]["kind"]
        color = COLORS.get(kind, (0, 0, 0))
        if name.startswith("dead"):
            color = (90, 60, 40)
        if name.startswith("twist"):
            color = (110, 40, 110)
        if name.startswith("flower"):
            color = (230, 90, 160)
        r = {"tree": 3, "rock": 3, "bush": 2, "ground": 1}.get(kind, 1)
        for x, z, *_ in rows:
            sx = (x + HALF) * 2
            sz = (z + HALF) * 2
            d.ellipse([sx - r, sz - r, sx + r, sz + r], fill=color)
    img.save(os.path.join(OUT, "veg_preview.png"))


## Бойові галявини іменних ворогів (spawns у QuestData): дерева, кущі й каміння прибираються вже після
## розстановки (без випадкових чисел), тож решта світу лишається точно такою самою.
ARENAS = [(48.0, 178.0), (-92.0, -40.0), (-120.0, -100.0), (122.7, -70.9), (-4.0, -204.0)]
ARENA_R = 7.0


def clear_arenas():
    for name, rows in INST.items():
        if SPECIES[name]["kind"] in ("tree", "bush", "rock"):
            INST[name] = [r for r in rows if all(math.hypot(r[0] - x, r[1] - z) > ARENA_R for x, z in ARENAS)]


def main():
    forest_trees()
    scatter_trees()
    special_trees()
    rocks()
    bushes()
    flowers()
    grass()
    floor_cover()
    town_garden()
    apply_palettes()
    crops()
    clear_arenas()
    counts = {k: len(v) for k, v in INST.items()}
    print("рослинність:", counts, "разом", sum(counts.values()))
    data = {"species": SPECIES, "inst": INST, "counts": counts}
    with open(os.path.join(OUT, "veg.json"), "w", encoding="utf-8") as fh:
        json.dump(data, fh, ensure_ascii=False, separators=(",", ":"))
    preview()
    print("готово: veg.json, veg_preview.png")


if __name__ == "__main__":
    main()
