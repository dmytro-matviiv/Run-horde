class_name ViyBoss
extends "res://scenes/dungeon/enemy_3d.gd"

## Вій у тронній залі прологу. Три прийоми (удар кулаками по колу,
## коріння під ногами, змах рукою), а з піднятою повікою — погляд, що
## проходить залою й кам'янить усіх, хто не сховався за колоною. Повіки
## тримають ланцюги Повіконош: перебий усі — очі заплющаться, і Вій
## падає на коліно. На 30% здоров'я бій уриває сцена (half_fallen).

signal half_fallen
## Здоров'я впало до двох третин — повіки піднімають повністю.
signal lids_raised
signal knelt
signal recovered
signal pillar_hit(pillar: Node3D)
signal attack_started(kind: String)

const HALF_FLOOR := 0.3
const RAISE_AT := 0.65
const VIY_SLAM_RADIUS := 7.6
const SWEEP_RADIUS := 9.0
const SWEEP_ARC := 1.15
const ROOT_RADIUS := 1.7
const ROOT_WINDUP := 1.15
const GAZE_WARN := 1.3
const GAZE_TIME := 3.6
const GAZE_HALF := 0.085
const KNEEL_TIME := 9.0
const KNEEL_DAMAGE := 1.8
const WARNING := Color(0.35, 0.95, 0.8, 0.85)
const ROOT_COLOR := Color(0.24, 0.17, 0.1)

var face_parts: ViyFace
var fighting := false
## Колони, що закривають від погляду: [{"node", "pos", "radius", "hits"}].
var pillars: Array = []
var hero: Node3D
var arena_length := 26.0

var _wait := 2.0
var _busy := 0.0
var _kind := ""
var _impact_in := -1.0
var _swing_count := 0
var _raised := false
var _fallen := false
var _kneel_left := 0.0
var _markers: Array = []
var _root_spots: Array = []
var _sweep_yaw := 0.0
var _gaze_left := 0.0
var _gaze_warn := 0.0
var _gaze_from := 0.0
var _gaze_to := 0.0
var _gaze_yaw := 0.0
var _gaze_hit := {}
var _beam: Node3D
var _beam_marker: MeshInstance3D

## Поставити на поле: модель, розмір, здоров'я, повіки.
func prepare(player: Node3D, scene: PackedScene, health: float, hit: float) -> void:
	configure({"name": "Вій", "kind": "totem", "hp": health, "damage": hit, "speed": 0.0,
		"height": 9.0, "xp": 0, "no_elite": true}, 1.0, 1.0)
	tank = true
	hero = player
	collision_layer = 4
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 1.2
	capsule.height = 6.0
	shape.shape = capsule
	shape.position = Vector3(0, 3.0, 0)
	add_child(shape)
	_player = player
	_pending_scene = scene

var _pending_scene: PackedScene

func finish_setup() -> void:
	setup(_player, _pending_scene)
	if _health_bar != null:
		_health_bar.visible = false
		_health_bar = null
	if _animation != null:
		for clip: String in ["Sleep", "KneelIdle", "Idle", "Walk"]:
			var name := _find_animation([clip])
			if name != "":
				_animation.get_animation(name).loop_mode = Animation.LOOP_LINEAR
	face_parts = ViyFace.attach(_model)

func body_radius() -> float:
	return 1.2

func clip(wanted: String, speed: float = 1.0) -> float:
	if _animation == null:
		return 0.0
	var name := _find_animation([wanted])
	if name == "":
		return 0.0
	_animation.play(name, 0.25, speed)
	return _animation.get_animation(name).length / speed

func sleep_pose() -> void:
	clip("Sleep")
	face_parts.lift = 0.0

func take_damage(amount: float, _knockback_dir: Vector3 = Vector3.ZERO, crit: bool = false, heavy: bool = false) -> void:
	if not fighting or _fallen or invulnerable:
		return
	if _kneel_left > 0.0:
		amount *= KNEEL_DAMAGE
	var floor_hp := max_hp * HALF_FLOOR
	var last := current_hp - amount <= floor_hp
	if last:
		amount = current_hp - floor_hp
	var playing := ""
	var at := 0.0
	if _animation != null and (_busy > 0.0 or _kneel_left > 0.0):
		playing = _animation.current_animation
		at = _animation.current_animation_position
	super.take_damage(maxf(amount, 0.0), Vector3.ZERO, crit, heavy)
	# Власний прийом не перебиваємо реакцією на біль.
	if playing != "" and _animation.current_animation != playing:
		_animation.play(playing)
		_animation.seek(at, true)
	if last:
		_fallen = true
		invulnerable = true
		stop_attacks()
		half_fallen.emit()
	elif not _raised and current_hp <= max_hp * RAISE_AT:
		_raised = true
		lids_raised.emit()

## Прибрати всі розпочаті прийоми (кінець фази, сцена, коліно).
func stop_attacks() -> void:
	_busy = 0.0
	_impact_in = -1.0
	_kind = ""
	_gaze_left = 0.0
	_gaze_warn = 0.0
	_clear_markers()
	_root_spots.clear()
	if _beam != null:
		_beam.visible = false

## Ланцюги перебито: повіки падають, Вій на коліні.
func kneel() -> void:
	if _fallen or _kneel_left > 0.0:
		return
	stop_attacks()
	_kneel_left = KNEEL_TIME
	clip("Kneel")
	get_tree().create_timer(1.2, false).timeout.connect(func() -> void:
		if _kneel_left > 0.0:
			clip("KneelIdle"))
	create_tween().tween_property(face_parts, "lift", 0.0, 0.5)
	AudioManager.play_at(&"stone_break", global_position, 4.0, 0.7)
	knelt.emit()

func _physics_process(delta: float) -> void:
	if _model == null:
		return
	velocity = Vector3.ZERO
	if not fighting or _fallen:
		return
	if _kneel_left > 0.0:
		_kneel_left -= delta
		if _kneel_left <= 0.0:
			clip("Rise")
			_wait = 2.5
			recovered.emit()
		return
	if hero != null and _gaze_left <= 0.0 and _gaze_warn <= 0.0 and _kind != "sweep":
		_turn_to(hero.global_position, delta * 1.4)
	if _gaze_warn > 0.0 or _gaze_left > 0.0:
		_tick_gaze(delta)
		return
	if _impact_in >= 0.0:
		_impact_in -= delta
		_update_markers()
		if _impact_in < 0.0:
			_resolve()
	if _busy > 0.0:
		_busy -= delta
		if _busy <= 0.0:
			_kind = ""
			clip("Idle")
		return
	_wait -= delta
	if _wait <= 0.0:
		_next_attack()

func _turn_to(point: Vector3, step: float) -> void:
	var to := point - global_position
	to.y = 0.0
	if to.length() < 0.1:
		return
	var yaw := clampf(atan2(to.x, to.z), -1.0, 1.0)
	_model.rotation.y = lerp_angle(_model.rotation.y, yaw, clampf(step, 0.0, 1.0))

func _next_attack() -> void:
	_swing_count += 1
	var near := hero != null and hero.global_position.distance_to(global_position) < SWEEP_RADIUS
	var kind := ""
	if _raised and _swing_count % 3 == 0 and face_parts.intact_chains() > 0:
		kind = "gaze"
	elif not near:
		kind = "roots"
	else:
		kind = ["slam", "roots", "sweep"][_swing_count % 3]
	_wait = 1.7 if _raised else 2.2
	attack_started.emit(kind)
	match kind:
		"slam":
			_begin("slam", "Slam", 1.13)
			_ring(global_position, VIY_SLAM_RADIUS, _impact_in)
			_warn_allies(global_position, VIY_SLAM_RADIUS, _impact_in)
		"sweep":
			_sweep_yaw = _model.rotation.y
			_begin("sweep", "Sweep", 0.93)
			var marker := CombatVfx.make_telegraph(WARNING, SWEEP_RADIUS, SWEEP_ARC)
			get_parent().add_child(marker)
			marker.global_position = global_position + Vector3.UP * 0.06
			marker.rotation.y = _sweep_yaw
			_markers.append({"node": marker, "total": _impact_in})
			_warn_allies(global_position, SWEEP_RADIUS, _impact_in)
		"roots":
			_begin("roots", "Cast", ROOT_WINDUP)
			_root_spots = [hero.global_position]
			for node: Node in get_tree().get_nodes_in_group(&"story_allies"):
				if _root_spots.size() < (5 if _raised else 4) and randf() < 0.7:
					_root_spots.append((node as Node3D).global_position)
			while _root_spots.size() < (5 if _raised else 4):
				_root_spots.append(hero.global_position + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4)))
			for spot: Vector3 in _root_spots:
				_ring(Vector3(spot.x, global_position.y if global_position.y < 0.2 else 0.0, spot.z), ROOT_RADIUS, ROOT_WINDUP)
				_warn_allies(spot, ROOT_RADIUS, ROOT_WINDUP)
		"gaze":
			_begin_gaze()

func _begin(kind: String, animation: String, impact: float) -> void:
	_kind = kind
	_busy = clip(animation)
	_impact_in = impact
	AudioManager.play_at(&"ab_earth" if kind != "sweep" else &"ab_whoosh", global_position, 2.0, 0.8)

func _ring(at: Vector3, radius: float, total: float) -> void:
	var marker := CombatVfx.make_telegraph(WARNING, radius)
	get_parent().add_child(marker)
	marker.global_position = Vector3(at.x, 0.07, at.z)
	_markers.append({"node": marker, "total": total})

func _update_markers() -> void:
	for entry: Dictionary in _markers:
		CombatVfx.set_param(entry.node, &"progress", 1.0 - maxf(_impact_in, 0.0) / float(entry.total))

func _clear_markers() -> void:
	for entry: Dictionary in _markers:
		(entry.node as Node).queue_free()
	_markers.clear()

func _warn_allies(center: Vector3, radius: float, delay: float) -> void:
	for node: Node in get_tree().get_nodes_in_group(&"story_allies"):
		(node as StoryFighter).warn(center, radius, delay)

## Усі, кого б'є бос: герой і союзники.
func _victims() -> Array:
	var result: Array = [hero]
	result.append_array(get_tree().get_nodes_in_group(&"story_allies"))
	return result

func _hurt(victim: Node3D, amount: float) -> void:
	victim.call("take_damage", amount)

func _resolve() -> void:
	_clear_markers()
	var rig := get_tree().get_first_node_in_group(&"camera_rig")
	match _kind:
		"slam":
			CombatVfx.ground_hit(get_parent(), global_position, VIY_SLAM_RADIUS)
			CombatVfx.shockwave(get_parent(), global_position, VIY_SLAM_RADIUS, Color(0.75, 0.7, 0.6, 0.9), 0.4)
			AudioManager.play_at(&"slam", global_position, 6.0, 0.75)
			if rig != null:
				rig.shake(0.3)
			for victim: Node3D in _victims():
				var offset := victim.global_position - global_position
				offset.y = 0.0
				if offset.length() <= VIY_SLAM_RADIUS:
					_hurt(victim, damage * 1.4)
		"sweep":
			var forward := Vector3(sin(_sweep_yaw), 0.0, cos(_sweep_yaw))
			AudioManager.play_at(&"ab_whoosh", global_position, 6.0, 0.6)
			CombatVfx.slash(get_parent(), global_position + Vector3.UP * 1.2, _sweep_yaw, SWEEP_RADIUS, 130.0,
				Color(0.7, 0.75, 0.72), 0.3)
			for victim: Node3D in _victims():
				var offset := victim.global_position - global_position
				offset.y = 0.0
				if offset.length() <= SWEEP_RADIUS and (offset.length() < 2.0 or forward.angle_to(offset.normalized()) <= SWEEP_ARC):
					_hurt(victim, damage * 1.2)
					if victim.has_method("knock_down"):
						victim.call("knock_down", offset.normalized() * 8.0, 0.5)
		"roots":
			for spot: Vector3 in _root_spots:
				_grow_roots(Vector3(spot.x, 0.0, spot.z))
				for victim: Node3D in _victims():
					var offset := victim.global_position - spot
					offset.y = 0.0
					if offset.length() <= ROOT_RADIUS:
						_hurt(victim, damage)
			AudioManager.play_at(&"stone_break", global_position, 4.0, 0.8)
			if rig != null:
				rig.shake(0.14)
			_root_spots.clear()
	_kind = ""

## Жмут коренів виривається з підлоги й ховається назад.
func _grow_roots(at: Vector3) -> void:
	var bunch := Node3D.new()
	get_parent().add_child(bunch)
	bunch.global_position = at
	var material := StandardMaterial3D.new()
	material.albedo_color = ROOT_COLOR
	material.roughness = 1.0
	for i in 7:
		var spike := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.02
		cone.bottom_radius = randf_range(0.14, 0.24)
		cone.height = randf_range(1.6, 2.6)
		cone.radial_segments = 6
		cone.rings = 1
		spike.mesh = cone
		spike.material_override = material
		var angle := TAU * i / 7.0 + randf()
		var spread := randf_range(0.15, 1.1) if i > 0 else 0.0
		spike.position = Vector3(cos(angle) * spread, cone.height * 0.45, sin(angle) * spread)
		spike.rotation = Vector3(randf_range(-0.35, 0.35), 0.0, randf_range(-0.35, 0.35))
		bunch.add_child(spike)
	bunch.position.y = -2.8
	var tween := bunch.create_tween()
	tween.tween_property(bunch, "position:y", 0.0, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.7)
	tween.tween_property(bunch, "position:y", -2.8, 0.5)
	tween.tween_callback(bunch.queue_free)
	Fx.puff(get_parent(), at + Vector3.UP * 0.2, Color(0.55, 0.45, 0.35), 1.8, 1.0)

# --- погляд ---

func _begin_gaze() -> void:
	_kind = "gaze"
	clip("Roar", 0.7)
	_gaze_hit.clear()
	_gaze_warn = GAZE_WARN
	var to := hero.global_position - global_position
	var aim := atan2(to.x, to.z)
	var side := 1.0 if randf() < 0.5 else -1.0
	_gaze_from = clampf(aim - 0.75 * side, -1.3, 1.3)
	_gaze_to = clampf(aim + 0.75 * side, -1.3, 1.3)
	_gaze_yaw = _gaze_from
	_beam_marker = CombatVfx.make_line_telegraph(WARNING, arena_length, 1.6, "flames")
	get_parent().add_child(_beam_marker)
	_place_marker()
	_markers.append({"node": _beam_marker, "total": GAZE_WARN})
	AudioManager.play_at(&"boss_roar", global_position, 3.0, 0.7)

func _place_marker() -> void:
	var direction := Vector3(sin(_gaze_yaw), 0.0, cos(_gaze_yaw))
	_beam_marker.global_position = Vector3(global_position.x, 0.09, global_position.z) + direction * arena_length * 0.5
	_beam_marker.rotation.y = _gaze_yaw

func _tick_gaze(delta: float) -> void:
	_model.rotation.y = lerp_angle(_model.rotation.y, _gaze_yaw * 0.7, clampf(delta * 3.0, 0.0, 1.0))
	if _gaze_warn > 0.0:
		_gaze_warn -= delta
		CombatVfx.set_param(_beam_marker, &"progress", 1.0 - maxf(_gaze_warn, 0.0) / GAZE_WARN)
		if _gaze_warn <= 0.0:
			_gaze_left = GAZE_TIME
			AudioManager.play_at(&"ab_dark", global_position, 6.0, 0.6)
		return
	_gaze_left -= delta
	_gaze_yaw = lerpf(_gaze_from, _gaze_to, clampf(1.0 - _gaze_left / GAZE_TIME, 0.0, 1.0))
	_place_marker()
	var direction := Vector3(sin(_gaze_yaw), 0.0, cos(_gaze_yaw))
	var length := arena_length
	var blocker: Dictionary = _first_pillar(direction, length)
	if not blocker.is_empty():
		length = float(blocker.along)
		if not _gaze_hit.has(blocker.entry.node):
			_gaze_hit[blocker.entry.node] = true
			pillar_hit.emit(blocker.entry.node)
	_show_beam(direction, length)
	for victim: Node3D in _victims():
		if _gaze_hit.has(victim):
			continue
		var offset := victim.global_position - global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance < 0.5 or distance > length:
			continue
		if direction.angle_to(offset / distance) > GAZE_HALF + 0.35 / distance:
			continue
		_gaze_hit[victim] = true
		_hurt(victim, damage * 1.6)
		if victim.has_method("stun"):
			victim.call("stun", 1.4)
		CombatVfx.flash_model(victim, Color(0.6, 0.65, 0.65), 1.2)
		AudioManager.play_at(&"ice_shatter", victim.global_position, 0.0, 0.6)
	if _gaze_left <= 0.0:
		_clear_markers()
		if _beam != null:
			_beam.visible = false
		_kind = ""
		clip("Idle")
		_wait = 2.0

## Перша колона на шляху погляду: {"entry", "along"} або порожньо.
func _first_pillar(direction: Vector3, length: float) -> Dictionary:
	var best := {}
	for entry: Dictionary in pillars:
		if int(entry.hits) <= 0:
			continue
		var offset: Vector3 = (entry.pos as Vector3) - global_position
		offset.y = 0.0
		var along := offset.dot(direction)
		if along <= 0.0 or along >= length:
			continue
		var across := (offset - direction * along).length()
		if across <= float(entry.radius) + 0.15:
			length = along
			best = {"entry": entry, "along": along}
	return best

func _show_beam(direction: Vector3, length: float) -> void:
	if _beam == null:
		_beam = Fx.make_beam(Color(0.6, 1.0, 0.85))
		get_parent().add_child(_beam)
	_beam.visible = true
	var from := face_parts.gaze_origin()
	var to := Vector3(global_position.x, 1.0, global_position.z) + direction * length
	_beam.global_position = from
	if from.distance_to(to) > 0.1:
		_beam.look_at(to, Vector3.UP, true)
	Fx.set_beam(_beam, from.distance_to(to), 1.3, 1.0)
	CombatVfx.impact(get_parent(), to, Color(0.6, 1.0, 0.85), false)
