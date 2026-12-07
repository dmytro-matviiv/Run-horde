extends RefCounted

## ТОЧКИ ІНТЕРЕСУ ВІДКРИТОГО СВІТУ: споруди й реквізит на майданчиках завдань.
## Ферма з полями, млин, загін, маєток, перехрестя, хатини мисливця й друїда, лігво,
## табори орків, розбійників і перевалу, штольня, цвинтар, хатина відьми, форпост.
## Усе стоїть там, де його використовують (колодязь у дворі, вогнище посеред табору,
## двері хат дивляться на стежку); колайдер є лише в речей, що справді стоять на шляху.
## Центри майданчиків лишаємо вільними: там оживають вороги табору (кільце ≈1.4–3.2 м).

const TEX := "res://assets/textures/world/"
const PR := "res://assets/models/haven/props/"
const FM := "res://assets/models/haven/farm/"
const KC := "res://assets/models/haven/castle/"
const VG := "res://assets/models/haven/village/"
const GY := "res://assets/models/graveyard/"
const EN := "res://assets/models/environment/"
const NT := "res://assets/models/haven/nature/"
const FR := "res://assets/models/haven/forest/"
const VL := "res://assets/models/village/"
const HouseKitScript = preload("res://dev_scripts/town/house_kit.gd")
const GeoLib = preload("res://dev_scripts/world/geo_lib.gd")
const BakeLib = preload("res://dev_scripts/world/bake_lib.gd")

var t                      # TownPhase
var geo
var m: Dictionary
var rng := RandomNumberGenerator.new()

func _init(phase) -> void:
	t = phase
	geo = phase.geo
	m = phase.m
	rng.seed = 90210
	_materials()

func _materials() -> void:
	m.wood_dark = geo.material("wood_dark", TEX + "wood_paint.png", Color(0.56, 0.44, 0.34), Vector2(1.6, 0.8))
	m.hide = geo.material("hide", "", Color(0.7, 0.56, 0.4))
	m.hide_dark = geo.material("hide_dark", "", Color(0.42, 0.32, 0.24))
	m.cloth_red = geo.material("cloth_red", "", Color(0.64, 0.15, 0.12))
	m.cloth_blue = geo.material("cloth_blue", "", Color(0.2, 0.3, 0.56))
	m.cloth_green = geo.material("cloth_green", "", Color(0.26, 0.46, 0.26))
	m.cloth_black = geo.material("cloth_black", "", Color(0.13, 0.11, 0.13))
	m.cloth_white = geo.material("cloth_white", "", Color(0.88, 0.85, 0.76))
	m.straw = geo.material("straw", "", Color(0.84, 0.7, 0.36))
	m.dark = geo.material("dark", "", Color(0.05, 0.04, 0.04))
	m.wheat = geo.material("wheat", "", Color(0.86, 0.7, 0.28))
	m.cabbage = geo.material("cabbage", "", Color(0.4, 0.64, 0.3))
	m.greens = geo.material("greens", "", Color(0.3, 0.55, 0.24))
	m.pumpkin = geo.material("pumpkin", "", Color(0.92, 0.5, 0.14))
	m.bone = geo.material("bone", "", Color(0.88, 0.84, 0.72))
	m.menhir = geo.material("menhir", TEX + "rock.png", Color(0.84, 0.86, 0.9), Vector2(2.2, 2.2))
	m.hedge = geo.material("hedge", "", Color(0.22, 0.42, 0.2))
	m.dirt = geo.material("dirt_poi", "", Color(0.38, 0.28, 0.2))
	m.rune = geo.material("rune", "", Color(0.45, 0.85, 1.0), Vector2(1, 1), 1.8)
	m.ember = geo.material("ember", "", Color(1.0, 0.5, 0.15), Vector2(1, 1), 1.6)

func build() -> void:
	_farm()
	_windmill()
	_pen()
	_crossroads()
	_manor()
	_hunter()
	_glade()
	_den()
	_orc_camp()
	_mine_gate()
	_graveyard()
	_witch()
	_bandit_camp()
	_pass_fort()
	_outpost()

# ------------------------------------------------------------------ допоміжне

func g(x: float, z: float) -> float:
	return t.ground(x, z)

func yaw_to(from: Vector2, to: Vector2) -> float:
	return rad_to_deg(atan2(to.x - from.x, to.y - from.y))

func put(model: String, x: float, z: float, yaw_deg: float = 0.0, scale: float = 1.0, collide: String = "none", extra: Dictionary = {}) -> Dictionary:
	var opts := extra.duplicate()
	opts["collide"] = collide
	var path := model
	if not model.begins_with("res://"):
		path = PR + model + ".gltf"
	return t.prop(path, x, z, deg_to_rad(yaw_deg), scale, opts)

func on_top(model: String, x: float, z: float, top_y: float, yaw_deg: float = 0.0, scale: float = 1.0) -> void:
	var path := model
	if not model.begins_with("res://"):
		path = PR + model + ".gltf"
	t.prop(path, x, z, deg_to_rad(yaw_deg), scale, {"y": top_y})

func occupy(x: float, z: float, r: float) -> void:
	t.occupied_circles.append([Vector2(x, z), r])

## Найнижча й найвища земля під прямокутником (поворот yaw): для плінтуса й вирівнювання.
func foot_range(x: float, z: float, hw: float, hd: float, yaw: float) -> Vector2:
	var lo := 1e9
	var hi := -1e9
	var b := Basis(Vector3.UP, yaw)
	for p: Vector2 in [Vector2(0, 0), Vector2(-hw, -hd), Vector2(hw, -hd), Vector2(hw, hd), Vector2(-hw, hd)]:
		var w := b * Vector3(p.x, 0.0, p.y)
		var y := g(x + w.x, z + w.z)
		lo = minf(lo, y)
		hi = maxf(hi, y)
	return Vector2(lo, hi)

## Будинок із набору Medieval Village: як у місті, але з кам'яним плінтусом на нерівній землі.
func house(x: float, z: float, yaw_deg: float, spec: Dictionary, label: String) -> void:
	var s := spec.duplicate()
	s["name"] = label
	s["light_corners"] = true
	if not s.has("shutter_chance"):
		s["shutter_chance"] = 0.45
	var yaw := deg_to_rad(yaw_deg)
	var hw := float(s.w)
	var hd := float(s.d)
	var span := foot_range(x, z, hw, hd, yaw)
	var y: float = span.y
	var node: Node3D = HouseKitScript.build(s)
	node.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))
	var cell: Vector2i = t.host.cell_of_xz(x, z)
	t.bake.add_node(node, cell, GeoLib.origin_of(cell), BakeLib.ERROR_HOUSE, true)
	node.free()
	if y - span.x > 0.12:
		var depth := y - span.x + 0.4
		geo.box(m.stone, Vector3(x, y - depth * 0.5 + 0.05, z), Vector3(hw * 2.0 + 0.2, depth, hd * 2.0 + 0.2), yaw)
	var size := Vector3(hw * 2.0 + 0.3, 3.0 * int(s.floors) + 0.8, hd * 2.0 + 0.3)
	geo.add_box_shape(Vector3(x, y + size.y * 0.5, z), size, yaw)
	t.house_boxes.append([Vector2(x, z), Vector2(size.x * 0.5, size.z * 0.5), yaw, label])

## Паркан уздовж ламаної з готових секцій (seg — довжина секції в метрах із урахуванням масштабу).
func fence(points: Array, model: String, seg: float, scale: float, closed: bool = false, collide: bool = false, dy: float = -0.05) -> void:
	var n := points.size()
	var last := n if closed else n - 1
	for i in last:
		var a: Vector2 = points[i]
		var b: Vector2 = points[(i + 1) % n]
		var length := a.distance_to(b)
		if length < 0.2:
			continue
		var count := maxi(1, int(ceil(length / seg - 0.05)))
		var step := length / count
		var dir := (b - a) / length
		var yaw := rad_to_deg(atan2(-dir.y, dir.x))
		for k in count:
			var p := a + dir * (k + 0.5) * step
			put(model, p.x, p.y, yaw, scale, "box" if collide else "none", {"center": true, "dy": dy, "shrink": 0.98})

## Частокіл із загострених паль уздовж ламаної; висота h. Колайдер — брус уздовж кожного відрізка.
func palisade(points: Array, h: float, closed: bool = false, collide: bool = true) -> void:
	var n := points.size()
	var last := n if closed else n - 1
	for i in last:
		var a: Vector2 = points[i]
		var b: Vector2 = points[(i + 1) % n]
		var length := a.distance_to(b)
		if length < 0.3:
			continue
		var dir := (b - a) / length
		var yaw := atan2(-dir.y, dir.x)
		var count := maxi(1, int(round(length / 0.42)))
		var step := length / count
		for k in count:
			var p := a + dir * (k + 0.5) * step
			var gy := g(p.x, p.y)
			var hh := h + rng.randf_range(-0.35, 0.3)
			geo.cylinder(m.wood_dark, Vector3(p.x, gy - 0.15, p.y), 0.19, 0.17, hh + 0.15, 5, rng.randf() * TAU, false)
			geo.cylinder(m.wood_dark, Vector3(p.x, gy + hh, p.y), 0.17, 0.02, 0.55, 5, 0.0, false)
		var mid := (a + b) * 0.5
		var gm := g(mid.x, mid.y)
		for ry: float in [0.7, h - 0.5]:
			geo.box(m.hide_dark, Vector3(mid.x, gm + ry, mid.y), Vector3(length, 0.1, 0.5), yaw)
		if collide:
			geo.add_box_shape(Vector3(mid.x, gm + h * 0.5, mid.y), Vector3(length, h, 0.5), yaw)
		occupy(mid.x, mid.y, length * 0.5 + 0.5)

## Двосхилий намет (шкіри): w — ширина, l — довжина, h — висота гребеня; вхід дивиться на +Z (yaw_deg).
func tent(x: float, z: float, yaw_deg: float, w: float = 3.4, l: float = 4.2, h: float = 2.3, mat: Dictionary = {}) -> void:
	var mt: Dictionary = mat if not mat.is_empty() else m.hide
	var yaw := deg_to_rad(yaw_deg)
	var b := Basis(Vector3.UP, yaw)
	var hw := w * 0.5
	var hl := l * 0.5
	var gy: float = foot_range(x, z, hw, hl, yaw).y
	var c := Vector3(x, gy, z)
	var pa := c + b * Vector3(-hw, -0.1, -hl)
	var pb := c + b * Vector3(hw, -0.1, -hl)
	var pc := c + b * Vector3(hw, -0.1, hl)
	var pd := c + b * Vector3(-hw, -0.1, hl)
	var rb := c + b * Vector3(0, h, -hl)
	var rf := c + b * Vector3(0, h, hl)
	var inside := c + Vector3(0, h * 0.35, 0)
	geo.quad(mt, pa, rb, rf, pd, inside)
	geo.quad(mt, pb, rb, rf, pc, inside)
	geo.tri(mt, pa, pb, rb, inside)
	geo.tri(mt, pd, pc, rf, inside)
	# вхід — темний трикутник трохи попереду
	var dl := c + b * Vector3(-hw * 0.36, 0.0, hl + 0.03)
	var dr := c + b * Vector3(hw * 0.36, 0.0, hl + 0.03)
	var da := c + b * Vector3(0, h * 0.62, hl + 0.03)
	geo.tri(m.dark, dl, dr, da, inside)
	# жердина гребеня виступає
	geo.box(m.wood_dark, c + b * Vector3(0, h + 0.1, hl + 0.25), Vector3(0.1, 0.1, 0.7), yaw)
	geo.add_convex_shape([pa, pb, pc, pd, rb, rf])
	occupy(x, z, maxf(w, l) * 0.55)

## Круглий намет-юрта (конус): r — радіус основи, h — висота; вхід на +Z.
func yurt(x: float, z: float, yaw_deg: float, r: float = 2.3, h: float = 3.0, mat: Dictionary = {}) -> void:
	var mt: Dictionary = mat if not mat.is_empty() else m.hide
	var yaw := deg_to_rad(yaw_deg)
	var gy: float = foot_range(x, z, r * 0.7, r * 0.7, yaw).y
	geo.cylinder(mt, Vector3(x, gy - 0.1, z), r, 0.14, h + 0.1, 8, yaw, true)
	var b := Basis(Vector3.UP, yaw)
	var front := Vector3(x, gy, z) + b * Vector3(0, 0, r * 0.92)
	var door_w := 0.9
	var d0 := front + b * Vector3(-door_w * 0.5, 0.0, 0.0)
	var d1 := front + b * Vector3(door_w * 0.5, 0.0, 0.0)
	var d2 := front + b * Vector3(door_w * 0.5, 1.7, -0.45)
	var d3 := front + b * Vector3(-door_w * 0.5, 1.7, -0.45)
	geo.quad(m.dark, d0, d1, d2, d3, Vector3(x, gy + 1.0, z))
	geo.box(m.wood_dark, Vector3(x, gy + h + 0.4, z), Vector3(0.1, 0.9, 0.1))
	var pts: Array = []
	for k in 8:
		var a := yaw + TAU * k / 8.0
		pts.append(Vector3(x + sin(a) * r, gy, z + cos(a) * r))
	pts.append(Vector3(x, gy + h, z))
	geo.add_convex_shape(pts)
	occupy(x, z, r + 0.3)

func haystack(x: float, z: float, r: float = 1.3, h: float = 2.0) -> void:
	var gy := g(x, z)
	geo.cylinder(m.straw, Vector3(x, gy - 0.05, z), r, r * 0.97, h * 0.55, 10, rng.randf() * TAU, false)
	geo.cylinder(m.straw, Vector3(x, gy + h * 0.55 - 0.05, z), r * 0.97, 0.08, h * 0.45, 10, rng.randf() * TAU, false)
	geo.add_cylinder_shape(Vector3(x, gy, z), r * 0.92, h * 0.9)
	occupy(x, z, r + 0.2)

## Тюк сіна (прямокутний).
func hay_bale(x: float, z: float, yaw_deg: float = 0.0, y_add: float = 0.0, collide: bool = true) -> void:
	var gy := g(x, z) + y_add
	var c := Vector3(x, gy + 0.3, z)
	geo.box(m.straw, c, Vector3(1.0, 0.6, 0.6), deg_to_rad(yaw_deg))
	if collide:
		geo.add_box_shape(c, Vector3(1.0, 0.6, 0.6), deg_to_rad(yaw_deg))

## Стос колод (піраміда): довга вісь уздовж yaw.
func log_pile(x: float, z: float, yaw_deg: float, rows: int = 3, length: float = 1.5) -> void:
	var yaw := deg_to_rad(yaw_deg)
	var b := Basis(Vector3.UP, yaw)
	var gy := g(x, z)
	for row in rows:
		var count := rows - row
		for k in count:
			var off := (k - (count - 1) * 0.5) * 0.34
			var p := Vector3(x, gy, z) + b * Vector3(off, 0.16 + row * 0.29, 0.0)
			geo.box(m.wood_dark, p, Vector3(0.3, 0.28, length), yaw)
	geo.add_box_shape(Vector3(x, gy + rows * 0.15, z), Vector3(rows * 0.34 + 0.1, rows * 0.3, length), yaw)
	occupy(x, z, length * 0.5 + 0.3)

func campfire(x: float, z: float, seats: int = 3, seat_radius: float = 2.3, seat_start_deg: float = 0.0) -> void:
	var gy := g(x, z)
	for k in 8:
		var a := TAU * k / 8.0
		geo.box(m.stone, Vector3(x + sin(a) * 0.62, gy + 0.11, z + cos(a) * 0.62), Vector3(0.34, 0.22, 0.3), a)
	geo.disc_up(m.coal, Vector3(x, gy + 0.1, z), 0.46, 10)
	geo.box(m.wood_dark, Vector3(x - 0.12, gy + 0.18, z + 0.08), Vector3(0.9, 0.16, 0.16), 0.6)
	geo.box(m.wood_dark, Vector3(x + 0.1, gy + 0.2, z - 0.06), Vector3(0.9, 0.16, 0.16), -0.7)
	t.add_fx("fire_big", Vector3(x, gy + 0.3, z))
	geo.add_cylinder_shape(Vector3(x, gy, z), 0.7, 0.3)
	for k in seats:
		var a := deg_to_rad(seat_start_deg) + TAU * k / float(maxi(seats, 1))
		var px := x + sin(a) * seat_radius
		var pz := z + cos(a) * seat_radius
		put("Bench", px, pz, rad_to_deg(a) + 180.0, 0.8, "box", {"shrink": 0.85})
	occupy(x, z, seat_radius + 0.8)

func torch(x: float, z: float, h: float = 2.2) -> void:
	var gy := g(x, z)
	geo.box(m.wood_dark, Vector3(x, gy + h * 0.5, z), Vector3(0.12, h, 0.12))
	geo.box(m.iron, Vector3(x, gy + h + 0.03, z), Vector3(0.34, 0.08, 0.34))
	geo.box(m.iron, Vector3(x, gy + h + 0.14, z), Vector3(0.26, 0.2, 0.26))
	t.add_fx("fire", Vector3(x, gy + h + 0.3, z))
	geo.add_cylinder_shape(Vector3(x, gy, z), 0.1, h)

func lamp_post(x: float, z: float, h: float = 2.7) -> void:
	var gy := g(x, z)
	geo.box(m.wood, Vector3(x, gy + h * 0.5, z), Vector3(0.16, h, 0.16))
	geo.box(m.iron, Vector3(x, gy + 0.2, z), Vector3(0.28, 0.4, 0.28))
	geo.box(m.iron, Vector3(x, gy + h + 0.02, z), Vector3(0.5, 0.06, 0.5))
	geo.box(m.lantern, Vector3(x, gy + h - 0.28, z), Vector3(0.28, 0.4, 0.28))
	geo.box(m.iron, Vector3(x, gy + h + 0.2, z), Vector3(0.38, 0.12, 0.38))
	geo.add_cylinder_shape(Vector3(x, gy, z), 0.14, h)

## Стяг на жерді: полотнище (mat_key) висить із поперечки; yaw — куди дивиться площина полотна.
func banner(x: float, z: float, yaw_deg: float, h: float = 4.0, mat_key: String = "cloth_red", w: float = 0.9, drop: float = 1.7) -> void:
	var gy := g(x, z)
	var yaw := deg_to_rad(yaw_deg)
	geo.box(m.wood_dark, Vector3(x, gy + h * 0.5, z), Vector3(0.14, h, 0.14))
	geo.box(m.wood_dark, Vector3(x, gy + h - 0.1, z), Vector3(w + 0.3, 0.09, 0.09), yaw)
	geo.box(m[mat_key], Vector3(x, gy + h - 0.15 - drop * 0.5, z), Vector3(w, drop, 0.04), yaw)
	geo.add_cylinder_shape(Vector3(x, gy, z), 0.12, h)

func signpost(x: float, z: float, boards: Array, h: float = 2.7) -> void:
	# boards: [[кут у градусах (куди вказує стрілка; 0 — на південь), висота від землі], ...]
	var gy := g(x, z)
	geo.box(m.wood_dark, Vector3(x, gy + h * 0.5, z), Vector3(0.18, h, 0.18))
	geo.add_cylinder_shape(Vector3(x, gy, z), 0.16, h)
	for board: Array in boards:
		var a := deg_to_rad(float(board[0]))
		var y := gy + float(board[1])
		var dir := Vector3(sin(a), 0.0, cos(a))
		var center := Vector3(x, y, z) + dir * 0.62
		geo.box(m.wood, center, Vector3(0.1, 0.3, 1.25), a)
	occupy(x, z, 1.2)

func scarecrow(x: float, z: float, yaw_deg: float = 0.0) -> void:
	var gy := g(x, z)
	var yaw := deg_to_rad(yaw_deg)
	geo.box(m.wood_dark, Vector3(x, gy + 1.05, z), Vector3(0.11, 2.1, 0.11))
	geo.box(m.wood_dark, Vector3(x, gy + 1.55, z), Vector3(1.5, 0.09, 0.09), yaw)
	geo.box(m.cloth_blue, Vector3(x, gy + 1.3, z), Vector3(0.62, 0.7, 0.3), yaw)
	geo.box(m.cloth_blue, Vector3(x, gy + 1.5, z), Vector3(1.3, 0.22, 0.22), yaw)
	geo.cylinder(m.straw, Vector3(x, gy + 1.62, z), 0.2, 0.16, 0.34, 6)
	geo.cylinder(m.hide_dark, Vector3(x, gy + 1.9, z), 0.36, 0.04, 0.3, 6)
	geo.box(m.straw, Vector3(x + sin(yaw) * 0.05, gy + 0.98, z), Vector3(0.08, 0.34, 0.08))
	geo.add_cylinder_shape(Vector3(x, gy, z), 0.15, 2.1)

## Вертикальний моноліт (менгір): конус зі зрізаною верхівкою.
func menhir(x: float, z: float, h: float, r: float = 0.55, yaw_deg: float = 0.0) -> void:
	var gy := g(x, z)
	var yaw := deg_to_rad(yaw_deg)
	geo.cylinder(m.menhir, Vector3(x, gy - 0.3, z), r, r * 0.62, h + 0.3, 5, yaw, false)
	geo.cylinder(m.menhir, Vector3(x, gy + h, z), r * 0.62, 0.05, r * 0.5, 5, yaw + 0.3, false)
	geo.add_cylinder_shape(Vector3(x, gy, z), r * 0.8, h)
	occupy(x, z, r + 0.5)

## Рядки культури на полі (призми): along_x — рядки йдуть уздовж осі X.
func crop_field(x0: float, z0: float, x1: float, z1: float, along_x: bool, mat_key: String, row_gap: float = 1.15, height: float = 0.5, width: float = 0.7) -> void:
	var mat: Dictionary = m[mat_key]
	var inner0 := Vector2(x0 + 0.8, z0 + 0.8)
	var inner1 := Vector2(x1 - 0.8, z1 - 0.8)
	var rows_span: float = (inner1.y - inner0.y) if along_x else (inner1.x - inner0.x)
	var run_span: float = (inner1.x - inner0.x) if along_x else (inner1.y - inner0.y)
	var rows := int(floor(rows_span / row_gap)) + 1
	var sections := maxi(1, int(ceil(run_span / 3.2)))
	for r in rows:
		var offset := r * row_gap
		for s in sections:
			var t0 := run_span * s / float(sections)
			var t1 := run_span * (s + 1) / float(sections) - 0.12
			var a: Vector3
			var b: Vector3
			if along_x:
				a = Vector3(inner0.x + t0, 0.0, inner0.y + offset)
				b = Vector3(inner0.x + t1, 0.0, inner0.y + offset)
			else:
				a = Vector3(inner0.x + offset, 0.0, inner0.y + t0)
				b = Vector3(inner0.x + offset, 0.0, inner0.y + t1)
			var h := height * rng.randf_range(0.8, 1.15)
			_prism(mat, a, b, width, h)

func _prism(mat: Dictionary, a: Vector3, b: Vector3, width: float, h: float) -> void:
	a.y = g(a.x, a.z) - 0.04
	b.y = g(b.x, b.z) - 0.04
	var along := (b - a)
	along.y = 0.0
	var dir := along.normalized()
	var side := Vector3(-dir.z, 0.0, dir.x) * width * 0.5
	var al := a - side
	var ar := a + side
	var bl := b - side
	var br := b + side
	var ta := a + Vector3(0, h, 0)
	var tb := b + Vector3(0, h, 0)
	var inside := (a + b) * 0.5 + Vector3(0, h * 0.3, 0)
	geo.quad(mat, al, ta, tb, bl, inside)
	geo.quad(mat, ar, ta, tb, br, inside)
	geo.tri(mat, al, ar, ta, inside)
	geo.tri(mat, bl, br, tb, inside)

# ------------------------------------------------------------------ ферма Гната

func _farm() -> void:
	# житловий будинок: двері на схід, у двір до колодязя
	house(-110.5, 100.0, 90.0, {"w": 3, "d": 2, "floors": 2, "base": "plaster", "upper": "plaster", "door": 1,
		"chimney": true, "windows": "few", "seed": 31}, "farmhouse")
	# комора: ворота дивляться у двір (на захід); силос біля неї
	put(FM + "Barn.fbx", -92.0, 107.5, -90.0, 1.0, "box", {"center": true, "shrink": 0.95})
	put(FM + "Silo.fbx", -90.5, 100.0, 0.0, 1.0, "cyl", {"center": true})
	# колодязь посеред двору — поруч із Гнатом
	put(FM + "Well.fbx", -101.8, 101.8, 0.0, 1.0, "cyl", {"center": true})
	# курник із вигулом: рампа дивиться на північ, у загін
	put(FM + "ChickenCoop.fbx", -101.0, 110.9, 180.0, 1.0, "box", {"center": true})
	fence([Vector2(-103.6, 109.4), Vector2(-103.6, 105.6), Vector2(-98.4, 105.6), Vector2(-98.4, 109.4)], FM + "Fence.fbx", 4.4, 0.75, false, true)
	# віз, діжки й ящики біля воріт комори
	put(VL + "cart.glb", -94.5, 114.6, 28.0, 2.6, "box", {"center": true, "shrink": 0.8})
	put("Barrel", -97.6, 104.4, 0.0, 1.0, "cyl")
	put("Barrel", -97.6, 105.5, 0.0, 1.0, "cyl")
	put("Crate_Wooden", -97.5, 110.6, 20.0, 1.0, "box")
	put("FarmCrate_Carrot", -97.4, 108.4, 90.0, 1.0, "box", {"center": true})
	put("Bucket_Wooden_1", -100.2, 103.9, 0.0)
	# стоги й тюки на схід від комори
	haystack(-84.6, 103.0, 1.35, 2.1)
	haystack(-85.4, 107.2, 1.15, 1.8)
	hay_bale(-87.2, 112.4, 15.0)
	hay_bale(-87.4, 113.0, 15.0, 0.6)
	# дрова й колода для рубання біля будинку
	log_pile(-108.0, 95.4, 0.0, 4, 1.6)
	put(KC + "tree-trunk.glb", -105.6, 95.6, 0.0, 1.6, "cyl")
	put("Axe_Bronze", -105.55, 95.55, 40.0, 1.0, "none", {"dy": 0.62})
	# лава під вікном і діжка для дощівки
	put("Bench", -108.0, 105.4, 90.0, 1.0, "box", {"center": true})
	# пугала на полях
	scarecrow(-115.0, 81.0, 20.0)
	scarecrow(-120.0, 114.0, -30.0)
	scarecrow(-88.0, 124.0, 10.0)
	# поля: пшениця, капуста, гарбузи
	crop_field(-122.0, 72.0, -108.0, 90.0, true, "wheat", 1.15, 0.75)
	crop_field(-127.0, 104.0, -114.0, 124.0, false, "cabbage", 1.15, 0.42)
	crop_field(-98.0, 116.0, -78.0, 132.0, true, "wheat", 1.15, 0.75)
	crop_field(-84.0, 70.0, -70.0, 86.0, false, "greens", 1.15, 0.5)
	# вказівник біля повороту дороги
	signpost(-93.2, 91.0, [[90.0, 2.4], [-75.0, 2.05]])

func _windmill() -> void:
	# вітряк: крила дивляться на південний захід, до полів; двері збоку, де стоїть мірошник
	put(FM + "TowerWindmill.fbx", -80.0, 112.0, -45.0, 1.0, "cyl", {"center": true, "shrink": 0.5})
	# мішки з борошном, діжки й ящики біля мірошника
	put("Bag", -76.4, 113.2, 20.0)
	put("Bag", -75.9, 112.6, 80.0)
	put("Bag", -76.6, 111.9, -40.0)
	put("Barrel", -75.2, 114.6, 0.0, 1.0, "cyl")
	put("Crate_Wooden", -78.4, 117.6, 25.0, 1.0, "box")
	put(VL + "cart.glb", -73.4, 108.6, -60.0, 2.6, "box", {"center": true, "shrink": 0.8})
	haystack(-83.6, 119.4, 1.1, 1.7)

# ------------------------------------------------------------------ загін пастуха

func _pen() -> void:
	# огорожа 16×11 м, ворота (відкриті) із західного боку; пастух стоїть усередині
	var pts := [Vector2(-56.0, 131.0), Vector2(-56.0, 128.0), Vector2(-40.0, 128.0), Vector2(-40.0, 139.5),
		Vector2(-56.0, 139.5), Vector2(-56.0, 135.5)]
	fence(pts, FM + "Fence.fbx", 4.4, 0.75, false, true)
	# хатина пастуха: двері на схід, до загону
	house(-62.5, 133.0, 90.0, {"w": 2, "d": 2, "floors": 1, "base": "plaster", "door": 0, "chimney": true,
		"windows": "few", "seed": 7}, "shepherd_hut")
	# сінник і годівниця на краю загону
	put(FM + "SmallBarn.fbx", -47.0, 146.0, 0.0, 1.0, "box", {"center": true, "shrink": 0.95})
	haystack(-53.0, 144.4, 1.2, 1.9)
	hay_bale(-42.5, 142.5, 0.0)
	hay_bale(-42.4, 143.2, 0.0)
	put("Barrel", -57.6, 137.6, 0.0, 1.0, "cyl")
	put("Bucket_Wooden_1", -58.4, 130.0, 0.0)
	# лавка біля рогу хатини, а не посеред проходу до воріт
	put("Bench", -59.8, 136.3, 90.0, 0.9, "box", {"center": true, "shrink": 0.85})

# ------------------------------------------------------------------ перехрестя

func _crossroads() -> void:
	# вказівник у куті між дорогами: на місто (захід), на маєток (схід), на каменярню (північ-схід)
	signpost(71.2, 55.6, [[-90.0, 2.5], [90.0, 2.15], [20.0, 1.8]])
	# ліхтарі й лава
	lamp_post(79.0, 55.2)
	lamp_post(72.6, 62.8)
	put("Bench", 80.6, 63.4, 15.0, 1.0, "box", {"center": true, "shrink": 0.9})
	# придорожній камінь
	menhir(78.4, 61.8, 0.9, 0.42, 20.0)
	# розбитий віз із розсипаними речами (тут розбійники чекали на обозі: скринька — з тієї засідки)
	put(VG + "Prop_Wagon.gltf", 67.5, 66.0, 35.0, 1.0, "box", {"center": true, "shrink": 0.85})
	put("Crate_Wooden", 70.4, 64.9, 10.0, 1.0, "box")
	put("Crate_Wooden", 70.0, 68.4, 55.0, 1.0, "box")
	put("Barrel", 71.6, 67.2, 0.0, 1.0, "cyl")
	put("Bag", 72.4, 65.4, 30.0)
	put("Bag", 65.0, 63.8, 100.0)

# ------------------------------------------------------------------ маєток Ярослава

func _manor() -> void:
	# головний будинок: фасад на захід, до кінця дороги; двері на рівні дороги
	house(125.0, 52.0, -90.0, {"w": 4, "d": 3, "floors": 3, "base": "brick", "upper": "plaster", "door": 1,
		"chimney": true, "balcony": true, "windows": "many", "seed": 5}, "manor")
	# крила: слуги на півночі, конюшня-комора на півдні
	house(125.5, 40.5, -90.0, {"w": 2, "d": 2, "floors": 2, "base": "brick", "upper": "plaster", "door": 0,
		"chimney": true, "windows": "few", "seed": 8}, "manor_north")
	house(125.5, 64.5, -90.0, {"w": 2, "d": 2, "floors": 2, "base": "brick", "upper": "plaster", "door": 0,
		"windows": "few", "seed": 9}, "manor_south")
	# ворота: кам'яні стовпи й коротке крило муру з кожного боку (відкрито: дорога вільна)
	for sz: float in [-3.4, 3.4]:
		var px := 100.0
		var pz := 54.0 + sz
		var gy := g(px, pz)
		geo.box(m.stone, Vector3(px, gy + 1.3, pz), Vector3(0.9, 2.6, 0.9))
		geo.box(m.slate, Vector3(px, gy + 2.7, pz), Vector3(1.1, 0.2, 1.1))
		geo.box(m.lantern, Vector3(px, gy + 3.05, pz), Vector3(0.36, 0.5, 0.36))
		geo.box(m.slate, Vector3(px, gy + 3.4, pz), Vector3(0.6, 0.2, 0.6))
		geo.add_box_shape(Vector3(px, gy + 1.5, pz), Vector3(0.9, 3.0, 0.9))
	for side: float in [-1.0, 1.0]:
		var z0 := 54.0 + side * 3.9
		var z1 := 54.0 + side * 12.5
		var zc := (z0 + z1) * 0.5
		var gc := g(100.0, zc)
		geo.box(m.stone, Vector3(100.0, gc + 0.55, zc), Vector3(0.6, 1.1, absf(z1 - z0)))
		geo.box(m.slate, Vector3(100.0, gc + 1.15, zc), Vector3(0.8, 0.12, absf(z1 - z0) + 0.1))
		geo.add_box_shape(Vector3(100.0, gc + 0.6, zc), Vector3(0.6, 1.2, absf(z1 - z0)))
	# ліхтарі й живопліт уздовж доріжки до дверей (доріжка йде від воріт до дверей майже по прямій)
	for k in 4:
		var lx := 104.5 + k * 3.9
		var pz := 54.0 - (lx - 100.0) * 0.155
		lamp_post(lx, pz - 3.0)
		lamp_post(lx, pz + 3.0)
	for side: float in [-1.0, 1.0]:
		for k in 4:
			var hx := 104.5 + k * 3.9
			var hz := 54.0 - (hx - 100.0) * 0.155 + side * 5.2
			var gh := g(hx, hz)
			geo.box(m.hedge, Vector3(hx, gh + 0.5, hz), Vector3(3.4, 1.0, 0.95))
	# стяги біля дверей
	banner(121.6, 47.2, 90.0, 4.6, "cloth_red", 0.95, 2.0)
	banner(121.6, 56.8, 90.0, 4.6, "cloth_red", 0.95, 2.0)
	# колодязь і стайня: сіно, корито, віз
	put(FM + "Well.fbx", 112.0, 63.0, 0.0, 1.0, "cyl", {"center": true})
	put(FM + "OpenBarn.fbx", 112.0, 40.5, 90.0, 1.0, "box", {"center": true, "shrink": 0.95})
	haystack(105.0, 41.5, 1.2, 1.9)
	hay_bale(109.0, 46.0, 0.0)
	put(VG + "Prop_Wagon.gltf", 104.5, 62.6, -20.0, 1.0, "box", {"center": true, "shrink": 0.85})
	put("Barrel", 108.6, 63.6, 0.0, 1.0, "cyl")

# ------------------------------------------------------------------ ще допоміжне

func polar(c: Vector2, deg: float, r: float) -> Vector2:
	var a := deg_to_rad(deg)
	return c + Vector2(sin(a), cos(a)) * r

## Точки дуги кола (кут росте від півдня до сходу, півночі, заходу) із кроком step_m уздовж дуги.
func arc_points(c: Vector2, r: float, deg0: float, deg1: float, step_m: float = 3.0) -> Array:
	var pts: Array = []
	var n := maxi(2, int(ceil(absf(deg_to_rad(deg1 - deg0)) * r / step_m)) + 1)
	for k in n:
		pts.append(polar(c, lerpf(deg0, deg1, float(k) / float(n - 1)), r))
	return pts

func boulder(x: float, z: float, scale: float, kind: int = 1, yaw_deg: float = 0.0, dy: float = -0.25) -> void:
	put(NT + "Rock_Medium_%d.gltf" % kind, x, z, yaw_deg, scale, "cyl", {"center": true, "dy": dy, "shrink": 0.78})

## Жердина з черепом (модель має виступ вперед, тому колайдер ставимо самі в точці стовпа).
func skull_post(x: float, z: float, yaw_deg: float = 0.0, scale: float = 1.0) -> void:
	put(GY + "post_skull.glb", x, z, yaw_deg, scale, "none")
	geo.add_cylinder_shape(Vector3(x, g(x, z), z), 0.25 * scale, 3.2 * scale)

## Жердини з шкурами/зв'язками трав (сушарка): довга вісь уздовж yaw.
func rack(x: float, z: float, yaw_deg: float, length: float = 3.6, mat_key: String = "hide", count: int = 3) -> void:
	var yaw := deg_to_rad(yaw_deg)
	var b := Basis(Vector3.UP, yaw)
	var gy := g(x, z)
	for s: float in [-1.0, 1.0]:
		var p := Vector3(x, gy, z) + b * Vector3(s * length * 0.5, 0, 0)
		geo.box(m.wood_dark, p + Vector3(0, 0.95, 0), Vector3(0.12, 1.9, 0.12))
	geo.box(m.wood_dark, Vector3(x, gy + 1.85, z), Vector3(length + 0.2, 0.1, 0.1), yaw)
	for k in count:
		var off := (k - (count - 1) * 0.5) * (length / float(count)) * 0.9
		var p := Vector3(x, gy + 1.15, z) + b * Vector3(off, 0, 0)
		geo.box(m[mat_key], p, Vector3(0.62, 1.4, 0.05), yaw + rng.randf_range(-0.15, 0.15))
	geo.add_box_shape(Vector3(x, gy + 0.95, z), Vector3(length, 1.9, 0.3), yaw)
	occupy(x, z, length * 0.5 + 0.4)

## Кам'яна жаровня з вогнем (на жердині: вартові, брама).
func brazier(x: float, z: float) -> void:
	var gy := g(x, z)
	geo.cylinder(m.stone, Vector3(x, gy, z), 0.45, 0.35, 0.85, 8, 0.0, true)
	geo.cylinder(m.iron, Vector3(x, gy + 0.85, z), 0.5, 0.58, 0.22, 8, 0.0, true)
	geo.disc_up(m.coal, Vector3(x, gy + 1.08, z), 0.42, 8)
	t.add_fx("fire_big", Vector3(x, gy + 1.2, z))
	geo.add_cylinder_shape(Vector3(x, gy, z), 0.5, 1.1)

## Свіжий горбок землі (могила, нора): довга вісь уздовж yaw.
func mound(x: float, z: float, yaw_deg: float, w: float = 1.2, l: float = 2.4, h: float = 0.35) -> void:
	var gy := g(x, z)
	var yaw := deg_to_rad(yaw_deg)
	var b := Basis(Vector3.UP, yaw)
	var c := Vector3(x, gy, z)
	var a0 := c + b * Vector3(-w * 0.5, -0.05, -l * 0.5)
	var a1 := c + b * Vector3(w * 0.5, -0.05, -l * 0.5)
	var a2 := c + b * Vector3(w * 0.5, -0.05, l * 0.5)
	var a3 := c + b * Vector3(-w * 0.5, -0.05, l * 0.5)
	var r0 := c + b * Vector3(0, h, -l * 0.5 + 0.2)
	var r1 := c + b * Vector3(0, h, l * 0.5 - 0.2)
	var inside := c + Vector3(0, h * 0.3, 0)
	geo.quad(m.dirt, a0, r0, r1, a3, inside)
	geo.quad(m.dirt, a1, r0, r1, a2, inside)
	geo.tri(m.dirt, a0, a1, r0, inside)
	geo.tri(m.dirt, a3, a2, r1, inside)

# ------------------------------------------------------------------ хатина мисливця

func _hunter() -> void:
	# хатина на захід від стежки, двері на схід — до стежки
	house(-72.5, -1.0, 90.0, {"w": 2, "d": 2, "floors": 1, "base": "brick", "door": 0, "chimney": true,
		"windows": "few", "seed": 21}, "hunter_hut")
	# сушарка шкур за хатиною; колода для рубання й дрова збоку
	rack(-72.5, -6.2, 0.0, 3.8, "hide", 3)
	log_pile(-76.2, 2.6, 90.0, 4, 1.6)
	put(KC + "tree-trunk.glb", -73.6, 4.4, 0.0, 1.7, "cyl")
	put("Axe_Bronze", -73.55, 4.35, 60.0, 1.0, "none", {"dy": 0.66})
	# діжки й скриня біля дверей
	put("Barrel", -69.6, 2.6, 0.0, 1.0, "cyl")
	put("Barrel", -69.7, 3.6, 0.0, 1.0, "cyl")
	put("Crate_Wooden", -70.1, -4.6, 30.0, 1.0, "box")
	# вогнище на схід від стежки: мисливець гріється, на колодах сидять
	campfire(-60.4, 3.2, 3, 2.1, 120.0)
	# стійка з луками й списами (WeaponStand) і опудало мішені
	put("WeaponStand", -69.2, -5.4, 90.0, 1.0, "box", {"center": true})
	put("Dummy", -61.6, -4.8, 200.0, 1.0, "cyl")
	# пастки: порожні клітки
	put("Cage_Small", -66.0, 6.8, 40.0, 1.0, "box")

# ------------------------------------------------------------------ галявина друїда

func _glade() -> void:
	# кільце менгірів на схід від стежки; прохід із заходу (там стежка)
	var c := Vector2(-109.0, -85.0)
	for k in 8:
		if k == 6:
			continue
		var p := polar(c, k * 45.0, 4.8)
		menhir(p.x, p.y, rng.randf_range(2.0, 3.2), rng.randf_range(0.5, 0.65), rng.randf_range(0.0, 72.0))
	# вівтар у центрі: плита, руни, свічки, світло
	var gy := g(c.x, c.y)
	geo.box(m.menhir, Vector3(c.x, gy + 0.3, c.y), Vector3(1.9, 0.6, 1.0), 0.4)
	geo.add_box_shape(Vector3(c.x, gy + 0.3, c.y), Vector3(1.9, 0.6, 1.0), 0.4)
	geo.disc_up(m.rune, Vector3(c.x, gy + 0.62, c.y), 0.38, 8)
	t.add_fx("glow_green", Vector3(c.x, gy + 1.1, c.y))
	for k in 4:
		var p := polar(c, 20.0 + k * 90.0, 1.5)
		put("Candle_1", p.x, p.y, 0.0, 3.0, "none", {"dy": 0.62})
	# хатина друїда на південний захід від стежки, двері до неї (на північний схід)
	house(-127.5, -71.5, 130.0, {"w": 2, "d": 2, "floors": 1, "base": "plaster", "door": 1, "chimney": true,
		"windows": "few", "seed": 33}, "druid_hut")
	# сушарка трав, казан над вогнем, пеньки-сидіння
	rack(-122.0, -66.0, 20.0, 3.4, "cloth_green", 4)
	put("Cauldron", -121.5, -81.5, 0.0, 1.0, "cyl", {"center": true, "dy": 0.12})
	t.add_fx("fire", Vector3(-121.5, g(-121.5, -81.5) + 0.2, -81.5))
	t.add_fx("glow_green", Vector3(-121.5, g(-121.5, -81.5) + 1.0, -81.5))
	put(KC + "tree-trunk.glb", -119.0, -80.6, 0.0, 1.5, "cyl")
	put(KC + "tree-trunk.glb", -123.6, -80.0, 0.0, 1.3, "cyl")
	# гриби, папороті й квіти біля хатини
	put(NT + "Mushroom_Common.gltf", -129.6, -67.6, 20.0, 1.6)
	put(NT + "Mushroom_Common.gltf", -130.4, -68.4, 80.0, 1.2)
	put(NT + "Fern_1.gltf", -124.0, -67.2, 0.0, 0.9)
	put(NT + "Flower_3_Group.gltf", -125.0, -76.4, 0.0, 0.8)
	put(NT + "Flower_4_Group.gltf", -113.5, -72.5, 40.0, 0.7)

# ------------------------------------------------------------------ лігво вовків

func _den() -> void:
	var c := Vector2(-158.0, -108.0)
	# півколо валунів із північно-західного боку; вхід — на південний схід, до стежки
	var angles := [110.0, 145.0, 180.0, 215.0, 250.0, 285.0, 320.0, 352.0]
	var kinds := [1, 3, 2, 1, 3, 2, 1, 3]
	for k in angles.size():
		var p := polar(c, angles[k], 7.6)
		boulder(p.x, p.y, rng.randf_range(1.1, 1.45), kinds[k], rng.randf_range(0.0, 360.0))
	for k in 5:
		var p := polar(c, 150.0 + k * 40.0, 10.0)
		boulder(p.x, p.y, rng.randf_range(0.8, 1.15), 2 + (k % 2), rng.randf_range(0.0, 360.0), -0.35)
	# лігво: соломяна підстилка (низький диск), кістки, череп на жердині
	var gy := g(c.x - 1.5, c.y - 1.5)
	geo.cylinder(m.straw, Vector3(c.x - 1.6, gy - 0.05, c.y - 2.4), 2.3, 2.1, 0.14, 9, 0.0, true)
	for k in 9:
		var p := c + Vector2(rng.randf_range(-5.0, 5.0), rng.randf_range(-5.0, 5.0))
		if p.distance_to(c) < 3.4:
			continue
		put(GY + "bone.glb", p.x, p.y, rng.randf_range(0.0, 360.0), 1.5)
	skull_post(c.x - 4.6, c.y + 3.2, 40.0, 0.9)
	# мертві дерева за лігвом
	put(GY + "dead_tree.glb", c.x - 6.5, c.y - 5.5, 30.0, 1.3, "cyl", {"center": true, "shrink": 0.3})
	put(GY + "dead_tree_small.glb", c.x + 1.0, c.y - 8.6, 200.0, 1.3, "cyl", {"center": true, "shrink": 0.3})
	put(GY + "dead_tree.glb", c.x - 9.0, c.y + 1.5, 130.0, 1.1, "cyl", {"center": true, "shrink": 0.3})

# ------------------------------------------------------------------ табір орків

func _orc_camp() -> void:
	var c := Vector2(150.0, -100.0)
	var r := 11.5
	# частокіл тримається трьома дугами; проходи: на південний захід і північний захід (дорога), на схід
	palisade(arc_points(c, r, 104.0, 216.0, 3.0), 3.2)
	palisade(arc_points(c, r, 244.0, 297.0, 3.0), 3.2)
	palisade(arc_points(c, r, 325.0, 436.0, 3.0), 3.2)
	# черепи на стовпах біля проходів
	for deg: float in [100.0, 220.0, 300.0, 321.0, 440.0, 80.0]:
		var p := polar(c, deg, r)
		skull_post(p.x, p.y, deg + 180.0, 1.0)
	# вогнище в центрі табору; казан і їжа осторонь
	campfire(c.x, c.y, 0, 0.0)
	put("Cauldron", polar(c, 205.0, 5.4).x, polar(c, 205.0, 5.4).y, 0.0, 1.2, "cyl", {"center": true, "dy": 0.1})
	# велика юрта вожака та намети навколо (входи дивляться на вогнище)
	var yp := polar(c, 128.0, 7.3)
	yurt(yp.x, yp.y, yaw_to(yp, c), 2.9, 3.7, m.hide_dark)
	for entry: Array in [[40.0, 7.6, 0], [162.0, 7.0, 1], [248.0, 6.8, 2]]:
		var p := polar(c, float(entry[0]), float(entry[1]))
		tent(p.x, p.y, yaw_to(p, c), 3.2, 4.2, 2.3, m.hide if int(entry[2]) % 2 == 0 else m.hide_dark)
	# сушарка м'яса, стійки зі зброєю, ящики
	var rk := polar(c, 20.0, 9.0)
	rack(rk.x, rk.y, rad_to_deg(atan2(c.x - rk.x, c.y - rk.y)) + 90.0, 3.2, "hide_dark", 3)
	var ws := polar(c, 95.0, 5.8)
	put("WeaponStand", ws.x, ws.y, yaw_to(ws, c), 1.0, "box", {"center": true})
	var wr := polar(c, 190.0, 5.6)
	put("WeaponStand", wr.x, wr.y, yaw_to(wr, c), 1.0, "box", {"center": true})
	for entry: Array in [[145.0, 8.9], [150.0, 8.9], [270.0, 9.2]]:
		var p := polar(c, float(entry[0]), float(entry[1]))
		put("Barrel", p.x, p.y, 0.0, 1.0, "cyl")
	put("Crate_Wooden", polar(c, 135.0, 9.4).x, polar(c, 135.0, 9.4).y, 40.0, 1.0, "box")
	# чорно-червоні стяги в проходах
	var b1 := polar(c, 311.0, r + 0.6)
	banner(b1.x, b1.y, 311.0 + 90.0, 4.6, "cloth_black", 1.0, 2.0)
	var b2 := polar(c, 230.0, r + 0.6)
	banner(b2.x, b2.y, 230.0 + 90.0, 4.6, "cloth_red", 1.0, 2.0)
	# кістки біля вогнища
	for k in 6:
		var p := polar(c, rng.randf() * 360.0, rng.randf_range(4.2, 6.5))
		put(GY + "bone.glb", p.x, p.y, rng.randf_range(0.0, 360.0), 1.5)

# ------------------------------------------------------------------ вхід у штольню

func _mine_gate() -> void:
	# скеля зі штольнею: вхід на південь, до стежки й майданчика
	put(EN + "Mine.glb", 138.0, -128.5, 0.0, 6.5, "box", {"center": true, "shrink": 0.9})
	# контора наглядача на схід від майданчика (двері на захід, до стежки)
	house(146.5, -123.0, -90.0, {"w": 2, "d": 2, "floors": 1, "base": "brick", "door": 0, "chimney": true,
		"windows": "few", "seed": 41}, "foreman_office")
	# руда на купах, ящики, діжки, вагонетка (є в моделі), ліхтарі
	put(EN + "Gold Rocks.glb", 132.0, -122.5, 40.0, 3.0, "cyl", {"center": true, "shrink": 0.55})
	put(EN + "Resource Gold.glb", 143.2, -127.0, 10.0, 3.2, "cyl", {"center": true, "shrink": 0.55})
	put("Crate_Wooden", 134.0, -125.4, 20.0, 1.0, "box")
	put("Crate_Wooden", 142.0, -121.6, 70.0, 1.0, "box")
	put("Barrel", 140.6, -117.0, 0.0, 1.0, "cyl")
	put("Barrel", 141.7, -116.8, 0.0, 1.0, "cyl")
	put("Pickaxe_Bronze", 135.6, -122.0, 70.0, 1.0, "none", {"dy": 0.45})
	torch(133.6, -120.6, 2.4)
	torch(143.2, -123.6, 2.4)
	put("Bench", 137.2, -116.4, 0.0, 1.0, "box", {"center": true, "shrink": 0.9})

# ------------------------------------------------------------------ цвинтар

## Мавзолей: кам'яна коробка з двосхилим дахом і темними дверима; двері дивляться на +Z (yaw_deg).
func mausoleum(x: float, z: float, yaw_deg: float, w: float = 4.2, d: float = 3.6, h: float = 3.0) -> void:
	var yaw := deg_to_rad(yaw_deg)
	var b := Basis(Vector3.UP, yaw)
	var gy: float = foot_range(x, z, w * 0.5, d * 0.5, yaw).y
	var c := Vector3(x, gy, z)
	geo.box(m.stone, c + Vector3(0, 0.15, 0), Vector3(w + 0.5, 0.3, d + 0.5), yaw)
	geo.box(m.stone, c + Vector3(0, 0.3 + h * 0.5, 0), Vector3(w, h, d), yaw)
	# карниз і дах-призма
	geo.box(m.stone, c + Vector3(0, 0.3 + h + 0.1, 0), Vector3(w + 0.5, 0.2, d + 0.5), yaw)
	var ya := c.y + 0.3 + h + 0.2
	var hl := (d + 0.5) * 0.5
	var hw := (w + 0.5) * 0.5
	var ridge := 1.5
	var a0 := c + b * Vector3(-hw, 0, -hl)
	var a1 := c + b * Vector3(hw, 0, -hl)
	var a2 := c + b * Vector3(hw, 0, hl)
	var a3 := c + b * Vector3(-hw, 0, hl)
	a0.y = ya; a1.y = ya; a2.y = ya; a3.y = ya
	var r0 := c + b * Vector3(0, 0, -hl)
	var r1 := c + b * Vector3(0, 0, hl)
	r0.y = ya + ridge; r1.y = ya + ridge
	var inside := Vector3(x, ya, z)
	geo.quad(m.slate, a0, r0, r1, a3, inside)
	geo.quad(m.slate, a1, r0, r1, a2, inside)
	geo.tri(m.stone, a0, a1, r0, inside)
	geo.tri(m.stone, a3, a2, r1, inside)
	# двері: темний проріз із кам'яною рамою, сходинка, дві жаровні-свічки
	var fz := d * 0.5 + 0.02
	var door := c + b * Vector3(0, 0, fz)
	geo.box(m.stone, door + b * Vector3(-0.8, 1.2, 0.04), Vector3(0.22, 2.5, 0.2), yaw)
	geo.box(m.stone, door + b * Vector3(0.8, 1.2, 0.04), Vector3(0.22, 2.5, 0.2), yaw)
	geo.box(m.stone, door + b * Vector3(0, 2.5, 0.04), Vector3(1.9, 0.26, 0.2), yaw)
	geo.box(m.dark, door + b * Vector3(0, 1.1, 0.02), Vector3(1.4, 2.2, 0.06), yaw)
	geo.box(m.stone, door + b * Vector3(0, 0.12, 0.7), Vector3(2.4, 0.24, 1.0), yaw)
	var p1 := door + b * Vector3(-1.5, 0, 1.0)
	var p2 := door + b * Vector3(1.5, 0, 1.0)
	torch(p1.x, p1.z, 1.5)
	torch(p2.x, p2.z, 1.5)
	geo.add_box_shape(c + Vector3(0, (h + 0.6) * 0.5, 0), Vector3(w + 0.5, h + 0.6, d + 0.5), yaw)
	occupy(x, z, maxf(w, d) * 0.7 + 0.5)

func _graveyard() -> void:
	# огорожа прямокутником із двома проїздами для дороги (південь і північ); стовпи по краях проїздів
	var x0 := -13.0
	var x1 := 29.0
	var z0 := -127.0
	var z1 := -90.0
	var gs_x0 := 4.6   # проїзд 6 м (південь, дорога близько x≈7.8)
	var gs_x1 := 10.6
	var gn_x0 := 3.1   # проїзд 6 м (північ, дорога близько x≈6.3)
	var gn_x1 := 9.1
	var fm := GY + "iron_fence.glb"
	# південна й північна сторони з розривом; західна й східна суцільні
	fence([Vector2(x0, z1), Vector2(gs_x0, z1)], fm, 4.0, 1.0, false, true, -0.05)
	fence([Vector2(gs_x1, z1), Vector2(x1, z1)], fm, 4.0, 1.0, false, true, -0.05)
	fence([Vector2(x0, z0), Vector2(gn_x0, z0)], fm, 4.0, 1.0, false, true, -0.05)
	fence([Vector2(gn_x1, z0), Vector2(x1, z0)], fm, 4.0, 1.0, false, true, -0.05)
	fence([Vector2(x0, z0), Vector2(x0, z1)], fm, 4.0, 1.0, false, true, -0.05)
	fence([Vector2(x1, z0), Vector2(x1, z1)], fm, 4.0, 1.0, false, true, -0.05)
	for pz: Array in [[gs_x0, z1], [gs_x1, z1], [gn_x0, z0], [gn_x1, z0]]:
		put(GY + "pillar.glb", float(pz[0]), float(pz[1]), 0.0, 1.0, "cyl", {"center": true, "shrink": 0.7})
	# черепи на жердинах біля південного входу
	skull_post(gs_x0 - 1.6, z1 + 1.4, 20.0, 1.0)
	skull_post(gs_x1 + 1.6, z1 + 1.4, -20.0, 1.0)
	# могили двома блоками (захід і схід від дороги); пропуски й пошкоджені для природності
	var kinds := ["gravestone.glb", "grave.glb", "grave_marker.glb", "gravestone.glb", "grave_damaged.glb", "grave.glb"]
	for block: Array in [[-9.0, 1.0], [14.5, 26.0]]:
		var bx0: float = block[0]
		var bx1: float = block[1]
		var cols := int(floor((bx1 - bx0) / 3.3)) + 1
		var rows := 7
		for r in rows:
			for cidx in cols:
				if rng.randf() < 0.18:
					continue
				var gx := bx0 + cidx * ((bx1 - bx0) / float(maxi(cols - 1, 1))) + rng.randf_range(-0.35, 0.35)
				var gz := -122.0 + r * 3.9 + rng.randf_range(-0.4, 0.4)
				# навколо дороги, мавзолею, могили гробаря й кола 3.6 м довкола центру майданчика — вільно
				if absf(gx - 7.0) < 4.5 or Vector2(gx, gz).distance_to(Vector2(8.0, -108.0)) < 4.6:
					continue
				if Vector2(gx, gz).distance_to(Vector2(16.0, -104.0)) < 3.4:
					continue
				if gx > 16.5 and gz < -115.5:
					continue
				var kind: String = kinds[rng.randi() % kinds.size()]
				put(GY + kind, gx, gz, rng.randf_range(-12.0, 12.0) + 180.0, 0.9, "cyl", {"center": true, "shrink": 0.5})
	# мертві дерева по кутах і за мавзолеєм
	for tr: Array in [[-10.5, -124.0, 20.0], [26.8, -93.5, 150.0], [-10.8, -93.0, 80.0], [27.0, -108.0, 300.0], [-2.0, -125.0, 200.0]]:
		put(GY + "dead_tree.glb", float(tr[0]), float(tr[1]), float(tr[2]), 1.25, "cyl", {"center": true, "shrink": 0.25})
	# мавзолей зі східного боку, двері на захід, до дороги (на північ від центру кладовища)
	mausoleum(21.0, -121.0, -90.0, 4.4, 3.8, 3.1)
	# свіжа могила гробаря: горбок, відкрита труна, кирка й лопата-опора біля Гробаря (11,-105)
	mound(14.4, -103.6, 90.0, 1.3, 2.5, 0.4)
	put(GY + "coffin_open.glb", 16.9, -101.0, 70.0, 0.65, "box", {"center": true, "shrink": 0.9})
	put("Pickaxe_Bronze", 13.0, -102.4, 30.0, 1.0, "none", {"dy": 0.45})
	# свічки на деяких могилах і шматок кісток
	for cnd: Array in [[-5.0, -112.0], [-3.2, -118.5], [22.4, -100.0], [18.0, -113.0], [-6.4, -101.5], [24.5, -112.0]]:
		put(GY + "candles.glb", float(cnd[0]), float(cnd[1]), rng.randf_range(0.0, 360.0), 0.8)
	for k in 7:
		var bp := Vector2(rng.randf_range(-11.0, 27.0), rng.randf_range(-125.0, -92.0))
		if absf(bp.x - 7.0) < 4.0 or bp.distance_to(Vector2(8.0, -108.0)) < 4.2:
			continue
		put(GY + "bone.glb", bp.x, bp.y, rng.randf_range(0.0, 360.0), 1.4)

# ------------------------------------------------------------------ хатина відьми

func _witch() -> void:
	# напівзруйнована хатина на північ від майданчика; двері на південь (до стежки й казана)
	house(118.0, 141.5, 0.0, {"w": 2, "d": 2, "floors": 1, "base": "brick", "door": 0, "chimney": true,
		"windows": "few", "seed": 57}, "witch_hut")
	# казан із зеленим димом, праворуч від стежки
	put("Cauldron", 123.8, 146.6, 0.0, 1.35, "cyl", {"center": true})
	t.add_fx("fire", Vector3(123.8, g(123.8, 146.6) + 0.15, 146.6))
	t.add_fx("glow_green", Vector3(123.8, g(123.8, 146.6) + 1.2, 146.6))
	# сушарка трав і кісток із боку хатини, жердини з черепами по колу
	rack(111.0, 144.0, 90.0, 3.2, "cloth_green", 3)
	for sk: Array in [[108.5, 152.5, 30.0], [128.5, 151.5, -30.0], [113.0, 157.0, 10.0], [124.0, 157.5, -10.0]]:
		skull_post(float(sk[0]), float(sk[1]), float(sk[2]), 1.0)
	# гриби, кістки, пеньки; сухі дерева за хатиною
	put(NT + "Mushroom_Laetiporus.gltf", 126.4, 140.5, 20.0, 1.7)
	put(NT + "Mushroom_Common.gltf", 112.0, 138.4, 70.0, 1.8)
	put(NT + "Mushroom_Common.gltf", 112.8, 138.1, 20.0, 1.4)
	put(NT + "Mushroom_Common.gltf", 126.0, 154.0, 30.0, 1.5)
	put(GY + "skull.glb", 121.2, 147.8, 140.0, 0.5)
	put(GY + "ribcage.glb", 114.0, 148.6, 200.0, 1.0)
	put(KC + "tree-trunk.glb", 113.6, 146.2, 0.0, 1.3, "cyl")
	put(GY + "dead_tree.glb", 108.2, 136.0, 40.0, 1.3, "cyl", {"center": true, "shrink": 0.25})
	put(GY + "dead_tree_small.glb", 127.5, 134.8, 200.0, 1.3, "cyl", {"center": true, "shrink": 0.25})
	put("Cage_Small", 109.5, 142.0, 30.0, 1.0, "box")
	put("Barrel", 115.6, 139.4, 0.0, 1.0, "cyl")
	put("Potion_2", 116.3, 140.2, 0.0, 1.5, "none", {"dy": 0.0})

# ------------------------------------------------------------------ табір розбійників

func _bandit_camp() -> void:
	var c := Vector2(-194.0, 30.0)
	var yaw_deg := 54.0
	var yaw := deg_to_rad(yaw_deg)
	# готова споруда: чотири вежі й стіни, прохід 4 м на +Z (до стежки з південного сходу)
	var info := put(EN + "Wooden Encampment.glb", c.x, c.y, yaw_deg, 8.0, "none", {"center": true})
	if info.is_empty():
		return
	var o: Vector3 = info.origin
	var b := Basis(Vector3.UP, yaw)
	var K := 8.0
	# колайдери: вежі й тонкі стіни в локальних координатах моделі (одиниці × K)
	for tw: Array in [[-0.915, -0.83], [0.915, -0.83], [-0.915, 0.79], [0.915, 0.79]]:
		var pw := o + b * Vector3(float(tw[0]) * K, 0.0, float(tw[1]) * K)
		geo.add_box_shape(Vector3(pw.x, g(pw.x, pw.z) + 4.4, pw.z), Vector3(0.37 * K, 8.8, 0.34 * K), yaw)
	for wall: Array in [[0.0, -0.81, 1.46, 0.07], [-0.90, -0.015, 0.07, 1.29], [0.90, -0.015, 0.07, 1.29], [-0.495, 0.80, 0.47, 0.07], [0.49, 0.80, 0.47, 0.07]]:
		var pw := o + b * Vector3(float(wall[0]) * K, 0.0, float(wall[1]) * K)
		geo.add_box_shape(Vector3(pw.x, g(pw.x, pw.z) + 1.8, pw.z), Vector3(float(wall[2]) * K, 3.6, float(wall[3]) * K), yaw)
	# усередині: вогнище з колодами (центр майданчика вільний — там оживають вороги), три малі намети,
	# стійка зі зброєю, опудало, сушарка шкур, діжки й ящики під стінами
	campfire(c.x, c.y, 3, 5.0, 200.0)
	for tp: Array in [[-3.4, -3.6, 0], [3.6, -3.4, 1], [-4.6, 2.2, 0]]:
		var q := c + b_xz(yaw, float(tp[0]), float(tp[1]))
		tent(q.x, q.y, yaw_to(q, c), 2.4, 2.8, 2.0, m.hide_dark if int(tp[2]) == 0 else m.cloth_red)
	var ws1 := c + b_xz(yaw, 5.4, 0.6)
	put("WeaponStand", ws1.x, ws1.y, yaw_to(ws1, c), 1.0, "box", {"center": true})
	var dm1 := c + b_xz(yaw, 5.0, 2.8)
	put("Dummy", dm1.x, dm1.y, yaw_to(dm1, c), 1.0, "cyl")
	var rk := c + b_xz(yaw, -0.2, -5.4)
	rack(rk.x, rk.y, yaw_deg, 3.0, "hide_dark", 3)
	for bp: Array in [[1.9, -5.6], [2.8, -5.7], [-6.0, -0.6]]:
		var q := c + b_xz(yaw, float(bp[0]), float(bp[1]))
		put("Barrel", q.x, q.y, 0.0, 1.0, "cyl")
	var q1 := c + b_xz(yaw, -6.1, 0.7)
	put("Crate_Wooden", q1.x, q1.y, yaw_deg + 10.0, 1.0, "box")
	# зовні: стяги по боках входу, дві дерев'яні дозорні вежі над дорогою, віз і ящики
	var bn1 := c + b_xz(yaw, -2.9, 8.8)
	banner(bn1.x, bn1.y, yaw_deg, 4.4, "cloth_red", 1.0, 2.0)
	var bn2 := c + b_xz(yaw, 2.9, 8.8)
	banner(bn2.x, bn2.y, yaw_deg, 4.4, "cloth_black", 1.0, 2.0)
	for sx: float in [-7.0, 7.0]:
		var q := c + b_xz(yaw, sx, 12.5)
		put(EN + "Watch Tower.glb", q.x, q.y, yaw_deg, 5.5, "box", {"center": true, "shrink": 0.8})
	var cp := c + b_xz(yaw, -9.5, 8.5)
	put(VL + "cart.glb", cp.x, cp.y, yaw_deg + 70.0, 2.6, "box", {"center": true, "shrink": 0.8})
	var cr := c + b_xz(yaw, 9.0, 9.0)
	put("Crate_Wooden", cr.x, cr.y, yaw_deg + 20.0, 1.0, "box")
	put("Crate_Wooden", cr.x + 0.9, cr.y - 0.3, yaw_deg + 70.0, 1.0, "box")
	for k in 6:
		var q := c + b_xz(yaw, rng.randf_range(-4.5, 4.5), rng.randf_range(-3.0, 4.5))
		if q.distance_to(c) < 3.6:
			continue
		put(GY + "bone.glb", q.x, q.y, rng.randf_range(0.0, 360.0), 1.3)

## Зсув у системі табору: right — вздовж локального +X (праворуч від входу), fwd — вздовж +Z (до входу).
func b_xz(yaw: float, right: float, fwd: float) -> Vector2:
	var w := Basis(Vector3.UP, yaw) * Vector3(right, 0.0, fwd)
	return Vector2(w.x, w.z)

# ------------------------------------------------------------------ укріплений перевал

func _pass_fort() -> void:
	# ворота: дві кам'яні вежі з проходом 7 м посередині, частокіл піднімається схилами в обидва боки
	var gz := -199.5
	var tw := EN + "Stone Tower.glb"
	put(tw, -5.9, gz, 0.0, 6.0, "box", {"center": true, "shrink": 0.6})
	put(tw, 5.9, gz, 0.0, 6.0, "box", {"center": true, "shrink": 0.6})
	palisade([Vector2(-7.4, gz + 0.4), Vector2(-15.0, gz - 1.8), Vector2(-23.0, gz - 4.8)], 3.6)
	palisade([Vector2(7.4, gz + 0.4), Vector2(15.0, gz - 1.8), Vector2(23.0, gz - 4.8)], 3.6)
	# полотнище між вежами на високій поперечці, вогні, стяги
	var gy := g(0.0, gz)
	geo.box(m.wood_dark, Vector3(0.0, gy + 6.6, gz), Vector3(9.4, 0.3, 0.3))
	geo.box(m.cloth_blue, Vector3(0.0, gy + 5.5, gz + 0.1), Vector3(5.0, 1.9, 0.06))
	brazier(-4.4, gz + 3.3)
	brazier(4.4, gz + 3.3)
	banner(-9.2, gz + 2.6, 0.0, 5.2, "cloth_blue", 1.0, 2.4)
	banner(9.2, gz + 2.6, 0.0, 5.2, "cloth_blue", 1.0, 2.4)
	# намети з білого полотна навколо, входи до центру
	for tp: Array in [[-10.0, -187.0], [-10.5, -194.5], [11.0, -183.0], [12.0, -191.5]]:
		var p := Vector2(float(tp[0]), float(tp[1]))
		tent(p.x, p.y, yaw_to(p, Vector2(0.0, -190.0)), 3.2, 4.0, 2.4, m.cloth_white)
	# вогнище трохи осторонь від дороги й центру
	campfire(7.2, -189.5, 3, 2.1, 250.0)
	# штаб: стіл із картою біля капітана (3,-187), стійки зі зброєю, діжки, ящики
	put("Table_Large", 5.6, -184.0, 0.0, 1.0, "box", {"center": true, "shrink": 0.9})
	put("Scroll_1", 5.6, -184.0, 30.0, 1.4, "none", {"dy": 0.82})
	put("WeaponStand", -3.4, -183.0, 90.0, 1.0, "box", {"center": true})
	put("WeaponStand", -3.0, -194.4, 270.0, 1.0, "box", {"center": true})
	put("Barrel", -5.0, -181.0, 0.0, 1.0, "cyl")
	put("Barrel", -5.9, -181.5, 0.0, 1.0, "cyl")
	put("Crate_Wooden", 10.4, -187.0, 30.0, 1.0, "box")
	put("Crate_Wooden", 10.6, -188.0, 80.0, 1.0, "box")
	# облогова балиста дивиться на північ, у ущелину
	put(KC + "siege-ballista.glb", -10.5, -195.2, 90.0, 2.2, "box", {"center": true, "shrink": 0.8})
	put(KC + "siege-ballista.glb", 10.5, -195.2, 90.0, 2.2, "box", {"center": true, "shrink": 0.8})

# ------------------------------------------------------------------ форпост (руїни)

func _outpost() -> void:
	# зруйнована башта (нижні яруси) ліворуч від майданчика
	var tx := -5.0
	var tz := 211.0
	var ty := g(tx, tz)
	var s := 4.0
	put(KC + "tower-square-base.glb", tx, tz, 20.0, s, "box", {"center": true, "shrink": 0.85})
	put(KC + "tower-square-mid-open.glb", tx, tz, 20.0, s, "box", {"center": true, "shrink": 0.7, "dy": 4.0})
	# уламки: каміння, повалені шматки муру, барикада з колод
	put(KC + "rocks-large.glb", tx + 3.6, tz - 2.8, 40.0, 3.0, "cyl", {"center": true, "shrink": 0.6})
	put(KC + "rocks-small.glb", tx - 3.0, tz - 3.2, 10.0, 3.0, "cyl", {"center": true, "shrink": 0.6})
	put(KC + "wall.glb", 7.2, 202.0, 100.0, 2.2, "box", {"center": true, "shrink": 0.9})
	put(KC + "wall-half.glb", 9.8, 207.5, 20.0, 2.2, "box", {"center": true, "shrink": 0.9})
	put(KC + "tree-log.glb", -2.0, 199.0, 25.0, 2.0, "box", {"center": true, "shrink": 0.9})
	put(KC + "tree-log.glb", -3.6, 199.8, 70.0, 2.0, "box", {"center": true, "shrink": 0.9})
	log_pile(5.6, 211.0, 80.0, 3, 2.0)
	# стяг біля сигнального рога, холодне вогнище, діжки
	banner(0.4, 208.4, 0.0, 4.4, "cloth_blue", 1.0, 2.0)
	put("Barrel", 4.6, 199.0, 0.0, 1.0, "cyl")
	put("Crate_Wooden", 5.5, 199.5, 25.0, 1.0, "box")
	put("Bench", -0.5, 205.2, 90.0, 1.0, "box", {"center": true, "shrink": 0.9})
	put(GY + "dead_tree.glb", 10.5, 196.0, 40.0, 1.3, "cyl", {"center": true, "shrink": 0.25})
