extends Node

## ПЕРШИЙ СПУСК без вікна: здоров'я переходить у данж і назад, поза боєм помалу відновлюється, слід
## зниклого лежить і зараховується, рик Вартового оглушає ненадовго, після боса Третяк вільний,
## табло перемоги з портретом будується.

const ProbeUtil := preload("res://tools/probe_util.gd")

var _ok := 0
var _bad := 0
var _dungeon: Node
var _player: CharacterBody3D

func check(cond: bool, text: String) -> void:
	if cond:
		_ok += 1
		print("DV: ок — ", text)
	else:
		_bad += 1
		print("DV: ПОМИЛКА — ", text)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	PerfSettings.persist_settings = false
	PerfSettings.apply_quality(0, false)
	GameState.dungeon_level = 0
	GameState.character = {"name": "Тест", "look": {}}
	GameState.inventory = []
	GameState.equipped_store = []
	GameState.equipment = {}
	GameState.talents = {}
	GameState.quests = {"first_dive": {"state": "active", "progress": [0, 0], "day": 0}}
	GameState.haven = {"vitals": [0.5, 0.4]}
	_dungeon = (load("res://scenes/dungeon/dungeon.tscn") as PackedScene).instantiate()
	add_child(_dungeon)
	await _wait(3.0)
	_player = _dungeon.get_node("Player")
	var share: float = _player.current_hp / _player.max_hp
	check(absf(share - 0.5) < 0.06, "здоров'я прийшло з міста (%d%%)" % roundi(share * 100.0))
	var before: float = _player.current_hp
	await _wait(5.0)
	var gear: float = _player.get("_regen_per_second")
	check(_player.current_hp > before and _player.current_hp <= before + (gear + 0.5) * 5.0 + 0.3,
		"поза боєм відновлюється помалу (+%.1f за 5 с; своє спорядження +%.1f/с)" % [_player.current_hp - before, gear])
	var trace: Node3D = _dungeon.get("_trace")
	check(trace != null, "лопата Третяка лежить у данжі")
	if trace != null:
		_player.global_position = trace.global_position + Vector3(1.2, 0.2, 0.0)
		await _wait(0.5)
		check(QuestBook.objective_progress("first_dive", 1) >= 1, "слід зараховано")

	# зілля з комірки: лікує, витрачається, далі перезарядка
	Potions.add("heal_1", 2)
	Potions.set_slot("heal_1")
	_player.current_hp = _player.max_hp * 0.4
	var low: float = _player.current_hp
	var problem: String = _player.drink_potion()
	check(problem == "" and _player.current_hp > low + 1.0 and Potions.count("heal_1") == 1,
		"зілля зцілення лікує й витрачається (+%.0f%s)" % [_player.current_hp - low, " " + problem if problem != "" else ""])
	check(String(_player.drink_potion()).begins_with("Ще"), "друге — лише після перезарядки")
	_player.set("_potion_wait", 0.0)
	for brew: String in ["speed_1", "power_1", "stone_1"]:
		Potions.add(brew, 1)
		Potions.set_slot(brew)
		_player.set("_potion_wait", 0.0)
		check(String(_player.drink_potion()) == "", "випито: %s" % Potions.title(brew))
	_dungeon.call("_start_boss_encounter")
	for i in 60:
		if _dungeon.get("_boss") != null and not get_tree().paused:
			break
		await _wait(0.5)
	var boss: Enemy3D = _dungeon.get("_boss")
	check(boss != null, "бос вийшов")
	await _wait(6.0)
	var full: float = _player.max_hp
	_player.max_hp = 50000.0
	_player.current_hp = 50000.0
	print("DV: бос %s, здоров'я %d, шкода %.0f" % [boss.display_name, int(boss.max_hp), boss.damage])
	_player.global_position = boss.global_position + Vector3(0, 0.3, 5.0)
	boss.alert()
	await _wait(1.0)
	var coffins: EnemyAbility = null
	for ability: EnemyAbility in boss.abilities:
		if String(ability.id) == "sarcophagi":
			coffins = ability
	check(coffins != null, "бос уміє кликати з саркофагів")
	if coffins != null:
		_player.end_stun()
		var used: bool = coffins.try_use(5.0)
		check(used and float(_player.get("_knock_left")) > 0.5, "рик оглушує героя")
		await _wait(1.5)
		check(float(_player.get("_knock_left")) <= 0.0, "за секунду герой знову вільний")
		await _wait(6.0)

	GameState.quests["deeper"] = {"state": "active", "progress": [0, 0], "day": 0}
	for i in 30:
		if not boss.is_alive():
			break
		boss.take_damage(boss.max_hp)
		await _wait(0.5)
	check(not boss.is_alive(), "боса переможено")
	await _wait(1.0)
	check(QuestBook.objective_progress("deeper", 1) >= 1, "Третяка знайдено після боса")

	_player.max_hp = full
	_player.current_hp = full * 0.3
	_player.store_vitals()
	var stored: Array = GameState.haven.get("vitals", [1.0, 1.0])
	check(absf(float(stored[0]) - 0.3) < 0.02, "з данжу виходить із тим самим здоров'ям (%d%%)" % roundi(float(stored[0]) * 100.0))
	_dungeon.call("_show_results", true)
	await _wait(1.0)
	check(_dungeon.get("_results") != null, "табло перемоги збудовано")

	print("DV: підсумок: ок ", _ok, ", помилок ", _bad)
	get_tree().paused = false
	get_tree().quit(1 if _bad > 0 else 0)

func _wait(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
		for node in _dungeon.get_node("HUD").get_children():
			if node.has_signal("upgrade_chosen") and not node.is_queued_for_deletion():
				ProbeUtil.press_first_card(node)
				get_tree().paused = false
