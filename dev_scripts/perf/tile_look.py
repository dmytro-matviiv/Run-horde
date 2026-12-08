# Blender: що всередині плитки/стіни і як вона виглядає з камери гри.
# blender -b --factory-startup -P tile_look.py -- <out.png> <fbx> [<fbx> ...]
import bpy, math, sys
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
out, files = args[0], args[1:]

bpy.ops.wm.read_factory_settings(use_empty=True)
x_offset = 0.0
for path in files:
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    bpy.context.view_layer.update()
    for o in meshes:
        me = o.data
        o.data.calc_loop_triangles()
        mw = o.matrix_world
        pts = [mw @ v.co for v in me.vertices]
        lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
        hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
        buckets = {"верх": 0, "скіс": 0, "бік": 0, "низ": 0}
        nm = mw.to_3x3()
        for t in me.loop_triangles:
            n = (nm @ t.normal).normalized()
            key = "верх" if n.z > 0.96 else "скіс" if n.z > 0.25 else "бік" if n.z > -0.25 else "низ"
            buckets[key] += 1
        print("TILE", path.split("/")[-1], "тр.", len(me.loop_triangles), "матеріали", [m.name if m else "-" for m in me.materials],
              "межі", [round(v, 2) for v in lo], [round(v, 2) for v in hi], buckets)
    # ряд 3×3 (стіни — три поряд) для вигляду, у світових координатах
    bpy.context.view_layer.update()
    for dx in range(-1, 2):
        for dy in range(-1, 2):
            if "Wall" in path and dy != 0:
                continue
            for o in meshes:
                c = o.copy()
                c.parent = None
                bpy.context.collection.objects.link(c)
                m = o.matrix_world.copy()
                m.translation = m.translation + Vector((x_offset + dx * 2.0, dy * 2.0, 0.0))
                c.matrix_world = m
    for o in new:
        o.hide_render = True
    x_offset += 7.0

# Матеріали FBX Blender імпортує повністю прозорими — лишаємо тільки колір.
for mat in bpy.data.materials:
    colour = list(mat.diffuse_color[:3])
    if mat.use_nodes:
        for node in mat.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED":
                colour = list(node.inputs["Base Color"].default_value[:3])
    mat.use_nodes = True
    mat.node_tree.nodes.clear()
    bsdf = mat.node_tree.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (*colour, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.9
    outp = mat.node_tree.nodes.new("ShaderNodeOutputMaterial")
    mat.node_tree.links.new(bsdf.outputs[0], outp.inputs[0])

cam = bpy.data.cameras.new("c")
cam.angle = math.radians(44)
co = bpy.data.objects.new("c", cam)
bpy.context.collection.objects.link(co)
centre = Vector(((x_offset - 7.0) / 2.0, 0.0, 0.0))
dist = 11.5 + 5.0 * (len(files) - 1)
pitch = math.radians(54)
co.location = centre + Vector((0.0, -dist * math.cos(pitch), dist * math.sin(pitch)))
co.rotation_euler = (math.radians(90) - pitch, 0.0, 0.0)
bpy.context.scene.camera = co
sun = bpy.data.lights.new("s", "SUN")
sun.energy = 2.5
so = bpy.data.objects.new("s", sun)
so.rotation_euler = (math.radians(35), math.radians(25), 0.0)
bpy.context.collection.objects.link(so)
world = bpy.data.worlds.new("w")
bpy.context.scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.25, 0.25, 0.3, 1.0)
scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x = 1400
scene.render.resolution_y = 700
scene.render.filepath = out
bpy.ops.render.render(write_still=True)

