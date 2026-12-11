extends Node

## ЗВУКИ без вікна: усі записи читаються, кожна подія, музика й фон грають без помилок,
## карта звуків (прийоми, здібності, зброя, вороги) веде тільки на наявні події.
## Запуск: godot_test.sh res://dev_scripts/world/audio_probe.tscn

const Bank := preload("res://scripts/systems/sound_bank.gd")
const Map := preload("res://scripts/systems/sound_map.gd")

var _fails := 0

func _check(ok: bool, text: String) -> void:
	if not ok:
		_fails += 1
		print("AP: ПОМИЛКА %s" % text)

func _known(event: StringName, from: String) -> void:
	if event != &"" and event != &"cry" and event != &"whirl":
		_check(Bank.COUNTS.has(AudioManager.ALIASES.get(event, event)), "%s: немає події %s" % [from, event])

func _ready() -> void:
	var files := 0
	for event: StringName in Bank.COUNTS:
		for n in int(Bank.COUNTS[event]):
			var path := "res://assets/audio/sfx/%s_%d.wav" % [event, n + 1]
			var stream := load(path) as AudioStreamWAV
			_check(stream != null and stream.get_length() > 0.02, path)
			files += 1
	print("AP: подій %d, записів %d" % [Bank.COUNTS.size(), files])

	for id: String in Map.SKILL:
		_known(Map.skill(StringName(id)), "прийом " + id)
	for id: String in Map.ABILITY:
		_known(Map.ability_cast(StringName(id)), "здібність " + id)
		_known(Map.ability_hit(StringName(id)), "удар здібності " + id)
	for style: String in ["sword", "axe", "cleaver", "daggers", "spear", "bow", "staff", "pistol", "rifle", "claymore", "mace", ""]:
		_known(Map.swing(style), "помах " + style)
		for slot: String in ["helmet", "chest", "legs", "boots", "weapon", "ring", "amulet"]:
			for hero_class: String in ["knight", "tank", "archer", "mage", "druid", "assassin", ""]:
				_known(Map.equip(slot, style, hero_class), "вдягання %s/%s/%s" % [slot, style, hero_class])
	for decor: String in ["crypt", "fungal", "citadel", "graveyard", "forge", "vault", "village", "abyss", "sunken", ""]:
		_known(&"step_" + Map.dungeon_floor(decor), "підлога " + decor)

	for event: StringName in Bank.COUNTS:
		AudioManager.play(event)
	var ear := Node3D.new()
	add_child(ear)
	AudioManager.set_listener(ear)
	for event: StringName in [&"slam", &"explosion", &"boss_step"]:
		AudioManager.play_at(event, Vector3(3, 0, 0))
		AudioManager.play_at(event, Vector3(200, 0, 0))
	AudioManager.play_later(0.05, &"gold")
	for id: StringName in [&"town", &"forest", &"boss", &"dungeon"]:
		AudioManager.play_music(id)
		var player: AudioStreamPlayer = AudioManager.get("_music_player")
		_check(AudioManager.current_music() == id, "музика " + id)
		await get_tree().create_timer(0.1).timeout
	for id: StringName in [&"town", &"forest", &"snow", &"wind", &"cave", &"lava", &"water", &"swamp", &""]:
		AudioManager.set_ambient(id)
		await get_tree().create_timer(0.1).timeout
	# Вимикачі в налаштуваннях: кожен перемикає свою шину й запам'ятовується.
	var settings := SettingsDialog.open(self)
	await get_tree().process_frame
	for music: bool in [true, false]:
		var toggle: Button = settings.get("_music" if music else "_sound")
		var title := "Музика" if music else "Звуки"
		_check(toggle.text == title + ": увімкнено", "напис вимикача: " + toggle.text)
		toggle.pressed.emit()
		_check(toggle.text == title + ": вимкнено", "напис після вимкнення: " + toggle.text)
		var saved := ConfigFile.new()
		saved.load(AudioManager.SETTINGS_PATH)
		_check(saved.get_value("audio", "music" if music else "sound", true) == false, title + ": вибір не збережено")
		if not music:
			_check(AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioManager.SOUND_BUS)), "шину звуків не вимкнено")
		toggle.pressed.emit()
		_check(toggle.text == title + ": увімкнено", "напис після увімкнення: " + toggle.text)
	_check(not AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioManager.SOUND_BUS)), "шину звуків не повернуто")
	settings.close()
	await get_tree().process_frame
	for player: AudioStreamPlayer in AudioManager.find_children("*", "AudioStreamPlayer", true, false):
		_check(player.bus == AudioManager.SOUND_BUS or player.bus == AudioManager.MUSIC_BUS, "програвач не на своїй шині: " + str(player.bus))

	var button := Button.new()
	button.text = "Назад"
	add_child(button)
	await get_tree().process_frame
	button.pressed.emit()
	var tabs := TabBar.new()
	tabs.add_tab("Один")
	add_child(tabs)
	await get_tree().process_frame
	tabs.tab_clicked.emit(0)
	for i in 60:
		await get_tree().process_frame
	print("AP: помилок %d" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)
