extends Node

## НАЛАШТУВАННЯ без вікна на екрані: шестірня в меню, світі, данжі й на паузі; вимикачі музики й
## звуків, графіка, мова (збереження й перезавантаження меню), досягнення, автори, пауза дерева,
## «назад» і Esc. Запуск: godot_test.sh res://dev_scripts/ui/settings_probe.tscn

const MENU := "res://scenes/ui/main_menu.tscn"
const WORLD := "res://scenes/world/open/open_world.tscn"
const DUNGEON := "res://scenes/dungeon/dungeon.tscn"

var _fails := 0
var _lang_events := 0

func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("SET: ПОМИЛКА — %s" % what)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var tree := get_tree()
	var lang_before := Lang.current
	var music_before := AudioManager.is_music_enabled()
	var sound_before := AudioManager.is_sound_enabled()
	var fps_before := PerfSettings.show_fps
	var auto_before := PerfSettings.auto_quality
	var quality_before := PerfSettings.quality
	var quit_before := tree.quit_on_go_back
	Lang.changed.connect(func() -> void: _lang_events += 1)
	SaveManager.create_character("Пробник", {})
	Lang.set_language("uk")

	await _basics(tree, quit_before)
	await _toggles()
	await _language()
	await _children(tree)
	await _paused_host(tree)
	await _main_menu(tree)
	await _achievements()
	await _in_world()
	await _in_dungeon(tree)

	# усе, як було
	tree.paused = false
	tree.quit_on_go_back = quit_before
	AudioManager.set_music_enabled(music_before)
	AudioManager.set_sound_enabled(sound_before)
	PerfSettings.set_show_fps(fps_before)
	PerfSettings.set_user_choice(-1 if auto_before else quality_before)
	Lang.set_language(lang_before)
	print("SET: помилок %d" % _fails)
	tree.quit(1 if _fails > 0 else 0)

# --- допоміжне ---

func _frames(count: int = 2) -> void:
	for i in count:
		await get_tree().process_frame

func _button(root: Node, text: String, prefix: bool = false) -> Button:
	for node in root.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text == text or (prefix and button.text.begins_with(text)):
			return button
	return null

func _gear(root: Node) -> Button:
	for node in root.find_children("*", "Button", true, false):
		if (node as Button).tooltip_text == "Налаштування":
			return node as Button
	return null

func _dialogs(root: Node) -> Array:
	return root.find_children("*", "SettingsDialog", true, false)

## Те саме, що робить рушій при системній кнопці «назад»: усім вузлам дерева.
func _back() -> void:
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)

func _escape() -> void:
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	get_viewport().push_input(cancel)

# --- перевірки ---

func _basics(tree: SceneTree, quit_before: bool) -> void:
	var dialog := SettingsDialog.open(self)
	await _frames()
	_check(SettingsDialog.is_open(), "вікно не відкрилось")
	_check(SettingsDialog.open(self) == dialog, "повторне відкриття мало повернути те саме вікно")
	_check(_dialogs(self).size() == 1, "має бути одне вікно, а їх %d" % _dialogs(self).size())
	_check(tree.paused, "гра не стала на паузу")
	_check(not tree.quit_on_go_back, "«назад» не має закривати гру, поки вікно відкрите")
	for text: String in ["Графіка: ", "Лічильник FPS: ", "Музика: ", "Звуки: "]:
		_check(_button(dialog, text, true) != null, "немає кнопки «%s»" % text)
	for text: String in ["Українська", "English", "Досягнення", "Автори", "Закрити"]:
		_check(_button(dialog, text) != null, "немає кнопки «%s»" % text)
	var close := _button(dialog, "Закрити")
	close.pressed.emit()
	await _frames()
	_check(not SettingsDialog.is_open(), "«Закрити» не закрила вікно")
	_check(not tree.paused, "пауза не знялась")
	_check(tree.quit_on_go_back == quit_before, "прапорець «назад» не повернувся")

func _toggles() -> void:
	var dialog := SettingsDialog.open(self)
	await _frames()
	for music: bool in [true, false]:
		var title := "Музика" if music else "Звуки"
		var press := _button(dialog, title + ": увімкнено")
		_check(press != null, "%s: немає кнопки «увімкнено»" % title)
		if press == null:
			continue
		press.pressed.emit()
		_check(_button(dialog, title + ": вимкнено") != null, "%s: напис не змінився" % title)
		var on := AudioManager.is_music_enabled() if music else AudioManager.is_sound_enabled()
		_check(not on, "%s: не вимкнулось" % title)
		var saved := ConfigFile.new()
		saved.load(AudioManager.SETTINGS_PATH)
		_check(saved.get_value("audio", "music" if music else "sound", true) == false, "%s: вибір не збережено" % title)
		if not music:
			_check(AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioManager.SOUND_BUS)), "шину звуків не вимкнено")
		_button(dialog, title + ": вимкнено").pressed.emit()
		_check(_button(dialog, title + ": увімкнено") != null, "%s: напис не повернувся" % title)
	_check(not AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioManager.SOUND_BUS)), "шину звуків не повернуто")

	# графіка по колу: Авто -> Низька -> Середня -> Висока -> Авто
	var seen: Array = []
	var start := "%s%d" % ["A" if PerfSettings.auto_quality else "Q", PerfSettings.quality]
	for i in 4:
		_button(dialog, "Графіка: ", true).pressed.emit()
		seen.append("%s%d" % ["A" if PerfSettings.auto_quality else "Q", PerfSettings.quality])
	# в «Авто» рівень підбирає сама гра, тож порівнюємо лише «авто чи ручний»
	_check(seen[3][0] == start[0], "графіка: коло з чотирьох натисків не замкнулось %s -> %s" % [start, str(seen)])
	_check(seen.filter(func(s: String) -> bool: return s.begins_with("A")).size() == 1, "графіка: «Авто» має бути раз на коло %s" % str(seen))
	_check(seen.filter(func(s: String) -> bool: return s.begins_with("Q")).size() == 3, "графіка: три ручні рівні %s" % str(seen))
	var fps := PerfSettings.show_fps
	_button(dialog, "Лічильник FPS: ", true).pressed.emit()
	_check(PerfSettings.show_fps != fps, "FPS не перемкнувся")
	_button(dialog, "Лічильник FPS: ", true).pressed.emit()
	_check(PerfSettings.show_fps == fps, "FPS не повернувся")
	dialog.close()
	await _frames()

func _language() -> void:
	var dialog := SettingsDialog.open(self)
	await _frames()
	var events := _lang_events
	_check(Lang.current == "uk", "мова на початку має бути українська")
	_check(TranslationServer.translate("Закрити") == "Закрити", "українська: слово «Закрити» не має змінюватись")
	_button(dialog, "English").pressed.emit()
	await _frames()
	_check(Lang.current == "en", "після вибору English мова %s" % Lang.current)
	_check(TranslationServer.get_locale().begins_with("en"), "рушій на мові %s" % TranslationServer.get_locale())
	_check(TranslationServer.translate("Закрити") == "Close", "переклад «Закрити» -> %s" % TranslationServer.translate("Закрити"))
	_check(Loc.english(), "Loc.english() має бути істиною")
	_check(Loc.t("Графіка: %s") % "Low" == "Graphics: Low", "переклад із форматом: %s" % (Loc.t("Графіка: %s") % "Low"))
	_check(_lang_events == events + 1, "сигнал зміни мови не прийшов (%d)" % (_lang_events - events))
	var config := ConfigFile.new()
	_check(config.load(Lang.PATH) == OK and config.get_value("language", "code", "") == "en", "вибір мови не збережено")
	# повторний вибір тієї ж мови нічого не робить
	_button(dialog, "English").pressed.emit()
	_check(_lang_events == events + 1, "повторний вибір не має слати сигнал")
	var shown := String(dialog._graphics.atr(dialog._graphics.text))
	_check(shown.begins_with("Graphics"), "кнопка графіки не переклалась: %s" % shown)
	_button(dialog, "Українська").pressed.emit()
	await _frames()
	_check(Lang.current == "uk", "назад на українську не вийшло")
	_check(TranslationServer.translate("Закрити") == "Закрити", "українська після англійської зламалась")
	dialog.close()
	await _frames()

func _children(tree: SceneTree) -> void:
	var dialog := SettingsDialog.open(self)
	await _frames()
	_button(dialog, "Досягнення").pressed.emit()
	await _frames()
	_check(is_instance_valid(dialog._child) and dialog._child is AchievementsDialog, "досягнення не відкрились")
	_back()
	await _frames()
	_check(not is_instance_valid(dialog._child), "«назад» не закрила досягнення")
	_check(SettingsDialog.is_open(), "«назад» закрила й налаштування разом із досягненнями")
	_check(not tree.quit_on_go_back, "прапорець «назад» злетів, поки налаштування відкриті")
	_button(dialog, "Автори").pressed.emit()
	await _frames()
	_check(is_instance_valid(dialog._child), "автори не відкрились")
	_escape()
	await _frames()
	_check(not is_instance_valid(dialog._child), "Esc не закрив авторів")
	_check(SettingsDialog.is_open(), "Esc закрив і налаштування разом з авторами")
	_escape()
	await _frames()
	_check(not SettingsDialog.is_open(), "Esc не закрив налаштування")
	dialog = SettingsDialog.open(self)
	await _frames()
	_back()
	await _frames()
	_check(not SettingsDialog.is_open(), "«назад» не закрила налаштування")
	_check(not tree.paused, "після «назад» гра лишилась на паузі")

## Налаштування з паузи: після закриття гра лишається на паузі, як була.
func _paused_host(tree: SceneTree) -> void:
	tree.paused = true
	var dialog := SettingsDialog.open(self)
	await _frames()
	dialog.close()
	await _frames()
	_check(tree.paused, "вікно, відкрите з паузи, зняло паузу")
	tree.paused = false

func _main_menu(tree: SceneTree) -> void:
	var menu := (load(MENU) as PackedScene).instantiate()
	tree.root.add_child(menu)
	tree.current_scene = menu
	await _frames(4)
	var gear := _gear(menu)
	_check(gear != null, "у меню немає шестірні")
	if gear == null:
		return
	gear.pressed.emit()
	await _frames()
	var dialogs := _dialogs(menu)
	_check(dialogs.size() == 1, "шестірня меню не відкрила налаштування")
	if dialogs.is_empty():
		return
	var dialog: SettingsDialog = dialogs[0]
	# те саме, що в меню було: вибір мови перемальовує склеєні написи — меню відкривається заново
	_button(dialog, "English").pressed.emit()
	dialog.close()
	await _frames(4)
	_check(not is_instance_valid(menu), "меню не перезавантажилось після зміни мови")
	var fresh := tree.current_scene
	_check(fresh != null and fresh.scene_file_path == MENU, "після зміни мови має бути знову меню")
	Lang.set_language("uk")
	if fresh != null and fresh.scene_file_path == MENU:
		fresh.queue_free()
		tree.current_scene = null
	await _frames(3)
	# без зміни мови меню не перезавантажується
	var again := (load(MENU) as PackedScene).instantiate()
	tree.root.add_child(again)
	tree.current_scene = again
	await _frames(3)
	_gear(again).pressed.emit()
	await _frames()
	_dialogs(again)[0].close()
	await _frames(3)
	_check(is_instance_valid(again) and tree.current_scene == again, "меню перезавантажилось без зміни мови")
	again.queue_free()
	tree.current_scene = null
	await _frames(3)

func _achievements() -> void:
	GameState.stats = {}
	GameState.achievements = {}
	Achievements.sync(true)
	var base := Achievements.done_count()
	Achievements.count("kills", 1)
	_check(Achievements.is_done("first_blood"), "«Перша кров» не здобута")
	_check(not Achievements.is_done("hunter"), "«Мисливець» здобутий зарано")
	_check(Achievements.done_count() == base + 1, "лічильник здобутих: %d, а мало бути %d" % [Achievements.done_count(), base + 1])
	await _frames()
	var toast: CanvasLayer = Achievements.get("_toast")
	_check(toast != null, "табличка досягнення не з'явилась")
	if toast != null:
		for node in toast.find_children("*", "Control", true, false):
			_check((node as Control).mouse_filter == Control.MOUSE_FILTER_IGNORE, "табличка ловить дотики: %s" % node.get_class())
	Achievements.count("kills", 249)
	_check(Achievements.is_done("hunter"), "«Мисливець» не здобутий на 250 перемогах")
	# збереження: у списку персонажів поруч із гемами
	SaveManager.save_game()
	var file := FileAccess.open(SaveManager.ROSTER_PATH, FileAccess.READ)
	var saved: Dictionary = JSON.parse_string(file.get_as_text())
	var account: Dictionary = saved.get("account", {})
	_check((account.get("achievements", {}) as Dictionary).has("hunter"), "здобуте не збереглось")
	_check(int((account.get("stats", {}) as Dictionary).get("kills", 0)) == 250, "лічильники не збереглись")
	# вікно показує всі досягнення, а здобуті позначає
	var dialog := AchievementsDialog.new()
	add_child(dialog)
	await _frames()
	var cards := dialog.find_children("*", "PanelContainer", true, false).filter(func(n: Node) -> bool: return n.get_parent() is VBoxContainer and n.get_parent().get_parent() is ScrollContainer)
	_check(cards.size() == Achievements.LIST.size(), "карток %d, а досягнень %d" % [cards.size(), Achievements.LIST.size()])
	var gold_cards := 0
	for card in cards:
		var box := (card as PanelContainer).get_theme_stylebox("panel") as StyleBoxFlat
		if box != null and box.border_color == UiTheme.GOLD:
			gold_cards += 1
	_check(gold_cards == Achievements.done_count(), "золотих карток %d, а здобутих %d" % [gold_cards, Achievements.done_count()])
	dialog.close()
	# дві таблички одна за одною — по ~3,5 с
	var waited := 0.0
	while Achievements.get("_toast") != null and waited < 9.0:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
	_check(Achievements.get("_toast") == null, "табличка не зникла за %.1f с" % waited)
	# чужий персонаж: те, що вже здобуте, не лишається «незабраним»
	GameState.achievements = {}
	GameState.stats = {}
	Achievements.sync(true)

func _in_world() -> void:
	var world := (load(WORLD) as PackedScene).instantiate()
	add_child(world)
	await _frames(90)
	var gear := _gear(world)
	_check(gear != null, "у світі немає шестірні")
	if gear != null:
		gear.pressed.emit()
		await _frames()
		var dialogs := _dialogs(world)
		_check(dialogs.size() == 1, "шестірня світу не відкрила налаштування")
		if not dialogs.is_empty():
			_check(dialogs[0].get_parent() is CanvasLayer, "у світі вікно має лежати на шарі інтерфейсу, а лежить у %s" % dialogs[0].get_parent().get_class())
			_check(get_tree().paused, "світ не став на паузу")
			_back()
			await _frames()
			_check(not SettingsDialog.is_open(), "у світі «назад» не закрила налаштування")
			_check(not get_tree().paused, "після закриття світ лишився на паузі")
	world.queue_free()
	get_tree().paused = false
	await _frames(5)

func _in_dungeon(tree: SceneTree) -> void:
	GameState.dungeon_level = 0
	var dungeon := (load(DUNGEON) as PackedScene).instantiate()
	add_child(dungeon)
	await _frames(200)
	var waited := 0
	while (tree.paused or dungeon.get("_run_over")) and waited < 600:
		# герой міг устигнути підвищитись — вікно вибору здібності ставить гру на паузу
		for node in dungeon.hud.get_children():
			if node.has_signal("upgrade_chosen"):
				var cards: Array = node.find_children("*", "Button", true, false)
				if not cards.is_empty():
					(cards[0] as Button).pressed.emit()
		await _frames()
		waited += 1
	print("SET: данж готовий після %d кадрів очікування; пауза %s, кінець %s, підсумки %s, меню %s" % [waited, tree.paused, dungeon.get("_run_over"), dungeon.get("_results"), dungeon.get("_pause_menu")])
	if tree.paused:
		print("SET: шар інтерфейсу: %s" % str(dungeon.hud.get_children().map(func(n: Node) -> String: return "%s:%s" % [n.get_class(), n.get_script().resource_path.get_file() if n.get_script() != null else ""])))
		print("SET: герой: здоров'я %s, живий %s; ворогів %d" % [dungeon.player.current_hp, dungeon.player.is_alive() if dungeon.player.has_method("is_alive") else "?", get_tree().get_nodes_in_group("enemies").size()])
	var gear := _gear(dungeon)
	_check(gear != null, "у данжі немає шестірні")
	if gear != null:
		gear.pressed.emit()
		await _frames()
		_check(_dialogs(dungeon).size() == 1, "шестірня данжу не відкрила налаштування")
		_check(tree.paused, "данж не став на паузу")
		_back()
		await _frames()
		_check(not SettingsDialog.is_open(), "у данжі «назад» не закрила налаштування")
		_check(not tree.paused, "після закриття данж лишився на паузі")
		_check(dungeon._pause_menu == null, "«назад» у налаштуваннях відкрила ще й паузу")
	# з меню паузи
	dungeon._open_pause()
	await _frames()
	var settings := _button(dungeon._pause_menu, "Налаштування") if dungeon._pause_menu != null else null
	_check(settings != null, "у меню паузи немає кнопки «Налаштування»")
	if settings != null:
		settings.pressed.emit()
		await _frames()
		_check(SettingsDialog.is_open(), "кнопка паузи не відкрила налаштування")
		_back()
		await _frames()
		_check(not SettingsDialog.is_open(), "з паузи: «назад» не закрила налаштування")
		_check(dungeon._pause_menu != null, "з паузи: «назад» закрила й саму паузу")
		_check(tree.paused, "з паузи: гра має лишитись на паузі")
		_back()
		await _frames()
		_check(dungeon._pause_menu == null and not tree.paused, "друга «назад» мала зняти паузу")
	dungeon.queue_free()
	tree.paused = false
	await _frames(5)
