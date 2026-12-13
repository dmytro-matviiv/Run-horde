class_name ViyHazards
extends RefCounted

## Небезпеки бою з Вієм: брили зі склепіння, кам'яні хвилі по підлозі та
## клітка з коренів. Кожна — окремий вузол у групі GROUP, живе сама й сама
## прибирається; бос лише запускає їх і отримує влучання.

const GROUP := &"viy_hazards"
const DANGER := Color(0.35, 0.95, 0.8, 0.85)

static var _cache := {}

static func clear(tree: SceneTree) -> void:
	for node: Node in tree.get_nodes_in_group(GROUP):
		node.queue_free()

static func _adopt(parent: Node3D, node: Node3D) -> void:
	node.add_to_group(GROUP)
	parent.add_child(node)

static func _stone(color: Color, glow: float = 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f" % [color.to_html(), glow]
	if not _cache.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.95
		if glow > 0.0:
			material.emission_enabled = true
			material.emission = DANGER
			material.emission_energy_multiplier = glow
		_cache[key] = material
	return _cache[key]

## Неправильна брила з пласкими гранями.
static func rock_mesh() -> ArrayMesh:
	if _cache.has("rock"):
		return _cache["rock"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 771
	var top := Vector3(0, 1, 0)
	var bottom := Vector3(0, -1, 0)
	var upper: Array[Vector3] = []
	var lower: Array[Vector3] = []
	for i in 6:
		var a := TAU * i / 6.0
		var b := a + TAU / 12.0
		upper.append(Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(0.75, 1.15) + Vector3(0, rng.randf_range(0.2, 0.6), 0))
		lower.append(Vector3(cos(b), 0.0, sin(b)) * rng.randf_range(0.75, 1.15) + Vector3(0, rng.randf_range(-0.6, -0.2), 0))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var faces: Array = []
	for i in 6:
		var j := (i + 1) % 6
		faces.append([top, upper[j], upper[i]])
		faces.append([upper[i], upper[j], lower[i]])
		faces.append([upper[j], lower[j], lower[i]])
		faces.append([bottom, lower[i], lower[j]])
	for face: Array in faces:
		var a: Vector3 = face[0]
		var b: Vector3 = face[1]
		var c: Vector3 = face[2]
		# Обхід — за годинниковою стрілкою, якщо дивитись ззовні.
		if (b - a).cross(c - a).dot(a + b + c) > 0.0:
			var swap := b
			b = c
			c = swap
		for point: Vector3 in [a, b, c]:
			tool.add_vertex(point)
	tool.generate_normals()
	_cache["rock"] = tool.commit()
	return _cache["rock"]

## Брила з-під склепіння: пляма-попередження, за warn секунд — удар.
static func boulder(parent: Node3D, at: Vector3, radius: float, warn: float, on_hit: Callable) -> void:
	var marker := CombatVfx.make_telegraph(DANGER, radius)
	_adopt(parent, marker)
	marker.global_position = at + Vector3.UP * 0.06
	var rock := MeshInstance3D.new()
	rock.mesh = rock_mesh()
	rock.material_override = _stone(Color(0.34, 0.33, 0.38))
	rock.scale = Vector3.ONE * radius * 0.65
	_adopt(parent, rock)
	rock.global_position = at + Vector3.UP * 18.0
	rock.rotation = Vector3(randf() * 3.0, randf() * 3.0, randf() * 3.0)
	var fill := marker.create_tween()
	fill.tween_method(func(value: float) -> void:
		CombatVfx.set_param(marker, &"progress", value), 0.0, 1.0, warn)
	var fall := rock.create_tween()
	fall.tween_interval(maxf(warn - 0.5, 0.0))
	fall.tween_property(rock, "global_position", at + Vector3.UP * radius * 0.3, minf(warn, 0.5)) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_callback(func() -> void:
		marker.queue_free()
		Fx.puff(parent, at + Vector3.UP * 0.3, Color(0.6, 0.55, 0.5), radius * 1.7, 1.0)
		AudioManager.play_at(&"stone_break", at, -3.0, randf_range(0.8, 1.2))
		if on_hit.is_valid():
			on_hit.call(at, radius))
	fall.tween_interval(2.2)
	fall.tween_property(rock, "global_position", at + Vector3.DOWN * radius, 0.7)
	fall.tween_callback(rock.queue_free)

## Кільце кам'яних шипів розбігається від боса. Проскочити його можна лише
## перекатом: у мить, коли кільце під ногами, герой невразливий.
class Wave extends Node3D:
	const SPIKES := 72
	var radius := 3.0
	var speed := 8.5
	var reach := 24.0
	## Хто може потрапити: () -> Array[Node3D].
	var victims: Callable
	var on_hit: Callable
	var _field: MultiMeshInstance3D
	var _done := {}
	var _jitter := PackedFloat32Array()

	func _ready() -> void:
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		var cone := CylinderMesh.new()
		cone.top_radius = 0.02
		cone.bottom_radius = 0.34
		cone.height = 1.25
		cone.radial_segments = 5
		cone.rings = 1
		multi.mesh = cone
		multi.instance_count = SPIKES
		for i in SPIKES:
			_jitter.append(randf())
		_field = MultiMeshInstance3D.new()
		_field.multimesh = multi
		_field.material_override = ViyHazards._stone(Color(0.42, 0.55, 0.55), 0.55)
		add_child(_field)
		_place()

	func _place() -> void:
		for i in SPIKES:
			var a := TAU * i / SPIKES
			var out := Vector3(sin(a), 0.0, cos(a))
			var tall := 0.65 + _jitter[i] * 0.7
			var basis_ := Basis(Vector3(out.z, 0, -out.x).normalized(), 0.35 + _jitter[i] * 0.2).scaled(Vector3(1, tall, 1))
			_field.multimesh.set_instance_transform(i, Transform3D(basis_, out * (radius + (_jitter[i] - 0.5) * 0.3) + Vector3(0, tall * 0.55, 0)))

	func _physics_process(delta: float) -> void:
		radius += speed * delta
		if radius > reach:
			queue_free()
			return
		_place()
		if not victims.is_valid():
			return
		for node: Node3D in victims.call():
			if _done.has(node):
				continue
			var gap := Vector2(node.global_position.x - global_position.x, node.global_position.z - global_position.z).length()
			# Союзники бачать хвилю й перекочуються крізь неї самі.
			if node is StoryFighter and gap > radius and gap - radius < speed * 0.22:
				(node as StoryFighter).hop(global_position - node.global_position)
			if absf(gap - radius) < 0.5:
				_done[node] = true
				on_hit.call(node)

static func wave(parent: Node3D, center: Vector3, start: float, victims: Callable, on_hit: Callable) -> void:
	var ring := Wave.new()
	ring.radius = start
	ring.victims = victims
	ring.on_hit = on_hit
	ring.add_to_group(GROUP)
	parent.add_child(ring)
	ring.global_position = Vector3(center.x, 0.0, center.z)
	AudioManager.play_at(&"slam", center, 3.0, 0.6)

## Клітка з коренів для Enemy3D: дванадцять жмутів вигинаються над полоненим.
## offset — де стоїть полонений відносно самої «цілі».
static func cage_scene(offset: Vector3) -> PackedScene:
	var top := Node3D.new()
	var holder := Node3D.new()
	holder.position = offset
	top.add_child(holder)
	var bark := PrologueWorld.rough(Color(0.36, 0.23, 0.12), 0.5)
	var tip_glow := PrologueWorld.glow(Color(0.45, 1.0, 0.75))
	for i in 10:
		var a := TAU * i / 10.0
		var out := Vector3(sin(a), 0.0, cos(a))
		var side := Vector3(out.z, 0.0, -out.x)
		var tall := 2.1 + 0.5 * float(i % 3) / 2.0
		PrologueWorld.root(holder, [out * 1.15, out * 1.35 + Vector3(0, tall * 0.55, 0) + side * 0.3,
			out * 0.75 + Vector3(0, tall, 0), out * 0.2 + Vector3(0, tall * 0.82, 0) - side * 0.35], 0.17, bark)
		if i % 2 == 0:
			var bud := SphereMesh.new()
			bud.radius = 0.09
			bud.height = 0.18
			PrologueWorld.mesh(holder, bud, out * 1.33 + Vector3(0, tall * 0.55, 0), tip_glow)
	for node: Node in top.find_children("*", "", true, false):
		node.owner = top
	var packed := PackedScene.new()
	packed.pack(top)
	top.free()
	return packed
