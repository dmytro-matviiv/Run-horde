extends RefCounted

## ЗБИРАЧ БУДИНКІВ v2 із модулів Medieval Village MegaKit (Quaternius).
## Будинок — кілька «блоків» (прямокутників клітинок по 2 м), у кожного свої поверхи й дах:
## головний корпус + крила (Г-, Т-подібні), вежа з шатровим дахом, ґанок, балкон, вітрина-крамниця.
## Стіни ставляться лише на ВІДКРИТИХ гранях (спільні стіни між блоками зникають),
## дах — за розмірами блоку (гребінь уздовж довшої сторони, або вказаний ridge).
##
## spec (усі числа цілі, клітинки — по 2 м, початок — центр головного блоку):
##   blocks   — [{x, z, w, d, f, ridge ("x"|"z"|""), roof ("gable"|"tower"|"none"), attach (0..3 для крила), ext}]
##              x, z — кут клітинок блоку (головний — 0,0); w — вздовж X, d — вздовж Z; f — поверхів;
##   base     — "stone" | "plaster"       (перший поверх);
##   upper    — "plaster" | "grid" | "stone" (верхні поверхи; grid — фахверк);
##   door     — [i, j, dir]  клітинка й бік (0 — +Z «фасад», 1 — +X, 2 — -Z, 3 — -X); за замовчуванням — фасад головного;
##   windows  — 0..1 щільність вікон;  shop — вітрини й навіс на фасаді;
##   chimney  — 0..2;  porch — дашок над дверима;  balcony — [i, j, dir] клітинка поверху 2;
##   vines    — 0..1 шанс плюща;  seed.
## Лицьова сторона модуля дивиться в +Z; дах і фронтони — як у HouseKit.

const V := "res://assets/models/haven/village/"
const STOREY := 3.0
const CELL := 2.0
const ROOF_SIZES := ["4x4", "4x6", "4x8", "6x6", "6x8", "6x10", "6x12", "6x14", "8x8", "8x10", "8x12", "8x14"]
## Найвища точка даху над стіною (за шириною 4, 6, 8 м).
const RIDGE_RISE := {2: 3.73, 3: 4.89, 4: 6.0}
## Напрямки сторін: dx, dz, поворот модуля стіни.
const DIRS := [[0, 1, 0.0], [1, 0, 90.0], [0, -1, 180.0], [-1, 0, -90.0]]

static var _scene_cache := {}

## Розміри блоку, допустимі для кіт-даху: ширина (коротка сторона) і довжина в клітинках.
static func roof_fits(ws: int, l: int) -> bool:
	return ROOF_SIZES.has("%dx%d" % [ws * 2, l * 2])

static func build(spec: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = String(spec.get("name", "House"))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(spec.get("seed", 1))
	var blocks: Array = spec.get("blocks", [])
	if blocks.is_empty():
		blocks = [{"x": 0, "z": 0, "w": 2, "d": 2, "f": 2}]
	var occ := {}
	for bi in blocks.size():
		var b: Dictionary = blocks[bi]
		for i in range(int(b.x), int(b.x) + int(b.w)):
			for j in range(int(b.z), int(b.z) + int(b.d)):
				for f in int(b.f):
					occ[Vector3i(i, j, f)] = bi
	var main: Dictionary = blocks[0]
	var ox := (float(main.x) + float(main.w) * 0.5) * CELL
	var oz := (float(main.z) + float(main.d) * 0.5) * CELL
	var base_style := String(spec.get("base", "stone"))
	var upper_style := String(spec.get("upper", "plaster"))
	var density := float(spec.get("windows", 0.6))
	var shop: bool = bool(spec.get("shop", false))
	var door: Array = spec.get("door", [])
	if door.is_empty():
		door = [int(main.x) + (int(main.w) - 1) / 2, int(main.z) + int(main.d) - 1, 0]
	var corners := {}
	var shutter_chance := float(spec.get("shutters", 0.35))
	# --- стіни на відкритих гранях
	for key: Vector3i in occ:
		var i := key.x
		var j := key.y
		var f := key.z
		var y := STOREY * f
		var cx := (float(i) + 0.5) * CELL - ox
		var cz := (float(j) + 0.5) * CELL - oz
		for d in 4:
			var dir: Array = DIRS[d]
			if occ.has(Vector3i(i + int(dir[0]), j + int(dir[1]), f)):
				continue
			var pos := Vector3(cx + float(dir[0]), y, cz + float(dir[1]))
			var yaw: float = dir[2]
			var style: String = base_style if f == 0 else upper_style
			var kind := "plain"
			if f == 0 and i == int(door[0]) and j == int(door[1]) and d == int(door[2]):
				kind = "door"
			elif shop and f == 0 and d == 0:
				kind = "shopwin"
			else:
				var edge_index := i if (d == 0 or d == 2) else j
				var want := density
				# фасад (+Z) — вікон більше, тил (-Z) — менше
				if d == 0:
					want = minf(1.0, density + 0.25)
				elif d == 2:
					want = density * 0.5
				var alt := ((edge_index + f + d) % 2) == 0
				kind = "window" if (alt and rng.randf() < want + 0.35) or rng.randf() < want * 0.4 else "plain"
				if f > 0 and d == 0 and kind == "plain" and upper_style == "grid":
					kind = "grid"
			_wall(root, style, kind, pos, yaw, rng, shutter_chance, f)
			# кути
			var vs := _edge_vertices(i, j, d)
			for v: Vector2i in vs:
				corners[Vector3i(v.x, v.y, f)] = true
	for ck: Vector3i in corners:
		_put(root, "Corner_Exterior_Wood", Vector3(float(ck.x) * CELL - ox, STOREY * ck.z, float(ck.y) * CELL - oz), 0.0)
	# --- дахи
	var chimneys := int(spec.get("chimney", 0))
	for bi in blocks.size():
		var b: Dictionary = blocks[bi]
		var kind := String(b.get("roof", "gable"))
		if kind == "none":
			continue
		var top := STOREY * int(b.f)
		var bcx := (float(b.x) + float(b.w) * 0.5) * CELL - ox
		var bcz := (float(b.z) + float(b.d) * 0.5) * CELL - oz
		if kind == "tower":
			_put(root, "Roof_Tower_RoundTiles", Vector3(bcx, top, bcz), 0.0)
			continue
		var w := int(b.w)
		var d := int(b.d)
		var ridge := String(b.get("ridge", ""))
		var ridge_z := d >= w
		if ridge == "x":
			ridge_z = false
		elif ridge == "z":
			ridge_z = true
		var ws := mini(w, d) if ridge == "" else (w if ridge_z else d)
		var along := d if ridge_z else w
		var ext := 0
		var shift := 0.0
		if bi > 0 and b.has("attach"):
			var ad := int(b.attach)
			var attach_along := (ad == 0 or ad == 2) == ridge_z
			if attach_along:
				ext = int(b.get("ext", 1))
				var sign_dir: float = float(DIRS[ad][1]) if ridge_z else float(DIRS[ad][0])
				# attach — бік крила, яким воно стикується з головним корпусом: дах продовжуємо в той бік
				shift = sign_dir * float(ext) * CELL * 0.5
		var l := along + ext
		if not roof_fits(ws, l):
			# найближча довжина, яку знає набір
			for cand in [l - 1, l + 1, l - 2, l + 2]:
				if cand >= ws and roof_fits(ws, cand):
					l = cand
					break
			if not roof_fits(ws, l):
				push_warning("HouseKit2: немає даху %dx%d" % [ws * 2, l * 2])
				continue
		var name := "Roof_RoundTiles_%dx%d" % [ws * 2, l * 2]
		var p := Vector3(bcx, top, bcz)
		if ridge_z:
			p.z += shift
		else:
			p.x += shift
		_put(root, name, p, 0.0 if ridge_z else 90.0)
		# фронтони на кінцях гребеня
		var gable := "Roof_Front_Brick%d" % (ws * 2)
		for end_sign in [1, -1]:
			var hidden := true
			if ridge_z:
				var jn: int = int(b.z) + (d if end_sign > 0 else -1)
				for i in range(int(b.x), int(b.x) + w):
					if not occ.has(Vector3i(i, jn, int(b.f) - 1)):
						hidden = false
			else:
				var in2: int = int(b.x) + (w if end_sign > 0 else -1)
				for j in range(int(b.z), int(b.z) + d):
					if not occ.has(Vector3i(in2, j, int(b.f) - 1)):
						hidden = false
			if hidden:
				continue
			if ridge_z:
				_put(root, gable, Vector3(bcx, top, bcz + float(end_sign) * float(d)), 0.0 if end_sign > 0 else 180.0)
			else:
				_put(root, gable, Vector3(bcx + float(end_sign) * float(w), top, bcz), 90.0 if end_sign > 0 else -90.0)
		# димарі на гребені головного корпусу
		if bi == 0 and chimneys > 0:
			var rise: float = RIDGE_RISE.get(ws, 4.0)
			for c in chimneys:
				var off := (float(along) - 1.1) * (1.0 if c == 0 else -1.0)
				var cp := Vector3(bcx, top + rise - 2.2, bcz)
				if ridge_z:
					cp.z += off
				else:
					cp.x += off
				_put(root, "Prop_Chimney2", cp, 0.0)
	# --- ґанок: дашок над дверима
	if spec.get("porch", false):
		var dir_p: Array = DIRS[int(door[2])]
		var pcx := (float(door[0]) + 0.5) * CELL - ox + float(dir_p[0])
		var pcz := (float(door[1]) + 0.5) * CELL - oz + float(dir_p[1])
		_put(root, "Roof_Wooden_2x1", Vector3(pcx, 1.75, pcz), float(dir_p[2]))
	# --- навіс над вітринами
	if shop:
		for key: Vector3i in occ:
			if key.z != 0 or occ.has(Vector3i(key.x, key.y + 1, 0)):
				continue
			var pcx2 := (float(key.x) + 0.5) * CELL - ox
			var pcz2 := (float(key.y) + 0.5) * CELL - oz + 1.0
			_put(root, "Roof_Wooden_2x1", Vector3(pcx2, 1.75, pcz2), 0.0)
	# --- балкон
	var balcony: Array = spec.get("balcony", [])
	if balcony.size() == 3:
		var dir_b: Array = DIRS[int(balcony[2])]
		var bx := (float(balcony[0]) + 0.5) * CELL - ox + float(dir_b[0]) * 2.0
		var bz := (float(balcony[1]) + 0.5) * CELL - oz + float(dir_b[1]) * 2.0
		var yaw_b: float = dir_b[2]
		_put(root, "Floor_WoodDark", Vector3(bx, STOREY, bz), yaw_b)
		for rail_yaw in [0.0, 90.0, -90.0]:
			_put(root, "Balcony_Cross_Straight", Vector3(bx, STOREY, bz), yaw_b + float(rail_yaw))
	# --- плющ
	var vines := float(spec.get("vines", 0.0))
	if vines > 0.0:
		for key: Vector3i in occ:
			if key.z != 0 and rng.randf() > 0.3:
				continue
			for d in 4:
				var dir_v: Array = DIRS[d]
				if occ.has(Vector3i(key.x + int(dir_v[0]), key.y + int(dir_v[1]), key.z)):
					continue
				if rng.randf() > vines * 0.35:
					continue
				var vx := (float(key.x) + 0.5) * CELL - ox + float(dir_v[0]) * 1.05 + float(dir_v[1]) * rng.randf_range(-0.6, 0.6)
				var vz := (float(key.y) + 0.5) * CELL - oz + float(dir_v[1]) * 1.05 + float(dir_v[0]) * rng.randf_range(-0.6, 0.6)
				_put(root, ["Prop_Vine1", "Prop_Vine2", "Prop_Vine4"][rng.randi() % 3], Vector3(vx, STOREY * (key.z + 1) - 0.4, vz), float(dir_v[2]))
	# --- дані для зіткнень і розстановки
	var boxes: Array = []
	for b: Dictionary in blocks:
		boxes.append({"cx": (float(b.x) + float(b.w) * 0.5) * CELL - ox, "cz": (float(b.z) + float(b.d) * 0.5) * CELL - oz,
			"hx": float(b.w) * CELL * 0.5 + 0.15, "hz": float(b.d) * CELL * 0.5 + 0.15, "h": STOREY * float(b.f) + 0.8})
	root.set_meta("boxes", boxes)
	return root

## Вершини сітки на кінцях грані (клітинка i, j; бік d).
static func _edge_vertices(i: int, j: int, d: int) -> Array:
	match d:
		0:
			return [Vector2i(i, j + 1), Vector2i(i + 1, j + 1)]
		1:
			return [Vector2i(i + 1, j), Vector2i(i + 1, j + 1)]
		2:
			return [Vector2i(i, j), Vector2i(i + 1, j)]
	return [Vector2i(i, j), Vector2i(i, j + 1)]

static func _wall(root: Node3D, style: String, kind: String, pos: Vector3, yaw: float, rng: RandomNumberGenerator, shutter_chance: float, floor_index: int) -> void:
	var prefix := "Wall_UnevenBrick_" if style == "stone" else "Wall_Plaster_"
	match kind:
		"door":
			_put(root, prefix + "Door_Round", pos, yaw)
			_put(root, "DoorFrame_Round_Brick" if style == "stone" else "DoorFrame_Round_WoodDark", pos, yaw)
			_put(root, "Door_1_Round", pos + Basis(Vector3.UP, deg_to_rad(yaw)) * Vector3(-0.51, 0, 0), yaw)
		"window", "shopwin":
			var round := rng.randf() < 0.5 and kind == "window"
			var thin := kind == "window" and floor_index > 0 and rng.randf() < 0.3
			var shape := "Thin" if thin else "Wide"
			var form := "Round" if (round or thin) else "Flat"
			_put(root, prefix + "Window_%s_%s" % [shape, form], pos, yaw)
			_put(root, "Window_%s_%s1" % [shape, form], pos, yaw)
			if kind == "window" and rng.randf() < shutter_chance:
				var open := rng.randf() < 0.6
				_put(root, "WindowShutters_%s_%s_%s" % [shape, form, "Open" if open else "Closed"], pos, yaw)
		"grid":
			_put(root, "Wall_Plaster_WoodGrid", pos, yaw)
		_:
			_put(root, prefix + "Straight", pos, yaw)

static func _put(root: Node3D, piece: String, pos: Vector3, yaw: float) -> Node3D:
	var path := V + piece + ".gltf"
	var scene: PackedScene = _scene_cache.get(path)
	if scene == null:
		if not ResourceLoader.exists(path):
			push_warning("HouseKit2: немає " + piece)
			return null
		scene = load(path) as PackedScene
		_scene_cache[path] = scene
	var node: Node3D = scene.instantiate()
	root.add_child(node)
	node.position = pos
	node.rotation_degrees.y = yaw
	return node
