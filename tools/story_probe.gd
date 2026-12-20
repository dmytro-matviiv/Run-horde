extends Node

## Проба прологу без вікна: проходить усе від створення героя до міста.
var _mode := "watch"

func _ready() -> void:
	var shots := false
	for arg: String in OS.get_cmdline_user_args():
		if arg == "shots":
			shots = true
		else:
			_mode = arg
	var watcher := Watcher.new()
	watcher.mode = _mode
	watcher.shots = shots
	get_tree().root.add_child.call_deferred(watcher)

class Watcher extends Node:
	var mode := "watch"
	var shots := false
	var shot_clock := 0.0
	var shot_index := 0
	var clock := 0.0
	var scene: Node
	var last_text := ""
	var last_shot := Vector3.INF
	var step := ""
	var step_time := 0.0
	var stats := {}
	var kinds := {}
	var killed_by_allies := 0
	var hero_hits := 0
	var move_wait := 0.0
	var chip_wait := 0.0
	var clear_wait := 0.0
	var seen_town := false
	var seen_face := false
	var last_hp := 0.0
	var hurt := {"ударів": 0, "шкода": 0.0}

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		print("PROBE start mode=", mode)
		SaveManager.create_character("Проба", {"gender": "female" if mode == "skip" else "male", "skin": 1, "hair": 1, "hair_color": 2, "beard": false, "eyes": 1})
		Engine.time_scale = 1.0 if shots else 6.0
		Story.play_prologue.call_deferred()

	func _say(text: String) -> void:
		print("PROBE [%.0fс] %s" % [clock, text])

	func _process(delta: float) -> void:
		clock += delta
		if shots:
			# Швидко проминаємо бій на полі, а двір і Вартового знімаємо в реальному часі.
			var live := step in ["court", "guard", "walk"]
			Engine.time_scale = 1.0 if live else 8.0
			shot_clock += delta
			if shot_clock >= 1.2 and live:
				shot_clock = 0.0
				var image := get_viewport().get_texture().get_image()
				image.save_png("D:/RuneHorde_work/tmp/cap/pro/%04d_%03d.png" % [shot_index, int(clock)])
				shot_index += 1
		if clock > 2400.0:
			_say("ТАЙМАУТ на кроці " + step)
			get_tree().quit(1)
			return
		if not seen_face and get_tree().current_scene != null and get_tree().current_scene.get("_viy") != null:
			var viy: ViyBoss = get_tree().current_scene.get("_viy")
			if viy.face_parts != null:
				seen_face = true
				_say("очі Вія на висоті %.2f над троном (чекаємо ≈7.9), зсув уперед %.2f" % [
					viy.face_parts.gaze_origin().y - viy.global_position.y, viy.face_parts.gaze_origin().z - viy.global_position.z])
		scene = get_tree().current_scene
		if scene != null:
			for node: Node in scene.get_children():
				if node is Film:
					(node as Film).skip()
		if scene == null or SceneLoader.is_busy():
			return
		if scene.scene_file_path.ends_with("prologue.tscn"):
			_prologue(delta)
		elif scene.scene_file_path.ends_with("open_world.tscn"):
			_town(delta)

	func _town(delta: float) -> void:
		if not seen_town:
			seen_town = true
			step_time = 0.0
			_say("місто: flags=%s story_gear=%d" % [Story.flags(), GameState.story_gear.size()])
		step_time += delta
		var cine: Cinematic = scene.get("_awake_cine")
		if cine != null:
			_watch_cine(cine, scene.player)
			if step_time > 3.0 and mode == "skip":
				cine.skip()
		elif step_time > 4.0:
			var dialog: Control = scene.get("_dialog")
			_say("після пробудження: hud=%s physics=%s input=%s dialog=%s pos=%s lying=%.2f" % [scene.hud.visible,
				scene.player.is_physics_processing(), scene.player.combat_input_enabled, dialog.visible,
				scene.player.global_position, scene.player.model.rotation.x])
			_say("статистика: " + str(stats))
			get_tree().quit(0)

	func _enter(name: String) -> void:
		if step != name:
			step = name
			step_time = 0.0
			_say("крок " + name)

	func _watch_cine(cine: Cinematic, player: Node3D) -> void:
		var label: Label = cine.get("_text")
		var box: Control = cine.get("_sub_box")
		if box.visible and label.text != last_text:
			last_text = label.text
			_say("  репліка: " + label.text.left(60))
			if cine.active:
				_check_speaker(cine, player, (cine.get("_speaker") as Label).text)
		if cine.active and (cine.get("_to") as Vector3) != last_shot:
			last_shot = cine.get("_to")
			_check_shot(cine)

	## Чи в кадрі той, хто говорить.
	func _check_speaker(cine: Cinematic, player: Node3D, who: String) -> void:
		var at := Vector3.INF
		match who:
			"Святослав":
				at = scene.get("_sviat").global_position + Vector3.UP * 1.6
			"Лада":
				at = scene.get("_lada").global_position + Vector3.UP * 1.6
			"Северин":
				at = scene.get("_severyn").global_position + Vector3.UP * 1.6
			"Вій":
				if scene.get("_viy") != null:
					at = scene.get("_viy").face_parts.gaze_origin()
			"Ти":
				at = player.global_position + Vector3.UP * 1.5
			"Вартовий Ждан":
				at = scene.get("_npc_defs")[&"guard"].pos
				at.y = player.global_position.y + 1.6
		if at != Vector3.INF and not cine.camera.is_position_in_frustum(at):
			_say("  ПОЗА КАДРОМ: %s (%s), камера %s" % [who, at, cine.camera.global_position])

	## Чи не стоїть між камерою та точкою погляду тверда перешкода.
	func _check_shot(cine: Cinematic) -> void:
		for pair: Array in [["_from", "_look_from"], ["_to", "_look_to"]]:
			var from: Vector3 = cine.get(pair[0])
			var look: Vector3 = cine.get(pair[1])
			var space := cine.camera.get_world_3d().direct_space_state
			var query := PhysicsRayQueryParameters3D.create(from, from.lerp(look, 0.85), 1)
			var hit := space.intersect_ray(query)
			if not hit.is_empty():
				_say("  КАДР ЗАКРИТО: камера %s -> %s, перешкода в %s" % [from, look, hit.position])

	func _prologue(delta: float) -> void:
		var phase: String = scene.get("_phase")
		var cine: Cinematic = scene.get("cine")
		var player: Node3D = scene.player
		if phase == "load" or cine == null:
			return
		step_time += delta
		if last_hp > 0.0 and player.current_hp < last_hp - 0.001 and phase == "boss":
			hurt["ударів"] += 1
			hurt["шкода"] += last_hp - player.current_hp
		last_hp = player.current_hp
		_watch_cine(cine, player)
		if mode == "skip" and cine.active and step_time > 0.5:
			cine.skip()
		match phase:
			"intro":
				_enter("intro")
			"battle":
				_enter("battle")
				_fight(player, delta)
			"walk":
				_enter("walk")
			"court":
				_enter("court")
				move_wait -= delta
				if move_wait <= 0.0:
					move_wait = 1.0
					var end: Vector3 = scene.get("_court_data").bridge_end
					player.global_position = Vector3(end.x, 0.1, maxf(end.z, player.global_position.z - 4.0))
					_clear(false)
			"guard":
				_enter("guard")
				_guard_probe(player, delta)
			"throne":
				_enter("throne")
			"boss":
				_enter("boss")
				_boss(player, delta)
			"fall":
				_enter("fall")

	func _clear(all: bool) -> void:
		var bearers: Array = scene.get("_bearers")
		for enemy: Node in scene.get("enemies_root").get_children():
			if enemy is ViyBoss or not (enemy is Enemy3D) or bearers.has(enemy):
				continue
			if enemy.is_alive():
				enemy.take_damage(99999.0 if all else 40.0)

	func _fight(player: Node3D, delta: float) -> void:
		var alive: int = scene.call("_alive")
		var gate: Vector3 = scene.get("_field").gate
		var label: Label = scene.get("_objective")
		if label.text.begins_with("Увійди"):
			player.global_position = gate + Vector3(0, 0.1, 1.0)
			return
		move_wait -= delta
		if move_wait <= 0.0:
			move_wait = 14.0
			var near := 0
			var moved := 0.0
			for enemy: Variant in scene.get("_enemies"):
				if is_instance_valid(enemy) and enemy.is_alive():
					near += 1
					moved += enemy.global_position.z
			var allies := get_tree().get_nodes_in_group(&"story_allies").size()
			_say("  битва: ціль='%s' живих=%d середній z=%.1f союзників=%d hp героя=%.0f" % [label.text, alive, moved / maxf(near, 1), allies, player.current_hp])
			if step_time > 10.0:
				stats["ворогів лишалось перед добиванням"] = int(stats.get("ворогів лишалось перед добиванням", 0)) + alive
				_clear(true)

	## Бій із Вартовим: слухаємо сигнали, ламаємо якорі по одному, потім б'ємо самого.
	func _guard_probe(player: Node3D, delta: float) -> void:
		var guard: GuardBoss = scene.get("_guard")
		var label: Label = scene.get("_objective")
		if label.text.begins_with("Увійди"):
			player.global_position = (scene.get("_court_data").gate_front as Vector3) + Vector3(0, 0.1, -2.0)
			return
		if guard == null or not guard.fighting:
			if scene.get("cine").active and step_time > 0.5:
				scene.get("cine").skip()
			return
		if not guard.has_meta(&"probe"):
			guard.set_meta(&"probe", true)
			guard.attack_started.connect(func(kind: String) -> void: kinds[kind] = int(kinds.get(kind, 0)) + 1)
			guard.chain_broken.connect(func(left: int) -> void: _say("  якір розбито, лишилось %d" % left))
			guard.unbound.connect(func() -> void: _say("  Вартовий вільний (лють)"))
			guard.stunned.connect(func() -> void: _say("  Вартовий оглушений"))
			guard.recovered.connect(func() -> void: _say("  Вартовий оговтався"))
			guard.fallen.connect(func() -> void: _say("  Вартовий упав"))
		move_wait -= delta
		if move_wait <= 0.0:
			move_wait = 2.5
			_say("  вартовий hp=%.0f якорів=%d атаки=%s герой=%.0f" % [guard.current_hp, guard.chains_left(), kinds, player.current_hp])
			player.current_hp = player.max_hp
			last_hp = player.max_hp
			for anchor: Enemy3D in guard.anchors:
				if is_instance_valid(anchor) and anchor.is_alive():
					anchor.take_damage(anchor.max_hp + 1.0)
					return
			guard.take_damage(guard.max_hp * 0.2)

	func _boss(player: Node3D, delta: float) -> void:
		var viy: ViyBoss = scene.get("_viy")
		if not viy.has_meta(&"probe"):
			viy.set_meta(&"probe", true)
			viy.attack_started.connect(func(kind: String) -> void: kinds[kind] = int(kinds.get(kind, 0)) + 1)
			viy.knelt.connect(func() -> void: _say("  Вій на коліні"))
			viy.recovered.connect(func() -> void: _say("  Вій підвівся"))
			viy.lids_raised.connect(func() -> void: _say("  повіки підняті"))
			viy.pillar_hit.connect(func(_n: Node3D) -> void: _say("  погляд у колону"))
		move_wait -= delta
		if move_wait <= 0.0:
			move_wait = 6.0
			var chains: int = viy.face_parts.intact_chains()
			_say("  бос hp=%.0f ланцюгів=%d повіка=%.2f атаки=%s герой=%.0f pos=%s" % [viy.current_hp, chains, viy.face_parts.lift, kinds, player.current_hp, player.global_position])
			_say("  броня=%.0f max_hp=%.0f отримано: %s" % [float(player.get("_armor")), player.max_hp, hurt])
			var view: Camera3D = player.get_viewport().get_camera_3d()
			_say("  екран: корона %s рот %s герой %s" % [view.unproject_position(viy.global_position + Vector3(0, 9.05, 0.6)).round(),
				view.unproject_position(viy.global_position + Vector3(0, 7.35, 1.15)).round(),
				view.unproject_position(player.global_position + Vector3.UP).round()])
			player.current_hp = player.max_hp
			last_hp = player.max_hp
			if step_time > 45.0 and chains > 0:
				for bearer: Variant in scene.get("_bearers"):
					if bearer != null and is_instance_valid(bearer) and bearer.is_alive():
						bearer.take_damage(99999.0)
		chip_wait -= delta
		if chip_wait <= 0.0:
			chip_wait = 0.5
			viy.take_damage(viy.max_hp * 0.02)
		clear_wait -= delta
		if clear_wait <= 0.0:
			clear_wait = 4.0
			_clear(true)
