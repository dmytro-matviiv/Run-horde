extends Node

## Проба балансу бою з Вієм без вікна: пролог пропускається до боса, далі
## «гравець» б'є все підряд. Рахує тривалість фаз і шкоду боса.

func _ready() -> void:
	var watcher := Watcher.new()
	get_tree().root.add_child.call_deferred(watcher)

class Watcher extends Node:
	var clock := 0.0
	var fight := 0.0
	var scene: Node
	var last_hp := 0.0
	var taken := 0.0
	var hits := 0
	var deaths := 0
	var phase := 0
	var phase_from := 0.0
	var next_report := 0.0
	var next_skill := 0.0
	var kinds := {}
	var connected := false
	var knees := 0
	var cages := 0

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		SaveManager.create_character("Проба", {"gender": "male", "skin": 1, "hair": 1, "hair_color": 2, "beard": false, "eyes": 1})
		Engine.time_scale = 4.0
		Story.play_prologue.call_deferred()

	func _say(text: String) -> void:
		print("PROBE [%.0f/%.0f] %s" % [clock, fight, text])

	func _process(delta: float) -> void:
		clock += delta
		if clock > 1500.0:
			_say("ТАЙМАУТ")
			get_tree().quit(1)
			return
		scene = get_tree().current_scene
		if scene == null or SceneLoader.is_busy() or not scene.scene_file_path.ends_with("prologue.tscn"):
			return
		var cine: Cinematic = scene.get("cine")
		var player: Node3D = scene.player
		var step: String = scene.get("_phase")
		if cine == null or step == "load":
			return
		if step != "boss":
			if cine.active and step != "fall":
				cine.skip()
			if step == "battle":
				for enemy: Node in scene.get("enemies_root").get_children():
					if enemy is Enemy3D and not (enemy is ViyBoss) and enemy.is_alive():
						enemy.take_damage(9999.0)
				var label: Label = scene.get("_objective")
				if label.text.begins_with("Увійди"):
					player.global_position = scene.get("_field").gate + Vector3(0, 0.1, 1.0)
			elif step == "court" or step == "guard":
				player.global_position = scene.get("_court_data").bridge_end + Vector3(0, 0.1, -1.0)
				var boss: GuardBoss = scene.get("_guard")
				if boss != null and boss.fighting and boss.current_hp > boss.max_hp * 0.03:
					boss.take_damage(boss.max_hp)
			elif step == "fall":
				_say("бій виграно за %.0f с, смертей %d, ударів %d, знято %.0f%% здоров'я, колін %d, кліток %d" % [
					fight, deaths, hits, taken * 100.0, knees, cages])
				_say("прийоми: %s" % kinds)
				get_tree().quit(0)
			return
		var viy: ViyBoss = scene.get("_viy")
		if not connected:
			connected = true
			viy.attack_started.connect(func(kind: String) -> void:
				kinds[kind] = int(kinds.get(kind, 0)) + 1
				if kind == "caged":
					cages += 1)
			viy.knelt.connect(func() -> void:
				knees += 1
				_say("коліно, hp боса %.0f%%" % (viy.current_hp / viy.max_hp * 100.0)))
			player.died.connect(func() -> void:
				deaths += 1
				_say("герой упав (фаза %d, hp боса %.0f%%)" % [viy.phase, viy.current_hp / viy.max_hp * 100.0]))
		fight += delta
		if viy.phase != phase:
			if phase > 0:
				_say("фаза %d тривала %.0f с" % [phase, fight - phase_from])
			phase = viy.phase
			phase_from = fight
		if last_hp > 0.0 and player.current_hp < last_hp - 0.01:
			taken += (last_hp - player.current_hp) / player.max_hp
			hits += 1
		if player.current_hp < player.max_hp * 0.6 and player.current_hp > 0.0:
			player.current_hp = player.max_hp
		last_hp = player.current_hp
		var target := _target(viy)
		if target != null and player.current_hp > 0.0:
			var to := target.global_position - player.global_position
			to.y = 0.0
			var want: float = target.body_radius() + 1.3
			if to.length() > want + 0.3 and not player.call("is_rooted"):
				var at := target.global_position - to.normalized() * want
				player.global_position = Vector3(at.x, player.global_position.y, at.z)
			player.story_face(target.global_position)
			player.set_attack_held(true)
			next_skill -= delta
			if next_skill <= 0.0:
				next_skill = 1.0
				player.use_skill(0)
				player.use_skill(1)
		if fight >= next_report:
			next_report = fight + 10.0
			_say("фаза %d hp боса %.0f%% ланцюгів %d колони %d герой %.0f/%.0f мерців %d" % [viy.phase, viy.current_hp / viy.max_hp * 100.0,
				viy.face_parts.intact_chains(), _pillars(viy), player.current_hp, player.max_hp, (scene.get("_adds") as Array).size()])

	func _pillars(viy: ViyBoss) -> int:
		var count := 0
		for entry: Dictionary in viy.pillars:
			if int(entry.hits) > 0:
				count += 1
		return count

	## Кого бити: клітку, мерців, боса (ланцюги рубає раз на кілька — як людина).
	func _target(viy: ViyBoss) -> Enemy3D:
		var best: Enemy3D = null
		var best_score := INF
		var go_bearers := fmod(fight, 40.0) > 18.0
		for node: Node in scene.get("enemies_root").get_children():
			var enemy := node as Enemy3D
			if enemy == null or not enemy.is_alive() or enemy.untargetable:
				continue
			var score := 30.0
			if enemy.display_name == "Клітка з коренів":
				score = 0.0
			elif (scene.get("_adds") as Array).has(enemy):
				score = 10.0
			elif enemy == viy:
				score = 40.0 if viy.transition else 25.0
			elif enemy.display_name == "Повіконоша":
				score = 20.0 if go_bearers else 60.0
			score += enemy.global_position.distance_to(scene.player.global_position) * 0.1
			if score < best_score:
				best_score = score
				best = enemy
		return best
