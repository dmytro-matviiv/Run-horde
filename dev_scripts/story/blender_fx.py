"""Моделі для кастів Вія: ліпить, запікає текстури та експортує GLB.

blender -b --factory-startup -P blender_fx.py [-- назва ...]
"""
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

OUT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", "..", "assets", "models", "story", "fx"))
os.makedirs(OUT, exist_ok=True)


# --- геометрія ---

def new_object(name, bm, material, smooth=False):
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(material)
    for poly in mesh.polygons:
        poly.use_smooth = smooth
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def crystal(material, base, direction, height, radius, sides, seed, twist=0.35, bevel=False):
    """Гранчастий кристал: неправильна призма з косим вістрям."""
    rng = random.Random(seed)
    bm = bmesh.new()
    rings = []
    for level, (at, wide) in enumerate(((-0.12, 1.05), (0.28, 1.0), (0.66, 0.74))):
        ring = []
        for i in range(sides):
            a = math.tau * i / sides + level * twist + rng.uniform(-0.22, 0.22)
            r = radius * wide * rng.uniform(0.72, 1.18)
            ring.append(bm.verts.new((math.cos(a) * r, math.sin(a) * r, height * at * rng.uniform(0.9, 1.1))))
        rings.append(ring)
    tip = bm.verts.new((rng.uniform(-0.4, 0.4) * radius, rng.uniform(-0.4, 0.4) * radius, height))
    for lower, upper in zip(rings, rings[1:]):
        for i in range(sides):
            j = (i + 1) % sides
            bm.faces.new((lower[i], lower[j], upper[j], upper[i]))
    for i in range(sides):
        bm.faces.new((rings[-1][i], rings[-1][(i + 1) % sides], tip))
    bm.faces.new(list(reversed(rings[0])))
    if bevel:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=radius * 0.09, segments=1, affect="EDGES", profile=0.5)
    turn = Vector((0, 0, 1)).rotation_difference(Vector(direction).normalized()).to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=Matrix.Translation(base) @ turn, verts=bm.verts)
    return new_object("crystal", bm, material)


def chunk(material, at, size, seed, tilt=0.6):
    """Уламок плити: перекошений брусок зі збитими кутами."""
    rng = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        v.co += Vector((rng.uniform(-1, 1) * size[0], rng.uniform(-1, 1) * size[1], rng.uniform(-1, 1) * size[2])) * 0.2
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(size) * 0.18, segments=1, affect="EDGES", profile=0.5)
    turn = Matrix.Rotation(rng.uniform(-tilt, tilt), 4, "X") @ Matrix.Rotation(rng.uniform(-tilt, tilt), 4, "Y") \
        @ Matrix.Rotation(rng.uniform(0, math.tau), 4, "Z")
    bmesh.ops.transform(bm, matrix=Matrix.Translation(at) @ turn, verts=bm.verts)
    return new_object("chunk", bm, material)


def bezier(points, t):
    pts = [Vector(p) for p in points]
    while len(pts) > 1:
        pts = [a.lerp(b, t) for a, b in zip(pts, pts[1:])]
    return pts[0]


def vine(material, points, radius, seed, segments=14, sides=7, tip=0.08, gnarl=0.35, thorns=0, strand=None):
    """Покручений корінь: труба вздовж кривої з вузлами, борознами й колючками."""
    rng = random.Random(seed)
    path = [bezier(points, i / segments) for i in range(segments + 1)]
    if strand is not None:
        # Жила, що обвиває головний стовбур.
        turns, offset, phase = strand
        wound = []
        for i, p in enumerate(path):
            t = i / segments
            ahead = (path[min(i + 1, segments)] - path[max(i - 1, 0)]).normalized()
            side = ahead.orthogonal().normalized()
            a = phase + t * turns * math.tau
            wound.append(p + (side * math.cos(a) + ahead.cross(side) * math.sin(a)) * offset * (1.0 - t * 0.6))
        path = wound
    bm = bmesh.new()
    rings = []
    side = None
    for i, p in enumerate(path):
        t = i / segments
        ahead = (path[min(i + 1, segments)] - path[max(i - 1, 0)]).normalized()
        if side is None:
            side = ahead.orthogonal().normalized()
        side = (side - ahead * side.dot(ahead)).normalized()
        up = ahead.cross(side)
        r = radius * (tip + (1.0 - tip) * (1.0 - t) ** 0.85)
        ring = []
        for k in range(sides):
            a = math.tau * k / sides + t * 2.2
            bump = 1.0 + gnarl * noise.noise(Vector((k * 1.7, t * 7.0, seed * 0.31))) + (0.16 if k % 2 == 0 else -0.1)
            ring.append(bm.verts.new(p + (side * math.cos(a) + up * math.sin(a)) * r * bump))
        rings.append(ring)
    for lower, upper in zip(rings, rings[1:]):
        for k in range(sides):
            j = (k + 1) % sides
            bm.faces.new((lower[k], lower[j], upper[j], upper[k]))
    bm.faces.new(rings[-1])
    bm.faces.new(list(reversed(rings[0])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    parts = [new_object("vine", bm, material, smooth=False)]
    for n in range(thorns):
        t = rng.uniform(0.15, 0.82)
        i = int(t * segments)
        ahead = (path[i + 1] - path[i]).normalized()
        out = ahead.orthogonal().normalized()
        out.rotate(Matrix.Rotation(rng.uniform(0, math.tau), 3, ahead))
        r = radius * (tip + (1.0 - tip) * (1.0 - t) ** 0.85)
        parts.append(crystal(material, path[i] + out * r * 0.6, out + ahead * 0.55,
                             r * rng.uniform(1.6, 2.6), r * 0.34, 4, seed * 97 + n))
    return parts


# --- матеріали для запікання ---

class Paint:
    """Вузли кольору та свічення, які потім запікаються в текстуру."""

    def __init__(self, name):
        self.material = bpy.data.materials.new(name)
        self.material.use_nodes = True
        self.tree = self.material.node_tree
        self.tree.nodes.clear()
        self.output = self.tree.nodes.new("ShaderNodeOutputMaterial")
        self.emission = self.tree.nodes.new("ShaderNodeEmission")
        self.tree.links.new(self.emission.outputs[0], self.output.inputs["Surface"])
        self.target = self.tree.nodes.new("ShaderNodeTexImage")
        coords = self.tree.nodes.new("ShaderNodeTexCoord")
        self.position = coords.outputs["Object"]
        self.color = None
        self.glow = None

    def node(self, kind, **settings):
        made = self.tree.nodes.new(kind)
        for key, value in settings.items():
            setattr(made, key, value)
        return made

    def link(self, a, b):
        self.tree.links.new(a, b)

    def height(self, low, high):
        split = self.node("ShaderNodeSeparateXYZ")
        self.link(self.position, split.inputs[0])
        remap = self.node("ShaderNodeMapRange")
        self.link(split.outputs["Z"], remap.inputs["Value"])
        remap.inputs["From Min"].default_value = low
        remap.inputs["From Max"].default_value = high
        return remap.outputs["Result"]

    def noise(self, scale, stretch=(1, 1, 1), detail=4.0):
        mapping = self.node("ShaderNodeMapping")
        mapping.inputs["Scale"].default_value = stretch
        self.link(self.position, mapping.inputs["Vector"])
        tex = self.node("ShaderNodeTexNoise")
        tex.inputs["Scale"].default_value = scale
        tex.inputs["Detail"].default_value = detail
        self.link(mapping.outputs[0], tex.inputs["Vector"])
        return tex.outputs["Fac"]

    def cracks(self, scale, width):
        tex = self.node("ShaderNodeTexVoronoi", feature="DISTANCE_TO_EDGE")
        tex.inputs["Scale"].default_value = scale
        warp = self.node("ShaderNodeTexNoise")
        warp.inputs["Scale"].default_value = scale * 1.6
        self.link(self.position, warp.inputs["Vector"])
        add = self.node("ShaderNodeVectorMath", operation="MULTIPLY_ADD")
        self.link(warp.outputs["Color"], add.inputs[0])
        add.inputs[1].default_value = (0.35 / scale,) * 3
        self.link(self.position, add.inputs[2])
        self.link(add.outputs[0], tex.inputs["Vector"])
        return self.ramp(tex.outputs["Distance"], [(0.0, (1, 1, 1)), (width, (0, 0, 0))])

    def edges(self):
        geometry = self.node("ShaderNodeNewGeometry")
        return self.ramp(geometry.outputs["Pointiness"], [(0.5, (0, 0, 0)), (0.62, (1, 1, 1))])

    def ramp(self, factor, stops):
        made = self.node("ShaderNodeValToRGB")
        elements = made.color_ramp.elements
        while len(elements) < len(stops):
            elements.new(0.5)
        for element, (position, color) in zip(elements, stops):
            element.position = position
            element.color = (*color, 1.0)
        self.link(factor, made.inputs["Fac"])
        return made.outputs["Color"]

    def mix(self, a, b, factor, blend="MIX"):
        made = self.node("ShaderNodeMix", data_type="RGBA", blend_type=blend)
        for socket, value in ((made.inputs[0], factor), (made.inputs[6], a), (made.inputs[7], b)):
            if isinstance(value, (int, float)):
                socket.default_value = value
            elif isinstance(value, tuple):
                socket.default_value = (*value, 1.0)
            else:
                self.link(value, socket)
        return made.outputs[2]


def crystal_paint(top, seed):
    p = Paint("crystal%d" % seed)
    h = p.height(0.0, top)
    base = p.ramp(h, [(0.0, (0.012, 0.02, 0.035)), (0.35, (0.02, 0.11, 0.14)), (0.7, (0.08, 0.42, 0.40)), (1.0, (0.62, 1.0, 0.9))])
    base = p.mix(base, (0.02, 0.05, 0.09), p.ramp(p.noise(3.5), [(0.42, (1, 1, 1)), (0.62, (0, 0, 0))]), "MIX")
    base = p.mix(base, (0.55, 0.9, 0.85), p.edges())
    veins = p.cracks(3.2, 0.035)
    base = p.mix(base, (0.5, 1.0, 0.88), veins)
    p.color = base
    tips = p.ramp(h, [(0.55, (0, 0, 0)), (1.0, (0.55, 1.0, 0.86))])
    p.glow = p.mix(tips, (0.25, 0.9, 0.7), p.mix((0, 0, 0), veins, p.ramp(h, [(0.1, (1, 1, 1)), (0.9, (0.2, 0.2, 0.2))])), "ADD")
    return p


def stone_paint(glow_width=0.03, scale=2.2, name="stone"):
    p = Paint(name)
    base = p.ramp(p.noise(2.4), [(0.3, (0.028, 0.028, 0.045)), (0.52, (0.085, 0.082, 0.115)), (0.72, (0.20, 0.19, 0.23))])
    base = p.mix(base, (0.06, 0.09, 0.05), p.ramp(p.noise(1.3, detail=6.0), [(0.56, (0, 0, 0)), (0.66, (1, 1, 1))]))
    base = p.mix(base, (0.42, 0.42, 0.5), p.edges())
    base = p.mix(base, (0.3, 0.3, 0.36), p.ramp(p.noise(22.0), [(0.62, (0, 0, 0)), (0.72, (1, 1, 1))]))
    cracks = p.cracks(scale, glow_width)
    base = p.mix(base, (0.008, 0.02, 0.022), p.cracks(scale, glow_width * 2.6))
    p.color = p.mix(base, (0.35, 0.95, 0.75), cracks)
    p.glow = p.mix((0, 0, 0), (0.2, 0.85, 0.65), cracks)
    return p


def bark_paint(top, name="bark"):
    p = Paint(name)
    streak = p.noise(5.0, (3.0, 3.0, 0.45))
    base = p.ramp(streak, [(0.34, (0.012, 0.006, 0.005)), (0.52, (0.062, 0.03, 0.018)), (0.7, (0.17, 0.095, 0.05))])
    base = p.mix(base, (0.05, 0.11, 0.035), p.ramp(p.noise(2.0), [(0.55, (0, 0, 0)), (0.68, (1, 1, 1))]))
    base = p.mix(base, (0.42, 0.28, 0.15), p.edges())
    h = p.height(0.0, top)
    base = p.mix(base, (0.55, 0.45, 0.30), p.ramp(h, [(0.72, (0, 0, 0)), (1.0, (1, 1, 1))]))
    veins = p.mix((0, 0, 0), p.cracks(2.6, 0.022), p.ramp(p.noise(1.1), [(0.48, (0, 0, 0)), (0.6, (1, 1, 1))]))
    p.color = p.mix(base, (0.3, 0.85, 0.6), veins)
    p.glow = p.mix((0, 0, 0), (0.18, 0.75, 0.5), veins)
    return p


# --- запікання й експорт ---

def pixels(image):
    data = np.empty(image.size[0] * image.size[1] * 4, dtype=np.float32)
    image.pixels.foreach_get(data)
    return data


def finish(name, paints, size=512, roughness=0.75, glow=2.2, ao=True):
    """Злити частини в один меш, розгорнути, запекти й зберегти GLB."""
    obj = join_parts(name)
    bake_to_material(obj, name, paints, size, roughness, glow, ao)
    obj.data.calc_loop_triangles()
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB",
                              use_selection=True, export_yup=True, export_apply=True)
    print("FX", name, "tris", len(obj.data.loop_triangles))


def join_parts(name):
    parts = [o for o in bpy.context.scene.collection.all_objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = obj.data.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def bake_to_material(obj, name, paints, size, roughness, glow, ao=True):
    """Розгортка, запікання кольору, свічення й тіней і матеріал із текстурами."""
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=0.006)
    bpy.ops.object.mode_set(mode="OBJECT")

    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.render.bake.margin = 6
    albedo = bpy.data.images.new(name + "_color", size, size, alpha=False)
    emit = bpy.data.images.new(name + "_glow", size // 2, size // 2, alpha=False)
    shade = bpy.data.images.new(name + "_ao", size // 2, size // 2, alpha=False)
    shade.colorspace_settings.name = "Non-Color"

    def bake(image, which, kind, samples):
        for paint in paints:
            paint.target.image = image
            paint.tree.nodes.active = paint.target
            if which is not None:
                paint.tree.links.new(getattr(paint, which), paint.emission.inputs["Color"])
        scene.cycles.samples = samples
        bpy.ops.object.bake(type=kind)

    bake(albedo, "color", "EMIT", 1)
    bake(emit, "glow", "EMIT", 1)
    if ao:
        world = scene.world or bpy.data.worlds.new("w")
        scene.world = world
        world.light_settings.distance = 0.6
        bake(shade, None, "AO", 24)
        big = pixels(shade).reshape(size // 2, size // 2, 4).repeat(2, 0).repeat(2, 1)
        data = pixels(albedo).reshape(size, size, 4)
        data[..., :3] *= 0.42 + 0.72 * np.clip(big[..., :3], 0, 1)
        albedo.pixels.foreach_set(np.clip(data, 0, 1).ravel())
    albedo.pack()
    emit.pack()

    final = bpy.data.materials.new(name)
    final.use_nodes = True
    shader = final.node_tree.nodes["Principled BSDF"]
    color_node = final.node_tree.nodes.new("ShaderNodeTexImage")
    color_node.image = albedo
    glow_node = final.node_tree.nodes.new("ShaderNodeTexImage")
    glow_node.image = emit
    final.node_tree.links.new(color_node.outputs["Color"], shader.inputs["Base Color"])
    final.node_tree.links.new(glow_node.outputs["Color"], shader.inputs["Emission Color"])
    shader.inputs["Emission Strength"].default_value = glow
    shader.inputs["Roughness"].default_value = roughness
    obj.data.materials.clear()
    obj.data.materials.append(final)
    for poly in obj.data.polygons:
        poly.material_index = 0


# --- самі моделі ---

def shards(variant):
    """Жмут кристалів, що вибиваються з-під підлоги."""
    rng = random.Random(40 + variant)
    ice = crystal_paint(1.55, variant)
    rock = stone_paint(0.035, 3.0, "base%d" % variant)
    main_tilt = Vector((rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), 1.0))
    crystal(ice.material, Vector((0, 0, 0)), main_tilt, 1.6, 0.25, 6, variant * 11 + 1, bevel=True)
    count = 4 + variant % 2
    for i in range(count):
        a = math.tau * i / count + rng.uniform(-0.4, 0.4)
        out = Vector((math.cos(a), math.sin(a), 0))
        crystal(ice.material, out * rng.uniform(0.2, 0.34), out * rng.uniform(0.35, 0.9) + Vector((0, 0, 1)),
                rng.uniform(0.45, 1.05), rng.uniform(0.09, 0.16), 5, variant * 31 + i)
    for i in range(5):
        a = math.tau * i / 5 + rng.uniform(-0.3, 0.3)
        out = Vector((math.cos(a), math.sin(a), 0))
        chunk(rock.material, out * rng.uniform(0.38, 0.55) + Vector((0, 0, 0.04)),
              (rng.uniform(0.2, 0.34), rng.uniform(0.16, 0.28), rng.uniform(0.09, 0.17)), variant * 57 + i)
    finish("shard_%s" % "abc"[variant], [ice, rock], 512, 0.35, 1.8)


def roots(variant):
    """Колючі корені, що вистрілюють з підлоги."""
    rng = random.Random(90 + variant)
    wood = bark_paint(2.8)
    mat = wood.material
    main = [(0, 0, -0.3), (rng.uniform(-0.6, 0.6), rng.uniform(-0.6, 0.6), 1.1),
            (rng.uniform(-0.7, 0.7), rng.uniform(-0.7, 0.7), 2.3), (rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), 2.85)]
    vine(mat, main, 0.27, variant * 5 + 1, 18, 8, thorns=9)
    vine(mat, main, 0.085, variant * 5 + 2, 22, 5, strand=(1.6, 0.27, 0.0))
    count = 5
    for i in range(count):
        a = math.tau * i / count + rng.uniform(-0.3, 0.3)
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-out.y, out.x, 0))
        tall = rng.uniform(1.0, 2.0)
        points = [out * 0.25 + Vector((0, 0, -0.25)), out * rng.uniform(0.7, 1.0) + Vector((0, 0, tall * 0.6)),
                  out * rng.uniform(0.9, 1.35) + side * 0.35 + Vector((0, 0, tall)),
                  out * rng.uniform(0.55, 0.9) + side * 0.6 + Vector((0, 0, tall * rng.uniform(0.75, 1.1)))]
        vine(mat, points, rng.uniform(0.11, 0.17), variant * 17 + i, 14, 6, thorns=4)
    rock = stone_paint(0.03, 3.0)
    for i in range(7):
        a = math.tau * i / 7 + rng.uniform(-0.3, 0.3)
        out = Vector((math.cos(a), math.sin(a), 0))
        chunk(rock.material, out * rng.uniform(0.45, 0.8) + Vector((0, 0, 0.03)),
              (rng.uniform(0.22, 0.4), rng.uniform(0.18, 0.3), rng.uniform(0.08, 0.16)), variant * 71 + i)
    finish("root_%s" % "ab"[variant], [wood, rock], 512, 0.85, 2.0)


def boulder(variant):
    """Брила зі склепіння: ламані грані та сяйні тріщини."""
    rng = random.Random(130 + variant)
    rock = stone_paint(0.028, 1.5)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1.0)
    offset = Vector((variant * 4.1, 1.7, 0.4))
    for v in bm.verts:
        v.co *= 1.0 + 0.42 * noise.noise(v.co * 1.4 + offset) + 0.16 * noise.noise(v.co * 3.7 + offset)
    # Сколи: площинами зрізаємо горби, щоб з'явились пласкі грані.
    for _i in range(9):
        normal = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))).normalized()
        limit = rng.uniform(0.82, 1.0)
        for v in bm.verts:
            over = v.co.dot(normal) - limit
            if over > 0.0:
                v.co -= normal * over
    obj = new_object("rock", bm, rock.material)
    squash = obj.modifiers.new("low", "DECIMATE")
    squash.ratio = 0.14
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier="low")
    finish("boulder_%s" % "ab"[variant], [rock], 512, 0.9, 2.4)


def cage():
    """Кліть: дванадцять переплетених коренів змикаються над полоненим."""
    rng = random.Random(7)
    wood = bark_paint(2.6)
    mat = wood.material
    for i in range(10):
        a = math.tau * i / 10
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-out.y, out.x, 0))
        tall = rng.uniform(2.15, 2.6)
        lean = 0.55 if i % 2 == 0 else -0.55
        points = [out * 1.2 + Vector((0, 0, -0.2)), out * 1.45 + side * lean * 0.7 + Vector((0, 0, tall * 0.6)),
                  out * 0.8 + side * lean + Vector((0, 0, tall * 1.08)), out * 0.08 - side * lean * 0.3 + Vector((0, 0, tall * 0.86))]
        vine(mat, points, rng.uniform(0.11, 0.15), i + 3, 16, 6, thorns=4)
    for turn, level, wide in ((1, 0.55, 1.34), (-1, 1.35, 1.27)):
        # Лоза в'ється навколо кліті: чотири дуги поспіль.
        for quarter in range(4):
            ring = []
            for k in range(4):
                a = turn * math.tau * (quarter + k / 3.0) / 4.0
                r = wide * (1.11 if k in (1, 2) else 1.0)
                ring.append((math.cos(a) * r, math.sin(a) * r, level + (quarter + k / 3.0) * 0.07))
            vine(mat, ring, 0.07, int(level * 10) + quarter, 9, 5, tip=0.8, thorns=2)
    finish("cage", [wood], 512, 0.85, 2.0)


def crater():
    """Розтрощена підлога: плити стали сторч довкола удару (радіус 1)."""
    rng = random.Random(3)
    rock = stone_paint(0.022, 5.5)
    for ring, (radius, count, length, width, high, tilt) in enumerate(
            ((0.34, 8, 0.24, 0.16, 0.035, 0.28), (0.62, 12, 0.26, 0.21, 0.05, 0.42), (0.9, 17, 0.17, 0.2, 0.04, 0.55))):
        for i in range(count):
            a = math.tau * i / count + rng.uniform(-0.14, 0.14)
            bm = bmesh.new()
            bmesh.ops.create_cube(bm, size=1.0)
            for v in bm.verts:
                taper = 0.7 if v.co.x < 0 else 1.0
                v.co = Vector((v.co.x * length, v.co.y * width * taper, v.co.z * high))
                v.co += Vector((rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), rng.uniform(-0.008, 0.008)))
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.008, segments=1, affect="EDGES", profile=0.5)
            lean = -tilt * rng.uniform(0.5, 1.3)
            turn = Matrix.Rotation(a, 4, "Z") @ Matrix.Translation((radius, 0, high * 0.5 + math.sin(-lean) * length * 0.3)) \
                @ Matrix.Rotation(lean, 4, "Y") @ Matrix.Rotation(rng.uniform(-0.2, 0.2), 4, "X")
            bmesh.ops.transform(bm, matrix=turn, verts=bm.verts)
            new_object("slab", bm, rock.material)
    for i in range(46):
        a = rng.uniform(0, math.tau)
        r = rng.uniform(0.1, 1.15)
        s = rng.uniform(0.02, 0.055)
        chunk(rock.material, Vector((math.cos(a) * r, math.sin(a) * r, s * 0.4)), (s, s * 0.8, s * 0.7), 500 + i, 1.2)
    finish("crater", [rock], 512, 0.9, 2.2, ao=False)


def beam():
    """Промінь погляду вздовж -Y (у грі +Z), довжина 1: серцевина та три стрічки."""
    material = bpy.data.materials.new("beam")
    for name, radius, turns, width, count in (("core", 0.2, 0.0, 0.0, 1), ("shell", 0.42, 0.0, 0.0, 1), ("ribbon", 0.55, 2.0, 0.13, 3)):
        for n in range(count):
            bm = bmesh.new()
            uvs = bm.loops.layers.uv.new("UVMap")
            steps = 72
            sides = 8 if count == 1 else 1
            grid = []
            for i in range(steps + 1):
                t = i / steps
                swell = 0.55 + 0.45 * min(t * 6.0, 1.0)
                row = []
                for k in range(sides + 1):
                    if count == 1:
                        a = math.tau * k / sides
                        r = radius * swell
                        row.append(bm.verts.new((math.cos(a) * r, -t, math.sin(a) * r)))
                    else:
                        a = math.tau * (n / count + t * turns) + (k - 0.5) * width * 2.0
                        r = radius * swell * (1.0 + 0.14 * math.sin(t * 17.0 + n * 2.0))
                        row.append(bm.verts.new((math.cos(a) * r, -t, math.sin(a) * r)))
                grid.append(row)
            for i in range(steps):
                for k in range(sides):
                    corners = ((i, k), (i, k + 1), (i + 1, k + 1), (i + 1, k))
                    face = bm.faces.new([grid[a][b] for a, b in corners])
                    for loop, (a, b) in zip(face.loops, corners):
                        loop[uvs].uv = (b / sides, a / steps)
            new_object("%s_%d" % (name, n), bm, material, smooth=True)
    for o in list(bpy.context.collection.objects):
        o.select_set(True)
    for name in ("core", "shell"):
        bpy.data.objects[name + "_0"].name = name
    ribbons = [o for o in bpy.context.collection.objects if o.name.startswith("ribbon")]
    bpy.ops.object.select_all(action="DESELECT")
    for o in ribbons:
        o.select_set(True)
    bpy.context.view_layer.objects.active = ribbons[0]
    bpy.ops.object.join()
    ribbons[0].name = "ribbon"
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "gaze_beam.glb"), export_format="GLB",
                              use_selection=True, export_yup=True, export_materials="NONE")
    print("FX gaze_beam")


ASSETS = {
    "shard_a": lambda: shards(0), "shard_b": lambda: shards(1), "shard_c": lambda: shards(2),
    "root_a": lambda: roots(0), "root_b": lambda: roots(1),
    "boulder_a": lambda: boulder(0), "boulder_b": lambda: boulder(1),
    "cage": cage, "crater": crater, "gaze_beam": beam,
}

if __name__ == "__main__":
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(ASSETS)
    for key in wanted:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        ASSETS[key]()
