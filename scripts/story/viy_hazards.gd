class_name ViyHazards
extends RefCounted

## Касти бою з Вієм. Усі тіла — моделі з Blender (assets/models/story/fx,
## скрипт dev_scripts/story/blender_fx.py): кристали, що вибиваються з-під
## підлоги, колючі корені, брили, кліть, розтрощені плити й промінь погляду.
## Кожна небезпека — окремий вузол у групі GROUP, живе сама й сама
## прибирається; бос лише запускає їх і отримує влучання.

const GROUP := &"viy_hazards"
const DANGER := Color(0.35, 0.95, 0.8, 0.85)
const FX := "res://assets/models/story/fx/"
const MODELS: Array[String] = ["shard_a", "shard_b", "shard_c", "root_a", "root_b", "boulder_a", "boulder_b",
	"cage", "crater"]

static var _cache := {}
## Зала бою: за її стінами кристали не ростуть і промінь не йде.
static var arena_center := Vector3.ZERO
static var arena_radius := 17.5

static func clear(tree: SceneTree) -> void:
	for node: Node in tree.get_nodes_in_group(GROUP):
		node.queue_free()

static func _adopt(parent: Node3D, node: Node3D) -> void:
	node.add_to_group(GROUP)
	parent.add_child(node)

## Сітка моделі касту (разом із її матеріалом).
static func mesh(name: String) -> Mesh:
	if not _cache.has(name):
		var scene := (load(FX + name + ".glb") as PackedScene).instantiate()
		var found: Array[Node] = scene.find_children("*", "MeshInstance3D", true, false)
		_cache[name] = (found[0] as MeshInstance3D).mesh
		scene.free()
	return _cache[name]

static func _model(name: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh(name)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

## Відстань від from у бік direction до стіни зали, але не більше limit.
static func reach(from: Vector3, direction: Vector3, limit: float) -> float:
	var offset := Vector2(from.x - arena_center.x, from.z - arena_center.z)
	var aim := Vector2(direction.x, direction.z).normalized()
	var along := offset.dot(aim)
	var room := along * along - offset.length_squared() + arena_radius * arena_radius
	return clampf(-along + sqrt(maxf(room, 0.0)), 0.0, limit)

## Показати кожну модель на мить (поки екран темний), щоб телефон не
## спинявся на збиранні шейдерів посеред бою.
static func warm_up(parent: Node3D, at: Vector3) -> void:
	var holder := Node3D.new()
	_adopt(parent, holder)
	holder.global_position = at
	for name: String in MODELS:
		var node := _model(name)
		node.scale = Vector3.ONE * 0.01
		holder.add_child(node)
	var beam := GazeBeam.new()
	holder.add_child(beam)
	beam.aim(at + Vector3.UP, at + Vector3(0, 0.9, 1.0), 0.05)
	holder.get_tree().create_timer(0.5, false).timeout.connect(holder.queue_free)

# --- кристали з-під підлоги ---

## Кристали, що вистрілюють із підлоги й ховаються назад: три моделі, по
## MultiMesh на кожну. Коли всі сховались, вузол прибирається.
class Shards extends Node3D:
	const PER_KIND := 110
	var _fields: Array[MultiMeshInstance3D] = []
	## {"at", "basis", "kind", "age", "life"} — age < 0 означає затримку.
	var _alive: Array[Dictionary] = []
	## true — нових не буде, можна зникати, щойно порожньо.
	var closing := true

	func _init() -> void:
		for name: String in ["shard_a", "shard_b", "shard_c"]:
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.mesh = ViyHazards.mesh(name)
			multi.instance_count = PER_KIND
			multi.visible_instance_count = 0
			var field := MultiMeshInstance3D.new()
			field.multimesh = multi
			field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			field.custom_aabb = AABB(Vector3(-45, -4, -45), Vector3(90, 12, 90))
			field.top_level = true
			add_child(field)
			_fields.append(field)

	## Кристал у світовій точці: lean — куди нахилити, life — скільки стирчить.
	func sprout(at: Vector3, size: float, life: float, lean: Vector3 = Vector3.ZERO, delay: float = 0.0) -> void:
		var flat := Vector2(at.x - ViyHazards.arena_center.x, at.z - ViyHazards.arena_center.z)
		if flat.length() > ViyHazards.arena_radius:
			return
		var turn := Basis(Vector3.UP, randf() * TAU)
		if lean.length() > 0.01:
			var axis := Vector3.UP.cross(lean.normalized()).normalized()
			turn = Basis(axis, minf(lean.length(), 0.7)) * turn
		_alive.append({"at": at, "basis": turn.scaled_local(Vector3.ONE * size), "kind": randi() % 3,
			"age": -delay, "life": life})

	func _process(delta: float) -> void:
		var used: Array[int] = [0, 0, 0]
		var keep: Array[Dictionary] = []
		for shard: Dictionary in _alive:
			shard.age = float(shard.age) + delta
			var life: float = shard.life
			var age: float = shard.age
			if age >= life:
				continue
			keep.append(shard)
			var kind: int = shard.kind
			if age < 0.0 or used[kind] >= PER_KIND:
				continue
			_fields[kind].multimesh.set_instance_transform(used[kind], place(shard))
			used[kind] += 1
		_alive = keep
		for k in 3:
			_fields[k].multimesh.visible_instance_count = used[k]
		if closing and _alive.is_empty():
			queue_free()

	## Де кристал зараз: вистрілює з перельотом, стоїть, тоне в підлогу.
	func place(shard: Dictionary) -> Transform3D:
		var t := clampf(float(shard.age) / float(shard.life), 0.0, 1.0)
		var up := 1.0
		if t < 0.2:
			var u := t / 0.2 - 1.0
			up = 1.0 + u * u * (2.7 * u + 1.7)
		elif t > 0.6:
			up = 1.0 - (t - 0.6) / 0.4
		var basis_: Basis = shard.basis
		var at: Vector3 = shard.at
		at.y += (up - 1.0) * basis_.y.length() * 1.7
		return Transform3D(basis_, at)

static func shards(parent: Node3D) -> Shards:
	var field := Shards.new()
	_adopt(parent, field)
	return field

## Вінець кристалів довкола удару: два кола, нахилені назовні.
static func burst(parent: Node3D, center: Vector3, radius: float) -> void:
	var field := shards(parent)
	for ring in 2:
		var r := radius * (0.45 if ring == 0 else 0.85)
		var count := maxi(int(TAU * r / 1.5), 7)
		for i in count:
			var a := TAU * i / count + ring * 0.4 + randf_range(-0.12, 0.12)
			var out := Vector3(sin(a), 0.0, cos(a))
			field.sprout(center + out * (r + randf_range(-0.35, 0.35)), randf_range(0.85, 1.25) * (1.0 + ring * 0.2),
				0.75 + randf() * 0.25, out * randf_range(0.25, 0.5), ring * 0.07)

## Кристали вздовж змаху: від краю дуги до краю, один за одним.
static func arc(parent: Node3D, center: Vector3, yaw: float, half: float, radius: float) -> void:
	var field := shards(parent)
	for ring in 3:
		var r := radius * (0.42 + 0.27 * ring)
		var count := maxi(int(r * half * 2.0 / 1.35), 4)
		for i in count + 1:
			var u := float(i) / count
			var a := yaw - half + half * 2.0 * u
			var out := Vector3(sin(a), 0.0, cos(a))
			field.sprout(center + out * (r + randf_range(-0.25, 0.25)), randf_range(0.75, 1.15), 0.62,
				out * 0.35, u * 0.16)

# --- брили та розтрощена підлога ---

## Плити, що стали сторч довкола удару; згодом осідають назад.
static func crater(parent: Node3D, at: Vector3, radius: float, life: float = 2.2) -> void:
	var node := _model("crater")
	_adopt(parent, node)
	var rise := clampf(radius, 1.0, 2.6)
	node.global_position = Vector3(at.x, 0.03, at.z)
	node.rotation.y = randf() * TAU
	node.scale = Vector3(radius, 0.1, radius)
	var tween := node.create_tween()
	tween.tween_property(node, "scale", Vector3(radius, rise, radius), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(life)
	tween.tween_property(node, "position:y", -0.35 * rise, 0.7)
	tween.tween_callback(node.queue_free)

## Брила з-під склепіння: пляма-попередження, за warn секунд — удар.
static func boulder(parent: Node3D, at: Vector3, radius: float, warn: float, on_hit: Callable) -> void:
	var marker := CombatVfx.make_telegraph(DANGER, radius)
	_adopt(parent, marker)
	marker.global_position = at + Vector3.UP * 0.06
	var kind := "boulder_a" if randf() < 0.5 else "boulder_b"
	var rock := _model(kind)
	rock.scale = Vector3.ONE * radius * 0.62
	_adopt(parent, rock)
	rock.global_position = at + Vector3.UP * 18.0
	rock.rotation = Vector3(randf() * 3.0, randf() * 3.0, randf() * 3.0)
	var fill := marker.create_tween()
	fill.tween_method(func(value: float) -> void:
		CombatVfx.set_param(marker, &"progress", value), 0.0, 1.0, warn)
	var fall := rock.create_tween()
	fall.tween_interval(maxf(warn - 0.5, 0.0))
	fall.tween_property(rock, "global_position", at + Vector3.UP * radius * 0.35, minf(warn, 0.5)) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.parallel().tween_property(rock, "rotation", rock.rotation + Vector3(2.5, 1.0, 1.8), minf(warn, 0.5))
	fall.tween_callback(func() -> void:
		marker.queue_free()
		Fx.puff(parent, at + Vector3.UP * 0.3, Color(0.6, 0.55, 0.5), radius * 1.7, 1.0)
		AudioManager.play_at(&"stone_break", at, -3.0, randf_range(0.8, 1.2))
		crater(parent, at, radius * 1.15, 1.6)
		_debris(parent, at, radius, kind)
		if on_hit.is_valid():
			on_hit.call(at, radius))
	fall.tween_interval(1.8)
	fall.tween_property(rock, "global_position", at + Vector3.DOWN * radius, 0.7)
	fall.tween_callback(rock.queue_free)

## Уламки брили розлітаються дугами й тануть.
static func _debris(parent: Node3D, at: Vector3, radius: float, kind: String) -> void:
	for i in 5:
		var bit := _model(kind)
		var size := radius * randf_range(0.1, 0.2)
		bit.scale = Vector3.ONE * size
		_adopt(parent, bit)
		bit.global_position = at + Vector3.UP * 0.4
		var a := TAU * i / 5.0 + randf()
		var out := Vector3(sin(a), 0.0, cos(a)) * radius * randf_range(1.0, 1.7)
		var side := bit.create_tween().set_parallel()
		side.tween_property(bit, "position:x", at.x + out.x, 0.55)
		side.tween_property(bit, "position:z", at.z + out.z, 0.55)
		side.tween_property(bit, "rotation", Vector3(randf() * 8.0, randf() * 8.0, randf() * 8.0), 0.55)
		var hop := bit.create_tween()
		hop.tween_property(bit, "position:y", randf_range(1.2, 2.2), 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hop.tween_property(bit, "position:y", size * 0.5, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		hop.tween_interval(0.5)
		hop.tween_property(bit, "scale", Vector3.ONE * 0.01, 0.8)
		hop.tween_callback(bit.queue_free)

# --- корені ---

## Жмут колючих коренів виривається з підлоги, хитається й ховається назад.
static func roots(parent: Node3D, at: Vector3) -> void:
	var bunch := _model("root_a" if randf() < 0.5 else "root_b")
	_adopt(parent, bunch)
	bunch.global_position = Vector3(at.x, -3.4, at.z)
	bunch.rotation.y = randf() * TAU
	var size := randf_range(0.95, 1.15)
	bunch.scale = Vector3(size, size, size)
	var twist := randf_range(0.5, 0.9) * (1.0 if randf() < 0.5 else -1.0)
	var tween := bunch.create_tween()
	tween.tween_property(bunch, "position:y", 0.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(bunch, "rotation:y", bunch.rotation.y + twist, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(bunch, "scale", Vector3(size * 1.06, size * 0.94, size * 1.06), 0.18)
	tween.tween_property(bunch, "scale", Vector3(size, size, size), 0.18)
	tween.tween_interval(0.35)
	tween.tween_property(bunch, "position:y", -3.4, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(bunch.queue_free)
	crater(parent, at, 1.5, 1.0)
	Fx.puff(parent, at + Vector3.UP * 0.2, Color(0.55, 0.45, 0.35), 1.8, 1.0)

# --- кам'яна хвиля ---

## Кільце кристалів розбігається від боса. Проскочити його можна лише
## перекатом: у мить, коли кільце під ногами, герой невразливий.
class Wave extends Node3D:
	const ROW := 1.3
	var radius := 3.0
	var speed := 8.5
	var reach := 24.0
	## Хто може потрапити: () -> Array[Node3D].
	var victims: Callable
	var on_hit: Callable
	var _field: Shards
	var _done := {}
	var _next_row := 0.0
	var _rows := 0

	func _ready() -> void:
		_field = Shards.new()
		_field.closing = false
		add_child(_field)
		_next_row = radius

	func _physics_process(delta: float) -> void:
		radius += speed * delta
		while _next_row <= radius and _next_row <= reach:
			_row(_next_row)
			_next_row += ROW
		if radius > reach:
			# Останній ряд ще має сховатись.
			if radius > reach + speed * 0.5:
				queue_free()
			return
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

	func _row(at: float) -> void:
		var count := int(ceil(TAU * at / 1.45))
		_rows += 1
		for i in count:
			var a := TAU * i / count + _rows * 0.37
			var out := Vector3(sin(a), 0.0, cos(a))
			_field.sprout(global_position + out * (at + randf_range(-0.2, 0.2)), randf_range(0.7, 1.05), 0.4, out * 0.45)

static func wave(parent: Node3D, center: Vector3, start: float, victims: Callable, on_hit: Callable,
		speed: float = 8.5) -> void:
	var ring := Wave.new()
	ring.radius = start
	ring.speed = speed
	ring.victims = victims
	ring.on_hit = on_hit
	ring.add_to_group(GROUP)
	parent.add_child(ring)
	ring.global_position = Vector3(center.x, 0.0, center.z)
	AudioManager.play_at(&"slam", center, 3.0, 0.6)

# --- промінь погляду ---

## Один відрізок променя: серцевина, оболонка та три стрічки з Blender,
## по яких біжить енергія.
class Stream extends Node3D:
	const SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 color : source_color = vec4(0.6, 1.0, 0.85, 1.0);
uniform float power = 1.0;
uniform float span = 10.0;
uniform float soft = 0.0;
uniform float whiten = 0.0;
float grain(vec2 at) {
	vec2 cell = floor(at);
	vec2 part = fract(at);
	part = part * part * (3.0 - 2.0 * part);
	float a = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	float b = fract(sin(dot(cell + vec2(1.0, 0.0), vec2(12.9898, 78.233))) * 43758.5453);
	float c = fract(sin(dot(cell + vec2(0.0, 1.0), vec2(12.9898, 78.233))) * 43758.5453);
	float d = fract(sin(dot(cell + vec2(1.0, 1.0), vec2(12.9898, 78.233))) * 43758.5453);
	return mix(mix(a, b, part.x), mix(c, d, part.x), part.y);
}
void fragment() {
	float along = UV.y * span;
	float flow = grain(vec2(UV.x * 8.0, along * 1.4 - TIME * 14.0));
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float body = mix(1.0, facing * facing, soft);
	ALBEDO = mix(color.rgb, vec3(1.0), whiten) * (0.7 + 0.8 * flow);
	ALPHA = clamp(power * body * (0.45 + 0.75 * flow) * (1.0 - smoothstep(0.93, 1.0, UV.y)), 0.0, 1.0);
}
"""
	static var _shader: Shader
	var _materials: Array[ShaderMaterial] = []

	func _init(color: Color) -> void:
		if _shader == null:
			_shader = Shader.new()
			_shader.code = SHADER
		var model := (load(ViyHazards.FX + "gaze_beam.glb") as PackedScene).instantiate()
		add_child(model)
		for node: Node in model.find_children("*", "MeshInstance3D", true, false):
			var part := node as MeshInstance3D
			var material := ShaderMaterial.new()
			material.shader = _shader
			material.set_shader_parameter(&"color", color)
			var kind := String(part.name)
			material.set_shader_parameter(&"whiten", 0.8 if kind.begins_with("core") else (0.3 if kind.begins_with("ribbon") else 0.0))
			material.set_shader_parameter(&"soft", 1.0 if kind.begins_with("shell") else 0.0)
			material.set_shader_parameter(&"power", 0.55 if kind.begins_with("shell") else 0.85)
			part.material_override = material
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_materials.append(material)

	func span(from: Vector3, to: Vector3, width: float) -> void:
		var length := from.distance_to(to)
		visible = length > 0.2
		if not visible:
			return
		look_at_from_position(from, to, Vector3.UP, true)
		rotate_object_local(Vector3.BACK, fmod(Time.get_ticks_msec() * 0.004, TAU))
		scale = Vector3(width, width, length)
		for material: ShaderMaterial in _materials:
			material.set_shader_parameter(&"span", length)

## Погляд Вія: від очей до підлоги, далі — стелиться нею до стіни чи колони,
## лишаючи по собі кам'яні кристали.
class GazeBeam extends Node3D:
	const TOUCH := 4.5
	var _eyes: Stream
	var _floor: Stream
	var _flare: MeshInstance3D
	var _trail: Shards
	var _grow := 0.0
	var _spark := 0.0

	func _init(color: Color = Color(0.45, 1.0, 0.8)) -> void:
		_eyes = Stream.new(color)
		_floor = Stream.new(color)
		add_child(_eyes)
		add_child(_floor)
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * 3.2
		var glow := StoryDecor.additive("glow_spot", color).duplicate() as StandardMaterial3D
		glow.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		glow.billboard_keep_scale = true
		_flare = MeshInstance3D.new()
		_flare.mesh = quad
		_flare.material_override = glow
		_flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_flare)

	func aim(from: Vector3, touch: Vector3, width: float) -> void:
		_eyes.span(from, touch, width)
		_floor.visible = false
		_flare.global_position = touch

	## center — звідки дивиться (на підлозі), direction — куди, length — докуди.
	func sweep(eyes: Vector3, center: Vector3, direction: Vector3, length: float, delta: float) -> void:
		var near := minf(TOUCH, length)
		var touch := center + direction * near + Vector3.UP * 0.8
		var end := center + direction * length + Vector3.UP * 0.8
		_eyes.span(eyes, touch, 1.15)
		_floor.span(touch, end, 1.55)
		_flare.global_position = end
		_flare.scale = Vector3.ONE * randf_range(0.85, 1.15)
		if _trail == null:
			_trail = ViyHazards.shards(get_parent() as Node3D)
			_trail.closing = false
		_grow -= delta
		if _grow <= 0.0 and length > 2.0:
			_grow = 0.05
			var at := center + direction * randf_range(2.0, length)
			_trail.sprout(at, randf_range(0.4, 0.75), 1.1)
		_spark -= delta
		if _spark <= 0.0:
			_spark = 0.18
			CombatVfx.impact(get_parent(), end, Color(0.6, 1.0, 0.85), false)

	func _exit_tree() -> void:
		if is_instance_valid(_trail):
			_trail.closing = true

# --- клітка з коренів ---

## Клітка для Enemy3D. offset — де стоїть полонений відносно самої «цілі».
static func cage_scene(offset: Vector3) -> PackedScene:
	var top := Node3D.new()
	var holder := _model("cage")
	holder.position = offset
	top.add_child(holder)
	holder.owner = top
	var packed := PackedScene.new()
	packed.pack(top)
	top.free()
	return packed
