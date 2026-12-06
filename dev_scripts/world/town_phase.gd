extends RefCounted

## ФАЗА «МІСТО» будівника світу. Бере розкладку з world.json (її пише gen_world.py) і
## ставить у шматки: підпірні мури на кручах між терасами (скін по сітці висот +
## парапет), сходи (щаблі й щоки), будинки з набору, фонтан, міську брану й стіни,
## портал. Реквізит жителів, ринок, таверна, ліхтарі — у town_dress.gd.
##
## Правила:
##  * колайдер = точна форма того, що видно (брус будинку, циліндр чаші, брус парапету);
##    дрібниці без колайдера; сходи й мури спираються на сам рельєф (рампа/круча);
##  * усе, що можна, зливається в один меш на матеріал у шматку (BakeLib / GeoLib);
##  * «живі» речі (вогонь, вода, бризки) — окремі вузли-мітки у групі Fx шматка.

const BakeLib = preload("res://dev_scripts/world/bake_lib.gd")
const GeoLib = preload("res://dev_scripts/world/geo_lib.gd")
const HouseKit2 = preload("res://dev_scripts/world/house_kit2.gd")
const HousePalette = preload("res://dev_scripts/world/house_palette.gd")
const Dress = preload("res://dev_scripts/world/town_dress.gd")
const PoiDress = preload("res://dev_scripts/world/poi_dress.gd")

const V := "res://assets/models/haven/village/"
const P := "res://assets/models/haven/props/"
const N := "res://assets/models/haven/nature/"
const TEX := "res://assets/textures/world/"

## Висота й товщина парапету над терасою.
const COPING_H := 0.5
const COPING_W := 0.55
## Наскільки опускаємо ВИГЛЯД землі під сходами (колізія лишається рампою).
const STAIR_TRENCH := 0.3

var host
var world: Dictionary
var bake
var geo
var dress
var poi
var m := {}
var stairs: Array = []
var warnings: Array = []
var fx_nodes := {}
var live_nodes := {}
var house_boxes: Array = []        # для перевірки реквізиту: [центр Vector2, піврозміри Vector2, yaw]
var occupied_circles: Array = []   # зайняте реквізитом: [центр Vector2, радіус] — рослинність сюди не ставимо
var _scene_cache := {}
var _fx_count := 0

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
	_prepare_stairs()
	_build_walls()
	_build_stairs()
	_build_houses()
	_build_fountain()
	_build_gate()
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
	m.wood = geo.material("wood", TEX + "wood_paint.png", Color(1.0, 0.95, 0.88), Vector2(1.6, 0.8))
	m.cobble = geo.material("cobble", TEX + "cobble.png", Color(0.93, 0.9, 0.84), Vector2(3.0, 3.0))
	m.iron = geo.material("iron", "", Color(0.2, 0.2, 0.23), Vector2(1.0, 1.0))
	m.gold = geo.material("gold", "", Color(1.0, 0.78, 0.3), Vector2(1.0, 1.0))
	m.lantern = geo.material("lantern", "", Color(1.0, 0.74, 0.34), Vector2(1.0, 1.0), 1.6)
	m.coal = geo.material("coal", "", Color(1.0, 0.3, 0.08), Vector2(1.0, 1.0), 2.0)
	m.glow_green = geo.material("glow_green", "", Color(0.4, 1.0, 0.45), Vector2(1.0, 1.0), 1.4)
	m.stone_fade = geo.material("stone_fade", TEX + "wall.png", Color(0.97, 0.92, 0.84), Vector2(2.0, 2.0), 0.0, true)

# ------------------------------------------------------------------ сходи (дані)

func _prepare_stairs() -> void:
	for s: Dictionary in world.stairs:
		var a := Vector2(s.a[0], s.a[1])
		var b := Vector2(s.b[0], s.b[1])
		var d := b - a
		var length := d.length()
		var u := d / length
		stairs.append({"id": s.id, "a": a, "b": b, "w": float(s.w), "ya": float(s.ya), "yb": float(s.yb),
			"u": u, "l": Vector2(-u.y, u.x), "len": length})

## Наскільки опустити ВИГЛЯД землі в точці (колізія лишається рампою): щаблі лежать зверху.
## Формули збігаються з gen_world.apply_stairs, на краях знижка зводиться нанівець — без «ями» біля майданчиків.
func lower_at(x: float, z: float) -> float:
	var drop := 0.0
	for st: Dictionary in stairs:
		var d := Vector2(x, z) - (st.a as Vector2)
		var t: float = d.dot(st.u) / float(st.len)
		if t < -0.001 or t > 1.001:
			continue
		var lat: float = absf(d.dot(st.l))
		var w: float = st.w
		var mask := 1.0 - smoothstep(w * 0.5 - 0.2, w * 0.5 + 0.7, lat)
		var taper := smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.88, 1.0, t))
		drop = maxf(drop, mask * taper * STAIR_TRENCH)
	return drop

# ------------------------------------------------------------------ мури

func _build_walls() -> void:
	for wall: Dictionary in world.walls:
		var a := Vector2(wall.a[0], wall.a[1])
		var b := Vector2(wall.b[0], wall.b[1])
		var low := Vector2(wall.n[0], wall.n[1])          # напрямок «вниз» (на нижню терасу)
		var along := (b - a).normalized()
		var length := a.distance_to(b)
		var on_x := absf(along.x) > 0.5
		# скін круті: від верхнього краю до сусідньої лінії вузлів на нижній терасі (1 м)
		var cuts: Array = [0.0]
		var start_axis: float = a.x if on_x else a.y
		var k := ceilf(start_axis + 0.001)
		while k < start_axis + length - 0.001:
			cuts.append(k - start_axis)
			k += 1.0
		cuts.append(length)
		var out_dir := Vector3(low.x, 0.55, low.y).normalized()
		var top_y := -INF
		for i in cuts.size() - 1:
			var p0 := a + along * float(cuts[i])
			var p1 := a + along * float(cuts[i + 1])
			var q0 := p0 + low
			var q1 := p1 + low
			var A := Vector3(p0.x, ground(p0.x, p0.y), p0.y)
			var B := Vector3(p1.x, ground(p1.x, p1.y), p1.y)
			var C := Vector3(q1.x, ground(q1.x, q1.y), q1.y)
			var D := Vector3(q0.x, ground(q0.x, q0.y), q0.y)
			top_y = maxf(top_y, maxf(A.y, B.y))
			if A.y - D.y < 0.5 and B.y - C.y < 0.5:
				continue
			var face_n := (B - A).cross(D - A)
			if face_n.dot(out_dir) < 0.0:
				face_n = -face_n
			face_n = face_n.normalized() * 0.04
			var center := (A + B + C + D) * 0.25
			geo.quad(m.stone, A + face_n, B + face_n, C + face_n, D + face_n, center - out_dir)
		# парапет по верхньому краю (всередині тераси, трохи виступає над кручею)
		var mid := (a + b) * 0.5 - low * (COPING_W * 0.5 - 0.12)
		var yaw := 0.0 if on_x else PI * 0.5
		var cy := top_y - 0.05 + COPING_H * 0.5 + 0.025
		var size := Vector3(length, COPING_H + 0.05, COPING_W)
		geo.box(m.stone, Vector3(mid.x, cy, mid.y), size, yaw)
		geo.add_box_shape(Vector3(mid.x, cy, mid.y), size, yaw)
		# стовпи на кінцях
		for e in [a - along * 0.2, b + along * 0.2]:
			var ey := ground(e.x, e.y)
			_pier(Vector2(e.x, e.y) - low * (COPING_W * 0.5 - 0.12), ey, 0.8, 1.25)

## Кам'яний стовп із шапкою; колайдер — сам стовп.
func _pier(pos: Vector2, base_y: float, width: float, height: float, mat_key: String = "stone") -> void:
	var c := Vector3(pos.x, base_y + height * 0.5 - 0.05, pos.y)
	geo.box(m[mat_key], c, Vector3(width, height + 0.05, width))
	geo.add_box_shape(c, Vector3(width, height + 0.05, width))
	geo.box(m[mat_key], Vector3(pos.x, base_y + height + 0.07, pos.y), Vector3(width + 0.22, 0.14, width + 0.22))

# ------------------------------------------------------------------ сходи (щаблі й щоки)

func _build_stairs() -> void:
	for st: Dictionary in stairs:
		var u: Vector2 = st.u
		var l: Vector2 = st.l
		var a: Vector2 = st.a
		var w: float = st.w
		var ya: float = st.ya
		var yb: float = st.yb
		var count := maxi(1, roundi((yb - ya) / 0.2))
		var rise := (yb - ya) / count
		var depth: float = float(st.len) / count
		var yaw := atan2(u.x, u.y)
		for i in count:
			var s := (i + 0.5) * depth
			var top := ya + rise * (i + 0.5)
			var thickness := rise + (0.5 if i == 0 else 0.1)
			var p := a + u * s
			geo.box(m.stone, Vector3(p.x, top - thickness * 0.5, p.y), Vector3(w, thickness, depth), yaw)
		# щоки з обох боків: висота парапету над рампою
		for side in [-1.0, 1.0]:
			var off: float = side * (w * 0.5 + 0.25)
			var p0: Vector2 = a + l * off
			var p1: Vector2 = (st.b as Vector2) + l * off
			var pts: Array = geo.ramp_prism(m.stone, Vector3(p0.x, ya, p0.y), Vector3(p1.x, yb, p1.y), 0.45, COPING_H, 0.6)
			geo.add_convex_shape(pts)
			_pier(p0 - u * 0.2, ya, 0.8, 1.15)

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

# ------------------------------------------------------------------ фонтан

func _build_fountain() -> void:
	var f: Dictionary = world.fountain
	var at := Vector3(f.pos[0], f.y, f.pos[1])
	var y0 := at.y
	# рівне кам'яне покриття довкола (лише візуальне, вровень із землею)
	geo.disc_up(m.cobble, at + Vector3(0, 0.04, 0), 4.9, 20)
	geo.ring_up(m.slate, at + Vector3(0, 0.05, 0), 4.55, 4.95, 20)
	# чаша: зовнішня стінка, облямівка, внутрішня стінка, дно
	geo.cylinder(m.marble, at + Vector3(0, 0.0, 0), 3.85, 3.75, 1.12, 16, 0.0, false)
	geo.ring_up(m.stone, at + Vector3(0, 1.12, 0), 3.1, 3.9, 16)
	geo.cylinder(m.marble, at + Vector3(0, 0.3, 0), 3.1, 3.1, 0.82, 16, 0.0, false, true)
	geo.disc_up(m.slate, at + Vector3(0, 0.3, 0), 3.1, 16)
	# колонa, середня чаша, верхня колонка, мала чаша, маківка
	geo.cylinder(m.marble, at + Vector3(0, 0.3, 0), 0.75, 0.5, 1.7, 12)
	geo.cylinder(m.marble, at + Vector3(0, 1.9, 0), 0.5, 1.7, 0.5, 14, 0.0, false)
	geo.cylinder(m.marble, at + Vector3(0, 2.1, 0), 1.7, 1.7, 0.3, 14, 0.0, false, true)
	geo.ring_up(m.stone, at + Vector3(0, 2.4, 0), 1.45, 1.85, 14)
	geo.disc_up(m.slate, at + Vector3(0, 2.1, 0), 1.7, 14)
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

# ------------------------------------------------------------------ брама й міська стіна

func _build_gate() -> void:
	var wall_z := 112.4
	var wall_h := 3.3
	for side in [-1.0, 1.0]:
		var x_in: float = 7.5 * side
		var x_out: float = 29.4 * side
		var cx := (x_in + x_out) * 0.5
		var length := absf(x_out - x_in)
		var base := ground(cx, wall_z)
		var size := Vector3(length, wall_h + 0.4, 1.2)
		var c := Vector3(cx, base + wall_h * 0.5 - 0.2, wall_z)
		geo.box(m.stone, c, size)
		geo.add_box_shape(c, size)
		geo.box(m.stone, Vector3(cx, base + wall_h + 0.07, wall_z), Vector3(length + 0.1, 0.14, 1.5))
		# зубці
		var count := int(length / 2.0)
		for i in count:
			var mx := minf(x_in, x_out) + (i + 0.5) * (length / count)
			geo.box(m.stone, Vector3(mx, base + wall_h + 0.14 + 0.35, wall_z), Vector3(0.95, 0.7, 1.2))
		_pier(Vector2(x_out, wall_z), base, 1.8, wall_h + 0.9)
	# склепіння брами між вежами: стінки-пілони до п'ят арки й сама арка з клинів
	var ground_y := ground(0.0, 111.0)
	var spring := 3.6                                   # висота п'яти арки над землею
	var r_out := 3.5                                    # впритул до веж (x = ±3.5)
	var r_in := 2.7
	for side in [-1.0, 1.0]:
		var jc := Vector3((r_in + r_out) * 0.5 * side, ground_y + spring * 0.5, 111.0)
		var js := Vector3(r_out - r_in, spring, 3.7)
		geo.box(m.stone, jc, js)
		geo.add_box_shape(jc, js)
	geo.arch(m.stone, Vector3(0.0, ground_y + spring, 111.0), r_in, r_out, 3.7, 13)

# ------------------------------------------------------------------ портал

func _build_portal() -> void:
	var p: Dictionary = world.portal
	var base := Vector3(p.pos[0], p.y, p.pos[1])
	# рівний майданчик із бруківки й кільце з плит
	geo.disc_up(m.cobble, base + Vector3(0, 0.04, 0), 4.9, 24)
	geo.ring_up(m.slate, base + Vector3(0, 0.05, 0), 4.4, 5.0, 24)
	geo.ring_up(m.stone, base + Vector3(0, 0.05, 0), 3.5, 3.7, 24)
	# арка: рама дверей із набору, збільшена
	var arch := prop(V + "DoorFrame_Round_Brick.gltf", base.x, base.z, 0.0, 1.75, {"y": base.y + 0.03})
	# стовпи з жаровнями обабіч
	for side in [-1.0, 1.0]:
		var x: float = base.x + side * 3.3
		_pier(Vector2(x, base.z), base.y, 0.9, 2.3)
		geo.cylinder(m.iron, Vector3(x, base.y + 2.45, base.z), 0.22, 0.55, 0.32, 10)
		geo.disc_up(m.coal, Vector3(x, base.y + 2.74, base.z), 0.5, 10)
		add_fx("fire", Vector3(x, base.y + 2.8, base.z))
	# напівколо стоячих каменів позаду (на північ) — «капличний пагорб»
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in 9:
		var a := deg_to_rad(-78.0 + 156.0 * i / 8.0)
		var r := 9.5 + rng.randf_range(-0.4, 0.4)
		var x := base.x + sin(a) * r
		var z := base.z - cos(a) * r
		var h := rng.randf_range(3.0, 4.6)
		var wdt := rng.randf_range(1.0, 1.5)
		var dep := rng.randf_range(0.8, 1.1)
		var gy := ground(x, z)
		var yaw := -a + rng.randf_range(-0.12, 0.12)
		var c := Vector3(x, gy + h * 0.5 - 0.2, z)
		geo.box(m.stone, c, Vector3(wdt, h + 0.4, dep), yaw)
		geo.add_box_shape(c, Vector3(wdt, h + 0.4, dep), yaw)
		if i % 2 == 0 and i > 0:
			pass
	return

# ------------------------------------------------------------------ допоміжне для реквізиту

## Модель із теки (повний шлях або з префіксом): ставимо в шматок, зливаємо; опційно колайдер.
## opts: y (абсолютна висота), dy, center (pos — центр габариту), collide ("box"|"cyl"|"none"), shrink, err, fade.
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
	var yaw_basis := Basis(Vector3.UP, yaw)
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

## Чи зайнята точка містом (будинок, реквізит, сходи, мур, фонтан, портал): рослинність туди не ставимо.
func is_occupied(x: float, z: float, margin: float) -> bool:
	var p := Vector2(x, z)
	if inside_house(x, z, margin + 0.4) != "":
		return true
	for c: Array in occupied_circles:
		if p.distance_to(c[0]) < float(c[1]) + margin:
			return true
	var fountain: Dictionary = world.fountain
	if p.distance_to(Vector2(fountain.pos[0], fountain.pos[1])) < 5.4 + margin:
		return true
	var portal: Dictionary = world.portal
	if p.distance_to(Vector2(portal.pos[0], portal.pos[1])) < 5.4 + margin:
		return true
	for st: Dictionary in stairs:
		var d := p - (st.a as Vector2)
		var t: float = d.dot(st.u)
		if t > -1.5 and t < float(st.len) + 1.5 and absf(d.dot(st.l)) < float(st.w) * 0.5 + 1.2 + margin:
			return true
	for wall: Dictionary in world.walls:
		var a := Vector2(wall.a[0], wall.a[1])
		var b := Vector2(wall.b[0], wall.b[1])
		var closest := Geometry2D.get_closest_point_to_segment(p, a, b)
		if p.distance_to(closest) < 2.0 + margin:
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
		var mesh: ArrayMesh = bake.build_mesh_for(cell)
		if mesh != null:
			var visual := MeshInstance3D.new()
			visual.name = "Town"
			visual.mesh = mesh
			host.add_extra(cell, visual)
			var tris := 0
			for s in mesh.get_surface_count():
				tris += (mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			heaviest = maxi(heaviest, tris)
			print("TOWN шматок ", cell, ": ", mesh.get_surface_count(), " поверхонь, ", tris, " трикутників")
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
