extends Node

## Таблиця підсумків данжу й іконки без вікна: у кожної зброї, вміння та речі
## є справжня картинка (не заглушка), таблиця з панеллю здобичі вміщується на
## екрані (16:9 і 20:9), рядки шкоди й картки здобичі на місці.
## Запуск: godot_test.sh res://dev_scripts/ui/results_probe.tscn

const DUNGEON := "res://scenes/dungeon/dungeon.tscn"

var _fails := 0

func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("RS: ПОМИЛКА — %s" % what)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await _frames(3)
	Lang.set_language("uk")
	_icons()
	SaveManager.create_character("Пробник", {})
	for base: String in ["hunter_bow", "druid_staff", "guard_sword", "oak_staff", "iron_sword"]:
		await _dungeon_run(base)
	print("RS: помилок %d" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)

func _frames(count: int = 3) -> void:
	for i in count:
		await get_tree().process_frame

func _real(texture: Texture2D) -> bool:
	return texture != null and texture.resource_path != ""

## Кожна річ (зокрема кожна зброя) і кожне вміння мають свою картинку.
func _icons() -> void:
	var weapons := 0
	for base: String in ItemDb.BASES:
		_check(_real(ItemDb.icon_of({"base": base})), "немає іконки речі %s" % base)
		if String(ItemDb.BASES[base].slot) == "weapon":
			weapons += 1
	for id: StringName in Skills3D.SKILLS:
		var skill := Skills3D.create_skill(id)
		var icon := ArtSlots.skill_icon(skill.id)
		if icon == null:
			icon = ArtSlots.combat_icon(skill.icon_kind)
		_check(_real(icon), "немає іконки вміння %s" % id)
	print("RS: речей %d (зброї %d), вмінь %d" % [ItemDb.BASES.size(), weapons, Skills3D.SKILLS.size()])

func _dungeon_run(base: String) -> void:
	var item := ItemDb.roll(base, "rare", 3)
	ItemDb.give(item)
	ItemDb.equip(item.uid)
	GameState.dungeon_level = 0
	GameState.haven.erase("vitals")
	var dungeon: Node = (load(DUNGEON) as PackedScene).instantiate()
	get_tree().root.add_child(dungeon)
	get_tree().current_scene = dungeon
	await _frames(30)
	var player: Node = dungeon.player
	# Шкода: зброя, подвійний удар, перше вміння (для друїда — ще й удари звіра).
	player.damage_by_source = {&"weapon": 1200.0, &"double": 100.0, &"form": 900.0 if base == "druid_staff" else 0.0}
	var skills: Array = player.get_skills()
	if not skills.is_empty():
		player.damage_by_source[skills[0].id] = 700.0
	dungeon.found_items.clear()
	var loot: Array = []
	for i in 7:
		var bases: Array = ItemDb.BASES.keys()
		var found := ItemDb.roll(bases[(i * 17 + base.length()) % bases.size()], ItemDb.RARITIES[i % 5], 4)
		ItemDb.give(found)
		loot.append(found)
	for found: Dictionary in loot:
		dungeon.found_items.append(found)
	for size: Vector2i in [Vector2i(1152, 648), Vector2i(1440, 648)]:
		for victory: bool in [true, false]:
			get_tree().root.size = size
			get_tree().root.content_scale_size = size
			await _frames(3)
			if not victory:
				dungeon.found_items.clear()
			dungeon._results = null
			dungeon._show_results(victory)
			await get_tree().create_timer(3.6, true).timeout
			_inspect(dungeon._results, base, victory, dungeon.found_items.size())
			dungeon._results.queue_free()
			get_tree().paused = false
			await _frames(3)
			if not victory:
				for found: Dictionary in loot:
					dungeon.found_items.append(found)
	get_tree().current_scene = null
	dungeon.queue_free()
	await _frames(5)

func _inspect(results: Node, base: String, victory: bool, expected: int) -> void:
	var view := (results as Control).get_viewport_rect().size
	var tag := "%s %s %dx%d" % [base, "перемога" if victory else "поразка", view.x, view.y]
	var rows: Array = results._data.rows
	_check(rows.size() == 3, "%s: рядків шкоди %d" % [tag, rows.size()])
	var titles: Array = []
	for row: Dictionary in rows:
		_check(_real(row.icon), "%s: заглушка замість іконки «%s»" % [tag, row.title])
		titles.append("%s=%d" % [row.title, int(row.damage)])
	var board: Rect2 = results._panel.get_global_rect()
	var loot: Control = results.get_node("Loot")
	var panel := loot.get_global_rect()
	var screen := Rect2(Vector2.ZERO, view).grow(1.0)
	_check(screen.encloses(board), "%s: табличка виходить за екран %s" % [tag, board])
	_check(screen.encloses(panel), "%s: панель здобичі виходить за екран %s" % [tag, panel])
	_check(panel.position.x >= board.end.x - 1.0, "%s: панель здобичі налазить на табличку" % tag)
	_check(results._loot_cards.size() == expected, "%s: карток %d, а речей %d" % [tag, results._loot_cards.size(), expected])
	for card: Control in results._loot_cards:
		_check(card.get_global_rect().end.x <= panel.end.x + 1.0, "%s: картка ширша за панель" % tag)
	if victory:
		print("RS: %s — %s; карток %d; панель %d×%d" % [tag, ", ".join(titles), results._loot_cards.size(), panel.size.x, panel.size.y])
