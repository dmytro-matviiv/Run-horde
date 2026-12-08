extends Node

## ЛЕГКІ ПІДЛОГА Й СТІНА ДАНЖУ.
## Набірні плитки FBX складені з десятків каменів із фасками: 1176 і 1672 трикутники кожна, а на
## екрані їх сотні. Тут кожен камінь стає простою «коробкою» з фаскою лише з тими гранями, які бачить
## камера (низ і тил, звернений у породу, не потрібні), під камінням — темна основа-шов. Кольори
## матеріалів переходять у колір вершин, тож стіна малюється одним викликом замість трьох, а
## перефарбовування під тему рівня (MeshBatcher) працює як раніше.
## godot --headless res://dev_scripts/perf/lite_tiles.tscn

const FLOOR := "res://assets/models/dungeon/Floor_Modular.fbx"
const WALL := "res://assets/models/dungeon/Wall_Modular.fbx"
const CHEST := "res://assets/models/dungeon/Chest_Gold.fbx"
const OUT := "res://assets/models/dungeon/lite/"
## Ширина фаски (м) і колір шва відносно кольору каменя.
const BEVEL := 0.025
const SEAM := 0.55

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _index := PackedInt32Array()

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	_floor()
	_wall()
	_chest()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("dump="):
			_dump(arg.get_slice("=", 1))
	get_tree().quit()

## Трикутники «було» й «стало» з кольорами — для порівняльного рендера в Blender.
func _dump(path: String) -> void:
	var out := {}
	for pair: Array in [["floor", FLOOR, OUT + "floor.scn"], ["wall", WALL, OUT + "wall.scn"],
			["chest", CHEST, OUT + "chest_gold.scn"]]:
		out[pair[0] + "_old"] = _triangles(pair[1])
		out[pair[0] + "_new"] = _triangles(pair[2])
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(out))

func _triangles(path: String) -> Array:
	var root: Node3D = (load(path) as PackedScene).instantiate()
	var result := []
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		var to_root := _relative(instance, root)
		for s in instance.mesh.get_surface_count():
			var arrays := instance.mesh.surface_get_arrays(s)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var colors: Variant = arrays[Mesh.ARRAY_COLOR]
			var albedo: Color = (instance.get_active_material(s) as BaseMaterial3D).albedo_color
			for t in range(0, index.size(), 3):
				var row := []
				for k in 3:
					var p: Vector3 = to_root * vertices[index[t + k]]
					row.append_array([snappedf(p.x, 0.0001), snappedf(p.y, 0.0001), snappedf(p.z, 0.0001)])
				var c: Color = albedo
				if colors != null and (colors as PackedColorArray).size() > 0:
					c = (colors as PackedColorArray)[index[t]] * albedo
				row.append_array([c.r, c.g, c.b])
				result.append(row)
	root.free()
	return result

func _floor() -> void:
	var source := _parts(FLOOR)
	var part: Dictionary = source[0]
	var color: Color = (part.material as BaseMaterial3D).albedo_color
	var lowest := INF
	for box: AABB in _stones(part.mesh, part.surface, part.to_root):
		var top := box.end.y
		lowest = minf(lowest, top)
		var x0 := box.position.x
		var x1 := box.end.x
		var z0 := box.position.z
		var z1 := box.end.z
		var b := BEVEL
		var a := Vector3(x0 + b, top, z1 - b)
		var c := Vector3(x1 - b, top, z1 - b)
		var d := Vector3(x1 - b, top, z0 + b)
		var e := Vector3(x0 + b, top, z0 + b)
		_quad(a, c, d, e, color)
		var down := top - b
		_quad(Vector3(x0, down, z1), Vector3(x1, down, z1), c, a, color)
		_quad(Vector3(x1, down, z0), Vector3(x0, down, z0), e, d, color)
		_quad(Vector3(x1, down, z1), Vector3(x1, down, z0), d, c, color)
		_quad(Vector3(x0, down, z0), Vector3(x0, down, z1), a, e, color)
	var base := lowest - BEVEL * 2.0
	_quad(Vector3(-1, base, 1), Vector3(1, base, 1), Vector3(1, base, -1), Vector3(-1, base, -1), color * SEAM)
	_save("floor", part.material)

func _wall() -> void:
	var source := _parts(WALL)
	var stone_material: Material = null
	var darkest := Color.WHITE
	for part: Dictionary in source:
		var material := part.material as BaseMaterial3D
		var color: Color = material.albedo_color
		var highlight: bool = material.resource_name.contains("Highlight")
		for box: AABB in _stones(part.mesh, part.surface, part.to_root):
			var x0 := box.position.x
			var x1 := box.end.x
			var y0 := box.position.y
			var y1 := box.end.y
			var z := box.end.z
			if highlight:
				# Світлі краї каменів: лише спереду, пласкою смужкою трохи перед каменем.
				if z <= 0.0:
					continue
				z += 0.006
				_quad(Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z), color)
				continue
			if stone_material == null or color.get_luminance() < darkest.get_luminance():
				stone_material = material
				darkest = color
			var b := BEVEL
			var a := Vector3(x0 + b, y0 + b, z)
			var c := Vector3(x1 - b, y0 + b, z)
			var d := Vector3(x1 - b, y1 - b, z)
			var e := Vector3(x0 + b, y1 - b, z)
			_quad(a, c, d, e, color)
			var back := z - b
			_quad(Vector3(x0, y0, back), Vector3(x1, y0, back), c, a, color)
			_quad(Vector3(x1, y1, back), Vector3(x0, y1, back), e, d, color)
			_quad(Vector3(x1, y0, back), Vector3(x1, y1, back), d, c, color)
			_quad(Vector3(x0, y1, back), Vector3(x0, y0, back), a, e, color)
			# верх і боки каменя (тил і низ у породі — не потрібні)
			var far := box.position.z
			_quad(Vector3(x0, y1, back), Vector3(x1, y1, back), Vector3(x1, y1, far), Vector3(x0, y1, far), color)
			_quad(Vector3(x1, y0, back), Vector3(x1, y0, far), Vector3(x1, y1, far), Vector3(x1, y1, back), color)
			_quad(Vector3(x0, y0, far), Vector3(x0, y0, back), Vector3(x0, y1, back), Vector3(x0, y1, far), color)
	_quad(Vector3(-1, -1, 0), Vector3(1, -1, 0), Vector3(1, 1, 0), Vector3(-1, 1, 0), darkest * SEAM)
	_save("wall", stone_material)

## Золота скриня: 217 монеток зверху — об'ємні кружечки по ~95 трикутників. Тепер пласкі
## шестикутники (4 трикутники), решта скрині без змін.
func _chest() -> void:
	var source := _parts(CHEST)
	var meshes := {}   # меш джерела -> новий меш (у координатах кореня)
	var materials := {}   # копії матеріалів: файл не має посилатися всередину імпортованої моделі
	var total := 0
	for part: Dictionary in source:
		var material: Material = part.material
		var arrays: Array = (part.mesh as Mesh).surface_get_arrays(part.surface)
		var to_root: Transform3D = part.to_root
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var turn := to_root.basis.orthonormalized()
		var points := PackedVector3Array()
		var directions := PackedVector3Array()
		var faces := PackedInt32Array()
		if material.resource_name == "Gold":
			var found := _pieces(part.mesh, part.surface, to_root)
			var piece_of: PackedInt32Array = found.of_triangle
			var boxes: Dictionary = found.boxes
			var coins: Array[AABB] = []
			var is_coin := {}
			for key: int in boxes:
				var box: AABB = boxes[key]
				if box.size.x < 0.12 and box.size.z < 0.12:
					coins.append(box)
					is_coin[key] = true
			# купа золота під монетками — її трикутники лишаємо
			for t in range(0, index.size(), 3):
				if is_coin.has(piece_of[t / 3]):
					continue
				for k in 3:
					faces.append(points.size())
					points.append(to_root * vertices[index[t + k]])
					directions.append(turn * normals[index[t + k]])
			for coin: AABB in coins:
				var centre := coin.get_center()
				centre.y = coin.end.y
				var radius := maxf(coin.size.x, coin.size.z) * 0.5
				var first := points.size()
				for k in 6:
					var angle := TAU * k / 6.0
					points.append(centre + Vector3(cos(angle) * radius, 0.0, -sin(angle) * radius))
					directions.append(Vector3.UP)
				# кути йдуть проти годинникової (згори) — трикутники записуємо навпаки
				for k in range(1, 5):
					faces.append_array([first, first + k + 1, first + k])
		else:
			for i in vertices.size():
				points.append(to_root * vertices[i])
				directions.append(turn * normals[i])
			faces = index
		var out := []
		out.resize(Mesh.ARRAY_MAX)
		out[Mesh.ARRAY_VERTEX] = points
		out[Mesh.ARRAY_NORMAL] = directions
		out[Mesh.ARRAY_INDEX] = faces
		if not meshes.has(part.mesh):
			meshes[part.mesh] = ArrayMesh.new()
		var mesh: ArrayMesh = meshes[part.mesh]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
		if not materials.has(material):
			materials[material] = material.duplicate()
		mesh.surface_set_material(mesh.get_surface_count() - 1, materials[material])
		total += faces.size() / 3
	var original: Node3D = (load(CHEST) as PackedScene).instantiate()
	var root := Node3D.new()
	root.name = "ChestGold"
	root.transform = original.transform
	original.free()
	var i := 0
	for mesh: ArrayMesh in meshes.values():
		var instance := MeshInstance3D.new()
		instance.name = "Part%d" % i
		instance.mesh = mesh
		root.add_child(instance)
		instance.owner = root
		i += 1
	var scene := PackedScene.new()
	scene.pack(root)
	print("LT: скриня: %d трикутників, код %d" % [total, ResourceSaver.save(scene, OUT + "chest_gold.scn")])
	root.free()

## Чотирикутник за кутами проти годинникової стрілки (дивлячись іззовні).
## У Godot лицьова грань — за годинниковою, тож трикутники записуємо навпаки.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	var normal := (b - a).cross(c - a).normalized()
	var first := _points.size()
	for p: Vector3 in [a, b, c, d]:
		_points.append(p)
		_normals.append(normal)
		_colors.append(Color(color.r, color.g, color.b, 1.0))
	for i: int in [0, 2, 1, 0, 3, 2]:
		_index.append(first + i)

func _save(name: String, template: Material) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := (template as BaseMaterial3D).duplicate() as StandardMaterial3D
	material.resource_name = "lite_" + name
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	mesh.surface_set_material(0, material)
	var root := Node3D.new()
	root.name = name.capitalize()
	var instance := MeshInstance3D.new()
	instance.name = "Mesh"
	instance.mesh = mesh
	root.add_child(instance)
	instance.owner = root
	var scene := PackedScene.new()
	scene.pack(root)
	var error := ResourceSaver.save(scene, OUT + name + ".scn")
	print("LT: %s: %d трикутників, код %d" % [name, _index.size() / 3, error])
	root.free()
	_points = PackedVector3Array()
	_normals = PackedVector3Array()
	_colors = PackedColorArray()
	_index = PackedInt32Array()

## Поверхні моделі разом із матеріалом і перетворенням у координати кореня.
func _parts(path: String) -> Array:
	var root: Node3D = (load(path) as PackedScene).instantiate()
	var result := []
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		var to_root := _relative(instance, root)
		for s in instance.mesh.get_surface_count():
			var material: Material = instance.get_active_material(s)
			var base := material as BaseMaterial3D
			print("LT: %s #%d %s колір %s шорсткість %.2f метал %.2f текстура %s" % [path.get_file(), s,
				base.resource_name, base.albedo_color, base.roughness, base.metallic, base.albedo_texture != null])
			result.append({"mesh": instance.mesh, "surface": s, "material": material, "to_root": to_root})
	root.free()
	return result

## Межі окремих каменів (зв'язних шматків сітки) у координатах кореня.
func _stones(mesh: Mesh, surface: int, to_root: Transform3D) -> Array[AABB]:
	var result: Array[AABB] = []
	result.assign((_pieces(mesh, surface, to_root).boxes as Dictionary).values())
	return result

## Зв'язні шматки поверхні: які трикутники кому належать і межі кожного шматка.
func _pieces(mesh: Mesh, surface: int, to_root: Transform3D) -> Dictionary:
	var arrays := mesh.surface_get_arrays(surface)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var welded := {}
	var ids := PackedInt32Array()
	ids.resize(vertices.size())
	var points: Array[Vector3] = []
	for i in vertices.size():
		var p: Vector3 = to_root * vertices[i]
		var key := Vector3i((p * 2000.0).round())
		if not welded.has(key):
			welded[key] = points.size()
			points.append(p)
		ids[i] = welded[key]
	var parent := PackedInt32Array()
	parent.resize(points.size())
	for i in points.size():
		parent[i] = i
	for t in range(0, index.size(), 3):
		_join(parent, ids[index[t]], ids[index[t + 1]])
		_join(parent, ids[index[t]], ids[index[t + 2]])
	var boxes := {}
	for i in points.size():
		var r := _find(parent, i)
		if boxes.has(r):
			boxes[r] = (boxes[r] as AABB).expand(points[i])
		else:
			boxes[r] = AABB(points[i], Vector3.ZERO)
	var of_triangle := PackedInt32Array()
	of_triangle.resize(index.size() / 3)
	for t in range(0, index.size(), 3):
		of_triangle[t / 3] = _find(parent, ids[index[t]])
	return {"of_triangle": of_triangle, "boxes": boxes}

func _find(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i

func _join(parent: PackedInt32Array, a: int, b: int) -> void:
	var ra := _find(parent, a)
	var rb := _find(parent, b)
	if ra != rb:
		parent[ra] = rb

func _relative(node: Node3D, root: Node3D) -> Transform3D:
	var result := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != root:
		if current is Node3D:
			result = (current as Node3D).transform * result
		current = current.get_parent()
	return result
