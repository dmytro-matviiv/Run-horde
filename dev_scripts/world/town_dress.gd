extends RefCounted

## РЕКВІЗИТ МІСТА: усе стоїть там, де його використовують.
## Коваль б'є молотом по ковадлу (точка удару зміряна за анімацією), поруч — горн,
## верстак, діжка води. Торговка стоїть за прилавком. Наставниця — серед манекенів.
## Мудрець — біля казана й стола зі зіллям. Таверна — столи з лавами й багаття.
## Ліхтарі — уздовж вулиць. Колайдери — лише в речей, що справді стоять на шляху.

const P := "res://assets/models/haven/props/"
const V := "res://assets/models/haven/village/"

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
	_fountain_ring()
	_market()
	_market_west()
	_smithy()
	_training_yard()
	_elder()
	_sage()
	_tavern()
	_home_and_street()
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

# ------------------------------------------------------------------ фонтан: лавки навколо

func _fountain_ring() -> void:
	var f: Dictionary = t.world.fountain
	var cx: float = f.pos[0]
	var cz: float = f.pos[1]
	for i in 4:
		var a := i * PI * 0.5
		var px := cx + sin(a) * 6.4
		var pz := cz + cos(a) * 6.4
		put("Bench", px, pz, rad_to_deg(a + PI), 1.0, "box")

# ------------------------------------------------------------------ ринок (торговка за прилавком)

func _market() -> void:
	var mx: Vector2 = t.npc_rel("merchant", 0.0, 0.0)
	# прилавок-візок перед торговкою (на захід від неї)
	var cart := put("Stall_Cart_Empty", mx.x - 1.6, mx.y, -90.0, 1.0, "box", {"center": true})
	if not cart.is_empty():
		var top: float = ground(mx.x, mx.y) + 0.95
		on_top("FarmCrate_Apple", mx.x - 1.6, mx.y - 0.9, top, 0.0)
		on_top("FarmCrate_Carrot", mx.x - 1.6, mx.y + 0.2, top, 0.0)
		on_top("Bag", mx.x - 1.45, mx.y + 1.0, top, 40.0)
	# ще два ятки уздовж плаца
	for dz in [-4.6, 4.8]:
		var stall := put("Stall_Empty", mx.x - 1.4, mx.y + dz, -90.0, 1.0, "box", {"center": true})
		if not stall.is_empty():
			put("Barrel_Apples", mx.x - 0.2, mx.y + dz - 0.9, 0.0, 1.0, "cyl")
			put("FarmCrate_Apple", mx.x - 0.2, mx.y + dz + 0.7, 70.0)
	# за торговкою — запас: бочки, ящики, мішки
	put("Barrel", mx.x + 1.5, mx.y - 1.2, 0.0, 1.0, "cyl")
	put("Barrel", mx.x + 1.5, mx.y - 0.2, 0.0, 1.0, "cyl")
	put("Crate_Wooden", mx.x + 1.7, mx.y + 0.9, 20.0, 1.0, "box")
	put("Bag", mx.x + 1.4, mx.y + 2.0, 0.0)
	put("Bag", mx.x + 1.8, mx.y + 2.4, 80.0)
	put("Pouch_Large", mx.x + 0.6, mx.y + 1.8, 30.0)

## Західний ряд ринку: три ятки лицем до фонтана, діжки, ящики й віз із сіном.
func _market_west() -> void:
	var goods := ["FarmCrate_Apple", "FarmCrate_Carrot", "Barrel_Apples"]
	var zs := [58.4, 64.0, 69.6]
	for k in zs.size():
		var z: float = zs[k]
		var stall := put("Stall_Empty", -14.2, z, 90.0, 1.0, "box", {"center": true})
		if not stall.is_empty():
			var top: float = ground(-14.2, z) + 0.95
			on_top(goods[k % 2], -14.2, z - 0.7, top, 0.0)
			on_top(goods[(k + 1) % 2], -14.2, z + 0.6, top, 20.0)
		put("Barrel", -16.1, z - 1.2, 0.0, 1.0, "cyl")
		put("Crate_Wooden", -16.0, z + 1.2, 25.0, 1.0, "box")
		put("Bag", -15.4, z + 0.2, 70.0)
	t.prop(V + "Prop_Wagon.gltf", -16.2, 75.2, deg_to_rad(78.0), 1.0, {"collide": "box", "center": true, "shrink": 0.85})

# ------------------------------------------------------------------ кузня

func _smithy() -> void:
	# ковадло — рівно там, куди бʼють руки коваля (з layout: ANVIL)
	var anvil_pos: Array = t.world.town_props.anvil
	var ax: float = anvil_pos[0]
	var az: float = anvil_pos[1]
	var gy := ground(ax, az)
	# колода з ковадлом: верх має бути на висоті рук ≈0.95 м
	var model := P + "Anvil_Log.gltf"
	var scale := 0.95 / 1.07
	t.prop(model, ax, az, deg_to_rad(90.0), scale, {"center": true, "collide": "cyl", "shrink": 0.9})
	# горн (кам'яний) праворуч-попереду від коваля, ближче до стіни кузні
	var smith: Vector2 = t.npc_rel("smith", 0.0, 0.0)
	var yaw: float = t.npc_yaw("smith")
	var fwd := Vector2(sin(yaw), cos(yaw))
	var left := Vector2(cos(yaw), -sin(yaw))
	var forge := smith + fwd * 2.3 + left * 2.0
	var forge_yaw := yaw
	var hearth_size := Vector3(1.8, 0.95, 1.0)
	var hy := ground(forge.x, forge.y)
	var hc := Vector3(forge.x, hy + hearth_size.y * 0.5, forge.y)
	geo.box(m.stone, hc, hearth_size, forge_yaw)
	geo.add_box_shape(hc, hearth_size, forge_yaw)
	# вугілля й полум'я
	var coal_c := Vector3(forge.x, hy + hearth_size.y + 0.02, forge.y)
	geo.box(m.iron, coal_c + Vector3(0, 0.08, 0), Vector3(1.5, 0.16, 0.8), forge_yaw)
	geo.disc_up(m.coal, coal_c + Vector3(0, 0.17, 0), 0.5, 10)
	t.add_fx("fire_big", coal_c + Vector3(0, 0.25, 0))
	# верстак — праворуч від коваля (на південь), лицем до нього
	var bench := smith - left * 2.3 + fwd * 0.9
	t.prop(P + "Workbench.gltf", bench.x, bench.y, yaw + PI * 0.5, 1.0, {"collide": "box", "center": true})
	# діжка з водою для гартування — біля ковадла
	var barrel := smith + fwd * 0.55 - left * 0.9
	t.prop(P + "Barrel.gltf", barrel.x, barrel.y, 0.0, 1.0, {"collide": "cyl"})
	# стійка зі зброєю й ящики — позаду коваля
	var rack := smith - fwd * 1.7 - left * 1.6
	t.prop(P + "WeaponStand.gltf", rack.x, rack.y, yaw, 1.0, {"collide": "box", "center": true})
	var crate := smith - fwd * 1.8 + left * 1.5
	t.prop(P + "Crate_Metal.gltf", crate.x, crate.y, yaw + 0.4, 1.0, {"collide": "box"})
	t.prop(P + "Bucket_Metal.gltf", crate.x + 0.9, crate.y + 0.3, 0.0)

# ------------------------------------------------------------------ двір Наставниці

func _training_yard() -> void:
	var mentor: Vector2 = t.npc_rel("mentor", 0.0, 0.0)
	var yaw: float = t.npc_yaw("mentor")
	# манекени — дугою попереду, обличчям до Наставниці
	for k in 3:
		var off := (k - 1) * 2.6
		var p: Vector2 = t.npc_rel("mentor", 4.6 - abs(off) * 0.25, off)
		var face := rad_to_deg(atan2(mentor.x - p.x, mentor.y - p.y))
		put("Dummy", p.x, p.y, face, 1.0, "cyl")
	# стійки зі зброєю з боків, щит і лава біля казарми
	var stand_a: Vector2 = t.npc_rel("mentor", -0.4, 3.4)
	var stand_b: Vector2 = t.npc_rel("mentor", -0.4, -3.4)
	t.prop(P + "WeaponStand.gltf", stand_a.x, stand_a.y, yaw + PI, 1.0, {"collide": "box", "center": true})
	t.prop(P + "WeaponStand.gltf", stand_b.x, stand_b.y, yaw + PI, 1.0, {"collide": "box", "center": true})
	var bench: Vector2 = t.npc_rel("mentor", -2.4, 0.0)
	t.prop(P + "Bench.gltf", bench.x, bench.y, yaw + PI * 0.5, 1.0, {"collide": "box", "center": true})
	var barrel: Vector2 = t.npc_rel("mentor", -2.0, 2.2)
	t.prop(P + "Barrel.gltf", barrel.x, barrel.y, 0.0, 1.0, {"collide": "cyl"})

# ------------------------------------------------------------------ старійшина перед ратушею

func _elder() -> void:
	var yaw: float = t.npc_yaw("elder")
	var table: Vector2 = t.npc_rel("elder", -0.6, -3.4)
	var info: Dictionary = t.prop(P + "Table_Large.gltf", table.x, table.y, yaw + PI * 0.5, 1.0, {"collide": "box", "center": true})
	if not info.is_empty():
		var top: float = info.top
		on_top("Scroll_1", table.x - 0.3, table.y + 0.4, top, 20.0)
		on_top("Scroll_2", table.x + 0.2, table.y - 0.5, top, -35.0)
		on_top("CandleStick", table.x + 0.4, table.y + 0.6, top, 0.0)
	t.prop(P + "Chair_1.gltf", table.x - 1.25, table.y, PI * 0.5, 1.0, {"collide": "box"})
	var chest: Vector2 = t.npc_rel("elder", -0.8, 3.2)
	t.prop(P + "Chest_Wood.gltf", chest.x, chest.y, yaw, 1.0, {"collide": "box"})

# ------------------------------------------------------------------ Мудрець на пагорбі

func _sage() -> void:
	var yaw: float = t.npc_yaw("sage")
	var c: Array = t.world.town_props.cauldron
	var cx: float = c[0]
	var cz: float = c[1]
	# казан на вогнищі: три камені й жар
	var gy := ground(cx, cz)
	for k in 5:
		var a := TAU * k / 5.0
		geo.box(m.stone, Vector3(cx + sin(a) * 0.62, gy + 0.12, cz + cos(a) * 0.62), Vector3(0.3, 0.24, 0.3), a)
	t.prop(P + "Cauldron.gltf", cx, cz, deg_to_rad(20.0), 1.0, {"collide": "cyl", "center": true, "dy": 0.1})
	geo.disc_up(m.glow_green, Vector3(cx, gy + 0.9, cz), 0.34, 10)
	t.add_fx("fire", Vector3(cx, gy + 0.15, cz))
	t.add_fx("glow_green", Vector3(cx, gy + 0.95, cz))
	# пюпітр із книгою просто перед Мудрецем
	var stand: Vector2 = t.npc_rel("sage", 1.3, 0.2)
	t.prop(P + "BookStand.gltf", stand.x, stand.y, yaw + PI, 1.0, {"collide": "cyl"})
	# стіл із зіллям і книгами ліворуч
	var table: Vector2 = t.npc_rel("sage", 0.4, 2.6)
	var info: Dictionary = t.prop(P + "Table_Large.gltf", table.x, table.y, yaw + PI * 0.5, 1.0, {"collide": "box", "center": true})
	if not info.is_empty():
		var top: float = info.top
		on_top("Potion_1", table.x + 0.0, table.y - 0.7, top, 0.0)
		on_top("Potion_2", table.x + 0.2, table.y - 0.2, top, 40.0)
		on_top("Potion_4", table.x - 0.1, table.y + 0.3, top, 90.0)
		on_top("Book_Stack_1", table.x + 0.1, table.y + 0.9, top, 25.0)
		on_top("Candle_1", table.x - 0.3, table.y + 1.2, top, 0.0)
	var stool: Vector2 = t.npc_rel("sage", 0.4, 1.2)
	t.prop(P + "Stool.gltf", stool.x, stool.y, 0.0, 1.0, {"collide": "cyl"})
	# скриня й ящики з травами позаду
	var chest: Vector2 = t.npc_rel("sage", -1.6, -1.8)
	t.prop(P + "Chest_Wood.gltf", chest.x, chest.y, yaw + PI * 0.5, 1.0, {"collide": "box"})
	var crate: Vector2 = t.npc_rel("sage", -1.2, 2.6)
	t.prop(P + "FarmCrate_Carrot.gltf", crate.x, crate.y, yaw, 1.0, {"collide": "box"})

# ------------------------------------------------------------------ таверна: столи, багаття

func _tavern() -> void:
	for tbl: Array in t.world.town_props.tavern_tables:
		var x: float = tbl[0]
		var z: float = tbl[1]
		var info: Dictionary = t.prop(P + "Table_Large.gltf", x, z, deg_to_rad(90.0), 0.95, {"collide": "box", "center": true})
		# лави по довгих боках (стіл довгим боком уздовж z)
		for side in [-1.0, 1.0]:
			t.prop(P + "Bench.gltf", x + side * 1.05, z, deg_to_rad(270.0 if side > 0.0 else 90.0), 0.9, {"collide": "box", "center": true, "shrink": 0.85})
		if not info.is_empty():
			var top: float = info.top
			on_top("Mug", x - 0.3, z - 0.6, top, 0.0)
			on_top("Mug", x + 0.2, z + 0.1, top, 120.0)
			on_top("Table_Plate", x - 0.2, z + 0.7, top, 0.0)
			on_top("Table_Plate", x + 0.3, z - 0.3, top, 0.0)
	# багаття перед таверною: каміння, колоди-сидіння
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
	for k in 3:
		var a := PI * 0.5 + (k - 1) * 1.15
		t.prop(P + "Bench.gltf", fx + sin(a) * 2.2, fz + cos(a) * 2.2, a + PI, 0.8, {"collide": "box", "shrink": 0.85})
	# діжки й ящики під східною стіною таверни (з боку двору)
	put("Barrel", 9.2, 103.3, 0.0, 1.0, "cyl")
	put("Barrel", 10.1, 103.5, 0.0, 1.0, "cyl")
	put("Barrel_Apples", 11.0, 103.3, 0.0, 1.0, "cyl")
	put("Crate_Wooden", 12.0, 103.2, 15.0, 1.0, "box")

# ------------------------------------------------------------------ дім і вулиця

func _home_and_street() -> void:
	var c: Array = t.world.home_chest.pos
	# скриня-сховище перед будинком героя; повернута лицем до вулиці (на схід)
	t.prop(P + "Chest_Wood.gltf", c[0], c[1], deg_to_rad(90.0), 1.15, {"collide": "box", "center": true})
	put("Barrel", -9.7, 99.0, 0.0, 1.0, "cyl")
	put("Crate_Wooden", -9.7, 100.1, 25.0, 0.9, "box")

func _lamps() -> void:
	for lp: Array in t.world.town_props.lamps:
		var x: float = lp[0]
		var z: float = lp[1]
		var gy := ground(x, z)
		var h := 2.7
		geo.box(m.wood, Vector3(x, gy + h * 0.5, z), Vector3(0.16, h, 0.16))
		geo.box(m.iron, Vector3(x, gy + 0.2, z), Vector3(0.28, 0.4, 0.28))
		geo.box(m.iron, Vector3(x, gy + h + 0.02, z), Vector3(0.5, 0.06, 0.5))
		geo.box(m.lantern, Vector3(x, gy + h - 0.28, z), Vector3(0.28, 0.4, 0.28))
		geo.box(m.iron, Vector3(x, gy + h + 0.2, z), Vector3(0.38, 0.12, 0.38))
		geo.add_cylinder_shape(Vector3(x, gy, z), 0.14, h)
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
	# стійки, перекладина й дашок
	for s in [-1.0, 1.0]:
		geo.box(m.wood, Vector3(x + s * 0.95, gy + 1.45, z), Vector3(0.14, 1.9, 0.14))
		geo.add_box_shape(Vector3(x + s * 0.95, gy + 1.45, z), Vector3(0.14, 1.9, 0.14))
	geo.box(m.wood, Vector3(x, gy + 2.4, z), Vector3(2.25, 0.14, 0.14))
	geo.box(m.wood, Vector3(x, gy + 2.6, z), Vector3(2.5, 0.1, 1.6), 0.0)
	t.prop(P + "Bucket_Wooden_1.gltf", x + 1.15, z + 0.9, 0.0)

# ------------------------------------------------------------------ дрібниці біля дверей будинків

func _door_clutter() -> void:
	var kinds := ["Barrel", "Crate_Wooden", "Bucket_Wooden_1", "Barrel", "FarmCrate_Empty", "FarmCrate_Apple"]
	var dirs := [Vector2(0, 1), Vector2(1, 0), Vector2(0, -1), Vector2(-1, 0)]
	for h: Dictionary in t.world.houses:
		var house_name: String = h.name
		if house_name.begins_with("gate_") or house_name == "townhall" or house_name == "tavern" or house_name == "smithy":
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
		# клітинка дверей, на 1.5 м назовні від стіни й на 1.35 м убік від порога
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
		var collide := "cyl" if kind.begins_with("Barrel") or kind.begins_with("Bucket") or kind.begins_with("Pot") else "box"
		# не ставимо в інші будинки й не на вулицю
		var bad: String = t.inside_house(px, pz, 0.45)
		if bad != "":
			continue
		t.prop(model, px, pz, yaw + rng.randf_range(-0.4, 0.4), 1.0, {"collide": collide})
