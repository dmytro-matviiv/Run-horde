extends Node

## Збирає меші шматків (будинки, мури, рослинність) у JSON для blender_view.py (obj=...).
## Запуск: godot_real.sh res://dev_scripts/world/export_view.tscn -- cx0 cz0 cx1 cz1 вихід.json [textured] [name=Town,Veg]
## Кожен матеріал — окремий меш; з "textured" — із текстурою, UV й відсіканням за альфою (як у грі).

var _avg := {}
var _textured := false

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var x0 := int(a[0])
	var z0 := int(a[1])
	var x1 := int(a[2])
	var z1 := int(a[3])
	var out := a[4]
	_textured = a.has("textured")
	var far := a.has("far")
	# "hero=x,z" — як у грі: дахи залів, у яких стоїть герой, ховаємо
	var hero := Vector2(INF, INF)
	for arg in a:
		if arg.begins_with("hero="):
			var parts := arg.substr(5).split(",")
			hero = Vector2(float(parts[0]), float(parts[1]))
	var buckets := {}
	for cz in range(z0, z1 + 1):
		for cx in range(x0, x1 + 1):
			var path := "res://assets/world/chunks/c_%02d_%02d.scn" % [cx, cz]
			if not ResourceLoader.exists(path):
				continue
			var root := (load(path) as PackedScene).instantiate() as Node3D
			var origin := Vector3(-256 + cx * 32, 0, -256 + cz * 32)
			for node in root.find_children("*", "GeometryInstance3D", true, false):
				var mesh: Mesh = null
				var xforms: Array = []
				if node is MeshInstance3D:
					mesh = (node as MeshInstance3D).mesh
					xforms = [(node as Node3D).transform]
				elif node is MultiMeshInstance3D:
					mesh = node.get("mesh")
					var buf: PackedFloat32Array = node.get("transforms")
					for k in buf.size() / 12:
						var o := k * 12
						var basis := Basis(Vector3(buf[o], buf[o + 4], buf[o + 8]), Vector3(buf[o + 1], buf[o + 5], buf[o + 9]), Vector3(buf[o + 2], buf[o + 6], buf[o + 10]))
						xforms.append((node as Node3D).transform * Transform3D(basis, Vector3(buf[o + 3], buf[o + 7], buf[o + 11])))
				if node.name == "Terrain" or mesh == null:
					continue
				var holder := node.get_parent()
				if holder.has_meta(&"cover_rect") and (holder.get_meta(&"cover_rect") as Rect2).has_point(hero):
					continue
				var begin := (node as GeometryInstance3D).visibility_range_begin
				if (begin > 0.0) != far and (node as GeometryInstance3D).visibility_range_end > 0.0:
					continue
				for part: Array in _parts(mesh):
					var arrays: Array = part[1]
					var mat: Material = part[0]
					var color := _color_of(mat)
					if node.name.begins_with("Water"):
						color = Color(0.2, 0.55, 0.7)
					var tex := ""
					var clip := false
					var two_sided := false
					if _textured and mat is BaseMaterial3D and (mat as BaseMaterial3D).albedo_texture != null:
						var bm := mat as BaseMaterial3D
						tex = ProjectSettings.globalize_path(bm.albedo_texture.resource_path)
						clip = bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
						color = bm.albedo_color
					var key := color.to_html() + "|" + tex + "|" + str(clip)
					if not buckets.has(key):
						buckets[key] = {"v": PackedFloat32Array(), "f": PackedInt32Array(), "uv": PackedFloat32Array(),
							"col": [color.r, color.g, color.b], "n": 0, "tex": tex, "clip": clip}
					var b: Dictionary = buckets[key]
					var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
					var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
					var uvs = arrays[Mesh.ARRAY_TEX_UV]
					for xf: Transform3D in xforms:
						var base: int = b.n
						for vi in verts.size():
							var p := xf * verts[vi] + origin
							b.v.append(p.x)
							b.v.append(p.y)
							b.v.append(p.z)
							if tex != "":
								var uv: Vector2 = uvs[vi] if uvs != null and uvs.size() > vi else Vector2.ZERO
								b.uv.append(uv.x)
								b.uv.append(uv.y)
						for i in idx:
							b.f.append(base + i)
						b.n = base + verts.size()
			root.free()
	var list: Array = []
	for key in buckets:
		var b: Dictionary = buckets[key]
		var entry := {"v": Array(b.v), "f": Array(b.f), "col": b.col}
		if b.tex != "":
			entry["uv"] = Array(b.uv)
			entry["tex"] = b.tex
			entry["clip"] = b.clip
		list.append(entry)
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(list))
	f.close()
	print("EXPORT: матеріалів ", list.size(), " -> ", out)
	get_tree().quit(0)

## Поверхні меша; злиті (колір у вершинах) — розкладені назад по кольорах, щоб прев'ю не вибілилось.
func _parts(mesh: Mesh) -> Array:
	var out: Array = []
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var mat := mesh.surface_get_material(s) as BaseMaterial3D
		var colors: Variant = arrays[Mesh.ARRAY_COLOR]
		if mat == null or not mat.vertex_color_use_as_albedo or colors == null or (colors as PackedColorArray).is_empty():
			out.append([mesh.surface_get_material(s), arrays])
			continue
		var groups := {}
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t in range(0, idx.size(), 3):
			var c: Color = (colors as PackedColorArray)[idx[t]]
			if not groups.has(c):
				groups[c] = PackedInt32Array()
			groups[c].append_array(idx.slice(t, t + 3))
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
		for c: Color in groups:
			var remap := {}
			var v := PackedVector3Array()
			var uv := PackedVector2Array()
			var i := PackedInt32Array()
			for index: int in groups[c]:
				if not remap.has(index):
					remap[index] = v.size()
					v.append(verts[index])
					if uvs != null:
						uv.append(uvs[index])
				i.append(remap[index])
			var part := []
			part.resize(Mesh.ARRAY_MAX)
			part[Mesh.ARRAY_VERTEX] = v
			part[Mesh.ARRAY_TEX_UV] = uv
			part[Mesh.ARRAY_INDEX] = i
			var tinted := mat.duplicate() as BaseMaterial3D
			tinted.resource_name = mat.resource_name
			tinted.albedo_color = Color(mat.albedo_color.r * c.r, mat.albedo_color.g * c.g, mat.albedo_color.b * c.b, mat.albedo_color.a)
			out.append([tinted, part])
	return out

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
