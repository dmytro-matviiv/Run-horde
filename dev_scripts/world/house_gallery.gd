extends Node

## Галерея будинків для перегляду: збирає зразки HouseKit2 на рівній ділянці нижнього міста,
## зливає як у грі (BakeLib) і пише JSON для blender_view.py.
## Запуск (у test_env): godot_test.sh res://dev_scripts/world/house_gallery.tscn -- вихід.json [набір]

const BakeLib = preload("res://dev_scripts/world/bake_lib.gd")
const Kit = preload("res://dev_scripts/world/house_kit2.gd")
const Pal = preload("res://dev_scripts/world/house_palette.gd")
const Samples = preload("res://dev_scripts/world/house_samples.gd")

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var out := a[0]
	var set_name := a[1] if a.size() > 1 else "basic"
	var items: Array = Samples.sets(set_name)
	var bake := BakeLib.new()
	bake.fade_near = false
	var origin := Vector3(-256, 0, -256)
	var cell := Vector2i(0, 0)
	var cols := 4
	var spacing := Vector2(16.0, 15.0)
	for n in items.size():
		var item: Dictionary = items[n]
		var node: Node3D = Kit.build(item.spec)
		var col := n % cols
		var row := n / cols
		node.position = Vector3(-24.0 + col * spacing.x, 1.4, 88.0 + row * spacing.y)
		node.rotation_degrees.y = float(item.get("yaw", 0.0))
		bake.overrides = Pal.overrides(item.get("pal", {}))
		bake.add_node(node, cell, origin, 0.1, false)
		node.free()
	var mesh := bake.build_mesh_for(cell)
	var buckets := {}
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var mat := mesh.surface_get_material(s) as BaseMaterial3D
		var tex := ""
		if mat != null and mat.albedo_texture != null:
			tex = ProjectSettings.globalize_path(mat.albedo_texture.resource_path)
		var color := mat.albedo_color if mat != null else Color(0.6, 0.6, 0.6)
		var clip := mat != null and mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		var entry := {"v": [], "f": [], "col": [color.r, color.g, color.b], "uv": [], "tex": tex, "clip": clip}
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var uvs = arrays[Mesh.ARRAY_TEX_UV]
		for vi in verts.size():
			var p := verts[vi] + origin
			entry.v.append(p.x)
			entry.v.append(p.y)
			entry.v.append(p.z)
			var uv: Vector2 = uvs[vi] if uvs != null and uvs.size() > vi else Vector2.ZERO
			entry.uv.append(uv.x)
			entry.uv.append(uv.y)
		for i in idx:
			entry.f.append(i)
		if tex == "":
			entry.erase("uv")
			entry.erase("tex")
			entry.erase("clip")
		buckets[s] = entry
	var list: Array = buckets.values()
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(list))
	f.close()
	print("GALLERY: будинків %d, матеріалів %d, трикутників %d (було %d) -> %s" % [items.size(), list.size(), bake.totals.tris, bake.totals.source_tris, out])
	get_tree().quit(0)
