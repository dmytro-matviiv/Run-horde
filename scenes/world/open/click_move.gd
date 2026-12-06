class_name ClickMove
extends Node

## РУХ ПО КЛІКУ (як в Albion): торкнись землі — герой піде туди обхідним шляхом; торкнись ворога —
## підійде й битиме; торкнись жителя, місця чи порталу — підійде й заговорить / скористається.
## Утримуєш палець чи ліву кнопку миші — герой іде за курсором. Джойстик у куті й клавіші ПК
## перебивають рух по кліку. Шлях шукає WorldNav (сітка прохідності світу).

signal arrived
signal chase_ended

const NONE_INDEX := -2
const MOUSE_INDEX := -1
## Скільки метрів до проміжної точки шляху вважаємо «дійшов»; до кінцевої — менше.
const REACH_MID := 0.55
const REACH_END := 0.22
## Застряг: майже не рухається цю кількість секунд, хоча йде.
const STUCK_SPEED := 0.45
const STUCK_TIME := 0.9
const MAX_REPLANS := 2
## Не наближається до точки (кружляє, упирається в щось невидиме): стільки секунд і не ближче ніж на стільки метрів.
const PROGRESS_TIME := 1.6
const PROGRESS_MIN := 0.15
## Утримання: як часто й на скільки метрів зсуву перераховувати ціль.
const STEER_INTERVAL := 0.1
const STEER_SHIFT := 1.0
const CHASE_REPLAN := 0.35
const CHASE_GIVE_UP := 32.0
const INTERACT_GIVE_UP := 3.4
## Розмір «пальця» над ворогом чи жителем, метрів і найменше пікселів.
const ENEMY_PICK_METERS := 1.0
const PICK_MIN_PX := 44.0
const MARKER_COLOR := Color(1.0, 0.86, 0.35, 0.95)

var enabled := true
## Друкувати, на чому застряг герой (для проб).
var debug := false
var player: CharacterBody3D
var camera: Camera3D
var joystick: Control
## Колбеки світу: безпечна зона, вікна поверх світу, чи «поруч» житель, що робити з ним, кого обходити.
var is_safe := Callable()
var is_blocked := Callable()
var near_check := Callable()
var interact := Callable()
var blockers := Callable()

var _nav: WorldNav
var _path := PackedVector3Array()
var _index := 0
var _goal := Vector3.INF
var _chase: Enemy3D
var _thing: Node3D
var _attacking := false
var _press_index := NONE_INDEX
var _press_time := 0
var _press_from_ground := false
var _steer_pos := Vector2.ZERO
var _steer_dirty := false
var _steer_wait := 0.0
var _steer_goal := Vector3.INF
var _chase_wait := 0.0
var _chase_goal := Vector3.INF
var _stuck := 0.0
var _best_gap := INF
var _gap_index := -1
var _no_progress := 0.0
var _replans := 0
var _marker: MeshInstance3D
var _marker_time := 0.0

func setup(p_player: CharacterBody3D, p_camera: Camera3D, p_joystick: Control, callbacks: Dictionary) -> void:
	player = p_player
	camera = p_camera
	joystick = p_joystick
	is_safe = callbacks.get("is_safe", Callable())
	is_blocked = callbacks.get("is_blocked", Callable())
	near_check = callbacks.get("near_check", Callable())
	interact = callbacks.get("interact", Callable())
	blockers = callbacks.get("blockers", Callable())
	_nav = WorldNav.shared()
	if player.has_signal(&"died"):
		player.connect(&"died", func() -> void: cancel())

# ------------------------------------------------------------------ дотики

func _unhandled_input(event: InputEvent) -> void:
	if not enabled or player == null or camera == null:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_on_press(touch.index, touch.position)
		else:
			_on_release(touch.index)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _press_index:
			_on_drag(drag.position)
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT and button.device != InputEvent.DEVICE_ID_EMULATION:
			if button.pressed:
				_on_press(MOUSE_INDEX, button.position)
			else:
				_on_release(MOUSE_INDEX)
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if _press_index == MOUSE_INDEX and motion.device != InputEvent.DEVICE_ID_EMULATION:
			_on_drag(motion.position)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_press_index = NONE_INDEX

func _on_press(index: int, pos: Vector2) -> void:
	# Палець, чий відрив ми не почули (його забрав інтерфейс), не має назавжди глушити нові дотики.
	if _press_index != NONE_INDEX and Time.get_ticks_msec() - _press_time < 1500:
		return
	if is_blocked.is_valid() and bool(is_blocked.call()):
		return
	if joystick != null and bool(joystick.call("claims", pos)):
		return
	_press_index = index
	_press_time = Time.get_ticks_msec()
	_press_from_ground = false
	_steer_dirty = false
	_steer_wait = STEER_INTERVAL
	_steer_goal = Vector3.INF
	if not _safe():
		var enemy := pick_enemy(pos)
		if enemy != null:
			start_chase(enemy)
			return
	var thing := pick_thing(pos)
	if thing != null:
		start_interact(thing)
		return
	var point := ground_point(pos)
	if point.is_finite():
		_press_from_ground = true
		_steer_goal = point
		go_to(point)

func _on_release(index: int) -> void:
	if index == _press_index:
		_press_index = NONE_INDEX
		_steer_dirty = false

func _on_drag(pos: Vector2) -> void:
	_press_time = Time.get_ticks_msec()
	if _press_from_ground:
		_steer_pos = pos
		_steer_dirty = true

# ------------------------------------------------------------------ що під пальцем

## Точка на землі (чи на даху, стіні) під екранною точкою; Vector3.INF — нічого.
func ground_point(pos: Vector2) -> Vector3:
	var origin := camera.project_ray_origin(pos)
	var direction := camera.project_ray_normal(pos)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * 170.0)
	query.collision_mask = 1
	query.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		return hit.position as Vector3
	# Шматок під пальцем ще не завантажено — шукаємо перетин променя з картою висот.
	var data := WorldData.shared()
	var distance := 2.0
	while distance < 150.0:
		var p := origin + direction * distance
		if p.y <= data.height_at(p.x, p.z):
			return Vector3(p.x, data.height_at(p.x, p.z), p.z)
		distance += 1.0
	return Vector3.INF

func _screen_radius(at: Vector3, meters: float) -> float:
	var right := camera.global_transform.basis.x
	var a := camera.unproject_position(at)
	var b := camera.unproject_position(at + right * meters)
	return maxf(a.distance_to(b), PICK_MIN_PX)

func pick_enemy(pos: Vector2) -> Enemy3D:
	var best: Enemy3D = null
	var best_d := INF
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy3D
		if enemy == null or not enemy.is_alive() or not enemy.is_aim_target():
			continue
		var at := enemy.global_position + Vector3.UP * 0.9
		if camera.is_position_behind(at):
			continue
		var d := camera.unproject_position(at).distance_to(pos)
		if d <= _screen_radius(at, ENEMY_PICK_METERS) and d < best_d:
			best_d = d
			best = enemy
	return best

## Житель, місце (багаття, скриня, ціль завдання) чи портал під пальцем.
func pick_thing(pos: Vector2) -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for node in get_tree().get_nodes_in_group(&"clickable"):
		var thing := node as Node3D
		if thing == null or not thing.is_visible_in_tree():
			continue
		if "enabled" in thing and not bool(thing.get("enabled")):
			continue
		var lift := 1.0
		var meters := 0.9
		if thing is HavenPortal:
			lift = 2.0
			meters = 2.4
		elif thing is HavenSpot:
			lift = 0.6
		var at := thing.global_position + Vector3.UP * lift
		if camera.is_position_behind(at):
			continue
		var d := camera.unproject_position(at).distance_to(pos)
		if d <= _screen_radius(at, meters) and d < best_d:
			best_d = d
			best = thing
	return best

# ------------------------------------------------------------------ команди

func _safe() -> bool:
	return is_safe.is_valid() and bool(is_safe.call())

func is_moving() -> bool:
	return not _path.is_empty()

func is_busy() -> bool:
	return is_moving() or _chase != null or _thing != null

## Піти в точку.
func go_to(point: Vector3) -> bool:
	_clear_targets()
	_replans = 0
	if not _plan(point, null):
		cancel()
		return false
	_goal = _path[_path.size() - 1]
	_show_marker(_goal)
	return true

## Іти до ворога й бити, поки живий.
func start_chase(enemy: Enemy3D) -> void:
	_clear_targets()
	_replans = 0
	_chase = enemy
	_chase_goal = enemy.global_position
	_chase_wait = CHASE_REPLAN
	player.call("lock_target", enemy)
	_hide_marker()
	_plan(_chase_goal, null)

## Підійти до жителя чи місця й скористатися ним.
func start_interact(thing: Node3D) -> void:
	_clear_targets()
	_replans = 0
	_thing = thing
	_hide_marker()
	if not _plan(thing.global_position, thing):
		_path = PackedVector3Array()

## Зупинитись і забути всі цілі. stop_attack — ще й відпустити удар.
func cancel(stop_attack: bool = true) -> void:
	_stop_path()
	_chase = null
	_thing = null
	_goal = Vector3.INF
	_hide_marker()
	if _attacking:
		_attacking = false
		if stop_attack and player != null:
			player.call("set_attack_held", false)

func _clear_targets() -> void:
	_chase = null
	_thing = null
	if _attacking:
		_attacking = false
		player.call("set_attack_held", false)

func _stop_path() -> void:
	_path = PackedVector3Array()
	_index = 0
	_stuck = 0.0
	_gap_index = -1
	if player != null:
		player.set("world_move", Vector3.ZERO)

func _plan(goal: Vector3, ignore: Node) -> bool:
	var points := PackedVector3Array()
	if _nav != null and _nav.is_loaded():
		var block := PackedVector2Array()
		if blockers.is_valid():
			block = blockers.call(ignore)
		points = _nav.find_path(player.global_position, goal, block)
	else:
		points = PackedVector3Array([goal])
	if points.is_empty():
		return false
	_path = points
	_index = 0
	_stuck = 0.0
	_gap_index = -1
	return true

# ------------------------------------------------------------------ кадр

func _physics_process(delta: float) -> void:
	if player == null:
		return
	# Світ тримає героя, поки довантажуються шматки під ногами (process_mode відімкнено): шлях чекає, не «застрягає».
	if not player.can_process():
		return
	if bool(player.call("has_manual_input")):
		if is_busy():
			cancel()
		return
	if _safe() and (_chase != null or _attacking):
		_chase = null
		cancel()
	_tick_steer(delta)
	_tick_chase(delta)
	_tick_interact()
	_tick_follow(delta)
	_tick_marker(delta)

## Утримання: ціль іде за курсором.
func _tick_steer(delta: float) -> void:
	if not _steer_dirty or _press_index == NONE_INDEX:
		return
	_steer_wait -= delta
	if _steer_wait > 0.0:
		return
	_steer_wait = STEER_INTERVAL
	_steer_dirty = false
	var point := ground_point(_steer_pos)
	if not point.is_finite():
		return
	if _steer_goal.is_finite() and Vector2(point.x - _steer_goal.x, point.z - _steer_goal.z).length() < STEER_SHIFT:
		return
	_steer_goal = point
	go_to(point)
	# На слабкому телефоні пошук шляху дорожчий: перераховуємо не частіше, ніж раз на шість його «вартостей».
	if _nav != null:
		_steer_wait = maxf(STEER_INTERVAL, float(_nav.last_window_ms + _nav.last_search_ms) * 0.006)

func _tick_chase(delta: float) -> void:
	if _chase == null:
		return
	if not is_instance_valid(_chase) or not _chase.is_alive():
		_chase = null
		cancel()
		chase_ended.emit()
		return
	var offset := _chase.global_position - player.global_position
	offset.y = 0.0
	var distance := offset.length()
	var engage: float = player.call("engage_distance")
	if distance <= engage + 0.3 and _can_hit(_chase):
		_stop_path()
		player.call("lock_target", _chase)
		if not _attacking:
			_attacking = true
			player.call("set_attack_held", true)
		return
	if _attacking:
		_attacking = false
		player.call("set_attack_held", false)
	if distance > CHASE_GIVE_UP:
		_chase = null
		cancel()
		chase_ended.emit()
		return
	_chase_wait -= delta
	if _chase_wait > 0.0:
		return
	var moved := _chase.global_position.distance_to(_chase_goal) > 1.2
	if moved or _path.is_empty():
		_chase_wait = CHASE_REPLAN
		_chase_goal = _chase.global_position
		_plan(_chase_goal, null)

func _tick_interact() -> void:
	if _thing == null:
		return
	if not is_instance_valid(_thing):
		_thing = null
		return
	var offset := _thing.global_position - player.global_position
	offset.y = 0.0
	var distance := offset.length()
	var near := near_check.is_valid() and bool(near_check.call(_thing))
	var settled := _path.is_empty() or distance < 1.6
	if (near and settled) or (_path.is_empty() and distance <= INTERACT_GIVE_UP):
		var thing := _thing
		_thing = null
		_stop_path()
		if interact.is_valid():
			interact.call(thing)
	elif _path.is_empty() and distance > INTERACT_GIVE_UP:
		_thing = null

func _can_hit(enemy: Enemy3D) -> bool:
	var query := PhysicsRayQueryParameters3D.create(player.global_position + Vector3.UP * 1.0, enemy.global_position + Vector3.UP * 1.0)
	query.collision_mask = 1
	query.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _tick_follow(delta: float) -> void:
	if _path.is_empty():
		return
	var pos := player.global_position
	while _index < _path.size():
		var wp := _path[_index]
		var gap := Vector2(wp.x - pos.x, wp.z - pos.z).length()
		var last := _index == _path.size() - 1
		if gap <= (REACH_END if last else REACH_MID):
			_index += 1
		else:
			break
	if _index >= _path.size():
		_finish()
		return
	var target := _path[_index]
	var direction := Vector3(target.x - pos.x, 0.0, target.z - pos.z)
	var distance := direction.length()
	var is_last := _index == _path.size() - 1
	var velocity := player.velocity
	var flat_speed := Vector2(velocity.x, velocity.z).length()
	# Кінцева точка: гасимо швидкість заздалегідь і не кружляємо, якщо проскочили.
	if is_last and distance < 0.7 and flat_speed > 0.1 and Vector2(velocity.x, velocity.z).dot(Vector2(direction.x, direction.z)) <= 0.0:
		_finish()
		return
	var strength := 1.0
	if is_last:
		strength = clampf(distance / 0.9, 0.4, 1.0)
	player.set("world_move", direction / maxf(distance, 0.001) * strength)
	# Застряг (упирається в щось, чого нема в сітці): перебудувати шлях, а не вийшло — зупинитись.
	if flat_speed < STUCK_SPEED:
		_stuck += delta
	else:
		_stuck = 0.0
	# Кружляє біля точки чи впирається в невидиме (скажімо, межу світу): не наближається — те саме, що застряг.
	if _gap_index != _index:
		_gap_index = _index
		_best_gap = distance
		_no_progress = 0.0
	elif distance < _best_gap - PROGRESS_MIN:
		_best_gap = distance
		_no_progress = 0.0
	else:
		_no_progress += delta
		if _no_progress >= PROGRESS_TIME:
			_no_progress = 0.0
			_stuck = STUCK_TIME
	if _stuck >= STUCK_TIME:
		_on_stuck()

func _on_stuck() -> void:
	_stuck = 0.0
	if debug:
		var pos := player.global_position
		var info := ""
		for i in player.get_slide_collision_count():
			var hit := player.get_slide_collision(i)
			var collider := hit.get_collider() as Node
			info += " [%s %s нормаль %s у %s]" % [collider.name if collider != null else "?", collider.get_class() if collider != null else "?", hit.get_normal(), hit.get_position()]
		print("CK-стоп: герой (%.2f, %.2f, %.2f) до точки %s #%d з %d; зіткнень %d%s" % [pos.x, pos.y, pos.z, _path[mini(_index, _path.size() - 1)] if not _path.is_empty() else "—", _index, _path.size(), player.get_slide_collision_count(), info])
	_replans += 1
	if _replans > MAX_REPLANS:
		cancel()
		return
	var goal := _goal
	var ignore: Node = _thing
	if _chase != null and is_instance_valid(_chase):
		goal = _chase.global_position
	elif _thing != null and is_instance_valid(_thing):
		goal = _thing.global_position
	if not goal.is_finite() or not _plan(goal, ignore):
		cancel()

func _finish() -> void:
	_stop_path()
	if _goal.is_finite() and _chase == null and _thing == null:
		_hide_marker()
	arrived.emit()

# ------------------------------------------------------------------ мітка на землі

func _ensure_marker() -> void:
	if _marker != null and is_instance_valid(_marker):
		return
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.26
	mesh.outer_radius = 0.38
	mesh.rings = 20
	mesh.ring_segments = 5
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = MARKER_COLOR
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.render_priority = 3
	_marker = MeshInstance3D.new()
	_marker.name = "ClickMarker"
	_marker.mesh = mesh
	_marker.material_override = material
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker.top_level = true
	_marker.visible = false
	add_child(_marker)

func _show_marker(at: Vector3) -> void:
	_ensure_marker()
	_marker.global_position = at + Vector3.UP * 0.08
	_marker.visible = true
	_marker_time = 0.0

func _hide_marker() -> void:
	if _marker != null and is_instance_valid(_marker):
		_marker.visible = false

func _tick_marker(delta: float) -> void:
	if _marker == null or not _marker.visible:
		return
	_marker_time += delta
	# Короткий «удар» при появі, далі спокійне дихання.
	var pop := 1.0 + 0.9 * maxf(1.0 - _marker_time / 0.18, 0.0)
	var breath := 1.0 + 0.12 * sin(_marker_time * 7.0)
	_marker.scale = Vector3(pop * breath, 0.3, pop * breath)
