extends RefCounted

## ЗЛИТТЯ МОДЕЛЕЙ У ШМАТКИ СВІТУ. Будівник ставить будинки, пропси й мури як
## звичайні вузли (на «сцені»), а ця бібліотека збирає їх у по одному мешу на
## шматок і матеріал: спрощує геометрію (LOD), замінює важкі матеріали
## на легкі (освітлення у вершинах, без карт нерівностей), зсуває вершини в
## локальні координати шматка. Результат — мало викликів малювання.
##
## Матеріали зберігаються в res://assets/world/mats/ і повторно
## використовуються (однакова текстура й колір — один матеріал).

const MAT_DIR := "res://assets/world/mats/"
## Дозволена похибка спрощення (м) за типом об'єкта.
const ERROR_HOUSE := 0.4
const ERROR_PROP := 0.12
const ERROR_NATURE := 0.35
## Метал готових наборів без відблисків виходив білим — завжди притемнюємо до заліза.
const BASE_LOOK := {"MI_Trim_Metal": {"color": Color(0.56, 0.55, 0.58)}}
## Власні моделі (make_poi_props.py) без картинок усередині: атлас підставляється під час запікання.
const POI_ATLAS := "res://assets/textures/world/poi_atlas.png"
const POI_LOOK := {
	"poi_atlas": {"tex": POI_ATLAS, "color": Color(1.1, 1.1, 1.1)},
	"poi_glow": {"tex": POI_ATLAS, "color": Color(1.1, 1.1, 1.1), "emit": 1.3},
}

var _materials := {}
var _lod_cache := {}
## Зони: Vector2i (шматок) -> {ключ матеріалу -> {v, n, uv, idx, material}}
var zones := {}
var totals := {"instances": 0, "source_tris": 0, "tris": 0}
var fade_near := true
## Підміна матеріалів за назвою поверхні (для будинків): ім'я -> {"tex": "res://...", "color": Color}.
## Так одна й та сама модель стіни чи даху виходить у різних кольорах.
## "emit": сила світіння кольором тієї ж текстури (жар, ліхтарі, руни).
var overrides := {}
## Статистика за іменем моделі: ім'я -> [екземплярів, було, стало]
var stats := {}

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(MAT_DIR)

## Легкий матеріал: копія без нормалей/блиску, освітлення у вершинах.
func lite_material(source: Material, fade: bool) -> Material:
	var base := source as BaseMaterial3D
	if base == null:
		base = StandardMaterial3D.new()
	var ov: Dictionary = overrides.get(String(base.resource_name), BASE_LOOK.get(String(base.resource_name), {}))
	var texture: Texture2D = base.albedo_texture
	if ov.has("tex"):
		texture = load(String(ov.tex)) as Texture2D
	var color: Color = base.albedo_color * (ov.get("color", Color.WHITE) as Color)
	var texture_path := texture.resource_path if texture != null else ""
	var key := "%s|%s|%d|%d|%.2f|%s|%s" % [texture_path, color.to_html(), base.transparency, base.cull_mode,
		base.alpha_scissor_threshold, base.vertex_color_use_as_albedo, fade]
	if ov.has("emit"):
		key += "|emit%.2f" % float(ov.emit)
	if _materials.has(key):
		return _materials[key]
	var lite := StandardMaterial3D.new()
	lite.albedo_texture = texture
	lite.albedo_color = color
	lite.transparency = base.transparency
	lite.alpha_scissor_threshold = base.alpha_scissor_threshold
	lite.cull_mode = base.cull_mode
	lite.texture_filter = base.texture_filter
	lite.uv1_scale = base.uv1_scale
	lite.uv1_offset = base.uv1_offset
	lite.vertex_color_use_as_albedo = base.vertex_color_use_as_albedo
	lite.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	lite.roughness = 0.9
	lite.metallic = 0.0
	lite.metallic_specular = 0.3
	if base.emission_enabled:
		lite.emission_enabled = true
		lite.emission = base.emission
		lite.emission_energy_multiplier = base.emission_energy_multiplier
		lite.emission_texture = base.emission_texture
	if ov.has("emit"):
		lite.emission_enabled = true
		lite.emission = Color.BLACK
		lite.emission_texture = texture
		lite.emission_energy_multiplier = float(ov.emit)
	if fade:
		lite.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
		lite.distance_fade_min_distance = 5.0
		lite.distance_fade_max_distance = 8.5
	var path := MAT_DIR + "mat_" + key.md5_text().substr(0, 10) + ".tres"
	lite.resource_name = base.resource_name
	ResourceSaver.save(lite, path)
	_materials[key] = load(path)
	return _materials[key]

static func plain_arrays(arrays: Array) -> Array:
	var result := []
	result.resize(Mesh.ARRAY_MAX)
	for channel in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
		result[channel] = arrays[channel]
	return result

## Спрощена геометрія поверхні: LOD із найбільшою похибкою, що не перевищує max_error.
func lod_geometry(mesh: Mesh, surface: int, max_error: float) -> Dictionary:
	var key := "%d|%d|%.4f" % [mesh.get_instance_id(), surface, max_error]
	if _lod_cache.has(key):
		return _lod_cache[key]
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, plain_arrays(mesh.surface_get_arrays(surface)))
	importer.generate_lods(60.0, 25.0, [])
	var arrays := importer.get_surface_arrays(0)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var source_tris := indices.size() / 3
	var best := -1.0
	for lod in importer.get_surface_lod_count(0):
		var size := importer.get_surface_lod_size(0, lod)
		if size <= max_error and size > best:
			best = size
			indices = importer.get_surface_lod_indices(0, lod)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs = arrays[Mesh.ARRAY_TEX_UV]
	var remap := {}
	var geo := {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "idx": PackedInt32Array(),
		"source_tris": source_tris}
	for index in indices:
		if not remap.has(index):
			remap[index] = remap.size()
			geo.v.append(vertices[index])
			geo.n.append(normals[index])
			geo.uv.append(uvs[index] if uvs != null and uvs.size() > index else Vector2.ZERO)
		geo.idx.append(remap[index])
	_lod_cache[key] = geo
	return geo

## Додати геометрію в купу, перенісши у світ; origin — початок шматка (віднімається).
static func append(bucket: Dictionary, geo: Dictionary, xf: Transform3D, origin: Vector3) -> void:
	var base: int = (bucket.v as PackedVector3Array).size()
	var moved := Transform3D(xf.basis, xf.origin - origin)
	bucket.v.append_array(moved * (geo.v as PackedVector3Array))
	var normal_basis := xf.basis.inverse().transposed()
	for normal: Vector3 in geo.n:
		bucket.n.append((normal_basis * normal).normalized())
	bucket.uv.append_array(geo.uv)
	var indices: PackedInt32Array = geo.idx
	# Дзеркальний масштаб вивертає грані — міняємо обхід трикутника.
	var flip := xf.basis.determinant() < 0.0
	for t in range(0, indices.size(), 3):
		bucket.idx.append(base + indices[t])
		bucket.idx.append(base + indices[t + (2 if flip else 1)])
		bucket.idx.append(base + indices[t + (1 if flip else 2)])

## Додає всі поверхні вузла (і дітей) у зону шматка cell. xf — світове положення кореня.
func add_node(root: Node3D, cell: Vector2i, origin: Vector3, max_error: float, fade: bool) -> void:
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node3D = item[0]
		var xf: Transform3D = (item[1] as Transform3D) * node.transform
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			_add_mesh(node as MeshInstance3D, xf, cell, origin, max_error, fade)
		for child in node.get_children():
			if child is Node3D:
				stack.append([child, xf])

func _add_mesh(visual: MeshInstance3D, xf: Transform3D, cell: Vector2i, origin: Vector3, max_error: float, fade: bool) -> void:
	var scale := xf.basis.get_scale()
	var biggest := maxf(scale.x, maxf(scale.y, scale.z))
	totals.instances += 1
	for s in visual.mesh.get_surface_count():
		var source := visual.get_active_material(s)
		var lite := lite_material(source, fade)
		var geo: Dictionary = lod_geometry(visual.mesh, s, max_error / maxf(biggest, 0.001))
		totals.source_tris += int(geo.source_tris)
		totals.tris += (geo.idx as PackedInt32Array).size() / 3
		var label := String(visual.name)
		if not stats.has(label):
			stats[label] = [0, 0, 0]
		stats[label][0] += 1
		stats[label][1] += int(geo.source_tris)
		stats[label][2] += (geo.idx as PackedInt32Array).size() / 3
		if not zones.has(cell):
			zones[cell] = {}
		var key: String = lite.resource_path
		if not zones[cell].has(key):
			zones[cell][key] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(),
				"idx": PackedInt32Array(), "material": lite}
		append(zones[cell][key], geo, xf, origin)

## Один MeshInstance3D на шматок (кілька поверхонь — по матеріалу).
func build_mesh_for(cell: Vector2i) -> ArrayMesh:
	if not zones.has(cell):
		return null
	var importer := ImporterMesh.new()
	var keys: Array = zones[cell].keys()
	keys.sort()
	for key: String in keys:
		var bucket: Dictionary = zones[cell][key]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = bucket.v
		arrays[Mesh.ARRAY_NORMAL] = bucket.n
		arrays[Mesh.ARRAY_TEX_UV] = bucket.uv
		arrays[Mesh.ARRAY_INDEX] = bucket.idx
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, bucket.material)
	return importer.get_mesh()

func bounds_of(root: Node3D) -> AABB:
	var bounds := AABB()
	var first := true
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node3D = item[0]
		var xf: Transform3D = (item[1] as Transform3D) * node.transform
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var box: AABB = xf * (node as MeshInstance3D).get_aabb()
			bounds = box if first else bounds.merge(box)
			first = false
		for child in node.get_children():
			if child is Node3D:
				stack.append([child, xf])
	return bounds

## Найважчі моделі: рядки для друку.
func top_report(count: int = 25) -> Array:
	var rows: Array = []
	for label in stats:
		rows.append([label, stats[label][0], stats[label][1], stats[label][2]])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[3] > b[3])
	var lines: Array = []
	for i in mini(count, rows.size()):
		lines.append("%-40s x%-4d було %-7d стало %d" % [rows[i][0], rows[i][1], rows[i][2], rows[i][3]])
	return lines
