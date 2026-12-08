# Blender: кімнатка з підлогою й стінами «було» (ліворуч) і «стало» (праворуч), камера як у данжі.
# blender -b --factory-startup -P tiles_render.py -- <tiles.json> <out.png>
import bpy, json, math, sys
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index("--") + 1:]
src, out, side_arg = args[:3]
flat = "flat" in args   # лише фонове світло, як у данжі на низькій якості
data = json.load(open(src))
bpy.ops.wm.read_factory_settings(use_empty=True)

def lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

mats = {}
def material(rgb):
    key = tuple(round(v, 3) for v in rgb)
    if key not in mats:
        m = bpy.data.materials.new("c%d" % len(mats))
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*[lin(v) for v in key], 1.0)
        b.inputs["Roughness"].default_value = 1.0
        b.inputs["Specular IOR Level"].default_value = 0.0
        mats[key] = m
    return mats[key]

def mesh(name, rows):
    verts, faces, face_mat = [], [], []
    for r in rows:
        base = len(verts)
        for k in range(3):
            x, y, z = r[k * 3:k * 3 + 3]
            verts.append((x, -z, y))           # Godot -> Blender
        faces.append((base, base + 2, base + 1))  # у Godot лице за годинниковою
        face_mat.append(r[9:12])
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    used = []
    for i, rgb in enumerate(face_mat):
        m = material(rgb)
        if m not in used:
            used.append(m)
            me.materials.append(m)
        me.polygons[i].material_index = used.index(m)
    me.update()
    return me

def place(me, gx, gy, gz, turn):
    o = bpy.data.objects.new("o", me)
    bpy.context.collection.objects.link(o)
    o.matrix_world = Matrix.Translation((gx, -gz, gy)) @ Matrix.Rotation(turn, 4, "Z")

for side, shift in ((side_arg, 0.0),):
    floor = mesh("floor_" + side, data["floor_" + side])
    wall = mesh("wall_" + side, data["wall_" + side])
    for i in range(-1, 2):
        for j in range(-1, 2):
            place(floor, shift + i * 2.0, 0.0, j * 2.0, 0.0)
        place(wall, shift + i * 2.0, 1.0, -3.0, 0.0)          # північна стіна
        place(wall, shift - 3.0, 1.0, i * 2.0, math.pi / 2)    # західна
        place(wall, shift + 3.0, 1.0, i * 2.0, -math.pi / 2)   # східна

cam = bpy.data.cameras.new("c")
cam.angle = math.radians(44)
co = bpy.data.objects.new("c", cam)
bpy.context.collection.objects.link(co)
pitch = math.radians(54)
dist = 15.0
centre = Vector((0.0, 0.0, 0.5))
co.location = centre + Vector((0.0, -dist * math.cos(pitch), dist * math.sin(pitch)))
co.rotation_euler = (math.radians(90) - pitch, 0.0, 0.0)
scene = bpy.context.scene
scene.camera = co
sun = bpy.data.lights.new("s", "SUN")
sun.energy = 0.0 if flat else 2.2
so = bpy.data.objects.new("s", sun)
so.rotation_euler = (math.radians(40), math.radians(-30), 0.0)
bpy.context.collection.objects.link(so)
world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs[0].default_value = (0.35, 0.37, 0.45, 1.0)
bg.inputs[1].default_value = 2.2 if flat else 0.8
if flat:
    scene.render.film_transparent = False
scene.render.engine = "BLENDER_EEVEE"
scene.view_settings.view_transform = "Standard"
scene.render.resolution_x = 800
scene.render.resolution_y = 760
scene.render.filepath = out
bpy.ops.render.render(write_still=True)
