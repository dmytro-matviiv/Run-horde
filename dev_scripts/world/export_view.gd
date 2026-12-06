extends Node

## Збирає меші «Town» з готових шматків у JSON для blender_view.py (obj=...).
## Запуск: godot_real.sh res://dev_scripts/world/export_view.tscn -- cx0 cz0 cx1 cz1 вихід.json
## Кожен матеріал — окремий меш із середнім кольором (альбедо × середній колір текстури).

var _avg := {}

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var x0 := int(a[0])
	var z0 := int(a[1])
	var x1 := int(a[2])
	var z1 := int(a[3])
	var out := a[4]
	var buckets := {}
	for cz in range(z0, z1 + 1):
		for cx in range(x0, x1 + 1):
			var path := "res://assets/world/chunks/c_%02d_%02d.scn" % [cx, cz]
			if not ResourceLoader.exists(path):
				continue
			var root := (load(path) as PackedScene).instantiate() as Node3D
			var origin := Vector3(-256 + cx * 32, 0, -256 + cz * 32)
			for node in root.find_children("*", "MeshInstance3D", true, false):
				var mi := node as MeshInstance3D
				if mi.name == "Terrain" or mi.mesh == null:
					continue
				for s in mi.mesh.get_surface_count():
					var arrays := mi.mesh.surface_get_arrays(s)
					var mat := mi.mesh.surface_get_material(s)
					var color := _color_of(mat)
					if mi.name.begins_with("Water"):
						color = Color(0.2, 0.55, 0.7)
					var key := color.to_html()
					if not buckets.has(key):
						buckets[key] = {"v": PackedFloat32Array(), "f": PackedInt32Array(), "col": [color.r, color.g, color.b], "n": 0}
					var b: Dictionary = buckets[key]
					var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
					var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
					var base: int = b.n
					var xf := mi.transform
					for v in verts:
						var p := xf * v + origin
						b.v.append(p.x)
						b.v.append(p.y)
						b.v.append(p.z)
					for i in idx:
						b.f.append(base + i)
					b.n = base + verts.size()
			root.free()
	var list: Array = []
	for key in buckets:
		var b: Dictionary = buckets[key]
		list.append({"v": Array(b.v), "f": Array(b.f), "col": b.col})
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(list))
	f.close()
	print("EXPORT: матеріалів ", list.size(), " -> ", out)
	get_tree().quit(0)

func _color_of(mat: Material) -> Color:
	var base := mat as BaseMaterial3D
	if base == null:
		return Color(0.6, 0.6, 0.6)
	var color := base.albedo_color
	if base.emission_enabled:
		return base.emission
	if base.albedo_texture != null:
		var tpath := base.albedo_texture.resource_path
		if not _avg.has(tpath):
			var img := Image.load_from_file(ProjectSettings.globalize_path(tpath))
			if img != null:
				img.resize(1, 1, Image.INTERPOLATE_LANCZOS)
				_avg[tpath] = img.get_pixel(0, 0)
			else:
				_avg[tpath] = Color(0.6, 0.6, 0.6)
		var t: Color = _avg[tpath]
		color = Color(color.r * t.r, color.g * t.g, color.b * t.b)
	return color
