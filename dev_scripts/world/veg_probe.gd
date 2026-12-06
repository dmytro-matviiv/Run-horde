extends Node

## Рівні спрощення видів рослин у ряд для Blender: godot_real.sh res://dev_scripts/world/veg_probe.tscn -- вихід.json крок модель@листя,інше[@листя,інше...] ...
## Приклад: haven/nature/CommonTree_3@0.35,0.9@3.5,3.5
## Показує трикутники кожного рівня, радіус стовбура й висоту; JSON — для blender_view.py (obj=..., з текстурами).

const BakeLib = preload("res://dev_scripts/world/bake_lib.gd")
const VegLib = preload("res://dev_scripts/world/veg_lib.gd")

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var out := a[0]
	var step := float(a[1])
	var bake := BakeLib.new()
	var lib := VegLib.new(bake)
	var buckets := {}
	var x := 0.0
	for k in range(2, a.size()):
		var parts := String(a[k]).split("@")
		var def := {"model": parts[0], "lods": [], "collide": {"type": "hull"}}
		for i in range(1, parts.size()):
			var e := parts[i].split(",")
			def.lods.append({"leaf": float(e[0]), "other": float(e[1])})
		var id := String(parts[0]).get_file()
		var entry := lib.build("probe_" + id, def)
		print("VEG %s: рівні %s, радіус %.2f, висота %.2f, низ %.2f, оболонка %d точок" % [id, entry.tris, entry.radius, entry.height, entry.get("base", 0.0), (entry.hull as PackedVector3Array).size()])
		for mesh: ArrayMesh in entry.lods:
			_add_mesh(buckets, mesh, Vector3(x, 0, 0))
			x += step
	var list: Array = []
	for key in buckets:
		var b: Dictionary = buckets[key]
		list.append({"v": Array(b.v), "f": Array(b.f), "uv": Array(b.uv), "col": b.col, "tex": b.tex, "clip": b.clip})
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(list))
	f.close()
	get_tree().quit(0)

func _add_mesh(buckets: Dictionary, mesh: ArrayMesh, at: Vector3) -> void:
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var mat := mesh.surface_get_material(s) as BaseMaterial3D
		var tex := ProjectSettings.globalize_path(mat.albedo_texture.resource_path) if mat != null and mat.albedo_texture != null else ""
		var clip := mat != null and mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		var color := mat.albedo_color if mat != null else Color(0.6, 0.6, 0.6)
		var key := tex + "|" + color.to_html() + "|" + str(clip)
		if not buckets.has(key):
			buckets[key] = {"v": PackedFloat32Array(), "f": PackedInt32Array(), "uv": PackedFloat32Array(), "col": [color.r, color.g, color.b], "n": 0, "tex": tex, "clip": clip}
		var b: Dictionary = buckets[key]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs = arrays[Mesh.ARRAY_TEX_UV]
		var base: int = b.n
		for vi in verts.size():
			var p := verts[vi] + at
			b.v.append(p.x)
			b.v.append(p.y)
			b.v.append(p.z)
			var uv: Vector2 = uvs[vi] if uvs != null and uvs.size() > vi else Vector2.ZERO
			b.uv.append(uv.x)
			b.uv.append(uv.y)
		for i in arrays[Mesh.ARRAY_INDEX]:
			b.f.append(base + i)
		b.n = base + verts.size()
