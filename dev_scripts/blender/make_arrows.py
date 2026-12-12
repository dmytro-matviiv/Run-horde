"""Стріли: blender -b --factory-startup --python make_arrows.py -- <тека assets/models/arrows>

Стріла лежить уздовж +Y Blender (у Godot це «вперед», -Z), довжина ~0.95 м:
дерев'яне древко з обмотками, гранований наконечник, три пера з темним кінчиком,
хвостовик. Два матеріали (матовий і металевий), кольори — у вершинах.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

OUT = sys.argv[sys.argv.index("--") + 1]

# variant: древко, обмотка, пір'я, кінчик пір'я, метал наконечника, світіння (або None), зубці
VARIANTS = {
    "hunter": ((0.36, 0.22, 0.11), (0.55, 0.12, 0.08), (0.86, 0.82, 0.74), (0.34, 0.2, 0.1), (0.42, 0.43, 0.46), None, False),
    "ash": ((0.66, 0.55, 0.38), (0.2, 0.3, 0.22), (0.62, 0.66, 0.68), (0.14, 0.15, 0.17), (0.66, 0.68, 0.72), None, False),
    "hawk": ((0.2, 0.12, 0.07), (0.82, 0.62, 0.18), (0.66, 0.44, 0.17), (0.16, 0.09, 0.05), (0.72, 0.5, 0.22), None, True),
    "storm": ((0.08, 0.12, 0.24), (0.3, 0.8, 0.95), (0.55, 0.82, 1.0), (0.1, 0.3, 0.75), (0.75, 0.85, 0.95), (0.3, 0.85, 1.0), False),
    "dragon": ((0.14, 0.05, 0.04), (0.95, 0.66, 0.2), (0.9, 0.22, 0.05), (1.0, 0.68, 0.12), (0.24, 0.06, 0.05), (1.0, 0.38, 0.05), True),
    "enemy": ((0.24, 0.17, 0.1), (0.16, 0.13, 0.1), (0.42, 0.4, 0.37), (0.2, 0.19, 0.18), (0.32, 0.31, 0.3), None, False),
}


def srgb_to_linear(c):
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)


class Builder:
    """Збирає всі частини в один меш; кожна грань має колір і матеріал."""

    def __init__(self):
        self.bm = bmesh.new()
        self.color = self.bm.loops.layers.float_color.new("Col")

    def face(self, points, color, material, inside=None):
        verts = [self.bm.verts.new(p) for p in points]
        face = self.bm.faces.new(verts)
        face.material_index = material
        if inside is not None:
            # грань дивиться назовні — геть від точки всередині деталі
            face.normal_update()
            if (face.calc_center_median() - inside).dot(face.normal) < 0.0:
                face.normal_flip()
        linear = srgb_to_linear(color) + (1.0,)
        for loop in face.loops:
            loop[self.color] = linear
        return face

    def tube(self, y0, y1, r0, r1, color, material, sides=8, cap0=False, cap1=False, grain=0.0, at=Vector((0.0, 0.0, 0.0))):
        ring = lambda y, r: [at + Vector((math.cos(math.tau * i / sides) * r, y, math.sin(math.tau * i / sides) * r)) for i in range(sides)]
        a, b = ring(y0, r0), ring(y1, r1)
        inside = at + Vector((0.0, (y0 + y1) * 0.5, 0.0))
        for i in range(sides):
            j = (i + 1) % sides
            # grain — світліші й темніші волокна деревини по колу
            shade = 1.0 + grain * (1.0 if i % 2 == 0 else -1.0)
            self.face([a[i], b[i], b[j], a[j]], tuple(min(1.0, v * shade) for v in color), material, inside)
        if cap0:
            self.face(a, color, material, inside)
        if cap1:
            self.face(b, color, material, inside)


def head(b, color, barbed):
    """Листоподібний наконечник із ребром жорсткості; у «хижих» стріл — зубці назад."""
    inside = Vector((0.0, 0.39, 0.0))
    if barbed:
        outline = [(0.0, 0.51), (0.032, 0.462), (0.062, 0.405), (0.078, 0.35), (0.08, 0.295), (0.036, 0.345), (0.017, 0.348)]
    else:
        outline = [(0.0, 0.51), (0.031, 0.465), (0.058, 0.415), (0.066, 0.375), (0.05, 0.338), (0.028, 0.335), (0.017, 0.348)]
    light = tuple(min(1.0, v * 1.3) for v in color)
    dark = tuple(v * 0.68 for v in color)
    for flat in (1.0, -1.0):
        high = Vector((0.0, 0.43, 0.021 * flat))
        low = Vector((0.0, 0.35, 0.021 * flat))
        for side in (-1.0, 1.0):
            pts = [Vector((side * x, y, 0.0)) for x, y in outline]
            shade = light if side * flat > 0 else dark
            b.face([pts[0], pts[1], high], shade, 1, inside)
            b.face([pts[1], pts[2], high], shade, 1, inside)
            b.face([pts[2], pts[3], high], shade, 1, inside)
            b.face([pts[3], low, high], color, 1, inside)
            for i in range(3, len(pts) - 1):
                b.face([pts[i], pts[i + 1], low], color, 1, inside)


def vane(b, angle, main, tip):
    """Перо: вигнутий край, смужка іншого кольору й дві зазубрини, як у справжнього."""
    turn = Matrix.Rotation(angle, 4, "Y")
    at = lambda r, y: turn @ Vector((0.0, y, r))
    parts = [
        ([(0.018, -0.165), (0.052, -0.2), (0.084, -0.25), (0.018, -0.262)], main),
        ([(0.018, -0.262), (0.084, -0.25), (0.102, -0.29), (0.018, -0.305)], main),
        ([(0.018, -0.305), (0.102, -0.29), (0.11, -0.322), (0.018, -0.338)], tip),
        ([(0.018, -0.338), (0.11, -0.322), (0.112, -0.362), (0.084, -0.372), (0.018, -0.372)], main),
        ([(0.018, -0.372), (0.084, -0.372), (0.11, -0.388), (0.108, -0.415), (0.018, -0.405)], main),
        ([(0.018, -0.405), (0.108, -0.415), (0.096, -0.445), (0.018, -0.418)], tip),
    ]
    for outline, color in parts:
        b.face([at(r, y) for r, y in outline], color, 0)


def build(name):
    wood, thread, feather, feather_tip, metal, glow, barbed = VARIANTS[name]
    b = Builder()
    b.tube(-0.43, 0.33, 0.019, 0.021, wood, 0, grain=0.14)
    # обмотки біля наконечника (подвійна) й біля пір'я
    b.tube(0.262, 0.284, 0.027, 0.027, thread, 0, cap0=True, cap1=True)
    b.tube(0.292, 0.314, 0.027, 0.027, thread, 0, cap0=True, cap1=True)
    b.tube(-0.166, -0.14, 0.025, 0.025, thread, 0, cap0=True, cap1=True)
    b.tube(-0.44, -0.415, 0.026, 0.026, thread, 0, cap0=True, cap1=True)
    # втулка наконечника й хвостовик із вирізом для тятиви
    b.tube(0.3, 0.36, 0.028, 0.018, tuple(v * 0.75 for v in metal), 1, cap0=True)
    for side in (-1.0, 1.0):
        b.tube(-0.478, -0.44, 0.008, 0.01, thread, 0, sides=5, cap0=True, at=Vector((side * 0.013, 0.0, 0.0)))
    head(b, metal, barbed)
    for i in range(3):
        vane(b, math.tau * i / 3.0, feather, feather_tip)

    mesh = bpy.data.meshes.new("arrow_" + name)
    b.bm.normal_update()
    b.bm.to_mesh(mesh)
    b.bm.free()
    for material in (matte_material(), metal_material(glow)):
        mesh.materials.append(material)
    obj = bpy.data.objects.new("arrow_" + name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def make_material(name, metallic, roughness, glow=None):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    material.use_backface_culling = False
    nodes = material.node_tree.nodes
    bsdf = nodes["Principled BSDF"]
    attribute = nodes.new("ShaderNodeAttribute")
    attribute.attribute_name = "Col"
    material.node_tree.links.new(attribute.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if glow is not None:
        bsdf.inputs["Emission Color"].default_value = srgb_to_linear(glow) + (1.0,)
        bsdf.inputs["Emission Strength"].default_value = 1.6
    return material


def matte_material():
    return make_material("arrow_matte", 0.0, 0.75)


def metal_material(glow):
    return make_material("arrow_metal", 0.75, 0.32, glow)


os.makedirs(OUT, exist_ok=True)
for name in VARIANTS:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    obj = build(name)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    path = os.path.join(OUT, "arrow_%s.glb" % name)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                              export_vertex_color="MATERIAL")
    print("ARROW %s: граней %d, файл %d байт" % (name, len(obj.data.polygons), os.path.getsize(path)))
