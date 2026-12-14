extends RefCounted

## ЗАЛИ, КУДИ МОЖНА ЗАЙТИ: кузня Ратибора й казарма Наставниці Горислави.
## Стіни, підлога й обстановка — постійні (із зіткненнями). Дах, фронтони, передня стіна й вивіска —
## окремі вузли «Cover_<id>» з метою cover_rect: гра ховає їх, поки герой усередині.

const BakeLib = preload("res://dev_scripts/world/bake_lib.gd")
const GeoLib = preload("res://dev_scripts/world/geo_lib.gd")
const HouseKit2 = preload("res://dev_scripts/world/house_kit2.gd")
const HousePalette = preload("res://dev_scripts/world/house_palette.gd")

const P := "res://assets/models/haven/props/"
## Наскільки внутрішній бік стіни з набору заходить у кімнату.
const WALL_IN := 0.31

const PALETTE := {
	"smithy": {"roof": "brown", "wall": "sand", "stone": "warm", "wood": "dark"},
	"barracks": {"roof": "red", "wall": "sand", "stone": "grey", "wood": "dark"},
}
const TITLES := {"smithy": "КУЗНЯ", "barracks": "КАЗАРМА"}
## Кольори класів на стягах і манекенах: мечник, танк, маг, лучник, друїд.
const CLASS_CLOTH := ["banner_red", "banner_blue", "banner_violet", "banner_green", "banner_gold"]

var t                      # TownPhase
var geo
var m: Dictionary
var rng := RandomNumberGenerator.new()
var _covers: Array = []    # {"id", "bake", "geo", "rect", "signs": [[Label3D, світова точка]]}

func _init(phase) -> void:
	t = phase
	geo = phase.geo
	m = phase.m
	rng.seed = 7117

func build() -> void:
	m.hall_bronze = geo.material("hall_bronze", "", Color(0.78, 0.5, 0.22), Vector2(1.0, 1.0))
	m.hall_water = geo.material("hall_water", "", Color(0.2, 0.42, 0.55), Vector2(1.0, 1.0))
	m.hall_leather = geo.material("hall_leather", "", Color(0.36, 0.2, 0.12), Vector2(1.0, 1.0))
	m.hall_coal = geo.material("hall_coal", "", Color(0.12, 0.11, 0.11), Vector2(1.0, 1.0))
	for h: Dictionary in t.world.halls:
		_hall(h)

# ------------------------------------------------------------------ корпус

func _hall(h: Dictionary) -> void:
	var id := String(h.id)
	var cx: float = h.x
	var cz: float = h.z
	var w: float = h.w
	var d: float = h.d
	var y: float = h.y
	var x0 := cx - w * 0.5
	var x1 := cx + w * 0.5
	var z0 := cz - d * 0.5
	var z1 := cz + d * 0.5
	var nx := int(w / 2.0)
	var nz := int(d / 2.0)
	var cover_bake = BakeLib.new()
	var entry := {"id": id, "bake": cover_bake, "geo": GeoLib.new(cover_bake), "rect": Rect2(x0 - 0.2, z0, w + 0.4, d + 0.6), "signs": []}
	_covers.append(entry)
	var overrides: Dictionary = HousePalette.overrides(PALETTE[id])
	cover_bake.overrides = overrides
	var style := "stone" if id == "smithy" else "plaster"
	var solid := Node3D.new()
	var lid := Node3D.new()
	var floor_piece := "Floor_UnevenBrick" if id == "smithy" else "Floor_WoodDark"
	for i in nx:
		for j in nz:
			HouseKit2._put(solid, floor_piece, Vector3(x0 + 1.0 + 2.0 * i, y + 0.015, z0 + 1.0 + 2.0 * j), 0.0)
	for i in nx:
		HouseKit2._wall(solid, style, "plain", Vector3(x0 + 1.0 + 2.0 * i, y, z0), 180.0, rng, 0.0, 0)
	for j in nz:
		var kind := "window" if j == 1 or j == 2 else "plain"
		HouseKit2._wall(solid, style, kind, Vector3(x0, y, z0 + 1.0 + 2.0 * j), -90.0, rng, 0.0, 0)
		HouseKit2._wall(solid, style, kind, Vector3(x1, y, z0 + 1.0 + 2.0 * j), 90.0, rng, 0.0, 0)
	# передня стіна: по два модулі з боків, посередині — широкий вхід (6 м)
	for i in nx:
		if i < 2 or i >= nx - 2:
			HouseKit2._wall(lid, style, "window", Vector3(x0 + 1.0 + 2.0 * i, y, z1), 0.0, rng, 0.0, 0)
	for p: Array in [[x0, z0], [x1, z0]]:
		HouseKit2._put(solid, "Corner_Exterior_Wood", Vector3(p[0], y, p[1]), 0.0)
	for p: Array in [[x0, z1], [x1, z1], [x0 + 4.0, z1], [x1 - 4.0, z1]]:
		HouseKit2._put(lid, "Corner_Exterior_Wood", Vector3(p[0], y, p[1]), 0.0)
	HouseKit2._put(lid, "Roof_RoundTiles_8x14", Vector3(cx, y + 3.0, cz), 90.0)
	HouseKit2._put(lid, "Roof_Front_Brick8", Vector3(x1, y + 3.0, cz), 90.0)
	HouseKit2._put(lid, "Roof_Front_Brick8", Vector3(x0, y + 3.0, cz), -90.0)
	var cell: Vector2i = t.host.cell_of_xz(cx, cz)
	t.bake.overrides = overrides
	t.bake.add_node(solid, cell, GeoLib.origin_of(cell), BakeLib.ERROR_HOUSE, true)
	t.bake.overrides = {}
	cover_bake.add_node(lid, cell, GeoLib.origin_of(cell), BakeLib.ERROR_HOUSE, true)
	solid.free()
	lid.free()
	# низький цоколь спереду (видно, коли передню стіну сховано) і зіткнення стін
	for seg: Array in [[x0, x0 + 4.0], [x1 - 4.0, x1]]:
		var mid: float = (float(seg[0]) + float(seg[1])) * 0.5
		geo.box(m.stone, Vector3(mid, y + 0.4, z1 - 0.11), Vector3(3.88, 0.8, 0.32))
		geo.add_box_shape(Vector3(mid, y + 1.5, z1 - 0.11), Vector3(4.0, 3.0, 0.42))
	for px in [x0 + 4.0, x1 - 4.0]:
		geo.box(m.wood, Vector3(px, y + 0.5, z1 - 0.1), Vector3(0.3, 1.0, 0.3))
		geo.cylinder(m.gold, Vector3(px, y + 1.0, z1 - 0.1), 0.13, 0.03, 0.22, 8)
	geo.add_box_shape(Vector3(cx, y + 1.5, z0 + 0.1), Vector3(w + 0.1, 3.0, 0.42))
	geo.add_box_shape(Vector3(x0 + 0.1, y + 1.5, cz), Vector3(0.42, 3.0, d))
	geo.add_box_shape(Vector3(x1 - 0.1, y + 1.5, cz), Vector3(0.42, 3.0, d))
	# перекладина над входом, вивіска й ліхтарі
	var cover = entry.geo
	cover.box(m.wood, Vector3(cx, y + 2.86, z1 - 0.11), Vector3(6.1, 0.3, 0.44), 0.0, true)
	cover.box(m.wood, Vector3(cx, y + 2.62, z1 + 1.08), Vector3(2.7, 0.66, 0.1), 0.0, true)
	cover.box(m.gold, Vector3(cx, y + 2.98, z1 + 1.08), Vector3(2.86, 0.08, 0.14))
	cover.box(m.gold, Vector3(cx, y + 2.26, z1 + 1.08), Vector3(2.86, 0.08, 0.14))
	var sign: Label3D = t.make_sign(TITLES[id], 0.0, 0.0066)
	entry.signs.append([sign, Vector3(cx, y + 2.62, z1 + 1.145)])
	# два ліхтарі на стовпчиках обабіч входу (стоять завжди)
	for px in [x0 + 3.9, x1 - 3.9]:
		var at := Vector3(px, y + 1.86, z1 + 1.05)
		geo.cylinder(m.iron, Vector3(at.x, y, at.z), 0.12, 0.06, 1.7, 8)
		geo.box(m.iron, at + Vector3(0.0, -0.19, 0.0), Vector3(0.3, 0.06, 0.3))
		geo.box(m.lantern, at, Vector3(0.22, 0.3, 0.22))
		geo.cylinder(m.iron, at + Vector3(0.0, 0.17, 0.0), 0.24, 0.03, 0.18, 8)
		geo.add_cylinder_shape(Vector3(at.x, y, at.z), 0.14, 2.0)
	t.house_boxes.append([Vector2(cx, cz), Vector2(w * 0.5 + 0.2, d * 0.5 + 0.2), 0.0, id])
	if id == "smithy":
		_smithy(x0, x1, z0, z1, y, cover)
	else:
		_barracks(x0, x1, z0, z1, y, cover)

## Дах і вивіски кожної зали — окремими вузлами в шматку світу.
func finish() -> void:
	for entry: Dictionary in _covers:
		var nodes := {}
		for cell: Vector2i in entry.bake.zones.keys():
			var mesh: ArrayMesh = entry.bake.build_mesh_for(cell)
			if mesh == null:
				continue
			var visual := MeshInstance3D.new()
			visual.name = "Roof"
			visual.mesh = mesh
			_cover_node(entry, cell, nodes).add_child(visual)
		for pair: Array in entry.signs:
			var at: Vector3 = pair[1]
			var cell: Vector2i = t.host.cell_of_xz(at.x, at.z)
			var label: Label3D = pair[0]
			label.position = t.host.local_of(cell, at.x, at.y, at.z)
			_cover_node(entry, cell, nodes).add_child(label)

func _cover_node(entry: Dictionary, cell: Vector2i, nodes: Dictionary) -> Node3D:
	if not nodes.has(cell):
		var node := Node3D.new()
		node.name = "Cover_%s" % entry.id
		node.set_meta(&"cover_rect", entry.rect)
		nodes[cell] = node
		t.host.add_extra(cell, node)
	return nodes[cell]

# ------------------------------------------------------------------ кузня

func _smithy(x0: float, x1: float, z0: float, z1: float, y: float, cover) -> void:
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var back := z0 + WALL_IN
	# горн із витяжкою й димарем
	var hx := cx - 5.0
	var hz := back + 0.75
	geo.box(m.stone, Vector3(hx, y + 0.47, hz), Vector3(2.5, 0.94, 1.4))
	geo.add_box_shape(Vector3(hx, y + 0.47, hz), Vector3(2.5, 0.94, 1.4))
	geo.box(m.slate, Vector3(hx, y + 0.98, hz), Vector3(2.68, 0.1, 1.55))
	geo.box(m.hall_coal, Vector3(hx, y + 1.06, hz), Vector3(1.7, 0.1, 0.85))
	for k in 26:
		var at := Vector3(hx + rng.randf_range(-0.75, 0.75), y + 1.12 + rng.randf_range(0.0, 0.06), hz + rng.randf_range(-0.34, 0.34))
		_lump(m.coal if k % 3 == 0 else m.hall_coal, at, rng.randf_range(0.08, 0.15))
	t.add_fx("fire_big", Vector3(hx, y + 1.2, hz))
	for side in [-1.0, 1.0]:
		geo.box(m.stone, Vector3(hx + side * 1.05, y + 1.5, hz - 0.5), Vector3(0.24, 1.0, 0.3))
	geo.cylinder(m.slate, Vector3(hx, y + 1.98, hz - 0.08), 1.45, 0.62, 1.02, 4, PI * 0.25, false)
	geo.box(m.iron, Vector3(hx, y + 2.02, hz - 0.08), Vector3(2.12, 0.1, 2.12))
	geo.box(m.stone, Vector3(hx, y + 3.15, hz - 0.12), Vector3(0.86, 0.34, 0.86))
	cover.box(m.stone, Vector3(hx, y + 5.55, hz - 0.12), Vector3(0.86, 4.5, 0.86))
	cover.box(m.slate, Vector3(hx, y + 7.9, hz - 0.12), Vector3(1.12, 0.24, 1.12), 0.0, true)
	cover.box(m.hall_coal, Vector3(hx, y + 8.06, hz - 0.12), Vector3(0.6, 0.1, 0.6))
	# міхи біля горна: дві дошки, шкіряні складки й сопло
	var bx := hx + 2.05
	geo.box(m.wood, Vector3(bx, y + 0.28, hz), Vector3(0.14, 0.56, 0.5))
	geo.box(m.wood, Vector3(bx + 0.08, y + 0.6, hz), Vector3(1.05, 0.09, 0.72))
	geo.box(m.hall_leather, Vector3(bx + 0.14, y + 0.76, hz), Vector3(0.86, 0.24, 0.58))
	geo.box_basis(m.wood, Vector3(bx + 0.12, y + 0.96, hz), Vector3(1.05, 0.09, 0.72), Basis(Vector3.BACK, deg_to_rad(11.0)))
	geo.box(m.iron, Vector3(bx - 0.62, y + 0.72, hz), Vector3(0.42, 0.1, 0.12))
	geo.add_box_shape(Vector3(bx, y + 0.5, hz), Vector3(1.1, 1.0, 0.75))
	# купа вугілля
	for k in 34:
		var spread := 0.52 - 0.12 * float(k % 3)
		var at := Vector3(x0 + 0.85 + rng.randf_range(-spread, spread), y + 0.07 + 0.11 * float(k % 3), cz - 1.35 + rng.randf_range(-spread, spread))
		_lump(m.hall_coal, at, rng.randf_range(0.11, 0.2))
	geo.add_box_shape(Vector3(x0 + 0.8, y + 0.2, cz - 1.35), Vector3(0.9, 0.4, 0.9))
	# діжка з водою для гартування
	var quench := Vector2(cx - 1.35, cz - 1.9)
	t.prop(P + "Barrel.gltf", quench.x, quench.y, 0.0, 1.0, {"collide": "cyl"})
	geo.disc_up(m.hall_water, Vector3(quench.x, y + 0.93, quench.y), 0.27, 12)
	# стійки, мечі й щити на задній стіні
	t.prop(P + "WeaponStand.gltf", cx + 0.2, back + 0.55, 0.0, 1.0, {"collide": "box", "center": true})
	geo.box(m.wood, Vector3(cx + 0.2, y + 2.12, back + 0.05), Vector3(1.9, 0.12, 0.06))
	for k in 4:
		t.prop(P + "Sword_Bronze.gltf", cx - 0.45 + k * 0.45, back + 0.12, 0.0, 1.25, {"y": y + 1.62})
	for sx in [2.1, 3.3]:
		t.prop(P + "Shield_Wooden.gltf", cx + sx, back + 0.02, 0.0, 1.15, {"y": y + 2.05})
	t.prop(P + "Shield_Wooden.gltf", cx - 2.0, back + 0.02, 0.0, 1.15, {"y": y + 2.05})
	# стіл із заготовками: зливки й меч на столі
	var table := Vector2(cx + 3.4, back + 0.75)
	var info: Dictionary = t.prop(P + "Table_Large.gltf", table.x, table.y, 0.0, 0.95, {"collide": "box", "center": true})
	if not info.is_empty():
		var top: float = info.top
		_ingots(Vector3(table.x - 0.75, top, table.y), m.iron)
		_ingots(Vector3(table.x - 0.3, top, table.y - 0.1), m.hall_bronze)
		_ingots(Vector3(table.x + 0.15, top, table.y + 0.06), m.gold)
		var lying := Basis(Vector3.UP, deg_to_rad(70.0)) * Basis(Vector3.RIGHT, deg_to_rad(90.0))
		t.prop(P + "Sword_Bronze.gltf", table.x + 0.65, table.y - 0.2, 0.0, 1.15, {"y": top + 0.04, "basis": lying})
	t.prop(P + "Crate_Metal.gltf", x1 - 0.85, back + 0.7, 0.2, 1.0, {"collide": "box"})
	# верстак і точило біля східної стіни
	t.prop(P + "Workbench_Drawers.gltf", x1 - WALL_IN - 0.55, cz - 0.4, -PI * 0.5, 1.0, {"collide": "box", "center": true})
	t.prop(P + "Whetstone.gltf", x1 - 1.2, cz + 2.0, -PI * 0.5, 1.0, {"collide": "box", "center": true})
	t.prop(P + "Peg_Rack.gltf", x0 + WALL_IN + 0.03, cz + 0.9, PI * 0.5, 1.0, {"y": y + 1.5})
	var leaning := Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, deg_to_rad(-12.0))
	t.prop(P + "Axe_Bronze.gltf", x0 + 0.52, cz + 0.5, 0.0, 1.2, {"y": y + 0.35, "basis": leaning})
	t.prop(P + "Pickaxe_Bronze.gltf", x0 + 0.52, cz + 1.2, 0.0, 1.2, {"y": y + 0.35, "basis": leaning})
	# бочки, ящики, ланцюг
	t.prop(P + "Barrel.gltf", x0 + 0.85, z1 - 1.0, 0.0, 1.0, {"collide": "cyl"})
	t.prop(P + "Barrel.gltf", x0 + 1.75, z1 - 0.85, 0.0, 0.9, {"collide": "cyl"})
	t.prop(P + "Crate_Wooden.gltf", x1 - 0.95, z1 - 1.05, 0.3, 1.0, {"collide": "box"})
	t.prop(P + "Chain_Coil.gltf", cx + 1.3, cz - 1.7, 0.6)
	t.prop(P + "Bucket_Metal.gltf", cx - 2.6, cz - 1.2, 0.0)
	t.prop(P + "Lantern_Wall.gltf", x0 + WALL_IN, cz + 2.3, PI * 0.5, 0.8, {"y": y + 1.35})
	t.prop(P + "Lantern_Wall.gltf", x1 - WALL_IN, cz + 0.9, -PI * 0.5, 0.8, {"y": y + 1.35})

## Нерівна грудка (вугілля, руда): брус, повернутий як завгодно.
func _lump(mat: Dictionary, at: Vector3, size: float) -> void:
	var tilt := Basis.from_euler(Vector3(rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU)))
	geo.box_basis(mat, at, Vector3(size, size * 0.8, size * 1.15), tilt, true)

## Стосик зливків.
func _ingots(at: Vector3, mat: Dictionary) -> void:
	for row in 2:
		for k in 3 - row:
			geo.box(mat, at + Vector3(0.0, 0.05 + 0.09 * row, -0.18 + 0.18 * k + 0.09 * row), Vector3(0.34, 0.085, 0.14))

# ------------------------------------------------------------------ казарма Наставниці

func _barracks(x0: float, x1: float, z0: float, z1: float, y: float, cover) -> void:
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var back := z0 + WALL_IN
	# червона доріжка від входу до Наставниці
	var from := z1 - 0.1
	var to := cz - 1.5
	geo.box(m.banner_red, Vector3(cx, y + 0.035, (from + to) * 0.5), Vector3(1.8, 0.02, from - to))
	for side in [-1.0, 1.0]:
		geo.box(m.gold, Vector3(cx + side * 0.82, y + 0.048, (from + to) * 0.5), Vector3(0.09, 0.012, from - to - 0.16))
	# стяги п'яти класів на задній стіні
	for k in 5:
		var bx := cx - 4.4 + k * 2.2
		t._banner(Vector3(bx, y + 2.84, back + 0.05), 0.0, m[CLASS_CLOTH[k]], 1.05, 1.85)
	for sx in [-3.3, 3.3]:
		t.prop(P + "Lantern_Wall.gltf", cx + sx, back, 0.0, 0.7, {"y": y + 1.35})
	# стіл із картою, книжкова шафа, пюпітр
	var table := Vector2(cx + 2.8, back + 0.85)
	var info: Dictionary = t.prop(P + "Table_Large.gltf", table.x, table.y, 0.0, 0.95, {"collide": "box", "center": true})
	if not info.is_empty():
		var top: float = info.top
		geo.box(m.banner_cream, Vector3(table.x - 0.1, top + 0.012, table.y), Vector3(1.25, 0.012, 0.7), 0.08)
		for p: Array in [[-0.4, 0.1, "banner_red"], [0.05, -0.15, "banner_blue"], [0.3, 0.12, "banner_green"]]:
			geo.cylinder(m[p[2]], Vector3(table.x + float(p[0]), top + 0.02, table.y + float(p[1])), 0.05, 0.01, 0.12, 6)
		t.prop(P + "Scroll_2.gltf", table.x + 0.75, table.y - 0.15, 0.5, 1.0, {"y": top})
		t.prop(P + "CandleStick_Triple.gltf", table.x - 0.82, table.y + 0.1, 0.0, 1.0, {"y": top})
	t.prop(P + "Bookcase_2.gltf", x1 - 1.2, back + 0.24, 0.0, 1.0, {"collide": "box", "center": true})
	t.prop(P + "BookStand.gltf", cx - 1.8, cz - 1.7, 0.35, 1.0, {"collide": "cyl"})
	t.prop(P + "Chest_Wood.gltf", x0 + 1.1, back + 0.5, 0.0, 0.85, {"collide": "box", "center": true})
	# манекени зі спорядженням класів уздовж східної стіни
	for k in 5:
		_mannequin(Vector3(x1 - WALL_IN - 0.55, y, cz - 1.7 + k * 1.15), k)
	# тренувальний куток: коло на підлозі, манекени для ударів, стійки зі зброєю
	var ring := Vector3(cx - 3.9, y + 0.035, cz + 0.7)
	geo.ring_up(m.banner_gold, ring, 1.35, 1.5, 28)
	geo.ring_up(m.banner_cream, ring + Vector3(0.0, 0.002, 0.0), 0.52, 0.62, 18)
	for p: Array in [[x0 + 1.3, cz - 0.7], [x0 + 1.3, cz + 1.9]]:
		t.prop(P + "Dummy.gltf", p[0], p[1], PI * 0.5, 1.0, {"collide": "cyl"})
	t.prop(P + "WeaponStand.gltf", x0 + WALL_IN + 0.55, cz - 2.2, PI * 0.5, 1.0, {"collide": "box", "center": true})
	t.prop(P + "WeaponStand.gltf", x0 + WALL_IN + 0.55, z1 - 0.95, PI * 0.5, 1.0, {"collide": "box", "center": true})
	for dz in [-1.1, 0.9]:
		t.prop(P + "Shield_Wooden.gltf", x0 + WALL_IN + 0.02, cz + float(dz), PI * 0.5, 1.2, {"y": y + 2.0})
	t.prop(P + "Bench.gltf", cx + 2.6, z1 - 0.85, 0.0, 0.9, {"collide": "box", "center": true})
	t.prop(P + "Barrel.gltf", cx - 2.1, z1 - 0.8, 0.0, 0.9, {"collide": "cyl"})
	# два стяги на звисі даху обабіч вивіски
	for px in [x0 + 2.0, x1 - 2.0]:
		t._banner(Vector3(px, y + 2.3, z1 + 1.04), 0.0, m.banner_red, 0.9, 1.35, cover)

## Манекен зі спорядженням класу: 0 мечник, 1 танк, 2 маг, 3 лучник, 4 друїд. Лицем на захід.
func _mannequin(base: Vector3, kind: int) -> void:
	var cloth: Dictionary = m[CLASS_CLOTH[kind]]
	geo.cylinder(m.wood, base, 0.34, 0.28, 0.12, 10)
	geo.cylinder(m.wood, base + Vector3(0.0, 0.1, 0.0), 0.06, 0.06, 0.85, 6)
	geo.cylinder(cloth, base + Vector3(0.0, 0.82, 0.0), 0.27, 0.2, 0.62, 8)
	geo.box(m.iron if kind <= 1 else cloth, base + Vector3(0.0, 1.43, 0.0), Vector3(0.28, 0.16, 0.7))
	geo.box(m.gold, base + Vector3(0.0, 0.96, 0.0), Vector3(0.5, 0.08, 0.5))
	var head := base + Vector3(0.0, 1.52, 0.0)
	if kind == 2 or kind == 4:
		geo.cylinder(cloth, head, 0.24, 0.02, 0.46, 8)
	else:
		geo.cylinder(m.iron, head, 0.17, 0.15, 0.22, 8)
		geo.cylinder(m.iron, head + Vector3(0.0, 0.22, 0.0), 0.15, 0.02, 0.12, 8)
	var hand := base + Vector3(-0.05, 0.0, 0.46)
	match kind:
		0:
			t.prop(P + "Sword_Bronze.gltf", hand.x, hand.z, PI * 0.5, 1.2, {"y": base.y + 0.9})
		1:
			t.prop(P + "Shield_Wooden.gltf", base.x - 0.3, base.z, -PI * 0.5, 1.35, {"y": base.y + 1.12})
			geo.cylinder(m.gold, base + Vector3(-0.55, 1.12, 0.0), 0.07, 0.07, 0.05, 8)
		2, 4:
			geo.cylinder(m.wood, hand, 0.035, 0.03, 1.75, 6)
			geo.cylinder(m.portal_rune if kind == 2 else m.glow_green, hand + Vector3(0.0, 1.75, 0.0), 0.11, 0.03, 0.2, 8)
		3:
			for k in 7:
				var a := -1.2 + k * 0.4
				geo.box_basis(m.wood, hand + Vector3(0.0, 0.95 + sin(a) * 0.6, cos(a) * 0.22 - 0.22), Vector3(0.05, 0.28, 0.05),
					Basis(Vector3.RIGHT, -a * 0.35))
	geo.add_cylinder_shape(base, 0.36, 1.7)
