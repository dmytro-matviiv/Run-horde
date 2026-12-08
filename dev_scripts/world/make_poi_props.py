# -*- coding: utf-8 -*-
"""Реквізит відкритого світу замість «коробок»: опудало, копиці, тюки, колоди, вогнище, смолоскип,
ліхтар, стяги, вказівник, менгіри, намети, юрта, сушарка, жаровня, горбок могили, живопліт,
вівтар, капуста й гарбузи. Усі на одній текстурі poi_atlas.png (UV у плитки).

blender -b --factory-startup -P make_poi_props.py -- <корінь проєкту> [прев'ю.png] [імена...]

Осі Blender: Z угору, лице предмета дивиться на −Y (у Godot — на +Z)."""
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
ROOT = ARGS[0].replace("\\", "/").rstrip("/")
PREVIEW = ARGS[1] if len(ARGS) > 1 and ARGS[1].endswith(".png") else ""
ONLY = [a for a in ARGS[1:] if not a.endswith(".png") and not a.startswith("turn=")]
TURN = float(next((a[5:] for a in ARGS if a.startswith("turn=")), "0"))
OUT = ROOT + "/assets/models/haven/poi/"

TILES = ["straw", "straw_dark", "canvas", "hide", "hide_dark", "wood", "wood_dark", "bark",
         "log_end", "burlap", "rope", "iron", "stone", "stone_dark", "soil", "bone",
         "red", "blue", "green", "black", "gold", "leaf", "leaf_light", "cabbage",
         "pumpkin", "stem", "ember", "dark", "skin", "flower", "herb", "meat"]
GRID = 8
PAD = 3.0 / 512.0

UP = Vector((0, 0, 1))


def tile_rect(name):
    i = TILES.index(name)
    col, row = i % GRID, i // GRID
    u0, u1 = col / GRID + PAD, (col + 1) / GRID - PAD
    v1, v0 = 1.0 - row / GRID - PAD, 1.0 - (row + 1) / GRID + PAD
    return u0, v0, u1, v1


class Prop:
    def __init__(self, seed=1):
        self.v = []
        self.f = []
        self.uv = []
        self.mat = []
        self.smooth = []
        self.rng = random.Random(seed)

    # ---------------- основа
    def face(self, pts, tile, inside=None, glow=False, smooth=False, uvs=None, double=False):
        pts = [Vector(p) for p in pts]
        n = Vector((0, 0, 0))
        for i in range(len(pts)):
            a, b = pts[i], pts[(i + 1) % len(pts)]
            n += Vector(((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y)))
        if n.length < 1e-9:
            return
        center = sum(pts, Vector()) / len(pts)
        order = list(range(len(pts)))
        if inside is not None and n.dot(center - Vector(inside)) < 0:
            order.reverse()
        if uvs is None:
            uvs = self._planar(pts, n, tile)
        self._push([pts[i] for i in order], [uvs[i] for i in order], glow, smooth)
        if double:
            self._push([pts[i] for i in reversed(order)], [uvs[i] for i in reversed(order)], glow, smooth)

    def _push(self, pts, uvs, glow, smooth):
        base = len(self.v)
        self.v.extend(pts)
        self.f.append([base + i for i in range(len(pts))])
        self.uv.append(uvs)
        self.mat.append(1 if glow else 0)
        self.smooth.append(smooth)

    def _planar(self, pts, n, tile):
        an = Vector((abs(n.x), abs(n.y), abs(n.z)))
        if an.z >= an.x and an.z >= an.y:
            ab = [(p.x, p.y) for p in pts]
        elif an.x >= an.y:
            ab = [(p.y, p.z) for p in pts]
        else:
            ab = [(p.x, p.z) for p in pts]
        amin = min(a for a, _ in ab)
        bmin = min(b for _, b in ab)
        ex = max(max(a for a, _ in ab) - amin, 1e-3)
        ey = max(max(b for _, b in ab) - bmin, 1e-3)
        ref = max(ex, ey, 0.9)
        u0, v0, u1, v1 = tile_rect(tile)
        ox = self.rng.random() * (1.0 - ex / ref)
        oy = self.rng.random() * (1.0 - ey / ref)
        return [(u0 + (u1 - u0) * ((a - amin) / ref + ox), v0 + (v1 - v0) * ((b - bmin) / ref + oy)) for a, b in ab]

    # ---------------- фігури
    def box(self, center, size, tile, rot=None, jitter=0.0, bevel=0.0):
        c = Vector(center)
        r = rot if rot is not None else Matrix.Identity(3)
        hx, hy, hz = size[0] / 2.0, size[1] / 2.0, size[2] / 2.0
        if bevel > 0.0:
            self._bevel_box(c, r, hx, hy, hz, bevel, tile)
            return
        p = []
        for sz in (-1, 1):
            for sy in (-1, 1):
                for sx in (-1, 1):
                    q = Vector((sx * hx, sy * hy, sz * hz))
                    if jitter:
                        q += Vector((self.rng.uniform(-jitter, jitter) for _ in range(3)))
                    p.append(c + r @ q)
        for quad in ((0, 1, 3, 2), (4, 5, 7, 6), (0, 1, 5, 4), (2, 3, 7, 6), (0, 2, 6, 4), (1, 3, 7, 5)):
            self.face([p[i] for i in quad], tile, inside=c)

    def _bevel_box(self, c, r, hx, hy, hz, b, tile):
        def pt(sx, sy, sz, axis):
            x = hx if axis == 0 else hx - b
            y = hy if axis == 1 else hy - b
            z = hz if axis == 2 else hz - b
            return c + r @ Vector((sx * x, sy * y, sz * z))
        for s in (-1, 1):
            self.face([pt(s, -1, -1, 0), pt(s, 1, -1, 0), pt(s, 1, 1, 0), pt(s, -1, 1, 0)], tile, inside=c)
            self.face([pt(-1, s, -1, 1), pt(1, s, -1, 1), pt(1, s, 1, 1), pt(-1, s, 1, 1)], tile, inside=c)
            self.face([pt(-1, -1, s, 2), pt(1, -1, s, 2), pt(1, 1, s, 2), pt(-1, 1, s, 2)], tile, inside=c)
        for sy in (-1, 1):
            for sz in (-1, 1):
                self.face([pt(-1, sy, sz, 1), pt(1, sy, sz, 1), pt(1, sy, sz, 2), pt(-1, sy, sz, 2)], tile, inside=c)
        for sx in (-1, 1):
            for sz in (-1, 1):
                self.face([pt(sx, -1, sz, 0), pt(sx, 1, sz, 0), pt(sx, 1, sz, 2), pt(sx, -1, sz, 2)], tile, inside=c)
        for sx in (-1, 1):
            for sy in (-1, 1):
                self.face([pt(sx, sy, -1, 0), pt(sx, sy, 1, 0), pt(sx, sy, 1, 1), pt(sx, sy, -1, 1)], tile, inside=c)
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    self.face([pt(sx, sy, sz, 0), pt(sx, sy, sz, 1), pt(sx, sy, sz, 2)], tile, inside=c)

    def tube(self, p0, p1, r0, r1, segs, tile, cap_tile=None, caps=True, smooth=True, jitter=0.0, glow=False):
        p0, p1 = Vector(p0), Vector(p1)
        axis = (p1 - p0)
        if axis.length < 1e-6:
            return
        axis.normalize()
        side = axis.orthogonal().normalized()
        other = axis.cross(side)
        ring0, ring1 = [], []
        for k in range(segs):
            a = math.tau * k / segs
            d = side * math.cos(a) + other * math.sin(a)
            j0 = 1.0 + self.rng.uniform(-jitter, jitter)
            j1 = 1.0 + self.rng.uniform(-jitter, jitter)
            ring0.append(p0 + d * r0 * j0)
            ring1.append(p1 + d * r1 * j1)
        u0, v0, u1, v1 = tile_rect(tile)
        length = (p1 - p0).length
        vspan = min(1.0, length / 1.2)
        for k in range(segs):
            n = (k + 1) % segs
            uvk = u0 + (u1 - u0) * k / segs
            uvn = u0 + (u1 - u0) * (k + 1) / segs
            top = v0 + (v1 - v0) * vspan
            mid = (p0 + p1) * 0.5
            if r1 < 1e-4:
                self.face([ring0[k], ring0[n], p1], tile, inside=mid, smooth=smooth, glow=glow,
                          uvs=[(uvk, v0), (uvn, v0), ((uvk + uvn) / 2, top)])
            else:
                self.face([ring0[k], ring0[n], ring1[n], ring1[k]], tile, inside=mid, smooth=smooth, glow=glow,
                          uvs=[(uvk, v0), (uvn, v0), (uvn, top), (uvk, top)])
        if caps:
            for ring, point, radius, other_end in ((ring0, p0, r0, p1), (ring1, p1, r1, p0)):
                if radius < 1e-4:
                    continue
                name = cap_tile or tile
                cu0, cv0, cu1, cv1 = tile_rect(name)
                cx, cy = (cu0 + cu1) / 2, (cv0 + cv1) / 2
                rx, ry = (cu1 - cu0) / 2, (cv1 - cv0) / 2
                uvs = [(cx + math.cos(math.tau * k / segs) * rx, cy + math.sin(math.tau * k / segs) * ry) for k in range(segs)]
                self.face(ring, name, inside=other_end, uvs=uvs, glow=glow)

    def lathe(self, profile, segs, tile, center=(0, 0, 0), jitter=0.0, scale_y=1.0, smooth=True, cap_top=True,
              cap_tile=None, glow=False, twist=0.0):
        """profile — [(радіус, висота), ...] знизу вгору."""
        c = Vector(center)
        rings = []
        for i, (r, z) in enumerate(profile):
            ring = []
            for k in range(segs):
                a = math.tau * k / segs + twist * i
                rr = r * (1.0 + (self.rng.uniform(-jitter, jitter) if r > 0.02 else 0.0))
                ring.append(c + Vector((math.cos(a) * rr, math.sin(a) * rr * scale_y, z)))
            rings.append(ring)
        u0, v0, u1, v1 = tile_rect(tile)
        zmin = min(z for _, z in profile)
        zmax = max(z for _, z in profile)
        span = max(zmax - zmin, 1e-3)
        for i in range(len(rings) - 1):
            va = v0 + (v1 - v0) * (profile[i][1] - zmin) / span
            vb = v0 + (v1 - v0) * (profile[i + 1][1] - zmin) / span
            # назовні — праворуч від напрямку профілю (так і опуклі боки, і увігнуті чаші дивляться вірно)
            nr = profile[i + 1][1] - profile[i][1]
            nz = -(profile[i + 1][0] - profile[i][0])
            length = math.hypot(nr, nz) or 1.0
            nr, nz = nr / length, nz / length
            for k in range(segs):
                n = (k + 1) % segs
                ua = u0 + (u1 - u0) * k / segs
                ub = u0 + (u1 - u0) * (k + 1) / segs
                quad = [rings[i][k], rings[i][n], rings[i + 1][n], rings[i + 1][k]]
                a = math.tau * (k + 0.5) / segs + twist * i
                out = Vector((math.cos(a) * nr, math.sin(a) * nr, nz))
                self.face(quad, tile, inside=sum(quad, Vector()) / 4.0 - out, smooth=smooth,
                          uvs=[(ua, va), (ub, va), (ub, vb), (ua, vb)], glow=glow)
        if cap_top and profile[-1][0] > 0.01:
            self.face(rings[-1], cap_tile or tile, inside=c + Vector((0, 0, zmin - 1.0)), glow=glow)
        return rings

    def rock(self, center, radii, tile, jitter=0.22, segs=7, rings=4):
        c = Vector(center)
        prof = []
        for i in range(rings + 1):
            a = -math.pi / 2 + math.pi * i / rings
            prof.append((max(0.0, math.cos(a)), math.sin(a)))
        grid = []
        twist = self.rng.uniform(0, math.tau)
        for r, z in prof:
            ring = []
            for k in range(segs):
                a = math.tau * k / segs + twist
                j = 1.0 + self.rng.uniform(-jitter, jitter)
                ring.append(c + Vector((math.cos(a) * r * radii[0] * j, math.sin(a) * r * radii[1] * j,
                                        z * radii[2] * (1.0 + self.rng.uniform(-jitter, jitter) * 0.5))))
            grid.append(ring)
        for i in range(len(grid) - 1):
            for k in range(segs):
                n = (k + 1) % segs
                quad = [grid[i][k], grid[i][n], grid[i + 1][n], grid[i + 1][k]]
                if prof[i][0] < 1e-3:
                    quad = [grid[i][k], grid[i + 1][n], grid[i + 1][k]]
                elif prof[i + 1][0] < 1e-3:
                    quad = [grid[i][k], grid[i][n], grid[i + 1][k]]
                self.face(quad, tile, inside=c)

    def blade(self, base, tip, width, tile):
        base, tip = Vector(base), Vector(tip)
        d = tip - base
        side = d.cross(UP)
        if side.length < 1e-5:
            side = Vector((1, 0, 0))
        side.normalize()
        self.face([base - side * width / 2, base + side * width / 2, tip], tile, double=True)

    def tuft(self, at, direction, count, length, tile, spread=0.6, width=0.035):
        at, direction = Vector(at), Vector(direction).normalized()
        for _ in range(count):
            d = direction + Vector((self.rng.uniform(-spread, spread), self.rng.uniform(-spread, spread),
                                    self.rng.uniform(-spread, spread)))
            d.normalize()
            self.blade(at, at + d * length * self.rng.uniform(0.6, 1.25), width, tile)

    def rope(self, points, radius, tile="rope", segs=4):
        for a, b in zip(points, points[1:]):
            self.tube(a, b, radius, radius, segs, tile, caps=False, smooth=False)

    def ring(self, center, radius, thick, tile="rope", segs=12, scale_y=1.0):
        c = Vector(center)
        pts = [c + Vector((math.cos(math.tau * k / segs) * radius, math.sin(math.tau * k / segs) * radius * scale_y, 0))
               for k in range(segs + 1)]
        self.rope(pts, thick, tile)

    # ---------------- у файл
    def to_object(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([tuple(v) for v in self.v], [], self.f)
        layer = mesh.uv_layers.new(name="UVMap")
        li = 0
        for uvs in self.uv:
            for uv in uvs:
                layer.uv[li].vector = uv
                li += 1
        mesh.materials.append(material("poi_atlas", False))
        mesh.materials.append(material("poi_glow", True))
        for poly, mi, smooth in zip(mesh.polygons, self.mat, self.smooth):
            poly.material_index = mi
            poly.use_smooth = smooth
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


_materials = {}


def material(name, glow):
    if name in _materials:
        return _materials[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nodes = m.node_tree.nodes
    bsdf = nodes["Principled BSDF"]
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(ROOT + "/assets/textures/world/poi_atlas.png")
    m.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.92
    # односторонні грані (у грі так дешевше); тонкі речі мають обидва боки самою геометрією
    m.use_backface_culling = True
    if glow:
        m.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 2.2
    _materials[name] = m
    return m


def rz(a):
    return Matrix.Rotation(a, 3, "Z")


def rx(a):
    return Matrix.Rotation(a, 3, "X")


def ry(a):
    return Matrix.Rotation(a, 3, "Y")


# ============================================================ предмети

def scarecrow():
    p = Prop(11)
    p.tube((0, 0, -0.1), (0, 0, 1.75), 0.07, 0.055, 7, "wood_dark", cap_tile="log_end")
    p.tube((-0.82, 0, 1.47), (0.82, 0, 1.43), 0.045, 0.04, 6, "wood", cap_tile="log_end")
    # сорочка й рукави
    p.lathe([(0.2, 0.92), (0.27, 1.02), (0.23, 1.3), (0.26, 1.5), (0.12, 1.6)], 10, "blue", scale_y=0.68, jitter=0.05)
    for s in (-1, 1):
        p.tube((s * 0.18, 0, 1.47), (s * 0.68, 0, 1.42), 0.115, 0.075, 8, "blue", caps=False, jitter=0.08)
        p.tuft((s * 0.66, 0, 1.42), (s, 0, -0.25), 22, 0.24, "straw", spread=0.55)
        p.ring((s * 0.66, 0, 1.42), 0.08, 0.012)
    # латки
    for (x, z, w, h, t) in ((-0.09, 1.34, 0.12, 0.13, "red"), (0.1, 1.12, 0.14, 0.11, "gold"), (0.07, 1.42, 0.08, 0.08, "green")):
        p.box((x, -0.178, z), (w, 0.02, h), t, rot=ry(p.rng.uniform(-0.2, 0.2)))
    p.ring((0, 0, 1.03), 0.27, 0.025, "rope", scale_y=0.68)
    p.tuft((0, 0, 0.97), (0, 0, -1), 46, 0.3, "straw", spread=0.75, width=0.045)
    p.tuft((0, 0, 1.58), (0, 0, 1), 20, 0.13, "straw", spread=1.2)
    # голова-мішок з обличчям
    p.lathe([(0.09, 1.57), (0.19, 1.65), (0.22, 1.78), (0.19, 1.9), (0.1, 1.98)], 11, "burlap", jitter=0.04)
    p.ring((0, 0, 1.61), 0.12, 0.018)
    for ex in (-0.08, 0.08):
        for ang in (0.75, -0.75):
            p.box((ex, -0.212, 1.81), (0.075, 0.012, 0.017), "dark", rot=ry(ang))
    for k in range(5):
        x = -0.08 + k * 0.04
        p.box((x, -0.212, 1.70 + (0.012 if k % 2 else -0.012)), (0.048, 0.012, 0.014), "dark", rot=ry(0.5 if k % 2 else -0.5))
    # капелюх
    p.lathe([(0.4, 1.925), (0.38, 1.955), (0.2, 1.96)], 12, "hide_dark", cap_top=False)
    p.lathe([(0.205, 1.945), (0.17, 2.1), (0.1, 2.2), (0.015, 2.23)], 12, "hide_dark", jitter=0.03)
    p.lathe([(0.212, 1.965), (0.2, 2.02)], 12, "red", cap_top=False)
    p.lathe([(0.19, 1.93), (0.385, 1.922)], 12, "straw_dark", cap_top=False)
    # ворона на перекладині
    p.rock((0.52, 0.0, 1.57), (0.085, 0.14, 0.085), "black", jitter=0.08)
    p.rock((0.52, -0.12, 1.66), (0.055, 0.06, 0.055), "black", jitter=0.05)
    p.tube((0.52, -0.17, 1.66), (0.52, -0.25, 1.64), 0.022, 0.0, 5, "gold", caps=False)
    p.face([(0.46, 0.1, 1.59), (0.58, 0.1, 1.59), (0.55, 0.32, 1.54), (0.49, 0.32, 1.54)], "black", double=True)
    return p


def haystack(seed=3):
    p = Prop(seed)
    prof = [(1.22, -0.05), (1.36, 0.3), (1.3, 0.72), (1.08, 1.18), (0.78, 1.58), (0.44, 1.88), (0.16, 2.05), (0.02, 2.1)]
    p.lathe(prof, 16, "straw", jitter=0.07, smooth=False)
    for _ in range(150):
        i = p.rng.randrange(0, len(prof) - 1)
        t = p.rng.random()
        r = prof[i][0] + (prof[i + 1][0] - prof[i][0]) * t
        z = prof[i][1] + (prof[i + 1][1] - prof[i][1]) * t
        a = p.rng.uniform(0, math.tau)
        at = Vector((math.cos(a) * r * 0.97, math.sin(a) * r * 0.97, max(0.04, z)))
        out = Vector((math.cos(a), math.sin(a), p.rng.uniform(-1.1, 0.1)))
        p.blade(at, at + out.normalized() * p.rng.uniform(0.18, 0.36), 0.04, p.rng.choice(["straw", "straw", "straw_dark"]))
    p.tube((0, 0, 1.9), (0.06, 0.02, 2.5), 0.045, 0.035, 6, "wood_dark", cap_tile="log_end")
    p.tuft((0, 0, 2.02), (0, 0, 1), 26, 0.28, "straw", spread=1.1)
    for z, r in ((0.62, 1.34), (1.34, 0.97)):
        p.ring((0, 0, z), r, 0.022, "rope", segs=18)
    # сіно, що осипалось довкола
    for _ in range(70):
        a = p.rng.uniform(0, math.tau)
        d = p.rng.uniform(1.25, 1.75)
        at = Vector((math.cos(a) * d, math.sin(a) * d, 0.02))
        b = at + Vector((p.rng.uniform(-0.2, 0.2), p.rng.uniform(-0.2, 0.2), p.rng.uniform(0.0, 0.05)))
        p.blade(at, b, 0.045, "straw")
    return p


def hay_bale():
    p = Prop(5)
    p.box((0, 0, 0.3), (1.0, 0.62, 0.58), "straw", bevel=0.09)
    for x in (-0.24, 0.24):
        pts = [(x, -0.33, 0.06), (x, -0.33, 0.54), (x, -0.26, 0.62), (x, 0.26, 0.62), (x, 0.33, 0.54), (x, 0.33, 0.06)]
        p.rope(pts, 0.016)
    for s in (-1, 1):
        for _ in range(30):
            at = Vector((s * 0.5, p.rng.uniform(-0.27, 0.27), p.rng.uniform(0.07, 0.53)))
            p.blade(at, at + Vector((s * p.rng.uniform(0.05, 0.16), p.rng.uniform(-0.08, 0.08), p.rng.uniform(-0.08, 0.08))), 0.03, "straw")
    return p


def log_pile(rows=4, seed=7):
    p = Prop(seed)
    radius = 0.165
    for row in range(rows):
        count = rows - row
        for k in range(count):
            x = (k - (count - 1) * 0.5) * 0.335 + p.rng.uniform(-0.012, 0.012)
            z = radius - 0.01 + row * 0.285
            half = 0.8 + p.rng.uniform(-0.05, 0.06)
            shift = p.rng.uniform(-0.04, 0.04)
            r = radius * p.rng.uniform(0.9, 1.04)
            p.tube((x, -half + shift, z), (x, half + shift, z), r, r * 0.96, 9, "bark", cap_tile="log_end", jitter=0.06)
    edge = (rows - 1) * 0.5 * 0.335 + radius + 0.06
    for s in (-1, 1):
        for y in (-0.5, 0.5):
            p.tube((s * edge, y, -0.1), (s * (edge + 0.02), y, 0.55), 0.045, 0.035, 6, "wood_dark", cap_tile="log_end")
    return p


def campfire():
    p = Prop(9)
    p.lathe([(0.6, 0.0), (0.52, 0.045), (0.2, 0.07)], 14, "soil", jitter=0.07)
    p.lathe([(0.26, 0.068), (0.12, 0.1)], 9, "dark", jitter=0.12)
    for k in range(11):
        a = math.tau * k / 11 + p.rng.uniform(-0.1, 0.1)
        d = 0.64 + p.rng.uniform(-0.03, 0.04)
        s = p.rng.uniform(0.85, 1.2)
        p.rock((math.cos(a) * d, math.sin(a) * d, 0.08), (0.17 * s, 0.15 * s, 0.13 * s),
               p.rng.choice(["stone", "stone", "stone_dark"]))
    for k in range(5):
        a = math.tau * k / 5 + 0.3
        foot = (math.cos(a) * 0.46, math.sin(a) * 0.46, 0.07)
        top = (math.cos(a + 2.6) * 0.09, math.sin(a + 2.6) * 0.09, 0.46 + p.rng.uniform(-0.05, 0.07))
        p.tube(foot, top, 0.075, 0.055, 7, "bark", cap_tile="log_end", jitter=0.1)
    for _ in range(16):
        a = p.rng.uniform(0, math.tau)
        d = p.rng.uniform(0.02, 0.3)
        s = p.rng.uniform(0.03, 0.065)
        p.face([(math.cos(a) * d - s, math.sin(a) * d, 0.11), (math.cos(a) * d, math.sin(a) * d - s, 0.1),
                (math.cos(a) * d + s, math.sin(a) * d, 0.13), (math.cos(a) * d, math.sin(a) * d + s, 0.105)],
               "ember", inside=(math.cos(a) * d, math.sin(a) * d, -1), glow=True)
    return p


def spit():
    """Рожен над вогнищем: дві рогачки, жердина й шматок м'яса."""
    p = Prop(10)
    for s in (-1, 1):
        p.tube((s * 0.82, 0, -0.05), (s * 0.82, 0, 0.82), 0.04, 0.035, 6, "wood_dark")
        p.tube((s * 0.82, 0, 0.8), (s * 0.82, -0.1, 0.95), 0.03, 0.02, 5, "wood_dark")
        p.tube((s * 0.82, 0, 0.8), (s * 0.82, 0.1, 0.95), 0.03, 0.02, 5, "wood_dark")
    p.tube((-0.95, 0, 0.87), (0.95, 0, 0.87), 0.025, 0.025, 6, "wood", cap_tile="log_end")
    first = len(p.v)
    p.lathe([(0.02, -0.24), (0.13, -0.16), (0.17, 0.02), (0.12, 0.18), (0.02, 0.25)], 9, "meat", jitter=0.12)
    # поверхню обертання кладемо вздовж жердини: поворот навколо Y (вісь Z → X)
    for v in p.v[first:]:
        x, y, z = v.x, v.y, v.z
        v.x, v.y, v.z = z, y, 0.87 - x
    return p


def torch():
    p = Prop(13)
    for k in range(5):
        a = math.tau * k / 5
        p.rock((math.cos(a) * 0.14, math.sin(a) * 0.14, 0.04), (0.1, 0.09, 0.08), "stone_dark")
    p.tube((0, 0, -0.05), (0, 0, 2.05), 0.065, 0.05, 7, "wood_dark")
    p.lathe([(0.06, 1.86), (0.1, 1.93), (0.095, 2.08), (0.06, 2.14)], 9, "burlap", jitter=0.07)
    for z in (1.9, 2.06):
        p.ring((0, 0, z), 0.1, 0.012, "rope", segs=9)
    p.ring((0, 0, 2.02), 0.16, 0.018, "iron", segs=10)
    p.ring((0, 0, 2.2), 0.19, 0.018, "iron", segs=10)
    for k in range(5):
        a = math.tau * k / 5
        p.rope([(math.cos(a) * 0.07, math.sin(a) * 0.07, 1.82), (math.cos(a) * 0.16, math.sin(a) * 0.16, 2.02),
                (math.cos(a) * 0.19, math.sin(a) * 0.19, 2.2)], 0.014, "iron")
    for _ in range(6):
        a = p.rng.uniform(0, math.tau)
        d = p.rng.uniform(0.0, 0.06)
        p.rock((math.cos(a) * d, math.sin(a) * d, 2.17), (0.045, 0.045, 0.035), "ember")
    return p


def lantern_head(p, z, s=1.0):
    p.lathe([(0.1 * s, z - 0.04 * s), (0.19 * s, z), (0.19 * s, z + 0.03 * s)], 6, "iron", smooth=False)
    p.lathe([(0.15 * s, z + 0.03 * s), (0.17 * s, z + 0.32 * s)], 6, "flower", smooth=False, cap_top=False, glow=True)
    for k in range(6):
        a = math.tau * k / 6
        p.tube((math.cos(a) * 0.155 * s, math.sin(a) * 0.155 * s, z + 0.02 * s),
               (math.cos(a) * 0.178 * s, math.sin(a) * 0.178 * s, z + 0.33 * s), 0.016 * s, 0.016 * s, 4, "iron", caps=False)
    p.lathe([(0.25 * s, z + 0.32 * s), (0.2 * s, z + 0.36 * s), (0.07 * s, z + 0.5 * s), (0.015 * s, z + 0.53 * s)], 6, "iron", smooth=False)
    p.rock((0, 0, z + 0.57 * s), (0.04 * s, 0.04 * s, 0.05 * s), "gold", jitter=0.0, segs=6, rings=3)


def lamp_post():
    p = Prop(15)
    p.lathe([(0.24, -0.05), (0.23, 0.12), (0.17, 0.16), (0.14, 0.38), (0.1, 0.42)], 8, "stone", smooth=False)
    p.tube((0, 0, 0.4), (0, 0, 2.32), 0.075, 0.058, 8, "wood_dark")
    for z in (0.5, 2.2):
        p.ring((0, 0, z), 0.085, 0.018, "iron", segs=8)
    for k in range(4):
        a = math.tau * k / 4 + math.pi / 4
        p.rope([(math.cos(a) * 0.06, math.sin(a) * 0.06, 2.08), (math.cos(a) * 0.15, math.sin(a) * 0.15, 2.26),
                (math.cos(a) * 0.1, math.sin(a) * 0.1, 2.34)], 0.013, "iron")
    lantern_head(p, 2.36)
    return p


def lantern():
    p = Prop(16)
    lantern_head(p, 0.04, 1.15)
    return p


def banner(color, emblem, seed=17):
    p = Prop(seed)
    p.lathe([(0.24, -0.05), (0.22, 0.12), (0.12, 0.17)], 8, "stone", smooth=False)
    p.tube((0, 0, 0.1), (0, 0, 4.0), 0.062, 0.048, 8, "wood_dark")
    p.rock((0, 0, 4.1), (0.085, 0.085, 0.11), "gold", jitter=0.0, segs=8, rings=4)
    p.tube((-0.62, -0.06, 3.84), (0.62, -0.06, 3.84), 0.032, 0.032, 6, "wood", cap_tile="log_end")
    for s in (-1, 1):
        p.rock((s * 0.65, -0.06, 3.84), (0.05, 0.05, 0.05), "gold", jitter=0.0, segs=6, rings=3)
    w, top, drop = 1.0, 3.82, 1.85

    def at(u, v, lift=0.0):
        wave = math.sin(v * 5.2 + u * 2.4) * 0.055 * v
        x = (u - 0.5) * w
        z = top - v * drop
        if v > 0.999:
            z += 0.34 * (1.0 - abs(u - 0.5) * 2.0)     # «ластівчин хвіст»
        return (x, -0.1 + wave - lift, z)

    cols, rows = 6, 7
    for i in range(cols):
        for j in range(rows):
            u0, u1 = i / cols, (i + 1) / cols
            v0, v1 = j / rows, (j + 1) / rows
            tile = "gold" if j == 0 or i == 0 or i == cols - 1 else color
            p.face([at(u0, v0), at(u1, v0), at(u1, v1), at(u0, v1)], tile, double=True)

    def mark(shape, tile, lift):
        pts = [at(u, v, lift) for u, v in shape]
        p.face(pts, tile, inside=(0, 1, 3), double=False)
        back = [at(u, v, -lift) for u, v in shape]
        p.face(back, tile, inside=(0, -1, 3), double=False)

    if emblem == "shield":
        mark([(0.28, 0.24), (0.72, 0.24), (0.68, 0.46), (0.5, 0.58), (0.32, 0.46)], "gold", 0.012)
        mark([(0.38, 0.3), (0.62, 0.3), (0.6, 0.43), (0.5, 0.5), (0.4, 0.43)], color, 0.022)
    elif emblem == "sword":
        mark([(0.47, 0.18), (0.53, 0.18), (0.53, 0.54), (0.5, 0.62), (0.47, 0.54)], "bone", 0.016)
        mark([(0.32, 0.3), (0.68, 0.3), (0.68, 0.35), (0.32, 0.35)], "gold", 0.024)
    else:   # череп
        mark([(0.34, 0.24), (0.66, 0.24), (0.7, 0.36), (0.6, 0.46), (0.4, 0.46), (0.3, 0.36)], "bone", 0.014)
        mark([(0.43, 0.46), (0.57, 0.46), (0.55, 0.54), (0.45, 0.54)], "bone", 0.014)
        for u in (0.41, 0.59):
            mark([(u - 0.05, 0.31), (u + 0.05, 0.31), (u + 0.03, 0.39), (u - 0.03, 0.39)], "black", 0.026)
    return p


def sign_pole():
    p = Prop(19)
    for k in range(6):
        a = math.tau * k / 6
        p.rock((math.cos(a) * 0.2, math.sin(a) * 0.2, 0.05), (0.13, 0.12, 0.1), "stone")
    p.tube((0, 0, -0.05), (0, 0, 2.68), 0.095, 0.075, 7, "wood_dark")
    p.lathe([(0.13, 2.66), (0.12, 2.72), (0.02, 2.86)], 7, "wood", smooth=False)
    return p


def sign_board():
    """Дошка-стрілка: вістрям на −Y (у Godot +Z), центр — у початку координат."""
    p = Prop(21)
    t, h = 0.035, 0.155
    outline = [(0.55, -h), (-0.45, -h), (-0.68, 0.0), (-0.45, h), (0.55, h), (0.5, 0.05), (0.56, -0.03)]
    for s in (-1, 1):
        p.face([(s * t, y, z) for y, z in outline], "wood", inside=(0, 0, 0))
    for i in range(len(outline)):
        a, b = outline[i], outline[(i + 1) % len(outline)]
        p.face([(-t, a[0], a[1]), (t, a[0], a[1]), (t, b[0], b[1]), (-t, b[0], b[1])], "wood_dark", inside=(0, 0, 0))
    for s in (-1, 1):
        for y in (-0.36, -0.14, 0.08, 0.28):
            p.box((s * (t + 0.004), y, 0.015 * (1 if y > 0 else -1)), (0.006, 0.17, 0.04), "dark")
        p.rock((s * t, 0.46, 0.0), (0.02, 0.03, 0.03), "iron", jitter=0.0, segs=6, rings=2)
    return p


def menhir(seed, runes=False):
    p = Prop(seed)
    segs = 7
    lean = Vector((p.rng.uniform(-0.12, 0.12), p.rng.uniform(-0.08, 0.08), 0))
    prof = [(0.64, -0.3), (0.58, 0.25), (0.52, 0.85), (0.5, 1.45), (0.4, 2.05), (0.24, 2.42)]
    rings = []
    twist = p.rng.uniform(0, math.tau)
    for r, z in prof:
        ring = []
        for k in range(segs):
            a = math.tau * k / segs + twist
            j = 1.0 + p.rng.uniform(-0.16, 0.16)
            ring.append(Vector((math.cos(a) * r * j, math.sin(a) * r * j * 0.72, z + p.rng.uniform(-0.07, 0.07))) + lean * max(0.0, z) / 2.4)
        rings.append(ring)
    for i in range(len(rings) - 1):
        inside = Vector((0, 0, (prof[i][1] + prof[i + 1][1]) / 2)) + lean * 0.5
        for k in range(segs):
            n = (k + 1) % segs
            p.face([rings[i][k], rings[i][n], rings[i + 1][n], rings[i + 1][k]], "stone", inside=inside)
    peak = Vector((lean.x * 1.4, lean.y, 2.62))
    for k in range(segs):
        n = (k + 1) % segs
        p.face([rings[-1][k], rings[-1][n], peak], "stone", inside=(0, 0, 2.0))
    # мох біля землі
    for _ in range(9):
        a = p.rng.uniform(0, math.tau)
        z = p.rng.uniform(0.02, 0.5)
        p.rock((math.cos(a) * 0.54, math.sin(a) * 0.39, z), (0.13, 0.1, 0.09), "leaf", jitter=0.35, segs=6, rings=2)
    for k in range(5):
        a = math.tau * k / 5
        p.rock((math.cos(a) * 0.72, math.sin(a) * 0.55, 0.04), (0.16, 0.13, 0.1), "stone_dark")
    if runes:
        strokes = [[(-0.09, 1.72), (0.0, 1.9), (0.09, 1.72)], [(0.0, 1.9), (0.0, 1.5)], [(-0.1, 1.28), (0.1, 1.12), (-0.1, 0.96)],
                   [(0.1, 1.28), (0.1, 0.92)]]
        for line in strokes:
            for (x0, z0), (x1, z1) in zip(line, line[1:]):
                y0 = -0.4 + 0.03 * z0
                y1 = -0.4 + 0.03 * z1
                d = Vector((x1 - x0, 0, z1 - z0)).normalized()
                side = Vector((-d.z, 0, d.x)) * 0.022
                a, b = Vector((x0, y0, z0)), Vector((x1, y1, z1))
                p.face([a - side, b - side, b + side, a + side], "cabbage", inside=(0, 1, 1), glow=True)
    return p


def tent(cloth, seed=23, patch="hide"):
    p = Prop(seed)
    w, l, h = 3.4, 4.2, 2.3
    hw, hl = w / 2, l / 2
    ls, hs = 5, 3

    def surf(side, u, v):
        # u: 0 перед … 1 зад; v: 0 земля … 1 гребінь
        y = -hl + l * u
        ridge = h - 0.16 * math.sin(math.pi * u)
        sag = math.sin(math.pi * v) * (0.14 + 0.05 * math.sin(math.pi * u * 4))
        x = side * (hw * (1.0 - v) - sag * 0.8)
        z = ridge * v - sag * 0.35
        return Vector((x, y, max(0.0, z)))

    for side in (-1, 1):
        for i in range(ls):
            for j in range(hs):
                u0, u1 = i / ls, (i + 1) / ls
                v0, v1 = j / hs, (j + 1) / hs
                p.face([surf(side, u0, v0), surf(side, u1, v0), surf(side, u1, v1), surf(side, u0, v1)], cloth, double=True)
        # латки
        for (u, v) in ((0.28, 0.45), (0.7, 0.25)):
            quad = [surf(side, u - 0.07, v - 0.09), surf(side, u + 0.07, v - 0.07), surf(side, u + 0.06, v + 0.1), surf(side, u - 0.08, v + 0.08)]
            p.face([q + Vector((side * 0.02, 0, 0.012)) for q in quad], patch, inside=(0, 0, 0.5))
        # кант по низу
        p.rope([surf(side, i / ls, 0.015) for i in range(ls + 1)], 0.035, "hide_dark")
    # задня стінка
    p.face([surf(-1, 1, 0), surf(1, 1, 0), surf(1, 1, 0.5), surf(1, 1, 1), surf(-1, 1, 0.5)], cloth, inside=(0, 0, 1))
    # передні поли, відгорнуті в боки
    apex = surf(1, 0, 1)
    for side in (-1, 1):
        foot = surf(side, 0, 0)
        mid = surf(side, 0, 0.5)
        inner = Vector((side * 0.86, -hl - 0.16, 0.02))
        tie = Vector((side * 0.66, -hl - 0.08, 0.98))
        p.face([foot, inner, tie, mid], cloth, double=True)
        p.face([mid, tie, apex], cloth, double=True)
        p.rope([tie, tie + Vector((side * 0.16, -0.04, -0.1))], 0.016)
    # темне нутро й підстилка
    p.face([(-hw * 0.86, -hl + 0.55, 0.01), (hw * 0.86, -hl + 0.55, 0.01), (0, -hl + 0.55, h * 0.9)], "dark", inside=(0, 0, 0.8))
    p.face([(-hw * 0.8, -hl, 0.015), (hw * 0.8, -hl, 0.015), (hw * 0.8, -hl + 0.55, 0.015), (-hw * 0.8, -hl + 0.55, 0.015)], "hide_dark", inside=(0, 0, -1))
    p.tube((-0.55, -hl + 0.28, 0.1), (0.1, -hl + 0.34, 0.1), 0.1, 0.1, 8, "red", cap_tile="burlap")
    # жердини: гребінь і перехрещені спереду й ззаду
    p.tube((0, -hl - 0.35, h + 0.02), (0, -hl + 0.2, h - 0.02), 0.05, 0.05, 6, "wood_dark", cap_tile="log_end")
    p.tube((0, hl - 0.2, h - 0.02), (0, hl + 0.35, h + 0.02), 0.05, 0.05, 6, "wood_dark", cap_tile="log_end")
    for y in (-hl - 0.04, hl + 0.04):
        for side in (-1, 1):
            p.tube((side * (hw + 0.06), y, -0.05), (-side * 0.26, y, h + 0.36), 0.048, 0.034, 6, "wood_dark")
    # відтяжки й кілки
    for (sx, sy) in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
        top = Vector((0, sy * (hl + 0.3), h + 0.02))
        peg = Vector((sx * 0.9, sy * (hl + 0.8), 0.04))
        p.rope([top, peg], 0.012)
        p.tube(peg + Vector((0, 0, -0.08)), peg + Vector((sx * 0.04, sy * 0.05, 0.16)), 0.035, 0.028, 5, "wood", cap_tile="log_end")
    return p


def yurt():
    p = Prop(25)
    r, wall, top = 2.9, 1.55, 3.45
    segs = 16
    door = (12, 13)     # сектори з дверима (лицем на −Y)

    def pt(k, radius, z):
        a = math.tau * k / segs + math.tau / (segs * 2) * 0.0
        return Vector((math.cos(a) * radius, math.sin(a) * radius, z))

    start = 12 - 1
    for k in range(segs):
        n = k + 1
        inside = Vector((0, 0, 0.8))
        if k == 11 or k == 12:
            continue
        p.face([pt(k, r, -0.05), pt(n, r, -0.05), pt(n, r * 0.985, wall), pt(k, r * 0.985, wall)], "hide_dark", inside=inside)
        p.rope([pt(k, r * 1.012, 0.0), pt(k, r * 1.0, wall)], 0.03, "wood_dark")
    # пояс з орнаментом
    for k in range(segs):
        n = k + 1
        if k in (11, 12):
            continue
        p.face([pt(k, r * 1.016, wall - 0.34), pt(n, r * 1.016, wall - 0.34), pt(n, r * 1.016, wall - 0.04), pt(k, r * 1.016, wall - 0.04)], "red", inside=(0, 0, wall))
        mid = (pt(k, r * 1.035, wall - 0.19) + pt(n, r * 1.035, wall - 0.19)) * 0.5
        along = (pt(n, r, 0) - pt(k, r, 0)).normalized() * 0.16
        p.face([mid - along, mid + Vector((0, 0, 0.11)), mid + along, mid - Vector((0, 0, 0.11))], "gold", inside=(0, 0, wall))
    # дах
    mid_r, mid_z = r * 0.66, 2.62
    for k in range(segs):
        n = k + 1
        inside = Vector((0, 0, 1.5))
        p.face([pt(k, r * 1.1, wall - 0.06), pt(n, r * 1.1, wall - 0.06), pt(n, mid_r, mid_z), pt(k, mid_r, mid_z)], "hide", inside=inside)
        p.face([pt(k, mid_r, mid_z), pt(n, mid_r, mid_z), pt(n, 0.55, top), pt(k, 0.55, top)], "hide", inside=inside)
        p.rope([pt(k, r * 1.115, wall - 0.05), pt(k, mid_r * 1.012, mid_z + 0.02), pt(k, 0.56, top + 0.02)], 0.032, "wood_dark")
    p.ring((0, 0, wall - 0.06), r * 1.1, 0.05, "hide_dark", segs=segs)
    p.ring((0, 0, mid_z + 0.01), mid_r * 1.01, 0.035, "rope", segs=segs)
    p.lathe([(0.6, top - 0.02), (0.55, top + 0.22), (0.42, top + 0.24)], 12, "wood", cap_top=False)
    p.lathe([(0.44, top + 0.2), (0.2, top + 0.14)], 12, "dark")
    for k in range(6):
        a = math.tau * k / 6
        p.tube((math.cos(a) * 0.5, math.sin(a) * 0.5, top + 0.1), (math.cos(a) * 0.74, math.sin(a) * 0.74, top + 0.62), 0.045, 0.02, 5, "wood_dark")
    # вхід: темний проріз, рама, відгорнута поли шкіра й бивні
    a0, a1 = pt(11, r, 0.0), pt(13, r, 0.0)
    back0, back1 = a0 * 0.86, a1 * 0.86
    up = Vector((0, 0, wall + 0.02))
    p.face([back0, back1, back1 + up, back0 + up], "dark", inside=(0, 0, 0.7))
    for q in (a0, a1):
        p.tube(q * 1.02, q * 1.02 + Vector((0, 0, 1.75)), 0.09, 0.08, 7, "wood", cap_tile="log_end")
    p.tube(a0 * 1.03 + Vector((0, 0, 1.68)), a1 * 1.03 + Vector((0, 0, 1.68)), 0.085, 0.085, 7, "wood", cap_tile="log_end")
    flap = a1 * 1.04
    p.face([flap + Vector((0, 0, 0.05)), flap + Vector((0.5, -0.12, 0.4)), flap + Vector((0.34, -0.1, 1.3)), flap + Vector((0, 0, 1.6))], "hide", double=True)
    mid = (a0 + a1) * 0.5 * 1.12
    for side, q in ((-1, a0), (1, a1)):
        base = q * 1.08 + Vector((0, 0, 1.72))
        p.tube(base, base + Vector((side * 0.22, -0.2, 0.34)), 0.085, 0.055, 7, "bone")
        p.tube(base + Vector((side * 0.22, -0.2, 0.34)), base + Vector((side * 0.12, -0.34, 0.74)), 0.055, 0.0, 7, "bone", caps=False)
    p.rock((mid.x, mid.y, 1.9), (0.2, 0.14, 0.17), "bone", jitter=0.12)
    for s in (-1, 1):
        p.rock((mid.x + s * 0.07, mid.y - 0.13, 1.92), (0.04, 0.03, 0.045), "dark", jitter=0.0, segs=6, rings=2)
    return p


def rack_frame():
    p = Prop(27)
    half = 1.8
    for s in (-1, 1):
        x = s * half
        p.tube((x, -0.34, -0.05), (x, 0.03, 1.98), 0.055, 0.042, 6, "wood_dark", cap_tile="log_end")
        p.tube((x, 0.34, -0.05), (x, -0.03, 1.98), 0.055, 0.042, 6, "wood_dark", cap_tile="log_end")
        p.ring((x, 0, 1.84), 0.07, 0.016, "rope", segs=8)
    p.tube((-half - 0.16, 0, 1.86), (half + 0.16, 0, 1.86), 0.045, 0.045, 7, "wood", cap_tile="log_end")
    return p


def rack_hide(seed=29, tile="hide"):
    """Шкура, що сушиться під перекладиною (висить від z=1.82)."""
    p = Prop(seed)
    outline = [(-0.3, 1.74), (-0.1, 1.68), (0.12, 1.72), (0.31, 1.7), (0.27, 1.4), (0.4, 1.12), (0.27, 0.9),
               (0.31, 0.56), (0.1, 0.62), (0.0, 0.46), (-0.12, 0.64), (-0.33, 0.58), (-0.28, 0.92), (-0.41, 1.14), (-0.27, 1.42)]
    center = (0.0, 1.15)
    for i in range(len(outline)):
        a, b = outline[i], outline[(i + 1) % len(outline)]
        p.face([(a[0], 0.015 * math.sin(a[1] * 7), a[1]), (b[0], 0.015 * math.sin(b[1] * 7), b[1]), (center[0], -0.03, center[1])], tile, double=True)
    for x in (-0.28, 0.0, 0.29):
        p.rope([(x, 0, 1.71), (x, 0, 1.86)], 0.012)
    return p


def rack_herbs(seed=31, tile="leaf"):
    p = Prop(seed)
    p.rope([(0, 0, 1.86), (0, 0, 1.6)], 0.012)
    p.ring((0, 0, 1.6), 0.045, 0.02, "rope", segs=8)
    p.tuft((0, 0, 1.6), (0, 0, -1), 60, 0.52, tile, spread=0.42, width=0.07)
    p.tuft((0, 0, 1.58), (0, 0, -1), 18, 0.34, "herb" if tile == "leaf" else "leaf_light", spread=0.5, width=0.06)
    p.tuft((0, 0, 1.62), (0, 0, 1), 8, 0.14, "stem", spread=0.5)
    return p


def rack_meat(seed=33):
    p = Prop(seed)
    p.rope([(0, 0, 1.86), (0, 0, 1.66)], 0.012)
    p.lathe([(0.03, 0.9), (0.14, 1.02), (0.19, 1.3), (0.12, 1.52), (0.05, 1.68)], 9, "meat", jitter=0.14, scale_y=0.6)
    p.tube((0, 0, 1.66), (0, 0, 1.74), 0.035, 0.045, 6, "bone")
    return p


def brazier():
    p = Prop(35)
    for k in range(3):
        a = math.tau * k / 3 + 0.5
        foot = Vector((math.cos(a) * 0.46, math.sin(a) * 0.46, -0.02))
        top = Vector((math.cos(a) * 0.24, math.sin(a) * 0.24, 0.9))
        p.tube(foot, top, 0.05, 0.04, 6, "iron")
        p.rock(foot + Vector((0, 0, 0.03)), (0.09, 0.09, 0.05), "iron", jitter=0.0, segs=6, rings=2)
    p.ring((0, 0, 0.42), 0.33, 0.025, "iron", segs=14)
    p.lathe([(0.12, 0.82), (0.36, 0.9), (0.52, 1.08), (0.55, 1.14)], 14, "iron", cap_top=False, smooth=False)
    p.ring((0, 0, 1.14), 0.55, 0.04, "iron", segs=14)
    p.lathe([(0.5, 1.07), (0.25, 1.11), (0.05, 1.12)], 14, "dark", jitter=0.05)
    for _ in range(34):
        a = p.rng.uniform(0, math.tau)
        d = p.rng.uniform(0.0, 0.42)
        s = p.rng.uniform(0.05, 0.1)
        p.rock((math.cos(a) * d, math.sin(a) * d, 1.12 + p.rng.uniform(0, 0.05)), (s, s, s * 0.7),
               p.rng.choice(["ember", "dark", "ember"]), segs=5, rings=2)
    return p


def mound():
    p = Prop(37)
    nx, ny = 6, 9

    def surf(i, j):
        u = i / nx * 2 - 1
        v = j / ny * 2 - 1
        h = max(0.0, 1.0 - u * u) ** 0.8 * max(0.0, 1.0 - abs(v) ** 3) * 0.4
        jx = p_j[(i, j)]
        return Vector((u * 0.66 + jx[0], v * 1.25 + jx[1], h + jx[2] - 0.02))

    p_j = {}
    for i in range(nx + 1):
        for j in range(ny + 1):
            edge = i in (0, nx) or j in (0, ny)
            p_j[(i, j)] = (p.rng.uniform(-0.05, 0.05), p.rng.uniform(-0.05, 0.05), 0.0 if edge else p.rng.uniform(-0.035, 0.05))
    for i in range(nx):
        for j in range(ny):
            p.face([surf(i, j), surf(i + 1, j), surf(i + 1, j + 1), surf(i, j + 1)], "soil", inside=(0, 0, -2))
    for _ in range(18):
        x = p.rng.uniform(-0.8, 0.8)
        y = p.rng.uniform(-1.35, 1.35)
        p.rock((x, y, 0.03), (0.07, 0.07, 0.05), p.rng.choice(["soil", "stone_dark"]), segs=5, rings=2)
    p.tube((0, 1.34, -0.05), (0.03, 1.36, 0.98), 0.05, 0.045, 6, "wood_dark", cap_tile="log_end")
    p.tube((-0.28, 1.35, 0.7), (0.3, 1.35, 0.74), 0.042, 0.042, 6, "wood_dark", cap_tile="log_end")
    p.ring((0.022, 1.355, 0.72), 0.06, 0.016, "rope", segs=8)
    return p


def hedge():
    """Стрижений живопліт: довга вісь уздовж X."""
    p = Prop(39)
    nx, ny = 14, 8
    hl, hw, h = 1.72, 0.48, 1.02

    def ring_point(i, j):
        u = i / nx * 2 - 1
        a = math.pi * j / ny
        end = max(0.0, 1.0 - max(0.0, abs(u) - 0.86) / 0.14) ** 0.5
        ca, sa = math.cos(a), math.sin(a)
        y = math.copysign(abs(ca) ** 0.45, ca) * hw * (0.55 + 0.45 * end)
        z = abs(sa) ** 0.45 * h * (0.72 + 0.28 * end)
        k = jit[(i, j)]
        return Vector((u * hl + k[0], y + k[1], max(0.0, z + k[2])))

    jit = {(i, j): (p.rng.uniform(-0.04, 0.04), p.rng.uniform(-0.055, 0.055), p.rng.uniform(-0.055, 0.055)) for i in range(nx + 1) for j in range(ny + 1)}
    for i in range(nx):
        for j in range(ny):
            p.face([ring_point(i, j), ring_point(i + 1, j), ring_point(i + 1, j + 1), ring_point(i, j + 1)], "leaf",
                   inside=((i + 0.5) / nx * 2 * hl - hl, 0, 0.45))
    for s, i in ((-1, 0), (1, nx)):
        p.face([ring_point(i, j) for j in range(ny + 1)], "leaf", inside=(0, 0, 0.5))
    for _ in range(260):
        i = p.rng.randrange(0, nx)
        j = p.rng.randrange(0, ny)
        a = ring_point(i, j)
        out = Vector((p.rng.uniform(-0.4, 0.4), a.y, a.z - 0.5)).normalized()
        side = out.orthogonal().normalized()
        tip = a + out * 0.1 + side * p.rng.uniform(-0.06, 0.06)
        p.face([a - side * 0.07, tip, a + side * 0.07], p.rng.choice(["leaf", "leaf_light"]), double=True)
    return p


def altar():
    p = Prop(41)
    for s in (-1, 1):
        p.rock((s * 0.58, 0, 0.2), (0.3, 0.38, 0.28), "stone_dark")
    p.box((0, 0, 0.5), (1.95, 1.05, 0.24), "stone", jitter=0.04, bevel=0.07)
    p.ring((0, 0, 0.625), 0.36, 0.018, "stone_dark", segs=16)
    for k in range(3):
        a = math.tau * k / 3
        b = math.tau * (k + 1) / 3
        p.face([(math.cos(a) * 0.33, math.sin(a) * 0.33, 0.628), (math.cos(b) * 0.33, math.sin(b) * 0.33, 0.628),
                (math.cos(b) * 0.27, math.sin(b) * 0.27, 0.628), (math.cos(a) * 0.27, math.sin(a) * 0.27, 0.628)], "cabbage", inside=(0, 0, -1), glow=True)
    for line in ([(-0.12, -0.1), (0.0, 0.16), (0.12, -0.1)], [(-0.07, 0.02), (0.07, 0.02)]):
        for a, b in zip(line, line[1:]):
            d = Vector((b[0] - a[0], b[1] - a[1], 0)).normalized()
            side = Vector((-d.y, d.x, 0)) * 0.018
            va, vb = Vector((a[0], a[1], 0.63)), Vector((b[0], b[1], 0.63))
            p.face([va - side, vb - side, vb + side, va + side], "cabbage", inside=(0, 0, -1), glow=True)
    for _ in range(14):
        a = p.rng.uniform(0, math.tau)
        p.rock((math.cos(a) * p.rng.uniform(0.9, 1.25), math.sin(a) * p.rng.uniform(0.55, 0.8), 0.04), (0.12, 0.1, 0.08), p.rng.choice(["stone", "leaf"]), segs=5, rings=2)
    return p


def nest():
    """Лігво: соломʼяна підстилка з піднятими краями."""
    p = Prop(43)
    p.lathe([(2.35, -0.02), (2.2, 0.16), (1.85, 0.2), (1.4, 0.09), (0.2, 0.07)], 18, "straw_dark", jitter=0.1, smooth=False)
    for _ in range(220):
        a = p.rng.uniform(0, math.tau)
        d = p.rng.uniform(0.3, 2.35)
        z = 0.1 + (0.1 if d > 1.6 else 0.0)
        at = Vector((math.cos(a) * d, math.sin(a) * d, z))
        t = a + math.pi / 2 + p.rng.uniform(-0.7, 0.7)
        p.blade(at, at + Vector((math.cos(t) * 0.38, math.sin(t) * 0.38, p.rng.uniform(-0.04, 0.12))), 0.05,
                p.rng.choice(["straw", "straw_dark"]))
    return p


def cabbage(detail=True):
    p = Prop(45)
    segs = 8 if detail else 5
    prof = [(0.1, 0.02), (0.2, 0.1), (0.19, 0.2), (0.11, 0.28), (0.01, 0.3)] if detail else [(0.17, 0.02), (0.17, 0.18), (0.02, 0.29)]
    p.lathe(prof, segs, "cabbage", jitter=0.07)
    leaves = 6 if detail else 4
    for k in range(leaves):
        a = math.tau * k / leaves + p.rng.uniform(-0.25, 0.25)
        d = Vector((math.cos(a), math.sin(a), 0))
        s = Vector((-d.y, d.x, 0))
        base = d * 0.08 + Vector((0, 0, 0.04))
        mid = d * 0.27 + Vector((0, 0, 0.13 + p.rng.uniform(-0.02, 0.05)))
        tip = d * 0.39 + Vector((0, 0, 0.09 + p.rng.uniform(-0.03, 0.06)))
        tile = "leaf_light" if k % 2 else "cabbage"
        p.face([base, mid - s * 0.15, tip, mid + s * 0.15], tile, double=False, inside=(0, 0, -1))
    return p


def pumpkin(detail=True):
    p = Prop(47)
    segs = 12 if detail else 6
    prof = [(0.1, 0.015), (0.25, 0.06), (0.29, 0.17), (0.24, 0.29), (0.1, 0.33), (0.02, 0.31)] if detail else [(0.2, 0.02), (0.28, 0.17), (0.06, 0.32)]
    rings = []
    for r, z in prof:
        ring = []
        for k in range(segs):
            a = math.tau * k / segs
            rib = (0.9 if k % 2 else 1.06) if detail else 1.0
            ring.append(Vector((math.cos(a) * r * rib, math.sin(a) * r * rib, z)))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for k in range(segs):
            n = (k + 1) % segs
            p.face([rings[i][k], rings[i][n], rings[i + 1][n], rings[i + 1][k]], "pumpkin", inside=(0, 0, 0.17), smooth=False)
    p.face(rings[-1], "pumpkin", inside=(0, 0, 0))
    p.tube((0, 0, 0.29), (0.035, 0.02, 0.42), 0.035, 0.022, 5, "stem")
    if detail:
        for k in range(3):
            a = math.tau * k / 3 + 0.7
            d = Vector((math.cos(a), math.sin(a), 0))
            s = Vector((-d.y, d.x, 0))
            base = d * 0.28 + Vector((0, 0, 0.03))
            p.face([base, base + d * 0.16 - s * 0.17 + Vector((0, 0, 0.09)), base + d * 0.38 + Vector((0, 0, 0.06)),
                    base + d * 0.16 + s * 0.17 + Vector((0, 0, 0.09))], "leaf", inside=(0, 0, -1))
    return p


def furrow():
    """Борозна ріллі: валик землі 1.6 м уздовж X."""
    p = Prop(49)
    n = 4
    pts = []
    for i in range(n + 1):
        x = -0.82 + 1.64 * i / n
        w = 0.3 + p.rng.uniform(-0.04, 0.04)
        h = 0.11 + p.rng.uniform(-0.02, 0.025)
        pts.append((Vector((x, -w, -0.02)), Vector((x, 0, h)), Vector((x, w, -0.02))))
    for i in range(n):
        p.face([pts[i][0], pts[i + 1][0], pts[i + 1][1], pts[i][1]], "soil", inside=(pts[i][1].x, 0, -1))
        p.face([pts[i][1], pts[i + 1][1], pts[i + 1][2], pts[i][2]], "soil", inside=(pts[i][1].x, 0, -1))
    return p


PROPS = {
    "scarecrow": scarecrow,
    "haystack": haystack,
    "haystack_b": lambda: haystack(8),
    "hay_bale": hay_bale,
    "log_pile4": lambda: log_pile(4),
    "log_pile3": lambda: log_pile(3, 12),
    "campfire": campfire,
    "spit": spit,
    "torch": torch,
    "lamp_post": lamp_post,
    "lantern": lantern,
    "banner_red": lambda: banner("red", "sword"),
    "banner_blue": lambda: banner("blue", "shield", 18),
    "banner_black": lambda: banner("black", "skull", 20),
    "sign_pole": sign_pole,
    "sign_board": sign_board,
    "menhir_a": lambda: menhir(51),
    "menhir_b": lambda: menhir(53),
    "menhir_rune": lambda: menhir(55, True),
    "tent_hide": lambda: tent("hide", 23, "hide_dark"),
    "tent_dark": lambda: tent("hide_dark", 24, "hide"),
    "tent_red": lambda: tent("red", 26, "burlap"),
    "tent_white": lambda: tent("canvas", 28, "burlap"),
    "yurt": yurt,
    "rack_frame": rack_frame,
    "rack_hide": rack_hide,
    "rack_hide_dark": lambda: rack_hide(30, "hide_dark"),
    "rack_herbs": rack_herbs,
    "rack_meat": rack_meat,
    "brazier": brazier,
    "mound": mound,
    "hedge": hedge,
    "altar": altar,
    "nest": nest,
    "cabbage": cabbage,
    "cabbage_far": lambda: cabbage(False),
    "pumpkin": pumpkin,
    "pumpkin_far": lambda: pumpkin(False),
    "furrow": furrow,
}


def export(obj, name):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(filepath=OUT + name + ".glb", export_format="GLB", use_selection=True,
                              export_image_format="NONE", export_yup=True, export_animations=False)


def preview(objects, path):
    """Усі предмети сіткою під камерою, нахиленою як у грі."""
    sc = bpy.context.scene
    cols = 7
    step_x, step_y = 4.6, 6.2
    rows = (len(objects) + cols - 1) // cols
    for i, obj in enumerate(objects):
        obj.location = ((i % cols) * step_x, -(i // cols) * step_y, 0)
        obj.rotation_euler = (0, 0, math.radians(TURN))
    cx = (cols - 1) * step_x / 2
    cy = -(rows - 1) * step_y / 2
    ground = bpy.data.meshes.new("ground")
    s = 60.0
    ground.from_pydata([(cx - s, cy - s, -0.06), (cx + s, cy - s, -0.06), (cx + s, cy + s, -0.06), (cx - s, cy + s, -0.06)], [], [[0, 1, 2, 3]])
    gm = bpy.data.materials.new("g")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.09, 0.2, 0.05, 1)
    ground.materials.append(gm)
    sc.collection.objects.link(bpy.data.objects.new("ground", ground))
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.2
    sun.color = (1.0, 0.92, 0.8)
    so = bpy.data.objects.new("sun", sun)
    so.rotation_euler = (math.radians(40), 0, math.radians(-32))
    sc.collection.objects.link(so)
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.62, 0.74, 0.9, 1)
    bg.inputs["Strength"].default_value = 0.9
    sc.world = world
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    cam.ortho_scale = cols * step_x + 1.0
    co = bpy.data.objects.new("cam", cam)
    pitch = math.radians(42)
    dist = 60.0
    co.location = (cx, cy - math.cos(pitch) * dist, math.sin(pitch) * dist + 1.0)
    co.rotation_euler = (math.radians(90) - pitch, 0, 0)
    sc.collection.objects.link(co)
    sc.camera = co
    height = rows * step_y * math.sin(pitch) + 4.0
    sc.render.resolution_x = 2100
    sc.render.resolution_y = int(2100 * height / cam.ortho_scale)
    sc.render.filepath = path
    for engine in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT", "CYCLES"):
        try:
            sc.render.engine = engine
            break
        except TypeError:
            continue
    sc.view_settings.view_transform = "Standard"
    bpy.ops.render.render(write_still=True)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT, exist_ok=True)
    made = []
    total = 0
    for name, build in PROPS.items():
        if ONLY and name not in ONLY:
            continue
        prop = build()
        obj = prop.to_object(name)
        tris = sum(len(f) - 2 for f in prop.f)
        total += tris
        export(obj, name)
        made.append(obj)
        print("POI %-16s трикутників %d" % (name, tris))
    print("POI разом %d моделей, %d трикутників" % (len(made), total))
    if PREVIEW:
        preview(made, PREVIEW)
        print("POI прев'ю", PREVIEW)


main()
