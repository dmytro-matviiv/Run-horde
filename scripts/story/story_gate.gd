class_name StoryGate
extends RefCounted

## Брама під горою: трирядна різьблена арка, велетенське кам'яне Око з
## повіками, скуте ланцюгами, рунне коло, обеліски й зелені вогні.
## Око розплющується, ланцюги рвуться — і тільки тоді йдуть стулки.

const EYE_HEIGHT := 14.3
const HALF_WIDTH := 3.7
const HALF_HEIGHT := 1.95

static func build(parent: Node3D, fixed: Node3D, base: Vector3) -> Dictionary:
	var stone := StoryDecor.textured("wall", 3.0, Color(0.95, 0.9, 1.18))
	var dark := StoryDecor.textured("rock", 3.0, Color(0.62, 0.6, 0.86))
	var gold := StoryDecor.textured("rock", 1.5, Color(1.6, 1.15, 0.4))
	var shine := PrologueWorld.glow(Color(0.35, 0.95, 0.8), 0.9)
	_arches(parent, fixed, base, stone, dark, gold, shine)
	_pylons(parent, fixed, base, stone, gold, shine)
	_approach(parent, fixed, base, stone, gold, shine)
	_tunnel(fixed, base, dark, shine)
	return _eye(parent, fixed, base, stone, gold)

# --- арка ---

static func _arches(parent: Node3D, fixed: Node3D, base: Vector3, stone: Material, dark: Material,
		gold: Material, shine: Material) -> void:
	const SPRING := 6.0
	# [радіус, виступ уперед, глибина, товщина, каменів]
	var layers := [[4.1, 0.3, 0.8, 0.72, 13], [4.95, 0.75, 0.9, 0.8, 15], [5.9, 1.2, 1.0, 0.92, 17]]
	for k in layers.size():
		var radius: float = layers[k][0]
		var out: float = layers[k][1]
		var depth: float = layers[k][2]
		var thick: float = layers[k][3]
		var count: int = layers[k][4]
		for i in count:
			var a := PI * (i + 0.5) / count
			var at := base + Vector3(cos(a) * radius, SPRING + sin(a) * radius, out)
			var long := PI * radius / count
			var proud := 0.1 if i % 2 == 0 else 0.0
			PrologueWorld.box(fixed, Vector3(long * 0.96, thick + proud, depth), at, stone if i % 2 == 0 else dark, Vector3(0, 0, a + PI * 0.5))
			if k == 0:
				PrologueWorld.rune_glyph(fixed, at + Vector3(0, 0, depth * 0.5 + 0.03), 0.0, 0.44, i, shine)
		# Золотий обідок по внутрішньому краю кожної арки.
		var inner := radius - thick * 0.5
		for i in 28:
			var a := PI * (i + 0.5) / 28.0
			PrologueWorld.box(fixed, Vector3(PI * inner / 28.0 + 0.03, 0.12, 0.14),
				base + Vector3(cos(a) * inner, SPRING + sin(a) * inner, out + depth * 0.5), gold, Vector3(0, 0, a + PI * 0.5))
		for side: float in [-1.0, 1.0]:
			var foot := base + Vector3(side * radius, 0, out)
			PrologueWorld.box(fixed, Vector3(thick + 0.3, 0.7, depth + 0.3), foot + Vector3(0, 0.35, 0), dark)
			PrologueWorld.cylinder(fixed, thick * 0.42, thick * 0.48, SPRING - 1.1, foot + Vector3(0, SPRING * 0.5 + 0.1, 0), stone, 10)
			PrologueWorld.cylinder(fixed, thick * 0.55, thick * 0.55, 0.16, foot + Vector3(0, 1.0, 0), gold, 10)
			PrologueWorld.cylinder(fixed, thick * 0.66, thick * 0.44, 0.45, foot + Vector3(0, SPRING - 0.5, 0), gold, 10)
			PrologueWorld.box(fixed, Vector3(thick + 0.28, 0.3, depth + 0.28), foot + Vector3(0, SPRING - 0.14, 0), dark)
			if k == 2:
				for j in 3:
					PrologueWorld.rune_glyph(fixed, foot + Vector3(0, 1.9 + j * 1.15, thick * 0.5), 0.0, 0.6, j + 3, shine)
	PrologueWorld.solid(parent, Vector3(2.9, 9, 1.8), base + Vector3(-5.2, 4.5, 0.8))
	PrologueWorld.solid(parent, Vector3(2.9, 9, 1.8), base + Vector3(5.2, 4.5, 0.8))
	# Замковий камінь: восьмикутний щит із черепом, над стулками — тимпан.
	var key := base + Vector3(0, SPRING + 6.0, 1.5)
	var forward := Vector3(PI * 0.5, 0, 0)
	PrologueWorld.cylinder(fixed, 1.05, 1.05, 0.45, key, gold, 8, forward)
	PrologueWorld.cylinder(fixed, 0.78, 0.78, 0.55, key, dark, 8, forward)
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		PrologueWorld.cylinder(fixed, 0.0, 0.16, 0.65, key + Vector3(cos(a), sin(a), 0) * 1.25, gold, 4, Vector3(0, 0, a - PI * 0.5))
	PrologueWorld.prop(parent, "res://assets/models/dungeon/Skull.fbx", key + Vector3(0, -0.65, 0.45), PI * 0.5, 1.25)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.56
	ring.outer_radius = 0.76
	ring.rings = 24
	ring.ring_segments = 6
	PrologueWorld.mesh(fixed, ring, base + Vector3(0, 8.9, 0.12), gold, Vector3(PI * 0.5, 0, 0))
	PrologueWorld.rune_glyph(fixed, base + Vector3(0, 8.9, 0.16), 0.0, 0.85, 1, shine)

# --- обеліски, стяги й вогні ---

static func _pylons(parent: Node3D, fixed: Node3D, base: Vector3, stone: Material, gold: Material, shine: Material) -> void:
	var dread := PrologueWorld.embroidery(Color(0.26, 0.07, 0.34), Color(1.0, 0.76, 0.28), Color(0.4, 1.0, 0.82))
	for side: float in [-1.0, 1.0]:
		var at := base + Vector3(side * 11.3, 0, 0.9)
		var turn := Vector3(0, PI * 0.25, 0)
		PrologueWorld.box(fixed, Vector3(2.7, 1.3, 2.3), at + Vector3(0, 0.65, 0), stone)
		PrologueWorld.cylinder(fixed, 0.75, 1.2, 15.0, at + Vector3(0, 8.8, 0), stone, 4, turn)
		PrologueWorld.cylinder(fixed, 1.28, 1.28, 0.3, at + Vector3(0, 1.45, 0), gold, 4, turn)
		PrologueWorld.cylinder(fixed, 1.0, 1.0, 0.32, at + Vector3(0, 11.6, 0), gold, 4, turn)
		PrologueWorld.cylinder(fixed, 0.95, 0.95, 0.4, at + Vector3(0, 16.4, 0), gold, 4, turn)
		for j in 6:
			var y := 2.7 + j * 1.45
			var face := lerpf(0.85, 0.53, (y - 1.3) / 15.0)
			PrologueWorld.rune_glyph(fixed, at + Vector3(0, y, face + 0.05), 0.0, 0.78, j + int(side + 1.0), shine)
		StoryDecor.crystals(fixed, at + Vector3(0, 16.5, 0), StoryDecor.TEAL, 1.5)
		PrologueWorld.banner(fixed, base + Vector3(side * 7.5, 0, 0.9), 0.0, 10.5, dread)
		# Чаша з зеленим вогнем.
		var fire := base + Vector3(side * 5.5, 0, 2.9)
		PrologueWorld.cylinder(fixed, 0.34, 0.62, 1.7, fire + Vector3(0, 0.85, 0), stone, 8)
		PrologueWorld.cylinder(fixed, 0.82, 0.4, 0.55, fire + Vector3(0, 1.95, 0), gold, 12)
		PrologueWorld.cylinder(fixed, 0.66, 0.66, 0.1, fire + Vector3(0, 2.2, 0), shine, 12)
		var flame := Fx.make_particles("flame_01", Color(0.3, 1.0, 0.78), 22, 0.9, 1.5, true)
		flame.position = fire + Vector3(0, 2.5, 0)
		flame.direction = Vector3.UP
		flame.spread = 14.0
		flame.initial_velocity_min = 0.8
		flame.initial_velocity_max = 2.0
		flame.gravity = Vector3.ZERO
		parent.add_child(flame)
		flame.emitting = true
		StoryDecor.pool(fixed, fire, 4.4, Color(0.25, 1.0, 0.75, 0.55))

## Хід під горою за стулками: стіни, склепіння, руни й сяйво в глибині.
static func _tunnel(fixed: Node3D, base: Vector3, dark: Material, shine: Material) -> void:
	var floor_stone := StoryDecor.textured("flagstone", 3.4, Color(0.6, 0.55, 0.8))
	PrologueWorld.box(fixed, Vector3(8.4, 0.06, 9.0), base + Vector3(0, 0.03, -5.0), floor_stone)
	PrologueWorld.box(fixed, Vector3(9.4, 1.2, 9.0), base + Vector3(0, 8.7, -5.2), dark)
	PrologueWorld.box(fixed, Vector3(9.4, 9.0, 0.8), base + Vector3(0, 4.5, -9.6), dark)
	for side: float in [-1.0, 1.0]:
		PrologueWorld.box(fixed, Vector3(0.9, 8.4, 9.0), base + Vector3(side * 4.4, 4.2, -5.0), dark)
		for i in 3:
			var z := -2.4 - i * 2.5
			PrologueWorld.box(fixed, Vector3(0.5, 8.4, 0.6), base + Vector3(side * 3.85, 4.2, z), dark)
			var rune := Node3D.new()
			rune.position = base + Vector3(side * 3.55, 3.4, z)
			fixed.add_child(rune)
			PrologueWorld.rune_glyph(rune, Vector3.ZERO, -side * PI * 0.5, 0.9, i * 2 + int(side + 1.0), shine)
		StoryDecor.pool(fixed, base + Vector3(side * 2.6, 0.06, -4.0), 1.9, Color(0.3, 1.0, 0.75, 0.4))
	var glow_wall := QuadMesh.new()
	glow_wall.size = Vector2(9.0, 9.5)
	var far := PrologueWorld.mesh(fixed, glow_wall, base + Vector3(0, 3.4, -9.1), StoryDecor.additive("glow_spot", Color(0.25, 1.0, 0.75, 0.75)))
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	StoryDecor.pool(fixed, base + Vector3(0, 0.06, -7.0), 3.6, Color(0.3, 1.0, 0.75, 0.6))

# --- поріг і дорога ---

static func _approach(parent: Node3D, fixed: Node3D, base: Vector3, stone: Material, gold: Material, shine: Material) -> void:
	PrologueWorld.cylinder(fixed, 6.9, 7.1, 0.09, base + Vector3(0, 0.045, 0.2), StoryDecor.textured("flagstone", 3.4, Color(0.8, 0.72, 1.0)), 40)
	PrologueWorld.cylinder(fixed, 7.25, 7.25, 0.06, base + Vector3(0, 0.03, 0.2), gold, 40)
	var disc := PlaneMesh.new()
	disc.size = Vector2.ONE * 9.0
	var seal := PrologueWorld.mesh(parent, disc, base + Vector3(0, 0.12, 3.2), StoryDecor.additive("seal", Color(0.5, 1.0, 0.85, 0.5)))
	seal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 6:
		for side: float in [-1.0, 1.0]:
			var at := base + Vector3(side * 2.55, 0, 7.6 + i * 2.7)
			var flat := Node3D.new()
			flat.position = at + Vector3(0, 0.07, 0)
			flat.rotation.x = -PI * 0.5
			fixed.add_child(flat)
			PrologueWorld.rune_glyph(flat, Vector3.ZERO, 0.0, 0.8, i * 2 + int(side + 1.0), shine)
			StoryDecor.pool(fixed, at, 1.0, Color(0.25, 0.95, 0.75, 0.3))
	# Бічні сходинки під вартовими.
	for side: float in [-1.0, 1.0]:
		for k in 3:
			PrologueWorld.box(fixed, Vector3(4.6 - k * 0.5, 0.3, 4.6 - k * 0.5),
				base + Vector3(side * 8.6, 0.15 + k * 0.3, 2.4), stone)

# --- Око ---

static func _eye(parent: Node3D, fixed: Node3D, base: Vector3, stone: Material, gold: Material) -> Dictionary:
	var centre := base + Vector3(0, EYE_HEIGHT, 0)
	# Рунне коло, що повільно обертається за Оком.
	var halo := Node3D.new()
	halo.position = centre + Vector3(0, 0, 0.08)
	parent.add_child(halo)
	var disc := PlaneMesh.new()
	disc.size = Vector2.ONE * 11.4
	var ring := PrologueWorld.mesh(halo, disc, Vector3.ZERO, StoryDecor.additive("seal", Color(0.55, 1.0, 0.88, 0.7)), Vector3(PI * 0.5, 0, 0))
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Кам'яні промені.
	for i in 22:
		var a := TAU * i / 22.0
		if cos(a) < -0.45:
			continue
		var from := Vector2(sin(a) * (HALF_WIDTH + 0.55), cos(a) * (HALF_HEIGHT + 0.75))
		var dir := from.normalized()
		var long := 2.3 if i % 2 == 0 else 1.25
		var mid := from + dir * long * 0.5
		PrologueWorld.cylinder(fixed, 0.0, 0.3 if i % 2 == 0 else 0.22, long, centre + Vector3(mid.x, mid.y, 0.25),
			gold if i % 2 == 0 else stone, 4, Vector3(0, 0, atan2(-dir.x, dir.y)))
	# Очниця: дві дуги з каменю й золота.
	for side: float in [1.0, -1.0]:
		for i in 18:
			var from := _arc(i / 18.0 * 2.0 - 1.0, side)
			var to := _arc((i + 1) / 18.0 * 2.0 - 1.0, side)
			var mid := (from + to) * 0.5
			var tilt := Vector3(0, 0, atan2(to.y - from.y, to.x - from.x))
			var long := from.distance_to(to) + 0.1
			PrologueWorld.box(fixed, Vector3(long, 0.56, 1.25), centre + Vector3(mid.x, mid.y + side * 0.2, 0.55), stone, tilt)
			PrologueWorld.box(fixed, Vector3(long, 0.17, 0.3), centre + Vector3(mid.x, mid.y + side * 0.02, 1.2), gold, tilt)
	for side: float in [-1.0, 1.0]:
		var knob := SphereMesh.new()
		knob.radius = 0.5
		knob.height = 1.0
		knob.radial_segments = 12
		knob.rings = 6
		PrologueWorld.mesh(fixed, knob, centre + Vector3(side * (HALF_WIDTH + 0.1), 0, 0.85), gold)
		PrologueWorld.cylinder(fixed, 0.0, 0.3, 1.9, centre + Vector3(side * (HALF_WIDTH + 1.35), 0, 0.7), gold, 4, Vector3(0, 0, -side * PI * 0.5))
	# Яблуко ока, райдужка й зіниця.
	var white := PrologueWorld.mesh(parent, _ball_mesh(), centre + Vector3(0, 0, 0.25), StoryDecor.textured("rock", 2.2, Color(1.35, 1.3, 1.4)))
	white.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var torus := TorusMesh.new()
	torus.inner_radius = 1.12
	torus.outer_radius = 1.42
	torus.rings = 32
	torus.ring_segments = 6
	PrologueWorld.mesh(parent, torus, centre + Vector3(0, 0, 0.72), gold, Vector3(PI * 0.5, 0, 0))
	PrologueWorld.cylinder(parent, 1.16, 1.16, 0.06, centre + Vector3(0, 0, 0.72), PrologueWorld.glow(Color(0.12, 0.75, 0.6), 1.0), 32, Vector3(PI * 0.5, 0, 0))
	PrologueWorld.cylinder(parent, 0.68, 0.68, 0.06, centre + Vector3(0, 0, 0.76), PrologueWorld.glow(Color(0.55, 1.0, 0.82), 1.6), 24, Vector3(PI * 0.5, 0, 0))
	# Прожилки райдужки.
	var vein := PrologueWorld.glow(Color(0.03, 0.32, 0.3), 1.0)
	for i in 20:
		var a := TAU * i / 20.0
		var long := 0.46 if i % 2 == 0 else 0.3
		PrologueWorld.box(parent, Vector3(long, 0.06, 0.04), centre + Vector3(cos(a), sin(a), 0) * (1.14 - long * 0.5) + Vector3(0, 0, 0.77),
			vein, Vector3(0, 0, a))
	var pupil := SphereMesh.new()
	pupil.radius = 0.3
	pupil.height = 0.6
	PrologueWorld.mesh(parent, pupil, centre + Vector3(0, 0, 0.82), PrologueWorld.glow(Color(0.01, 0.04, 0.05))).scale = Vector3(0.75, 3.4, 0.25)
	var flare_material := StoryDecor.additive("glow_spot", Color(0.3, 1.0, 0.8, 0.0)).duplicate() as StandardMaterial3D
	var quad := QuadMesh.new()
	quad.size = Vector2(9.0, 6.5)
	var flare := PrologueWorld.mesh(parent, quad, centre + Vector3(0, 0, 1.75), flare_material)
	flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Повіки з віями й сяйна щілина між ними.
	var skin := StoryDecor.textured("rock", 2.0, Color(0.9, 0.84, 1.15)).duplicate() as StandardMaterial3D
	skin.cull_mode = BaseMaterial3D.CULL_DISABLED
	var lids := []
	for side: float in [1.0, -1.0]:
		var lid := MeshInstance3D.new()
		lid.material_override = skin
		lid.position = centre
		parent.add_child(lid)
		var rim := MeshInstance3D.new()
		rim.material_override = PrologueWorld.glow(Color(0.45, 1.0, 0.82), 1.4) if side > 0.0 else gold
		rim.position = centre
		parent.add_child(rim)
		lids.append([lid, rim, side])
	var lashes := []
	for i in 9:
		var u := (i - 4) / 5.0
		var lash := Node3D.new()
		lash.position = centre
		parent.add_child(lash)
		PrologueWorld.cylinder(lash, 0.12, 0.0, 1.05 - absf(u) * 0.3, Vector3(0, -(1.05 - absf(u) * 0.3) * 0.5, 0), gold, 5)
		lash.rotation.z = u * 0.55
		lashes.append([lash, u])
	# Ланцюги, що тримають повіки.
	var chains := []
	for side: float in [-1.0, 1.0]:
		chains.append(StoryDecor.chain(parent, base + Vector3(side * 10.8, 16.6, 1.6),
			centre + Vector3(side * (HALF_WIDTH + 0.2), 0.3, 1.3), 1.6, 2.1))
		chains.append(StoryDecor.chain(parent, base + Vector3(side * 10.8, 11.6, 1.8),
			centre + Vector3(side * (HALF_WIDTH + 0.1), -0.3, 1.3), 1.2, 2.1))
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(0.35, 1.0, 0.8)
	lamp.light_energy = 0.9
	lamp.omni_range = 17.0
	lamp.position = centre + Vector3(0, -2.5, 4.5)
	parent.add_child(lamp)
	var gate := {"lids": lids, "lashes": lashes, "chains": chains, "flare": flare_material, "light": lamp,
		"halo": halo, "centre": centre}
	set_open(gate, 0.0)
	return gate

static func _arc(u: float, side: float) -> Vector2:
	return Vector2(u * HALF_WIDTH, side * HALF_HEIGHT * (1.0 - u * u))

static func _ball_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: Array = []
	for r in 9:
		var v := 1.0 - r / 4.0
		var row: Array[Vector3] = []
		for i in 25:
			var u := i / 12.0 - 1.0
			row.append(Vector3(u * HALF_WIDTH, v * HALF_HEIGHT * (1.0 - u * u), 0.45 * (1.0 - u * u) * (1.0 - v * v * 0.6)))
		rows.append(row)
	_strip(tool, rows)
	tool.generate_normals()
	return tool.commit()

## Ряди зверху вниз, точки зліва направо.
static func _strip(tool: SurfaceTool, rows: Array) -> void:
	for r in rows.size() - 1:
		var high: Array[Vector3] = rows[r]
		var low: Array[Vector3] = rows[r + 1]
		for i in high.size() - 1:
			for point: Vector3 in [high[i], high[i + 1], low[i + 1], high[i], low[i + 1], low[i]]:
				tool.add_vertex(point)

## Край повіки: 0 — зімкнені, 1 — розплющене.
static func _edge(u: float, side: float, open: float) -> float:
	return side * HALF_HEIGHT * (1.0 - u * u) * open * 0.88

static func set_open(gate: Dictionary, open: float) -> void:
	for entry: Array in gate.lids:
		var side: float = entry[2]
		var rows: Array = []
		var rim: Array = []
		var back: Array[Vector3] = []
		var mid: Array[Vector3] = []
		var front: Array[Vector3] = []
		var lip: Array[Vector3] = []
		for i in 25:
			var u := i / 12.0 - 1.0
			var x := u * HALF_WIDTH
			var top := side * HALF_HEIGHT * (1.0 - u * u)
			var edge := _edge(u, side, open)
			var swell := 1.0 - u * u
			back.append(Vector3(x, top, 0.62))
			mid.append(Vector3(x, lerpf(top, edge, 0.55), 0.72 + 0.62 * swell))
			front.append(Vector3(x, edge, 0.78 + 0.34 * swell))
			lip.append(Vector3(x, edge + side * 0.14, 0.86 + 0.36 * swell))
		var edge_front: Array[Vector3] = []
		for point: Vector3 in front:
			edge_front.append(point + Vector3(0, 0, 0.09))
		if side > 0.0:
			rows = [back, mid, front]
			rim = [lip, edge_front]
		else:
			rows = [front, mid, back]
			rim = [edge_front, lip]
		for pair: Array in [[entry[0], rows], [entry[1], rim]]:
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			_strip(tool, pair[1])
			tool.generate_normals()
			(pair[0] as MeshInstance3D).mesh = tool.commit()
	var centre: Vector3 = gate.centre
	for entry: Array in gate.lashes:
		var u: float = entry[1]
		(entry[0] as Node3D).position = centre + Vector3(u * HALF_WIDTH, _edge(u, 1.0, open), 0.9 + 0.36 * (1.0 - u * u))
		(entry[0] as Node3D).scale.y = lerpf(1.0, 0.35, open)
	var flare := gate.flare as StandardMaterial3D
	flare.albedo_color.a = open * 0.45
	(gate.light as OmniLight3D).light_energy = lerpf(0.9, 3.2, open)

## Ланцюги рвуться, повіки йдуть угору й униз.
static func open_eye(gate: Dictionary, seconds: float) -> void:
	var halo := gate.halo as Node3D
	var spin := halo.create_tween().set_loops()
	spin.tween_property(halo, "rotation:z", TAU, 18.0).from(0.0)
	for i in (gate.chains as Array).size():
		var chain := gate.chains[i] as Node3D
		var away := -1.0 if i < 2 else 1.0
		var tween := chain.create_tween()
		tween.tween_interval(0.12 * i)
		tween.tween_property(chain, "position", Vector3(away * 1.6, -19.0, 2.0), 1.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_callback(chain.hide)
	AudioManager.play(&"stone_break", -1.0, 0.0, 0.7)
	var eye := halo.create_tween()
	eye.tween_interval(0.5)
	eye.tween_method(func(value: float) -> void: set_open(gate, value), 0.0, 1.0, seconds) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
