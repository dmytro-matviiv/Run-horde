class_name ViyBoss
extends "res://scenes/dungeon/enemy_3d.gd"

## Вій у тронній залі прологу. Три фази з порогами здоров'я, між ними —
## випробування, які треба пройти (мерці, погляд на всю залу).
##
## Фаза 1: удар кулаками, змах рукою, коріння, брили зі склепіння, клітка.
## Фаза 2 (повіки підняті): промінь погляду, кам'яні хвилі, подвійний змах,
##   коріння вздогін.
## Фаза 3 (лють): два промені назустріч, три хвилі поспіль, погляд на всю
##   залу, усе швидше.
##
## Повіки тримають ланцюги Повіконош: кожен живий ланцюг — кам'яна шкіра
## (менше шкоди). Перебий усі — Вій падає на коліно.

signal half_fallen
signal lids_raised
signal knelt
signal recovered
signal pillar_hit(pillar: Node3D)
signal attack_started(kind: String)
## Фаза скінчилась: бос невразливий, доки пролог не покличе resume().
signal phase_ended(next_phase: int)
## Погляди на всю залу між фазами відбуті.
signal trial_done

const ENEMY_SCRIPT := preload("res://scenes/dungeon/enemy_3d.gd")
const FLOORS: Array[float] = [0.72, 0.48, 0.30]
const CEILINGS: Array[float] = [1.0, 0.72, 0.48]
const ROTATION := {
	1: ["slam", "roots", "rain", "sweep", "cage", "roots", "slam", "rain"],
	2: ["gaze", "wave", "slam", "cage", "roots", "gaze", "rain", "sweep", "wave"],
	3: ["gaze2", "wave", "rain", "slam", "allgaze", "cage", "sweep", "gaze2", "roots", "wave"],
}
const PAUSE: Array[float] = [1.9, 1.4, 0.9]
const GUARD_PER_CHAIN := 0.14
const KNEEL_TIME := 9.0
const KNEEL_DAMAGE := 1.5
## За одне коліно не знести більше цієї частки здоров'я.
const KNEE_CAP := 0.085
## Кам'яна шкіра не дає знести боса за кілька секунд: повну шкоду він
## приймає не швидше, ніж BUDGET_RATE здоров'я за секунду (із запасом
## BUDGET_MAX на сплески), решту — вп'ятеро слабше.
const BUDGET_RATE := 0.0044
const BUDGET_MAX := 0.03
const OVERFLOW := 0.2
## Шкода — частками здоров'я героя, щоб броня не робила бій іграшковим.
const HIT := {"shove": 0.16, "slam": 0.27, "sweep": 0.24, "roots": 0.18, "rock": 0.18, "wave": 0.22, "gaze": 0.36, "allgaze": 0.7, "cage": 0.05}
const VIY_SLAM_RADIUS := 7.6
const SWEEP_RADIUS := 9.0
const SWEEP_ARC := 1.15
const ROOT_RADIUS := 1.7
const ROOT_WINDUP := 1.15
const ROCK_RADIUS := 1.6
const GAZE_WARN := 1.3
const GAZE_TIME := 3.4
const GAZE_HALF := 0.085
const ALLGAZE_WARN := 3.4
## Хто довго стоїть упритул (а Вій не на коліні) — того він відкидає.
const SHOVE_ZONE := 4.8
const SHOVE_AFTER := 5.0
const SHOVE_WINDUP := 0.8
const SHOVE_RADIUS := 6.0
const CAGE_HP := 420.0
const CAGE_TIME := 6.0
const WARNING := Color(0.35, 0.95, 0.8, 0.85)
const SAFE := Color(1.0, 0.82, 0.3, 0.95)

var face_parts: ViyFace
var fighting := false
var transition := false
var phase := 1
## Колони, що закривають від погляду: [{"node", "pos", "radius", "hits"}].
var pillars: Array = []
var hero: Node3D
var arena_length := 30.0
var arena_center := Vector3.ZERO

var _wait := 2.5
var _busy := 0.0
var _kind := ""
var _impact_in := -1.0
var _step := 0
var _era := 0
var _fallen := false
var _kneel_left := 0.0
var _knee_taken := 0.0
var _budget := 0.0
var _markers: Array = []
var _sweep_yaw := 0.0
var _second_swing := false
var _beams: Array = []
var _beam_warn := 0.0
var _beam_left := 0.0
var _allgaze_left := 0.0
var _trial_left := 0
var _pressure := 0.0
var _cage: Enemy3D
var _cage_left := 0.0
var _cage_bite := 0.0
var _close := 0.0
var _shove_in := -1.0
var _shove_marker: MeshInstance3D

## Поставити на поле: модель, розмір, здоров'я, повіки.
func prepare(player: Node3D, scene: PackedScene, health: float) -> void:
	configure({"name": "Вій", "kind": "totem", "hp": health, "damage": 0.0, "speed": 0.0,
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
		for clip_name: String in ["Sleep", "KneelIdle", "Idle", "Walk"]:
			var found := _find_animation([clip_name])
			if found != "":
				_animation.get_animation(found).loop_mode = Animation.LOOP_LINEAR
	face_parts = ViyFace.attach(_model)

func body_radius() -> float:
	return 1.2

func clip(wanted: String, speed: float = 1.0) -> float:
	if _animation == null:
		return 0.0
	var found := _find_animation([wanted])
	if found == "":
		return 0.0
	_animation.play(found, 0.25, speed)
	return _animation.get_animation(found).length / speed

func sleep_pose() -> void:
	clip("Sleep")
	face_parts.lift = 0.0

func take_damage(amount: float, _knockback_dir: Vector3 = Vector3.ZERO, crit: bool = false, heavy: bool = false) -> void:
	if not fighting or _fallen or transition or invulnerable:
		return
	if _kneel_left > 0.0:
		amount *= KNEEL_DAMAGE
	else:
		amount *= 1.0 - GUARD_PER_CHAIN * face_parts.intact_chains()
	var full := minf(amount, _budget)
	_budget -= full
	amount = full + (amount - full) * OVERFLOW
	var floor_hp := max_hp * FLOORS[phase - 1]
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
	if _kneel_left > 0.0:
		_knee_taken += amount
		if _knee_taken >= max_hp * KNEE_CAP:
			_kneel_left = minf(_kneel_left, 0.4)
	if not last:
		return
	var was_kneeling := _kneel_left > 0.0
	_kneel_left = 0.0
	stop_attacks()
	invulnerable = true
	if phase >= FLOORS.size():
		_fallen = true
		half_fallen.emit()
		return
	transition = true
	_pressure = 4.0
	if was_kneeling:
		clip("Rise")
		_busy = 1.5
	phase_ended.emit(phase + 1)

## Наступна фаза: бос знову вразливий.
func resume(next: int) -> void:
	phase = next
	transition = false
	invulnerable = false
	_step = 0
	_wait = 2.0
	_budget = max_hp * BUDGET_MAX * 0.5
	if phase == 3:
		face_parts.rage()
	if phase == 2:
		lids_raised.emit()

## Герой упав: фаза починається спочатку.
func checkpoint() -> void:
	if _fallen or transition:
		return
	stop_attacks()
	if _kneel_left > 0.0:
		_kneel_left = 0.0
		clip("Rise")
		recovered.emit()
	current_hp = max_hp * CEILINGS[phase - 1]
	_step = 0
	_wait = 3.5

## Випробування між фазами: times поглядів на всю залу.
func trial(times: int) -> void:
	_trial_left = times
	_begin_allgaze()

## Прибрати всі розпочаті прийоми (кінець фази, сцена, коліно).
func stop_attacks() -> void:
	_era += 1
	_busy = 0.0
	_impact_in = -1.0
	_kind = ""
	_second_swing = false
	_allgaze_left = 0.0
	_trial_left = 0
	_clear_beams()
	_clear_markers()
	_release_cage()
	_close = 0.0
	_cancel_shove()
	if is_inside_tree():
		ViyHazards.clear(get_tree())

## Ланцюги перебито: повіки падають, Вій на коліні.
func kneel() -> void:
	if _fallen or transition or _kneel_left > 0.0:
		return
	stop_attacks()
	_kneel_left = KNEEL_TIME
	_knee_taken = 0.0
	clip("Kneel")
	get_tree().create_timer(1.2, false).timeout.connect(func() -> void:
		if _kneel_left > 0.0:
			clip("KneelIdle"))
	create_tween().tween_property(face_parts, "lift", 0.0, 0.5)
	AudioManager.play_at(&"story_crack", global_position, 4.0, 0.7)
	knelt.emit()

func _physics_process(delta: float) -> void:
	if _model == null:
		return
	velocity = Vector3.ZERO
	if not fighting or _fallen:
		return
	var rate := BUDGET_RATE * (2.2 if _kneel_left > 0.0 else 1.0)
	_budget = minf(_budget + max_hp * rate * delta, max_hp * BUDGET_MAX)
	_tick_cage(delta)
	if _kneel_left > 0.0:
		_kneel_left -= delta
		if _kneel_left <= 0.0:
			clip("Rise")
			_wait = 2.5
			recovered.emit()
		return
	_tick_shove(delta)
	if not _beams.is_empty():
		_tick_beams(delta)
		return
	if _allgaze_left > 0.0:
		_tick_allgaze(delta)
		return
	if hero != null and _kind != "sweep":
		_turn_to(hero.global_position, delta * 1.4)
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
	if transition:
		# Поки герой б'ється з мерцями, склепіння потроху сиплеться.
		_pressure -= delta
		if _pressure <= 0.0:
			_pressure = 6.0
			_rain(3)
		return
	_wait -= delta
	if _wait <= 0.0:
		_next_attack()

## Чи зараз дивиться (тоді колони треба добре бачити).
func is_gazing() -> bool:
	return not _beams.is_empty() or _allgaze_left > 0.0

# --- відкидання ---

func _tick_shove(delta: float) -> void:
	if transition or hero == null:
		_close = 0.0
		return
	if _shove_in >= 0.0:
		_shove_in -= delta
		CombatVfx.set_param(_shove_marker, &"progress", 1.0 - maxf(_shove_in, 0.0) / SHOVE_WINDUP)
		if _shove_in < 0.0:
			_shove()
		return
	var gap := Vector2(hero.global_position.x - global_position.x, hero.global_position.z - global_position.z).length()
	_close = _close + delta if gap <= SHOVE_ZONE else maxf(_close - delta * 2.0, 0.0)
	if _close < SHOVE_AFTER:
		return
	_close = 0.0
	_shove_in = SHOVE_WINDUP
	_shove_marker = CombatVfx.make_telegraph(WARNING, SHOVE_RADIUS)
	get_parent().add_child(_shove_marker)
	_shove_marker.global_position = Vector3(global_position.x, 0.08, global_position.z)
	_warn_allies(global_position, SHOVE_RADIUS, SHOVE_WINDUP)
	AudioManager.play_at(&"boss_roar", global_position, 4.0, 1.1)
	# Розпочатий прийом не перебиває: тупає, лише коли вільний.
	if _busy <= 0.0 and _beams.is_empty() and _allgaze_left <= 0.0 and _impact_in < 0.0:
		_busy = clip("Stomp", 1.4)
		_kind = "shove"
	attack_started.emit("shove")

func _cancel_shove() -> void:
	_shove_in = -1.0
	if is_instance_valid(_shove_marker):
		_shove_marker.queue_free()
	_shove_marker = null

func _shove() -> void:
	_cancel_shove()
	ViyHazards.crater(get_parent(), global_position, 4.6, 1.4)
	ViyHazards.burst(get_parent(), global_position, SHOVE_RADIUS)
	AudioManager.play_at(&"slam", global_position, 6.0, 0.9)
	_shake_camera(0.35)
	for victim: Node3D in _victims():
		var away := victim.global_position - global_position
		away.y = 0.0
		if away.length() > SHOVE_RADIUS:
			continue
		var out := away.normalized() if away.length() > 0.3 else Vector3.BACK
		if _hit(victim, HIT.shove) and victim.has_method("knock_down"):
			victim.call("knock_down", out * 17.0, 0.9)

func _turn_to(point: Vector3, step: float) -> void:
	var to := point - global_position
	to.y = 0.0
	if to.length() < 0.1:
		return
	var yaw := clampf(atan2(to.x, to.z), -1.0, 1.0)
	_model.rotation.y = lerp_angle(_model.rotation.y, yaw, clampf(step, 0.0, 1.0))

func _next_attack() -> void:
	var cycle: Array = ROTATION[phase]
	var kind: String = cycle[_step % cycle.size()]
	_step += 1
	var far := hero.global_position.distance_to(global_position) > SWEEP_RADIUS + 2.0
	if far and (kind == "slam" or kind == "sweep"):
		kind = "rain" if _step % 2 == 0 else "roots"
	if kind == "cage" and (is_instance_valid(_cage) or hero.call("is_rooted")):
		kind = "roots"
	_wait = PAUSE[phase - 1]
	attack_started.emit(kind)
	match kind:
		"slam":
			_begin("slam", "Slam", 1.13)
			_ring(global_position, VIY_SLAM_RADIUS, _impact_in)
			_warn_allies(global_position, VIY_SLAM_RADIUS, _impact_in)
		"sweep":
			_second_swing = false
			_swing(0.93, 1.0)
		"roots":
			_kind = "roots"
			_busy = clip("Cast")
			AudioManager.play_at(&"ab_earth", global_position, 2.0, 0.8)
			_roots()
		"rain":
			_busy = clip("Roar", 1.3) * 0.55
			AudioManager.play_at(&"boss_roar", global_position, 1.0, 0.85)
			_rain([8, 12, 16][phase - 1])
		"wave":
			_busy = clip("Stomp", 1.25)
			_waves(1 if phase < 3 else 3, _busy * 0.6)
		"cage":
			_busy = clip("Cast", 1.1)
			_snare()
		"gaze":
			_begin_beams(1)
		"gaze2":
			_begin_beams(2)
		"allgaze":
			_begin_allgaze()

func _begin(kind: String, animation: String, impact: float) -> void:
	_kind = kind
	_busy = clip(animation)
	_impact_in = impact
	AudioManager.play_at(&"ab_earth", global_position, 2.0, 0.8)

func _later(seconds: float, action: Callable) -> void:
	var era := _era
	get_tree().create_timer(seconds, false).timeout.connect(func() -> void:
		if is_instance_valid(self) and era == _era and fighting:
			action.call())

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

## Удар на частку здоров'я. false — ухилився.
func _hit(victim: Node3D, part: float) -> bool:
	if victim == hero:
		var armor: float = hero.get("_armor")
		var health: float = hero.get("max_hp")
		return hero.call("take_damage", health * part * (100.0 + maxf(armor, 0.0)) / 100.0)
	var ally := victim as StoryFighter
	return ally != null and ally.take_damage(ally.max_hp * part * 0.6)

func _hit_area(center: Vector3, radius: float, part: float) -> void:
	for victim: Node3D in _victims():
		var offset := victim.global_position - center
		offset.y = 0.0
		if offset.length() <= radius:
			_hit(victim, part)

func _shake_camera(strength: float) -> void:
	var rig := get_tree().get_first_node_in_group(&"camera_rig")
	if rig != null:
		rig.shake(strength)

# --- удар і змах ---

func _swing(windup: float, speed: float) -> void:
	_kind = "sweep"
	_busy = clip("Sweep", speed)
	_impact_in = windup
	_sweep_yaw = _model.rotation.y
	var marker := CombatVfx.make_telegraph(WARNING, SWEEP_RADIUS, SWEEP_ARC)
	get_parent().add_child(marker)
	marker.global_position = global_position + Vector3.UP * 0.06
	marker.rotation.y = _sweep_yaw
	_markers.append({"node": marker, "total": windup})
	_warn_allies(global_position, SWEEP_RADIUS, windup)
	AudioManager.play_at(&"ab_whoosh", global_position, 2.0, 0.8)

func _resolve() -> void:
	_clear_markers()
	match _kind:
		"slam":
			ViyHazards.crater(get_parent(), global_position, 5.4)
			ViyHazards.burst(get_parent(), global_position, VIY_SLAM_RADIUS)
			Fx.puff(get_parent(), global_position + Vector3.UP * 0.4, Color(0.6, 0.55, 0.5), 6.0, 1.0)
			AudioManager.play_at(&"slam", global_position, 6.0, 0.75)
			_shake_camera(0.3)
			_hit_area(global_position, VIY_SLAM_RADIUS, HIT.slam)
			# З другої фази від удару ще й біжить кам'яна хвиля.
			if phase >= 2:
				ViyHazards.wave(get_parent(), global_position, VIY_SLAM_RADIUS, _victims, _on_wave)
		"sweep":
			var forward := Vector3(sin(_sweep_yaw), 0.0, cos(_sweep_yaw))
			AudioManager.play_at(&"ab_whoosh", global_position, 6.0, 0.6)
			ViyHazards.arc(get_parent(), global_position, _sweep_yaw, SWEEP_ARC, SWEEP_RADIUS)
			for victim: Node3D in _victims():
				var offset := victim.global_position - global_position
				offset.y = 0.0
				if offset.length() <= SWEEP_RADIUS and (offset.length() < 2.0 or forward.angle_to(offset.normalized()) <= SWEEP_ARC):
					if _hit(victim, HIT.sweep) and victim.has_method("knock_down"):
						victim.call("knock_down", offset.normalized() * 9.0, 0.6)
			# Зворотний змах туди, куди герой утік.
			if phase >= 2 and not _second_swing:
				_second_swing = true
				_turn_to(hero.global_position, 1.0)
				_swing(0.8, 1.2)
				return
	_kind = ""

func _on_wave(victim: Node3D) -> void:
	if _hit(victim, HIT.wave) and victim.has_method("knock_down"):
		var away := victim.global_position - global_position
		away.y = 0.0
		victim.call("knock_down", away.normalized() * 7.0, 0.5)

func _waves(count: int, delay: float) -> void:
	for i in count:
		_later(delay + i * 0.95, func() -> void:
			_shake_camera(0.22)
			ViyHazards.wave(get_parent(), global_position, 2.5, _victims, _on_wave))

# --- коріння та брили ---

func _roots() -> void:
	var spots: Array = [hero.global_position]
	for node: Node in get_tree().get_nodes_in_group(&"story_allies"):
		if spots.size() < 3 + phase and randf() < 0.6:
			spots.append((node as Node3D).global_position)
	while spots.size() < 3 + phase:
		spots.append(hero.global_position + Vector3(randf_range(-4.5, 4.5), 0, randf_range(-4.5, 4.5)))
	for spot: Vector3 in spots:
		_eruption(spot, ROOT_WINDUP)
	# Коріння вздогін: ще двічі під ногами героя.
	if phase >= 2:
		for i in 2:
			_later(0.7 * (i + 1), func() -> void: _eruption(hero.global_position, 0.95))

func _eruption(spot: Vector3, warn: float) -> void:
	var at := Vector3(spot.x, 0.0, spot.z)
	var marker := CombatVfx.make_telegraph(WARNING, ROOT_RADIUS)
	marker.add_to_group(ViyHazards.GROUP)
	get_parent().add_child(marker)
	marker.global_position = at + Vector3.UP * 0.07
	var fill := marker.create_tween()
	fill.tween_method(func(value: float) -> void:
		CombatVfx.set_param(marker, &"progress", value), 0.0, 1.0, warn)
	fill.tween_callback(marker.queue_free)
	_warn_allies(at, ROOT_RADIUS, warn)
	_later(warn, func() -> void:
		ViyHazards.roots(get_parent(), at)
		AudioManager.play_at(&"story_crack", at, -2.0, 0.8)
		_hit_area(at, ROOT_RADIUS, HIT.roots))

## Брили зі склепіння: третина — прямо на героя, решта — довкола.
func _rain(count: int) -> void:
	for i in count:
		_later(i * 2.8 / count, func() -> void: _drop_rock(i % 3 == 0))

func _drop_rock(on_hero: bool) -> void:
	var at := hero.global_position
	if not on_hero:
		var a := randf() * TAU
		at += Vector3(sin(a), 0, cos(a)) * randf_range(2.0, 8.0)
	var offset := at - arena_center
	offset.y = 0.0
	if offset.length() > 16.0:
		at = arena_center + offset.normalized() * 16.0
	at.y = 0.0
	_warn_allies(at, ROCK_RADIUS, 1.35)
	ViyHazards.boulder(get_parent(), at, ROCK_RADIUS, 1.35, _on_rock)

func _on_rock(at: Vector3, radius: float) -> void:
	_shake_camera(0.07)
	_hit_area(at, radius, HIT.rock)

# --- клітка з коренів ---

func _snare() -> void:
	var at := Vector3(hero.global_position.x, 0.0, hero.global_position.z)
	var marker := CombatVfx.make_telegraph(Color(0.55, 1.0, 0.35, 0.95), 1.35)
	marker.add_to_group(ViyHazards.GROUP)
	get_parent().add_child(marker)
	marker.global_position = at + Vector3.UP * 0.08
	var fill := marker.create_tween()
	fill.tween_method(func(value: float) -> void:
		CombatVfx.set_param(marker, &"progress", value), 0.0, 1.0, 1.0)
	fill.tween_callback(marker.queue_free)
	_later(1.0, func() -> void:
		var gap := Vector2(hero.global_position.x - at.x, hero.global_position.z - at.z).length()
		if gap <= 1.35 and hero.call("root", CAGE_TIME):
			_spawn_cage())

func _spawn_cage() -> void:
	var toward := global_position - hero.global_position
	toward.y = 0.0
	toward = toward.normalized() * 0.9
	var cage: Enemy3D = ENEMY_SCRIPT.new()
	cage.collision_layer = 4
	cage.collision_mask = 0
	cage.configure({"name": "Клітка з коренів", "kind": "totem", "hp": CAGE_HP, "damage": 0.0, "speed": 0.0,
		"height": 2.6, "xp": 0, "no_elite": true}, 1.0, 1.0)
	get_parent().add_child(cage)
	cage.global_position = Vector3(hero.global_position.x, 0.0, hero.global_position.z) + toward
	cage.setup(hero, ViyHazards.cage_scene(-toward))
	_cage = cage
	_cage_left = CAGE_TIME
	_cage_bite = 1.0
	cage.died.connect(func(_at: Vector3, _xp: int) -> void:
		if _cage == cage:
			_cage = null
			hero.call("unroot"))
	AudioManager.play_at(&"story_crack", hero.global_position, 0.0, 1.3)
	attack_started.emit("caged")

func _tick_cage(delta: float) -> void:
	if not is_instance_valid(_cage):
		return
	_cage_left -= delta
	_cage_bite -= delta
	if _cage_bite <= 0.0:
		_cage_bite = 1.0
		_hit(hero, HIT.cage)
	if _cage_left <= 0.0:
		_release_cage()

func _release_cage() -> void:
	if is_instance_valid(_cage):
		_cage.queue_free()
		hero.call("unroot")
	_cage = null

# --- погляд ---

func _begin_beams(count: int) -> void:
	_kind = "gaze"
	clip("Roar", 0.7)
	_beam_warn = GAZE_WARN
	_beam_left = GAZE_TIME
	var to := hero.global_position - global_position
	var aim := atan2(to.x, to.z)
	var side := 1.0 if randf() < 0.5 else -1.0
	for i in count:
		var turn := side if i == 0 else -side
		var from := clampf(aim - (0.75 if count == 1 else 1.1) * turn, -1.4, 1.4)
		var until := clampf(aim + (0.75 if count == 1 else 0.45) * turn, -1.4, 1.4)
		var marker := CombatVfx.make_line_telegraph(WARNING, arena_length, 1.6, "flames")
		get_parent().add_child(marker)
		var entry := {"from": from, "to": until, "yaw": from, "marker": marker, "beam": null, "hit": {}}
		_beams.append(entry)
		_place_marker(entry)

	AudioManager.play_at(&"boss_roar", global_position, 3.0, 0.7)

## Лінія на підлозі — рівно там, де пройде погляд: до стіни зали.
func _place_marker(entry: Dictionary) -> void:
	var direction := Vector3(sin(entry.yaw), 0.0, cos(entry.yaw))
	var length := maxf(ViyHazards.reach(global_position, direction, arena_length), 0.5)
	var marker := entry.marker as Node3D
	marker.global_position = Vector3(global_position.x, 0.09, global_position.z) + direction * length * 0.5
	marker.rotation.y = entry.yaw
	marker.scale.z = length

func _clear_beams() -> void:
	for entry: Dictionary in _beams:
		(entry.marker as Node).queue_free()
		if entry.beam != null:
			(entry.beam as Node).queue_free()
	_beams.clear()

func _tick_beams(delta: float) -> void:
	_model.rotation.y = lerp_angle(_model.rotation.y, float(_beams[0].yaw) * 0.85, clampf(delta * 4.0, 0.0, 1.0))
	if _beam_warn > 0.0:
		_beam_warn -= delta
		for entry: Dictionary in _beams:
			CombatVfx.set_param(entry.marker, &"progress", 1.0 - maxf(_beam_warn, 0.0) / GAZE_WARN)
		if _beam_warn <= 0.0:
			AudioManager.play_at(&"ab_dark", global_position, 6.0, 0.6)
		return
	_beam_left -= delta
	for entry: Dictionary in _beams:
		entry.yaw = lerpf(entry.from, entry.to, clampf(1.0 - _beam_left / GAZE_TIME, 0.0, 1.0))
		_place_marker(entry)
		var direction := Vector3(sin(entry.yaw), 0.0, cos(entry.yaw))
		var length := ViyHazards.reach(global_position, direction, arena_length)
		var blocker: Dictionary = _first_pillar(direction, length)
		var seen: Dictionary = entry.hit
		if not blocker.is_empty():
			length = float(blocker.along)
			if not seen.has(blocker.entry.node):
				seen[blocker.entry.node] = true
				pillar_hit.emit(blocker.entry.node)
		_show_beam(entry, direction, length, delta)
		for victim: Node3D in _victims():
			if seen.has(victim):
				continue
			var offset := victim.global_position - global_position
			offset.y = 0.0
			var distance := offset.length()
			if distance < 0.5 or distance > length:
				continue
			if direction.angle_to(offset / distance) > GAZE_HALF + 0.35 / distance:
				continue
			seen[victim] = true
			_petrify(victim, HIT.gaze, 1.3)
	if _beam_left <= 0.0:
		_clear_beams()
		_kind = ""
		clip("Idle")
		_wait = PAUSE[phase - 1]

func _petrify(victim: Node3D, part: float, seconds: float) -> void:
	if not _hit(victim, part):
		return
	if victim.has_method("stun"):
		victim.call("stun", seconds)
	CombatVfx.flash_model(victim, Color(0.6, 0.65, 0.65), 1.2)
	AudioManager.play_at(&"story_crack", victim.global_position, 0.0, 0.6)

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

func _show_beam(entry: Dictionary, direction: Vector3, length: float, delta: float) -> void:
	if entry.beam == null:
		var made := ViyHazards.GazeBeam.new(Color(1.0, 0.45, 0.25) if phase == 3 else Color(0.45, 1.0, 0.8))
		get_parent().add_child(made)
		entry.beam = made
	(entry.beam as ViyHazards.GazeBeam).sweep(face_parts.gaze_origin(),
		Vector3(global_position.x, 0.0, global_position.z), direction, length, delta)

# --- погляд на всю залу ---

## Колона, за якою стоїть point (якщо дивитись від Вія), або порожньо.
func _cover(point: Vector3) -> Dictionary:
	var to := point - global_position
	to.y = 0.0
	var distance := to.length()
	if distance < 0.5:
		return {}
	var blocker := _first_pillar(to / distance, distance)
	return blocker.entry if not blocker.is_empty() else {}

func _begin_allgaze() -> void:
	_kind = "allgaze"
	clip("Roar", 0.55)
	_allgaze_left = ALLGAZE_WARN
	var marker := CombatVfx.make_telegraph(WARNING, arena_length)
	get_parent().add_child(marker)
	marker.global_position = Vector3(global_position.x, 0.05, global_position.z)
	_markers.append({"node": marker, "total": ALLGAZE_WARN})
	# Де сховатись: золоті кола за кожною цілою колоною.
	var friends := get_tree().get_nodes_in_group(&"story_allies")
	var sent := 0
	for entry: Dictionary in pillars:
		if int(entry.hits) <= 0:
			continue
		var out: Vector3 = (entry.pos as Vector3) - global_position
		out.y = 0.0
		var spot: Vector3 = (entry.pos as Vector3) + out.normalized() * 1.75
		var safe := CombatVfx.make_telegraph(SAFE, 0.95)
		safe.add_to_group(ViyHazards.GROUP)
		get_parent().add_child(safe)
		safe.global_position = Vector3(spot.x, 0.11, spot.z)
		CombatVfx.set_param(safe, &"progress", 1.0)
		var away := safe.create_tween()
		away.tween_interval(ALLGAZE_WARN + 0.3)
		away.tween_callback(safe.queue_free)
		# Союзники теж біжать ховатись.
		if sent < friends.size():
			(friends[sent] as StoryFighter).hold_at(spot, ALLGAZE_WARN + 0.5)
			sent += 1
	AudioManager.play_at(&"boss_roar", global_position, 8.0, 0.55)
	attack_started.emit("allgaze_warn")

func _tick_allgaze(delta: float) -> void:
	_allgaze_left -= delta
	_model.rotation.y = lerp_angle(_model.rotation.y, 0.0, clampf(delta * 3.0, 0.0, 1.0))
	for entry: Dictionary in _markers:
		CombatVfx.set_param(entry.node, &"progress", 1.0 - maxf(_allgaze_left, 0.0) / ALLGAZE_WARN)
	if _allgaze_left > 0.0:
		return
	_clear_markers()
	_shake_camera(0.45)
	AudioManager.play_at(&"ab_dark", global_position, 10.0, 0.5)
	# Залою прокочується стіна кристалів — сама вона не б'є, б'є погляд.
	ViyHazards.wave(get_parent(), global_position, 2.0, Callable(), Callable(), 38.0)
	var flash := OmniLight3D.new()
	flash.light_color = Color(0.7, 1.0, 0.85)
	flash.omni_range = 45.0
	flash.light_energy = 6.0
	get_parent().add_child(flash)
	flash.global_position = face_parts.gaze_origin()
	var fade := flash.create_tween()
	fade.tween_property(flash, "light_energy", 0.0, 0.7)
	fade.tween_callback(flash.queue_free)
	var used := {}
	for victim: Node3D in _victims():
		var cover := _cover(victim.global_position)
		if cover.is_empty():
			_petrify(victim, HIT.allgaze, 1.6)
		else:
			used[cover.node] = true
	for node: Node3D in used:
		pillar_hit.emit(node)
	_kind = ""
	clip("Idle")
	_wait = PAUSE[phase - 1] + 0.8
	if _trial_left > 0:
		_trial_left -= 1
		if _trial_left > 0:
			_later(1.6, _begin_allgaze)
		else:
			trial_done.emit()
