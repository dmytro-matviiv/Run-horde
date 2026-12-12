extends Node

## Кнопка «НАЗАД» телефона без вікна на екрані: у світі й данжі — пауза, вікна закриваються по
## одному, екрани будівель повертають у місто, у головне меню ця кнопка не веде ніколи, а гру
## закриває лише з головного меню (це остання перевірка: гра має вийти сама).
## Запуск: godot_test.sh res://dev_scripts/ui/back_probe.tscn

const MENU := "res://scenes/ui/main_menu.tscn"
const SELECT := "res://scenes/ui/character_select.tscn"
const CREATE := "res://scenes/ui/character_create.tscn"
const SHOP := "res://scenes/ui/shop.tscn"
const WORLD := "res://scenes/world/open/open_world.tscn"
const DUNGEON := "res://scenes/dungeon/dungeon.tscn"
const INVENTORY := "res://scenes/ui/inventory.tscn"
const TALENTS := "res://scenes/ui/talent_tree_screen.tscn"

var _fails := 0

func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("BK: ПОМИЛКА — %s" % what)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await _frames(3)
	_check(not get_tree().quit_on_go_back, "quit_on_go_back має бути вимкнено в project.godot")
	Lang.set_language("uk")
	SaveManager.create_character("Пробник", {})
	ItemDb.give(ItemDb.roll(ItemDb.BASES.keys()[0], "common", 1))
	await _world()
	await _dungeon()
	await _menus()
	await _main_menu()

# --- допоміжне ---

func _frames(count: int = 3) -> void:
	for i in count:
		await get_tree().process_frame

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

## Те саме, що рушій при системній кнопці «назад».
func _back() -> void:
	get_tree().root.go_back_requested.emit()
	await _frames()

func _escape() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = &"ui_cancel"
		event.pressed = pressed
		get_tree().root.push_input(event)
	await _frames()

## Сцена як поточна (щоб переходи між сценами працювали, а перевірка лишалась жива).
func _open_scene(path: String) -> Node:
	_drop_scene()
	await _frames()
	get_tree().paused = false
	var scene: Node = (load(path) as PackedScene).instantiate()
	get_tree().root.add_child(scene)
	get_tree().current_scene = scene
	await _frames(4)
	return scene

func _drop_scene() -> void:
	var old := get_tree().current_scene
	if old != null and old != self:
		old.queue_free()
		get_tree().current_scene = null

func _scene_path() -> String:
	var scene := get_tree().current_scene
	return scene.scene_file_path if scene != null else ""

func _button(root: Node, text: String) -> Button:
	if root == null:
		return null
	for node in root.find_children("*", "Button", true, false):
		if (node as Button).text == text and not node.is_queued_for_deletion():
			return node as Button
	return null

func _press(root: Node, text: String) -> bool:
	var button := _button(root, text)
	if button == null:
		_check(false, "немає кнопки «%s»" % text)
		return false
	button.pressed.emit()
	await _frames()
	return true

func _dialogs(root: Node) -> int:
	return root.find_children("*", "OrnateDialog", true, false).size()

func _gear(root: Node) -> Button:
	for node in root.find_children("*", "Button", true, false):
		if (node as Button).tooltip_text == "Налаштування":
			return node as Button
	return null

# --- відкритий світ ---

func _world() -> void:
	var world: Node = await _open_scene(WORLD)
	await _frames(60)
	await _back()
	_check(world._pause_menu != null and get_tree().paused, "світ: «назад» мала відкрити паузу")
	await _back()
	_check(world._pause_menu == null and not get_tree().paused, "світ: друга «назад» мала зняти паузу")
	_check(get_tree().current_scene == world, "світ: «назад» вивела зі світу")
	await _escape()
	_check(world._pause_menu != null, "світ: Esc мав відкрити паузу")
	await _escape()
	_check(world._pause_menu == null, "світ: другий Esc мав зняти паузу")

	await _back()
	if await _press(world._pause_menu, "Налаштування"):
		_check(SettingsDialog.is_open(), "пауза світу: налаштування не відкрились")
		await _back()
		_check(not SettingsDialog.is_open(), "пауза світу: «назад» не закрила налаштування")
		_check(world._pause_menu != null and get_tree().paused, "пауза світу: «назад» закрила й саму паузу")
	await _back()
	_check(world._pause_menu == null, "пауза світу не закрилась")

	for npc in world._npcs.values():
		if is_instance_valid(npc):
			world._talk(npc)
			await _frames()
			if world._dialog.visible:
				break
	_check(world._dialog.visible, "розмова не відкрилась")
	await _back()
	_check(not world._dialog.visible, "«назад» не закрила розмову")
	_check(world._pause_menu == null and not get_tree().paused, "разом із розмовою відкрилась пауза")

	world._open_journal()
	await _frames()
	_check(is_instance_valid(world._journal), "журнал не відкрився")
	await _back()
	_check(not is_instance_valid(world._journal), "«назад» не закрила журнал")
	_check(world._pause_menu == null, "разом із журналом відкрилась пауза")

	world._open_map()
	await _frames()
	_check(is_instance_valid(world._map_view), "карта не відкрилась")
	await _back()
	_check(not is_instance_valid(world._map_view), "«назад» не закрила карту")
	_check(world._pause_menu == null, "разом із картою відкрилась пауза")

	world._open_dungeon_select()
	await _frames()
	_check(is_instance_valid(world._select), "вибір данжу не відкрився")
	await _back()
	_check(not is_instance_valid(world._select), "«назад» не закрила вибір данжу")
	_check(world._pause_menu == null, "разом із вибором данжу відкрилась пауза")

	# екран будівлі поверх міста: спершу закривається вікно речі, потім сам екран
	world.open_screen(INVENTORY)
	await _wait(1.0)
	_check(world.has_screen(), "спорядження не відкрилось")
	if world.has_screen():
		var bag: Control = world._screen_layer.get_child(0)
		bag._show_item(GameState.inventory[0], true)
		await _frames()
		_check(_dialogs(bag) == 1, "вікно речі не відкрилось")
		await _back()
		_check(_dialogs(bag) == 0 and world.has_screen(), "«назад» мала закрити лише вікно речі")
		await _back()
		await _wait(1.0)
		_check(not world.has_screen(), "«назад» не закрила спорядження")
		_check(world.visible and world.process_mode != Node.PROCESS_MODE_DISABLED, "світ не повернувся після екрана")
		_check(world._pause_menu == null and not get_tree().paused, "разом зі спорядженням відкрилась пауза")
		_check(get_tree().current_scene == world, "спорядження: «назад» вивела зі світу")

	world.open_screen(TALENTS)
	await _wait(1.0)
	if world.has_screen():
		var talents: Control = world._screen_layer.get_child(0)
		talents._open_loadout()
		await _frames()
		_check(talents._loadout_layer != null or _dialogs(talents) == 1, "вибір здібностей не відкрився")
		await _back()
		_check(talents._loadout_layer == null and _dialogs(talents) == 0 and world.has_screen(), "таланти: «назад» мала закрити лише вікно зверху")
		await _escape()
		await _wait(1.0)
		_check(not world.has_screen(), "таланти: Esc не закрив екран")
	else:
		_check(false, "таланти не відкрились")

	# явна кнопка — єдиний шлях у головне меню
	await _back()
	if await _press(world._pause_menu, "До головного меню"):
		_check(_scene_path() == WORLD, "перший натиск «До головного меню» має лише перепитати")
		await _press(world._pause_menu, "Так, вийти в меню")
		await _frames(4)
		_check(_scene_path() == MENU, "кнопка «До головного меню» не відкрила меню (%s)" % _scene_path())
		_check(not get_tree().paused, "після виходу в меню гра лишилась на паузі")

# --- данж ---

func _dungeon() -> void:
	GameState.dungeon_level = 0
	var dungeon: Node = await _open_scene(DUNGEON)
	await _frames(200)
	var waited := 0
	while get_tree().paused and waited < 600:
		for node in dungeon.hud.get_children():
			if node.has_signal("upgrade_chosen"):
				var cards: Array = node.find_children("*", "Button", true, false)
				if not cards.is_empty():
					(cards[0] as Button).pressed.emit()
		await _frames()
		waited += 1
	await _back()
	_check(dungeon._pause_menu != null and get_tree().paused, "данж: «назад» мала відкрити паузу")
	_check(get_tree().current_scene == dungeon, "данж: «назад» вивела з данжу")
	await _back()
	_check(dungeon._pause_menu == null and not get_tree().paused, "данж: друга «назад» мала зняти паузу")

	dungeon._open_skills_menu()
	await _frames()
	_check(dungeon._skills_menu != null, "навички не відкрились")
	await _back()
	_check(dungeon._skills_menu == null and not get_tree().paused, "«назад» мала закрити навички")
	_check(dungeon._pause_menu == null, "разом із навичками відкрилась пауза")

	dungeon._offer_revive()
	await _frames()
	var count := _dialogs(dungeon)
	_check(count == 1, "вікно воскресіння не відкрилось")
	await _back()
	_check(_dialogs(dungeon) == count and get_tree().paused, "«назад» не має закривати вікно воскресіння")
	_check(dungeon._pause_menu == null and get_tree().current_scene == dungeon, "з вікна воскресіння «назад» щось відкрила")

# --- екрани з головного меню ---

func _menus() -> void:
	var select: Node = await _open_scene(SELECT)
	await _back()
	_check(get_tree().current_scene == select, "вибір героя: «назад» не має вести в меню (%s)" % _scene_path())
	await _open_scene(CREATE)
	await _back()
	await _frames(4)
	_check(_scene_path() == SELECT, "створення героя: «назад» мала повернути до вибору героя (%s)" % _scene_path())
	var shop: Node = await _open_scene(SHOP)
	await _back()
	_check(get_tree().current_scene == shop, "крамниця з меню: «назад» не має вести в меню (%s)" % _scene_path())

func _main_menu() -> void:
	GameState.pending_offline_gold = 100
	var menu: Node = await _open_scene(MENU)
	_check(_dialogs(menu) == 1, "вітальний бонус не показався")
	await _back()
	_check(_dialogs(menu) == 1, "«назад» не має забирати чи закривати бонус")
	await _press(menu, "Забрати")

	var gear := _gear(menu)
	_check(gear != null, "у меню немає шестірні")
	if gear != null:
		gear.pressed.emit()
		await _frames()
		_check(SettingsDialog.is_open(), "налаштування не відкрились")
		if await _press(menu, "Досягнення"):
			await _back()
			_check(SettingsDialog.is_open(), "«назад» з досягнень закрила й налаштування")
		if await _press(menu, "Автори"):
			await _back()
			_check(SettingsDialog.is_open(), "«назад» з авторів закрила й налаштування")
		await _back()
		_check(not SettingsDialog.is_open(), "«назад» не закрила налаштування")

	AdsManager.show_rewarded_ad(func() -> void: pass)
	await _frames()
	await _back()
	await _press(AdsManager, "Закрити (без нагороди)")

	_check(get_tree().current_scene == menu, "меню: сцена змінилась")
	print("BK: помилок %d" % _fails)
	print("BK: тепер «назад» у головному меню має закрити гру")
	get_tree().root.go_back_requested.emit()
	await _frames(20)
	print("BK: ПОМИЛКА — «назад» у головному меню не закрила гру")
	get_tree().quit(1)
