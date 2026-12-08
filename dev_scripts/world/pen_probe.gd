extends Node

## КВЕСТ «ВОВКИ БІЛЯ ЗАГОНУ» без вікна: чи ведуть підказки до вовків (стрілка, значки, карта,
## журнал, стрілка на краю), чи рахуються вбивства, і чи не пройти крізь паркан (зокрема рухом по кліку).
## Запуск: godot_test.sh res://dev_scripts/world/pen_probe.tscn

const PEN := Vector2(-48, 134)

var _world
var _player
var _fails := 0

func _check(ok: bool, text: String) -> void:
	if not ok:
		_fails += 1
	print("PN: %s %s" % ["OK " if ok else "ПОМИЛКА", text])

func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func _teleport(at: Vector2) -> void:
	_player.global_position = Vector3(at.x, _world.streamer.height_at(at.x, at.y) + 0.3, at.y)
	_player.velocity = Vector3.ZERO
	_player.world_move = Vector3.ZERO

func _ready() -> void:
	_world = (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(_world)
	for i in 30:
		await get_tree().process_frame
	_player = _world.player
	_player.max_hp = 100000.0
	_player.current_hp = 100000.0
	GameState.quests.clear()
	GameState.quests["s1_arrival"] = {"state": "done", "progress": [1]}
	GameState.inventory.clear()
	_world._talking = null
	_world._on_dialog_choice("accept:sh_wolves")
	_check(String(GameState.haven.get("tracked_quest", "")) == "sh_wolves", "щойно взятий квест — той, до якого веде стрілка")
	_teleport(PEN)
	await _frames(300)
	var spawner = _world._spawner
	var wolves: Array = []
	var marked := 0
	for child in spawner.get_children():
		if child is Enemy3D and String(child.get_meta(&"mob", "")) == "wolf":
			wolves.append(child)
			if child.get_node_or_null(^"QuestMark") != null:
				marked += 1
	var near := 0
	var distances := PackedStringArray()
	for wolf in wolves:
		var d := Vector2(wolf.global_position.x, wolf.global_position.z).distance_to(PEN)
		distances.append("%.0f" % d)
		if d < 24.0:
			near += 1
	_check(near >= 4, "біля загону щонайменше 4 вовки (відстані, м: %s)" % ", ".join(distances))
	_check(marked == wolves.size() and marked > 0, "над кожним вовком значок (%d з %d)" % [marked, wolves.size()])
	var other := 0
	for child in spawner.get_children():
		if child is Enemy3D and String(child.get_meta(&"mob", "")) != "wolf" and child.get_node_or_null(^"QuestMark") != null:
			other += 1
	_check(other == 0, "на інших ворогах значків немає")
	var goal: Array = _world._guide_goal()
	_check(goal.size() >= 4 and Vector2(goal[0].x, goal[0].z).distance_to(PEN) < 24.0 and float(goal[3]) > 0.0,
		"стрілка веде в околицю вовків, а не на звіра (%s)" % [goal])
	var where: String = _world._where_text(QuestBook.get_quest("sh_wolves"))
	_check(where.begins_with("Куди:"), "журнал каже куди: «%s»" % where)
	var spot: Vector2 = MapData.live_goals.get("sh_wolves", Vector2.ZERO)
	_check(spot.distance_to(PEN) < 24.0, "на карті мітка в околиці вовків (%s)" % spot)
	# стрілка на краю — коли вовки далеко за кадром
	_teleport(Vector2(0, 100))
	await _frames(120)
	_check(_world._pointer.is_showing(), "здалеку: стрілка на краю екрана є («%s»)" % _world._pointer._distance.text)
	# вбиваємо чотирьох
	_teleport(PEN)
	await _frames(180)
	var killed := 0
	for child in spawner.get_children():
		if killed < 4 and child is Enemy3D and child.is_alive() and String(child.get_meta(&"mob", "")) == "wolf":
			_player.deal_damage(child, 100000.0, Vector3.ZERO, false)
			killed += 1
			await _frames(20)
	await _frames(40)
	_check(QuestBook.state_of("sh_wolves") == "ready", "чотири вовки — квест виконано (вбито %d, стан %s)" % [killed, QuestBook.state_of("sh_wolves")])
	goal = _world._guide_goal()
	var at: Vector3 = goal[0] if not goal.is_empty() else Vector3.ZERO
	_check(Vector2(at.x, at.z).distance_to(PEN) < 3.0, "далі стрілка веде до пастуха")
	# паркан: з півночі й зі сходу не пройти, крізь ворота із заходу — заходить
	_world._set_safe(true, false)
	spawner.set_process(false)
	for child in spawner.get_children():
		if child is Enemy3D:
			child.queue_free()
	await _frames(5)
	_teleport(Vector2(-45, 124.5))
	await _frames(10)
	_player.world_move = Vector3(0, 0, 1)
	await _frames(120)
	_check(_player.global_position.z < 128.0, "крізь північну стіну загону не пройти (z=%.1f, паркан на 128)" % _player.global_position.z)
	_teleport(Vector2(-36, 134))
	await _frames(10)
	_player.world_move = Vector3(-1, 0, 0)
	await _frames(120)
	_check(_player.global_position.x > -40.0, "крізь східну стіну не пройти (x=%.1f, паркан на -40)" % _player.global_position.x)
	_teleport(Vector2(-61, 133.4))
	await _frames(10)
	_player.world_move = Vector3(1, 0, 0)
	await _frames(100)
	_check(_player.global_position.x > -54.0, "крізь ворота із заходу заходить (x=%.1f)" % _player.global_position.x)
	# рух по кліку обходить паркан через ворота
	_teleport(Vector2(-45, 124.5))
	await _frames(20)
	var inside := Vector3(-45.0, _world.streamer.height_at(-45.0, 134.0), 134.0)
	var click = _world._click_move
	_check(click.go_to(inside), "клік усередину загону прийнято")
	var west := 0.0
	for i in 900:
		await get_tree().physics_frame
		west = minf(west, _player.global_position.x)
		if not click.is_moving():
			break
	var left := Vector2(_player.global_position.x - inside.x, _player.global_position.z - inside.z).length()
	_check(left < 2.0 and west < -55.0, "дійшов усередину в обхід, крізь ворота (лишилось %.1f м, найзахідніше x=%.1f)" % [left, west])
	print("PN: помилок %d" % _fails)
	get_tree().quit()
