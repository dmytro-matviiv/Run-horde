class_name CourtTraps
extends Node3D

## Пастки Двору Варти (пролог): плити з вогняними струменями й масивні маятники-леза.
## Плита спершу розжарюється (видно заздалегідь, 0.9 с), тоді б'є струменем і гасне.
## Маятник гойдається над стежкою — прослизай під ним, коли лезо йде вгору.
## Пастки б'ють лише героя; союзники в пролозі безсмертні проти них (вони «вчені»).

const PLATE_SIZE := 2.5
const PLATE_CYCLE := 3.9
const PLATE_WARN := 0.95
const PLATE_BURN := 0.7
const FIRE_RADIUS := 1.25
const HIT_FIRE := 0.16
const HIT_BLADE := 0.24

const PEND_PIVOT := 9.2
const PEND_LENGTH := 7.2
const PEND_RADIUS := 1.9
const PEND_HALF_HEIGHT := 0.7
const PEND_AMPLITUDE := 0.78
const PEND_PERIOD := 3.8

var hero: Node3D
var enabled := false

var _plates: Array[Dictionary] = []
var _pendulums: Array[Dictionary] = []
var _clock := 0.0
var _flame_texture: ImageTexture
var _flame_material: StandardMaterial3D
var _quiet := false

## Плити: сітка rows × columns навколо center (по осях x/z, row — вздовж z).
func add_plates(center: Vector3, rows: int, columns: int, step: Vector2) -> void:
	var base := StoryDecor.textured("wall", 2.0, Color(0.5, 0.5, 0.62))
	var rim := PrologueWorld.rough(Color(0.2, 0.19, 0.24))
	for r in rows:
		for c in columns:
			var at := center + Vector3((c - (columns - 1) * 0.5) * step.x, 0.0, (r - (rows - 1) * 0.5) * step.y)
			var holder := Node3D.new()
			holder.position = at
			add_child(holder)
			PrologueWorld.box(holder, Vector3(PLATE_SIZE + 0.3, 0.12, PLATE_SIZE + 0.3), Vector3(0, 0.02, 0), rim)
			PrologueWorld.box(holder, Vector3(PLATE_SIZE, 0.14, PLATE_SIZE), Vector3(0, 0.07, 0), base)
			var glow_material := StandardMaterial3D.new()
			glow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			glow_material.albedo_color = Color(0.2, 0.05, 0.02)
			glow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glow_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			glow_material.albedo_texture = _rune_texture()
			var quad := QuadMesh.new()
			quad.size = Vector2(PLATE_SIZE * 0.82, PLATE_SIZE * 0.82)
			var rune := PrologueWorld.mesh(holder, quad, Vector3(0, 0.152, 0), glow_material, Vector3(-PI * 0.5, 0, 0))
			rune.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var jet := _make_jet()
			jet.position = Vector3(0, 0.1, 0)
			jet.visible = false
			holder.add_child(jet)
			_plates.append({"at": at, "mat": glow_material, "jet": jet,
				"offset": float((r * 2 + c * 3) % 7) * 0.52, "hit": false, "state": 0})

## Маятник: опори — дві колони по боках стежки, поперечка вгорі, лезо внизу.
func add_pendulum(at: Vector3, span: float, phase: float) -> void:
	var iron := StoryDecor.iron()
	var stone := StoryDecor.textured("wall", 3.0, Color(0.6, 0.6, 0.76))
	# Стовпи стоять над проваллям, далі від розмаху леза.
	var post_x := span + 2.7
	for side: float in [-1.0, 1.0]:
		PrologueWorld.box(self, Vector3(1.3, PEND_PIVOT + 9.8, 1.3), at + Vector3(side * post_x, (PEND_PIVOT - 8.2) * 0.5, 0), stone)
	PrologueWorld.box(self, Vector3(post_x * 2.0 + 1.3, 0.9, 1.0), at + Vector3(0, PEND_PIVOT + 0.45, 0), stone)
	var pivot := Node3D.new()
	pivot.position = at + Vector3(0, PEND_PIVOT, 0)
	add_child(pivot)
	var rod := CylinderMesh.new()
	rod.top_radius = 0.08
	rod.bottom_radius = 0.08
	rod.height = PEND_LENGTH
	PrologueWorld.mesh(pivot, rod, Vector3(0, -PEND_LENGTH * 0.5, 0), iron)
	var cap := SphereMesh.new()
	cap.radius = 0.32
	cap.height = 0.64
	PrologueWorld.mesh(pivot, cap, Vector3.ZERO, iron)
	# Лезо: сталевий півмісяць, по краю якого горить руна.
	var blade := Node3D.new()
	blade.position = Vector3(0, -PEND_LENGTH, 0)
	pivot.add_child(blade)
	var steel := PrologueWorld.rough(Color(0.36, 0.38, 0.46), 0.15)
	steel.metallic = 0.6
	steel.roughness = 0.4
	steel.cull_mode = BaseMaterial3D.CULL_DISABLED
	PrologueWorld.mesh(blade, _crescent(PEND_RADIUS, 0.22), Vector3.ZERO, steel)
	var edge := PrologueWorld.glow(Color(1.0, 0.5, 0.2), 1.5)
	edge.cull_mode = BaseMaterial3D.CULL_DISABLED
	PrologueWorld.mesh(blade, _crescent(PEND_RADIUS * 1.01, 0.26, 0.16), Vector3.ZERO, edge)
	var hub := TorusMesh.new()
	hub.inner_radius = 0.22
	hub.outer_radius = 0.36
	PrologueWorld.mesh(blade, hub, Vector3(0, PEND_HALF_HEIGHT * 0.1, 0.14), PrologueWorld.glow(Color(0.35, 0.95, 0.8), 1.2), Vector3(PI * 0.5, 0, 0))
	_pendulums.append({"pivot": pivot, "blade": blade, "phase": phase, "angle": 0.0, "cool": 0.0})

## Півмісяць-«усмішка»: зовнішня дуга внизу, ріжки вгору. width — півширина,
## thick — товщина по z; band > 0 — лише вузька смуга вздовж зовнішнього краю.
## Центр меша лежить посередині півмісяця за висотою.
func _crescent(width: float, thick: float, band: float = 0.0) -> ArrayMesh:
	var outer_r := width * 1.06
	var tip := deg_to_rad(18.0)
	var right := Vector2(cos(tip), -sin(tip)) * outer_r
	var cy := outer_r * 0.95
	var inner_r := (right - Vector2(0.0, cy)).length()
	var a_right := atan2(right.y - cy, right.x)
	var a_left := atan2(right.y - cy, -right.x)
	var count := 24
	var outer: Array[Vector2] = []
	var inner: Array[Vector2] = []
	for i in count + 1:
		var u := float(i) / count
		var a := PI + tip + (PI - 2.0 * tip) * u
		var o := Vector2(cos(a), sin(a)) * outer_r
		outer.append(o)
		if band > 0.0:
			inner.append(o - o.normalized() * band)
		else:
			var b := lerpf(a_left, a_right, u)
			inner.append(Vector2(0.0, cy) + Vector2(cos(b), sin(b)) * inner_r)
	var low := 1e9
	var high := -1e9
	for point in outer + inner:
		low = minf(low, point.y)
		high = maxf(high, point.y)
	var shift := -(low + high) * 0.5
	var half := thick * 0.5
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in count:
		var o0 := outer[i]
		var o1 := outer[i + 1]
		var i0 := inner[i]
		var i1 := inner[i + 1]
		for z: float in [half, -half]:
			var order := [o0, o1, i1, o0, i1, i0] if z > 0.0 else [o0, i1, o1, o0, i0, i1]
			for point: Vector2 in order:
				tool.add_vertex(Vector3(point.x, point.y + shift, z))
		# Ріжучий край (зовнішня дуга) і внутрішня дуга.
		for pair: Array in [[o0, o1], [i1, i0]]:
			var p0: Vector2 = pair[0]
			var p1: Vector2 = pair[1]
			tool.add_vertex(Vector3(p0.x, p0.y + shift, half))
			tool.add_vertex(Vector3(p1.x, p1.y + shift, half))
			tool.add_vertex(Vector3(p1.x, p1.y + shift, -half))
			tool.add_vertex(Vector3(p0.x, p0.y + shift, half))
			tool.add_vertex(Vector3(p1.x, p1.y + shift, -half))
			tool.add_vertex(Vector3(p0.x, p0.y + shift, -half))
	tool.generate_normals()
	return tool.commit()

## Показати всі струмені на два кадри — шейдери й текстури готові наперед.
func warm() -> void:
	for plate: Dictionary in _plates:
		(plate.jet as Node3D).visible = true
	await get_tree().process_frame
	await get_tree().process_frame
	for plate: Dictionary in _plates:
		(plate.jet as Node3D).visible = false

## Увімкнути/вимкнути (поза двором усе стоїть).
func activate(on: bool) -> void:
	enabled = on
	if not on:
		for plate: Dictionary in _plates:
			_set_plate(plate, 0.0, false)
		for pendulum: Dictionary in _pendulums:
			(pendulum.pivot as Node3D).rotation.z = 0.0

func _physics_process(delta: float) -> void:
	if not enabled or hero == null:
		return
	_clock += delta
	for plate: Dictionary in _plates:
		_tick_plate(plate)
	for pendulum: Dictionary in _pendulums:
		_tick_pendulum(pendulum, delta)

func _tick_plate(plate: Dictionary) -> void:
	var t := fposmod(_clock + float(plate.offset), PLATE_CYCLE)
	if t < PLATE_WARN:
		_set_plate(plate, t / PLATE_WARN, false)
		plate.hit = false
	elif t < PLATE_WARN + PLATE_BURN:
		_set_plate(plate, 1.0, true)
		if not plate.hit:
			var gap := Vector2(hero.global_position.x - plate.at.x, hero.global_position.z - plate.at.z).length()
			if gap <= FIRE_RADIUS and hero.global_position.y < 3.0:
				plate.hit = true
				_hurt(HIT_FIRE, Vector3.ZERO)
	else:
		_set_plate(plate, 0.0, false)

func _set_plate(plate: Dictionary, warm: float, burning: bool) -> void:
	var material := plate.mat as StandardMaterial3D
	material.albedo_color = Color(0.2, 0.05, 0.02).lerp(Color(1.0, 0.42, 0.08), warm)
	var jet := plate.jet as Node3D
	if burning:
		if plate.state != 2:
			plate.state = 2
			jet.visible = true
			AudioManager.play_at(&"fire_burst", plate.at, -4.0, 1.0 + randf() * 0.1)
		var burn := clampf((fposmod(_clock + float(plate.offset), PLATE_CYCLE) - PLATE_WARN) / PLATE_BURN, 0.0, 1.0)
		var rise := clampf(burn * 5.0, 0.0, 1.0)
		var fade := clampf((1.0 - burn) * 3.0, 0.0, 1.0)
		jet.scale = Vector3(1.0 + 0.15 * sin(_clock * 40.0 + plate.offset), (0.15 + 0.85 * rise) * fade, 1.0)
	else:
		if plate.state == 2:
			jet.visible = false
		plate.state = 1 if warm > 0.0 else 0

func _tick_pendulum(pendulum: Dictionary, delta: float) -> void:
	var pivot := pendulum.pivot as Node3D
	var before: float = pendulum.angle
	var angle := sin((_clock + float(pendulum.phase)) / PEND_PERIOD * TAU) * PEND_AMPLITUDE
	pendulum.angle = angle
	pivot.rotation.z = angle
	pendulum.cool = maxf(float(pendulum.cool) - delta, 0.0)
	if pendulum.cool > 0.0:
		return
	var blade := pendulum.blade as Node3D
	var center := blade.global_position
	var mine := hero.global_position
	var dx := mine.x - center.x
	var dz := mine.z - center.z
	if absf(dz) > 0.75 or absf(dx) > PEND_RADIUS + 0.35:
		return
	# Лезо зачіпає, поки його низ нижче голови героя й воно рухається.
	var bottom := center.y - PEND_HALF_HEIGHT
	var speed := absf(angle - before) / maxf(delta, 0.001)
	if bottom < mine.y + 1.8 and center.y + PEND_HALF_HEIGHT > mine.y and speed > 0.2 and mine.y < 2.5:
		pendulum.cool = 1.1
		var push := Vector3(signf(angle - before), 0, 0) * 8.0
		_hurt(HIT_BLADE, push)
		AudioManager.play_at(&"hit_blade", mine, 2.0, 0.8)

func _hurt(part: float, push: Vector3) -> void:
	var armor: float = hero.get("_armor")
	var health: float = hero.get("max_hp")
	hero.call("take_damage", health * part * (100.0 + maxf(armor, 0.0)) / 100.0)
	if push != Vector3.ZERO and hero.has_method("knock_down"):
		hero.call("knock_down", push, 0.45)

# --- вигляд ---

func _make_jet() -> Node3D:
	var holder := Node3D.new()
	if _flame_material == null:
		_flame_material = StandardMaterial3D.new()
		_flame_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flame_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flame_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_flame_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_flame_material.albedo_texture = _flame_tex()
		_flame_material.albedo_color = Color(1.0, 0.85, 0.7)
	var quad := QuadMesh.new()
	quad.size = Vector2(2.4, 4.6)
	for i in 3:
		var node := MeshInstance3D.new()
		node.mesh = quad
		node.material_override = _flame_material
		node.position = Vector3(0, 2.3, 0)
		node.rotation.y = i * PI / 3.0
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(node)
	if PerfSettings.quality != PerfSettings.Quality.LOW:
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.55, 0.2)
		light.light_energy = 1.6
		light.omni_range = 6.0
		light.position = Vector3(0, 1.6, 0)
		holder.add_child(light)
	return holder

func _flame_tex() -> ImageTexture:
	if _flame_texture != null:
		return _flame_texture
	var w := 64
	var h := 128
	var image := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.08
	for y in h:
		var v := 1.0 - float(y) / (h - 1)
		for x in w:
			var u := (float(x) / (w - 1)) * 2.0 - 1.0
			var wobble := noise.get_noise_2d(x * 1.3, y * 0.7) * 0.28 * v
			var width := pow(1.0 - v, 0.55) * 0.92 + 0.08 - v * v * 0.35
			var edge := clampf(1.0 - absf(u + wobble) / maxf(width, 0.05), 0.0, 1.0)
			var power := pow(edge, 0.8) * clampf((1.0 - v) * 4.0, 0.0, 1.0) * (1.0 - pow(v, 3.0) * 0.55)
			var hot := clampf(power * 1.6 - 0.45, 0.0, 1.0)
			var color := Color(1.0, 0.45 + 0.5 * hot, 0.1 + 0.8 * hot)
			image.set_pixel(x, y, Color(color.r, color.g, color.b, clampf(power * 1.25, 0.0, 1.0)))
	_flame_texture = ImageTexture.create_from_image(image)
	return _flame_texture

static var _rune_tex: ImageTexture

static func _rune_texture() -> ImageTexture:
	if _rune_tex != null:
		return _rune_tex
	var size := 96
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var u := (x + 0.5) / size * 2.0 - 1.0
			var v := (y + 0.5) / size * 2.0 - 1.0
			var r := sqrt(u * u + v * v)
			var ring := smoothstep(0.08, 0.0, absf(r - 0.78))
			var inner := smoothstep(0.06, 0.0, absf(r - 0.46))
			# зубці-промені всередині кола
			var angle := atan2(v, u)
			var spokes := smoothstep(0.1, 0.0, absf(sin(angle * 4.0)) - 0.0) * smoothstep(0.78, 0.42, r) * smoothstep(0.2, 0.34, r)
			var power := clampf(ring + inner + spokes * 0.8, 0.0, 1.0)
			image.set_pixel(x, y, Color(1, 1, 1, power))
	_rune_tex = ImageTexture.create_from_image(image)
	return _rune_tex
