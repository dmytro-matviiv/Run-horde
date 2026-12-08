extends Node

## СІТКА ПРОХІДНОСТІ СВІТУ для руху по кліку (як в Albion). Запускається у ТЕСТОВІЙ копії проєкту
## після будівника світу: читає запечені шматки (assets/world/chunks), бере з них усі форми зіткнень
## (будинки, мури, дерева, скелі, колони), додає круті схили з карти висот і зберігає
## assets/world/nav.res — картинка 512×512, один байт на метр:
##   0 — вільно, 1 — перешкода (будівля, мур, дерево, скеля), 2 — занадто круто, 3 — край світу.
## Перешкоди роздуті на радіус героя із запасом, тож шлях по вільних клітинках не чіпає стін.
## Наприкінці перевіряє, що жителі, портал і місця завдань досяжні від місця появи героя.

const GRID := 512
const HALF := 256.0
const CHUNK := 32.0
const CELLS := 16
const OUT := "res://assets/world/nav.res"
const DEBUG_PNG := "D:/RuneHorde_work/tmp/nav_debug.png"

const HERO_RADIUS := 0.35
const MARGIN := 0.3
## Тангенс найкрутішого схилу, яким ще ходять (герой тримається до 45°).
const SLOPE_MAX := 0.9
## Нижче цього над землею перешкода не рахується (бордюри, дрібне каміння).
const STEP_MAX := 0.25
const HERO_HEIGHT := 1.8
## Герой не виходить за ±247 м (WORLD_LIMIT у open_world.gd), тож останні 10 м світу закриті для шляху.
const EDGE := 10.0
## Шматки міста мають сітку землі 1 м, решта — 2 м (так само, як у world_builder.gd).
const TOWN_CELLS := Rect2i(6, 7, 4, 5)

const FREE := 0
const BLOCK := 1
const STEEP := 2
const BORDER := 3

var _cells := PackedByteArray()
var _data: WorldData
var _shape_counts := {}
var _stamped := 0

func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	_data = WorldData.shared()
	_cells.resize(GRID * GRID)
	_mark_terrain()
	var t1 := Time.get_ticks_msec()
	print("NAV: земля розмічена за %d мс" % (t1 - t0))
	for cz in CELLS:
		for cx in CELLS:
			_read_chunk(Vector2i(cx, cz))
	print("NAV: форми ", _shape_counts, ", штампів ", _stamped, ", за %d мс" % (Time.get_ticks_msec() - t1))
	var blocked := 0
	var steep := 0
	for b in _cells:
		if b == BLOCK:
			blocked += 1
		elif b == STEEP:
			steep += 1
	print("NAV: вільно %d, перешкод %d, круто %d з %d" % [GRID * GRID - blocked - steep, blocked, steep, GRID * GRID])
	var image := Image.create_from_data(GRID, GRID, false, Image.FORMAT_L8, _cells)
	var err := ResourceSaver.save(image, OUT, ResourceSaver.FLAG_COMPRESS)
	print("NAV: збережено ", OUT, " err=", err)
	_check_reach()
	_write_debug()
	get_tree().quit()

# ------------------------------------------------------------------ земля

func _mark_terrain() -> void:
	for iz in GRID:
		for ix in GRID:
			var x := ix + 0.5 - HALF
			var z := iz + 0.5 - HALF
			var value := FREE
			if absf(x) > HALF - EDGE or absf(z) > HALF - EDGE:
				value = BORDER
			elif _steepness(ix, iz) > SLOPE_MAX:
				value = STEEP
			_cells[iz * GRID + ix] = value

## Висота вершини сітки карти висот (вузол із цілими координатами).
func _vertex(ix: int, iz: int) -> float:
	return _data.heights[clampi(iz, 0, 512) * 513 + clampi(ix, 0, 512)]

## Найкрутіший трикутник меша землі під клітинкою (тангенс нахилу). Герой справді чіпляється за меш
## шматка, а він у місті з кроком 1 м, далі — 2 м; тому беремо ті самі трикутники, а не згладжену різницю.
func _steepness(ix: int, iz: int) -> float:
	var step := 1 if TOWN_CELLS.has_point(Vector2i(ix >> 5, iz >> 5)) else 2
	var gx := ix - (ix % step)
	var gz := iz - (iz % step)
	var a := _vertex(gx, gz)
	var b := _vertex(gx + step, gz)
	var c := _vertex(gx, gz + step)
	var d := _vertex(gx + step, gz + step)
	var first := Vector2(b - a, c - a).length()
	var second := Vector2(d - c, d - b).length()
	return maxf(first, second) / float(step)

# ------------------------------------------------------------------ шматки

func _read_chunk(cell: Vector2i) -> void:
	var path := "res://assets/world/chunks/c_%02d_%02d.scn" % [cell.x, cell.y]
	if not ResourceLoader.exists(path):
		return
	var root := (load(path) as PackedScene).instantiate() as Node3D
	var origin := Transform3D(Basis.IDENTITY, Vector3(-HALF + cell.x * CHUNK, 0.0, -HALF + cell.y * CHUNK))
	_walk(root, root, origin)
	root.free()

func _walk(node: Node, root: Node3D, parent_xf: Transform3D) -> void:
	for child in node.get_children():
		var xf := parent_xf
		if child is Node3D:
			xf = parent_xf * (child as Node3D).transform
		if child is StaticBody3D:
			var body := child as StaticBody3D
			if body.name == &"Ground" or body.collision_layer == 0:
				continue
		if child is CollisionShape3D:
			var cs := child as CollisionShape3D
			var body_node := cs.get_parent()
			if body_node is StaticBody3D and (body_node as StaticBody3D).name != &"Ground" and (body_node as StaticBody3D).collision_layer != 0 and not cs.disabled:
				_shape(cs.shape, xf)
		_walk(child, root, xf)

func _shape(shape: Shape3D, xf: Transform3D) -> void:
	if shape == null:
		return
	var kind := shape.get_class()
	_shape_counts[kind] = int(_shape_counts.get(kind, 0)) + 1
	var points := PackedVector3Array()
	if shape is BoxShape3D:
		var half := (shape as BoxShape3D).size * 0.5
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					points.append(xf * Vector3(half.x * sx, half.y * sy, half.z * sz))
	elif shape is CylinderShape3D:
		var cyl := shape as CylinderShape3D
		if absf(xf.basis.y.normalized().y) > 0.98:
			var scale_xz := xf.basis.x.length()
			var scale_y := xf.basis.y.length()
			var centre := xf.origin
			var half_h := cyl.height * 0.5 * scale_y
			_stamp_circle(Vector2(centre.x, centre.z), cyl.radius * scale_xz, centre.y - half_h, centre.y + half_h)
			return
		for k in 12:
			var a := TAU * k / 12.0
			for sy in [-1.0, 1.0]:
				points.append(xf * Vector3(cos(a) * cyl.radius, cyl.height * 0.5 * sy, sin(a) * cyl.radius))
	elif shape is SphereShape3D:
		var ball := shape as SphereShape3D
		var s := xf.basis.x.length()
		_stamp_circle(Vector2(xf.origin.x, xf.origin.z), ball.radius * s, xf.origin.y - ball.radius * s, xf.origin.y + ball.radius * s)
		return
	elif shape is CapsuleShape3D:
		var cap := shape as CapsuleShape3D
		var core := maxf(cap.height * 0.5 - cap.radius, 0.0)
		for k in 12:
			var a := TAU * k / 12.0
			for sy in [-1.0, 1.0]:
				points.append(xf * Vector3(cos(a) * cap.radius, core * sy + cap.radius * sy, sin(a) * cap.radius))
	elif shape is ConvexPolygonShape3D:
		for p: Vector3 in (shape as ConvexPolygonShape3D).points:
			points.append(xf * p)
	elif shape is ConcavePolygonShape3D:
		var faces := (shape as ConcavePolygonShape3D).get_faces()
		for t in range(0, faces.size() - 2, 3):
			var tri := PackedVector3Array([xf * faces[t], xf * faces[t + 1], xf * faces[t + 2]])
			_stamp_points(tri)
		return
	_stamp_points(points)

func _stamp_points(points: PackedVector3Array) -> void:
	if points.is_empty():
		return
	var flat := PackedVector2Array()
	var y0 := INF
	var y1 := -INF
	for p in points:
		flat.append(Vector2(p.x, p.z))
		y0 = minf(y0, p.y)
		y1 = maxf(y1, p.y)
	var hull := Geometry2D.convex_hull(flat)
	if hull.size() >= 2 and hull[0] == hull[hull.size() - 1]:
		hull.remove_at(hull.size() - 1)
	_stamp_polygon(hull, y0, y1)

# ------------------------------------------------------------------ штампи

func _stamp_circle(centre: Vector2, radius: float, y0: float, y1: float) -> void:
	_stamped += 1
	var reach := radius + HERO_RADIUS + MARGIN
	var ix0 := maxi(floori(centre.x - reach + HALF), 0)
	var ix1 := mini(floori(centre.x + reach + HALF), GRID - 1)
	var iz0 := maxi(floori(centre.y - reach + HALF), 0)
	var iz1 := mini(floori(centre.y + reach + HALF), GRID - 1)
	for iz in range(iz0, iz1 + 1):
		for ix in range(ix0, ix1 + 1):
			var c := Vector2(ix + 0.5 - HALF, iz + 0.5 - HALF)
			if c.distance_to(centre) <= reach:
				_block_if_tall(ix, iz, c, y0, y1)

func _stamp_polygon(poly: PackedVector2Array, y0: float, y1: float) -> void:
	if poly.is_empty():
		return
	_stamped += 1
	var reach := HERO_RADIUS + MARGIN
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in poly:
		lo = lo.min(p)
		hi = hi.max(p)
	var ix0 := maxi(floori(lo.x - reach + HALF), 0)
	var ix1 := mini(floori(hi.x + reach + HALF), GRID - 1)
	var iz0 := maxi(floori(lo.y - reach + HALF), 0)
	var iz1 := mini(floori(hi.y + reach + HALF), GRID - 1)
	for iz in range(iz0, iz1 + 1):
		for ix in range(ix0, ix1 + 1):
			if _cells[iz * GRID + ix] == BLOCK:
				continue
			var c := Vector2(ix + 0.5 - HALF, iz + 0.5 - HALF)
			if _distance(c, poly) <= reach:
				_block_if_tall(ix, iz, c, y0, y1)

func _distance(c: Vector2, poly: PackedVector2Array) -> float:
	var n := poly.size()
	if n >= 3 and Geometry2D.is_point_in_polygon(c, poly):
		return 0.0
	if n == 1:
		return c.distance_to(poly[0])
	var best := INF
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		best = minf(best, Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c))
	return best

## Перешкода заважає, лише коли вона вища за дрібний поріг і нижче за голову героя над землею клітинки.
func _block_if_tall(ix: int, iz: int, c: Vector2, y0: float, y1: float) -> void:
	var g := _data.height_at(c.x, c.y)
	if y1 > g + STEP_MAX and y0 < g + HERO_HEIGHT:
		_cells[iz * GRID + ix] = BLOCK

# ------------------------------------------------------------------ перевірка досяжності

func _cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(clampi(floori(x + HALF), 0, GRID - 1), clampi(floori(z + HALF), 0, GRID - 1))

func _nearest_free(cell: Vector2i, radius: int = 8) -> Vector2i:
	if _cells[cell.y * GRID + cell.x] == FREE:
		return cell
	for r in range(1, radius + 1):
		var best := Vector2i(-1, -1)
		var best_d := INF
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				var c := cell + Vector2i(dx, dz)
				if c.x < 0 or c.y < 0 or c.x >= GRID or c.y >= GRID:
					continue
				if _cells[c.y * GRID + c.x] == FREE and float(dx * dx + dz * dz) < best_d:
					best_d = float(dx * dx + dz * dz)
					best = c
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)

var _reach_grid := PackedInt32Array()

@warning_ignore("integer_division")
func _flood(from: Vector2i) -> void:
	_reach_grid.resize(GRID * GRID)
	_reach_grid.fill(0)
	var queue := PackedInt32Array([from.y * GRID + from.x])
	_reach_grid[from.y * GRID + from.x] = 1
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		var x := i % GRID
		var z := i / GRID
		for d in [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [1, -1], [-1, 1], [-1, -1]]:
			var nx: int = x + d[0]
			var nz: int = z + d[1]
			if nx < 0 or nz < 0 or nx >= GRID or nz >= GRID:
				continue
			var j := nz * GRID + nx
			if _reach_grid[j] != 0 or _cells[j] != FREE:
				continue
			# по діагоналі — лише коли обидва сусіди вільні (як у AStarGrid2D «лише без перешкод»)
			if d[0] != 0 and d[1] != 0 and (_cells[z * GRID + nx] != FREE or _cells[nz * GRID + x] != FREE):
				continue
			_reach_grid[j] = 1
			queue.append(j)

func _check_reach() -> void:
	var spawn: Array = WorldLayoutData.DATA.spawn
	var start := _nearest_free(_cell_of(float(spawn[0]), float(spawn[2])))
	print("NAV: старт ", start)
	_flood(start)
	var reached := 0
	for v in _reach_grid:
		reached += v
	print("NAV: досяжних клітинок від старту: ", reached)
	var bad := 0
	var all: Dictionary = WorldNpcs.all()
	for id: StringName in all:
		var at: Vector3 = (all[id] as Dictionary).pos
		bad += _report_point(String(id), at.x, at.z)
	for s: Dictionary in WorldLayoutData.DATA.get("stations", []):
		bad += _report_point("station " + String(s.id), float(s.pos[0]), float(s.pos[2]))
	for gate: Array in [[0.0, 119.0], [0.0, -26.0], [60.0, 62.0], [-60.0, 62.0]]:
		bad += _report_point("gate %s" % str(gate), float(gate[0]), float(gate[1]))
	var pads: Dictionary = WorldLayoutData.DATA.pads
	for id: String in pads:
		var p: Array = pads[id]
		bad += _report_point("pad " + id, float(p[0]), float(p[2]))
	var portal: Array = WorldLayoutData.DATA.portal
	bad += _report_point("portal", float(portal[0]), float(portal[2]) + 5.5)
	print("NAV: недосяжних важливих точок: ", bad)

## Точка (житель, місце, портал) досяжна, якщо від старту можна дійти до вільної клітинки в радіусі 3 м від неї.
func _report_point(label: String, x: float, z: float) -> int:
	var centre := _cell_of(x, z)
	var has_free := false
	for dz in range(-3, 4):
		for dx in range(-3, 4):
			if Vector2(dx, dz).length() > 3.2:
				continue
			var c := centre + Vector2i(dx, dz)
			if c.x < 0 or c.y < 0 or c.x >= GRID or c.y >= GRID:
				continue
			if _cells[c.y * GRID + c.x] == FREE:
				has_free = true
				if _reach_grid[c.y * GRID + c.x] != 0:
					return 0
	if not has_free:
		print("NAV: !! %s (%.1f, %.1f): поруч нема вільних клітинок" % [label, x, z])
	else:
		print("NAV: !! %s (%.1f, %.1f): недосяжна від старту" % [label, x, z])
	return 1

# ------------------------------------------------------------------ картинка для очей

func _write_debug() -> void:
	var zoom := 2
	var image := Image.create(GRID * zoom, GRID * zoom, false, Image.FORMAT_RGB8)
	for iz in GRID:
		for ix in GRID:
			var color := Color(0.16, 0.3, 0.16)
			match _cells[iz * GRID + ix]:
				BLOCK:
					color = Color(0.85, 0.2, 0.15)
				STEEP:
					color = Color(0.95, 0.65, 0.15)
				BORDER:
					color = Color(0.4, 0.4, 0.45)
			if _cells[iz * GRID + ix] == FREE and _reach_grid.size() > 0 and _reach_grid[iz * GRID + ix] == 0:
				color = Color(0.2, 0.25, 0.55)
			for sz in zoom:
				for sx in zoom:
					image.set_pixel(ix * zoom + sx, iz * zoom + sz, color)
	var all: Dictionary = WorldNpcs.all()
	for id: StringName in all:
		var at: Vector3 = (all[id] as Dictionary).pos
		_dot(image, at.x, at.z, zoom, Color.WHITE)
	var spawn: Array = WorldLayoutData.DATA.spawn
	_dot(image, float(spawn[0]), float(spawn[2]), zoom, Color(0.2, 1.0, 1.0))
	DirAccess.make_dir_recursive_absolute(DEBUG_PNG.get_base_dir())
	image.save_png(DEBUG_PNG)
	print("NAV: картинка ", DEBUG_PNG)

func _dot(image: Image, x: float, z: float, zoom: int, color: Color) -> void:
	var cx := int((x + HALF) * zoom)
	var cy := int((z + HALF) * zoom)
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var px := cx + dx
			var py := cy + dy
			if px >= 0 and py >= 0 and px < image.get_width() and py < image.get_height():
				image.set_pixel(px, py, color)
