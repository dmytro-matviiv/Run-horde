class_name ControlSettings
extends RefCounted

## Налаштування керування: вібрація телефона й чутливість повороту камери.
## Лежать в окремому файлі: settings.cfg переписує PerfSettings, а audio.cfg —
## звук. Нічого не потребує вузла чи автозавантаження: читається при першому
## зверненні й живе в статичних змінних.

const PATH := "user://controls.cfg"
const MIN_SENSITIVITY := 0.4
const MAX_SENSITIVITY := 2.0

static var _loaded := false
static var _vibration := true
static var _camera := 1.0

static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var config := ConfigFile.new()
	if config.load(PATH) != OK:
		return
	_vibration = bool(config.get_value("controls", "vibration", true))
	_camera = clampf(float(config.get_value("controls", "camera", 1.0)), MIN_SENSITIVITY, MAX_SENSITIVITY)

static func save() -> void:
	_load()
	var config := ConfigFile.new()
	config.set_value("controls", "vibration", _vibration)
	config.set_value("controls", "camera", _camera)
	config.save(PATH)

static func vibration_enabled() -> bool:
	_load()
	return _vibration

static func set_vibration(enabled: bool) -> void:
	_load()
	_vibration = enabled
	save()
	if enabled:
		buzz(60, 0.6)

## Множник швидкості повороту камери: 1.0 — як задумано.
static func camera_sensitivity() -> float:
	_load()
	return _camera

## Зберігає не щоразу (повзунок кличе це на кожен кадр перетягування) — save() окремо.
static func set_camera_sensitivity(value: float) -> void:
	_load()
	_camera = clampf(value, MIN_SENSITIVITY, MAX_SENSITIVITY)

## Коротка вібрація телефона: удар по герою, смерть, новий рівень.
## На ПК і в телефонах без вібромотора нічого не робить.
static func buzz(milliseconds: int, strength: float = 0.5) -> void:
	_load()
	if not _vibration or not OS.has_feature("mobile"):
		return
	Input.vibrate_handheld(milliseconds, clampf(strength, 0.05, 1.0))
