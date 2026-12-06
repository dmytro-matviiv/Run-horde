class_name WorldNav
extends RefCounted

## ПОШУК ШЛЯХУ ПО СВІТУ для руху по кліку (як в Albion).
## Сітка прохідності — assets/world/nav.res (її збирає dev_scripts/world/nav_builder.gd): картинка 512×512,
## один байт на метр: 0 вільно, 1 перешкода (будівля, мур, дерево, скеля), 2 круто, 3 край світу.
## Перешкоди вже роздуті на радіус героя, тож шлях по вільних клітинках не чіпає стін.
## Робоча сітка AStarGrid2D будується лише навколо героя й цілі (WINDOW × WINDOW метрів), а не на весь світ:
## так телефону вистачає пам'яті (весь світ — 22 МБ, вікно — 2 МБ).

const PATH := "res://assets/world/nav.res"
const GRID := 512
const HALF := 256.0
const WINDOW := 160
const WINDOW_HALF := 80
## Скільки клітинок запасу лишаємо між краєм вікна й кінцями шляху.
const EDGE_MARGIN := 10
## Далі за цю відстань ціль підтягуємо ближче до героя.
const MAX_SPAN := 120.0
## Живі перешкоди (жителі): радіус, у який не заходимо.
const BLOCKER_RADIUS := 1.0
## Скільки клітинок навколо цілі шукаємо вільну, якщо вона потрапила в стіну.
const GOAL_SEARCH := 12
const FREE := 0

static var _shared: WorldNav

var _cells := PackedByteArray()
var _loaded := false
var _grid := AStarGrid2D.new()
var _win := Rect2i()
## Остання відповідь привела не до самої цілі, а до найближчої досяжної точки.
var last_partial := false
## Скільки мілісекунд зайняла остання перебудова вікна й останній пошук (для проби).
var last_window_ms := 0
var last_search_ms := 0

static func shared() -> WorldNav:
	if _shared == null:
		_shared = WorldNav.new()
		_shared._load()
	return _shared

func _load() -> void:
	var image := load(PATH) as Image
	if image != null and image.get_width() == GRID and image.get_height() == GRID:
		_cells = image.get_data()
		_loaded = true
	else:
		push_warning("WorldNav: немає %s — рух по кліку піде навпростець" % PATH)
	_grid.cell_size = Vector2.ONE
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.region = Rect2i(0, 0, WINDOW, WINDOW)
	_grid.update()

func is_loaded() -> bool:
	return _loaded

# ------------------------------------------------------------------ клітинки

static func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(clampi(floori(x + HALF), 0, GRID - 1), clampi(floori(z + HALF), 0, GRID - 1))

static func centre_of(cell: Vector2i) -> Vector2:
	return Vector2(cell.x + 0.5 - HALF, cell.y + 0.5 - HALF)

func is_free_cell(ix: int, iz: int) -> bool:
	return ix >= 0 and iz >= 0 and ix < GRID and iz < GRID and _cells[iz * GRID + ix] == FREE

func is_free_point(x: float, z: float) -> bool:
	var c := cell_of(x, z)
	return is_free_cell(c.x, c.y)

## Найближча вільна клітинка до точки (x, z); (-1, -1), якщо в радіусі нічого нема.
func nearest_free(point: Vector2, radius: int) -> Vector2i:
	var c := cell_of(point.x, point.y)
	if is_free_cell(c.x, c.y):
		return c
	var best := Vector2i(-1, -1)
	var best_d := INF
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var nx := c.x + dx
			var nz := c.y + dz
			if not is_free_cell(nx, nz):
				continue
			var d := centre_of(Vector2i(nx, nz)).distance_squared_to(point)
			if d < best_d:
				best_d = d
				best = Vector2i(nx, nz)
	return best

## Чи можна стояти в цій точці: усі клітинки, між центрами яких вона лежить, вільні.
func point_clear(x: float, z: float) -> bool:
	var u := x + HALF - 0.5
	var v := z + HALF - 0.5
	var i0 := floori(u)
	var j0 := floori(v)
	var fu := u - i0
	var fv := v - j0
	var lo_u := fu < 0.85
	var hi_u := fu > 0.15
	var lo_v := fv < 0.85
	var hi_v := fv > 0.15
	if lo_u and lo_v and not is_free_cell(i0, j0):
		return false
	if hi_u and lo_v and not is_free_cell(i0 + 1, j0):
		return false
	if lo_u and hi_v and not is_free_cell(i0, j0 + 1):
		return false
	if hi_u and hi_v and not is_free_cell(i0 + 1, j0 + 1):
		return false
	return true

## Чи можна пройти відрізком від a до b, не зачепивши стін і живих перешкод.
## skip — скільки метрів на початку відрізка не перевіряти (герой міг стати впритул до стіни).
func line_clear(a: Vector2, b: Vector2, blockers: PackedVector2Array = PackedVector2Array(), skip: float = 0.0) -> bool:
	var length := a.distance_to(b)
	var steps := maxi(ceili(length / 0.4), 1)
	for i in range(steps + 1):
		var t := float(i) / steps
		if t * length < skip:
			continue
		var p := a.lerp(b, t)
		if not point_clear(p.x, p.y):
			return false
	for blocker in blockers:
		var closest := Geometry2D.get_closest_point_to_segment(blocker, a, b)
		if closest.distance_to(blocker) < BLOCKER_RADIUS - 0.1:
			return false
	return true

# ------------------------------------------------------------------ вікно пошуку

@warning_ignore("integer_division")
func _ensure_window(a: Vector2i, b: Vector2i) -> void:
	var lo := Vector2i(maxi(mini(a.x, b.x) - EDGE_MARGIN, 0), maxi(mini(a.y, b.y) - EDGE_MARGIN, 0))
	var hi := Vector2i(mini(maxi(a.x, b.x) + EDGE_MARGIN, GRID - 1), mini(maxi(a.y, b.y) + EDGE_MARGIN, GRID - 1))
	if _win.size != Vector2i.ZERO and _win.has_point(lo) and _win.has_point(hi):
		return
	var middle := Vector2i((a.x + b.x) / 2, (a.y + b.y) / 2)
	var origin := Vector2i(clampi(middle.x - WINDOW_HALF, 0, GRID - WINDOW), clampi(middle.y - WINDOW_HALF, 0, GRID - WINDOW))
	_build_window(Rect2i(origin, Vector2i(WINDOW, WINDOW)))

func _build_window(rect: Rect2i) -> void:
	var t0 := Time.get_ticks_usec()
	_win = rect
	_grid.fill_solid_region(Rect2i(0, 0, WINDOW, WINDOW), false)
	for z in WINDOW:
		var row := (rect.position.y + z) * GRID + rect.position.x
		for x in WINDOW:
			if _cells[row + x] != FREE:
				_grid.set_point_solid(Vector2i(x, z), true)
	last_window_ms = int((Time.get_ticks_usec() - t0) / 1000.0)

## Тимчасово закриває клітинки навколо живих перешкод (жителів); повертає, що закрито, щоб потім відкрити.
func _apply_blockers(blockers: PackedVector2Array, keep_a: Vector2i, keep_b: Vector2i) -> Array[Vector2i]:
	var changed: Array[Vector2i] = []
	var reach := ceili(BLOCKER_RADIUS) + 1
	for b in blockers:
		var c := cell_of(b.x, b.y)
		for dz in range(-reach, reach + 1):
			for dx in range(-reach, reach + 1):
				var world_cell := Vector2i(c.x + dx, c.y + dz)
				var cell := world_cell - _win.position
				if cell.x < 0 or cell.y < 0 or cell.x >= WINDOW or cell.y >= WINDOW:
					continue
				if cell == keep_a or cell == keep_b:
					continue
				if centre_of(world_cell).distance_to(b) > BLOCKER_RADIUS:
					continue
				if _grid.is_point_solid(cell):
					continue
				_grid.set_point_solid(cell, true)
				changed.append(cell)
	return changed

# ------------------------------------------------------------------ шлях

## Шлях від from до to у світових координатах (без початкової точки). Порожній — дійти нікуди.
## Якщо до цілі не дійти (вона за стіною чи в замкненому дворі), шлях веде до найближчої досяжної
## точки, а last_partial = true. blockers — позиції жителів: їх обходимо.
func find_path(from: Vector3, to: Vector3, blockers: PackedVector2Array = PackedVector2Array()) -> PackedVector3Array:
	var t0 := Time.get_ticks_usec()
	last_partial = false
	var result := PackedVector3Array()
	if not _loaded:
		return result
	var here := Vector2(from.x, from.z)
	var goal := Vector2(to.x, to.z)
	var span := here.distance_to(goal)
	if span > MAX_SPAN:
		goal = here + (goal - here) * (MAX_SPAN / span)
	var start_cell := nearest_free(here, 6)
	var goal_cell := nearest_free(goal, GOAL_SEARCH)
	if start_cell.x < 0 or goal_cell.x < 0:
		return result
	_ensure_window(start_cell, goal_cell)
	var s := start_cell - _win.position
	var g := goal_cell - _win.position
	# Жителі, що стоять впритул до героя, шлях не замикають.
	var near_blockers := PackedVector2Array()
	for b in blockers:
		if b.distance_to(here) > BLOCKER_RADIUS + 0.7:
			near_blockers.append(b)
	var changed := _apply_blockers(near_blockers, s, g)
	var ids := _grid.get_id_path(s, g, true)
	for cell in changed:
		_grid.set_point_solid(cell, false)
	if ids.is_empty():
		last_search_ms = int((Time.get_ticks_usec() - t0) / 1000.0)
		return result
	last_partial = ids[ids.size() - 1] != g
	var raw := PackedVector2Array([here])
	for id in ids:
		raw.append(centre_of(id + _win.position))
	if not last_partial and point_clear(goal.x, goal.y):
		raw[raw.size() - 1] = goal
	var smooth := _smooth(raw, near_blockers)
	var data := WorldData.shared()
	for k in range(1, smooth.size()):
		var p := smooth[k]
		result.append(Vector3(p.x, data.height_at(p.x, p.y), p.y))
	last_search_ms = int((Time.get_ticks_usec() - t0) / 1000.0)
	return result

## Випрямлення: з кожної точки йдемо до найдальшої, видимої без перешкод.
func _smooth(points: PackedVector2Array, blockers: PackedVector2Array) -> PackedVector2Array:
	if points.size() <= 2:
		return points
	var out := PackedVector2Array([points[0]])
	var anchor := 0
	while anchor < points.size() - 1:
		var next := anchor + 1
		var far := mini(points.size() - 1, anchor + 40)
		for j in range(far, anchor, -1):
			if line_clear(points[anchor], points[j], blockers, 0.9 if anchor == 0 else 0.0):
				next = j
				break
		out.append(points[next])
		anchor = next
	return out
