extends Node

## Проходження перших п'яти завдань і супроводу Звенислави у відкритому світі без вікна:
## розмова, взяття, нагорода з вибором, речі у світі, іменний ворог, ескорт.
## Усе пишеться в тестовий профіль (APPDATA на D:), справжній сейв не чіпається.

var _ok := 0
var _bad := 0
var world: Node
var _started := 0

func check(cond: bool, text: String) -> void:
	if cond:
		_ok += 1
		print("QF: ок — ", text)
	else:
		_bad += 1
		print("QF: ПОМИЛКА — ", text)

func _go(at: Vector3, lift: float = 1.0) -> void:
	world.player.global_position = Vector3(at.x, world.streamer.height_at(at.x, at.z) + lift, at.z)
	world.player.velocity = Vector3.ZERO
	var frames := 0
	while not world.streamer.is_area_ready(world.player.global_position, 2) and frames < 900:
		await get_tree().physics_frame
		frames += 1
	for i in 12:
		await get_tree().physics_frame

func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame

func _item_of(base: String) -> Dictionary:
	for item: Dictionary in GameState.inventory:
		if String(item.base) == base:
			return item
	return {}

func _talk_to(id: StringName) -> void:
	var npc: HavenNpc = world._npcs.get(id)
	check(npc != null and is_instance_valid(npc), "житель %s стоїть у світі" % id)
	if npc != null and is_instance_valid(npc):
		world._talk(npc)
		await _wait(2)

func _accept(id: String, giver: StringName) -> void:
	await _talk_to(giver)
	check(QuestBook.available_all(giver).any(func(q: Dictionary) -> bool: return String(q.id) == id), "%s пропонує «%s»" % [giver, id])
	world._on_dialog_choice("accept:" + id)
	await _wait(2)
	check(QuestBook.state_of(id) == "active", "«%s» взято" % id)

func _claim(id: String, turn: StringName, pick: int) -> void:
	await _talk_to(turn)
	check(QuestBook.state_of(id) == "ready", "«%s» готове до здачі" % id)
	var quest := QuestBook.get_quest(id)
	var dialog: NpcDialog = world._dialog
	check(dialog.visible, "вікно розмови відкрите")
	if quest.has("choose"):
		var tiles: Array = dialog._pick_buttons
		check(tiles.size() == (quest.choose as Array).size(), "іконок на вибір %d з %d" % [tiles.size(), (quest.choose as Array).size()])
		var with_icons := 0
		for tile: Button in tiles:
			var picture := tile.get_child(0) as TextureRect
			if picture != null and picture.texture != null:
				with_icons += 1
		check(with_icons == tiles.size(), "у всіх плиток вибору є іконка (%d)" % with_icons)
		# без вибору — не віддає
		world._on_dialog_choice("claim:" + id)
		check(QuestBook.state_of(id) == "ready", "без вибору нагороду не видано")
		dialog._on_pick(pick)
	var gold_before := GameState.gold
	world._on_dialog_choice("claim:" + id)
	await _wait(2)
	check(QuestBook.state_of(id) == "done", "«%s» здано" % id)
	check(GameState.gold > gold_before, "золото додалось (+%d)" % (GameState.gold - gold_before))

func _ready() -> void:
	_started = Time.get_ticks_msec()
	GameState.quests = {}
	GameState.inventory = []
	GameState.equipped_store = []
	GameState.equipment = {}
	GameState.gold = 0
	GameState.gems = 0
	GameState.hero_level = 1
	GameState.hero_xp = 0
	GameState.haven = {}
	GameState.town_return_spot = Vector3.INF
	world = (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(world)
	await _wait(40)
	check(world.streamer.loaded_cells().size() >= 9, "шматки світу завантажено (%d)" % world.streamer.loaded_cells().size())
	check(world._npcs.has(&"guard"), "вартовий стоїть біля брами")

	# ---------- s1: вартовий -> Старійшина, шолом на вибір ----------
	await _accept("s1_arrival", &"guard")
	await _go(Vector3(-9, 0, 22))
	check(world._npcs.has(&"elder"), "Старійшина на місці")
	await _claim("s1_arrival", &"elder", 2)
	check(not _item_of("mage_cowl").is_empty(), "обрано капюшон мага — він у торбі")

	# ---------- s2: ворони й лисиці ----------
	await _accept("s2_meadow", &"elder")
	await _go(Vector3(0, 0, 150))
	var spawner: WorldSpawner = world._spawner
	var killed := [0]
	spawner.enemy_killed.connect(func(_id: String, _l: int, _p: Vector3, _e: bool) -> void: killed[0] += 1)
	for i in 2:
		var enemy := spawner.spawn_mob("crow", Vector3(-3 + i * 3, world.streamer.height_at(0, 152), 152), 1, Vector3(0, 0, 152))
		check(enemy != null, "ворона %d створено" % i)
		if enemy != null:
			enemy.take_damage(99999.0)
	await _wait(150)
	check(killed[0] >= 2, "справжні вбивства дійшли (%d)" % killed[0])
	check(QuestBook.objective_progress("s2_meadow", 0) >= 2, "прогрес «Чисті луки» %d/6" % QuestBook.objective_progress("s2_meadow", 0))
	for i in 4:
		QuestBook.report_kill("fox", Vector3(0, 0, 150))
	check(QuestBook.state_of("s2_meadow") == "ready", "s2 виконано")
	await _go(Vector3(-9, 0, 22))
	await _claim("s2_meadow", &"elder", 4)
	check(not _item_of("druid_mantle").is_empty(), "обрано мантію друїда")

	# ---------- s3: залізо (речі у світі) ----------
	await _go(Vector3(36, 0, 56))
	await _accept("s3_iron", &"smith")
	await _go(Vector3(42, 0, 140))
	await _wait(30)
	var quest_world: QuestWorld = world._quest_world
	check(quest_world._nodes.size() == 7, "навколо видно 7 уламків заліза (%d)" % quest_world._nodes.size())
	var taken := 0
	for node in quest_world._nodes.values().duplicate():
		if taken >= 5:
			break
		quest_world.interact(node)
		taken += 1
	await _wait(5)
	check(QuestBook.state_of("s3_iron") == "ready", "s3 виконано (зібрано %d)" % QuestBook.objective_progress("s3_iron", 0))
	await _wait(40)
	check(quest_world._nodes.size() == 0, "зайві уламки зникли (%d)" % quest_world._nodes.size())
	await _go(Vector3(36, 0, 56))
	await _claim("s3_iron", &"smith", 1)

	# ---------- s4: трави ----------
	await _go(Vector3(30, 0, 33))
	await _accept("s4_herbs", &"sage")
	await _go(Vector3(-34, 0, 160))
	await _wait(30)
	check(quest_world._nodes.size() == 8, "навколо видно 8 трав (%d)" % quest_world._nodes.size())
	taken = 0
	for node in quest_world._nodes.values().duplicate():
		if taken >= 6:
			break
		quest_world.interact(node)
		taken += 1
	await _wait(5)
	check(QuestBook.state_of("s4_herbs") == "ready", "s4 виконано")
	await _go(Vector3(30, 0, 33))
	await _claim("s4_herbs", &"sage", 3)

	# ---------- s5: вдягти й перемогти кабана ----------
	check(QuestBook.available_all(&"mentor").size() == 1, "наставниця пропонує випробування")
	check(QuestBook.available_all(&"shepherd").is_empty(), "пастух мовчить, поки не пройдено навчання")
	await _go(Vector3(-36, 0, 52))
	await _accept("s5_boar", &"mentor")
	check(QuestBook.current_objective(QuestBook.get_quest("s5_boar")) == 0, "спершу — вдягти речі")
	for base in ["mage_cowl", "druid_mantle", "tank_legs", "archer_boots"]:
		var item := _item_of(base)
		if not item.is_empty():
			ItemDb.equip(String(item.uid))
	await _wait(3)
	check(QuestBook.objective_progress("s5_boar", 0) >= 3, "вдягнено 3 речі (%d)" % QuestBook.objective_progress("s5_boar", 0))
	await _go(Vector3(48, 0, 170))
	await _wait(60)
	var boar: Object = quest_world._mobs.get("s5_boar:rust_boar")
	check(boar != null and is_instance_valid(boar), "Іржавий Кабан з'явився")
	if boar != null and is_instance_valid(boar):
		var enemy := boar as Enemy3D
		print("QF: кабан: ім'я ", enemy.display_name if "display_name" in enemy else "?", " hp ", enemy.max_hp if "max_hp" in enemy else "?")
		enemy.take_damage(999999.0)
	await _wait(200)
	check(QuestBook.state_of("s5_boar") == "ready", "Кабана переможено — s5 виконано")
	await _go(Vector3(-36, 0, 52))
	await _claim("s5_boar", &"mentor", 2)
	check(not _item_of("apprentice_wand").is_empty(), "обрано жезл учня — у торбі")

	# ---------- відродження Кабана: 7 хвилин, потім живе й без завдання ----------
	await _go(Vector3(48, 0, 170))
	await _wait(60)
	check((GameState.haven.get("named_dead", {}) as Dictionary).has("rust_boar"), "час загибелі Кабана записано")
	check(not quest_world._mobs.has("s5_boar:rust_boar"), "7 хвилин ще не минуло — Кабана нема")
	GameState.haven["named_dead"]["rust_boar"] = Time.get_unix_time_from_system() - QuestWorld.NAMED_RESPAWN - 1.0
	await _wait(60)
	var again: Object = quest_world._mobs.get("s5_boar:rust_boar")
	check(again != null and is_instance_valid(again) and (again as Enemy3D).is_alive(), "за 7 хвилин Кабан повернувся")

	# ---------- зілля: Старійшина знайомить із зілляркою перед данжем ----------
	await _go(Vector3(-9, 0, 22))
	check(not QuestBook.is_available(QuestBook.get_quest("first_dive")), "у данж іще рано")
	await _accept("potion_intro", &"elder")
	await _go(Vector3(-7, 0, 80))
	await _claim("potion_intro", &"alchemist", -1)
	check(Potions.count("heal_1") >= 3, "зілляр дала 3 зілля зцілення (%d)" % Potions.count("heal_1"))
	check(Potions.slot() != "", "зілля стало в комірку (%s)" % Potions.slot())
	check(QuestBook.is_available(QuestBook.get_quest("first_dive")), "тепер відкрито «Тишу під каплицею»")

	# ---------- ескорт Звенислави ----------
	GameState.hero_level = 5
	for id in ["ok_1", "ok_2"]:
		GameState.quests[id] = {"state": "done", "progress": [1, 1], "day": 0}
	GameState.quests_changed.emit()
	await _go(Vector3(-152, 0, -102))
	await _wait(20)
	check(world._npcs.has(&"daughter"), "Звенислава стоїть у лігві")
	await _accept("ok_3", &"daughter")
	await _wait(60)
	check(not world._npcs.has(&"daughter"), "після прийняття стоїть уже не на місці, а в супроводі")
	check(not quest_world._escort.is_empty(), "супровід створено")
	if not quest_world._escort.is_empty():
		var body: Node3D = quest_world._escort.body
		print("QF: Звенислава на ", body.global_position, " мета ", quest_world._escort.goal)
		var goal: Vector3 = quest_world._escort.goal
		# дорога додому — через північну браму міста
		var route: Array = [Vector3(-60, 0, -44), Vector3(0, 0, -34), Vector3(0, 0, -12), goal]
		# підійти й вести: сидіти на пів кроку попереду, хлібні крихти — стежка героя
		world.player.global_position = body.global_position + Vector3(2.0, 0.5, 0)
		await _wait(20)
		check(bool(quest_world._escort.joined), "Звенислава приєдналась")
		# розумне рушення: герой іде зі швидкістю 5 м/с, скільки є фізичних кадрів
		var hero: CharacterBody3D = world.player
		var steps := 0
		var arrived := false
		var max_waves := 0
		var last_report := 0
		while steps < 9000 and not arrived:
			steps += 1
			var here := hero.global_position
			if route.size() > 1 and Vector2(route[0].x - here.x, route[0].z - here.z).length() < 1.5:
				route.pop_front()
			var aim: Vector3 = route[0]
			var to := Vector2(aim.x - here.x, aim.z - here.z)
			var dt := 1.0 / 60.0
			var move := minf(to.length(), 5.0 * dt)
			if to.length() > 0.001:
				var d := to.normalized()
				var nx := here.x + d.x * move
				var nz := here.z + d.y * move
				# якщо Звенислава відстала — зачекати
				var gap := Vector2(nx - quest_world._escort.body.global_position.x, nz - quest_world._escort.body.global_position.z).length()
				if gap < 9.0:
					hero.global_position = Vector3(nx, world.streamer.height_at(nx, nz) + 0.2, nz)
			hero.velocity = Vector3.ZERO
			if "current_hp" in hero and "max_hp" in hero:
				hero.current_hp = hero.max_hp
			await get_tree().physics_frame
			if quest_world._escort.is_empty():
				arrived = QuestBook.state_of("ok_3") == "ready"
				break
			max_waves = maxi(max_waves, (quest_world._escort.waves as Dictionary).size())
			arrived = bool(quest_world._escort.arrived)
			if steps - last_report >= 1200:
				last_report = steps
				print("QF: ескорт: крок ", steps, " герой ", hero.global_position, " Звенислава ", quest_world._escort.body.global_position, " хвиль ", max_waves)
		check(arrived or QuestBook.state_of("ok_3") == "ready", "Звенислава дійшла до Старійшини (кроків %d)" % steps)
		check(max_waves >= 2, "по дорозі були хвилі ворогів (%d)" % max_waves)
	await _wait(20)
	check(QuestBook.state_of("ok_3") == "ready", "ok_3 виконано")
	await _go(Vector3(-9, 0, 22))
	await _claim("ok_3", &"elder", -1)
	check(quest_world._escort.is_empty(), "супровід прибрано після здачі")
	check(QuestBook.available_all(&"elder").any(func(q: Dictionary) -> bool: return String(q.id) == "ok_4"), "Старійшина відправляє до маєтку (ok_4)")

	print("QF: підсумок: ок ", _ok, ", помилок ", _bad, ", секунд ", (Time.get_ticks_msec() - _started) / 1000)
	get_tree().quit(1 if _bad > 0 else 0)
