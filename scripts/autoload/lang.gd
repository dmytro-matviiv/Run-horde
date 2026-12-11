extends Node

## МОВА гри: українська чи англійська. Вибір гравця зберігається в
## user://lang.cfg; поки не вибирав — за мовою телефона (українська чи
## російська → українська, будь-яка інша → англійська).

signal changed

const PATH := "user://lang.cfg"
const NAMES := {"uk": "Українська", "en": "English"}

var current := "uk"

func _ready() -> void:
	var config := ConfigFile.new()
	if config.load(PATH) == OK:
		current = String(config.get_value("language", "code", current))
	else:
		current = "uk" if OS.get_locale_language() in ["uk", "ru", "be"] else "en"
	if not NAMES.has(current):
		current = "uk"
	TranslationServer.set_locale(current)

func set_language(code: String) -> void:
	if code == current or not NAMES.has(code):
		return
	current = code
	TranslationServer.set_locale(code)
	var config := ConfigFile.new()
	config.set_value("language", "code", code)
	config.save(PATH)
	changed.emit()
