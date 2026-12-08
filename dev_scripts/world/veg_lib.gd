extends RefCounted

## МЕШІ РОСЛИННОСТІ ДЛЯ MULTIMESH. З моделі набору (haven/nature, haven/forest) робить кілька рівнів
## спрощення (LOD) з легкими матеріалами й зберігає їх у res://assets/world/veg/*.res — один раз на вид.
## Шматки світу потім лише посилаються на ці меші (MultiMesh), тож сцена шматка майже не важить.
##
## Опис виду (з veg.json): model, lods[{leaf, other, end}], collide{type, ...}, shadow, scale...
## leaf — похибка спрощення (м) для листя (поверхні з альфа-відсіканням), other — для решти (стовбур, камінь).

const BakeLib = preload("res://dev_scripts/world/bake_lib.gd")
const VEG_DIR := "res://assets/world/veg/"
const MODELS := "res://assets/models/"

var bake
## id -> {"lods": [ArrayMesh...], "tris": [..], "radius": float, "height": float, "hull": PackedVector3Array}
var species := {}

func _init(bake_lib) -> void:
	bake = bake_lib
	DirAccess.make_dir_recursive_absolute(VEG_DIR)

## Листя й трава — поверхні, що їх можна спрощувати грубо (карти листя на площинах).
func is_leaf(material: Material) -> bool:
	var base := material as BaseMaterial3D
	if base == null:
		return false
	var label := String(base.resource_name)
	if base.albedo_texture != null:
		label += base.albedo_texture.resource_path
	return label.contains("Leaf") or label.contains("Leaves") or label.contains("Flower") or label.contains("Grass")

## Збирає всі рівні виду; повертає запис із species. Повторний виклик віддає готове.
func build(id: String, def: Dictionary) -> Dictionary:
	if species.has(id):
		return species[id]
	var parts := _parts(String(def.model), def)
	if parts.is_empty():
		return {}
	var look: Dictionary = BakeLib.POI_LOOK if String(def.get("look", "")) == "poi" else {}
	var entry := {"lods": [], "tris": [], "radius": 0.0, "height": 0.0, "hull": PackedVector3Array()}
	_measure(entry, parts, def)
	var cut_y: float = float(entry.get("base", 0.0)) + float(entry.height) * float(def.get("trim_top", 2.0))
	for lod_index in (def.lods as Array).size():
		var lod: Dictionary = def.lods[lod_index]
		var mesh := ArrayMesh.new()
		var tris := 0
		var level: Array = _parts(String(lod.model), def) if lod.has("model") else parts
		for part: Dictionary in level:
			var leaf := is_leaf(part.material)
			var err: float = float(lod.leaf) if leaf else float(lod.other)
			var geo: Dictionary = bake.lod_geometry(part.mesh, part.surface, err)
			var xf: Transform3D = part.xf
			if not leaf and float(def.get("trim_top", 2.0)) < 1.0:
				geo = _trimmed(geo, xf, cut_y)
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = xf * (geo.v as PackedVector3Array)
			var normals := PackedVector3Array()
			var nb := xf.basis.inverse().transposed()
			for n: Vector3 in geo.n:
				normals.append((nb * n).normalized())
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_TEX_UV] = geo.uv
			arrays[Mesh.ARRAY_INDEX] = geo.idx
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var keep: Dictionary = bake.overrides
			bake.overrides = look
			mesh.surface_set_material(mesh.get_surface_count() - 1, bake.lite_material(part.material, false))
			bake.overrides = keep
			tris += (geo.idx as PackedInt32Array).size() / 3
		var out_path := VEG_DIR + id + "_l%d.res" % lod_index
		var err_code := ResourceSaver.save(mesh, out_path)
		if err_code != OK:
			push_error("VEG: не збережено " + out_path)
		entry.lods.append(load(out_path))
		entry.tris.append(tris)
	species[id] = entry
	return entry

## Поверхні моделі: [{mesh, surface, xf, material}]. "wheat" — кущик колосків із трьох площин.
func _parts(model: String, def: Dictionary) -> Array:
	if model == "wheat":
		return [{"mesh": _wheat_mesh(), "surface": 0, "xf": Transform3D.IDENTITY, "material": _wheat_material()}]
	var path: String = MODELS + model + ("" if model.ends_with(".glb") else ".gltf")
	var scene := load(path) as PackedScene
	if scene == null:
		push_error("VEG: немає моделі " + path)
		return []
	var root := scene.instantiate() as Node3D
	var parts: Array = []
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node3D = item[0]
		var xf: Transform3D = (item[1] as Transform3D) * node.transform
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var mi := node as MeshInstance3D
			for s in mi.mesh.get_surface_count():
				var material: Material = mi.get_active_material(s)
				var base := material as BaseMaterial3D
				if def.has("retexture") and base != null and base.albedo_texture != null and base.albedo_texture.resource_path.contains("Leaves_TwistedTree"):
					base = base.duplicate() as BaseMaterial3D
					base.albedo_texture = load(String(def.retexture))
					material = base
				parts.append({"mesh": mi.mesh, "surface": s, "xf": xf, "material": material})
		for child in node.get_children():
			if child is Node3D:
				stack.append([child, xf])
	root.free()
	return parts

## Три площини колосків під 60°: нормалі вгору — світиться як земля, з обох боків однаково.
func _wheat_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var up := Vector3(0.0, 0.95, 0.0)
	for k in 3:
		var side := Basis(Vector3.UP, PI * k / 3.0) * Vector3(0.45, 0.0, 0.0)
		var base := v.size()
		v.append_array(PackedVector3Array([-side, side, side + up, -side + up]))
		for i in 4:
			n.append(Vector3.UP)
		uv.append_array(PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]))
		idx.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _wheat_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.resource_name = "wheat_Grass"
	mat.albedo_texture = load("res://assets/textures/world/wheat_card.png") as Texture2D
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat

## Геометрія без трикутників, що цілком лежать вище cut_y (верхівка стовбура всередині крони).
func _trimmed(geo: Dictionary, xf: Transform3D, cut_y: float) -> Dictionary:
	var verts: PackedVector3Array = geo.v
	var idx: PackedInt32Array = geo.idx
	var kept := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		var top := minf(minf((xf * verts[idx[t]]).y, (xf * verts[idx[t + 1]]).y), (xf * verts[idx[t + 2]]).y)
		if top <= cut_y:
			kept.append(idx[t])
			kept.append(idx[t + 1])
			kept.append(idx[t + 2])
	var result := geo.duplicate()
	result.idx = kept
	return result

## Радіус стовбура біля землі, висота й опукла оболонка (для каменів) — з повного меша.
func _measure(entry: Dictionary, parts: Array, def: Dictionary) -> void:
	var low_points: Array = []
	var bottom := INF
	var top := -INF
	var all_points := PackedVector3Array()
	for part: Dictionary in parts:
		var arrays: Array = (part.mesh as Mesh).surface_get_arrays(part.surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var leaf := is_leaf(part.material)
		for v in vertices:
			var p: Vector3 = (part.xf as Transform3D) * v
			bottom = minf(bottom, p.y) if not leaf else bottom
			top = maxf(top, p.y)
			if not leaf:
				low_points.append(p)
				all_points.append(p)
	if low_points.is_empty():
		return
	var base_y: float = bottom
	var sum := Vector2.ZERO
	var n := 0
	for p: Vector3 in low_points:
		if p.y < base_y + 0.5:
			sum += Vector2(p.x, p.z)
			n += 1
	var axis := sum / maxf(n, 1)
	var radius := 0.0
	for p: Vector3 in low_points:
		if p.y < base_y + 0.5:
			radius = maxf(radius, axis.distance_to(Vector2(p.x, p.z)))
	entry.radius = radius
	entry.height = top - base_y
	entry.base = base_y
	if String(def.get("collide", {}).get("type", "")) == "hull":
		var part: Dictionary = parts[0]
		var hull_shape: ConvexPolygonShape3D = (part.mesh as Mesh).create_convex_shape(true, false)
		entry.hull = (part.xf as Transform3D) * hull_shape.points
