extends RefCounted

## РЕКВІЗИТ МІСТА: усе стоїть там, де його використовують, і не заважає ходити.
## Ринок із кольоровими ятками, Аукціон із дошкою оголошень, скриня банку, кузня під навісом,
## двір Наставниці, садок алхіміка, таверна, алея героїв, ліхтарі, клумби й живоплоти.
## Вулиці лишаються вільними: речі — біля стін і по краях площ.

const P := "res://assets/models/haven/props/"
const V := "res://assets/models/haven/village/"
const N := "res://assets/models/haven/nature/"
const CLOTH := "res://assets/textures/world/kit/cloth_plain.png"

## Кольори навісів яток.
const CANOPY := {
	"red": Color(0.8, 0.2, 0.16), "blue": Color(0.22, 0.4, 0.78), "green": Color(0.26, 0.58, 0.3),
	"gold": Color(0.92, 0.68, 0.18), "violet": Color(0.5, 0.26, 0.66),
}

var t                      # TownPhase
var geo
var m: Dictionary
var rng := RandomNumberGenerator.new()

func _init(phase) -> void:
	t = phase
	geo = phase.geo
	m = phase.m
	rng.seed = 4242

func build() -> void:
	_collect_awnings()
	_paving()
	_street_life()
	_shopfronts()
	_festive_strings()
	_fountain_ring()
	_market()
	_auction_front()
	_bank_front()
	_smithy()
	_training_yard()
	_elder()
	_sage()
	_tavern()
	_home()
	_alley()
	_gate_yards()
	_hedges()
	_lamps()
	_well()
	_door_clutter()

# ------------------------------------------------------------------ допоміжне

func ground(x: float, z: float) -> float:
	return t.ground(x, z)

func put(model: String, x: float, z: float, yaw_deg: float = 0.0, scale: float = 1.0, collide: String = "none", extra: Dictionary = {}) -> Dictionary:
	var opts := extra.duplicate()
	opts["collide"] = collide
	return t.prop(model, x, z, deg_to_rad(yaw_deg), scale, opts)

## Модель, поставлена на поверхню іншої (стіл, прилавок): y — верх опори.
func on_top(model: String, x: float, z: float, top_y: float, yaw_deg: float = 0.0, scale: float = 1.0) -> Dictionary:
	return t.prop(model, x, z, deg_to_rad(yaw_deg), scale, {"y": top_y})

## Навіси крамниць: [середина стіни, напрям назовні, вздовж стіни, пів ширини].
var _awnings: Array = []
const AWNING_DEPTH := 1.19

func _collect_awnings() -> void:
	for h: Dictionary in t.world.houses:
		if not _has_awning(String(h.name)):
			continue
		var main: Dictionary = (h.spec.blocks as Array)[0]
		var yaw := deg_to_rad(float(h.yaw))
		var front := Vector2(sin(yaw), cos(yaw))
		var face := Vector2(float(h.pos[0]), float(h.pos[1])) + front * float(main.d)
		_awnings.append([face, front, Vector2(cos(yaw), -sin(yaw)), float(main.w) - 0.3])

func _has_awning(house_name: String) -> bool:
	return house_name.begins_with("en_") or house_name.begins_with("al_") or house_name.begins_with("mid_")

## Наскільки відсунути річ, щоб вона вийшла з-під навісу (нуль — і так не під ним): ліхтарі,
## стовпи гірлянд і вазонії не повинні його пробивати.
func _awning_push(x: float, z: float, margin: float) -> Vector2:
	var start := Vector2(x, z)
	var p := start
	for a: Array in _awnings:
		var offset: Vector2 = p - (a[0] as Vector2)
		var out := offset.dot(a[1])
		if out > -margin and out < AWNING_DEPTH + margin and absf(offset.dot(a[2])) < float(a[3]) + margin:
			p += (a[1] as Vector2) * (AWNING_DEPTH + margin - out)
	return p - start

## Кам'яна вазонія з кущем у квітах (або деревцем).
func _planter(px: float, pz: float, size: float, plant: String, scale: float, collide: bool = true) -> void:
	var push := _awning_push(px, pz, size * 0.5 + 0.2)
	var x := px + push.x
	var z := pz + push.y
	var y := ground(x, z)
	geo.box(m.stone, Vector3(x, y + 0.25, z), Vector3(size, 0.5, size))
	geo.box(m.marble, Vector3(x, y + 0.52, z), Vector3(size + 0.12, 0.08, size + 0.12))
	geo.box(m.soil, Vector3(x, y + 0.57, z), Vector3(size - 0.2, 0.05, size - 0.2))
	t.prop(N + plant + ".gltf", x, z, rng.randf_range(0.0, TAU), scale, {"y": y + 0.55})
	if collide:
		geo.add_box_shape(Vector3(x, y + 0.3, z), Vector3(size, 0.6, size))

## Стовп зі стягом (біля алеї й брам).
func _banner_pole(x: float, z: float, yaw: float, cloth_key: String) -> void:
	var y := ground(x, z)
	geo.cylinder(m.stone, Vector3(x, y, z), 0.34, 0.26, 0.45, 10)
	geo.cylinder(m.wood, Vector3(x, y + 0.45, z), 0.1, 0.08, 4.4, 8)
	geo.cylinder(m.gold, Vector3(x, y + 4.85, z), 0.14, 0.02, 0.3, 8)
	geo.add_cylinder_shape(Vector3(x, y, z), 0.3, 3.0)
	var forward := Vector3(sin(yaw), 0.0, cos(yaw))
	t._banner(Vector3(x, y + 4.55, z) + forward * 0.13, yaw, m[cloth_key], 0.85, 2.5)

# ------------------------------------------------------------------ вимощення: «килим» до порталу, облямівки, мозаїка

func _paving() -> void:
	var paving: Dictionary = geo.material("paving", "res://assets/textures/world/wall.png", Color(1.08, 1.0, 0.86), Vector2(1.5, 1.5))
	# широка стежка з великих плит від південної брами через ринок до порталу
	# (там, де стежка перетинає кільце довкола фонтана, вона лежить поверх нього — інакше кільце її «рве»)
	_runner(Vector2(0.0, 115.0), Vector2(0.0, 82.0), 3.4, paving, 0.042)
	_runner(Vector2(0.0, 66.0), Vector2(0.0, 63.2), 3.4, paving, 0.042)
	_runner(Vector2(0.0, 60.8), Vector2(0.0, 25.4), 3.4, paving)
	_runner(Vector2(-54.0, 62.0), Vector2(-1.98, 62.0), 2.4, paving)
	_runner(Vector2(1.98, 62.0), Vector2(54.0, 62.0), 2.4, paving)
	_strip(paving, Vector2(0.0, 60.8), Vector2(0.0, 63.2), Vector2(1.0, 0.0), -1.98, 1.98, 0.03)
	_runner(Vector2(0.0, -20.0), Vector2(0.0, -8.0), 3.0, paving)
	# облямівки вулиць і площі
	for line: Array in [[-5.0, 86.4, -5.0, 96.4], [-5.0, 103.6, -5.0, 114.0], [5.0, 86.4, 5.0, 90.8], [5.0, 110.2, 5.0, 114.0],
			[-6.2, 24.2, -6.2, 54.6], [6.2, 24.2, 6.2, 27.8], [6.2, 31.2, 6.2, 54.6],
			[-26.2, 55.2, -26.2, 57.0], [-26.2, 67.0, -26.2, 86.0], [26.2, 67.0, 26.2, 86.0], [-26.2, 86.2, -5.0, 86.2], [5.0, 86.2, 26.2, 86.2],
			[-54.0, 56.8, -46.2, 56.8], [-25.8, 56.8, -23.2, 56.8], [45.2, 56.8, 54.0, 56.8], [-54.0, 67.2, -26.4, 67.2], [26.4, 67.2, 54.0, 67.2]]:
		_curb(Vector2(line[0], line[1]), Vector2(line[2], line[3]))
	# мозаїчні кільця: довкола фонтана й порталу
	var f: Dictionary = t.world.fountain
	var fc := Vector3(f.pos[0], f.y + 0.035, f.pos[1])
	geo.ring_up(m.slate, fc, 9.6, 10.05, 48)
	var d: Dictionary = t.world.dais
	var px: float = d.x
	var pz: float = d.z
	var py := ground(px, pz + 12.0) + 0.035
	for ring: Array in [[9.4, 9.9, "marble"], [12.6, 13.0, "slate"], [16.3, 17.0, "marble"]]:
		geo.ring_up(m[ring[2]], Vector3(px, py, pz), ring[0], ring[1], 56)
	for k in 8:
		var a := TAU * k / 8.0 + PI / 8.0
		var mid := Vector3(px + sin(a) * 11.3, py + 0.002, pz + cos(a) * 11.3)
		geo.box(paving, mid, Vector3(0.7, 0.02, 2.6), a)
		geo.box(m.portal_rune, mid + Vector3(0, 0.012, 0), Vector3(0.14, 0.012, 0.9), a)

## Смуга з великих плит із темними краями, шматками по 4 м (кожен — у своєму шматку світу).
func _runner(a: Vector2, b: Vector2, width: float, mat: Dictionary, lift: float = 0.03) -> void:
	var along := (b - a).normalized()
	var side := Vector2(-along.y, along.x)
	var count := maxi(1, ceili(a.distance_to(b) / 4.0))
	for i in count:
		var p0 := a.lerp(b, float(i) / count)
		var p1 := a.lerp(b, float(i + 1) / count)
		_strip(mat, p0, p1, side, -width * 0.5, width * 0.5, lift)
		_strip(m.slate, p0, p1, side, -width * 0.5 - 0.28, -width * 0.5, lift + 0.008)
		_strip(m.slate, p0, p1, side, width * 0.5, width * 0.5 + 0.28, lift + 0.008)

func _strip(mat: Dictionary, p0: Vector2, p1: Vector2, side: Vector2, from: float, to: float, lift: float) -> void:
	var pts: Array = []
	for p: Vector2 in [p0 + side * from, p0 + side * to, p1 + side * to, p1 + side * from]:
		pts.append(Vector3(p.x, ground(p.x, p.y) + lift, p.y))
	var centre: Vector3 = (pts[0] + pts[2]) * 0.5
	geo.quad(mat, pts[0], pts[1], pts[2], pts[3], centre - Vector3.UP)

## Низький кам'яний бордюр між бруківкою й травою (суто вигляд, без зіткнення).
func _curb(a: Vector2, b: Vector2) -> void:
	var along := (b - a).normalized()
	var yaw := atan2(-along.y, along.x)
	var count := maxi(1, ceili(a.distance_to(b) / 4.0))
	for i in count:
		var p0 := a.lerp(b, float(i) / count)
		var p1 := a.lerp(b, float(i + 1) / count)
		var mid := (p0 + p1) * 0.5
		geo.box(m.marble, Vector3(mid.x, ground(mid.x, mid.y) + 0.07, mid.y), Vector3(p0.distance_to(p1) + 0.02, 0.14, 0.34), yaw)

# ------------------------------------------------------------------ вулиця живе: деревця, стяги, вози, крам

func _street_life() -> void:
	# головна вулиця: вазонії з деревцями й стяги по черзі, вози з крамом
	# (на західному боці тут крамниці з навісами — деревцям там нема місця; випадкові числа все
	# одно «витрачаємо», щоб решта міста лишилась такою самою)
	for i in 2:
		rng.randf_range(0.0, TAU)
	_planter(5.5, 88.0, 0.9, "CommonTree_3", 0.22)
	_banner_pole(5.5, 112.4, 0.0, "banner_blue")
	_banner_pole(-5.5, 112.4, 0.0, "banner_blue")
	t.bake.overrides = {"MI_Banner": {"tex": CLOTH, "color": CANOPY["green"]}}
	put("Stall_Cart_Empty", -5.0, 85.0, 40.0, 1.0, "box", {"center": true})
	t.bake.overrides = {}
	on_top("FarmCrate_Apple", -5.0, 85.0, ground(-5.0, 85.0) + 0.95, 30.0)
	put("Barrel", -5.6, 97.2, 0.0, 1.0, "cyl")
	put("Barrel_Apples", -5.7, 102.9, 0.0, 1.0, "cyl")
	put("Crate_Wooden", 5.6, 89.6, 24.0, 0.95, "box")
	for x in [-9.0, 9.0]:
		_planter(x * 1.55, 85.0, 0.9, "Bush_Common_Flowers", 0.48, false)
	# алея героїв: клумби між вазоніями
	for z in [34.0, 44.0]:
		for x in [-7.0, 7.0]:
			_planter(x * 1.0, z + 2.6, 0.8, "Bush_Common_Flowers", 0.42, false)

# ------------------------------------------------------------------ крамниці: смугасті навіси й вивіски

func _shopfronts() -> void:
	var colours := ["banner_red", "banner_blue", "banner_green", "banner_gold", "banner_violet"]
	var i := 0
	for h: Dictionary in t.world.houses:
		var house_name: String = h.name
		if not _has_awning(house_name):
			continue
		var main: Dictionary = (h.spec.blocks as Array)[0]
		var yaw := deg_to_rad(float(h.yaw))
		var front := Vector3(sin(yaw), 0.0, cos(yaw))
		var side := Vector3(cos(yaw), 0.0, -sin(yaw))
		var width := float(main.w) * 2.0
		var face := Vector3(float(h.pos[0]), float(h.y), float(h.pos[1])) + front * float(main.d)
		_awning(face + Vector3(0.0, 2.5, 0.0), front, side, width - 0.6, m[colours[i % colours.size()]])
		_hanging_sign(face + side * (width * 0.5 - 0.12) + Vector3(0.0, 3.1, 0.0), front, side, m[colours[(i + 2) % colours.size()]])
		i += 1

## Смугастий навіс: похиле полотно з фестонами по передньому краю.
func _awning(top: Vector3, front: Vector3, side: Vector3, width: float, cloth: Dictionary) -> void:
	var stripes := maxi(3, roundi(width / 0.46))
	if stripes % 2 == 0:
		stripes += 1
	var step := width / stripes
	var drop := front * 1.05 + Vector3(0.0, -0.46, 0.0)
	var base := top + front * 0.14 - side * (width * 0.5)
	var below := top + Vector3(0.0, -3.0, 0.0) - front * 1.5
	for k in stripes:
		var a := base + side * (step * k)
		var b := base + side * (step * (k + 1))
		var mat: Dictionary = cloth if k % 2 == 0 else m.banner_cream
		geo.quad(mat, a, b, b + drop, a + drop, below)
		var tip := (a + b) * 0.5 + drop + Vector3(0.0, -0.22, 0.0)
		geo.tri(mat, a + drop, b + drop, tip, (a + b) * 0.5 + drop - front)

## Вивіска на залізному кронштейні: дошка з кольоровим знаком.
func _hanging_sign(at: Vector3, front: Vector3, side: Vector3, accent: Dictionary) -> void:
	var yaw := atan2(front.x, front.z)
	geo.box(m.iron, at + front * 0.55, Vector3(0.05, 0.05, 1.0), yaw)
	var board := at + front * 0.68 + Vector3(0.0, -0.42, 0.0)
	geo.box(m.wood, board, Vector3(0.07, 0.56, 0.68), yaw)
	var facing := Vector2(side.x, side.z)
	for s in [-1.0, 1.0]:
		t._disc_facing(m.gold, board + side * (0.045 * s), facing * float(s), 0.2, 10)
		t._disc_facing(accent, board + side * (0.055 * s), facing * float(s), 0.12, 8)

# ------------------------------------------------------------------ гірлянди прапорців над вулицями й навколо фонтана

func _festive_strings() -> void:
	for z in [96.0, 106.8]:
		_bunting(_post(-5.45, z, 4.5), _post(5.45, z, 4.5))
	for z in [31.8, 37.6]:
		_bunting(_post(-6.8, z, 4.7), _post(6.8, z, 4.7))
	var nw := _post(-5.4, 68.4, 4.8)
	var ne := _post(5.4, 68.4, 4.8)
	var se := _post(5.4, 79.6, 4.8)
	var sw := _post(-5.4, 79.6, 4.8)
	_bunting(nw, ne)
	_bunting(ne, se)
	_bunting(sw, nw)

## Тонкий стовп під гірлянду; повертає точку кріплення.
func _post(px: float, pz: float, height: float) -> Vector3:
	var push := _awning_push(px, pz, 0.3)
	var x := px + push.x
	var z := pz + push.y
	var y := ground(x, z)
	geo.cylinder(m.wood, Vector3(x, y, z), 0.09, 0.06, height, 8)
	geo.cylinder(m.gold, Vector3(x, y + height, z), 0.13, 0.02, 0.24, 8)
	geo.add_cylinder_shape(Vector3(x, y, z), 0.12, 2.0)
	return Vector3(x, y + height - 0.06, z)

## Мотузка з провисом і трикутними прапорцями.
func _bunting(a: Vector3, b: Vector3) -> void:
	var colours := ["banner_red", "banner_gold", "banner_blue", "banner_cream", "banner_green"]
	var flat := Vector2(b.x - a.x, b.z - a.z)
	var length := flat.length()
	var along := Vector3(flat.x, 0.0, flat.y).normalized()
	var normal := Vector3(-along.z, 0.0, along.x)
	var point := func(k: float) -> Vector3:
		return a.lerp(b, k) - Vector3(0.0, sin(k * PI) * length * 0.055, 0.0)
	var segments := maxi(4, ceili(length / 1.4))
	for i in segments:
		var p0: Vector3 = point.call(float(i) / segments)
		var p1: Vector3 = point.call(float(i + 1) / segments)
		var run := (p1 - p0).normalized()
		var lateral := run.cross(Vector3.UP).normalized()
		geo.box_basis(m.wood, (p0 + p1) * 0.5, Vector3(p0.distance_to(p1) + 0.02, 0.025, 0.025), Basis(run, lateral.cross(run), lateral))
	var count := maxi(3, floori(length / 0.48))
	for i in count:
		var at: Vector3 = point.call((i + 0.5) / float(count))
		var cloth: Dictionary = m[colours[i % colours.size()]]
		var tip := at + Vector3(0.0, -0.36, 0.0)
		geo.tri(cloth, at - along * 0.15, at + along * 0.15, tip, at - normal)
		geo.tri(cloth, at - along * 0.15, at + along * 0.15, tip, at + normal)

# ------------------------------------------------------------------ фонтан: лавки й квіти навколо

func _fountain_ring() -> void:
	var f: Dictionary = t.world.fountain
	var cx: float = f.pos[0]
	var cz: float = f.pos[1]
	for i in 4:
		var a := i * PI * 0.5
		put("Bench", cx + sin(a) * 5.9, cz + cos(a) * 5.9, rad_to_deg(a + PI), 1.0, "box")
		var b := a + PI * 0.25
		_planter(cx + sin(b) * 6.4, cz + cos(b) * 6.4, 1.2, "Bush_Common_Flowers", 0.62)

# ------------------------------------------------------------------ ринок

func _market() -> void:
	for s: Dictionary in t.world.stalls:
		var x: float = s.x
		var z: float = s.z
		var yaw: float = deg_to_rad(float(s.yaw))
		var front := Vector2(sin(yaw), cos(yaw))
		var side := Vector2(cos(yaw), -sin(yaw))
		var color: Color = CANOPY.get(String(s.color), Color.WHITE)
		t.bake.overrides = {"MI_Banner": {"tex": CLOTH, "color": color}}
		var stall := put("Stall_Empty", x, z, float(s.yaw), 1.15, "box", {"center": true})
		t.bake.overrides = {}
		if stall.is_empty():
			continue
		var top := ground(x, z) + 1.08
		var goods: Array = _goods(String(s.goods))
		for k in 3:
			var at := Vector2(x, z) + side * (k - 1) * 0.62 + front * 0.05
			on_top(goods[k % goods.size()], at.x, at.y, top, rng.randf_range(-40.0, 40.0), 0.9)
		var a := Vector2(x, z) + side * 1.65 - front * 0.25
		var b := Vector2(x, z) - side * 1.65 - front * 0.25
		put("Barrel", a.x, a.y, 0.0, 0.92, "cyl")
		put("Crate_Wooden", b.x, b.y, float(s.yaw) + 18.0, 0.9, "box")
		var back := Vector2(x, z) - front * 1.25 + side * 0.55
		put("Bag", back.x, back.y, rng.randf_range(0.0, 360.0))

func _goods(kind: String) -> Array:
	match kind:
		"fruit":
			return ["FarmCrate_Apple", "FarmCrate_Carrot", "FarmCrate_Apple"]
		"cloth":
			return ["Pouch_Large", "Bag", "Vase_2"]
		"herbs":
			return ["Pot_1", "Vase_4", "FarmCrate_Carrot"]
		"potions":
			return ["Potion_1", "SmallBottles_1", "Potion_4"]
	return ["Pot_1", "Coin_Pile_2", "Mug"]

# ------------------------------------------------------------------ Аукціон: стіл аукціоніста й дошка оголошень

func _auction_front() -> void:
	var stand: Vector2 = t.npc_rel("auctioneer", 0.0, 0.0)
	_counter(stand + Vector2(0.0, 0.92), stand.y)
	put("Chest_Wood", 9.4, 54.6, 0.0, 0.7, "box", {"center": true})
	put("Crate_Metal", 22.4, 54.5, 12.0, 0.9, "box")
	put("Chest_Wood", stand.x - 3.0, stand.y + 0.1, 10.0, 0.75, "box", {"center": true})
	put("Crate_Wooden", stand.x + 3.0, stand.y + 0.15, -14.0, 1.0, "box")
	_notice_board(20.4, 57.0)

## Прилавок Аукціону: тумба з синіми щитками, мармурова стільниця з крамом, бічні крила.
func _counter(c: Vector2, back_z: float) -> void:
	var y := ground(c.x, c.y)
	var width := 4.4
	geo.box(m.wood, Vector3(c.x, y + 0.5, c.y), Vector3(width, 1.0, 0.6))
	geo.box(m.marble, Vector3(c.x, y + 1.04, c.y), Vector3(width + 0.2, 0.1, 0.82))
	geo.box(m.gold, Vector3(c.x, y + 0.96, c.y + 0.32), Vector3(width + 0.04, 0.07, 0.05))
	geo.add_box_shape(Vector3(c.x, y + 0.55, c.y), Vector3(width, 1.1, 0.66))
	for k in 3:
		var px := c.x - 1.45 + 1.45 * k
		geo.box(m.banner_blue, Vector3(px, y + 0.5, c.y + 0.31), Vector3(1.15, 0.66, 0.03))
		t._disc_facing(m.gold, Vector3(px, y + 0.5, c.y + 0.335), Vector2(0, 1), 0.2, 12)
		t._disc_facing(m.banner_blue, Vector3(px, y + 0.5, c.y + 0.345), Vector2(0, 1), 0.11, 10)
	for side in [-1.0, 1.0]:
		var wx: float = c.x + float(side) * (width * 0.5 - 0.22)
		var length := c.y - back_z - 0.1
		geo.box(m.wood, Vector3(wx, y + 0.5, back_z + 0.1 + length * 0.5 - 0.3), Vector3(0.44, 1.0, length))
		geo.box(m.marble, Vector3(wx, y + 1.04, back_z + 0.1 + length * 0.5 - 0.3), Vector3(0.58, 0.1, length))
		geo.add_box_shape(Vector3(wx, y + 0.55, back_z + 0.1 + length * 0.5 - 0.3), Vector3(0.44, 1.1, length))
	var top := y + 1.09
	on_top("Coin_Pile", c.x - 1.7, c.y, top, 20.0, 1.5)
	on_top("Coin_Pile_2", c.x - 1.35, c.y + 0.16, top, -30.0, 1.4)
	on_top("Scroll_1", c.x + 0.75, c.y - 0.05, top, 15.0)
	on_top("Scroll_2", c.x + 1.1, c.y + 0.12, top, -40.0)
	on_top("Book_Stack_1", c.x + 1.75, c.y, top, 25.0)
	on_top("CandleStick_Triple", c.x - 2.05, c.y - 0.05, top, 0.0)
	_scales(Vector3(c.x - 0.7, top, c.y - 0.05))
	geo.box(m.banner_red, Vector3(c.x + 0.15, top + 0.006, c.y + 0.02), Vector3(2.3, 0.012, 0.72))
	for k in 7:
		var pos := Vector3(c.x - 1.2 + rng.randf_range(-0.1, 0.1) + 0.05 * k, top + 0.012, c.y + 0.18 - 0.06 * (k % 3))
		geo.cylinder(m.gold, pos, 0.07, 0.07, rng.randf_range(0.05, 0.17), 10)
	on_top("Vase_2", c.x + 1.45, c.y - 0.1, top, 30.0)
	on_top("Potion_2", c.x + 0.55, c.y + 0.2, top, 0.0, 1.3)
	on_top("Chalice", c.x - 0.2, c.y + 0.22, top, 0.0, 1.3)
	# молоток аукціоніста на підставці
	geo.box(m.wood, Vector3(c.x + 0.2, top + 0.03, c.y + 0.1), Vector3(0.24, 0.06, 0.24))
	geo.box_basis(m.wood, Vector3(c.x + 0.2, top + 0.15, c.y + 0.1), Vector3(0.3, 0.14, 0.14), Basis(Vector3.UP, 0.5))
	geo.box_basis(m.wood, Vector3(c.x + 0.33, top + 0.14, c.y - 0.1), Vector3(0.05, 0.05, 0.42), Basis(Vector3.UP, -0.55))

## Ваги: стовпчик, коромисло й дві шальки.
func _scales(base: Vector3) -> void:
	geo.cylinder(m.gold, base, 0.13, 0.1, 0.05, 10)
	geo.cylinder(m.gold, base + Vector3(0.0, 0.05, 0.0), 0.025, 0.025, 0.46, 6)
	geo.box(m.gold, base + Vector3(0.0, 0.5, 0.0), Vector3(0.58, 0.04, 0.04))
	for side in [-1.0, 1.0]:
		var pan := base + Vector3(side * 0.28, 0.24, 0.0)
		geo.box(m.iron, pan + Vector3(0.0, 0.13, 0.0), Vector3(0.012, 0.26, 0.012))
		geo.cylinder(m.gold, pan, 0.05, 0.13, 0.05, 10)

## Дошка з оголошеннями про торги: стовпи, щит і аркуші.
func _notice_board(x: float, z: float) -> void:
	var y := ground(x, z)
	for s in [-1.0, 1.0]:
		geo.box(m.wood, Vector3(x + s * 1.15, y + 1.2, z), Vector3(0.16, 2.4, 0.16))
	geo.box(m.wood, Vector3(x, y + 1.55, z), Vector3(2.3, 1.25, 0.1))
	geo.box(m.roof_blue, Vector3(x, y + 2.42, z + 0.05), Vector3(2.7, 0.16, 0.55))
	var paper: Dictionary = geo.material("paper", "", Color(0.93, 0.88, 0.72), Vector2(1.0, 1.0))
	for k in 5:
		var px := x - 0.85 + k * 0.42 + rng.randf_range(-0.04, 0.04)
		var py := y + 1.45 + rng.randf_range(-0.22, 0.28)
		geo.box(paper, Vector3(px, py, z + 0.06), Vector3(0.3, 0.38, 0.02))
	geo.add_box_shape(Vector3(x, y + 1.2, z), Vector3(2.45, 2.4, 0.3))
	t.add_sign("ТОРГИ", Vector3(x, y + 2.15, z + 0.08), 0.0, 0.0042)

# ------------------------------------------------------------------ банк: скриня-сховище

func _bank_front() -> void:
	var c: Array = t.world.home_chest.pos
	t.prop(P + "Chest_Wood.gltf", c[0], c[1], 0.0, 1.2, {"collide": "box", "center": true})
	put("Chest_Wood", -20.4, 54.6, 0.0, 0.85, "box", {"center": true})
	put("Chest_Wood", -18.9, 54.5, 8.0, 0.65, "box", {"center": true})
	put("Coin_Pile", c[0] + 1.3, c[1] - 0.2, 0.0, 2.0)
	put("Coin_Pile_2", c[0] + 1.55, c[1] + 0.25, 30.0, 2.0)
	put("Barrel", -9.6, 54.4, 0.0, 1.0, "cyl")

# ------------------------------------------------------------------ двір кузні (сама кузня — зала в town_halls.gd)

func _smithy() -> void:
	# ковадло — рівно там, куди бʼють руки коваля (з layout: ANVIL), усередині зали
	var anvil_pos: Array = t.world.town_props.anvil
	var ax: float = anvil_pos[0]
	var az: float = anvil_pos[1]
	t.prop(P + "Anvil_Log.gltf", ax, az, deg_to_rad(90.0), 0.95 / 1.07, {"center": true, "collide": "cyl", "shrink": 0.9})
	# надворі: вози з рудою, бочки, ящики обабіч входу
	t.prop(V + "Prop_Wagon.gltf", 44.6, 55.4, deg_to_rad(78.0), 0.85, {"collide": "box", "center": true, "shrink": 0.85})
	for p: Array in [[29.8, 53.9], [30.7, 54.0], [42.0, 53.8]]:
		put("Barrel", p[0], p[1], 0.0, 1.0, "cyl")
	put("Crate_Metal", 31.7, 54.0, 10.0, 0.9, "box")
	t.weapon_stand(41.0, 54.2, 0.0, ["sword", "axe", "sword", "sword", "pick", "axe"])
	put("Whetstone", 31.0, 56.0, 60.0, 1.0, "box", {"center": true})

# ------------------------------------------------------------------ тренувальний двір перед казармою

func _training_yard() -> void:
	for p: Array in [[-40.8, 55.8], [-43.8, 56.2], [-28.0, 55.8]]:
		put("Dummy", p[0], p[1], rng.randf_range(-20.0, 20.0), 1.0, "cyl")
	t.weapon_stand(-41.4, 53.9, 0.0, ["sword", "sword", "axe", "sword", "axe", "sword"])
	t.weapon_stand(-30.6, 53.9, 0.0, ["axe", "sword", "sword", "sword", "sword", "axe"])
	put("Barrel", -29.4, 53.8, 0.0, 1.0, "cyl")
	_target(-45.8, 54.6)
	_target(-45.8, 57.4)

## Мішень для лучників: солом'яний щит на тринозі з кільцями.
func _target(x: float, z: float) -> void:
	var y := ground(x, z)
	for s in [-0.45, 0.45]:
		geo.box(m.wood, Vector3(x - 0.15, y + 0.7, z + s), Vector3(0.12, 1.4, 0.12))
	geo.box(m.wood, Vector3(x - 0.5, y + 0.65, z), Vector3(0.12, 1.3, 0.12))
	var straw: Dictionary = geo.material("target_straw", "", Color(0.86, 0.72, 0.4), Vector2(1.0, 1.0))
	var face := Vector2(1.0, 0.0)
	t._disc_facing(straw, Vector3(x, y + 1.35, z), face, 0.7, 16)
	t._disc_facing(m.banner_red, Vector3(x + 0.02, y + 1.35, z), face, 0.48, 16)
	t._disc_facing(straw, Vector3(x + 0.04, y + 1.35, z), face, 0.3, 14)
	t._disc_facing(m.banner_red, Vector3(x + 0.06, y + 1.35, z), face, 0.13, 10)
	geo.add_cylinder_shape(Vector3(x, y, z), 0.5, 1.9)

# ------------------------------------------------------------------ старійшина біля порталу

func _elder() -> void:
	var yaw: float = t.npc_yaw("elder")
	var table: Vector2 = t.npc_rel("elder", -0.6, -2.5)
	var info: Dictionary = t.prop(P + "Table_Large.gltf", table.x, table.y, yaw + PI * 0.5, 0.9, {"collide": "box", "center": true})
	if not info.is_empty():
		var top: float = info.top
		on_top("Scroll_1", table.x - 0.2, table.y + 0.3, top, 20.0)
		on_top("Scroll_2", table.x + 0.2, table.y - 0.35, top, -35.0)
		on_top("CandleStick", table.x + 0.3, table.y + 0.45, top, 0.0)
	var chest: Vector2 = t.npc_rel("elder", -1.9, 0.0)
	t.prop(P + "Chest_Wood.gltf", chest.x, chest.y, yaw, 0.85, {"collide": "box"})

# ------------------------------------------------------------------ садок алхіміка

func _sage() -> void:
	var yaw: float = t.npc_yaw("sage")
	var c: Array = t.world.town_props.cauldron
	var cx: float = c[0]
	var cz: float = c[1]
	var gy := ground(cx, cz)
	for k in 5:
		var a := TAU * k / 5.0
		geo.box(m.stone, Vector3(cx + sin(a) * 0.62, gy + 0.12, cz + cos(a) * 0.62), Vector3(0.3, 0.24, 0.3), a)
	t.prop(P + "Cauldron.gltf", cx, cz, deg_to_rad(20.0), 1.0, {"collide": "cyl", "center": true, "dy": 0.1})
	geo.disc_up(m.glow_green, Vector3(cx, gy + 0.9, cz), 0.34, 10)
	t.add_fx("fire", Vector3(cx, gy + 0.15, cz))
	t.add_fx("glow_green", Vector3(cx, gy + 0.95, cz))
	var stand: Vector2 = t.npc_rel("sage", 1.3, 0.2)
	t.prop(P + "BookStand.gltf", stand.x, stand.y, yaw + PI, 1.0, {"collide": "cyl"})
	var table: Vector2 = t.npc_rel("sage", 0.4, 2.6)
	var info: Dictionary = t.prop(P + "Table_Large.gltf", table.x, table.y, yaw + PI * 0.5, 0.9, {"collide": "box", "center": true})
	if not info.is_empty():
		var top: float = info.top
		on_top("Potion_1", table.x + 0.0, table.y - 0.6, top, 0.0)
		on_top("Potion_2", table.x + 0.2, table.y - 0.15, top, 40.0)
		on_top("Potion_4", table.x - 0.1, table.y + 0.3, top, 90.0)
		on_top("Book_Stack_1", table.x + 0.1, table.y + 0.75, top, 25.0)
	var stool: Vector2 = t.npc_rel("sage", 0.4, 1.2)
	t.prop(P + "Stool.gltf", stool.x, stool.y, 0.0, 1.0, {"collide": "cyl"})
	var chest: Vector2 = t.npc_rel("sage", -1.6, -1.8)
	t.prop(P + "Chest_Wood.gltf", chest.x, chest.y, yaw + PI * 0.5, 0.9, {"collide": "box"})
	# грядки з травами й низький паркан довкола садка (вхід із заходу)
	for bed: Array in [[30.2, 33.0], [34.6, 33.0], [37.2, 29.2]]:
		_herb_bed(bed[0], bed[1])
	for k in 5:
		_fence(29.0 + k * 2.05, 34.6, 0.0)
	for k in 4:
		_fence(39.0, 33.5 - k * 2.05, 90.0)
	for k in 5:
		_fence(29.0 + k * 2.05, 25.4, 0.0)

func _herb_bed(x: float, z: float) -> void:
	var y := ground(x, z)
	geo.box(m.wood, Vector3(x, y + 0.12, z), Vector3(2.6, 0.24, 1.1))
	geo.box(m.soil, Vector3(x, y + 0.25, z), Vector3(2.35, 0.06, 0.85))
	var plants := ["Plant_1", "Fern_1", "Mushroom_Common", "Clover_1"]
	for k in 4:
		var name: String = plants[(k + int(x)) % plants.size()]
		t.prop(N + name + ".gltf", x - 0.85 + k * 0.57, z + rng.randf_range(-0.15, 0.15), rng.randf_range(0.0, TAU), 0.55, {"y": y + 0.27})
	geo.add_box_shape(Vector3(x, y + 0.25, z), Vector3(2.6, 0.5, 1.1))

func _fence(x: float, z: float, yaw_deg: float) -> void:
	t.prop(V + "Prop_WoodenFence_Single.gltf", x, z, deg_to_rad(yaw_deg), 1.0, {"center": true, "collide": "box", "shrink": 0.9})

# ------------------------------------------------------------------ таверна: столи, багаття

func _tavern() -> void:
	for tbl: Array in t.world.town_props.tavern_tables:
		var x: float = tbl[0]
		var z: float = tbl[1]
		var info: Dictionary = t.prop(P + "Table_Large.gltf", x, z, deg_to_rad(90.0), 0.95, {"collide": "box", "center": true})
		for side in [-1.0, 1.0]:
			t.prop(P + "Bench.gltf", x + side * 1.05, z, deg_to_rad(270.0 if side > 0.0 else 90.0), 0.9, {"collide": "box", "center": true, "shrink": 0.85})
		if not info.is_empty():
			var top: float = info.top
			on_top("Mug", x - 0.3, z - 0.6, top, 0.0)
			on_top("Mug", x + 0.2, z + 0.1, top, 120.0)
			on_top("Table_Plate", x - 0.2, z + 0.7, top, 0.0)
			on_top("Table_Plate", x + 0.3, z - 0.3, top, 0.0)
	var f: Array = t.world.town_props.camp_fire
	var fx: float = f[0]
	var fz: float = f[1]
	var gy := ground(fx, fz)
	for k in 8:
		var a := TAU * k / 8.0
		geo.box(m.stone, Vector3(fx + sin(a) * 0.62, gy + 0.11, fz + cos(a) * 0.62), Vector3(0.34, 0.22, 0.3), a)
	geo.disc_up(m.coal, Vector3(fx, gy + 0.1, fz), 0.46, 10)
	geo.box(m.wood, Vector3(fx - 0.12, gy + 0.18, fz + 0.08), Vector3(0.9, 0.16, 0.16), 0.6)
	geo.box(m.wood, Vector3(fx + 0.1, gy + 0.2, fz - 0.06), Vector3(0.9, 0.16, 0.16), -0.7)
	t.add_fx("fire_big", Vector3(fx, gy + 0.3, fz))
	geo.add_cylinder_shape(Vector3(fx, gy, fz), 0.7, 0.3)
	for k in 2:
		var a := PI * 0.5 + (k - 0.5) * 1.5
		t.prop(P + "Bench.gltf", fx + sin(a) * 2.0, fz + cos(a) * 2.0, a + PI, 0.8, {"collide": "box", "shrink": 0.85})
	for p: Array in [[14.2, 92.6], [15.2, 92.5], [14.3, 103.6]]:
		put("Barrel", p[0], p[1], 0.0, 1.0, "cyl")
	put("Barrel_Apples", 16.3, 92.7, 0.0, 1.0, "cyl")
	put("Crate_Wooden", 14.6, 104.8, 15.0, 1.0, "box")
	t.add_sign("ТАВЕРНА", Vector3(14.75, ground(14.75, 98.0) + 3.45, 98.0), -PI * 0.5, 0.0058)

# ------------------------------------------------------------------ дім героя

func _home() -> void:
	put("Barrel", -13.4, 96.2, 0.0, 1.0, "cyl")
	put("Crate_Wooden", -13.4, 104.0, 25.0, 0.9, "box")
	for z in [97.4, 102.6]:
		_planter(-13.2, z, 0.8, "Bush_Common_Flowers", 0.42, false)

# ------------------------------------------------------------------ алея героїв: деревця й стяги до порталу

func _alley() -> void:
	for z in [29.0, 39.0]:
		for x in [-7.1, 7.1]:
			_planter(x, z, 1.2, "CommonTree_3", 0.28)
	for z in [34.0, 44.0]:
		_banner_pole(-7.2, z, 0.0, "banner_blue")
		_banner_pole(7.2, z, 0.0, "banner_blue")
	_banner_pole(-6.9, 23.2, 0.0, "banner_gold")
	_banner_pole(6.9, 23.2, 0.0, "banner_gold")
	for a in [-1.0, 1.0]:
		put("Bench", a * 13.2, 8.0, -a * 90.0, 1.0, "box")

# ------------------------------------------------------------------ біля брам усередині: вози, бочки, стяги

func _gate_yards() -> void:
	t.prop(V + "Prop_Wagon.gltf", 49.0, 71.6, deg_to_rad(75.0), 1.0, {"collide": "box", "center": true, "shrink": 0.85})
	t.prop(V + "Prop_Wagon.gltf", -49.0, 52.2, deg_to_rad(-100.0), 1.0, {"collide": "box", "center": true, "shrink": 0.85})
	for p: Array in [[51.8, 71.2], [52.6, 70.4], [-52.4, 52.8], [-51.5, 52.2], [7.6, 112.0], [-7.6, 111.6]]:
		put("Barrel", p[0], p[1], 0.0, 1.0, "cyl")
	put("Crate_Wooden", 7.7, 110.6, 20.0, 1.0, "box")
	_banner_pole(-7.4, -16.0, 0.0, "banner_red")
	_banner_pole(7.4, -16.0, 0.0, "banner_red")

# ------------------------------------------------------------------ живоплоти й клумби

func _hedges() -> void:
	# уздовж південного краю ринку
	_hedge_line(Vector2(-25.5, 87.4), Vector2(-9.5, 87.4))
	_hedge_line(Vector2(9.5, 87.4), Vector2(25.5, 87.4))

func _hedge_line(a: Vector2, b: Vector2) -> void:
	var along := (b - a).normalized()
	var yaw := atan2(-along.y, along.x)
	var count := maxi(1, ceili(a.distance_to(b) / 3.0))
	for i in count:
		var p0 := a.lerp(b, float(i) / count)
		var p1 := a.lerp(b, float(i + 1) / count)
		var mid := (p0 + p1) * 0.5
		if t.inside_house(mid.x, mid.y, 0.6) != "":
			continue
		var y := ground(mid.x, mid.y)
		var fit := Basis.from_scale(Vector3((p0.distance_to(p1) - 0.1) / 3.44, 0.85, 0.85))
		t.bake.overrides = t.bake.POI_LOOK
		t.prop("res://assets/models/haven/poi/hedge.glb", mid.x, mid.y, yaw, 1.0, {"y": y, "err": 0.006, "basis": Basis(Vector3.UP, yaw) * fit})
		t.bake.overrides = {}
		geo.box(m.stone, Vector3(mid.x, y + 0.08, mid.y), Vector3(p0.distance_to(p1) - 0.05, 0.16, 0.84), yaw)
		geo.add_box_shape(Vector3(mid.x, y + 0.45, mid.y), Vector3(p0.distance_to(p1), 0.9, 0.75), yaw)
		for k in 2:
			var q := p0.lerp(p1, 0.28 + 0.44 * k)
			t.prop(N + "Bush_Common_Flowers.gltf", q.x, q.y, rng.randf_range(0.0, TAU), 0.36, {"y": y + 0.7})

# ------------------------------------------------------------------ ліхтарі, колодязь, дрібниці

func _lamps() -> void:
	for lp: Array in t.world.town_props.lamps:
		var push := _awning_push(float(lp[0]), float(lp[1]), 0.35)
		var x := float(lp[0]) + push.x
		var z := float(lp[1]) + push.y
		var gy := ground(x, z)
		geo.cylinder(m.iron, Vector3(x, gy, z), 0.2, 0.11, 0.4, 8)
		geo.cylinder(m.iron, Vector3(x, gy + 0.4, z), 0.07, 0.055, 2.3, 8)
		geo.box(m.iron, Vector3(x, gy + 2.72, z), Vector3(0.36, 0.06, 0.36))
		geo.box(m.lantern, Vector3(x, gy + 2.95, z), Vector3(0.28, 0.38, 0.28))
		for sx in [-0.15, 0.15]:
			for sz in [-0.15, 0.15]:
				geo.box(m.iron, Vector3(x + sx, gy + 2.95, z + sz), Vector3(0.035, 0.42, 0.035))
		geo.cylinder(m.iron, Vector3(x, gy + 3.15, z), 0.3, 0.04, 0.24, 8)
		geo.add_cylinder_shape(Vector3(x, gy, z), 0.14, 3.0)
		var bad: String = t.inside_house(x, z, 0.3)
		if bad != "":
			t.warnings.append("ліхтар (%.1f, %.1f) у будинку %s" % [x, z, bad])

func _well() -> void:
	var w: Array = t.world.town_props.well
	var x: float = w[0]
	var z: float = w[1]
	var gy := ground(x, z)
	geo.cylinder(m.stone, Vector3(x, gy, z), 1.0, 0.95, 0.95, 14, 0.0, false)
	geo.ring_up(m.stone, Vector3(x, gy + 0.95, z), 0.62, 1.05, 14)
	geo.cylinder(m.slate, Vector3(x, gy + 0.4, z), 0.62, 0.62, 0.55, 14, 0.0, false, true)
	geo.disc_up(m.slate, Vector3(x, gy + 0.4, z), 0.62, 14)
	geo.add_cylinder_shape(Vector3(x, gy, z), 1.02, 0.97)
	for s in [-1.0, 1.0]:
		geo.box(m.wood, Vector3(x + s * 0.95, gy + 1.45, z), Vector3(0.14, 1.9, 0.14))
		geo.add_box_shape(Vector3(x + s * 0.95, gy + 1.45, z), Vector3(0.14, 1.9, 0.14))
	geo.box(m.wood, Vector3(x, gy + 2.4, z), Vector3(2.25, 0.14, 0.14))
	var ridge_a := Vector3(x - 1.25, gy + 2.95, z)
	var ridge_b := Vector3(x + 1.25, gy + 2.95, z)
	for s in [-1.0, 1.0]:
		var eave := Vector3(0.0, -0.55, s * 0.85)
		geo.quad(m.roof_red, ridge_a, ridge_b, ridge_b + eave, ridge_a + eave, Vector3(x, gy + 1.0, z))
	t.prop(P + "Bucket_Wooden_1.gltf", x + 1.15, z + 0.9, 0.0)

func _door_clutter() -> void:
	var kinds := ["Barrel", "Crate_Wooden", "Bucket_Wooden_1", "Barrel", "FarmCrate_Empty", "FarmCrate_Apple"]
	var dirs := [Vector2(0, 1), Vector2(1, 0), Vector2(0, -1), Vector2(-1, 0)]
	var skip := ["auction", "bank", "smithy", "barracks", "tavern", "home", "library"]
	for h: Dictionary in t.world.houses:
		var house_name: String = h.name
		if house_name in skip:
			continue
		if rng.randf() < 0.3:
			continue
		var spec: Dictionary = h.spec
		var door: Array = spec.get("door", [])
		if door.size() != 3:
			continue
		var blocks: Array = spec.blocks
		var main: Dictionary = blocks[0]
		var ox := (float(main.x) + float(main.w) * 0.5) * 2.0
		var oz := (float(main.z) + float(main.d) * 0.5) * 2.0
		var dir: Vector2 = dirs[int(door[2])]
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var along := Vector2(-dir.y, dir.x) * 1.35 * side
		var local := Vector2((float(door[0]) + 0.5) * 2.0 - ox, (float(door[1]) + 0.5) * 2.0 - oz) + dir * 2.4 + along
		var yaw := deg_to_rad(float(h.yaw))
		var world_off := Basis(Vector3.UP, yaw) * Vector3(local.x, 0.0, local.y)
		var px: float = float(h.pos[0]) + world_off.x
		var pz: float = float(h.pos[1]) + world_off.z
		var kind: String = kinds[rng.randi() % kinds.size()]
		var model := P + kind + ".gltf"
		if not ResourceLoader.exists(model):
			model = P + "Barrel.gltf"
			kind = "Barrel"
		var collide := "cyl" if kind.begins_with("Barrel") or kind.begins_with("Bucket") else "box"
		if t.inside_house(px, pz, 0.45) != "":
			continue
		t.prop(model, px, pz, yaw + rng.randf_range(-0.4, 0.4), 1.0, {"collide": collide})
