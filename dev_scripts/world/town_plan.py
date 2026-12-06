# -*- coding: utf-8 -*-
"""ПЛАНУВАЛЬНИК МІСТА «Прихисток»: щільна забудова, як у Albion — ряди різних будинків уздовж вулиць і площі.
Орієнтири (будинки-віхи) ставляться вручну, решту заповнюють ряди: кожен ряд — лінія фасадів,
по якій підряд ідуть ділянки різної ширини; ділянки, що налізли на сходи, жителів, фонтан чи сусідів, пропускаються.
Вихід — список HOUSES у форматі world_layout: [ім'я, (x, z), поворот °, spec для HouseKit2].
  python town_plan.py <план.png>     — намалювати план міста (перевірка перед запіканням)."""
import math
import random

CELL = 2.0
# Дозволені розміри за наявними кіт-дахами: ширина даху (клітинок) -> довжини (клітинок).
LENGTHS = {2: [2, 3, 4], 3: [3, 4, 5, 6, 7], 4: [4, 5, 6, 7]}

ROOF_POOL = ["terracotta", "terracotta", "red", "red", "orange", "brown", "blue", "blue", "green", "slate"]
WALL_POOL = ["cream", "cream", "ochre", "ochre", "peach", "white", "white", "sage", "blue", "pink", "sand"]
STONE_POOL = ["grey", "grey", "warm", "warm", "cool", "rose"]
WOOD_POOL = ["brown", "brown", "dark", "dark", "light", "red"]


# ------------------------------------------------------------------ геометрія
def rot(lx, lz, yaw_deg):
    """Локальний вектор будинку (+Z — фасад, +X — праворуч від фасаду) -> світовий зсув."""
    a = math.radians(yaw_deg)
    return (lx * math.cos(a) + lz * math.sin(a), -lx * math.sin(a) + lz * math.cos(a))


class Rect:
    """Орієнтований прямокутник: центр, піврозміри, поворот (як у будинку)."""

    def __init__(self, cx, cz, hx, hz, yaw_deg):
        self.cx, self.cz, self.hx, self.hz, self.yaw = cx, cz, hx, hz, yaw_deg

    def corners(self, grow=0.0):
        out = []
        for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            dx, dz = rot(sx * (self.hx + grow), sz * (self.hz + grow), self.yaw)
            out.append((self.cx + dx, self.cz + dz))
        return out


def _axes(r):
    ax = rot(1, 0, r.yaw)
    az = rot(0, 1, r.yaw)
    return [ax, az]


def overlap(a, b, margin=0.0):
    """Перетин двох орієнтованих прямокутників (SAT), margin — запас навколо кожного."""
    for axis in _axes(a) + _axes(b):
        pa = [(c[0] - a.cx) * axis[0] + (c[1] - a.cz) * axis[1] for c in a.corners(margin)]
        pb = [(c[0] - a.cx) * axis[0] + (c[1] - a.cz) * axis[1] for c in b.corners(margin)]
        if max(pa) < min(pb) or max(pb) < min(pa):
            return False
    return True


def rect_circle(r, cx, cz, rad):
    dx, dz = cx - r.cx, cz - r.cz
    lx = dx * math.cos(math.radians(r.yaw)) - dz * math.sin(math.radians(r.yaw))
    lz = dx * math.sin(math.radians(r.yaw)) + dz * math.cos(math.radians(r.yaw))
    qx = max(abs(lx) - r.hx, 0.0)
    qz = max(abs(lz) - r.hz, 0.0)
    return qx * qx + qz * qz < rad * rad


def house_rects(pos, yaw, spec):
    """Прямокутники всіх блоків будинку у світі."""
    blocks = spec["blocks"]
    main = blocks[0]
    ox = (main["x"] + main["w"] * 0.5) * CELL
    oz = (main["z"] + main["d"] * 0.5) * CELL
    rects = []
    for b in blocks:
        lcx = (b["x"] + b["w"] * 0.5) * CELL - ox
        lcz = (b["z"] + b["d"] * 0.5) * CELL - oz
        dx, dz = rot(lcx, lcz, yaw)
        rects.append(Rect(pos[0] + dx, pos[1] + dz, b["w"] * CELL * 0.5, b["d"] * CELL * 0.5, yaw))
    return rects


# ------------------------------------------------------------------ будинки
def palette(rng, avoid=None):
    for _ in range(8):
        pal = {"roof": rng.choice(ROOF_POOL), "wall": rng.choice(WALL_POOL), "stone": rng.choice(STONE_POOL), "wood": rng.choice(WOOD_POOL)}
        if avoid is None or (pal["roof"] != avoid.get("roof") and pal["wall"] != avoid.get("wall")):
            return pal
    return pal


def block(x, z, w, d, f, **extra):
    b = {"x": x, "z": z, "w": w, "d": d, "f": f}
    b.update(extra)
    return b


def lot_spec(rng, w, d, f, gable, pal, style="street", shop=False):
    """Звичайний міський будинок на ділянці w×d клітинок; gable — фронтон до вулиці (гребінь уздовж глибини)."""
    base = "stone" if rng.random() < 0.7 else "plaster"
    upper = "grid" if rng.random() < 0.5 else "plaster"
    spec = {
        "blocks": [block(0, 0, w, d, f, ridge="z" if gable else "x")],
        "base": base, "upper": upper, "windows": round(rng.uniform(0.45, 0.85), 2),
        "chimney": 1 if rng.random() < 0.55 else (2 if (w * d >= 12 and rng.random() < 0.4) else 0),
        "porch": rng.random() < 0.2, "shop": shop, "vines": 0.6 if rng.random() < 0.25 else 0.0,
        "seed": rng.randrange(1, 10 ** 6), "door": [rng.randrange(0, w), d - 1, 0], "pal": pal,
    }
    if f >= 2 and w >= 2 and rng.random() < 0.18 and not shop:
        spec["balcony"] = [rng.randrange(0, w), d - 1, 0]
    return spec


def pick_dims(rng, max_w, max_d, gable_bias):
    """Ширина фасаду й глибина (клітинки), ступінчато допустимі для кіт-дахів."""
    options = []
    for ws, ls in LENGTHS.items():
        for l in ls:
            # фронтон до вулиці: ширина ws, глибина l (l >= ws)
            options.append((True, ws, l, 1.0 + gable_bias))
            # стріха до вулиці: ширина l, глибина ws
            if l > ws:
                options.append((False, l, ws, 1.0 - gable_bias * 0.5))
    options = [o for o in options if o[1] <= max_w and o[2] <= max_d]
    if not options:
        return None
    weights = [max(o[3], 0.05) for o in options]
    return rng.choices(options, weights)[0]


class Town:
    def __init__(self, ctx, seed=2026):
        self.ctx = ctx
        self.rng = random.Random(seed)
        self.houses = []          # [name, pos, yaw, spec]
        self.rects = []           # (имя, Rect)
        self.n = 0
        self.keep_circles = []    # (x, z, r)
        self.keep_rects = []      # Rect
        self.inside = []          # (x0, z0, x1, z1) дозволені межі
        self.last_pal = None
        self.lamps = []           # (x, z)
        self._init_keepouts()

    def _init_keepouts(self):
        c = self.ctx
        fx, fz = c["fountain"]
        self.keep_circles.append((fx, fz, 8.0))
        for nid, (x, z, yaw) in c["npcs"].items():
            self.keep_circles.append((x, z, 3.2))
        px, pz = c["portal"]
        self.keep_circles.append((px, pz, 7.5))
        sx, sz = c["spawn"]
        self.keep_circles.append((sx, sz, 2.5))
        hx, hz = c["home_chest"]
        self.keep_circles.append((hx, hz, 1.8))
        for (x, z, rad) in c.get("extra_circles", []):
            self.keep_circles.append((x, z, rad))
        for sid, a, b, w, ya, yb in c["stairs"]:
            dx, dz = b[0] - a[0], b[1] - a[1]
            ln = math.hypot(dx, dz)
            yaw = math.degrees(math.atan2(dx, dz))
            cx, cz = (a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5
            self.keep_rects.append(Rect(cx, cz, w * 0.5 + 0.7, ln * 0.5 + 1.0, yaw))
        for tid, x0, z0, x1, z1, y, feather in c["terraces"]:
            # будинки стоять лише всередині плоских верхів терас (мінус парапет)
            self.inside.append((tid, x0 + 1.0, z0 + 1.0, x1 - 1.0, z1 - 1.0))
        for (wid, x0, z0, x1, z1, nx, nz) in c["walls"]:
            # підпірні мури: смужка 1.6 м (мур + парапет)
            cx, cz = (x0 + x1) * 0.5, (z0 + z1) * 0.5
            hx = abs(x1 - x0) * 0.5 + 0.8
            hz = abs(z1 - z0) * 0.5 + 0.8
            self.keep_rects.append(Rect(cx, cz, hx, hz, 0.0))

    def zones(self, ids):
        """Дозволені прямокутники: імена терас (внутрішні межі) або готові (x0, z0, x1, z1)."""
        out = []
        for t in ids:
            if isinstance(t, str):
                out += [(a, b, c, d) for tid, a, b, c, d in self.inside if tid == t]
            else:
                out.append(t)
        return out

    # ------------------------------------------------------------ перевірки
    def fits(self, rects, terrace_ids=None, margin=0.6, ignore=None):
        for r in rects:
            for (x, z, rad) in self.keep_circles:
                if rect_circle(r, x, z, rad):
                    return False
            for kr in self.keep_rects:
                if overlap(r, kr, 0.2):
                    return False
            for name, o in self.rects:
                if ignore and name in ignore:
                    continue
                if overlap(r, o, margin):
                    return False
            if terrace_ids is not None:
                zones = self.zones(terrace_ids)
                for cx, cz in r.corners():
                    if not any(x0 <= cx <= x1 and z0 <= cz <= z1 for x0, z0, x1, z1 in zones):
                        return False
        return True

    def add(self, name, pos, yaw, spec, force=False, terraces=None):
        rects = house_rects(pos, yaw, spec)
        if not force and not self.fits(rects, terraces):
            return False
        self.houses.append([name, (round(pos[0], 2), round(pos[1], 2)), round(yaw, 1), spec])
        for r in rects:
            self.rects.append((name, r))
        self.last_pal = spec.get("pal", self.last_pal)
        return True

    # ------------------------------------------------------------ ліхтарі
    def _lamp_ok(self, x, z):
        for name, r in self.rects:
            if rect_circle(r, x, z, 0.9):
                return False
        for kr in self.keep_rects:
            if rect_circle(kr, x, z, 0.4):
                return False
        for (cx, cz, rad) in self.keep_circles:
            if math.hypot(x - cx, z - cz) < min(rad, 3.0):
                return False
        for (lx, lz) in self.lamps:
            if math.hypot(x - lx, z - lz) < 8.5:
                return False
        return True

    def make_lamps(self):
        """Ліхтарі: кілька обов'язкових (брама, фонтан), решта — по кутах ділянок біля фасадів."""
        fixed = [(-3.4, 107.6), (3.4, 107.6)]
        fx, fz = self.ctx["fountain"]
        fixed += [(fx - 9.5, fz), (fx + 9.5, fz), (fx, fz - 9.5), (fx, fz + 9.5)]
        fixed += [(-7.6, 45.0), (7.6, 45.0), (-6.4, 83.2), (6.4, 83.2)]
        self.lamps = []
        for (x, z) in fixed:
            self.lamps.append((x, z))
        for name, pos, yaw, spec in self.houses:
            if name.startswith("gate"):
                continue
            main = spec["blocks"][0]
            w, d = main["w"] * CELL, main["d"] * CELL
            ffx, ffz = rot(0, 1, yaw)
            ssx, ssz = rot(1, 0, yaw)
            for side in (1, -1):
                x = pos[0] + ffx * (d * 0.5 + 1.3) + ssx * side * (w * 0.5 + 0.1)
                z = pos[1] + ffz * (d * 0.5 + 1.3) + ssz * side * (w * 0.5 + 0.1)
                if self._lamp_ok(x, z):
                    self.lamps.append((round(x, 2), round(z, 2)))
                    break
        self.lamps = [(round(x, 2), round(z, 2)) for x, z in self.lamps]

    # ------------------------------------------------------------ ряд
    def row(self, tag, p0, p1, normal, max_depth=4, max_w=5, floors=(2, 3), gable=0.6, gap=1.6, terraces=None, shop=0.0, skips=()):
        """Ділянки вздовж відрізка p0->p1; фасад дивиться в normal. Повертає кількість поставлених."""
        rng = self.rng
        dx, dz = p1[0] - p0[0], p1[1] - p0[1]
        length = math.hypot(dx, dz)
        ux, uz = dx / length, dz / length
        nx, nz = normal
        yaw = math.degrees(math.atan2(nx, nz))
        t = 0.0
        placed = 0
        while t < length - 3.2:
            if any(a <= t < b for a, b in skips):
                t += 0.8
                continue
            done = False
            for _ in range(30):
                dims = pick_dims(rng, max_w, max_depth, gable)
                if dims is None:
                    break
                is_gable, w, d, _w = dims
                width_m = w * CELL
                if t + width_m > length + 0.6:
                    continue
                f = rng.choice(floors)
                if not is_gable and f == 3 and rng.random() < 0.5:
                    f = 2
                is_shop = (not is_gable) and rng.random() < shop
                if is_shop:
                    f = min(f, 2)
                cx = p0[0] + ux * (t + width_m * 0.5) - nx * d
                cz = p0[1] + uz * (t + width_m * 0.5) - nz * d
                pal = palette(rng, self.last_pal)
                spec = lot_spec(rng, w, d, f, is_gable, pal, shop=is_shop)
                if self.add("%s_%d" % (tag, self.n), (cx, cz), yaw, spec, terraces=terraces):
                    self.n += 1
                    placed += 1
                    t += width_m + gap + (1.6 if rng.random() < 0.18 else 0.0)
                    done = True
                    break
            if not done:
                t += 0.6
        return placed


def tower_spec(rng, f, pal, stone="grey"):
    return {"blocks": [block(0, 0, 2, 2, f, roof="tower")], "base": "stone", "upper": "stone", "windows": 0.4, "chimney": 0,
            "seed": rng.randrange(1, 10 ** 6), "door": [0, 1, 0], "pal": dict(pal, stone=stone)}


def build(ctx, seed=2026):
    town = Town(ctx, seed)
    rng = town.rng
    # ---------------- будинки-віхи (вручну)
    # Брама: дві кам'яні вежі з рожевим/синім дахом.
    town.add("gate_w", (-5.5, 111.0), 0.0, tower_spec(rng, 3, {"roof": "blue", "wall": "cream", "wood": "dark"}), force=True)
    town.add("gate_e", (5.5, 111.0), 0.0, tower_spec(rng, 3, {"roof": "blue", "wall": "cream", "wood": "dark"}), force=True)
    # Дім героя: приземкуватий, із плющем, обличчям на схід до вулиці.
    town.add("home", (-10.5, 103.0), 90.0, {
        "blocks": [block(0, 0, 3, 2, 2, ridge="x")], "base": "stone", "upper": "grid", "windows": 0.7, "chimney": 1, "porch": True,
        "vines": 0.8, "seed": 11, "door": [1, 1, 0], "pal": {"roof": "terracotta", "wall": "cream", "stone": "warm", "wood": "brown"}}, force=True)
    # Таверна: головний корпус + виступ позаду, балкон, ґанок, два димарі.
    town.add("tavern", (11.0, 99.0), -90.0, {
        "blocks": [block(0, 0, 4, 3, 2, ridge="x"), block(1, -3, 2, 3, 2, ridge="z", attach=0, ext=1)],
        "base": "stone", "upper": "grid", "windows": 0.85, "chimney": 2, "porch": True, "balcony": [1, 2, 0], "seed": 14,
        "door": [2, 2, 0], "pal": {"roof": "red", "wall": "ochre", "stone": "warm", "wood": "dark"}}, force=True)
    # Ратуша: довга будівля з годинниковою вежею посередині фасаду.
    town.add("townhall", (0.0, 32.0), 0.0, {
        "blocks": [block(0, 0, 6, 3, 3, ridge="x"), block(2, 3, 2, 2, 4, roof="tower")],
        "base": "stone", "upper": "plaster", "windows": 0.9, "chimney": 2, "seed": 33, "door": [2, 4, 0],
        "pal": {"roof": "blue", "wall": "white", "stone": "cool", "wood": "dark"}}, force=True)
    # Казарма Наставниці, кузня, вежа Мудреця.
    town.add("barracks", (-42.5, 60.0), 90.0, {
        "blocks": [block(0, 0, 6, 3, 2, ridge="x")], "base": "stone", "upper": "plaster", "windows": 0.5, "chimney": 2, "seed": 27,
        "door": [2, 2, 0], "pal": {"roof": "slate", "wall": "sand", "stone": "grey", "wood": "dark"}}, force=True)
    town.add("smithy", (43.0, 59.0), -90.0, {
        "blocks": [block(0, 0, 3, 3, 1, ridge="x")], "base": "stone", "upper": "stone", "windows": 0.4, "chimney": 2, "seed": 30,
        "door": [1, 2, 0], "pal": {"roof": "brown", "wall": "sand", "stone": "warm", "wood": "dark"}}, force=True)
    town.add("library", (-36.0, 24.5), 45.0, tower_spec(rng, 4, {"roof": "green", "wall": "cream", "wood": "dark"}, "cool"), force=True)
    # ---------------- ряди. «Фасад» ряду — лінія, до якої прилягають лицьові стіни; тіло будинку йде в протилежний бік.
    T0 = ["t0"]
    # нижнє місто: головна вулиця |x| < 5.5; зі східного й західного боків два ряди «спина до спини» і провулок
    town.row("w1", (-5.5, 108.2), (-5.5, 92.6), (1, 0), max_depth=4, max_w=4, terraces=T0, floors=(2, 3), gable=1.0)
    town.row("e1", (5.5, 108.2), (5.5, 92.6), (-1, 0), max_depth=4, max_w=4, terraces=T0, floors=(2, 3), gable=1.0)
    town.row("w2", (-21.0, 106.8), (-21.0, 87.0), (-1, 0), max_depth=3, max_w=4, terraces=T0, floors=(2, 3), gable=0.4)
    town.row("e2", (21.0, 106.8), (21.0, 87.0), (1, 0), max_depth=3, max_w=4, terraces=T0, floors=(2, 3), gable=0.4)
    town.row("w3", (-24.4, 106.8), (-24.4, 87.0), (1, 0), max_depth=2, max_w=4, terraces=T0, floors=(2, 2), gable=0.9)
    town.row("e3", (24.4, 106.8), (24.4, 87.0), (-1, 0), max_depth=2, max_w=4, terraces=T0, floors=(2, 2), gable=0.9)
    town.row("sw", (-28.0, 108.4), (-8.5, 108.4), (0, -1), max_depth=2, max_w=4, terraces=T0, floors=(2, 2), gable=0.4)
    town.row("se", (8.5, 108.4), (28.0, 108.4), (0, -1), max_depth=2, max_w=4, terraces=T0, floors=(2, 2), gable=0.4)
    # площа: північний і південний ряди, обличчям до фонтана
    T1 = ["t1"]
    town.row("pn_w", (-19.0, 54.4), (-7.4, 54.4), (0, 1), max_depth=3, max_w=4, terraces=T1, floors=(2, 3), gable=1.2)
    town.row("pn_e", (7.4, 54.4), (19.0, 54.4), (0, 1), max_depth=3, max_w=4, terraces=T1, floors=(2, 3), gable=1.2)
    town.row("ps_w", (-19.0, 78.2), (-5.8, 78.2), (0, -1), max_depth=2, max_w=4, terraces=T1, floors=(2, 3), gable=0.5)
    town.row("ps_e", (5.8, 78.2), (19.0, 78.2), (0, -1), max_depth=2, max_w=4, terraces=T1, floors=(2, 3), gable=0.5)
    # двір Наставниці (t1w) і вулиця ковалів (t1e): північний і південний ряди
    town.row("yw_n", (-46.5, 53.0), (-21.0, 53.0), (0, 1), max_depth=3, max_w=4, terraces=["t1w"], floors=(2, 3), gable=0.8)
    town.row("yw_s", (-46.5, 70.6), (-21.0, 70.6), (0, -1), max_depth=2, max_w=4, terraces=["t1w"], floors=(2, 2), gable=0.3)
    town.row("ye_n", (21.0, 53.0), (46.5, 53.0), (0, 1), max_depth=3, max_w=4, terraces=["t1e"], floors=(2, 3), gable=0.8)
    town.row("ye_s", (21.0, 70.6), (46.5, 70.6), (0, -1), max_depth=2, max_w=4, terraces=["t1e"], floors=(2, 2), gable=0.3, shop=0.6)
    # терраса ратуші: ряд при ринку вздовж парапету й задній ряд
    T2 = ["t2"]
    town.row("t2_w", (-26.5, 39.0), (-8.0, 39.0), (0, 1), max_depth=3, max_w=4, terraces=T2, floors=(2, 3), gable=0.7)
    town.row("t2_e", (8.0, 39.0), (26.5, 39.0), (0, 1), max_depth=3, max_w=4, terraces=T2, floors=(2, 3), gable=0.7)
    town.row("t2b_w", (-26.5, 29.0), (-6.4, 29.0), (0, 1), max_depth=3, max_w=4, terraces=T2, floors=(2, 3), gable=0.8)
    town.row("t2b_e", (6.4, 29.0), (26.5, 29.0), (0, 1), max_depth=3, max_w=4, terraces=T2, floors=(2, 3), gable=0.8)
    # капличний пагорб: тихий квартал навколо порталу
    T3 = ["t3"]
    town.row("t3_w", (-10.0, 16.0), (-10.0, -10.0), (1, 0), max_depth=3, max_w=4, terraces=T3, floors=(2, 3), gable=0.8)
    town.row("t3_e", (10.0, 16.0), (10.0, -10.0), (-1, 0), max_depth=3, max_w=4, terraces=T3, floors=(2, 3), gable=0.8)
    town.make_lamps()
    return town


def context():
    import world_layout as L
    return {
        "fountain": L.FOUNTAIN, "npcs": L.NPCS, "portal": L.PORTAL, "spawn": L.SPAWN, "home_chest": L.HOME_CHEST,
        "stairs": L.STAIRS, "terraces": L.TERRACES, "walls": [(w[0], w[1], w[2], w[3], w[4], w[5], w[6]) for w in L.WALLS],
        "extra_circles": [(L.ANVIL[0], L.ANVIL[1], 2.6), (L.CAULDRON[0], L.CAULDRON[1], 2.6), (L.CAMP_FIRE[0], L.CAMP_FIRE[1], 3.0),
                          (L.WELL[0], L.WELL[1], 2.4)] + [(t[0], t[1], 2.3) for t in L.TAVERN_TABLES],
    }


def build_houses(ctx=None):
    return build(ctx or context()).houses


# ------------------------------------------------------------------ план (картинка)
def render(path, ctx=None):
    from PIL import Image, ImageDraw
    ctx = ctx or context()
    town = build(ctx)
    S = 8.0
    x0, z0, x1, z1 = -60.0, -20.0, 62.0, 124.0
    W, H = int((x1 - x0) * S), int((z1 - z0) * S)
    im = Image.new("RGB", (W, H), (112, 150, 92))
    dr = ImageDraw.Draw(im)

    def P(x, z):
        return ((x - x0) * S, (z - z0) * S)

    cols = {1: (240, 210, 130), 2: (230, 150, 110), 3: (200, 110, 110), 4: (150, 90, 160)}
    for tid, a, b, c, d, y, fe in ctx["terraces"]:
        dr.rectangle([P(a, b), P(c, d)], outline=(60, 60, 60), width=2)
        dr.text(P(a + 1, b + 1), "%s y=%.1f" % (tid, y), fill=(0, 0, 0))
    for sid, a, b, w, ya, yb in ctx["stairs"]:
        dx, dz = b[0] - a[0], b[1] - a[1]
        ln = math.hypot(dx, dz)
        r = Rect((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, w / 2, ln / 2, math.degrees(math.atan2(dx, dz)))
        dr.polygon([P(*c) for c in r.corners()], fill=(190, 190, 190), outline=(90, 90, 90))
    for (x, z, rad) in town.keep_circles:
        dr.ellipse([P(x - rad, z - rad), P(x + rad, z + rad)], outline=(255, 255, 255))
    for name, pos, yaw, spec in town.houses:
        for r in house_rects(pos, yaw, spec):
            f = spec["blocks"][0]["f"]
            dr.polygon([P(*c) for c in r.corners()], fill=cols.get(f, (200, 200, 200)), outline=(60, 30, 20))
        # стрілка фасаду
        fx, fz = rot(0, 1, yaw)
        dr.line([P(*pos), P(pos[0] + fx * 3.0, pos[1] + fz * 3.0)], fill=(20, 20, 160), width=2)
    for nid, (x, z, yaw) in ctx["npcs"].items():
        dr.ellipse([P(x - 0.8, z - 0.8), P(x + 0.8, z + 0.8)], fill=(30, 30, 255))
        dr.text(P(x + 1, z - 1), nid, fill=(0, 0, 120))
    fx, fz = ctx["fountain"]
    dr.ellipse([P(fx - 3.4, fz - 3.4), P(fx + 3.4, fz + 3.4)], fill=(80, 160, 220))
    im.save(path)
    print("план:", path, "будинків", len(town.houses))


if __name__ == "__main__":
    import os
    import sys
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    render(sys.argv[1] if len(sys.argv) > 1 else "D:/RuneHorde_work/tmp/town_plan.png")
