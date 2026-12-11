extends Node

## АНГЛІЙСЬКА без вікна: вікна, відкритий світ і данж з мовою en. Кожен напис,
## який гравець побачив би кирилицею, — у звіт (і код виходу 1).
## Запуск: godot_test.sh res://dev_scripts/ui/i18n_probe.tscn

const DungeonSelect = preload("res://scenes/ui/dungeon_select.gd")
const CREDITS = preload("res://scenes/ui/credits.gd")
const SCENES := ["main_menu", "character_select", "character_create", "inventory", "forge", "potion_shop",
	"talent_tree_screen", "starter_kits", "auction", "shop", "weapons", "heroes", "offline_reward",
	"revive_prompt", "pause_menu"]
## Імена, які вводить гравець, не перекладаються.
const HERO_NAME := "Probe"

var _cyr := RegEx.create_from_string("[А-ЯҐЄІЇа-яґєіїё]")
var _leaks := {}
var _checked := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var before := Lang.current
	Lang.set_language("en")
	SaveManager.create_character(HERO_NAME, {})
	GameState.gold = 125000
	GameState.gems = 500
	GameState.hero_level = 14
	for base: String in ItemDb.BASES.keys():
		ItemDb.give(ItemDb.roll(base, ItemDb.rarity_of_base(base), 12))
	for brew: String in ["heal_1", "heal_2", "mana_1", "speed_1", "stone_1"]:
		Potions.add(brew, 3)
	var taken := 0
	for quest: Dictionary in QuestBook.all_quests():
		if taken < 3:
			QuestBook.accept(String(quest.id))
			taken += 1

	for id: String in SCENES:
		await _show(id, (load("res://scenes/ui/%s.tscn" % id) as PackedScene).instantiate())
	await _show("journal", QuestJournal.new(), func(screen: Control) -> void: screen.refresh())
	await _show("dungeon_select", DungeonSelect.new(), func(screen: Control) -> void:
		for index in DungeonLevels.get_level_count():
			screen._index = index
			screen._refresh()
			_scan(screen, "dungeon_select"))
	await _show("talents", _scene("talent_tree_screen"), func(screen: Control) -> void:
		for id: String in screen._buttons:
			screen._show_node(id)
		screen._on_reset()
		screen._open_loadout())
	await _show("items", _scene("inventory"), func(screen: Control) -> void:
		for item: Dictionary in GameState.inventory:
			screen._show_item(item, true)
		screen._show_potion("heal_1"))
	await _show("forge_items", _scene("forge"), func(screen: Control) -> void:
		for base: String in ItemDb.BASES.keys():
			screen._detail_buy(base)
		for item: Dictionary in GameState.inventory.slice(0, 20):
			screen._detail_owned(item))
	await _show("auction_tabs", _scene("auction"), func(screen: Control) -> void:
		AuctionService.tick()
		AuctionService.put_up(String(GameState.inventory[0].uid), 100)
		for tab: String in ["buy", "sell", "mine"]:
			screen._tab = tab
			screen._refresh()
			_scan(screen, "auction_" + tab))
	await _show("settings", SettingsDialog.new())
	await _show("achievements", AchievementsDialog.new())
	await _show("credits", CREDITS.new())
	get_tree().paused = false
	_texts()
	await _world()
	await _dungeon()

	Lang.set_language(before)
	for line: String in _leaks:
		print("I18N: %s" % line)
	print("I18N: перевірено написів %d, кирилицею лишилось %d" % [_checked, _leaks.size()])
	get_tree().quit(1 if not _leaks.is_empty() else 0)

func _scene(id: String) -> Control:
	return (load("res://scenes/ui/%s.tscn" % id) as PackedScene).instantiate()

func _show(id: String, screen: Control, open: Callable = Callable()) -> void:
	add_child(screen)
	for i in 3:
		await get_tree().process_frame
	if open.is_valid():
		open.call(screen)
	for i in 3:
		await get_tree().process_frame
	_scan(self, id)
	for child in get_children():
		child.queue_free()
	get_tree().paused = false
	await get_tree().process_frame

## Тексти, які складаються з даних, — усі підряд (вікна показують лише частину).
func _texts() -> void:
	for quest: Dictionary in QuestBook.all_quests():
		_check(QuestBook.reward_text(quest), "нагорода " + String(quest.id))
	for kind: String in Potions.INFO:
		for tier in range(1, Potions.TIER_NAMES.size() + 1):
			var id := "%s_%d" % [kind, tier]
			_check(Potions.title(id), "зілля")
			_check(Potions.description(id), "зілля")
	for base: String in ItemDb.BASES:
		var item := ItemDb.roll(base, ItemDb.rarity_of_base(base), 12)
		_check(ItemDb.title_of(item), "річ " + base)
	for set_id: String in ItemDb.SETS:
		for need: int in ItemDb.SETS[set_id].bonus:
			_check(ItemDb.describe_effects(ItemDb.SETS[set_id].bonus[need]), "сет " + set_id)

func _world() -> void:
	var world := (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(world)
	for i in 120:
		await get_tree().process_frame
	_scan(world, "world")
	var talked := 0
	for npc in world._npcs.values():
		if is_instance_valid(npc):
			world._talk(npc)
			talked += 1
			for i in 2:
				await get_tree().process_frame
			_scan(world, "talk " + String(npc.id))
	print("I18N: розмов у світі %d" % talked)
	world._open_journal()
	for i in 3:
		await get_tree().process_frame
	_scan(world, "world_journal")
	world._open_map()
	for i in 3:
		await get_tree().process_frame
	_scan(world, "world_map")
	world.queue_free()
	get_tree().paused = false
	for i in 5:
		await get_tree().process_frame

func _dungeon() -> void:
	for index in [0, 3, DungeonLevels.get_level_count() - 1]:
		GameState.dungeon_level = index
		var dungeon := (load("res://scenes/dungeon/dungeon.tscn") as PackedScene).instantiate()
		add_child(dungeon)
		for i in 200:
			await get_tree().process_frame
		_scan(dungeon, "dungeon %d" % index)
		dungeon._open_skills_menu()
		for i in 3:
			await get_tree().process_frame
		_scan(dungeon, "dungeon_skills %d" % index)
		get_tree().paused = false
		dungeon.queue_free()
		for i in 5:
			await get_tree().process_frame

## Усі видимі написи піддерева так, як їх показав би рушій.
func _scan(node: Node, where: String) -> void:
	if node != self:
		for prop: String in ["text", "tooltip_text", "placeholder_text"]:
			var value: Variant = node.get(prop)
			if value is String and not (value as String).is_empty():
				var shown := String(node.atr(value)) if node.can_auto_translate() else String(value)
				_check(shown, where + " " + node.get_class())
		if node is CombatButton:
			_check(Loc.t(node.caption), where + " кнопка")
			_check(Loc.t(node.inner_text), where + " кнопка")
	for child in node.get_children(true):
		_scan(child, where)

func _check(shown: String, where: String) -> void:
	_checked += 1
	# Назви мов пишуться своєю мовою, а імена героїв вводить гравець.
	var rest := shown
	var names := SaveManager.characters().map(func(entry: Dictionary) -> String: return String(entry.get("name", "")))
	names.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	for name: String in names:
		rest = rest.replace(name, "")
	if shown == "Українська" or not _cyr.search(rest):
		return
	var line := "%s: %s" % [where, shown.replace("\n", "\\n").left(160)]
	_leaks[line] = true
