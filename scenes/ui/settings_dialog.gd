class_name SettingsDialog
extends OrnateDialog

## НАЛАШТУВАННЯ: графіка, лічильник кадрів, музика, звуки, мова, досягнення,
## автори. Відкривається шестірнею в меню, у відкритому світі, в данжі й з
## паузи. Поки відкрите — гра стоїть на паузі.

const CREDITS_SCRIPT := preload("res://scenes/ui/credits.gd")
const GEAR_ART := "res://assets/ui/kit/btn_settings.png"
const BUTTON_SIZE := Vector2(250, 48)

static var _open: SettingsDialog = null

var _graphics: Button
var _fps: Button
var _music: Button
var _sound: Button
var _languages: Dictionary = {}
var _child: Control          # відкриті поверх досягнення чи автори
var _language := ""
var _was_paused := false
var _quit_on_back := true

static func is_open() -> bool:
	return _open != null and is_instance_valid(_open)

## Кругла золота кнопка-шестірня з арту гри.
static func gear_button(side: float) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(side, side)
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = "Налаштування"
	var tints := {"normal": Color.WHITE, "hover": Color(1.12, 1.12, 1.12), "pressed": Color(0.8, 0.8, 0.8)}
	for state: String in tints:
		var box := StyleBoxTexture.new()
		box.texture = load(GEAR_ART)
		box.modulate_color = tints[state]
		button.add_theme_stylebox_override(state, box)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return button

static func open(host: Node) -> SettingsDialog:
	if is_open():
		return _open
	var dialog := SettingsDialog.new()
	host.add_child(dialog)
	return dialog

func _init() -> void:
	super("Налаштування", null, UiTheme.GOLD, 580.0)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var first := _row()
	_graphics = _button(first, _on_graphics)
	_fps = _button(first, func() -> void:
		PerfSettings.set_show_fps(not PerfSettings.show_fps)
		_refresh())
	var second := _row()
	_music = _button(second, func() -> void:
		AudioManager.set_music_enabled(not AudioManager.is_music_enabled())
		_refresh())
	_sound = _button(second, func() -> void:
		AudioManager.set_sound_enabled(not AudioManager.is_sound_enabled())
		_refresh())
	add_text("Мова", 18)
	var third := _row()
	for code: String in Lang.NAMES:
		var choice := _button(third, func() -> void:
			Lang.set_language(code)
			_refresh())
		# Назви мов пишуться своєю мовою — їх не перекладаємо.
		choice.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		choice.text = Lang.NAMES[code]
		_languages[code] = choice
	var fourth := _row()
	_button(fourth, func() -> void: _show_over(AchievementsDialog.new())).text = "Досягнення"
	_button(fourth, func() -> void: _show_over(CREDITS_SCRIPT.new())).text = "Автори"
	add_button("Закрити", false)

func _ready() -> void:
	_open = self
	_language = Lang.current
	_was_paused = get_tree().paused
	get_tree().paused = true
	_quit_on_back = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false
	_refresh()

func _exit_tree() -> void:
	get_tree().paused = _was_paused
	get_tree().quit_on_go_back = _quit_on_back
	if _open == self:
		_open = null
	# Склеєні в коді написи під вікном перекладуться лише після перемальовування.
	var scene := get_tree().current_scene
	if _language != Lang.current and scene != null and scene.scene_file_path == GameState.MAIN_MENU_SCENE:
		get_tree().reload_current_scene.call_deferred()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

## Системна кнопка "назад" на телефоні — закрити вікно (верхнє).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not is_instance_valid(_child):
		close()

func _show_over(window: Control) -> void:
	window.process_mode = Node.PROCESS_MODE_ALWAYS
	_child = window
	get_parent().add_child(window)

func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	return row

func _button(row: HBoxContainer, on_press: Callable) -> Button:
	var button := Button.new()
	button.custom_minimum_size = BUTTON_SIZE
	button.add_theme_font_size_override("font_size", 17)
	UiTheme.art_secondary(button)
	button.pressed.connect(on_press)
	row.add_child(button)
	return button

## Графіка по колу: Авто -> Низька -> Середня -> Висока -> Авто.
## "Авто" — гра сама підбирає якість під телефон і тримає кадри рівними.
func _on_graphics() -> void:
	if PerfSettings.auto_quality:
		PerfSettings.set_user_choice(PerfSettings.Quality.LOW)
	elif PerfSettings.quality < PerfSettings.Quality.HIGH:
		PerfSettings.set_user_choice(PerfSettings.quality + 1)
	else:
		PerfSettings.set_user_choice(-1)
	_refresh()

func _refresh() -> void:
	var quality := Loc.t(PerfSettings.get_quality_title())
	if PerfSettings.auto_quality:
		_graphics.text = Loc.t("Графіка: Авто (%s)") % quality.to_lower()
	else:
		_graphics.text = Loc.t("Графіка: %s") % quality
	_fps.text = "Лічильник FPS: так" if PerfSettings.show_fps else "Лічильник FPS: ні"
	_music.text = "Музика: увімкнено" if AudioManager.is_music_enabled() else "Музика: вимкнено"
	_sound.text = "Звуки: увімкнено" if AudioManager.is_sound_enabled() else "Звуки: вимкнено"
	for code: String in Lang.NAMES:
		if code == Lang.current:
			UiTheme.art_primary(_languages[code])
		else:
			UiTheme.art_secondary(_languages[code])
