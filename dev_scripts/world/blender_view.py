# -*- coding: utf-8 -*-
"""Перегляд землі світу в Blender (ті самі висоти, карта ґрунту й текстури, що в грі).
  blender -b --factory-startup -P blender_view.py -- <тека world_gen> <тека текстур> <вихід.png>
        x0,z0,x1,z1  cam=x,y,z  look=x,y,z  [fov=45] [res=1000x620] [obj=файл.json]
Координати Godot: x — схід, y — вгору, z — південь. У Blender: (x, -z, y).
obj=... — JSON зі списком мешів (необов'язково): [{"v":[...], "f":[...], "col":[r,g,b]}]."""
import json, math, os, sys
import bpy
import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:]
SRC, TEX, OUT = argv[:3]
box = [int(v) for v in argv[3].split(",")]
opts = dict(a.split("=", 1) for a in argv[4:] if "=" in a)
cam = [float(v) for v in opts.get("cam", "0,40,150").split(",")]
look = [float(v) for v in opts.get("look", "0,0,70").split(",")]
fov = float(opts.get("fov", "45"))
res = [int(v) for v in opts.get("res", "1000x620").split("x")]
STEP = int(opts.get("step", "1"))

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene

H = np.fromfile(os.path.join(SRC, "height.f32"), dtype=np.float32).reshape(513, 513)
x0, z0, x1, z1 = box
xs = np.arange(x0, x1 + 1, STEP)
zs = np.arange(z0, z1 + 1, STEP)
nx, nz = len(xs), len(zs)
gx, gz = np.meshgrid(xs, zs)
gh = H[gz + 256, gx + 256].astype(np.float64)
# траншея під сходами (як town_phase.lower_at): вигляд землі нижче рампи, щаблі лежать зверху
_wj = os.path.join(SRC, "world.json")
if os.path.exists(_wj) and opts.get("lower", "1") == "1":
    def _ss(a, b, x):
        t = np.clip((x - a) / (b - a), 0.0, 1.0)
        return t * t * (3.0 - 2.0 * t)
    drop = np.zeros_like(gh)
    for st in json.load(open(_wj, encoding="utf-8"))["stairs"]:
        ax, az = st["a"]; bx, bz = st["b"]; w = st["w"]
        ln = math.hypot(bx - ax, bz - az); ux, uz = (bx - ax) / ln, (bz - az) / ln
        t = ((gx - ax) * ux + (gz - az) * uz) / ln
        lat = np.abs((gx - ax) * (-uz) + (gz - az) * ux)
        mask = 1.0 - _ss(w * 0.5 - 0.2, w * 0.5 + 0.7, lat)
        taper = _ss(0.0, 0.12, t) * (1.0 - _ss(0.88, 1.0, t))
        d = np.where((t >= -0.001) & (t <= 1.001), mask * taper * 0.3, 0.0)
        drop = np.maximum(drop, d)
    gh = gh - drop
verts = np.stack([gx.ravel(), -gz.ravel(), gh.ravel()], 1)
faces = []
for j in range(nz - 1):
    for i in range(nx - 1):
        a = j * nx + i
        b = a + 1
        c = a + nx
        d = c + 1
        # як у грі: трикутники (a, b, c) і (b, d, c); у Blender z->-y, тож обхід інший
        faces.append((a, c, b))
        faces.append((b, c, d))
me = bpy.data.meshes.new("terrain")
me.from_pydata(verts.tolist(), [], faces)
me.update()
for p in me.polygons:
    p.use_smooth = True

# колір вершин (tint): 0.5 = без змін
tint_img = bpy.data.images.load(os.path.join(SRC, "tint.png"))
tw, th = tint_img.size
tp = np.array(tint_img.pixels[:], dtype=np.float32).reshape(th, tw, 4)
tp = tp[::-1]    # Blender читає знизу вгору
tx = np.clip(gx.ravel() + 256, 0, tw - 1)
tz = np.clip(gz.ravel() + 256, 0, th - 1)
vc = tp[tz, tx]
attr = me.color_attributes.new(name="tint", type="FLOAT_COLOR", domain="POINT")
attr.data.foreach_set("color", vc.ravel().astype(np.float32))

ob = bpy.data.objects.new("terrain", me)
sc.collection.objects.link(ob)

# ---------- матеріал: те саме, що world_terrain.gdshader
mat = bpy.data.materials.new("ground")
mat.use_nodes = True
nt = mat.node_tree
nodes, links = nt.nodes, nt.links
for n in list(nodes):
    nodes.remove(n)


def node(kind, x=0, y=0, **kw):
    n = nodes.new(kind)
    n.location = (x * 200, y * 200)
    for k, v in kw.items():
        setattr(n, k, v)
    return n


def img(name, color=True):
    im = bpy.data.images.load(os.path.join(TEX, name), check_existing=True)
    im.colorspace_settings.name = "sRGB" if color else "Non-Color"
    return im


geo = node("ShaderNodeNewGeometry", -6, 0)
sep = node("ShaderNodeSeparateXYZ", -5, 0)
links.new(geo.outputs["Position"], sep.inputs["Vector"])


def uv_scaled(scale, rot=False, off=(0.0, 0.0), x=-4, y=0):
    """(x, -y) світу * scale — у Godot це p.xz * scale."""
    mulx = node("ShaderNodeMath", x, y, operation="MULTIPLY")
    muly = node("ShaderNodeMath", x, y - 1, operation="MULTIPLY")
    comb = node("ShaderNodeCombineXYZ", x + 1, y)
    if not rot:
        links.new(sep.outputs["X"], mulx.inputs[0]); mulx.inputs[1].default_value = scale
        links.new(sep.outputs["Y"], muly.inputs[0]); muly.inputs[1].default_value = -scale
    else:
        # (p.y, -p.x) * scale = (-by, -bx) * scale
        links.new(sep.outputs["Y"], mulx.inputs[0]); mulx.inputs[1].default_value = -scale
        links.new(sep.outputs["X"], muly.inputs[0]); muly.inputs[1].default_value = -scale
    addx = node("ShaderNodeMath", x + 1, y - 1, operation="ADD")
    addy = node("ShaderNodeMath", x + 1, y - 2, operation="ADD")
    links.new(mulx.outputs[0], addx.inputs[0]); addx.inputs[1].default_value = off[0]
    links.new(muly.outputs[0], addy.inputs[0]); addy.inputs[1].default_value = off[1]
    links.new(addx.outputs[0], comb.inputs["X"])
    links.new(addy.outputs[0], comb.inputs["Y"])
    return comb.outputs["Vector"]


def tex(name, vec, color=True, x=-2, y=0, ext="REPEAT"):
    t = node("ShaderNodeTexImage", x, y)
    t.image = img(name, color)
    t.interpolation = "Linear"
    t.extension = ext
    links.new(vec, t.inputs["Vector"])
    return t


def smooth(val, a, b, x=0, y=0):
    m = node("ShaderNodeMapRange", x, y)
    m.interpolation_type = "SMOOTHSTEP"
    m.clamp = True
    links.new(val, m.inputs["Value"])
    m.inputs["From Min"].default_value = a
    m.inputs["From Max"].default_value = b
    return m.outputs["Result"]


def madd(a, b_const=None, b=None, x=0, y=0, op="ADD"):
    m = node("ShaderNodeMath", x, y, operation=op)
    links.new(a, m.inputs[0])
    if b is not None:
        links.new(b, m.inputs[1])
    else:
        m.inputs[1].default_value = b_const
    return m.outputs[0]


def mix(a, b, f, x=0, y=0):
    m = node("ShaderNodeMix", x, y, data_type="RGBA")
    links.new(f, m.inputs[0])
    links.new(a, m.inputs[6])
    links.new(b, m.inputs[7])
    return m.outputs[2]


# карта ґрунту: Godot cuv = (p + 256)/512, а v у Blender знизу вгору
cx = node("ShaderNodeMath", -4, 6, operation="MULTIPLY_ADD")
links.new(sep.outputs["X"], cx.inputs[0]); cx.inputs[1].default_value = 1.0 / 512.0; cx.inputs[2].default_value = 0.5
cy = node("ShaderNodeMath", -4, 7, operation="MULTIPLY_ADD")
links.new(sep.outputs["Y"], cy.inputs[0]); cy.inputs[1].default_value = 1.0 / 512.0; cy.inputs[2].default_value = 0.5
ccomb = node("ShaderNodeCombineXYZ", -3, 6)
links.new(cx.outputs[0], ccomb.inputs["X"])
links.new(cy.outputs[0], ccomb.inputs["Y"])
ctl = tex("control.png", ccomb.outputs["Vector"], color=False, x=-2, y=6, ext="EXTEND")
csep = node("ShaderNodeSeparateColor", -1, 6)
links.new(ctl.outputs["Color"], csep.inputs["Color"])
c_r, c_g, c_b = csep.outputs["Red"], csep.outputs["Green"], csep.outputs["Blue"]
c_a = ctl.outputs["Alpha"]

det1 = tex("detail.png", uv_scaled(0.019, x=-4, y=-8), color=False, x=-2, y=-8)
det2 = tex("detail.png", uv_scaled(0.083, off=(0.37, 0.71), x=-4, y=-12), color=False, x=-2, y=-12)
n1 = det1.outputs["Color"]
n2 = det2.outputs["Color"]
sepn1 = node("ShaderNodeSeparateColor", -1, -8)
links.new(n1, sepn1.inputs["Color"])
sepn2 = node("ShaderNodeSeparateColor", -1, -12)
links.new(n2, sepn2.inputs["Color"])
n1 = sepn1.outputs["Red"]
n2 = sepn2.outputs["Red"]

# трава
g1 = tex("grass.png", uv_scaled(0.16, x=-4, y=-16), x=-2, y=-16)
g2 = tex("grass.png", uv_scaled(0.16 * 0.37, rot=True, off=(0.31, 0.17), x=-4, y=-20), x=-2, y=-20)
gmix = madd(madd(n1, 0.35, op="MULTIPLY"), 0.3)
grass = mix(g1.outputs["Color"], g2.outputs["Color"], gmix, x=0, y=-16)
gs = node("ShaderNodeHueSaturation", 1, -16)
gs.inputs["Saturation"].default_value = 0.8
links.new(grass, gs.inputs["Color"])
grass = gs.outputs["Color"]

dirt = tex("dirt.png", uv_scaled(0.2, x=-4, y=-24), x=-2, y=-24).outputs["Color"]
rock = tex("rock.png", uv_scaled(0.11, x=-4, y=-28), x=-2, y=-28).outputs["Color"]
cobble = tex("cobble.png", uv_scaled(0.3, x=-4, y=-32), x=-2, y=-32).outputs["Color"]

# ваги шарів
dw = smooth(madd(c_r, None, madd(n2, -0.5, op="ADD"), op="ADD"), 0.4, 0.6, x=2, y=4)
nrm = node("ShaderNodeNewGeometry", 0, 12)
nsep = node("ShaderNodeSeparateXYZ", 1, 12)
links.new(nrm.outputs["Normal"], nsep.inputs["Vector"])
slope = madd(nsep.outputs["Z"], 1.0, op="SUBTRACT")   # z - 1  (від'ємне)
slope = madd(slope, -1.0, op="MULTIPLY")              # 1 - z
rw0 = smooth(slope, 0.16, 0.34, x=2, y=8)
rwm = madd(c_g, None, rw0, op="MAXIMUM")
rw = smooth(madd(rwm, None, madd(n2, -0.5, op="ADD"), op="ADD"), 0.35, 0.65, x=3, y=8)
kw = smooth(madd(c_b, None, madd(n1, -0.5, op="ADD"), op="ADD"), 0.4, 0.6, x=3, y=10)
sw = smooth(madd(c_a, None, madd(n1, -0.5, op="ADD"), op="ADD"), 0.3, 0.7, x=3, y=12)

col = mix(grass, dirt, dw, x=4, y=0)
col = mix(col, rock, rw, x=5, y=0)
col = mix(col, cobble, kw, x=6, y=0)
snow = node("ShaderNodeRGB", 6, 2)
snow.outputs[0].default_value = (0.78, 0.86, 0.94, 1)
col = mix(col, snow.outputs[0], sw, x=7, y=0)

vcn = node("ShaderNodeVertexColor", 7, -4)
vcn.layer_name = "tint"
tmul = node("ShaderNodeVectorMath", 8, 0, operation="MULTIPLY")
links.new(col, tmul.inputs[0])
links.new(vcn.outputs["Color"], tmul.inputs[1])
tmul2 = node("ShaderNodeVectorMath", 9, 0, operation="SCALE")
links.new(tmul.outputs[0], tmul2.inputs[0])
tmul2.inputs["Scale"].default_value = 2.0

bsdf = node("ShaderNodeBsdfPrincipled", 10, 0)
links.new(tmul2.outputs[0], bsdf.inputs["Base Color"])
bsdf.inputs["Roughness"].default_value = 0.95
out = node("ShaderNodeOutputMaterial", 11, 0)
links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
me.materials.append(mat)

# ---------- додаткові меші (будинки тощо)
if "obj" in opts and os.path.exists(opts["obj"]):
    for k, o in enumerate(json.load(open(opts["obj"], encoding="utf-8"))):
        v = np.array(o["v"], dtype=np.float32).reshape(-1, 3)
        co = np.stack([v[:, 0], -v[:, 2], v[:, 1]], 1)
        f = np.array(o["f"], dtype=np.int32).reshape(-1, 3)
        m2 = bpy.data.meshes.new("o%d" % k)
        m2.from_pydata(co.tolist(), [], [(int(a), int(c), int(b)) for a, b, c in f])
        m2.update()
        ob2 = bpy.data.objects.new("o%d" % k, m2)
        sc.collection.objects.link(ob2)
        mm = bpy.data.materials.new("m%d" % k)
        mm.use_nodes = True
        bsdf = mm.node_tree.nodes["Principled BSDF"]
        # колір матеріалу в Godot — sRGB; у Blender потрібен лінійний
        linear = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in o.get("col", [0.6, 0.6, 0.6])]
        bsdf.inputs["Base Color"].default_value = (*linear, 1)
        if o.get("tex") and os.path.exists(o["tex"]) and "uv" in o:
            uv = np.array(o["uv"], dtype=np.float32).reshape(-1, 2)
            layer = m2.uv_layers.new(name="uv")
            vi = np.zeros(len(m2.loops), dtype=np.int32)
            m2.loops.foreach_get("vertex_index", vi)
            full = np.stack([uv[vi, 0], 1.0 - uv[vi, 1]], 1).astype(np.float32)
            layer.data.foreach_set("uv", full.ravel())
            timg = bpy.data.images.load(o["tex"])
            tn = mm.node_tree.nodes.new("ShaderNodeTexImage")
            tn.image = timg
            # як у грі: текстура помножена на колір матеріалу
            mul = mm.node_tree.nodes.new("ShaderNodeVectorMath")
            mul.operation = "MULTIPLY"
            mul.inputs[1].default_value = linear
            mm.node_tree.links.new(tn.outputs["Color"], mul.inputs[0])
            mm.node_tree.links.new(mul.outputs["Vector"], bsdf.inputs["Base Color"])
            if o.get("clip"):
                gt = mm.node_tree.nodes.new("ShaderNodeMath")
                gt.operation = "GREATER_THAN"
                gt.inputs[1].default_value = 0.5
                mm.node_tree.links.new(tn.outputs["Alpha"], gt.inputs[0])
                mm.node_tree.links.new(gt.outputs["Value"], bsdf.inputs["Alpha"])
                mm.use_backface_culling = False
        bsdf.inputs["Roughness"].default_value = 0.9
        m2.materials.append(mm)

# ---------- світло, небо, камера
sun = bpy.data.lights.new("sun", "SUN")
sun.energy = 3.2
sun.color = (1.0, 0.9, 0.76)
sun.angle = math.radians(2.0)
so = bpy.data.objects.new("sun", sun)
# Godot: обертання (-52, -32, 0); світло йде вперед по -Z вузла
so.rotation_euler = (math.radians(38), 0.0, math.radians(-32))
sc.collection.objects.link(so)
world = bpy.data.worlds.new("w")
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.62, 0.74, 0.90, 1)
bg.inputs["Strength"].default_value = 1.1
sc.world = world

cd = bpy.data.cameras.new("cam")
cd.angle = math.radians(fov)
cd.clip_end = 2000
co = bpy.data.objects.new("cam", cd)
sc.collection.objects.link(co)
co.location = (cam[0], -cam[2], cam[1])
d = np.array([look[0] - cam[0], -(look[2] - cam[2]), look[1] - cam[1]])
yaw = math.atan2(d[0], d[1])
pitch = math.atan2(d[2], math.hypot(d[0], d[1]))
from mathutils import Euler
co.rotation_euler = Euler((math.radians(90) + pitch, 0, -yaw), "XYZ")
sc.camera = co

sc.render.resolution_x, sc.render.resolution_y = res
sc.render.filepath = OUT
sc.render.image_settings.file_format = "PNG"
for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT", "CYCLES"):
    try:
        sc.render.engine = eng
        break
    except TypeError:
        continue
if sc.render.engine == "CYCLES":
    sc.cycles.samples = 24
    sc.cycles.use_denoising = False
try:
    sc.view_settings.view_transform = "Filmic"
except Exception:
    try:
        sc.view_settings.view_transform = "AgX"
    except Exception:
        pass
print("ENGINE", sc.render.engine)
bpy.ops.render.render(write_still=True)
print("DONE", OUT)
