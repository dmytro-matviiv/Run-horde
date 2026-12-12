"""Портрети жителів: blender -b --factory-startup --python npc_portraits_render.py -- <export> <out> [id,id]

export — пози, які пише npc_builder.gd (--export): <id>.json із вершинами й атласом.
"""
import bpy
import json
import math
import os
import sys
import mathutils
from bpy_extras.object_utils import world_to_camera_view

args = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = args[0], args[1]
ONLY = args[2].split(",") if len(args) > 2 else []
FULL = len(args) > 3 and args[3] == "full"  # перевірка: фігура цілком
os.makedirs(OUT, exist_ok=True)


def look_at(obj, target):
    obj.rotation_euler = (target - obj.location).to_track_quat("-Z", "Y").to_euler()


def render(name):
    data = json.load(open(os.path.join(SRC, name + ".json"), encoding="utf-8"))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    # Godot (y вгору, +z уперед) -> Blender (z вгору, -y уперед).
    verts = [(x, -z, y) for x, y, z in data["v"]]
    normals = [(x, -z, y) for x, y, z in data["n"]]
    idx = data["i"]
    faces = [(idx[t], idx[t + 2], idx[t + 1]) for t in range(0, len(idx), 3)]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    uv = mesh.uv_layers.new(name="UV")
    for loop in mesh.loops:
        u, v = data["uv"][loop.vertex_index]
        uv.data[loop.index].uv = (u, 1.0 - v)
    for poly in mesh.polygons:
        poly.use_smooth = True
    try:
        mesh.normals_split_custom_set_from_vertices(normals)
    except Exception as e:
        print("normals", e)
    mat = bpy.data.materials.new("npc")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(data["atlas"])
    mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.7
    bsdf.inputs["Specular IOR Level"].default_value = 0.25
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)

    # Рамка кадру: очі — трохи вище середини; капелюх, роги чи вінок мають влізти.
    head = data["head"]  # кістка Head (основа голови)
    hx, hz, hy = head[0], head[1], head[2]
    eye = head[1] + 0.085
    top = eye + 0.15
    for x, y, z in data["v"]:
        # Алебарда стоїть збоку — у кадр не тягнемо.
        if abs(x - hx) < 0.19 and abs(z - hy) < 0.3 and y > top:
            top = y
    crown = min(top, eye + 0.4)  # найвища точка голови з убором — для рамки медальйона
    top = min(top + 0.025, eye + 0.33)
    bottom = eye - 0.235 - max(top - eye - 0.2, 0.0) * 0.35
    height = top - bottom
    centre = mathutils.Vector((hx, -(hy + 0.04), (top + bottom) * 0.5))

    if FULL:
        high = max(y for x, y, z in data["v"]) + 0.05
        centre = mathutils.Vector((0.0, 0.0, high * 0.5))
        height = high * 1.04
    cam_data = bpy.data.cameras.new("c")
    cam_data.lens = 110
    cam_data.sensor_width = 36
    cam = bpy.data.objects.new("c", cam_data)
    scene.collection.objects.link(cam)
    distance = height * cam_data.lens / cam_data.sensor_width
    angle = math.radians(28 if FULL else 17)
    cam.location = centre + mathutils.Vector((math.sin(angle) * distance, -math.cos(angle) * distance, distance * 0.05))
    look_at(cam, centre)
    scene.camera = cam

    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.55, 0.45, 0.6, 1)
    bg.inputs[1].default_value = 0.55
    for loc, energy, color, size in [((-1.1, -1.4, 0.7), 26, (1.0, 0.93, 0.84), 0.9), ((1.5, -0.9, 0.1), 9, (0.8, 0.86, 1.0), 1.2),
                                     ((0.9, 1.0, 0.6), 30, (1.0, 0.85, 0.6), 0.5), ((-1.0, 0.9, 0.2), 12, (0.75, 0.7, 1.0), 0.5)]:
        light = bpy.data.lights.new("l", "AREA")
        light.energy = energy
        light.color = color
        light.size = size
        lo = bpy.data.objects.new("l", light)
        if FULL:
            light.energy = energy * 5.0
            light.size = size * 2.0
        lo.location = centre + mathutils.Vector(loc) * (2.4 if FULL else 1.0)
        look_at(lo, centre)
        scene.collection.objects.link(lo)

    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True
    scene.render.film_transparent = True
    scene.render.resolution_x = 512
    scene.render.resolution_y = 512
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.filepath = os.path.join(OUT, name + ".png")
    bpy.context.view_layer.update()

    # Де на картинці очі, скільки точок у метрі й де маківка — щоб у всіх
    # медальйонах обличчя були одного розміру й на одній висоті.
    def pixel(point):
        co = world_to_camera_view(scene, cam, point)
        return (co.x * 512.0, (1.0 - co.y) * 512.0)

    at_eye = mathutils.Vector((hx, -(hy + 0.07), eye))
    ex, ey = pixel(at_eye)
    ppm = (ey - pixel(at_eye + mathutils.Vector((0.0, 0.0, 0.1)))[1]) / 0.1
    cx = pixel(mathutils.Vector((hx, -(hy + 0.04), eye)))[0]
    meta = {"eye_x": ex, "eye_y": ey, "ppm": ppm, "centre_x": cx,
            "top_y": pixel(mathutils.Vector((hx, -(hy + 0.04), crown)))[1]}
    json.dump(meta, open(os.path.join(OUT, name + ".meta.json"), "w"))
    bpy.ops.render.render(write_still=True)
    print("portrait", name)


for f in sorted(os.listdir(SRC)):
    if f.endswith(".json") and (not ONLY or f[:-5] in ONLY):
        render(f[:-5])
