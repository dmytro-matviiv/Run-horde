# -*- coding: utf-8 -*-
"""ПЛАНУВАЛЬНИК МІСТА «Прихисток»: головні будівлі стоять вручну, житлові квартали заповнюють ряди будинків.
Кожен ряд — лінія фасадів, по якій підряд ідуть ділянки різної ширини. Ділянки, що налізли на вулицю, площу,
жителя, ятку, мур чи сусіда, пропускаються, тож перед порталом і брамами нічого не виросте.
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

# Внутрішній контур міста (на 1.4 м усередину від осі муру): за нього будинки не виходять.
INNER = [(-43.4, -20.4), (43.4, -20.4), (54.4, -9.4), (54.4, 103.4), (43.4, 114.4), (-43.4, 114.4), (-54.4, 103.4), (-54.4, -9.4)]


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
    return [rot(1, 0, r.yaw), rot(0, 1, r.yaw)]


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


def inside_polygon(x, z, poly):
    hit = False
    for i in range(len(poly)):
        ax, az = poly[i]
        bx, bz = poly[(i + 1) % len(poly)]
        if (az > z) != (bz > z) and x < (bx - ax) * (z - az) / (bz - az) + ax:
            hit = not hit
    return hit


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
    pal = {}
    for _ in range(8):
        pal = {"roof": rng.choice(ROOF_POOL), "wall": rng.choice(WALL_POOL), "stone": rng.choice(STONE_POOL), "wood": rng.choice(WOOD_POOL)}
        if avoid is None or (pal["roof"] != avoid.get("roof") and pal["wall"] != avoid.get("wall")):
            break
    return pal


def block(x, z, w, d, f, **extra):
    b = {"x": x, "z": z, "w": w, "d": d, "f": f}
    b.update(extra)
    return b


def lot_spec(rng, w, d, f, gable, pal, shop=False):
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
            options.append((True, ws, l, 1.0 + gable_bias))          # фронтон до вулиці
            if l > ws:
                options.append((False, l, ws, 1.0 - gable_bias * 0.5))   # стріха до вулиці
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
        self.rects = []           # (ім'я, Rect)
        self.n = 0
        self.keep_circles = []    # (x, z, r)
        self.keep_rects = []      # Rect
        self.last_pal = None
        self.lamps = []           # (x, z)
        self._init_keepouts()

    def _init_keepouts(self):
        c = self.ctx
        # вулиці й площі — недоторканні
        for x0, z0, x1, z1 in c["cobble"]:
            self.keep_rects.append(Rect((x0 + x1) * 0.5, (z0 + z1) * 0.5, (x1 - x0) * 0.5, (z1 - z0) * 0.5, 0.0))
        for x, z, r in c["discs"]:
            self.keep_circles.append((x, z, r))
        for nid, (x, z, yaw) in c["npcs"].items():
            self.keep_circles.append((x, z, 3.2))
        for key, rad in (("fountain", 8.0), ("spawn", 2.5), ("home_chest", 2.0)):
            x, z = c[key]
            self.keep_circles.append((x, z, rad))
        for stall in c["stalls"]:
            self.keep_circles.append((stall[0], stall[1], 2.8))
        for x0, z0, x1, z1 in c["town_wall"]:
            dx, dz = x1 - x0, z1 - z0
            yaw = math.degrees(math.atan2(dx, dz))
            self.keep_rects.append(Rect((x0 + x1) * 0.5, (z0 + z1) * 0.5, 1.6, math.hypot(dx, dz) * 0.5, yaw))
        for x, z, kind in c["towers"]:
            self.keep_circles.append((x, z, 3.6))
        for (x, z, rad) in c.get("extra_circles", []):
            self.keep_circles.append((x, z, rad))

    # ------------------------------------------------------------ перевірки
    def fits(self, rects, margin=0.6):
        for r in rects:
            for (x, z, rad) in self.keep_circles:
                if rect_circle(r, x, z, rad):
                    return False
            for kr in self.keep_rects:
                if overlap(r, kr, 0.2):
                    return False
            for _name, o in self.rects:
                if overlap(r, o, margin):
                    return False
            for cx, cz in r.corners():
                if not inside_polygon(cx, cz, INNER):
                    return False
        return True

    def add(self, name, pos, yaw, spec, force=False):
        rects = house_rects(pos, yaw, spec)
        if not force and not self.fits(rects):
            return False
        self.houses.append([name, (round(pos[0], 2), round(pos[1], 2)), round(yaw, 1), spec])
        for r in rects:
            self.rects.append((name, r))
        self.last_pal = spec.get("pal", self.last_pal)
        return True

    # ------------------------------------------------------------ ліхтарі
    def _lamp_ok(self, x, z, gap=8.0):
        for _name, r in self.rects:
            if rect_circle(r, x, z, 0.9):
                return False
        for nid, (nx, nz, yaw) in self.ctx["npcs"].items():
            if math.hypot(x - nx, z - nz) < 2.5:
                return False
        for stall in self.ctx["stalls"]:
            if math.hypot(x - stall[0], z - stall[1]) < 2.4:
                return False
        for (lx, lz) in self.lamps:
            if math.hypot(x - lx, z - lz) < gap:
                return False
        return True

    def make_lamps(self):
        """Ліхтарі: уздовж головних вулиць і по краях площ, решта — біля дверей будинків."""
        fixed = []
        for z in (92.0, 102.0, 110.0):
            fixed += [(-5.35, z), (5.35, z)]
        for z in (26.0, 34.0, 42.0):
            fixed += [(-6.65, z), (6.65, z)]
        fixed += [(-26.4, 55.8), (26.4, 55.8), (-26.4, 85.6), (26.4, 85.6), (-14.8, 66.4), (14.8, 66.4)]
        fixed += [(-13.4, 16.0), (13.4, 16.0), (-15.0, -1.0), (15.0, -1.0), (-5.8, -14.0), (5.8, -14.0)]
        for x in (-44.0, -32.0, 32.0, 44.0):
            fixed.append((x, 68.0))
        self.lamps = list(fixed)
        for name, pos, yaw, spec in self.houses:
            if name in ("auction", "bank"):
                continue
            main = spec["blocks"][0]
            w, d = main["w"] * CELL, main["d"] * CELL
            ffx, ffz = rot(0, 1, yaw)
            ssx, ssz = rot(1, 0, yaw)
            for side in (1, -1):
                x = pos[0] + ffx * (d * 0.5 + 1.3) + ssx * side * (w * 0.5 + 0.1)
                z = pos[1] + ffz * (d * 0.5 + 1.3) + ssz * side * (w * 0.5 + 0.1)
                if self._lamp_ok(x, z, 11.0):
                    self.lamps.append((x, z))
                    break
        self.lamps = [(round(x, 2), round(z, 2)) for x, z in self.lamps]

    # ------------------------------------------------------------ ряд
    def row(self, tag, p0, p1, normal, max_depth=4, max_w=5, floors=(2, 3), gable=0.6, gap=1.6, shop=0.0):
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
                spec = lot_spec(rng, w, d, f, is_gable, palette(rng, self.last_pal), shop=is_shop)
                if self.add("%s_%d" % (tag, self.n), (cx, cz), yaw, spec):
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


def landmarks(town):
    """Головні будівлі. Усі стоять північніше своїх площ і дивляться на південь — на гравця."""
    rng = town.rng
    # Аукціон: довга світла будівля з синім дахом на північно-східному куті ринкової площі.
    town.add("auction", (16.0, 48.8), 0.0, {
        "blocks": [block(0, 0, 7, 4, 2, ridge="x")], "base": "stone", "upper": "grid", "windows": 0.9, "chimney": 0,
        "seed": 51, "door": [3, 3, 0], "pal": {"roof": "blue", "wall": "white", "stone": "warm", "wood": "dark"}}, force=True)
    # Банк (скриня): важка кам'яна будівля на північно-західному куті площі.
    town.add("bank", (-15.0, 48.8), 0.0, {
        "blocks": [block(0, 0, 6, 4, 2, ridge="x")], "base": "stone", "upper": "stone", "windows": 0.45, "chimney": 1,
        "seed": 52, "door": [2, 3, 0], "pal": {"roof": "slate", "wall": "sand", "stone": "grey", "wood": "dark"}}, force=True)
    # Кузня й казарма — зали, куди можна зайти: їх будує town_halls.gd (world_layout.HALLS).
    # Вежа мудреця над садком алхіміка.
    town.add("library", (38.0, 21.0), 0.0, tower_spec(rng, 4, {"roof": "green", "wall": "cream", "wood": "dark"}, "cool"), force=True)
    # Дім старости біля площі порталу.
    town.add("elder_house", (-26.0, 14.0), 0.0, {
        "blocks": [block(0, 0, 4, 3, 2, ridge="x"), block(-2, 1, 2, 2, 3, roof="tower")], "base": "stone", "upper": "grid",
        "windows": 0.8, "chimney": 2, "porch": True, "seed": 44, "door": [1, 2, 0],
        "pal": {"roof": "green", "wall": "cream", "stone": "cool", "wood": "brown"}}, force=True)
    # Таверна — праворуч від головної вулиці, обличчям до неї.
    town.add("tavern", (18.0, 98.0), -90.0, {
        "blocks": [block(0, 0, 4, 3, 2, ridge="x"), block(1, -3, 2, 3, 2, ridge="z", attach=0, ext=1)],
        "base": "stone", "upper": "grid", "windows": 0.85, "chimney": 2, "porch": True, "balcony": [1, 2, 0], "seed": 14,
        "door": [2, 2, 0], "pal": {"roof": "red", "wall": "ochre", "stone": "warm", "wood": "dark"}}, force=True)
    # Дім героя — ліворуч від головної вулиці.
    town.add("home", (-16.5, 100.0), 90.0, {
        "blocks": [block(0, 0, 3, 2, 2, ridge="x")], "base": "stone", "upper": "grid", "windows": 0.7, "chimney": 1, "porch": True,
        "vines": 0.8, "seed": 11, "door": [1, 1, 0], "pal": {"roof": "terracotta", "wall": "cream", "stone": "warm", "wood": "brown"}}, force=True)


def build(ctx, seed=2026):
    town = Town(ctx, seed)
    landmarks(town)
    # ---------------- житлові квартали. «Фасад» ряду — лінія лицьових стін; тіло будинку йде в протилежний бік.
    # уздовж західного й східного мурів, обличчям досередини
    town.row("ww_n", (-47.0, -6.0), (-47.0, 45.0), (1, 0), max_depth=3, max_w=4, floors=(2, 2, 3), gable=0.7)
    town.row("we_n", (47.0, -6.0), (47.0, 45.0), (-1, 0), max_depth=3, max_w=4, floors=(2, 2, 3), gable=0.7)
    town.row("ww_s", (-47.0, 74.0), (-47.0, 103.0), (1, 0), max_depth=3, max_w=4, floors=(2, 2), gable=0.7)
    town.row("we_s", (47.0, 74.0), (47.0, 103.0), (-1, 0), max_depth=3, max_w=4, floors=(2, 2), gable=0.7)
    # північно-західний і північно-східний квартали (фасадами на південь)
    for side, x0, x1 in (("nw", -43.0, -19.0), ("ne", 19.0, 43.0)):
        town.row(side + "_a", (x0, -10.0), (x1, -10.0), (0, 1), max_depth=3, max_w=4, floors=(2, 3), gable=0.8)
        town.row(side + "_b", (x0, 4.0), (x1, 4.0), (0, 1), max_depth=3, max_w=4, floors=(2, 3), gable=0.6)
        town.row(side + "_c", (x0, 42.0), (x1, 42.0), (0, 1), max_depth=3, max_w=4, floors=(2, 3), gable=0.8)
    town.row("nw_d", (-43.0, 29.0), (-12.0, 29.0), (0, 1), max_depth=3, max_w=4, floors=(2, 2), gable=0.7)
    town.row("ne_d", (11.0, 22.0), (27.0, 22.0), (0, 1), max_depth=3, max_w=3, floors=(2, 2), gable=0.9)
    # крамниці вздовж головної вулиці й алеї героїв (фасадами до дороги)
    town.row("en_wn", (-6.3, 86.4), (-6.3, 95.8), (1, 0), max_depth=3, max_w=3, floors=(2, 2), gable=1.0, gap=0.5)
    town.row("en_ws", (-6.3, 104.2), (-6.3, 113.4), (1, 0), max_depth=3, max_w=3, floors=(2, 2), gable=1.0, gap=0.5)
    town.row("al_w", (-8.4, 23.6), (-8.4, 45.0), (1, 0), max_depth=3, max_w=3, floors=(2, 2), gable=1.0, gap=0.8)
    town.row("al_e", (8.4, 31.4), (8.4, 45.0), (-1, 0), max_depth=3, max_w=3, floors=(2, 2), gable=1.0, gap=0.8)
    # південні квартали обабіч головної вулиці (нижчі, щоб не закривати площу)
    town.row("sw_a", (-43.0, 92.0), (-24.0, 92.0), (0, 1), max_depth=3, max_w=4, floors=(2, 2), gable=0.6)
    town.row("se_a", (26.0, 92.0), (43.0, 92.0), (0, 1), max_depth=3, max_w=4, floors=(2, 2), gable=0.6)
    town.row("sw_b", (-43.0, 108.0), (-13.0, 108.0), (0, 1), max_depth=3, max_w=4, floors=(1, 2), gable=0.4)
    town.row("se_b", (23.0, 108.0), (43.0, 108.0), (0, 1), max_depth=3, max_w=4, floors=(1, 2), gable=0.4)
    town.row("mid_w", (-43.0, 78.0), (-28.0, 78.0), (0, -1), max_depth=2, max_w=4, floors=(1, 1), gable=0.3, shop=0.5)
    town.row("mid_e", (28.0, 78.0), (43.0, 78.0), (0, -1), max_depth=2, max_w=4, floors=(1, 1), gable=0.3, shop=0.5)
    town.make_lamps()
    return town


def context():
    import world_layout as L
    return {
        "fountain": L.FOUNTAIN, "npcs": L.NPCS, "portal": L.PORTAL, "spawn": L.SPAWN, "home_chest": L.HOME_CHEST,
        "cobble": L.COBBLE_RECTS, "discs": L.COBBLE_DISCS, "stalls": L.STALLS, "town_wall": L.TOWN_WALL, "towers": L.TOWERS,
        "gates": L.GATES, "dais": L.DAIS,
        "extra_circles": [(L.ANVIL[0], L.ANVIL[1], 2.6), (L.CAULDRON[0], L.CAULDRON[1], 2.6), (L.CAMP_FIRE[0], L.CAMP_FIRE[1], 2.6),
                          (L.WELL[0], L.WELL[1], 2.4)] + [(t[0], t[1], 2.3) for t in L.TAVERN_TABLES],
    }


# ------------------------------------------------------------------ план (картинка для людини)
LABELS = [
    (0, 8, "ПОРТАЛ У ПІДЗЕМЕЛЛЯ", 24), (0, 40, "Алея героїв", 18), (16, 48.8, "АУКЦІОН", 22), (-15, 48.8, "БАНК (скриня)", 20),
    (0, 68.5, "РИНКОВА ПЛОЩА", 22), (36, 50, "Кузня", 17), (-36, 50, "Казарма Наставниці", 16), (38, 17, "Вежа Мудреця", 16),
    (-26, 14, "Дім старости", 16), (18, 98, "Таверна", 19), (-16.5, 100, "Дім героя", 17), (0, 121, "ПІВДЕННА БРАМА — на луки", 18),
    (0, -26.5, "ПІВНІЧНА БРАМА — цвинтар, перевал", 18), (49, 62, "СХІДНА\nБРАМА", 16), (-49, 62, "ЗАХІДНА\nБРАМА", 16),
    (-30, -14, "житловий квартал", 15), (30, -14, "житловий квартал", 15), (35, 100, "житловий\nквартал", 15), (-35, 100, "житловий\nквартал", 15),
    (36, 83.5, "лавки ремісників", 14), (-36, 83.5, "лавки ремісників", 14),
]
NPC_NAMES = {"elder": "Старійшина", "auctioneer": "Аукціоніст", "merchant": "Торговка", "mentor": "Наставниця",
             "smith": "Коваль", "sage": "Мудрець"}
STALL_COLORS = {"red": (196, 70, 62), "blue": (74, 112, 190), "green": (86, 150, 82), "gold": (214, 166, 60), "violet": (140, 92, 170)}


def render(path, ctx=None):
    from PIL import Image, ImageDraw, ImageFont
    import os
    ctx = ctx or context()
    town = build(ctx)
    S = 9.0
    x0, z0, x1, z1 = -66.0, -34.0, 66.0, 128.0
    W, H = int((x1 - x0) * S), int((z1 - z0) * S)
    im = Image.new("RGB", (W, H), (108, 146, 86))
    dr = ImageDraw.Draw(im)
    font_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "ui", "fonts", "Nunito-Variable.ttf")

    def font(size, weight=800):
        f = ImageFont.truetype(font_path, size)
        try:
            f.set_variation_by_axes([weight])
        except Exception:
            pass
        return f

    def P(x, z):
        return ((x - x0) * S, (z - z0) * S)

    paving = (203, 186, 150)
    for a, b, c, d in ctx["cobble"]:
        dr.rectangle([P(a, b), P(c, d)], fill=paving)
    for x, z, r in ctx["discs"]:
        dr.ellipse([P(x - r, z - r), P(x + r, z + r)], fill=paving)
    # узвишшя й портал
    dx, dz, rt, rb, _h = ctx["dais"]
    dr.ellipse([P(dx - rb, dz - rb), P(dx + rb, dz + rb)], fill=(170, 160, 145), outline=(90, 80, 70), width=2)
    dr.ellipse([P(dx - rt, dz - rt), P(dx + rt, dz + rt)], fill=(215, 205, 190), outline=(90, 80, 70), width=2)
    dr.ellipse([P(dx - 2.2, dz - 2.2), P(dx + 2.2, dz + 2.2)], fill=(120, 90, 200), outline=(60, 30, 130), width=3)
    # колонада за порталом
    for k, ang in enumerate((-72, -57, -42, -27, 27, 42, 57, 72)):
        a = math.radians(ang)
        cx, cz = dx + math.sin(a) * 13.0, dz - math.cos(a) * 13.0
        dr.ellipse([P(cx - 0.9, cz - 0.9), P(cx + 0.9, cz + 0.9)], fill=(240, 236, 224), outline=(110, 100, 90), width=2)
    # будинки
    roofs = {"terracotta": (196, 108, 78), "red": (180, 70, 66), "orange": (214, 128, 60), "brown": (140, 98, 68),
             "blue": (84, 118, 176), "green": (92, 138, 96), "slate": (104, 112, 130)}
    for name, pos, yaw, spec in town.houses:
        col = roofs.get(spec.get("pal", {}).get("roof", "brown"), (150, 120, 90))
        for r in house_rects(pos, yaw, spec):
            dr.polygon([P(*c) for c in r.corners()], fill=col, outline=(52, 30, 20))
            c = r.corners()
            if r.hx >= r.hz:
                dr.line([P(*rot_point(r, -r.hx * 0.8, 0)), P(*rot_point(r, r.hx * 0.8, 0))], fill=(60, 40, 30), width=2)
            else:
                dr.line([P(*rot_point(r, 0, -r.hz * 0.8)), P(*rot_point(r, 0, r.hz * 0.8))], fill=(60, 40, 30), width=2)
        fx, fz = rot(0, 1, yaw)
        main = spec["blocks"][0]
        half_d = main["d"] * CELL * 0.5
        door = (pos[0] + fx * (half_d + 0.5), pos[1] + fz * (half_d + 0.5))
        dr.ellipse([P(door[0] - 0.45, door[1] - 0.45), P(door[0] + 0.45, door[1] + 0.45)], fill=(255, 230, 160))
    # паперті з колонами
    for cx, half in ((16.0, 7.0), (-15.0, 6.0)):
        for k in range(6 if half > 6.5 else 4):
            n = 6 if half > 6.5 else 4
            x = cx - half + 0.8 + (2 * half - 1.6) * k / (n - 1)
            dr.ellipse([P(x - 0.45, 54.6 - 0.45), P(x + 0.45, 54.6 + 0.45)], fill=(245, 240, 228), outline=(110, 100, 90))
    # ятки
    for x, z, yaw, color, goods in ctx["stalls"]:
        r = Rect(x, z, 1.7, 1.0, yaw)
        dr.polygon([P(*c) for c in r.corners()], fill=STALL_COLORS.get(color, (200, 160, 60)), outline=(70, 40, 20))
    # фонтан
    fx, fz = ctx["fountain"]
    dr.ellipse([P(fx - 3.9, fz - 3.9), P(fx + 3.9, fz + 3.9)], fill=(230, 226, 214), outline=(110, 100, 90), width=2)
    dr.ellipse([P(fx - 3.0, fz - 3.0), P(fx + 3.0, fz + 3.0)], fill=(86, 168, 214))
    # мур і вежі
    for a, b, c, d in ctx["town_wall"]:
        dr.line([P(a, b), P(c, d)], fill=(96, 88, 80), width=int(1.9 * S))
        dr.line([P(a, b), P(c, d)], fill=(176, 166, 152), width=int(1.2 * S))
    for x, z, kind in ctx["towers"]:
        r = 3.0 if kind == "gate" else 2.5
        dr.ellipse([P(x - r, z - r), P(x + r, z + r)], fill=(160, 150, 138), outline=(70, 62, 56), width=3)
        dr.ellipse([P(x - r * 0.55, z - r * 0.55), P(x + r * 0.55, z + r * 0.55)], fill=(150, 80, 66))
    # жителі
    for nid, (x, z, yaw) in ctx["npcs"].items():
        dr.ellipse([P(x - 0.9, z - 0.9), P(x + 0.9, z + 0.9)], fill=(255, 214, 40), outline=(60, 40, 0), width=2)
        txt = NPC_NAMES.get(nid, nid)
        dr.text(P(x, z + 2.0), txt, font=font(15), fill=(255, 240, 170), anchor="mm", stroke_width=3, stroke_fill=(40, 24, 8))
    for x, z, text, size in LABELS:
        dr.multiline_text(P(x, z), text, font=font(size), fill=(255, 255, 255), anchor="mm", align="center",
                          stroke_width=4, stroke_fill=(36, 24, 16))
    # шлях героя: від брами до порталу
    for z in range(112, 18, -5):
        dr.ellipse([P(-0.45, z - 0.45), P(0.45, z + 0.45)], fill=(255, 230, 120))
    dr.text((14, 10), "Прихисток — новий план (камера дивиться вгору по карті)", font=font(24), fill=(255, 255, 255),
            stroke_width=4, stroke_fill=(30, 20, 14))
    dr.text((14, H - 34), "Жовті крапки — прямий шлях від південної брами до порталу. Мури — з чотирма брамами.", font=font(18),
            fill=(255, 236, 160), stroke_width=4, stroke_fill=(30, 20, 14))
    im.save(path)
    print("план:", path, "будинків", len(town.houses), "ліхтарів", len(town.lamps))


def rot_point(r, lx, lz):
    dx, dz = rot(lx, lz, r.yaw)
    return (r.cx + dx, r.cz + dz)


def build_houses(ctx=None):
    return build(ctx or context()).houses


if __name__ == "__main__":
    import os
    import sys
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    render(sys.argv[1] if len(sys.argv) > 1 else "D:/RuneHorde_work/tmp/town_plan.png")
