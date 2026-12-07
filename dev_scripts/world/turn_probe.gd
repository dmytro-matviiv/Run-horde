extends Node

## РОЗВОРОТИ ЗВІРА: тікає від ворогів із затиснутою атакою — не крутиться назад і не б'є;
## біжить на ворога — б'є; стоїть спиною — доверне плавно й б'є. Міряємо найбільший стрибок
## повороту моделі за кадр і найбільше відхилення морди від напрямку бігу.
## Запуск: godot_test.sh res://dev_scripts/world/turn_probe.tscn

var _world
var _player
var _fails := 0

func _check(ok: bool, text: String) -> void:
	if not ok:
		_fails += 1
	print("TP: %s %s" % ["OK " if ok else "ПОМИЛКА", text])

func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func _ready() -> void:
	_world = (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(_world)
	for i in 30:
		await get_tree().process_frame
	var at := Vector3(0, 0, 150)
	_player = _world.player
	_player.global_position = Vector3(at.x, _world.streamer.height_at(at.x, at.z) + 0.5, at.z)
	var waited := 0
	while not _world.streamer.is_area_ready(_player.global_position, 2) and waited < 600:
		await get_tree().physics_frame
		waited += 1
	_world._set_safe(false, false)
	# Лише власні вороги проби: табори вимкнено.
	_world._spawner.set_process(false)
	for enemy in get_tree().get_nodes_in_group(&"enemies"):
		enemy.queue_free()
	_player.max_hp = 1000000.0
	_player.current_hp = 1000000.0
	for kind: StringName in [&"bear", &"fenrir"]:
		await _try(kind, at)
	print("TP: помилок %d" % _fails)
	get_tree().quit()

func _foe(offset: Vector3) -> Node3D:
	var enemy = _world._spawner.spawn_mob("wolf", _player.global_position + offset, 3, _player.global_position + offset)
	enemy.max_hp = 1000000.0
	enemy.current_hp = 1000000.0
	enemy.set_physics_process(false)
	return enemy

## Біжить frames кадрів; повертає [найбільший стрибок повороту моделі, найбільше відхилення від бігу, ударів].
func _watch(frames: int, hold: bool) -> Array:
	var last: float = _player.model.rotation.y
	var jump := 0.0
	var off := 0.0
	var strikes := 0
	var combo: int = _player._form_combo
	for i in frames:
		if hold:
			_player.set_attack_held(true)
		await get_tree().physics_frame
		var now: float = _player.model.rotation.y
		jump = maxf(jump, rad_to_deg(absf(angle_difference(last, now))))
		last = now
		var flat := Vector2(_player.velocity.x, _player.velocity.z)
		if i > 20 and flat.length() > 1.0:
			off = maxf(off, rad_to_deg(absf(Vector2(sin(now), cos(now)).angle_to(flat))))
		if _player._form_combo != combo:
			strikes += _player._form_combo - combo
			combo = _player._form_combo
	_player.set_attack_held(false)
	return [jump, off, strikes]

func _try(kind: StringName, at: Vector3) -> void:
	_player.global_position = Vector3(at.x, _world.streamer.height_at(at.x, at.z) + 0.2, at.z)
	_player.velocity = Vector3.ZERO
	_player.world_move = Vector3.ZERO
	_player.toggle_form(kind)
	await _frames(70)
	# 1. стоїть спиною до ворога й б'є: довертає плавно
	_player.face_direction(Vector3(0, 0, 1))
	await _frames(20)
	var foe := _foe(Vector3(0, 0, -1.8))
	await _frames(15)
	var result := await _watch(60, true)
	_check(result[0] <= 15.0, "%s: стоїть спиною — доверне плавно (найбільший стрибок %.0f° за кадр)" % [kind, result[0]])
	var behind: Vector3 = foe.global_position - _player.global_position
	var nose := Vector2(sin(_player.model.rotation.y), cos(_player.model.rotation.y))
	_check(result[2] >= 1 and rad_to_deg(absf(nose.angle_to(Vector2(behind.x, behind.z)))) < 35.0, "%s: і б'є мордою до ворога (ударів %d)" % [kind, result[2]])
	# 2. тікає від нього із затиснутою атакою
	var away: Vector3 = _player.global_position - foe.global_position
	away.y = 0.0
	_player.world_move = away.normalized()
	result = await _watch(90, true)
	_check(result[0] <= 15.0, "%s: тікає — без стрибків (%.0f°)" % [kind, result[0]])
	_check(result[1] < 30.0, "%s: тікає мордою вперед (відхилення %.0f°)" % [kind, result[1]])
	_check(result[2] <= 1, "%s: тікаючи не б'є назад (ударів %d)" % [kind, result[2]])
	# 3. біжить назад на ворога — б'є
	foe.global_position = _player.global_position + Vector3(0, 0, 4.0)
	foe.velocity = Vector3.ZERO
	_player.world_move = Vector3(0, 0, 1)
	result = await _watch(80, true)
	_check(result[2] >= 1, "%s: біжить на ворога — б'є (ударів %d)" % [kind, result[2]])
	# 4. прийом назад на бігу: морда повертається без стрибка
	_player.world_move = Vector3.ZERO
	await _frames(40)
	foe.global_position = _player.global_position + Vector3(0, 0, -1.6)
	_player.face_direction(Vector3(0, 0, 1))
	await _frames(20)
	var skill: HeroSkill3D = Skills3D.create_skill(&"paw_swipe" if kind == &"bear" else &"rend")
	_player._skills.append(skill)
	_player.lock_target(foe)
	skill.try_use(_player)
	result = await _watch(40, false)
	_check(result[0] <= 15.0, "%s: прийом назад — доверне плавно (%.0f°)" % [kind, result[0]])
	_player._skills.erase(skill)
	foe.queue_free()
	_player.toggle_form(kind)
	await _frames(30)
