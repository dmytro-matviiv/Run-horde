"""Іконки кілець і талісманів: blender -b --factory-startup --python make_jewelry_icons.py -- <тека renders> [id...]

Кожна прикраса — маленька 3D-сцена (метал, огранені камені, світіння), рендер Cycles
512×512 з прозорим тлом. Контур і блискітки додає jewelry_icons_post.py.
"""
import json
import math
import os
import random
import sys

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Matrix, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
OUT = ARGS[0]
ONLY = ARGS[1:]


def lin(c):
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)


# --- матеріали -----------------------------------------------------------------

def material(name, color, metal=0.0, rough=0.5, glow=0.0, glow_color=None, coat=0.0, ior=1.5, bumps=0.0, scale=8.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = lin(color) + (1.0,)
    bsdf.inputs["Metallic"].default_value = metal
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["IOR"].default_value = ior
    bsdf.inputs["Coat Weight"].default_value = coat
    if glow > 0.0:
        bsdf.inputs["Emission Color"].default_value = lin(glow_color or color) + (1.0,)
        bsdf.inputs["Emission Strength"].default_value = glow
    if bumps > 0.0:
        noise = nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = scale
        noise.inputs["Detail"].default_value = 3.0
        bump = nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = bumps
        links.new(noise.outputs["Fac"], bump.inputs["Height"])
        links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def gold():
    return material("gold", (1.0, 0.76, 0.3), 1.0, 0.22, bumps=0.04, scale=30)


def silver():
    return material("silver", (0.86, 0.88, 0.93), 1.0, 0.2, bumps=0.03, scale=30)


def copper():
    return material("copper", (0.93, 0.55, 0.36), 1.0, 0.3, bumps=0.25, scale=9)


def iron():
    return material("iron", (0.36, 0.37, 0.42), 1.0, 0.38, bumps=0.2, scale=14)


def dark_iron():
    return material("dark_iron", (0.17, 0.15, 0.2), 1.0, 0.3, bumps=0.15, scale=14)


def wood(shade=1.0):
    return material("wood", (0.55 * shade, 0.34 * shade, 0.17 * shade), 0.0, 0.55, bumps=0.5, scale=4)


def bone():
    return material("bone", (0.93, 0.87, 0.72), 0.0, 0.45, coat=0.3, bumps=0.15, scale=12)


def leather():
    return material("leather", (0.38, 0.2, 0.11), 0.0, 0.6, bumps=0.3, scale=25)


def stone(color=(0.34, 0.36, 0.4)):
    return material("stone", color, 0.0, 0.7, bumps=0.6, scale=6)


def gem(color, glow=0.35, rough=0.02):
    # світіння слабке: інакше грані зливаються в пласку пляму
    return material("gem", color, 0.72, rough, glow=glow * 0.22, coat=1.0, ior=2.2)


def glowing(color, strength=4.0):
    return material("glow", color, 0.0, 0.5, glow=strength)


# --- геометрія -----------------------------------------------------------------

def add_mesh(name, verts, faces, mat, smooth=False, parent=None):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    mesh.update()
    if smooth:
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def empty(location=(0, 0, 0), rotation=(0, 0, 0), parent=None):
    obj = bpy.data.objects.new("g", None)
    bpy.context.scene.collection.objects.link(obj)
    obj.location = location
    obj.rotation_euler = [math.radians(a) for a in rotation]
    obj.parent = parent
    return obj


def tube(points, radius, mat, sides=14, closed=False, parent=None, smooth=True):
    """Труба вздовж точок; radius — число або список (звуження)."""
    pts = [Vector(p) for p in points]
    n = len(pts)
    radii = radius if isinstance(radius, (list, tuple)) else [radius] * n
    verts, faces = [], []
    normal = None
    for i, p in enumerate(pts):
        ahead = pts[(i + 1) % n] if (closed or i < n - 1) else p
        behind = pts[(i - 1) % n] if (closed or i > 0) else p
        t = (ahead - behind).normalized()
        if normal is None:
            normal = t.orthogonal().normalized()
        normal = (normal - t * normal.dot(t)).normalized()
        binormal = t.cross(normal)
        for s in range(sides):
            a = math.tau * s / sides
            verts.append(p + (normal * math.cos(a) + binormal * math.sin(a)) * radii[i])
    rings = n if closed else n - 1
    for i in range(rings):
        j = (i + 1) % n
        for s in range(sides):
            u = (s + 1) % sides
            faces.append((i * sides + s, i * sides + u, j * sides + u, j * sides + s))
    if not closed:
        faces.append(tuple(reversed(range(sides))))
        faces.append(tuple((n - 1) * sides + s for s in range(sides)))
    return add_mesh("tube", verts, faces, mat, smooth, parent)


def arc(cx, cz, r, a0, a1, n=40, y=0.0):
    return [(cx + math.cos(math.radians(a0 + (a1 - a0) * i / (n - 1))) * r, y,
             cz + math.sin(math.radians(a0 + (a1 - a0) * i / (n - 1))) * r) for i in range(n)]


def torus(major, minor, mat, location=(0, 0, 0), rotation=(90, 0, 0), parent=None, squash=1.0):
    n, m = 96, 20
    verts, faces = [], []
    for i in range(n):
        a = math.tau * i / n
        for j in range(m):
            b = math.tau * j / m
            r = major + math.cos(b) * minor
            verts.append(Vector((math.cos(a) * r, math.sin(a) * r, math.sin(b) * minor * squash)))
    for i in range(n):
        for j in range(m):
            faces.append((i * m + j, ((i + 1) % n) * m + j, ((i + 1) % n) * m + (j + 1) % m, i * m + (j + 1) % m))
    obj = add_mesh("torus", verts, faces, mat, True, parent)
    obj.location = location
    obj.rotation_euler = [math.radians(a) for a in rotation]
    return obj


def brilliant(r, mat, location=(0, 0, 0), rotation=(48, 0, 0), sides=8, scale=(1, 1, 1), parent=None, crown=0.38, deep=0.62):
    """Огранений камінь: майданчик, коронка, рундист і гострий низ. Грані — пласкі."""
    verts, faces = [], []

    def ring(radius, z, count, shift=0.0):
        start = len(verts)
        for i in range(count):
            a = math.tau * (i + shift) / count
            verts.append(Vector((math.cos(a) * radius, math.sin(a) * radius, z)))
        return start

    table = ring(r * 0.56, r * crown, sides)
    star = ring(r * 0.84, r * crown * 0.6, sides, 0.5)
    girdle = ring(r, 0.0, sides * 2)
    low = len(verts)
    verts.append(Vector((0, 0, -r * deep)))
    faces.append(tuple(table + i for i in range(sides)))
    for i in range(sides):
        j = (i + 1) % sides
        g0, g1, g2 = girdle + 2 * i, girdle + 2 * i + 1, girdle + (2 * i + 2) % (2 * sides)
        faces.append((table + i, star + i, table + j))
        faces.append((table + i, g0, star + i))
        faces.append((star + i, g0, g1))
        faces.append((star + i, g1, g2))
        faces.append((star + i, g2, table + j))
    for i in range(sides * 2):
        faces.append((girdle + i, low, girdle + (i + 1) % (sides * 2)))
    obj = add_mesh("gem", verts, faces, mat, False, parent)
    obj.location = location
    obj.rotation_euler = [math.radians(a) for a in rotation]
    obj.scale = scale
    return obj


def cabochon(r, mat, location, rotation=(48, 0, 0), scale=(1, 1, 0.6), parent=None):
    """Гладкий опуклий камінь."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=40, ring_count=24, radius=r)
    obj = bpy.context.object
    obj.location = location
    obj.rotation_euler = [math.radians(a) for a in rotation]
    obj.scale = scale
    bpy.ops.object.shade_smooth()
    obj.data.materials.append(mat)
    obj.parent = parent
    return obj


def ball(r, mat, location, parent=None, scale=(1, 1, 1)):
    return cabochon(r, mat, location, rotation=(0, 0, 0), scale=scale, parent=parent)


def lathe(profile, mat, location=(0, 0, 0), rotation=(0, 0, 0), sides=24, parent=None, smooth=True, scale=(1, 1, 1)):
    """Тіло обертання навколо Z: profile — список (радіус, висота)."""
    verts, faces = [], []
    for radius, z in profile:
        for s in range(sides):
            a = math.tau * s / sides
            verts.append(Vector((math.cos(a) * radius, math.sin(a) * radius, z)))
    for i in range(len(profile) - 1):
        for s in range(sides):
            u = (s + 1) % sides
            faces.append((i * sides + s, i * sides + u, (i + 1) * sides + u, (i + 1) * sides + s))
    faces.append(tuple(reversed(range(sides))))
    faces.append(tuple((len(profile) - 1) * sides + s for s in range(sides)))
    obj = add_mesh("lathe", verts, faces, mat, smooth, parent)
    obj.location = location
    obj.rotation_euler = [math.radians(a) for a in rotation]
    obj.scale = scale
    return obj


def plate(outline, depth, mat, y=0.0, bevel=0.035, parent=None):
    """Пласка фігура в площині XZ (обличчям до камери), із фаскою."""
    n = len(outline)
    verts = [Vector((x, y - depth * 0.5, z)) for x, z in outline] + [Vector((x, y + depth * 0.5, z)) for x, z in outline]
    faces = [tuple(range(n)), tuple(reversed(range(n, 2 * n)))]
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, i + n, j + n, j))
    obj = add_mesh("plate", verts, faces, mat, False, parent)
    if bevel > 0:
        mod = obj.modifiers.new("bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 3
    return obj


def circle(cx, cz, r, n=48, start=90.0):
    return [(cx + math.cos(math.radians(start + 360.0 * i / n)) * r, cz + math.sin(math.radians(start + 360.0 * i / n)) * r) for i in range(n)]


def cone(r, h, mat, location, direction, parent=None, sides=16, tip=0.0):
    obj = lathe([(r, 0.0), (r * 0.72, h * 0.45), (tip + r * 0.05, h)], mat, sides=sides, parent=parent)
    obj.location = location
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(Vector(direction).normalized())
    return obj


def chain(points, mat, link=0.085, wire=0.024, parent=None):
    """Ланцюжок: кільця вздовж ламаної, по черзі повернуті на чверть."""
    pts = [Vector(p) for p in points]
    path = []
    for a, b in zip(pts, pts[1:]):
        steps = max(1, int((b - a).length / (link * 1.35)))
        path += [(a.lerp(b, i / steps), (b - a).normalized()) for i in range(steps)]
    path.append((pts[-1], (pts[-1] - pts[-2]).normalized()))
    for i, (p, d) in enumerate(path):
        side = d.cross(Vector((0, 1, 0))).normalized()
        other = Vector((0, 1, 0)) if i % 2 == 0 else side
        ring = [p + d * math.cos(math.tau * k / 20) * link + other * math.sin(math.tau * k / 20) * link * 0.62 for k in range(20)]
        tube(ring, wire, mat, sides=8, closed=True, parent=parent)


def bail(mat, z, parent=None):
    """Вушко, за яке висить талісман."""
    torus(0.15, 0.045, mat, location=(0, 0, z), rotation=(90, 0, 35), parent=parent)


def cord(mat, z, spread=0.95, top=1.55, parent=None, radius=0.042):
    for side in (-1.0, 1.0):
        pts = []
        for i in range(24):
            t = i / 23.0
            pts.append((side * (0.05 + spread * t ** 1.15), 0.05, z + (top - z) * t ** 0.85))
        tube(pts, radius, mat, sides=10, parent=parent)


def leaf(mat, location, angle, size=0.22, parent=None):
    outline = []
    for i in range(20):
        a = math.tau * i / 20
        x = math.cos(a) * size
        z = math.sin(a) * size * 0.45 * (1.0 - 0.3 * math.cos(a))
        outline.append((x, z))
    obj = plate(outline, 0.03, mat, bevel=0.012, parent=parent)
    obj.location = location
    obj.rotation_euler = (0, math.radians(angle), 0)
    tube([(-size * 0.9, -0.022, 0), (size * 0.75, -0.022, 0)], 0.008, material("vein", (0.6, 0.85, 0.35), 0, 0.5), sides=6, parent=obj)
    return obj


def feather(mat, tip_mat, location, angle, length=0.95, width=0.2, parent=None):
    holder = empty(location, (0, angle, 0), parent)
    left, right = [], []
    for i in range(14):
        t = i / 13.0
        w = width * math.sin(min(t * 1.05, 1.0) * math.pi) ** 0.7 * (1.0 - 0.25 * t)
        notch = 0.72 if i in (5, 9) else 1.0
        left.append((-w * notch, -length * t))
        right.append((w * (0.8 if i == 7 else 1.0), -length * t))
    outline = left + list(reversed(right))[1:-1]
    plate(outline[:], 0.025, mat, bevel=0.008, parent=holder)
    end = [(x, z) for x, z in outline if z < -length * 0.66]
    if len(end) > 2:
        plate(end, 0.03, tip_mat, y=-0.006, bevel=0.006, parent=holder)
    tube([(0, -0.035, 0.06), (0.012, -0.035, -length * 0.55), (0, -0.035, -length * 0.96)], [0.02, 0.012, 0.004], bone(), sides=8, parent=holder)
    return holder


# --- сцена -----------------------------------------------------------------------

def setup(rim):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    cam.ortho_scale = 2.75
    cam_obj = bpy.data.objects.new("cam", cam)
    cam_obj.location = (0, -8, 0.0)
    cam_obj.rotation_euler = (math.radians(90), 0, 0)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    nodes, links = world.node_tree.nodes, world.node_tree.links
    coords = nodes.new("ShaderNodeTexCoord")
    split = nodes.new("ShaderNodeSeparateXYZ")
    remap = nodes.new("ShaderNodeMapRange")
    remap.inputs["From Min"].default_value = -1.0
    ramp = nodes.new("ShaderNodeValToRGB")
    elements = ramp.color_ramp.elements
    elements[0].position, elements[0].color = 0.0, (0.02, 0.016, 0.02, 1)
    elements[1].position, elements[1].color = 1.0, (1.1, 1.05, 1.0, 1)
    for position, color in ((0.42, (0.06, 0.045, 0.05, 1)), (0.52, (0.55, 0.42, 0.3, 1)), (0.66, (0.12, 0.13, 0.18, 1))):
        element = elements.new(position)
        element.color = color
    links.new(coords.outputs["Generated"], split.inputs[0])
    links.new(split.outputs["Z"], remap.inputs["Value"])
    links.new(remap.outputs["Result"], ramp.inputs["Fac"])
    links.new(ramp.outputs["Color"], nodes["Background"].inputs["Color"])

    def area(location, energy, size, color):
        data = bpy.data.lights.new("a", "AREA")
        data.energy, data.size, data.color = energy, size, color
        obj = bpy.data.objects.new("a", data)
        scene.collection.objects.link(obj)
        obj.location = location
        obj.rotation_euler = (-Vector(location)).to_track_quat("-Z", "Y").to_euler()

    area((-2.6, -3.0, 2.4), 130, 1.6, (1.0, 0.95, 0.86))
    area((3.0, -2.2, 0.4), 45, 2.5, (0.8, 0.86, 1.0))
    area((2.2, 1.6, 1.8), 190, 1.0, rim)
    area((-2.4, 1.8, -0.8), 90, 1.0, rim)
    area((0.3, -2.6, -2.2), 18, 2.0, (1.0, 0.8, 0.6))

    scene.render.engine = "CYCLES"
    scene.cycles.samples = 96
    scene.cycles.use_denoising = True
    scene.render.film_transparent = True
    scene.render.resolution_x = scene.render.resolution_y = 512
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.exposure = -0.1
    return scene


RIM = {"common": (0.95, 0.9, 0.8), "uncommon": (0.5, 1.0, 0.45), "rare": (0.35, 0.65, 1.0),
       "epic": (0.75, 0.4, 1.0), "legendary": (1.0, 0.6, 0.15)}


# --- кільця -------------------------------------------------------------------

def ring_base(mat, major=0.74, minor=0.15, squash=1.35, turn=(16, 0, -24)):
    """Обруч, нахилений так, щоб було видно товщину; камінь садять на верх (0, 0, major)."""
    group = empty((0, 0, -0.26), turn)
    torus(major, minor, mat, parent=group, squash=squash)
    return group


def prongs(mat, r, z, count, parent, height=0.2, tilt=48):
    holder = empty((0, -0.02, z), (tilt, 0, 0), parent)
    for i in range(count):
        a = math.tau * (i + 0.5) / count
        base = Vector((math.cos(a) * r * 1.04, math.sin(a) * r * 1.04, -0.08))
        top = Vector((math.cos(a) * r * 0.86, math.sin(a) * r * 0.86, height))
        tube([base, base.lerp(top, 0.6) + Vector((math.cos(a), math.sin(a), 0)) * 0.07, top], [0.06, 0.05, 0.028], mat, sides=10, parent=holder)
    return holder


def bezel(mat, r, z, parent, tilt=48, thick=0.065):
    holder = empty((0, -0.02, z), (tilt, 0, 0), parent)
    torus(r * 1.02, thick, mat, rotation=(0, 0, 0), parent=holder)
    lathe([(r * 0.55, -0.34), (r * 0.98, -0.02)], mat, parent=holder, sides=32)
    return holder


def ring_copper():
    g = ring_base(copper(), minor=0.19, squash=1.5)
    bright = material("bright_copper", (1.0, 0.72, 0.5), 1.0, 0.2)
    dim = material("old_copper", (0.6, 0.32, 0.22), 1.0, 0.35, bumps=0.3, scale=14)
    # два кручені джгути по краях лицьового боку обруча
    for base_r in (0.885, 0.6):
        for phase, mat in ((0.0, bright), (math.pi, dim)):
            pts = []
            for i in range(300):
                a = math.tau * i / 300
                twist = math.tau * 30 * i / 300 + phase
                r = base_r + math.cos(twist) * 0.035
                pts.append((math.cos(a) * r, -0.23 + math.sin(twist) * 0.035, math.sin(a) * r))
            tube(pts, 0.036, mat, sides=8, closed=True, parent=g)
    for k in range(12):
        a = math.radians(k * 30 + 15)
        ball(0.052, gold(), (math.cos(a) * 0.743, -0.29, math.sin(a) * 0.743), parent=g)
    return [(-0.42, 0.34)]


def ring_silver():
    m = silver()
    g = ring_base(m, minor=0.15, squash=1.4)
    for offset in (-0.13, 0.13):
        torus(0.885, 0.022, m, location=(0, offset, 0), parent=g)
    seat = empty((0, -0.24, 0.78), (-30, 0, 0), g)
    oval = [(x, z * 0.82) for x, z in circle(0, 0, 0.46)]
    plate(oval, 0.2, m, parent=seat, bevel=0.06)
    inner = [(x * 0.8, z * 0.8) for x, z in oval]
    plate(inner, 0.04, material("enamel", (0.09, 0.2, 0.16), 0.5, 0.25, coat=1.0), y=-0.115, parent=seat, bevel=0.01)
    arrow = gold()
    tube([(-0.24, -0.16, -0.17), (0.2, -0.16, 0.16)], 0.026, arrow, sides=8, parent=seat)
    plate([(0.3, 0.24), (0.1, 0.2), (0.22, 0.04)], 0.05, arrow, y=-0.16, bevel=0.008, parent=seat)
    for d in (0.0, 0.08):
        tube([(-0.3 + d, -0.16, -0.12 + d * 0.7), (-0.22 + d, -0.16, -0.16 + d * 0.7), (-0.19 + d, -0.16, -0.25 + d * 0.7)], 0.017, arrow, sides=6, parent=seat)
    return [(-0.3, 0.72)]


def ring_fang():
    g = ring_base(dark_iron(), minor=0.17, squash=1.3)
    for k in range(14):
        a = math.radians(200 + k * 10.5)
        ball(0.04, silver(), (math.cos(a) * 0.9, -0.05, math.sin(a) * 0.9), parent=g)
    amber = gem((1.0, 0.55, 0.05), 0.55)
    bezel(dark_iron(), 0.27, 0.82, g)
    brilliant(0.27, amber, (0, -0.05, 0.84), parent=g)
    ivory = bone()
    for side in (-1.0, 1.0):
        pts = [(side * 0.62, -0.05, 0.42), (side * 0.66, -0.12, 0.76), (side * 0.5, -0.18, 1.07), (side * 0.2, -0.2, 1.22), (side * 0.07, -0.2, 1.2)]
        tube(pts, [0.13, 0.12, 0.085, 0.045, 0.008], ivory, sides=12, parent=g)
        torus(0.14, 0.045, silver(), location=(side * 0.625, -0.05, 0.45), rotation=(0, side * 8, 0), parent=g)
    return [(-0.08, 0.66)]


def ring_moss():
    g = empty((0, 0, -0.26), (16, 0, -24))
    vine_a, vine_b = wood(0.85), wood(1.15)
    for phase, mat in ((0.0, vine_a), (math.pi, vine_b), (math.pi * 0.5, material("vine", (0.3, 0.45, 0.16), 0, 0.6, bumps=0.3))):
        pts = []
        for i in range(220):
            a = math.tau * i / 220
            twist = math.tau * 7 * i / 220 + phase
            r = 0.74 + math.cos(twist) * 0.085
            pts.append((math.cos(a) * r, math.sin(twist) * 0.11, math.sin(a) * r))
        tube(pts, 0.085, mat, sides=10, closed=True, parent=g)
    green = gem((0.15, 0.95, 0.35), 0.45)
    bezel(wood(1.1), 0.3, 0.86, g)
    cabochon(0.3, green, (0, -0.07, 0.9), parent=g, scale=(1, 0.9, 0.75))
    leaf_mat = material("leaf", (0.36, 0.66, 0.16), 0, 0.45, coat=0.4)
    for x, z, angle, size in ((-0.45, 0.82, 25, 0.26), (0.46, 0.8, 155, 0.24), (-0.62, 0.55, 55, 0.18), (0.33, 1.08, 130, 0.15), (0.72, 0.3, -50, 0.17)):
        leaf(leaf_mat, (x, -0.2, z), angle, size, parent=g)
    for x, z in ((-0.3, 1.05), (0.62, 0.6)):
        ball(0.055, gem((1.0, 0.25, 0.2), 0.4), (x, -0.22, z), parent=g)
    return [(-0.14, 0.72)]


def ring_wind():
    m = silver()
    g = ring_base(m, minor=0.12, squash=1.25)
    wing = material("wing", (0.75, 0.92, 1.0), 0.85, 0.2, glow=0.12, glow_color=(0.5, 0.8, 1.0))
    for side in (-1.0, 1.0):
        for k, (length, lift) in enumerate(((0.78, 0.36), (0.66, 0.17), (0.52, -0.02))):
            pts = []
            for i in range(14):
                t = i / 13.0
                pts.append((side * (0.2 + length * t), -0.1 + k * 0.03, 0.7 + lift * math.sin(t * 2.0) + 0.05 * k * t))
            tube(pts, [0.085 * (1.0 - t / 13.0) + 0.008 for t in range(14)], wing, sides=10, parent=g)
    sky = gem((0.3, 0.8, 1.0), 0.6)
    bezel(m, 0.27, 0.81, g)
    brilliant(0.27, sky, (0, -0.1, 0.84), sides=10, scale=(0.9, 1.2, 1), parent=g)
    return [(-0.1, 0.65)]


def ring_sage():
    m = gold()
    g = ring_base(m, minor=0.14, squash=1.6)
    for offset in (-0.15, 0.15):
        torus(0.87, 0.026, m, location=(0, offset, 0), parent=g)
    blue = gem((0.08, 0.22, 1.0), 0.55)
    holder = empty((0, -0.06, 0.84), (48, 0, 0), g)
    torus(0.47, 0.06, m, rotation=(0, 0, 45), parent=holder).scale = (1.0, 1.0, 1.0)
    brilliant(0.42, blue, (0, 0, 0.02), rotation=(0, 0, 45), sides=4, parent=holder, crown=0.32)
    for side in (-1.0, 1.0):
        bezel(m, 0.13, 0.66, g, thick=0.04).location.x = side * 0.5
        brilliant(0.13, gem((0.55, 0.85, 1.0), 0.6), (side * 0.5, -0.08, 0.69), parent=g)
    for side in (-1.0, 1.0):
        for up in (-1.0, 1.0):
            ball(0.065, m, (side * 0.3, -0.02, 0.84 + up * 0.22), parent=g)
    return [(-0.17, 0.7)]


def ring_blood():
    m = material("red_gold", (1.0, 0.62, 0.36), 1.0, 0.22, bumps=0.05, scale=30)
    g = ring_base(m, minor=0.16, squash=1.4)
    for side in (-1.0, 1.0):
        pts = arc(0, 0, 0.9, 90 + side * 22, 90 + side * 78, 20, y=-0.12)
        tube(pts, [0.075 * (1.0 - i / 19.0) + 0.012 for i in range(20)], dark_iron(), sides=10, parent=g)
        cone(0.075, 0.28, dark_iron(), (side * 0.42, -0.12, 0.86), (side * 0.9, -0.1, 0.55), parent=g)
    ruby = gem((0.95, 0.02, 0.08), 0.65)
    bezel(m, 0.4, 0.9, g)
    brilliant(0.4, ruby, (0, -0.09, 0.93), sides=10, parent=g)
    prongs(dark_iron(), 0.4, 0.91, 4, g, height=0.24)
    return [(-0.16, 0.76), (0.62, -0.5)]


def ring_stone():
    m = iron()
    g = ring_base(m, minor=0.21, squash=1.45)
    for k in range(12):
        a = math.radians(195 + k * 13.6)
        ball(0.055, gold(), (math.cos(a) * 0.95, -0.08, math.sin(a) * 0.95), parent=g)
    seat = empty((0, -0.3, 0.82), (-30, 0, 0), g)
    shield = [(-0.46, 0.34), (0.0, 0.44), (0.46, 0.34), (0.4, -0.06), (0.22, -0.3), (0.0, -0.42), (-0.22, -0.3), (-0.4, -0.06)]
    plate(shield, 0.26, stone(), parent=seat, bevel=0.07)
    plate([(x * 0.74, z * 0.74) for x, z in shield], 0.05, gold(), y=-0.14, parent=seat, bevel=0.02)
    plate([(x * 0.6, z * 0.6) for x, z in shield], 0.06, stone((0.25, 0.3, 0.3)), y=-0.16, parent=seat, bevel=0.02)
    brilliant(0.15, gem((0.2, 1.0, 0.65), 0.6), (0, -0.24, 0.01), rotation=(90, 0, 0), sides=6, parent=seat)
    return [(-0.26, 0.86)]


def ring_frost():
    m = material("white_gold", (0.8, 0.9, 1.0), 1.0, 0.16, bumps=0.04, scale=25)
    g = ring_base(m, minor=0.14, squash=1.45)
    ice = gem((0.55, 0.9, 1.0), 0.7)
    for angle, h in ((150, 0.3), (132, 0.45), (115, 0.6), (65, 0.6), (48, 0.45), (30, 0.3)):
        a = math.radians(angle)
        base = (math.cos(a) * 0.82, -0.1, math.sin(a) * 0.82)
        cone(0.085, h, ice, base, (math.cos(a), -0.15, math.sin(a) * 0.95), parent=g, sides=6)
    bezel(m, 0.38, 0.92, g)
    brilliant(0.38, gem((0.3, 0.78, 1.0), 0.9), (0, -0.1, 0.96), sides=8, parent=g, crown=0.45)
    prongs(m, 0.38, 0.93, 6, g, height=0.22)
    for x, z in ((-0.86, -0.35), (0.84, -0.42)):
        brilliant(0.09, ice, (x, -0.16, z), rotation=(90, 0, 0), sides=6, parent=g)
    return [(-0.15, 0.82), (0.55, 0.95), (-0.78, -0.62)]


def ring_shadow():
    m = dark_iron()
    g = ring_base(m, minor=0.17, squash=1.5)
    trim = gold()
    for offset in (-0.19, 0.19):
        torus(0.88, 0.028, trim, location=(0, offset, 0), parent=g)
    crown = empty((0, -0.06, 0.86), (40, 0, 0), g)
    torus(0.44, 0.07, trim, rotation=(0, 0, 0), parent=crown)
    for i in range(8):
        a = math.tau * (i + 0.5) / 8
        base = (math.cos(a) * 0.46, math.sin(a) * 0.46, -0.02)
        cone(0.09, 0.42 if i % 2 == 0 else 0.3, m, base, (math.cos(a) * 0.55, math.sin(a) * 0.55, 0.8), parent=crown, sides=8)
        ball(0.04, gem((1.0, 0.2, 0.75), 1.2), (math.cos(a) * 0.5, math.sin(a) * 0.5, 0.0), parent=crown)
    brilliant(0.38, gem((0.55, 0.08, 1.0), 0.9), (0, 0, 0.06), rotation=(0, 0, 0), sides=8, parent=crown, crown=0.5)
    for k in range(7):
        a = math.radians(220 + k * 16.5)
        ball(0.045, gem((0.6, 0.15, 1.0), 1.0), (math.cos(a) * 0.9, -0.12, math.sin(a) * 0.9), parent=g)
    return [(-0.15, 0.82), (0.5, 0.95)]


# --- талісмани -------------------------------------------------------------------

def talisman_wood():
    cord(leather(), 0.72)
    bail(wood(0.8), 0.66)
    plate(circle(0, -0.18, 0.78, 40), 0.3, wood(1.0), bevel=0.09)
    torus(0.64, 0.045, wood(0.6), location=(0, -0.17, -0.18))
    torus(0.54, 0.018, wood(1.35), location=(0, -0.17, -0.18))
    carve = material("carve", (1.0, 0.72, 0.3), 0.3, 0.4, glow=0.35)
    y = -0.19
    tube([(0, y, 0.24), (0, y, -0.6)], 0.045, carve, sides=8)
    for z, w in ((0.0, 0.3), (-0.26, 0.24)):
        tube([(-w, y, z + 0.2), (0, y, z), (w, y, z + 0.2)], 0.04, carve, sides=8)
    for side in (-1.0, 1.0):
        ball(0.09, material("bead", (0.75, 0.2, 0.12), 0.0, 0.3, coat=1.0), (side * 0.33, -0.02, 0.93))
        ball(0.07, bone(), (side * 0.45, -0.02, 1.07))
    return [(-0.45, 0.25)]


def talisman_bone():
    cord(leather(), 0.55, spread=1.05)
    ivory = bone()
    teeth = [(-0.66, 0.34, 22, 0.66), (-0.36, 0.12, 12, 0.84), (0.0, 0.02, 0, 1.12), (0.36, 0.12, -12, 0.84), (0.66, 0.34, -22, 0.66)]
    for x, z, angle, length in teeth:
        holder = empty((x, -0.02 - (0.1 if x == 0 else 0.0), z), (0, angle, 0))
        tube([(0, 0, 0.14), (0, 0, -length * 0.3), (0.04, 0, -length * 0.7), (0.11, 0, -length)], [0.13, 0.15, 0.085, 0.006], ivory, sides=14, parent=holder)
        torus(0.135, 0.042, leather(), location=(0, 0, 0.06), rotation=(0, 0, 0), parent=holder)
    for x, z in ((-0.52, 0.34), (-0.18, 0.2), (0.18, 0.2), (0.52, 0.34)):
        ball(0.11, material("turq", (0.1, 0.72, 0.68), 0.1, 0.25, coat=1.0, bumps=0.2), (x, -0.1, z))
    return [(-0.1, -0.2)]


def talisman_feather():
    cord(leather(), 0.55, spread=0.9)
    torus(0.34, 0.07, wood(0.9), location=(0, 0, 0.38))
    torus(0.34, 0.03, material("wrap", (0.82, 0.25, 0.14), 0, 0.5), location=(0, -0.03, 0.38), squash=2.4)
    thread = material("thread", (0.9, 0.82, 0.62), 0, 0.6)
    for a in range(0, 360, 60):
        b = math.radians(a)
        c = math.radians(a + 150)
        tube([(math.cos(b) * 0.32, 0, 0.38 + math.sin(b) * 0.32), (math.cos(c) * 0.32, 0, 0.38 + math.sin(c) * 0.32)], 0.012, thread, sides=6)
    ball(0.11, gem((0.2, 0.9, 0.85), 0.5), (0, -0.08, 0.38))
    white = material("plume", (0.95, 0.93, 0.86), 0, 0.55)
    blue = material("plume2", (0.16, 0.42, 0.85), 0, 0.5)
    red = material("plume3", (0.85, 0.22, 0.12), 0, 0.5)
    feather(white, blue, (-0.26, -0.05, 0.12), 26, 1.12, 0.21)
    feather(white, red, (0.28, -0.02, 0.14), -30, 1.0, 0.2)
    feather(blue, white, (0.01, -0.14, 0.04), 2, 1.32, 0.23)
    for x, z in ((-0.26, 0.07), (0.28, 0.09), (0.01, 0.0)):
        ball(0.085, material("bead2", (0.95, 0.66, 0.2), 1.0, 0.25), (x, -0.2, z))
    return [(-0.05, 0.46)]


def talisman_rune():
    chain([(-1.05, 0.05, 1.5), (-0.12, 0.05, 0.82)], iron())
    chain([(1.05, 0.05, 1.5), (0.12, 0.05, 0.82)], iron())
    bail(iron(), 0.74)
    hexagon = [(x * 0.92, z) for x, z in circle(0, -0.14, 0.86, 6)]
    plate(hexagon, 0.26, iron(), bevel=0.08)
    plate([(x * 0.82, -0.14 + (z + 0.14) * 0.82) for x, z in hexagon], 0.16, stone((0.2, 0.22, 0.3)), y=-0.11, bevel=0.05)
    rune = glowing((0.3, 0.85, 1.0), 3.2)
    y = -0.21
    for line in ([(-0.02, -0.62), (-0.02, 0.34)], [(-0.02, 0.34), (0.3, 0.1), (-0.02, -0.14), (0.3, -0.38)], [(-0.02, -0.14), (-0.3, -0.36)]):
        tube([(x, y, z) for x, z in line], 0.042, rune, sides=8)
    for x, z in circle(0, -0.14, 0.73, 6):
        ball(0.055, silver(), (x * 0.92, -0.2, z))
    return [(0.22, 0.14), (-0.55, 0.28)]


def talisman_raven():
    chain([(-1.05, 0.05, 1.5), (-0.12, 0.05, 0.82)], dark_iron())
    chain([(1.05, 0.05, 1.5), (0.12, 0.05, 0.82)], dark_iron())
    bail(silver(), 0.72)
    raven = material("raven", (0.14, 0.15, 0.24), 0.9, 0.28, coat=0.6)
    for side in (-1.0, 1.0):
        for k, (angle, length) in enumerate(((58, 0.92), (32, 1.02), (6, 0.98), (-20, 0.86), (-45, 0.68))):
            outline = []
            for i in range(16):
                a = math.tau * i / 16
                outline.append((length * 0.5 + math.cos(a) * length * 0.5, math.sin(a) * 0.15))
            obj = plate(outline, 0.09, raven, y=0.08 - k * 0.015, bevel=0.03)
            obj.location = (side * 0.16, 0, -0.2)
            obj.rotation_euler = (0, -math.radians(angle) if side > 0 else -math.radians(180 - angle), 0)
            tip = Vector((side * math.cos(math.radians(angle)), 0, math.sin(math.radians(angle))))
            tube([Vector((side * 0.16, -0.0 - k * 0.015, -0.2)) + tip * 0.3, Vector((side * 0.16, -0.0 - k * 0.015, -0.2)) + tip * length * 0.9], 0.016, silver(), sides=6)
    torus(0.46, 0.09, silver(), location=(0, -0.1, -0.2))
    ball(0.42, material("eye", (1.0, 0.66, 0.05), 0.4, 0.04, glow=0.7, coat=1.0), (0, -0.04, -0.2), scale=(1, 0.75, 1))
    ball(0.2, material("pupil", (0.01, 0.01, 0.02), 0.2, 0.03, coat=1.0), (0, -0.33, -0.2), scale=(0.45, 0.4, 1.35))
    cone(0.1, 0.32, silver(), (0, -0.14, -0.64), (0, -0.1, -1))
    return [(-0.14, -0.04)]


def talisman_sun():
    chain([(-1.05, 0.05, 1.5), (-0.12, 0.05, 0.88)], gold())
    chain([(1.05, 0.05, 1.5), (0.12, 0.05, 0.88)], gold())
    bail(gold(), 0.8)
    for i in range(16):
        a = math.tau * i / 16 + math.pi / 2
        long = i % 2 == 0
        length = 0.42 if long else 0.24
        width = 0.14 if long else 0.1
        d = Vector((math.cos(a), 0, math.sin(a)))
        side = Vector((-d.z, 0, d.x))
        base = d * 0.56
        outline = [(base.x + side.x * width, base.z + side.z * width - 0.16), (base.x + d.x * length, base.z + d.z * length - 0.16),
                   (base.x - side.x * width, base.z - side.z * width - 0.16)]
        plate(outline, 0.1, gold(), y=0.04, bevel=0.03)
    plate(circle(0, -0.16, 0.6), 0.24, gold(), bevel=0.08)
    torus(0.47, 0.035, material("old_gold", (0.8, 0.52, 0.16), 1.0, 0.35), location=(0, -0.14, -0.16))
    for x, z in circle(0, -0.16, 0.47, 12):
        ball(0.038, silver(), (x, -0.16, z))
    bezel_holder = empty((0, -0.14, -0.16), (90, 0, 0))
    torus(0.3, 0.05, gold(), rotation=(0, 0, 0), parent=bezel_holder)
    brilliant(0.29, gem((1.0, 0.42, 0.02), 0.9), (0, -0.16, -0.16), rotation=(90, 0, 0), sides=10)
    return [(-0.1, -0.06), (0.4, 0.34)]


def talisman_forge():
    chain([(-1.05, 0.05, 1.5), (-0.12, 0.05, 0.86)], iron(), link=0.1, wire=0.032)
    chain([(1.05, 0.05, 1.5), (0.12, 0.05, 0.86)], iron(), link=0.1, wire=0.032)
    bail(iron(), 0.76)
    heart = []
    for i in range(60):
        t = math.tau * i / 60
        x = 16 * math.sin(t) ** 3
        z = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        heart.append((x * 0.049, z * 0.049 - 0.06))
    plate(heart, 0.2, dark_iron(), y=0.08, bevel=0.05)
    plate([(x * 0.76, -0.1 + (z + 0.1) * 0.76) for x, z in heart], 0.12, glowing((1.0, 0.34, 0.02), 1.7), y=-0.03, bevel=0.05)
    tube([(x, -0.07, z) for x, z in heart], 0.085, iron(), sides=12, closed=True)
    for x in (-0.3, 0.0, 0.3):
        tube([(x * 1.25, -0.11, 0.42 if x else 0.3), (x, -0.2, -0.1), (x * 0.25, -0.11, -0.78)], 0.042, iron(), sides=10)
    tube([(-0.7, -0.14, 0.0), (0.0, -0.24, -0.08), (0.7, -0.14, 0.0)], 0.055, gold(), sides=10)
    for x, z in ((-0.62, 0.34), (0.62, 0.34), (0.0, -0.74)):
        ball(0.075, gold(), (x, -0.16, z))
    brilliant(0.17, gem((1.0, 0.75, 0.15), 1.6), (0, -0.3, -0.08), rotation=(90, 0, 0), sides=6)
    return [(-0.33, 0.2), (0.06, -0.02)]


def talisman_tear():
    chain([(-1.05, 0.05, 1.5), (-0.1, 0.05, 0.92)], silver(), link=0.075, wire=0.02)
    chain([(1.05, 0.05, 1.5), (0.1, 0.05, 0.92)], silver(), link=0.075, wire=0.02)
    bail(silver(), 0.86)
    profile = [(0.02, -0.98), (0.3, -0.9), (0.52, -0.68), (0.6, -0.4), (0.52, -0.08), (0.33, 0.22), (0.16, 0.45), (0.05, 0.62)]
    lathe(profile, gem((0.35, 0.82, 1.0), 0.55), sides=9, smooth=False, scale=(1, 0.62, 1))
    m = silver()
    lathe([(0.21, 0.36), (0.17, 0.48), (0.07, 0.66), (0.04, 0.74)], m, sides=16)
    for side in (-1.0, 1.0):
        pts = [(side * 0.12, -0.16, 0.5), (side * 0.46, -0.3, 0.2), (side * 0.56, -0.33, -0.2), (side * 0.42, -0.34, -0.55), (side * 0.24, -0.34, -0.55)]
        tube(pts, [0.055, 0.048, 0.04, 0.03, 0.01], m, sides=10)
        cone(0.075, 0.34, gem((0.7, 0.95, 1.0), 0.8), (side * 0.18, 0.0, 0.42), (side * 0.8, 0, 0.6), sides=6)
    ball(0.085, gem((0.1, 0.3, 1.0), 0.8), (0, -0.2, 0.4))
    return [(-0.26, -0.22), (0.24, -0.62)]


def talisman_dragon():
    chain([(-1.05, 0.05, 1.52), (-0.14, 0.05, 0.94)], gold(), link=0.095, wire=0.03)
    chain([(1.05, 0.05, 1.52), (0.14, 0.05, 0.94)], gold(), link=0.095, wire=0.03)
    bail(gold(), 0.86)
    scale_mat = material("scale", (0.62, 0.07, 0.04), 0.65, 0.28, coat=0.8, bumps=0.15)
    for row, (z, xs) in enumerate(((0.56, (-0.25, 0.25)), (0.36, (-0.5, 0.0, 0.5)))):
        for x in xs:
            outline = [(x + math.cos(math.radians(a)) * 0.25, z + math.sin(math.radians(a)) * 0.17) for a in range(0, 181, 18)]
            outline += [(x - 0.2, z - 0.15), (x, z - 0.32), (x + 0.2, z - 0.15)]
            plate(outline, 0.13, scale_mat, y=0.02 - row * 0.07, bevel=0.055)
            tube([(x, -0.08 - row * 0.07, z + 0.14), (x, -0.08 - row * 0.07, z - 0.24)], [0.028, 0.006], gold(), sides=8)
    center = Vector((0, -0.05, -0.36))
    eye = material("dragon_eye", (1.0, 0.45, 0.03), 0.65, 0.03, glow=0.25, coat=1.0, bumps=0.1, scale=5)
    ball(0.45, eye, center, scale=(1, 0.8, 1))
    ball(0.3, material("iris", (1.0, 0.75, 0.1), 0.6, 0.03, glow=0.5, coat=1.0), center + Vector((0, -0.17, 0)), scale=(1, 0.75, 1))
    ball(0.22, material("slit", (0.02, 0.0, 0.0), 0.2, 0.03, coat=1.0), center + Vector((0, -0.37, 0)), scale=(0.28, 0.35, 1.45))
    m = gold()
    torus(0.5, 0.06, m, location=(center.x, -0.02, center.z))
    for angle in (35, 145, 215, 325):
        a = math.radians(angle)
        out = Vector((math.cos(a), 0, math.sin(a)))
        pts = [center + out * 0.72, center + out * 0.66 + Vector((0, -0.24, 0)), center + out * 0.44 + Vector((0, -0.4, 0)), center + out * 0.28 + Vector((0, -0.42, 0))]
        tube(pts, [0.11, 0.09, 0.055, 0.006], m, sides=12)
        ball(0.115, m, center + out * 0.72)
    for side in (-1.0, 1.0):
        pts = [(side * 0.38, 0.05, 0.56), (side * 0.72, 0.02, 0.66), (side * 0.94, 0.0, 0.92), (side * 0.9, 0.0, 1.14)]
        tube(pts, [0.11, 0.085, 0.05, 0.006], bone(), sides=12)
    cone(0.13, 0.34, m, (0, -0.05, -0.86), (0, -0.05, -1))
    return [(-0.18, -0.2), (0.33, -0.56), (-0.45, 0.42)]


ICONS = {
    "ring_copper": (ring_copper, "common"), "ring_silver": (ring_silver, "common"),
    "ring_fang": (ring_fang, "uncommon"), "ring_moss": (ring_moss, "uncommon"),
    "ring_wind": (ring_wind, "rare"), "ring_sage": (ring_sage, "rare"),
    "ring_blood": (ring_blood, "epic"), "ring_stone": (ring_stone, "epic"),
    "ring_frost": (ring_frost, "legendary"), "ring_shadow": (ring_shadow, "legendary"),
    "talisman_wood": (talisman_wood, "common"), "talisman_bone": (talisman_bone, "common"),
    "talisman_feather": (talisman_feather, "uncommon"), "talisman_rune": (talisman_rune, "uncommon"),
    "talisman_raven": (talisman_raven, "rare"), "talisman_sun": (talisman_sun, "rare"),
    "talisman_forge": (talisman_forge, "epic"), "talisman_tear": (talisman_tear, "epic"),
    "talisman_dragon": (talisman_dragon, "legendary"),
}

os.makedirs(OUT, exist_ok=True)
for name, (build, rarity) in ICONS.items():
    if ONLY and name not in ONLY:
        continue
    random.seed(name)
    scene = setup(RIM[rarity])
    sparkles = build()
    bpy.context.view_layer.update()
    marks = []
    for x, z in sparkles:
        at = world_to_camera_view(scene, scene.camera, Vector((x, -0.5, z)))
        marks.append([at.x, 1.0 - at.y])
    scene.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)
    with open(os.path.join(OUT, name + ".json"), "w", encoding="utf-8") as fh:
        json.dump({"sparkles": marks, "rarity": rarity}, fh)
    print("ICON", name)
