extends Node

## Рух по кліку без вікна: сітка прохідності вантажиться, шляхи по місту й за брамою існують і чисті,
## тап по землі веде героя (він справді доходить крізь фізику), тап по ворогу — підходить і б'є,
## тап по жителю — підходить і відкриває розмову, джойстик перебиває рух по кліку.

var ok := 0
var bad := 0
var world: Node3D
var click: ClickMove
var player: CharacterBody3D

func _check(label: String, cond: bool, extra: String = "") -> void:
	if cond:
		ok += 1
		print("CK: ok   ", label, " ", extra)
	else:
		bad += 1
		print("CK: !!   ", label, " ", extra)

func _ready() -> void:
	world = (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(world)
	for i in 30:
		await get_tree().process_frame
	player = world.player
	click = world._click_move
	_check("ClickMove створено", click != null)
	var nav := WorldNav.shared()
	_check("сітка прохідності завантажена", nav.is_loaded())
	if click == null or not nav.is_loaded():
		_finish()
		return
	await _wait_chunks()
	if OS.get_cmdline_user_args().has("stress"):
		await _stress()
		_finish()
		return
	_nav_paths(nav)
	await _walk_to_point()
	await _tap_ground()
	await _tap_blocked()
	await _tap_npc()
	await _tap_enemy()
	await _joystick_cancels()
	_finish()

func _finish() -> void:
	print("CK: разом ok=%d bad=%d" % [ok, bad])
	get_tree().quit(0 if bad == 0 else 1)

func _wait_chunks() -> void:
	var frames := 0
	while not world.streamer.is_area_ready(player.global_position, 2) and frames < 900:
		await get_tree().physics_frame
		frames += 1

func _teleport(at: Vector3) -> void:
	player.global_position = Vector3(at.x, world.streamer.height_at(at.x, at.z) + 0.6, at.z)
	player.velocity = Vector3.ZERO
	click.cancel()
	await _wait_chunks()
	for i in 20:
		await get_tree().physics_frame

func _frames_until(cond: Callable, limit: int) -> int:
	var frames := 0
	while not bool(cond.call()) and frames < limit:
		await get_tree().physics_frame
		frames += 1
	return frames

func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

# ------------------------------------------------------------------ шляхи в сітці

func _nav_paths(nav: WorldNav) -> void:
	var spawn: Array = WorldLayoutData.DATA.spawn
	var from := Vector3(float(spawn[0]), float(spawn[1]), float(spawn[2]))
	var all: Dictionary = WorldNpcs.all()
	var tested := 0
	var broken := 0
	var detours := 0
	var worst_ms := 0
	var window_ms := 0
	for id: StringName in all:
		var at: Vector3 = (all[id] as Dictionary).pos
		var path := nav.find_path(from, at)
		window_ms = maxi(window_ms, nav.last_window_ms)
		worst_ms = maxi(worst_ms, nav.last_search_ms)
		tested += 1
		if path.is_empty():
			broken += 1
			print("CK: шляху нема до ", id, " ", at)
			continue
		# кожен відрізок чистий
		var prev := Vector2(from.x, from.z)
		var length := 0.0
		for k in path.size():
			var p := Vector2(path[k].x, path[k].z)
			if not nav.line_clear(prev, p, PackedVector2Array(), 0.9 if k == 0 else 0.0):
				broken += 1
				print("CK: відрізок до ", id, " зачіпає стіну: ", prev, " -> ", p)
			length += prev.distance_to(p)
			prev = p
		var straight := Vector2(from.x, from.z).distance_to(Vector2(at.x, at.z))
		if length > straight * 2.2 + 12.0:
			detours += 1
			print("CK: довгий обхід до ", id, ": ", snappedf(length, 0.1), " м замість ", snappedf(straight, 0.1))
	_check("шляхи до жителів чисті (%d)" % tested, broken == 0, "розірваних %d" % broken)
	_check("обходи розумні", detours <= 2, "довгих %d" % detours)
	print("CK: вікно будувалось до %d мс, найдовший пошук %d мс" % [window_ms, worst_ms])
	# недосяжна ціль (усередині будівлі) — шлях до найближчої досяжної точки
	var inside := Vector3(11.0, 5.0, 99.0)
	var partial := nav.find_path(from, inside)
	_check("ціль у стіні: шлях до найближчого місця", not partial.is_empty())

# ------------------------------------------------------------------ герой справді йде

func _walk_to_point() -> void:
	var spawn: Array = WorldLayoutData.DATA.spawn
	await _teleport(Vector3(float(spawn[0]), 0.0, float(spawn[2])))
	var goal := Vector3(9.0, world.streamer.height_at(9.0, 72.0), 72.0)   # площа біля фонтана
	var started := click.go_to(goal)
	_check("go_to прийнято", started)
	var t0 := Time.get_ticks_msec()
	var frames := await _frames_until(func() -> bool: return not click.is_moving(), 2400)
	var left := _flat(player.global_position, goal)
	_check("дійшов до площі", left < 2.0, "лишилось %.2f м, %d кадрів (%.1f с гри), реально %d мс, шлях частковий %s" % [left, frames, frames / 60.0, Time.get_ticks_msec() - t0, WorldNav.shared().last_partial])

func _screen_of(point: Vector3) -> Vector2:
	return click.camera.unproject_position(point)

func _press(pos: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = pos
	event.device = 0
	click._unhandled_input(event)

func _tap_ground() -> void:
	await _teleport(Vector3(0.0, 0.0, 104.0))
	# беремо першу точку, яку з камери видно саме як землю (не дах будинку перед нею)
	var goal := Vector3.INF
	for candidate in [Vector2(-14, 92), Vector2(0, 90), Vector2(6, 88), Vector2(-8, 96), Vector2(10, 84), Vector2(-10, 80)]:
		var probe := Vector3(candidate.x, world.streamer.height_at(candidate.x, candidate.y), candidate.y)
		var seen := click.ground_point(_screen_of(probe))
		if seen.is_finite() and Vector2(seen.x - probe.x, seen.z - probe.z).length() < 1.0:
			goal = probe
			break
	if not goal.is_finite():
		print("CK: жодної видимої точки на землі не знайдено — пропускаю")
		return
	print("CK: тап по землі в ", goal)
	var pos := _screen_of(goal)
	_press(pos, true)
	_press(pos, false)
	_check("тап по землі: герой пішов", click.is_moving())
	await _frames_until(func() -> bool: return not click.is_moving(), 2400)
	var left := _flat(player.global_position, goal)
	_check("тап по землі: дійшов", left < 2.0, "лишилось %.2f м, герой %s" % [left, player.global_position])

func _tap_blocked() -> void:
	await _teleport(Vector3(0.0, 0.0, 104.0))
	# тап по даху будинку: герой підходить до найближчого місця поруч
	var roof := Vector3(11.0, 6.0, 96.0)
	var hit := click.ground_point(_screen_of(roof))
	print("CK: промінь по даху -> ", hit)
	_press(_screen_of(roof), true)
	_press(_screen_of(roof), false)
	await _frames_until(func() -> bool: return not click.is_moving(), 2400)
	var left := _flat(player.global_position, Vector3(11.0, 0.0, 96.0))
	var spot := Vector2(player.global_position.x, player.global_position.z)
	_check("тап по будинку: підійшов упритул", Vector2(hit.x, hit.z).distance_to(spot) < 6.0, "герой %s, промінь %s, відстань %.2f м" % [spot, Vector2(hit.x, hit.z), Vector2(hit.x, hit.z).distance_to(spot)])

func _tap_npc() -> void:
	var all: Dictionary = WorldNpcs.all()
	var target: HavenNpc
	var id_used := &""
	for id: StringName in all:
		var npc: HavenNpc = world._npcs.get(id)
		if npc != null and is_instance_valid(npc):
			target = npc
			id_used = id
			break
	if target == null:
		print("CK: жителів у завантажених шматках нема — пропускаю")
		return
	var near := target.global_position + Vector3(0.0, 0.0, 9.0)
	await _teleport(near)
	_press(_screen_of(target.global_position + Vector3.UP * 1.0), true)
	_press(_screen_of(target.global_position + Vector3.UP * 1.0), false)
	_check("тап по жителю: ціль взято", click._thing == target, String(id_used))
	await _frames_until(func() -> bool: return world._dialog.visible, 1800)
	_check("тап по жителю: розмова відкрилась", world._dialog.visible, "до жителя %.2f м" % _flat(player.global_position, target.global_position))
	world._dialog.visible = false

func _tap_enemy() -> void:
	var spawner: WorldSpawner = world._spawner
	var at := Vector3(0.0, 0.0, 150.0)
	await _teleport(at)
	world._set_safe(false, false)
	var enemy := spawner.spawn_mob("wolf", at + Vector3(9.0, 0.0, 0.0), 1, at)
	if enemy == null:
		print("CK: ворога створити не вдалось — пропускаю")
		return
	for i in 10:
		await get_tree().physics_frame
	var pos := _screen_of(enemy.global_position + Vector3.UP * 0.9)
	_press(pos, true)
	_press(pos, false)
	_check("тап по ворогу: гонитва почалась", click._chase == enemy)
	var hp0 := enemy.current_hp
	var frames := await _frames_until(func() -> bool: return not is_instance_valid(enemy) or not enemy.is_alive() or enemy.current_hp < hp0 * 0.5, 1800)
	var damaged := not is_instance_valid(enemy) or not enemy.is_alive() or enemy.current_hp < hp0
	_check("тап по ворогу: герой б'є", damaged, "кадрів %d, здоров'я ворога %s -> %s" % [frames, snappedf(hp0, 0.1), snappedf(enemy.current_hp, 0.1) if is_instance_valid(enemy) else "—"])
	if is_instance_valid(enemy) and enemy.is_alive():
		enemy.take_damage(99999.0)
	await _frames_until(func() -> bool: return click._chase == null, 600)
	_check("після смерті ворога гонитва зупинена", click._chase == null)
	world._set_safe(true, false)

func _joystick_cancels() -> void:
	await _teleport(Vector3(0.0, 0.0, 104.0))
	var goal := Vector3(0.0, world.streamer.height_at(0.0, 60.0), 60.0)
	click.go_to(goal)
	for i in 30:
		await get_tree().physics_frame
	_check("іде по кліку", click.is_moving())
	player.set_move_input(Vector2(1.0, 0.0))
	for i in 5:
		await get_tree().physics_frame
	_check("джойстик перебиває рух по кліку", not click.is_moving())
	player.set_move_input(Vector2.ZERO)
	for i in 5:
		await get_tree().physics_frame

# ------------------------------------------------------------------ навантаження: багато випадкових ходьб

func _stress() -> void:
	Engine.time_scale = 2.0
	click.debug = true
	var nav := WorldNav.shared()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261206
	# область: за замовчуванням місто з передмістям; інша — другим аргументом «x0,x1,z0,z1»
	var area := [-62.0, 62.0, 12.0, 148.0]
	for arg in OS.get_cmdline_user_args():
		if String(arg).contains(","):
			area = []
			for part in String(arg).split(","):
				area.append(float(part))
	var centre := Vector2((float(area[0]) + float(area[1])) * 0.5, (float(area[2]) + float(area[3])) * 0.5)
	var start_cell := nav.nearest_free(centre, 20)
	var start_at := WorldNav.centre_of(start_cell)
	await _teleport(Vector3(start_at.x, 0.0, start_at.y))
	var walks := 0
	var fails := 0
	var total_time := 0.0
	var worst_time := 0.0
	for n in 40:
		var here := Vector2(player.global_position.x, player.global_position.z)
		var goal := Vector2.ZERO
		var found := false
		for attempt in 60:
			goal = Vector2(rng.randf_range(float(area[0]), float(area[1])), rng.randf_range(float(area[2]), float(area[3])))
			var d := here.distance_to(goal)
			if d >= 12.0 and d <= 55.0 and nav.is_free_point(goal.x, goal.y):
				found = true
				break
		if not found:
			continue
		var target := Vector3(goal.x, world.streamer.height_at(goal.x, goal.y), goal.y)
		var start := player.global_position
		player.set("_invulnerable_left", 1.0e9)   # вороги в глушині не заважають перевірці шляху
		if not click.go_to(target):
			fails += 1
			print("CK: !! ", n, " шляху нема з ", here, " до ", goal)
			continue
		var end_point: Vector3 = click._path[click._path.size() - 1]
		var t0 := Time.get_ticks_msec()
		var game_start := Time.get_ticks_msec()
		var frames := await _frames_until(func() -> bool: return not click.is_moving(), 1800)
		var left := _flat(player.global_position, end_point)
		walks += 1
		var seconds := frames * 2.0 / 60.0
		total_time += seconds
		worst_time = maxf(worst_time, seconds)
		if left > 1.5:
			fails += 1
			print("CK: !! ", n, " не дійшов: з ", Vector2(start.x, start.z), " до ", goal, " (кінець шляху ", Vector2(end_point.x, end_point.z), "), лишилось ", snappedf(left, 0.1), " м, герой ", Vector2(player.global_position.x, player.global_position.z), ", ", snappedf(seconds, 0.1), " с")
		elif seconds > 30.0:
			print("CK: .. повільна ходьба ", n, ": з ", Vector2(start.x, start.z), " до ", goal, " (кінець шляху ", Vector2(end_point.x, end_point.z), "), лишилось ", snappedf(left, 0.01), " м, герой ", player.global_position, ", ще йде: ", click.is_moving(), ", ", snappedf(seconds, 0.1), " с")
		for i in 6:
			await get_tree().physics_frame
	_check("випадкові ходьби: дійшов скрізь (%d)" % walks, fails == 0, "провалів %d, середній час %.1f с, найдовший %.1f с" % [fails, total_time / maxf(walks, 1), worst_time])
