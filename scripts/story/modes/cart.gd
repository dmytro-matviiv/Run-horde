extends "res://scripts/story/modes/story_mode.gd"

## ВІЗ ІЗ ГАРЯЧИМ МЕТАЛОМ: котиться, поки герой поруч; відійшов чи дорогу
## заступили — метал холоне. Перекочуватись біля воза не можна.

const SPEED := 1.6
const NEAR := 3.6
const COOL_STILL := 26.0
const COOL_MOVING := 160.0
const LEVEL := 15

var heat := 1.0
var _cart: Node3D
var _ingot: StandardMaterial3D
var _glow: OmniLight3D
var _wheels: Array[Node3D] = []
var _path := PackedVector3Array()
var _index := 1
var _length := 1.0
var _walked := 0.0
var _started := false
var _foes: Array = []
var _waves := 0
var _friend: StoryFighter
var _to := Vector2.ZERO
var _refused_in := 0.0

func start() -> void:
	var from := free_at(npc_at(&"smith") + Vector2(3.0, 2.0), 8.0, 1.0)
	_to = free_at(Vector2(84.0, 62.0), 16.0, 2.0)
	_path = WorldNav.shared().find_path(ground(from), ground(_to))
	if _path.size() < 2:
		_path = PackedVector3Array([ground(from), ground(_to)])
	_length = 0.0
	for i in range(1, _path.size()):
		_length += _flat(_path[i] - _path[i - 1])
	_length = maxf(_length, 1.0)
	_build_cart()
	_build_forge()
	_reset()
	player.dodge_refused.connect(_on_refused)

static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()

func _build_cart() -> void:
	_cart = Node3D.new()
	add_child(_cart)
	var wood := StoryDecor.textured("door", 2.0, Color(0.68, 0.5, 0.35))
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.28, 0.27, 0.3)
	iron.metallic = 0.8
	iron.roughness = 0.45
	box(Vector3(1.1, 0.18, 1.7), Vector3(0, 0.55, 0), wood, _cart)
	for side: float in [-0.54, 0.54]:
		box(Vector3(0.08, 0.34, 1.7), Vector3(side, 0.78, 0), wood, _cart)
		box(Vector3(0.08, 0.08, 0.9), Vector3(side * 0.7, 0.55, 1.25), wood, _cart)
		var wheel := Node3D.new()
		_cart.add_child(wheel)
		wheel.position = Vector3(side * 1.25, 0.42, -0.15)
		var rim := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 0.42
		disc.bottom_radius = 0.42
		disc.height = 0.12
		disc.radial_segments = 14
		rim.mesh = disc
		rim.material_override = iron
		rim.rotation.z = PI * 0.5
		wheel.add_child(rim)
		box(Vector3(0.16, 0.66, 0.1), Vector3.ZERO, wood, wheel)
		_wheels.append(wheel)
	_ingot = StandardMaterial3D.new()
	_ingot.albedo_color = Color(1.0, 0.5, 0.2)
	_ingot.emission_enabled = true
	_ingot.emission = Color(1.0, 0.42, 0.1)
	_ingot.metallic = 0.4
	for i in 3:
		box(Vector3(0.24, 0.2, 1.05), Vector3(-0.3 + i * 0.3, 0.76 + (0.14 if i == 1 else 0.0), 0.0), _ingot, _cart)
	_glow = lamp(Vector3(0, 1.3, 0), Color(1.0, 0.5, 0.18), 2.4, 5.0, _cart)

func _build_forge() -> void:
	var at := ground(free_at(_to + Vector2(1.8, -1.6), 5.0, 0.8))
	var holder := Node3D.new()
	add_child(holder)
	holder.global_position = at
	var brick := StoryDecor.textured("wall", 1.4, Color(0.55, 0.42, 0.4))
	box(Vector3(1.6, 1.3, 1.2), Vector3(0, 0.65, 0), brick, holder)
	box(Vector3(0.7, 1.6, 0.7), Vector3(0, 2.0, -0.2), brick, holder)
	var coals := StandardMaterial3D.new()
	coals.albedo_color = Color(1.0, 0.35, 0.08)
	coals.emission_enabled = true
	coals.emission = Color(1.0, 0.35, 0.08)
	coals.emission_energy_multiplier = 2.0
	box(Vector3(0.9, 0.5, 0.06), Vector3(0, 0.6, 0.6), coals, holder)
	lamp(Vector3(0, 0.9, 1.1), Color(1.0, 0.45, 0.15), 2.6, 7.0, holder)
	label("Горно", Vector3(0, 3.1, 0), holder)

func _reset() -> void:
	heat = 1.0
	_index = 1
	_walked = 0.0
	_started = false
	_waves = 0
	_cart.global_position = ground(Vector2(_path[0].x, _path[0].z))
	var first := _path[1] - _path[0]
	_cart.rotation.y = atan2(first.x, first.z)
	for foe: Variant in _foes:
		if is_instance_valid(foe):
			(foe as Node).queue_free()
	_foes.clear()
	if _friend != null and is_instance_valid(_friend):
		_friend.global_position = _cart.global_position + Vector3(1.8, 0, 0)

func _join_friend() -> void:
	if _friend != null or not bool(Story.flags().get("bandit_spared", false)):
		return
	_friend = StoryFighter.new()
	_friend.role = StoryFighter.Role.SOLDIER
	_friend.mortal = false
	_friend.max_hp = 260.0
	_friend.hp = 260.0
	_friend.damage = 24.0
	_friend.setup(StoryActor.townsman("folk_b"), 1.85)
	add_child(_friend)
	_friend.global_position = _cart.global_position + Vector3(1.8, 0, 0)
	_friend.leader = player
	_friend.post = Vector3(1.8, 0, 0.8)
	_friend.active = true
	story.bark("k_friend")

func _on_refused() -> void:
	if _refused_in <= 0.0:
		_refused_in = 2.0
		story.toast(Loc.t("Не перекочуйся біля воза — метал розхлюпається"), Color(1.0, 0.75, 0.55))

func goal(_text: String) -> Array:
	if not _started:
		return [_cart.global_position + Vector3.UP * 3.0, Loc.t("Віз чекає: берися й штовхай"), null]
	return [ground(_to) + Vector3.UP * 3.0, Loc.t("Довези метал до горна"), null]

func _process(delta: float) -> void:
	if finished or _cart == null:
		return
	_refused_in -= delta
	if _friend != null and is_instance_valid(_friend):
		_friend.global_position.y = story.streamer.height_at(_friend.global_position.x, _friend.global_position.z)
	_foes = _foes.filter(func(foe: Variant) -> bool: return is_instance_valid(foe) and (foe as Enemy3D).is_alive())
	var gap := _flat(player.global_position - _cart.global_position)
	player.dodge_locked = gap < 9.0
	if not _started:
		if gap < NEAR:
			_started = true
			story.bark("k_start")
			_join_friend()
		elif gap < 40.0:
			hud.status(Loc.t("Підійди до воза — він покотиться поруч із тобою"), Color(1.0, 0.85, 0.6))
		else:
			hud.hide_status()
		return
	var blocked := false
	for foe: Enemy3D in _foes:
		if _flat(foe.global_position - _cart.global_position) < 3.0:
			blocked = true
			break
	var moving := gap < NEAR and not blocked
	if moving:
		_roll(delta)
	heat -= delta / (COOL_MOVING if moving else COOL_STILL)
	_ingot.emission_energy_multiplier = maxf(heat, 0.0) * 2.2
	_glow.light_energy = maxf(heat, 0.0) * 2.6
	if heat <= 0.0:
		story.bark("k_cold")
		AudioManager.play(&"ui_error")
		_reset()
		return
	var progress := _walked / _length
	if progress > 0.3 * (_waves + 1) and _waves < 2:
		_waves += 1
		_ambush()
	var what := "Віз котиться" if moving else ("Дорогу заступили!" if blocked else "Віз стоїть — повернись!")
	hud.status(Loc.t("%s · жар металу %d%%") % [Loc.t(what), ceili(heat * 100.0)],
		Color(1.0, 0.82, 0.5) if heat > 0.45 else Color(1.0, 0.5, 0.35), heat)

func _roll(delta: float) -> void:
	if _index >= _path.size():
		_arrive()
		return
	var point := ground(Vector2(_path[_index].x, _path[_index].z))
	var to := point - _cart.global_position
	var far := _flat(to)
	var step := SPEED * delta
	if far <= step:
		_cart.global_position = point
		_index += 1
	else:
		var direction := Vector3(to.x, 0.0, to.z) / far
		var next := _cart.global_position + direction * step
		next.y = story.streamer.height_at(next.x, next.z)
		_cart.global_position = next
		_cart.rotation.y = lerp_angle(_cart.rotation.y, atan2(direction.x, direction.z), clampf(delta * 4.0, 0.0, 1.0))
	_walked += minf(step, far)
	for wheel: Node3D in _wheels:
		wheel.rotation.x += step / 0.42

func _ambush() -> void:
	var ahead := _path[mini(_index + 1, _path.size() - 1)] - _cart.global_position
	ahead.y = 0.0
	var forward := ahead.normalized() if ahead.length() > 0.1 else Vector3.FORWARD
	for i in 3:
		var at := _cart.global_position + forward.rotated(Vector3.UP, (i - 1) * 0.9) * 10.0
		var foe: Enemy3D = story.spawn_foe("iron_golem" if i == 1 and _waves == 2 else ("gnome" if i != 2 else "spark"), at, LEVEL)
		if foe != null:
			_foes.append(foe)
	story.bark("k_ambush")

func _arrive() -> void:
	hud.hide_status()
	var at := _cart.global_position
	Fx.wave(self, at + Vector3.UP * 0.1, 5.0, Color(1.0, 0.6, 0.2), 0.9)
	Fx.puff(self, at + Vector3.UP * 1.2, Color(1.0, 0.7, 0.3), 2.0, 1.0)
	AudioManager.play(&"anvil")
	player.dodge_locked = false
	if _friend != null and is_instance_valid(_friend):
		_friend.active = false
	story.bark("k_done")
	complete()

func died() -> void:
	_reset()

func _exit_tree() -> void:
	super()
	for foe: Variant in _foes:
		if is_instance_valid(foe):
			(foe as Node).queue_free()
	if is_instance_valid(story) and is_instance_valid(player):
		player.dodge_locked = false
		if player.dodge_refused.is_connected(_on_refused):
			player.dodge_refused.disconnect(_on_refused)
