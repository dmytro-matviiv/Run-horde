extends Node

## Усі вікна гри без вікна на екрані: знімок розкладки кожного й перевірка, що вміст панелі
## не вилазить за її внутрішнє поле. -- [WxH] [en]; знімки — D:/RuneHorde_work/tmp/ui_audit/all_*.json
## (останній аргумент en — те саме англійською: написи міряються вже перекладеними)

const UiDump = preload("res://dev_scripts/ui/ui_dump.gd")
const DungeonSelect = preload("res://scenes/ui/dungeon_select.gd")
const OUT := "D:/RuneHorde_work/tmp/ui_audit/"
const SCENES := ["inventory", "forge", "heroes", "weapons", "talent_tree_screen", "shop", "starter_kits",
	"main_menu", "character_select", "character_create", "meta_upgrades", "results",
	"pause_menu", "offline_reward", "revive_prompt", "potion_shop"]

var _size := Vector2i(1152, 648)
var _bad := 0
var _suffix := ""

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var lang_before := Lang.current
	for arg: String in OS.get_cmdline_user_args():
		var parts := arg.split("x")
		if parts.size() == 2:
			_size = Vector2i(int(parts[0]), int(parts[1]))
		elif arg == "en":
			Lang.set_language("en")
			_suffix = "_en"
	SaveManager.create_character("Пробник", {})
	GameState.gold = 125000
	GameState.hero_level = 14
	for base: String in ItemDb.BASES.keys().slice(0, 14):
		ItemDb.give(ItemDb.roll(base, ItemDb.rarity_of_base(base), 5))
	for brew: String in ["heal_1", "heal_2", "mana_1", "speed_1", "stone_1"]:
		Potions.add(brew, 3)
	var taken := 0
	for quest: Dictionary in QuestBook.all_quests():
		if taken < 3:
			QuestBook.accept(String(quest.id))
			taken += 1
	for id: String in SCENES:
		var path := "res://scenes/ui/%s.tscn" % id
		if not ResourceLoader.exists(path):
			continue
		await _shot(id, (load(path) as PackedScene).instantiate())
	var journal := QuestJournal.new()
	await _shot("journal", journal, func() -> void: journal.refresh())
	await _shot("dungeon_select", DungeonSelect.new())
	await _shot("settings", SettingsDialog.new())
	await _shot("achievements", AchievementsDialog.new())
	await _shot("credits", preload("res://scenes/ui/credits.gd").new())
	var talents: Control = (load("res://scenes/ui/talent_tree_screen.tscn") as PackedScene).instantiate()
	await _shot("loadout", talents, func() -> void: talents._open_loadout())
	var bag: Control = (load("res://scenes/ui/inventory.tscn") as PackedScene).instantiate()
	await _shot("item_dialog", bag, func() -> void: bag._show_item(GameState.inventory[0], true))
	var satchel: Control = (load("res://scenes/ui/inventory.tscn") as PackedScene).instantiate()
	await _shot("potion_dialog", satchel, func() -> void: satchel._show_potion("heal_1"))
	var level_up: Control = (load("res://scenes/ui/level_up_choice.tscn") as PackedScene).instantiate()
	await _shot("level_up", level_up, func() -> void:
		var cards: Array = []
		for card: Array in [["damage", "Сильні удари", "+10% шкоди всім атакам"], ["health", "Міцне тіло", "+25 здоров'я"],
				["speed", "Легкий крок", "+8% швидкості бігу й перекату"]]:
			cards.append({"id": StringName(card[0]), "title": card[1], "text": card[2], "level": 2, "max": 5})
		level_up.setup_cards(4, cards))
	print("UIALL: вікон із вадами %d" % _bad)
	Lang.set_language(lang_before)
	get_tree().quit()

func _shot(id: String, screen: Control, open: Callable = Callable()) -> void:
	var vp := SubViewport.new()
	vp.size = _size
	add_child(vp)
	vp.add_child(screen)
	for i in 3:
		await get_tree().process_frame
	if open.is_valid():
		open.call()
	# панелі виїжджають анімацією — чекаємо, доки стануть на місця
	await get_tree().create_timer(1.3).timeout
	for i in 3:
		await get_tree().process_frame
	var dump := UiDump.new()
	dump.dump(screen, Vector2(_size), OUT + "all_%s_%dx%d%s.json" % [id, _size.x, _size.y, _suffix], id)
	var spilled := _spills(screen)
	for line: String in spilled:
		print("UIALL[%s]: %s" % [id, line])
	if not dump.problems.is_empty() or not spilled.is_empty():
		_bad += 1
	vp.queue_free()
	await get_tree().process_frame

## Вузли, що вилазять за внутрішнє поле найближчої панелі (поза прокруткою).
func _spills(root: Node) -> Array:
	var out: Array = []
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children(true):
			stack.append(child)
		if not (node is Control) or not (node as Control).is_visible_in_tree():
			continue
		if not (node is Label or node is Button or node is TextureRect or node is TextureButton):
			continue
		var c := node as Control
		var p := c.get_parent()
		var panel: PanelContainer = null
		while p != null:
			if p is ScrollContainer:
				break
			if p is PanelContainer and (p as PanelContainer).get_theme_stylebox("panel") is StyleBoxTexture:
				var texture: Texture2D = ((p as PanelContainer).get_theme_stylebox("panel") as StyleBoxTexture).texture
				if texture != null and texture.resource_path.contains("panel_"):
					panel = p as PanelContainer
					break
			p = p.get_parent()
		if panel == null:
			continue
		var box := panel.get_theme_stylebox("panel")
		var inner := panel.get_global_rect().grow_individual(-box.get_margin(SIDE_LEFT), -box.get_margin(SIDE_TOP),
			-box.get_margin(SIDE_RIGHT), -box.get_margin(SIDE_BOTTOM))
		var rect := c.get_global_rect()
		var over := maxf(maxf(inner.position.x - rect.position.x, rect.end.x - inner.end.x),
			maxf(inner.position.y - rect.position.y, rect.end.y - inner.end.y))
		if over > 2.0:
			var title := ""
			if node is Label:
				title = (node as Label).text.left(40)
			elif node is Button:
				title = (node as Button).text
			out.append("вилазить на %.0f px: %s «%s»" % [over, node.get_class(), title])
	return out
