extends Node

## БУДІВНИК ВІДКРИТОГО СВІТУ «Долина Прихистку».
## Вхід: тека D:/RuneHorde_work/world_gen (її пише dev_scripts/world/gen_world.py):
##   height.f32 (513×513 висот), tint.png (множник кольору землі), world.json,
##   placements.json (дерева, каміння, трава, прикраси).
## Вихід (у проєкт):
##   res://assets/world/world_data.res          — висоти для гри (WorldData)
##   res://scenes/world/open/terrain_material.tres
##   res://assets/world/chunks/c_XX_ZZ.scn      — 16×16 шматків по 32 м:
##        земля (меш + колізія), рослинність (MultiMesh), будинки й пропси.
## Запуск (редактор закрито, тільки без вікна):
##   sh D:/RuneHorde_work/scripts/godot_real.sh res://dev_scripts/world/world_builder.tscn
##   параметри після "--":  terrain | veg | town | all (типово all)

const SRC := "D:/RuneHorde_work/world_gen/"
const DATA_PATH := "res://assets/world/world_data.res"
const CHUNK_DIR := "res://assets/world/chunks/"
const MAT_PATH := "res://scenes/world/open/terrain_material.tres"
const CHUNK := 32
const CELLS := 16
const HALF := 256
const GRID := 513
const SKIRT := 2.5
## Шматки міста — з кроком сітки 1 м (тераси, сходи), решта — 2 м.
const TOWN_CELLS := Rect2i(6, 7, 4, 5)

var _h := PackedFloat32Array()
var _tint: Image
var _world: Dictionary = {}
var _material: ShaderMaterial
## Додаткові вузли шматків: Vector2i -> Array[Node3D] (позиції вже в локальних координатах шматка).
var _extras: Dictionary = {}

func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	var args := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(CHUNK_DIR)
	_load_sources()
	_save_world_data()
	_make_material()
	_build_all_extras(args)
	for cz in CELLS:
		for cx in CELLS:
			_build_chunk(Vector2i(cx, cz))
	print("WORLD BUILD: готово за %d мс" % (Time.get_ticks_msec() - t0))
	get_tree().quit(0)

# ------------------------------------------------------------------ дані

func _load_sources() -> void:
	var f := FileAccess.open(SRC + "height.f32", FileAccess.READ)
	_h = f.get_buffer(GRID * GRID * 4).to_float32_array()
	f.close()
	assert(_h.size() == GRID * GRID)
	_tint = Image.load_from_file(SRC + "tint.png")
	_world = JSON.parse_string(FileAccess.get_file_as_string(SRC + "world.json"))
	print("WORLD: висот %d, tint %s" % [_h.size(), _tint.get_size()])

func _save_world_data() -> void:
	var data = preload("res://scripts/world/world_data.gd").new()
	data.heights = _h
	var err := ResourceSaver.save(data, DATA_PATH, ResourceSaver.FLAG_COMPRESS)
	print("WORLD: world_data err=", err)

func _make_material() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scenes/world/open/world_terrain.gdshader")
	var tex := "res://assets/textures/world/"
	for key: String in ["control", "detail", "grass", "dirt", "rock", "cobble"]:
		mat.set_shader_parameter(key + "_tex", load(tex + key + ".png"))
	var err := ResourceSaver.save(mat, MAT_PATH)
	print("WORLD: material err=", err)
	_material = load(MAT_PATH)

## Висота в цілій точці сітки (світові координати x, z — цілі метри).
func _hi(x: int, z: int) -> float:
	var ix := clampi(x + HALF, 0, GRID - 1)
	var iz := clampi(z + HALF, 0, GRID - 1)
	return _h[iz * GRID + ix]

func _tint_at(x: int, z: int) -> Color:
	var ix := clampi(x + HALF, 0, 511)
	var iz := clampi(z + HALF, 0, 511)
	return _tint.get_pixel(ix, iz)

## Висота ЗОБРАЖЕНОЇ землі (меш шматка), а не карти 1 м: у звичайних шматках сітка 2 м — дерева сидять рівно.
func surface_y(x: float, z: float) -> float:
	var step := _step_of(cell_of_xz(x, z))
	if step == 1:
		return height_at(x, z)
	var gx := floori(x / float(step)) * step
	var gz := floori(z / float(step)) * step
	var fu := (x - gx) / float(step)
	var fv := (z - gz) / float(step)
	var a := _hi(gx, gz)
	var b := _hi(gx + step, gz)
	var c := _hi(gx, gz + step)
	var d := _hi(gx + step, gz + step)
	if fu + fv <= 1.0:
		return a + (b - a) * fu + (c - a) * fv
	return d + (c - d) * (1.0 - fu) + (b - d) * (1.0 - fv)

func height_at(x: float, z: float) -> float:
	var u := clampf(x + HALF, 0.0, GRID - 1.001)
	var v := clampf(z + HALF, 0.0, GRID - 1.001)
	var iu := int(u)
	var iv := int(v)
	var fu := u - iu
	var fv := v - iv
	var i := iv * GRID + iu
	var a := _h[i]
	var b := _h[i + 1]
	var c := _h[i + GRID]
	var d := _h[i + GRID + 1]
	if fu + fv <= 1.0:
		return a + (b - a) * fu + (c - a) * fv
	return d + (c - d) * (1.0 - fu) + (b - d) * (1.0 - fv)

# ------------------------------------------------------------------ шматок

func _step_of(cell: Vector2i) -> int:
	return 1 if TOWN_CELLS.has_point(cell) else 2

func _build_chunk(cell: Vector2i) -> void:
	var step := _step_of(cell)
	var n := CHUNK / step
	var x0 := -HALF + cell.x * CHUNK
	var z0 := -HALF + cell.y * CHUNK
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var faces := PackedVector3Array()
	for j in n + 1:
		for i in n + 1:
			var wx := x0 + i * step
			var wz := z0 + j * step
			verts.append(Vector3(i * step, _hi(wx, wz), j * step))
			var nx := _hi(wx - step, wz) - _hi(wx + step, wz)
			var nz := _hi(wx, wz - step) - _hi(wx, wz + step)
			norms.append(Vector3(nx, 2.0 * step, nz).normalized())
			cols.append(_tint_at(wx, wz))
	var w := n + 1
	for j in n:
		for i in n:
			var a := j * w + i
			var b := a + 1
			var c := a + w
			var d := c + 1
			idx.append_array(PackedInt32Array([a, b, c, b, d, c]))
			faces.append_array(PackedVector3Array([verts[a], verts[b], verts[c], verts[b], verts[d], verts[c]]))
	# Вигляд землі під сходами опускаємо (щаблі лежать зверху); колізія (faces) лишається рампою.
	if _town != null:
		for j in n + 1:
			for i in n + 1:
				var drop: float = _town.lower_at(float(x0 + i * step), float(z0 + j * step))
				if drop > 0.0:
					var v := verts[j * w + i]
					v.y -= drop
					verts[j * w + i] = v
	# Спідниці по краях шматка (ховають мікрощілини між шматками різної щільності).
	var top_count := verts.size()
	for edge in 4:
		var ring: Array = []
		for k in n + 1:
			match edge:
				0: ring.append(k)                       # північ (j = 0), x росте
				1: ring.append(k * w + n)               # схід (i = n), z росте
				2: ring.append(n * w + (n - k))         # південь (j = n), x спадає
				3: ring.append((n - k) * w)             # захід (i = 0), z спадає
		var base := verts.size()
		for t: int in ring:
			verts.append(verts[t] - Vector3(0, SKIRT, 0))
			norms.append(norms[t])
			cols.append(cols[t])
		for k in n:
			var t0: int = ring[k]
			var t1: int = ring[k + 1]
			var s0 := base + k
			var s1 := base + k + 1
			# назовні дивиться, якщо розбивка йде за годинниковою стрілкою зовні
			idx.append_array(PackedInt32Array([t0, s0, t1, t1, s0, s1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _material)
	var root := Node3D.new()
	root.name = "Chunk"
	var visual := MeshInstance3D.new()
	visual.name = "Terrain"
	visual.mesh = mesh
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(visual)
	var body := StaticBody3D.new()
	body.name = "Ground"
	root.add_child(body)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var cs := CollisionShape3D.new()
	cs.name = "GroundShape"
	cs.shape = shape
	body.add_child(cs)
	for extra: Node in _extras.get(cell, []):
		root.add_child(extra)
	_set_owner(root, root)
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err == OK:
		err = ResourceSaver.save(packed, CHUNK_DIR + "c_%02d_%02d.scn" % [cell.x, cell.y], ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_error("WORLD: шматок %s err=%d" % [cell, err])
	root.free()

func _set_owner(node: Node, owner: Node) -> void:
	for child in node.get_children():
		child.owner = owner
		if child.scene_file_path == "":
			_set_owner(child, owner)

# ------------------------------------------------------------------ допоміжне для фаз

static func cell_of_xz(x: float, z: float) -> Vector2i:
	return Vector2i(clampi(floori((x + HALF) / CHUNK), 0, CELLS - 1), clampi(floori((z + HALF) / CHUNK), 0, CELLS - 1))

func local_of(cell: Vector2i, x: float, y: float, z: float) -> Vector3:
	return Vector3(x - (-HALF + cell.x * CHUNK), y, z - (-HALF + cell.y * CHUNK))

func add_extra(cell: Vector2i, node: Node3D) -> void:
	if not _extras.has(cell):
		_extras[cell] = []
	_extras[cell].append(node)

# ------------------------------------------------------------------ фази: рослинність, місто (дописуються окремо)

const TownPhase = preload("res://dev_scripts/world/town_phase.gd")
const VegPhase = preload("res://dev_scripts/world/veg_phase.gd")

## Фаза міста (стоїть у builder, щоб _build_chunk знав про «траншею» під сходами).
var _town
var _veg

func _build_all_extras(args: PackedStringArray) -> void:
	var all := args.is_empty() or args.has("all")
	if all or args.has("town") or args.has("veg"):
		_town = TownPhase.new(self)
		_town.run()
	if all or args.has("veg"):
		_veg = VegPhase.new(self, _town)
		_veg.run()
