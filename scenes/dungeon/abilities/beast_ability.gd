extends EnemyAbility

## ПОВАДКИ ЗВІРА (лисиці й вовки).
## У бою: стрибок-кидок здалеку з укусом на приземленні; після укусу відбігає по колу (мордою
## вперед, а не боком) і заходить знову; вовк виє, перш ніж кинутись (один на зграю).
## У спокої: пасеться, принюхується, озирається й тупцяє біля свого місця.
##
## Налаштування з опису: pounce_min, pounce_max (м), damage (частка шкоди), crouch, flight (с),
## bite_radius (м), circle_chance, circle_radius (м), circle_time ([від, до] с), howl (bool).

const POUNCE_COLOR := Color(1.0, 0.3, 0.2, 0.75)
const HOWL_TIME := 1.3
## Дограти укус, перш ніж відбігати.
const BITE_PAUSE := 0.3
const HOWL_NECK := [["Neck1", 20.0], ["Neck2", 18.0], ["Neck3", 14.0], ["Head", 24.0]]

enum State { NONE, HOWL, CROUCH, LEAP, AFTER_BITE, CIRCLE }

## [мс, місце] недавніх виттів — щоб зграя не вила хором.
static var _howls := []

var _state := State.NONE
var _time := 0.0
var _duration := 0.0
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _side := 1.0
var _flipped := false
var _howled := false
var _marker: MeshInstance3D

var _calm_left := 0.0
var _calm_goal := Vector3.INF
var _spot := Vector3.INF

func _init() -> void:
	id = "beast"
	cooldown = 4.0

func is_busy() -> bool:
	return _state != State.NONE

func try_use(distance: float) -> bool:
	if bool(config.get("howl", false)) and not _howled:
		_howled = true
		if distance > 2.5 and _may_howl():
			_start_howl()
			return true
	if distance < float(config.get("pounce_min", 2.5)) or distance > float(config.get("pounce_max", 6.0)):
		return false
	if not enemy.sees_player():
		return false
	start_cooldown()
	_start_crouch()
	return true

func tick(delta: float) -> void:
	super.tick(delta)
	if _state == State.NONE:
		return
	# Оглушили чи заморозили (не в польоті) — кидаємо все, далі веде звичайний код ворога.
	if _state != State.LEAP and enemy.is_held():
		_stop()
		return
	_time += delta * (1.0 if _state == State.LEAP else enemy.pace())
	match _state:
		State.HOWL:
			enemy.face_player(4.0)
			if _time >= _duration:
				_stop()
		State.CROUCH:
			enemy.face_point(_to)
			if _time >= _duration:
				_start_leap()
		State.LEAP:
			_fly()
		State.AFTER_BITE:
			if _time >= _duration:
				_start_circle()
		State.CIRCLE:
			_run_circle(delta)
			if _time >= _duration:
				_stop()

## Звичайний укус упав — частіше за все відбігти й зайти з іншого боку.
func on_strike() -> void:
	if _state == State.NONE and randf() < float(config.get("circle_chance", 0.6)):
		_state = State.AFTER_BITE
		_time = 0.0
		_duration = BITE_PAUSE

func on_damaged() -> void:
	if _state == State.CIRCLE and randf() < 0.35:
		_stop()

func on_death() -> void:
	_clear_marker()
	_state = State.NONE

# --- у бою ---

func _may_howl() -> bool:
	var now := Time.get_ticks_msec()
	_howls = _howls.filter(func(entry: Array) -> bool: return now - int(entry[0]) < 7000)
	for entry: Array in _howls:
		if (entry[1] as Vector3).distance_to(enemy.global_position) < 16.0:
			return false
	_howls.append([now, enemy.global_position])
	return true

func _start_howl() -> void:
	_state = State.HOWL
	_time = 0.0
	_duration = HOWL_TIME
	enemy.velocity = Vector3.ZERO
	var model := enemy.model_node()
	if model != null and make_howl(model):
		enemy.play_once(["Howl"])
		enemy.hold_animation(HOWL_TIME)

func _start_crouch() -> void:
	_state = State.CROUCH
	_time = 0.0
	_duration = float(config.get("crouch", 0.45))
	enemy.velocity = Vector3.ZERO
	_from = enemy.global_position
	var hero := player().global_position
	var way := hero - _from
	way.y = 0.0
	var length := maxf(way.length() - 0.8, 0.5)   # приземлитись перед героєм, а не на ньому
	way = way.normalized()
	length = _clear_length(way, length)
	_to = _from + way * length
	_to.y = enemy.floor_y(_to)
	enemy.face_point(_to)
	# Один кліп на весь прийом: спершу присідає, далі (з 0,45 с) летить.
	enemy.play_once(["Gallop_Jump", "Idle_2_HeadLow"])
	enemy.hold_animation(_duration)
	_marker = CombatVfx.make_telegraph(POUNCE_COLOR, float(config.get("bite_radius", 1.3)), PI, false)
	world().add_child(_marker)
	_marker.global_position = _to + Vector3(0, 0.08, 0)

func _start_leap() -> void:
	_state = State.LEAP
	_time = 0.0
	_duration = float(config.get("flight", 0.5))
	_from = enemy.global_position
	enemy.hold_animation(_duration)

func _fly() -> void:
	var t := clampf(_time / _duration, 0.0, 1.0)
	var point := _from.lerp(_to, t)
	point.y += float(config.get("height", 0.7)) * 4.0 * t * (1.0 - t)
	enemy.global_position = point
	if is_instance_valid(_marker):
		CombatVfx.set_param(_marker, &"progress", t)
	if t >= 1.0:
		_land()

func _land() -> void:
	_clear_marker()
	_state = State.NONE
	enemy.global_position = _to
	enemy.velocity = Vector3.ZERO
	enemy.rest_attack(enemy.attack_cooldown)
	enemy.play_once(["Attack"], 0.2)   # укус одразу з замахом щелеп
	enemy.hold_animation(BITE_PAUSE)
	var hero := player()
	var offset := hero.global_position - _to
	offset.y = 0.0
	if offset.length() <= float(config.get("bite_radius", 1.3)) + 0.2:
		hero.take_damage(damage())
	CombatVfx.smoke_puff(world(), _to, Color(0.72, 0.64, 0.5, 0.55), 0.8)
	on_strike()

## Куди дострибне, не пролітаючи крізь дерево чи камінь.
func _clear_length(way: Vector3, length: float) -> float:
	var space := enemy.get_world_3d().direct_space_state
	var from := _from + Vector3.UP * 0.5
	var query := PhysicsRayQueryParameters3D.create(from, from + way * (length + 0.4), enemy.collision_mask)
	query.exclude = [enemy.get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty() or (hit.normal as Vector3).y > 0.7:   # пагорб перед носом — не перешкода
		return length
	return maxf(from.distance_to(hit.position) - 0.5, 0.0)

func _start_circle() -> void:
	_state = State.CIRCLE
	_time = 0.0
	var span: Array = config.get("circle_time", [0.8, 1.5])
	_duration = randf_range(float(span[0]), float(span[1]))
	_side = 1.0 if randf() < 0.5 else -1.0
	_flipped = false

func _run_circle(delta: float) -> void:
	var out := enemy.global_position - player().global_position
	out.y = 0.0
	var distance := out.length()
	out = out / distance if distance > 0.05 else Vector3.FORWARD
	var radius := float(config.get("circle_radius", 2.8))
	var way := (Vector3.UP.cross(out) * _side + out * clampf(radius - distance, -0.6, 1.2)).normalized()
	enemy.face_direction(way, 12.0)
	var nose := enemy.model_forward()
	var speed := enemy.move_speed * 0.9 * clampf(nose.dot(way), 0.0, 1.0)   # боком не бігає
	enemy.velocity = nose * speed
	enemy.play_loop("Run")
	var before := enemy.global_position
	var pace := enemy.pace()
	enemy.velocity = nose * speed * pace + Vector3.DOWN * 3.0
	enemy.move_and_slide()
	enemy.velocity = Vector3.ZERO
	# Уперся — побіг в інший бік.
	var moved := Vector2(enemy.global_position.x - before.x, enemy.global_position.z - before.z).length()
	if not _flipped and _time > 0.25 and speed > enemy.move_speed * 0.5 and moved < speed * pace * delta * 0.4:
		_side = -_side
		_flipped = true

func _stop() -> void:
	_clear_marker()
	_state = State.NONE
	enemy.velocity = Vector3.ZERO

func _clear_marker() -> void:
	if _marker != null and is_instance_valid(_marker):
		_marker.queue_free()
	_marker = null

# --- у спокої ---

func on_calm(delta: float) -> bool:
	if _spot == Vector3.INF:
		_spot = enemy.home if enemy.home != Vector3.INF else enemy.global_position
		_calm_left = randf_range(0.0, 2.0)
	_howled = false
	_calm_left -= delta
	if _calm_goal != Vector3.INF:
		_amble(delta)
		return true
	if _calm_left > 0.0:
		return true
	var wander := float(enemy.definition.get("wander", 0.0))
	var roll := randf()
	if roll < 0.35 and wander > 0.0:
		var goal := _spot + Vector3(randf_range(-wander, wander), 0.0, randf_range(-wander, wander)) * 0.7
		goal.y = enemy.floor_y(goal)
		if _walkable(goal):
			_calm_goal = goal
			_calm_left = 8.0
	elif roll < 0.55:
		_pose("Eating", 2.5, 4.5)
	elif roll < 0.72:
		_pose("Idle_2_HeadLow", 2.0, 4.0)
	elif roll < 0.87:
		_pose("Idle_2", 2.0, 3.3)
	else:
		_pose("Idle", 1.5, 3.0)
	return true

func _pose(clip: String, from: float, to: float) -> void:
	enemy.play_loop(clip)
	_calm_left = randf_range(from, to)

func _amble(delta: float) -> void:
	var way := _calm_goal - enemy.global_position
	way.y = 0.0
	if way.length() < 0.2 or _calm_left <= 0.0:
		_calm_goal = Vector3.INF
		_pose("Idle", 0.8, 2.0)
		return
	way = way.normalized()
	enemy.face_direction(way, 5.0)
	var nose := enemy.model_forward()
	var speed := float(enemy.definition.get("gait", {}).get("walk_speed", 0.8)) * 1.2
	enemy.velocity = nose * speed
	enemy.play_loop("Walk")
	enemy.velocity = Vector3.ZERO
	var next := enemy.global_position + nose * speed * clampf(nose.dot(way), 0.0, 1.0) * delta
	next.y = enemy.floor_y(next)
	enemy.global_position = next

## Чи пройти туди по прямій: без дерев і каміння на шляху та без крутого схилу.
func _walkable(goal: Vector3) -> bool:
	if absf(goal.y - enemy.global_position.y) > 0.9:
		return false
	var space := enemy.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(enemy.global_position + Vector3.UP * 0.5,
		goal + Vector3.UP * 0.5, enemy.collision_mask)
	query.exclude = [enemy.get_rid()]
	return space.intersect_ray(query).is_empty()

# --- виття ---

## Анімації виття в наборі немає — складаємо з «Idle»: шия й голова задираються вгору.
static func make_howl(model: Node3D) -> bool:
	var players := model.find_children("*", "AnimationPlayer", true, false)
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if players.is_empty() or skeletons.is_empty():
		return false
	var animation := players[0] as AnimationPlayer
	if animation.has_animation("Howl"):
		return true
	if not animation.has_animation("Idle"):
		return false
	var skeleton := skeletons[0] as Skeleton3D
	var howl := animation.get_animation("Idle").duplicate(true) as Animation
	howl.length = HOWL_TIME
	howl.loop_mode = Animation.LOOP_NONE
	var to_model := Basis.IDENTITY
	var node: Node3D = skeleton
	while node != null and node != model:
		to_model = node.transform.basis * to_model
		node = node.get_parent() as Node3D
	var side := (to_model.inverse() * Vector3.RIGHT).normalized()   # вісь «набік» у системі скелета
	for part: Array in HOWL_NECK:
		var bone := skeleton.find_bone(String(part[0]))
		var track := _rotation_track(howl, String(part[0]))
		if bone < 0 or track < 0:
			continue
		var base: Quaternion = howl.rotation_track_interpolate(track, 0.0)
		var axis := (skeleton.get_bone_global_rest(bone).basis.orthonormalized().inverse() * side).normalized()
		var raised := base * Quaternion(axis, -deg_to_rad(float(part[1])))
		while howl.track_get_key_count(track) > 0:
			howl.track_remove_key(track, 0)
		howl.rotation_track_insert_key(track, 0.0, base)
		howl.rotation_track_insert_key(track, 0.35, raised)
		howl.rotation_track_insert_key(track, HOWL_TIME - 0.3, raised)
		howl.rotation_track_insert_key(track, HOWL_TIME, base)
	animation.get_animation_library(&"").add_animation(&"Howl", howl)
	return true

static func _rotation_track(clip: Animation, bone: String) -> int:
	for i in clip.get_track_count():
		if clip.track_get_type(i) == Animation.TYPE_ROTATION_3D and String(clip.track_get_path(i)).get_slice(":", 1) == bone:
			return i
	return -1
