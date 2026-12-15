class_name SettingsDialog
extends OrnateDialog

## НАЛАШТУВАННЯ: графіка, лічильник кадрів, повзунки музики, звуків і чутливості
## камери, вібрація, мова, досягнення, автори. Відкривається шестірнею в меню, у відкритому світі, в данжі й з
## паузи. Поки відкрите — гра стоїть на паузі.

const CREDITS_SCRIPT := preload("res://scenes/ui/credits.gd")
const GEAR_ART := "res://assets/ui/kit/btn_settings.png"
const BUTTON_SIZE := Vector2(250, 48)

static var _open: SettingsDialog = null

var _graphics: Button
var _fps: Button
var _vibration: Button
var _knobs: Dictionary = {}
var _languages: Dictionary = {}
var _child: Control          # відкриті поверх досягнення чи автори
var _language := ""
var _was_paused := false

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
	_slider("Музика", 0.0, 100.0, AudioManager.get_music_volume() * 100.0,
		func(value: float) -> void: AudioManager.set_music_volume(value / 100.0),
		AudioManager.save_settings)
	_slider("Звуки", 0.0, 100.0, AudioManager.get_sound_volume() * 100.0,
		func(value: float) -> void: AudioManager.set_sound_volume(value / 100.0),
		func() -> void:
			AudioManager.save_settings()
			AudioManager.play(&"ui_click"))
	_slider("Чутливість камери", ControlSettings.MIN_SENSITIVITY * 100.0, ControlSettings.MAX_SENSITIVITY * 100.0,
		ControlSettings.camera_sensitivity() * 100.0,
		func(value: float) -> void: ControlSettings.set_camera_sensitivity(value / 100.0),
		ControlSettings.save)
	_vibration = _button(_row(), func() -> void:
		ControlSettings.set_vibration(not ControlSettings.vibration_enabled())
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
	_refresh()

func _exit_tree() -> void:
	get_tree().paused = _was_paused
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

## Рядок «назва — повзунок — відсотки». Під час перетягування змінює значення
## (on_change), а коли палець відпущено — зберігає (on_done).
func _slider(title: String, low: float, high: float, value: float, on_change: Callable, on_done: Callable) -> void:
	var row := _row()
	row.add_theme_constant_override("separation", 14)
	var name_label := Label.new()
	name_label.text = title
	name_label.custom_minimum_size = Vector2(170, 0)
	name_label.add_theme_font_size_override("font_size", 17)
	name_label.add_theme_color_override("font_color", UiTheme.TEXT)
	row.add_child(name_label)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = 5.0
	slider.custom_minimum_size = Vector2(250, 40)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	_style_slider(slider)
	slider.set_value_no_signal(value)
	row.add_child(slider)
	var percent := Label.new()
	percent.custom_minimum_size = Vector2(56, 0)
	percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	percent.add_theme_font_size_override("font_size", 17)
	percent.add_theme_color_override("font_color", UiTheme.GOLD)
	percent.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	percent.text = "%d%%" % int(round(value))
	row.add_child(percent)
	slider.value_changed.connect(func(new_value: float) -> void:
		percent.text = "%d%%" % int(round(new_value))
		on_change.call(new_value))
	slider.drag_ended.connect(func(_changed: bool) -> void: on_done.call())

## Золотий повзунок у стилі гри: темна доріжка з золотою облямівкою, кругла ручка.
func _style_slider(slider: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = UiTheme.BG_DARK
	track.border_color = UiTheme.ACCENT_DARK
	track.set_border_width_all(2)
	track.set_corner_radius_all(8)
	track.set_content_margin_all(6.0)
	var fill := StyleBoxFlat.new()
	fill.bg_color = UiTheme.ACCENT
	fill.set_corner_radius_all(8)
	fill.set_content_margin_all(6.0)
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	slider.add_theme_icon_override("grabber", _knob(UiTheme.GOLD))
	slider.add_theme_icon_override("grabber_highlight", _knob(Color.WHITE))
	slider.add_theme_icon_override("grabber_disabled", _knob(UiTheme.TEXT_DIM))

## Кругла ручка повзунка (малюється один раз на колір).
func _knob(color: Color) -> Texture2D:
	var key := color.to_html()
	if _knobs.has(key):
		return _knobs[key]
	var size := 34
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var middle := (size - 1) * 0.5
	for y in size:
		for x in size:
			var distance := Vector2(x - middle, y - middle).length()
			var shade := Color(0, 0, 0, 0)
			if distance <= 16.5:
				shade = UiTheme.OUTLINE
			if distance <= 13.5:
				shade = color.darkened(0.12 + 0.15 * clampf((distance - 6.0) / 8.0, 0.0, 1.0))
			if distance > 15.5:
				shade.a = clampf(16.5 - distance, 0.0, 1.0) * shade.a
			image.set_pixel(x, y, shade)
	var texture := ImageTexture.create_from_image(image)
	_knobs[key] = texture
	return texture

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
	_vibration.text = "Вібрація: так" if ControlSettings.vibration_enabled() else "Вібрація: ні"
	for code: String in Lang.NAMES:
		if code == Lang.current:
			UiTheme.art_primary(_languages[code])
		else:
			UiTheme.art_secondary(_languages[code])
