extends "res://scripts/story/modes/story_mode.gd"

## СЕЛО, ЯКОГО НЕМАЄ НА МАПІ: руна перемикає «тоді» й «тепер». Міст через
## провалля цілий лише тоді, двері хати відчинені лише тепер, а скринька з
## пам'яттю не згоріла тільки тоді. Три перемикання — і село віддає своє.

const RING_IN := 3.9
const RING_OUT := 5.5
const WALL_AT := 4.7
const HUT := 1.7
const GAP := 0.24

var past := false
var _centre := Vector2.ZERO
var _origin := Vector3.ZERO
var _bridge_angle := 0.0
var _then: Node3D
var _now: Node3D
var _bridge_gate: CollisionShape3D
var _door_gate: CollisionShape3D
var _chest: HavenSpot
var _toggle_shown := false

func start() -> void:
	var near := npc_at(&"druid") + Vector2(14.0, 8.0)
	_centre = free_at(near, 16.0, 6.0)
	_origin = ground(_centre)
	var toward := npc_at(&"druid") - _centre
	_bridge_angle = atan2(toward.x, toward.y)
	_then = Node3D.new()
	_now = Node3D.new()
	add_child(_then)
	add_child(_now)
	_build_chasm()
	_build_hut()
	_build_village()
	_bridge_gate = wall(Vector3(2.0, 2.0, 0.6), _ring(_bridge_angle, WALL_AT) + Vector3.UP, _bridge_angle)
	_door_gate = wall(Vector3(1.3, 2.0, 0.4), _ring(_bridge_angle, HUT) + Vector3.UP, _bridge_angle)
	_chest = spot("chest", "Відкрити скриньку", _ring(_bridge_angle + PI, HUT - 0.55), 1.3)
	_apply()

## Точка на колі: кут від осі Z, як у вузлів.
func _ring(angle: float, radius: float) -> Vector3:
	return ground(_centre + Vector2(sin(angle), cos(angle)) * radius)

func _build_chasm() -> void:
	var points := PackedVector3Array()
	var indices := PackedInt32Array()
	var steps := 48
	for i in steps + 1:
		var angle := TAU * i / steps
		var turn := Vector3(sin(angle), 0.0, cos(angle))
		var inner := _ring(angle, RING_IN) - _origin
		var outer := _ring(angle, RING_OUT) - _origin
		points.append(Vector3(turn.x * RING_IN, inner.y + 0.05, turn.z * RING_IN))
		points.append(Vector3(turn.x * RING_OUT, outer.y + 0.05, turn.z * RING_OUT))
		if i < steps:
			var a := i * 2
			indices.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color(0.02, 0.015, 0.05)
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ring := MeshInstance3D.new()
	ring.mesh = mesh
	ring.material_override = dark
	add_child(ring)
	ring.global_position = _origin
	var rock := StoryDecor.textured("rock", 1.2, Color(0.5, 0.48, 0.58))
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for i in 44:
		var angle := TAU * i / 44.0 + rng.randf() * 0.08
		for radius: float in [RING_IN - 0.05, RING_OUT + 0.05]:
			if absf(angle_difference(angle, _bridge_angle)) < GAP:
				continue
			var stone := MeshInstance3D.new()
			stone.mesh = StoryDecor.rock_mesh()
			stone.material_override = rock
			stone.scale = Vector3.ONE * rng.randf_range(0.16, 0.34)
			stone.rotation = Vector3(rng.randf(), rng.randf() * TAU, rng.randf())
			add_child(stone)
			stone.global_position = _ring(angle, radius) + Vector3.UP * 0.1
	for i in 10:
		glow(_ring(TAU * i / 10.0, WALL_AT) - _origin + Vector3.UP * 0.2, Color(0.45, 0.3, 0.9, 0.5), 0.012).position += _origin
	# Стіни провалля: коло з відрізків, лишаючи прохід для мосту.
	var from := _bridge_angle + GAP
	var span := TAU - GAP * 2.0
	var count := 24
	for i in count:
		var angle := from + span * (i + 0.5) / count
		wall(Vector3(span / count * WALL_AT + 0.12, 2.0, 0.5), _ring(angle, WALL_AT) + Vector3.UP, angle)
	# Місток — лише «тоді».
	var wood := StoryDecor.textured("door", 1.6, Color(0.72, 0.55, 0.4))
	for i in 9:
		var radius := lerpf(RING_IN - 0.25, RING_OUT + 0.25, i / 8.0)
		var plank := box(Vector3(1.55, 0.09, 0.19), Vector3.ZERO, wood, _then, _bridge_angle)
		plank.global_position = _ring(_bridge_angle, radius) + Vector3.UP * 0.12
	for side: float in [-0.8, 0.8]:
		var rail := box(Vector3(0.09, 0.09, RING_OUT - RING_IN + 0.6), Vector3.ZERO, wood, _then, _bridge_angle)
		var across := Vector3(cos(_bridge_angle), 0.0, -sin(_bridge_angle)) * side
		rail.global_position = _ring(_bridge_angle, WALL_AT) + across + Vector3.UP * 0.75

func _build_hut() -> void:
	var logs := StoryDecor.textured("bark", 1.0, Color(0.95, 0.76, 0.55))
	var char_wood := StoryDecor.textured("bark", 1.0, Color(0.22, 0.2, 0.22))
	var basis := Basis(Vector3.UP, _bridge_angle)
	# [зсув у хаті, ширина] — двері з боку містка (+Z).
	var walls := [[Vector3(0, 0, -HUT), 3.4, 0.0], [Vector3(-HUT, 0, 0), 3.4, PI * 0.5], [Vector3(HUT, 0, 0), 3.4, PI * 0.5],
		[Vector3(-1.18, 0, HUT), 1.05, 0.0], [Vector3(1.18, 0, HUT), 1.05, 0.0]]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for entry: Array in walls:
		var at: Vector3 = _origin + basis * (entry[0] as Vector3)
		var width: float = entry[1]
		var turn: float = _bridge_angle + float(entry[2])
		wall(Vector3(width, 2.0, 0.3), at + Vector3.UP, turn)
		for row in 5:
			var log_piece := box(Vector3(width, 0.3, 0.26), Vector3.ZERO, logs, _then, turn)
			log_piece.global_position = at + Vector3.UP * (0.16 + row * 0.31)
		var stubs := int(width / 0.4)
		for i in stubs:
			var tall := rng.randf_range(0.2, 0.95)
			var stub := box(Vector3(0.32, tall, 0.24), Vector3.ZERO, char_wood, _now, turn)
			stub.global_position = at + Basis(Vector3.UP, turn) * Vector3((i + 0.5) * width / stubs - width * 0.5, 0, 0) \
				+ Vector3.UP * (tall * 0.5)
	var back: Vector3 = _origin + basis * Vector3(0, 0, -HUT + 0.55)
	var chest_wood := StoryDecor.textured("door", 2.2, Color(0.85, 0.6, 0.4))
	var chest := box(Vector3(0.75, 0.45, 0.45), Vector3.ZERO, chest_wood, _then, _bridge_angle)
	chest.global_position = back + Vector3.UP * 0.23
	glow(Vector3.ZERO, Color(1.0, 0.82, 0.4, 0.9), 0.006, _then).global_position = back + Vector3.UP * 0.75
	lamp(Vector3.ZERO, Color(1.0, 0.75, 0.35), 1.6, 4.5, _then).global_position = back + Vector3.UP * 1.3
	for i in 6:
		var ash := box(Vector3(0.3, 0.08, 0.14), Vector3.ZERO, char_wood, _now, rng.randf() * TAU)
		ash.global_position = back + Vector3(rng.randf_range(-0.35, 0.35), 0.06, rng.randf_range(-0.25, 0.25))

## Хати довкола й люди: живе село «тоді», згарище «тепер».
func _build_village() -> void:
	var logs := StoryDecor.textured("bark", 0.9, Color(0.9, 0.72, 0.5))
	var roof := StoryDecor.textured("door", 1.4, Color(0.55, 0.32, 0.25))
	var char_wood := StoryDecor.textured("bark", 1.0, Color(0.2, 0.19, 0.22))
	var looks := ["folk_a", "folk_c", "folk_e", "folk_b"]
	for i in 4:
		var angle := _bridge_angle + PI * 0.5 * i + PI * 0.25
		var at := _ring(angle, 9.0)
		var holder := Node3D.new()
		_then.add_child(holder)
		holder.global_position = at
		holder.rotation.y = angle
		box(Vector3(2.6, 1.6, 2.0), Vector3(0, 0.8, 0), logs, holder)
		for side: float in [-1.0, 1.0]:
			var slope := box(Vector3(2.9, 0.12, 1.4), Vector3(0, 2.05, side * 0.55), roof, holder)
			slope.rotation.x = side * 0.68
		var ruin := Node3D.new()
		_now.add_child(ruin)
		ruin.global_position = at
		ruin.rotation.y = angle
		for beam in 5:
			var tall := 0.4 + 0.28 * ((beam * 7 + i) % 4)
			box(Vector3(0.22, tall, 0.22), Vector3(-1.2 + beam * 0.6, tall * 0.5, -0.9 + (beam % 2) * 1.8), char_wood, ruin)
		box(Vector3(2.6, 0.18, 0.2), Vector3(0, 0.12, 0.2), char_wood, ruin, 0.4)
		var person := StoryActor.new()
		person.setup(StoryActor.townsman(looks[i]), 1.75)
		_then.add_child(person)
		person.global_position = _ring(angle - 0.28, 7.0)
		person.face(_origin, true)
		lamp(Vector3(0, 2.4, 1.4), Color(1.0, 0.7, 0.35), 1.3, 5.0, holder)
		lamp(Vector3(0, 1.2, 0), Color(0.45, 0.55, 0.9), 0.8, 4.0, ruin)

func _apply() -> void:
	_then.visible = past
	_now.visible = not past
	_then.process_mode = Node.PROCESS_MODE_INHERIT if past else Node.PROCESS_MODE_DISABLED
	_bridge_gate.set_deferred("disabled", past)
	_door_gate.set_deferred("disabled", not past)
	_chest.enabled = past
	story.tint(Color(1.0, 0.65, 0.25, 0.07) if past else Color(0.25, 0.35, 0.7, 0.16))

## Не можна перемикати, стоячи на мосту чи в дверях: опинишся в стіні.
func can_toggle() -> bool:
	var gap := away(_centre)
	if gap > RING_IN - 0.45 and gap < RING_OUT + 0.45:
		return false
	var door := _ring(_bridge_angle, HUT)
	return Vector2(player.global_position.x - door.x, player.global_position.z - door.z).length() > 0.95

func toggle() -> void:
	if finished:
		return
	if not can_toggle():
		AudioManager.play(&"ui_error")
		story.toast(Loc.t("Зійди з мосту чи з порога — інакше час тебе защемить"), Color(1.0, 0.75, 0.6))
		return
	past = not past
	_apply()
	AudioManager.play(&"ab_holy" if past else &"ab_dark")
	Fx.wave(self, player.global_position + Vector3.UP * 0.1, 8.0, Color(1.0, 0.75, 0.4) if past else Color(0.45, 0.55, 1.0), 0.8)
	story.bark("v_then" if past else "v_now")

func goal(_text: String) -> Array:
	return [_origin + Vector3.UP * 3.0, Loc.t("Вербичі: дістань скриньку в хаті"), null]

func interact(node: HavenSpot) -> void:
	if node.id != "mode:chest" or not past or finished:
		return
	player.play_work(node.global_position)
	Fx.puff(self, node.global_position + Vector3.UP * 0.6, Color(1.0, 0.8, 0.4), 1.8, 1.0)
	clear_spots()
	hud.hide_action()
	story.tint(Color(0, 0, 0, 0))
	_bridge_gate.set_deferred("disabled", true)
	story.bark("v_box")
	complete()

func _process(_delta: float) -> void:
	if finished:
		return
	var near := away(_centre) < 16.0
	if near != _toggle_shown:
		_toggle_shown = near
		if near:
			hud.action(Loc.t("Руна: тоді / тепер"), toggle)
			story.tint(Color(1.0, 0.65, 0.25, 0.07) if past else Color(0.25, 0.35, 0.7, 0.16))
		else:
			hud.hide_action()
			story.tint(Color(0, 0, 0, 0))
	if near:
		var hint := "Вербичі тоді: міст стоїть, двері зачинені" if past else "Вербичі тепер: двері відчинені, моста нема"
		hud.status(Loc.t(hint), Color(1.0, 0.85, 0.6) if past else Color(0.7, 0.82, 1.0))

func died() -> void:
	past = false
	_apply()

func _exit_tree() -> void:
	super()
	if is_instance_valid(story):
		story.tint(Color(0, 0, 0, 0))
		story.hud.hide_action()
