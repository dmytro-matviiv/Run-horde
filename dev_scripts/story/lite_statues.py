"""Спрощує запечені пози статуй і кладе в assets/models/story/statues/.
blender -b --factory-startup -P dev_scripts/story/lite_statues.py -- <тека raw>
"""
import os
import sys

import bpy

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "models", "story", "statues")
RAW = sys.argv[sys.argv.index("--") + 1]
# Велетні видно зблизька — їм більше граней.
TARGET = {"warden": 8000, "sage": 7000, "champion": 8000, "huntress": 7000}

os.makedirs(OUT, exist_ok=True)
for name in sorted(os.listdir(RAW)):
    if not name.endswith(".glb"):
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(RAW, name))
    obj = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.002)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.data.calc_loop_triangles()
    have = len(obj.data.loop_triangles)
    want = TARGET.get(name[:-4], 5000)
    if have > want:
        mod = obj.modifiers.new("lite", "DECIMATE")
        mod.ratio = want / have
        bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.data.calc_loop_triangles()
    print("LITE", name, have, "->", len(obj.data.loop_triangles))
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name), export_format="GLB", export_materials="NONE",
                              export_texcoords=False, export_yup=True, use_selection=False)
