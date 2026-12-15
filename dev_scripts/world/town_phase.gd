extends RefCounted

## ФАЗА «МІСТО» будівника світу. Бере розкладку з world.json (її пише gen_world.py) і ставить у
## шматки: мури з вежами й чотирма брамами, будинки з набору, паперті Аукціону й банку, фонтан,
## узвишшя з порталом і колонадою. Реквізит жителів, ринок, таверна, ліхтарі — у town_dress.gd.
##
## Правила:
##  * колайдер = точна форма того, що видно (мур, вежа, колона, чаша фонтана); дрібниці без колайдера;
##  * усе, що можна, зливається в один меш на матеріал у шматку (BakeLib / GeoLib);
##  * «живі» речі (вогонь, вода, написи) — окремі вузли в шматку.

const BakeLib = preload("res://dev_scripts/world/bake_lib.gd")
const GeoLib = preload("res://dev_scripts/world/geo_lib.gd")
const HouseKit2 = preload("res://dev_scripts/world/house_kit2.gd")
const HousePalette = preload("res://dev_scripts/world/house_palette.gd")
const Dress = preload("res://dev_scripts/world/town_dress.gd")
const PoiDress = preload("res://dev_scripts/world/poi_dress.gd")
const Halls = preload("res://dev_scripts/world/town_halls.gd")

const V := "res://assets/models/haven/village/"
const P := "res://assets/models/haven/props/"
const N := "res://assets/models/haven/nature/"
const TEX := "res://assets/textures/world/"
const FONT := "res://assets/ui/fonts/Nunito-Variable.ttf"

## Мур: висота над землею й товщина.
const WALL_H := 4.4
const WALL_W := 1.5
## Середина міста (куди дивиться внутрішній бік муру).
const CENTRE := Vector2(0.0, 47.0)
## Наскільки опускаємо ВИГЛЯД землі під сходинками узвишшя (колізія лишається схилом).
const STEP_TRENCH := 0.3

var host
var world: Dictionary
var bake
var geo
var dress
var poi
var halls
var m := {}
var warnings: Array = []
var fx_nodes := {}
var live_nodes := {}
var house_boxes: Array = []        # для перевірки реквізиту: [центр Vector2, піврозміри Vector2, yaw, ім'я]
var occupied_circles: Array = []   # зайняте реквізитом: [центр Vector2, радіус] — рослинність сюди не ставимо
var _scene_cache := {}
var _fx_count := 0
var _sign_font: Font

func _init(builder) -> void:
	host = builder
	world = builder._world
	bake = BakeLib.new()
	geo = GeoLib.new(bake)

func ground(x: float, z: float) -> float:
	return host.height_at(x, z)

func run() -> void:
	var t0 := Time.get_ticks_msec()
	_materials()
	_build_town_walls()
	_build_towers()
	_build_gates()
	_build_houses()
	halls = Halls.new(self)
	halls.build()
	_build_portico("auction", 7.0, 6, "banner_blue", "roof_blue", "АУКЦІОН")
	_build_portico("bank", 6.0, 4, "banner_gold", "roof_slate", "СКРИНЯ")
	_build_fountain()
	_build_portal()
	dress = Dress.new(self)
	dress.build()
	poi = PoiDress.new(self)
	poi.build()
	_finish()
	print("TOWN: геометрії %d трикутників, моделей %d (було %d, стало %d), форм зіткнень %d, за %d мс" % [
		geo.triangles, bake.totals.instances, bake.totals.source_tris, bake.totals.tris, _shape_count(), Time.get_ticks_msec() - t0])
	for line in bake.top_report(22):
		print("TOWN ТОП: ", line)
	for w in warnings:
		print("TOWN УВАГА: ", w)

func _shape_count() -> int:
	var total := 0
	for cell in geo.shapes:
		total += (geo.shapes[cell] as Array).size()
	return total

# ------------------------------------------------------------------ матеріали

func _materials() -> void:
	m.stone = geo.material("stone", TEX + "wall.png", Color(0.97, 0.92, 0.84), Vector2(2.0, 2.0))
	m.marble = geo.material("marble", TEX + "wall.png", Color(1.0, 0.98, 0.93), Vector2(2.0, 2.0))
	m.slate = geo.material("slate", TEX + "wall.png", Color(0.62, 0.68, 0.8), Vector2(2.0, 2.0))
	m.wall = geo.material("town_wall", TEX + "wall.png", Color(0.9, 0.85, 0.77), Vector2(2.6, 2.6))
	m.wall_cap = geo.material("town_wall_cap", TEX + "wall.png", Color(1.0, 0.96, 0.88), Vector2(1.8, 1.8))
	m.wood = geo.material("wood", TEX + "wood_paint.png", Color(1.0, 0.95, 0.88), Vector2(1.6, 0.8))
	m.cobble = geo.material("cobble", TEX + "cobble.png", Color(0.93, 0.9, 0.84), Vector2(3.0, 3.0))
	m.iron = geo.material("iron", "", Color(0.2, 0.2, 0.23), Vector2(1.0, 1.0))
	m.gold = geo.material("gold", "", Color(1.0, 0.78, 0.3), Vector2(1.0, 1.0))
	m.lantern = geo.material("lantern", "", Color(1.0, 0.74, 0.34), Vector2(1.0, 1.0), 1.6)
	m.coal = geo.material("coal", "", Color(1.0, 0.3, 0.08), Vector2(1.0, 1.0), 2.0)
	m.glow_green = geo.material("glow_green", "", Color(0.4, 1.0, 0.45), Vector2(1.0, 1.0), 1.4)
	m.portal_rune = geo.material("portal_rune", "", Color(0.62, 0.45, 1.0), Vector2(1.0, 1.0), 1.5)
	m.roof_red = geo.material("roof_red", TEX + "kit/roof_red.png", Color(1.0, 1.0, 1.0), Vector2(2.2, 2.2))
	m.roof_blue = geo.material("roof_blue", TEX + "kit/roof_blue.png", Color(1.0, 1.0, 1.0), Vector2(2.2, 2.2))
	m.roof_slate = geo.material("roof_slate", TEX + "kit/roof_slate.png", Color(1.0, 1.0, 1.0), Vector2(2.2, 2.2))
	m.banner_blue = geo.material("banner_blue", "", Color(0.16, 0.3, 0.66), Vector2(1.0, 1.0))
	m.banner_red = geo.material("banner_red", "", Color(0.66, 0.12, 0.1), Vector2(1.0, 1.0))
	m.banner_gold = geo.material("banner_gold", "", Color(0.86, 0.62, 0.16), Vector2(1.0, 1.0))
	m.banner_cream = geo.material("banner_cream", "", Color(0.95, 0.9, 0.76), Vector2(1.0, 1.0))
	m.banner_green = geo.material("banner_green", "", Color(0.2, 0.52, 0.28), Vector2(1.0, 1.0))
	m.banner_violet = geo.material("banner_violet", "", Color(0.45, 0.24, 0.62), Vector2(1.0, 1.0))
	m.town_hedge = geo.material("town_hedge", "", Color(0.27, 0.47, 0.2), Vector2(1.0, 1.0))
	m.soil = geo.material("soil", "", Color(0.34, 0.23, 0.14), Vector2(1.0, 1.0))
	m.town_dark = geo.material("town_dark", "", Color(0.1, 0.08, 0.07), Vector2(1.0, 1.0))

# ------------------------------------------------------------------ узвишшя порталу (вигляд землі під сходинками)

## Наскільки опустити ВИГЛЯД землі в точці (колізія лишається схилом): сходинки лежать зверху.
func lower_at(x: float, z: float) -> float:
	var d: Dictionary = world.dais
	var dist := Vector2(x - float(d.x), z - float(d.z)).length()
	var r_base := float(d.r_base)
	if dist >= r_base:
		return 0.0
	return STEP_TRENCH * smoothstep(r_base, r_base - 0.7, dist)

# ------------------------------------------------------------------ міські мури

func _outward(a: Vector2, b: Vector2) -> Vector2:
	var along := (b - a).normalized()
	var out := Vector2(-along.y, along.x)
	if out.dot((a + b) * 0.5 - CENTRE) < 0.0:
		out = -out
	return out

func _build_town_walls() -> void:
	for seg: Dictionary in world.town_wall:
		var a := Vector2(seg.a[0], seg.a[1])
		var b := Vector2(seg.b[0], seg.b[1])
		var out := _outward(a, b)
		var pieces := maxi(1, ceili(a.distance_to(b) / 8.0))
		for i in pieces:
			_wall_piece(a.lerp(b, float(i) / pieces), a.lerp(b, float(i + 1) / pieces), out)

func _wall_piece(p0: Vector2, p1: Vector2, out: Vector2) -> void:
	var mid := (p0 + p1) * 0.5
	var along := (p1 - p0).normalized()
	var length := p0.distance_to(p1) + 0.06
	var yaw := atan2(-along.y, along.x)
	var low := minf(ground(p0.x, p0.y), ground(p1.x, p1.y)) - 0.6
	var top := ground(mid.x, mid.y) + WALL_H
	var c := Vector3(mid.x, (top + low) * 0.5, mid.y)
	var body := Vector3(length, top - low, WALL_W)
	geo.box(m.wall, c, body, yaw)
	geo.add_box_shape(c, body, yaw)
	# цоколь, карниз із доріжкою вартових, бортик усередині
	geo.box(m.slate, Vector3(mid.x, ground(mid.x, mid.y) + 0.3, mid.y), Vector3(length, 0.6, WALL_W + 0.34), yaw)
	geo.box(m.wall_cap, Vector3(mid.x, top + 0.12, mid.y), Vector3(length, 0.24, WALL_W + 0.5), yaw)
	var inner := mid - out * (WALL_W * 0.5)
	geo.box(m.wall_cap, Vector3(inner.x, top + 0.4, inner.y), Vector3(length, 0.34, 0.24), yaw)
	# зубці по зовнішньому краю
	var count := maxi(1, floori(length / 1.7))
	for k in count:
		var at := p0.lerp(p1, (k + 0.5) / float(count)) + out * (WALL_W * 0.5 + 0.02)
		geo.box(m.wall_cap, Vector3(at.x, top + 0.58, at.y), Vector3(0.95, 0.7, 0.42), yaw)

func _build_towers() -> void:
	for tw: Dictionary in world.towers:
		var pos := Vector2(tw.x, tw.z)
		var kind := String(tw.kind)
		var radius := 2.5 if kind == "gate" else (2.4 if kind == "corner" else 2.0)
		var height := 7.2 if kind == "gate" else (6.6 if kind == "corner" else 5.8)
		var roof: Dictionary = m.roof_blue if kind == "gate" else m.roof_red
		_tower(pos, radius, height, roof, kind == "gate")

## Кругла вежа: цоколь, стовбур, виступ із зубцями, шатро з прапорцем, бійниці назовні.
func _tower(pos: Vector2, radius: float, height: float, roof: Dictionary, gate: bool) -> void:
	var y := ground(pos.x, pos.y) - 0.4
	var base := Vector3(pos.x, y, pos.y)
	geo.cylinder(m.slate, base, radius + 0.42, radius + 0.32, 1.1, 16, 0.0, false)
	geo.ring_up(m.slate, base + Vector3(0, 1.1, 0), radius, radius + 0.32, 16)
	geo.cylinder(m.wall, base, radius + 0.08, radius - 0.04, height + 0.4, 16, 0.0, false)
	geo.add_cylinder_shape(base, radius + 0.12, height + 0.4)
	var top := y + height + 0.4
	geo.cylinder(m.wall_cap, Vector3(pos.x, top - 0.45, pos.y), radius - 0.04, radius + 0.38, 0.45, 16, 0.0, false)
	geo.ring_up(m.wall_cap, Vector3(pos.x, top, pos.y), radius - 0.5, radius + 0.38, 16)
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		var p := pos + Vector2(sin(a), cos(a)) * (radius + 0.2)
		geo.box(m.wall_cap, Vector3(p.x, top + 0.32, p.y), Vector3(0.85, 0.64, 0.34), a)
	# шатро
	var cone := 3.6 if gate else 3.0
	geo.cylinder(roof, Vector3(pos.x, top + 0.1, pos.y), radius + 0.12, 0.06, cone, 14, 0.0, false)
	var tip := top + 0.1 + cone
	geo.cylinder(m.gold, Vector3(pos.x, tip - 0.15, pos.y), 0.16, 0.04, 0.5, 8)
	geo.box(m.wood, Vector3(pos.x, tip + 0.75, pos.y), Vector3(0.08, 1.1, 0.08))
	var flag: Dictionary = m.banner_blue if gate else m.banner_red
	geo.box(flag, Vector3(pos.x + 0.48, tip + 1.02, pos.y), Vector3(0.9, 0.5, 0.04))
	# бійниці назовні
	var out := (pos - CENTRE).normalized()
	var face := atan2(out.x, out.y)
	for off in [-0.55, 0.55]:
		var a2: float = face + float(off)
		var s := pos + Vector2(sin(a2), cos(a2)) * (radius + 0.02)
		geo.box(m.town_dark, Vector3(s.x, y + height * 0.62, s.y), Vector3(0.18, 0.85, 0.1), a2)

## Брама: місток із зубцями між двома вежами, піднята решітка, стяги й золотий герб з обох боків.
func _build_gates() -> void:
	for g: Dictionary in world.gates:
		var at := Vector2(g.x, g.z)
		var z_axis := String(g.axis) == "z"
		var span := Vector2(1.0, 0.0) if z_axis else Vector2(0.0, 1.0)
		var through := Vector2(0.0, 1.0) if z_axis else Vector2(1.0, 0.0)
		var yaw := 0.0 if z_axis else PI * 0.5
		var y := ground(at.x, at.y)
		var c := func(s: float, h: float, t: float) -> Vector3:
			var p := at + span * s + through * t
			return Vector3(p.x, y + h, p.y)
		geo.box(m.wall, c.call(0.0, 5.45, 0.0), Vector3(12.6, 1.3, 2.1), yaw, true)
		geo.box(m.wall_cap, c.call(0.0, 6.2, 0.0), Vector3(12.6, 0.22, 2.45), yaw)
		for side in [-1.0, 1.0]:
			geo.box(m.wall, c.call(side * 5.55, 4.45, 0.0), Vector3(1.2, 0.75, 2.0), yaw, true)
			geo.box(m.wall, c.call(side * 4.7, 4.65, 0.0), Vector3(0.7, 0.35, 2.0), yaw, true)
		for k in 7:
			var s := -4.9 + 9.8 * k / 6.0
			for face in [-1.0, 1.0]:
				geo.box(m.wall_cap, c.call(s, 6.63, face * 1.0), Vector3(0.85, 0.62, 0.4), yaw)
		# решітка, піднята вгору
		for k in 13:
			var s := -4.2 + 8.4 * k / 12.0
			geo.box(m.iron, c.call(s, 4.45, 0.0), Vector3(0.09, 0.9, 0.09), yaw)
		geo.box(m.iron, c.call(0.0, 4.2, 0.0), Vector3(8.6, 0.09, 0.09), yaw)
		# стяги й герб з обох боків містка
		for face in [-1.0, 1.0]:
			for side in [-1.0, 1.0]:
				_banner(c.call(side * 3.3, 6.05, face * 1.14), yaw, m.banner_blue, 1.25, 2.5)
			_disc_facing(m.gold, c.call(0.0, 5.45, face * 1.08), through * face, 0.62, 16)
			_disc_facing(m.banner_blue, c.call(0.0, 5.45, face * 1.1), through * face, 0.4, 16)

## Полотнище з золотою перекладиною: top — верхній край посередині.
func _banner(top: Vector3, yaw: float, cloth: Dictionary, width: float, height: float, into = null) -> void:
	var g = into if into != null else geo
	g.box(m.gold, top + Vector3(0, 0.04, 0), Vector3(width + 0.2, 0.09, 0.1), yaw)
	g.box(cloth, top + Vector3(0, -height * 0.45, 0), Vector3(width, height * 0.9, 0.05), yaw)
	var right := Basis(Vector3.UP, yaw) * Vector3(width * 0.5, 0.0, 0.0)
	var low := top + Vector3(0, -height * 0.9, 0)
	var tip := top + Vector3(0, -height - 0.16, 0)
	var forward := Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, 0.03)
	for side in [-1.0, 1.0]:
		var o: Vector3 = forward * float(side)
		g.tri(cloth, low - right + o, tip + o, low + o, top - o * 8.0)
		g.tri(cloth, low + o, tip + o, low + right + o, top - o * 8.0)
	g.box(m.gold, top + Vector3(0, -height * 0.42, 0), Vector3(width * 0.42, width * 0.42, 0.09), yaw)

## Плоский диск, повернутий лицем у напрямку facing (по горизонталі).
func _disc_facing(mat: Dictionary, center: Vector3, facing: Vector2, radius: float, sides: int) -> void:
	var n := Vector3(facing.x, 0.0, facing.y).normalized()
	var right := Vector3.UP.cross(n)
	for k in sides:
		var a0 := TAU * k / float(sides)
		var a1 := TAU * (k + 1) / float(sides)
		var p0 := center + right * cos(a0) * radius + Vector3.UP * sin(a0) * radius
		var p1 := center + right * cos(a1) * radius + Vector3.UP * sin(a1) * radius
		geo.tri(mat, center, p0, p1, center - n)

# ------------------------------------------------------------------ будинки

func _build_houses() -> void:
	for h: Dictionary in world.houses:
		var spec: Dictionary = (h.spec as Dictionary).duplicate()
		var house_name := String(h.name)
		spec["name"] = house_name
		var pos := Vector3(h.pos[0], h.y, h.pos[1])
		var yaw := deg_to_rad(float(h.yaw))
		var node: Node3D = HouseKit2.build(spec)
		node.transform = Transform3D(Basis(Vector3.UP, yaw), pos)
		var cell: Vector2i = host.cell_of_xz(pos.x, pos.z)
		# палітра будинку: той самий меш стіни/даху в потрібному кольорі
		bake.overrides = HousePalette.overrides(spec.get("pal", {}))
		bake.add_node(node, cell, GeoLib.origin_of(cell), BakeLib.ERROR_HOUSE, true)
		bake.overrides = {}
		var boxes: Array = node.get_meta("boxes", [])
		node.free()
		var basis := Basis(Vector3.UP, yaw)
		for bx: Dictionary in boxes:
			var wc := pos + basis * Vector3(float(bx.cx), 0.0, float(bx.cz))
			var size := Vector3(float(bx.hx) * 2.0, float(bx.h), float(bx.hz) * 2.0)
			geo.add_box_shape(wc + Vector3(0.0, size.y * 0.5, 0.0), size, yaw)
			house_boxes.append([Vector2(wc.x, wc.z), Vector2(float(bx.hx), float(bx.hz)), yaw, house_name])

func house(house_name: String) -> Dictionary:
	for h: Dictionary in world.houses:
		if String(h.name) == house_name:
			return h
	return {}

## Паперть із колонами перед головною будівлею (фасадом на південь): поміст, колони, балка з написом,
## фронтон із гербом і дах із черепиці.
func _build_portico(house_name: String, half_w: float, columns: int, banner: String, roof: String, title: String) -> void:
	var h := house(house_name)
	if h.is_empty():
		warnings.append("немає будівлі " + house_name)
		return
	var cx: float = h.pos[0]
	var front: float = float(h.pos[1]) + float((h.spec.blocks[0] as Dictionary).d) + 0.1
	var col_z := front + 2.6
	var y := ground(cx, col_z)
	geo.box(m.marble, Vector3(cx, y + 0.02, front + 1.45), Vector3(half_w * 2.0 + 1.0, 0.16, 3.1))
	for k in columns:
		var x := cx - half_w + 0.45 + (half_w * 2.0 - 0.9) * k / float(columns - 1)
		_column(Vector3(x, y, col_z), 3.9, 0.3)
	var beam_y := y + 4.28
	geo.box(m.marble, Vector3(cx, beam_y, col_z), Vector3(half_w * 2.0 + 0.2, 0.56, 0.72), 0.0, true)
	for side in [-1.0, 1.0]:
		geo.box(m.marble, Vector3(cx + side * (half_w - 0.3), beam_y, (front + col_z) * 0.5), Vector3(0.42, 0.5, col_z - front), 0.0, true)
	# фронтон і дах
	var eave := beam_y + 0.3
	var rise := 1.5
	var zf := col_z + 0.38
	var left := Vector3(cx - half_w - 0.25, eave, zf)
	var right := Vector3(cx + half_w + 0.25, eave, zf)
	var apex := Vector3(cx, eave + rise, zf)
	geo.tri(m.marble, left, right, apex, Vector3(cx, eave, zf - 1.0))
	var back := Vector3(0.0, 0.0, front - zf)
	var up := Vector3(0.0, 0.1, 0.0)
	geo.quad(m[roof], left + up, apex + up, apex + back + up, left + back + up, Vector3(cx, eave - 3.0, col_z))
	geo.quad(m[roof], apex + up, right + up, right + back + up, apex + back + up, Vector3(cx, eave - 3.0, col_z))
	_disc_facing(m.gold, Vector3(cx, eave + 0.55, zf + 0.03), Vector2(0, 1), 0.46, 18)
	_disc_facing(m[banner], Vector3(cx, eave + 0.55, zf + 0.05), Vector2(0, 1), 0.3, 18)
	_disc_facing(m.gold, Vector3(cx, eave + 0.55, zf + 0.07), Vector2(0, 1), 0.13, 12)
	# напис на балці
	add_sign(title, Vector3(cx, beam_y, col_z + 0.39), 0.0, 0.0065)
	# стяги на крайніх колонах
	for side in [-1.0, 1.0]:
		_banner(Vector3(cx + side * (half_w + 0.55), y + 3.85, col_z + 0.1), 0.0, m[banner], 0.9, 2.3)

## Колона: підніжжя, стовбур, капітель; колайдер — стовбур.
func _column(base: Vector3, height: float, radius: float, mat_key: String = "marble") -> void:
	geo.box(m[mat_key], base + Vector3(0, 0.18, 0), Vector3(radius * 2.7, 0.36, radius * 2.7))
	geo.cylinder(m[mat_key], base + Vector3(0, 0.36, 0), radius, radius * 0.86, height - 0.7, 12, 0.0, false)
	geo.cylinder(m[mat_key], base + Vector3(0, height - 0.36, 0), radius * 0.9, radius * 1.3, 0.18, 12, 0.0, false)
	geo.box(m[mat_key], base + Vector3(0, height - 0.09, 0), Vector3(radius * 2.7, 0.18, radius * 2.7), 0.0, true)
	geo.add_cylinder_shape(base, radius * 1.15, height)

# ------------------------------------------------------------------ фонтан

func _build_fountain() -> void:
	var f: Dictionary = world.fountain
	var at := Vector3(f.pos[0], f.y, f.pos[1])
	# рівне кам'яне покриття довкола (лише візуальне, вровень із землею)
	geo.ring_up(m.slate, at + Vector3(0, 0.04, 0), 4.0, 4.45, 32)
	geo.ring_up(m.marble, at + Vector3(0, 0.05, 0), 7.4, 7.9, 40)
	# чаша: зовнішня стінка, облямівка, внутрішня стінка, дно
	geo.cylinder(m.marble, at + Vector3(0, 0.0, 0), 3.85, 3.75, 1.12, 20, 0.0, false)
	geo.ring_up(m.stone, at + Vector3(0, 1.12, 0), 3.1, 3.9, 20)
	geo.cylinder(m.marble, at + Vector3(0, 0.3, 0), 3.1, 3.1, 0.82, 20, 0.0, false, true)
	geo.disc_up(m.slate, at + Vector3(0, 0.3, 0), 3.1, 20)
	# колона, середня чаша, верхня колонка, мала чаша, маківка
	geo.cylinder(m.marble, at + Vector3(0, 0.3, 0), 0.75, 0.5, 1.7, 12)
	geo.cylinder(m.marble, at + Vector3(0, 1.9, 0), 0.5, 1.7, 0.5, 16, 0.0, false)
	geo.cylinder(m.marble, at + Vector3(0, 2.1, 0), 1.7, 1.7, 0.3, 16, 0.0, false, true)
	geo.ring_up(m.stone, at + Vector3(0, 2.4, 0), 1.45, 1.85, 16)
	geo.disc_up(m.slate, at + Vector3(0, 2.1, 0), 1.7, 16)
	geo.cylinder(m.marble, at + Vector3(0, 2.1, 0), 0.3, 0.22, 1.35, 10)
	geo.cylinder(m.marble, at + Vector3(0, 3.35, 0), 0.25, 0.75, 0.3, 12, 0.0, false)
	geo.cylinder(m.gold, at + Vector3(0, 3.65, 0), 0.26, 0.04, 0.34, 10)
	# колайдер — точно по видимій облямівці
	geo.add_cylinder_shape(at, 3.9, 1.14)
	geo.add_cylinder_shape(at + Vector3(0, 1.14, 0), 0.8, 2.6)
	# вода (живі вузли) і мітка для бризок
	for entry: Array in [[3.05, 0.98], [1.42, 2.3]]:
		var disk := CylinderMesh.new()
		disk.top_radius = entry[0]
		disk.bottom_radius = entry[0]
		disk.height = 0.02
		disk.radial_segments = 20
		disk.rings = 1
		disk.material = _water_material()
		var node := MeshInstance3D.new()
		node.name = "Water_%d" % int(entry[1] * 10.0)
		node.mesh = disk
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_live(node, at + Vector3(0, float(entry[1]), 0))
	add_fx("spray", at + Vector3(0, 3.7, 0))

var _water: ShaderMaterial

func _water_material() -> ShaderMaterial:
	if _water != null:
		return _water
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode cull_back, specular_disabled;
uniform vec3 deep : source_color = vec3(0.05, 0.32, 0.42);
uniform vec3 shallow : source_color = vec3(0.32, 0.72, 0.78);
void fragment() {
	vec2 p = UV * 7.0;
	float w = sin(p.x * 2.3 + TIME * 1.6) * sin(p.y * 2.1 - TIME * 1.3) + 0.5 * sin((p.x + p.y) * 3.7 + TIME * 2.2);
	ALBEDO = mix(deep, shallow, 0.45 + 0.25 * w);
	ROUGHNESS = 0.1;
	EMISSION = ALBEDO * 0.2;
}"""
	_water = ShaderMaterial.new()
	_water.shader = shader
	return _water

# ------------------------------------------------------------------ узвишшя, портал, колонада

func _build_portal() -> void:
	var p: Dictionary = world.portal
	var d: Dictionary = world.dais
	var at := Vector3(p.pos[0], p.y, p.pos[1])     # верх узвишшя
	var r_top := float(d.r_top)
	var r_base := float(d.r_base)
	var rise := float(d.rise)
	var low := at.y - rise
	# чотири широкі круглі сходинки з усіх боків
	var steps := 4
	for i in steps:
		var r_out := r_base - (r_base - r_top) * float(i) / steps
		var r_in := r_base - (r_base - r_top) * float(i + 1) / steps
		var top := low + rise * float(i + 1) / steps
		geo.cylinder(m.marble, Vector3(at.x, top - rise / steps - 0.2, at.z), r_out, r_out, rise / steps + 0.2, 40, 0.0, false)
		geo.ring_up(m.marble if i % 2 == 0 else m.stone, Vector3(at.x, top, at.z), r_in, r_out, 40)
	# майданчик: бруківка, кам'яне кільце й світне коло рун
	geo.disc_up(m.cobble, at + Vector3(0, 0.005, 0), r_top, 40)
	geo.ring_up(m.slate, at + Vector3(0, 0.012, 0), 3.7, 4.35, 40)
	geo.ring_up(m.portal_rune, at + Vector3(0, 0.02, 0), 4.5, 4.66, 40)
	for k in 12:
		var a := TAU * k / 12.0
		geo.box(m.portal_rune, at + Vector3(sin(a) * 4.02, 0.025, cos(a) * 4.02), Vector3(0.14, 0.02, 0.4), a)
	# арка: рама з набору (під неї підігнаний вихор), довкола — пілони й велика арка з клинів
	prop(V + "DoorFrame_Round_Brick.gltf", at.x, at.z, 0.0, 1.75, {"y": at.y + 0.03})
	for side in [-1.0, 1.0]:
		var x: float = at.x + side * 1.95
		geo.box(m.stone, Vector3(x, at.y + 0.3, at.z), Vector3(1.15, 0.6, 1.35))
		geo.box(m.stone, Vector3(x, at.y + 2.6, at.z), Vector3(0.85, 4.1, 0.95))
		geo.box(m.marble, Vector3(x, at.y + 4.78, at.z), Vector3(1.1, 0.3, 1.2), 0.0, true)
		geo.add_box_shape(Vector3(x, at.y + 2.4, at.z), Vector3(0.95, 4.8, 1.05))
		for k in 4:
			geo.box(m.portal_rune, Vector3(x, at.y + 1.2 + k * 0.85, at.z + 0.485), Vector3(0.22, 0.34, 0.03))
	geo.arch(m.stone, at + Vector3(0, 4.9, 0), 1.5, 2.4, 0.9, 13)
	_disc_facing(m.gold, at + Vector3(0, 7.35, 0.1), Vector2(0, 1), 0.34, 12)
	_disc_facing(m.portal_rune, at + Vector3(0, 7.35, 0.14), Vector2(0, 1), 0.22, 12)
	# жаровні по кутах площі
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_brazier(Vector2(at.x + sx * 8.8, at.z + sz * 8.8))
	# колонада позаду порталу (на північ) із балками — прохід посередині веде до північної брами
	for side in [-1.0, 1.0]:
		var prev := Vector3.ZERO
		for k in 4:
			var a := deg_to_rad(27.0 + 15.0 * k) * float(side)
			var cx := at.x + sin(a) * 13.2
			var cz := at.z - cos(a) * 13.2
			var cy := ground(cx, cz)
			_column(Vector3(cx, cy, cz), 5.2, 0.46)
			var cap := Vector3(cx, cy + 5.4, cz)
			if k > 0:
				var mid := (prev + cap) * 0.5
				var dir := cap - prev
				geo.box(m.marble, mid, Vector3(dir.length() + 0.5, 0.42, 0.8), atan2(-dir.z, dir.x), true)
				geo.box(m.slate, mid + Vector3(0, 0.3, 0), Vector3(dir.length() + 0.6, 0.18, 0.95), atan2(-dir.z, dir.x))
			prev = cap
		var first := deg_to_rad(27.0) * float(side)
		var fx := at.x + sin(first) * 13.2
		var fz := at.z - cos(first) * 13.2
		_banner(Vector3(fx, ground(fx, fz) + 4.6, fz + 0.52), 0.0, m.banner_blue, 0.85, 2.6)

## Жаровня на кам'яному стовпчику: вогонь — мітка шматка.
func _brazier(pos: Vector2) -> void:
	var y := ground(pos.x, pos.y)
	_pier(pos, y, 0.8, 1.25)
	geo.cylinder(m.iron, Vector3(pos.x, y + 1.4, pos.y), 0.2, 0.52, 0.34, 12)
	geo.disc_up(m.coal, Vector3(pos.x, y + 1.7, pos.y), 0.47, 12)
	add_fx("fire", Vector3(pos.x, y + 1.78, pos.y))

## Кам'яний стовп із шапкою; колайдер — сам стовп.
func _pier(pos: Vector2, base_y: float, width: float, height: float, mat_key: String = "stone") -> void:
	var c := Vector3(pos.x, base_y + height * 0.5 - 0.05, pos.y)
	geo.box(m[mat_key], c, Vector3(width, height + 0.05, width))
	geo.add_box_shape(c, Vector3(width, height + 0.05, width))
	geo.box(m[mat_key], Vector3(pos.x, base_y + height + 0.07, pos.y), Vector3(width + 0.22, 0.14, width + 0.22))

# ------------------------------------------------------------------ допоміжне для реквізиту

## Модель із теки (повний шлях або з префіксом): ставимо в шматок, зливаємо; опційно колайдер.
## opts: y (абсолютна висота), dy, center (pos — центр габариту), collide ("box"|"cyl"|"none"), shrink, err, fade,
## basis (довільний поворот замість yaw — для лежачих і прихилених речей).
func prop(path: String, x: float, z: float, yaw: float = 0.0, scale: float = 1.0, opts: Dictionary = {}) -> Dictionary:
	var full := path
	if not path.begins_with("res://"):
		full = P + path + ".gltf"
	var scene: PackedScene = _scene_cache.get(full)
	if scene == null:
		if not ResourceLoader.exists(full):
			warnings.append("немає моделі " + full)
			return {}
		scene = load(full) as PackedScene
		_scene_cache[full] = scene
	var node := scene.instantiate() as Node3D
	var box: AABB = bake.bounds_of(node)
	var y: float = float(opts.get("y", ground(x, z))) + float(opts.get("dy", 0.0))
	var yaw_basis: Basis = opts.get("basis", Basis(Vector3.UP, yaw))
	var origin := Vector3(x, y, z)
	if opts.get("center", false):
		var c := box.get_center()
		origin -= yaw_basis * Vector3(c.x * scale, 0.0, c.z * scale)
	node.transform = Transform3D(yaw_basis * Basis.from_scale(Vector3.ONE * scale), origin)
	var cell: Vector2i = host.cell_of_xz(origin.x, origin.z)
	bake.add_node(node, cell, GeoLib.origin_of(cell), float(opts.get("err", BakeLib.ERROR_PROP)), bool(opts.get("fade", false)))
	node.free()
	var size := box.size * scale
	var center := origin + yaw_basis * (box.get_center() * scale)
	occupied_circles.append([Vector2(center.x, center.z), maxf(size.x, size.z) * 0.5])
	var collide: String = opts.get("collide", "none")
	var shrink: float = float(opts.get("shrink", 0.92))
	if collide == "box":
		geo.add_box_shape(center, Vector3(size.x * shrink, size.y, size.z * shrink), yaw)
	elif collide == "cyl":
		var radius := maxf(size.x, size.z) * 0.5 * shrink
		geo.add_cylinder_shape(Vector3(center.x, origin.y + box.position.y * scale, center.z), radius, size.y)
	return {"origin": origin, "center": center, "size": size, "top": origin.y + (box.position.y + box.size.y) * scale, "yaw": yaw}

## ЗБРОЯ НА СТІЙЦІ. Стійка — двобічна «А»-рама з виїмками на косих рейках; зброя стоїть
## у виїмках з обох боків, спираючись на рейку (по три на бік; перші три з arms — на
## одному боці, наступні три — на іншому). arms: назви з STAND_ARMS; порожній список —
## мечі, сокири й кирка. Повертає те, що повернув prop() для самої стійки.
const KK := "res://assets/models/weapons/kaykit/"
const STAND_NOTCHES := [-0.44, -0.09, 0.26]        # виїмки вздовж рейки (місцеві x)
const STAND_BASE_Z := 0.43                          # де низ зброї стоїть на підлозі
const STAND_REST := Vector2(0.88, 0.13)             # де зброя лягає на рейку: висота, відстань від осі

func weapon_stand(x: float, z: float, yaw: float, arms: Array = []) -> Dictionary:
	var info := prop(P + "WeaponStand.gltf", x, z, yaw, 1.0, {"collide": "box", "center": true})
	if info.is_empty():
		return info
	if arms.is_empty():
		arms = ["sword", "axe", "sword", "pick", "axe", "sword"]
	var yaw_basis := Basis(Vector3.UP, yaw)
	var origin: Vector3 = info["origin"]
	var lean := atan2(STAND_BASE_Z - STAND_REST.y, STAND_REST.x - 0.02)
	var table := {
		"sword": [P + "Sword_Bronze.gltf", 1.0, Basis.IDENTITY],
		"axe": [P + "Axe_Bronze.gltf", 1.0, Basis.IDENTITY],
		"pick": [P + "Pickaxe_Bronze.gltf", 0.95, Basis.IDENTITY],
		"spear": [KK + "spear_A.gltf", 0.5, Basis.IDENTITY],
		"halberd": [KK + "halberd.gltf", 0.5, Basis.IDENTITY],
		"bow": [KK + "bow_B.gltf", 0.55, Basis(Vector3(0, 0, 1), PI * 0.5)],
	}
	for k in mini(arms.size(), STAND_NOTCHES.size() * 2):
		var side := 1.0 if k < STAND_NOTCHES.size() else -1.0
		var notch: float = STAND_NOTCHES[k % STAND_NOTCHES.size()] * side
		var spec: Array = table.get(String(arms[k]), table["sword"])
		var path: String = spec[0]
		var scale: float = spec[1]
		var pre: Basis = spec[2]
		var scene: PackedScene = _scene_cache.get(path)
		if scene == null:
			if not ResourceLoader.exists(path):
				warnings.append("немає моделі " + path)
				continue
			scene = load(path) as PackedScene
			_scene_cache[path] = scene
		var node := scene.instantiate() as Node3D
		var box: AABB = Transform3D(pre, Vector3.ZERO) * bake.bounds_of(node)
		node.free()
		var tilt := yaw_basis * Basis(Vector3.RIGHT, -side * lean)
		var bottom := Vector3(box.get_center().x, box.position.y, box.get_center().z) * scale
		var base := origin + yaw_basis * Vector3(notch, 0.03, side * STAND_BASE_Z)
		var at := base - tilt * bottom
		prop(path, at.x, at.z, yaw, scale, {"basis": tilt * pre, "y": at.y})
	return info

func add_fx(kind: String, pos: Vector3) -> void:
	var cell: Vector2i = host.cell_of_xz(pos.x, pos.z)
	var mk := Marker3D.new()
	mk.name = "%s_%d" % [kind, _fx_count]
	_fx_count += 1
	mk.set_meta(&"fx", kind)
	mk.position = host.local_of(cell, pos.x, pos.y, pos.z)
	if not fx_nodes.has(cell):
		fx_nodes[cell] = []
	fx_nodes[cell].append(mk)

func add_live(node: Node3D, pos: Vector3) -> void:
	var cell: Vector2i = host.cell_of_xz(pos.x, pos.z)
	node.position = host.local_of(cell, pos.x, pos.y, pos.z)
	if not live_nodes.has(cell):
		live_nodes[cell] = []
	live_nodes[cell].append(node)

## Вивіска-напис (кремові літери з темною обводкою), повернута на yaw (0 — на південь).
func add_sign(text: String, pos: Vector3, yaw: float, pixel: float = 0.006) -> void:
	add_live(make_sign(text, yaw, pixel), pos)

## Той самий напис, але вузол віддаємо тому, хто кличе (вивіски залів ховаються разом із дахом).
func make_sign(text: String, yaw: float, pixel: float = 0.006) -> Label3D:
	if _sign_font == null:
		var bold := FontVariation.new()
		bold.base_font = load(FONT)
		bold.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 850}
		_sign_font = bold
	var label := Label3D.new()
	label.name = "Sign_%d" % _fx_count
	_fx_count += 1
	label.text = text
	label.font = _sign_font
	label.font_size = 72
	label.pixel_size = pixel
	label.modulate = Color(1.0, 0.93, 0.72)
	label.outline_modulate = Color(0.2, 0.11, 0.05)
	label.outline_size = 16
	label.rotation.y = yaw
	label.visibility_range_end = 45.0
	return label

## Точка перед жителем: fwd м уперед, left м ліворуч (збігається з world_layout.station()).
func npc_rel(id: String, fwd: float, left: float) -> Vector2:
	for n: Dictionary in world.npcs:
		if n.id == id:
			var yaw: float = n.yaw
			var p := Vector2(n.pos[0], n.pos[1])
			return p + Vector2(sin(yaw), cos(yaw)) * fwd + Vector2(cos(yaw), -sin(yaw)) * left
	return Vector2.ZERO

func npc_yaw(id: String) -> float:
	for n: Dictionary in world.npcs:
		if n.id == id:
			return float(n.yaw)
	return 0.0

## Чи зайнята точка містом (будинок, реквізит, мур, вежа, фонтан, узвишшя, ятка): рослинність туди не ставимо.
func is_occupied(x: float, z: float, margin: float) -> bool:
	var p := Vector2(x, z)
	if inside_house(x, z, margin + 0.4) != "":
		return true
	for c: Array in occupied_circles:
		if p.distance_to(c[0]) < float(c[1]) + margin:
			return true
	var fountain: Dictionary = world.fountain
	if p.distance_to(Vector2(fountain.pos[0], fountain.pos[1])) < 7.9 + margin:
		return true
	var d: Dictionary = world.dais
	if p.distance_to(Vector2(float(d.x), float(d.z))) < 15.0 + margin:
		return true
	for tw: Dictionary in world.towers:
		if p.distance_to(Vector2(tw.x, tw.z)) < 3.2 + margin:
			return true
	for seg: Dictionary in world.town_wall:
		var closest := Geometry2D.get_closest_point_to_segment(p, Vector2(seg.a[0], seg.a[1]), Vector2(seg.b[0], seg.b[1]))
		if p.distance_to(closest) < WALL_W * 0.5 + 0.8 + margin:
			return true
	for s: Dictionary in world.stalls:
		if p.distance_to(Vector2(s.x, s.z)) < 2.6 + margin:
			return true
	return false

## Чи точка потрапляє в будинок (з запасом) — для попереджень про накладання.
func inside_house(x: float, z: float, margin: float) -> String:
	for hb: Array in house_boxes:
		var c: Vector2 = hb[0]
		var half: Vector2 = hb[1]
		var yaw: float = hb[2]
		var d := Vector2(x, z) - c
		var lx := d.x * cos(yaw) - d.y * sin(yaw)
		var lz := d.x * sin(yaw) + d.y * cos(yaw)
		if absf(lx) <= half.x + margin and absf(lz) <= half.y + margin:
			return String(hb[3])
	return ""

# ------------------------------------------------------------------ вихід у шматки

func _finish() -> void:
	halls.finish()
	var cells := {}
	for cell in bake.zones.keys():
		cells[cell] = true
	for cell in geo.shapes.keys():
		cells[cell] = true
	for cell in fx_nodes.keys():
		cells[cell] = true
	for cell in live_nodes.keys():
		cells[cell] = true
	var heaviest := 0
	for cell: Vector2i in cells:
		var small: Node3D = bake.build_tiles_for(cell, "detail")
		if small != null:
			small.name = "TownDetail"
			host.add_extra(cell, small)
		var town: Node3D = bake.build_tiles_for(cell, "main")
		if town != null:
			town.name = "Town"
			host.add_extra(cell, town)
			var tris := 0
			var surfaces := 0
			for visual: MeshInstance3D in town.get_children():
				for s in visual.mesh.get_surface_count():
					surfaces += 1
					tris += floori((visual.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3.0)
			heaviest = maxi(heaviest, tris)
			print("TOWN шматок ", cell, ": плиток ", town.get_child_count(), ", поверхонь ", surfaces, ", трикутників ", tris)
		if geo.shapes.has(cell):
			var body := StaticBody3D.new()
			body.name = "TownBodies"
			var i := 0
			for pair: Array in geo.shapes[cell]:
				var cs := CollisionShape3D.new()
				cs.name = "S%d" % i
				cs.shape = pair[0]
				cs.transform = pair[1]
				body.add_child(cs)
				i += 1
			host.add_extra(cell, body)
		if fx_nodes.has(cell):
			var group := Node3D.new()
			group.name = "Fx"
			for n: Node3D in fx_nodes[cell]:
				group.add_child(n)
			host.add_extra(cell, group)
		if live_nodes.has(cell):
			for n: Node3D in live_nodes[cell]:
				host.add_extra(cell, n)
	print("TOWN: найважчий шматок ", heaviest, " трикутників")
