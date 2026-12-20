class_name Cinematic
extends CanvasLayer

## Режисерський пульт сюжетних сцен: чорні смуги, своя камера з плавними
## проїздами й тряскою, титри (з голосом, якщо записаний), великі написи,
## затемнення й кнопка «Пропустити».
##
## Сцена пишеться звичайним кодом:
##     cine.begin()
##     cine.shot(звідки, дивимось_на, куди, дивимось_на, 6.0)
##     await cine.say("in_seals")
##     cine.end()
## Після «Пропустити» всі await повертаються одразу — сцена «пролітає» до
## кінця й лишає світ у тому самому стані, що й переглянута.

signal ticked(delta: float)
signal started
signal finished
## Гравець натиснув «Пропустити».
signal skipped

const BAR_HEIGHT := 70.0
const BAR_TIME := 0.45

var camera: Camera3D
var active := false
var skipping := false
var female := false
## Закриті сюжетні сцени (пролог, фінал, спогади) — кадр дешевий, тож у кінокадрі
## роздільність вища. Відкритий світ це не вмикає: там місцевість важка.
var sharp := false

var _top: ColorRect
var _bottom: ColorRect
var _fade: ColorRect
var _sub_box: VBoxContainer
var _speaker: Label
var _text: Label
var _title_box: VBoxContainer
var _title: Label
var _title_sub: Label
var _skip: Button
var _voice: AudioStreamPlayer

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _look_from := Vector3.ZERO
var _look_to := Vector3.ZERO
var _fov_from := 50.0
var _fov_to := 50.0
var _move_time := 1.0
var _move_at := 0.0
var _shake := 0.0
var _shake_left := 0.0
var _shake_time := 0.0
## Короткий «удар» камери: поле зору різко розширюється й повертається, камера
## на мить нахиляється (кут у градусах).
var _punch := 0.0
var _punch_roll := 0.0
var _punch_time := 0.1
var _punch_left := 0.0
var _advance := false
var _reveal := 0.0
var _clock := 0.0
## Номер репліки: стара не ховає нову, якщо та вже почалась.
var _line := 0

func _init() -> void:
	layer = 20

func _exit_tree() -> void:
	PerfSettings.set_cinematic(false)

func setup(world: Node3D) -> void:
	camera = Camera3D.new()
	camera.fov = 50.0
	camera.far = 220.0
	world.add_child(camera)
	_build_overlay()
	visible = true

func _build_overlay() -> void:
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)

	_top = ColorRect.new()
	_top.color = Color.BLACK
	_top.anchor_right = 1.0
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_top)
	_bottom = ColorRect.new()
	_bottom.color = Color.BLACK
	_bottom.anchor_top = 1.0
	_bottom.anchor_right = 1.0
	_bottom.anchor_bottom = 1.0
	_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bottom)
	_set_bars(0.0)

	_sub_box = VBoxContainer.new()
	_sub_box.anchor_left = 0.08
	_sub_box.anchor_right = 0.92
	_sub_box.anchor_top = 1.0
	_sub_box.anchor_bottom = 1.0
	_sub_box.offset_top = -150.0
	_sub_box.offset_bottom = -14.0
	_sub_box.alignment = BoxContainer.ALIGNMENT_END
	_sub_box.add_theme_constant_override("separation", 0)
	_sub_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub_box.visible = false
	add_child(_sub_box)
	_speaker = Label.new()
	_speaker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.hud_text(_speaker, 17, UiTheme.HEADING)
	_sub_box.add_child(_speaker)
	_text = Label.new()
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiTheme.hud_text(_text, 22)
	_sub_box.add_child(_text)

	_title_box = VBoxContainer.new()
	_title_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_box.modulate.a = 0.0
	add_child(_title_box)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.hud_text(_title, 58, UiTheme.GOLD)
	_title_box.add_child(_title)
	_title_sub = Label.new()
	_title_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.hud_text(_title_sub, 22, UiTheme.TEXT)
	_title_box.add_child(_title_sub)

	_skip = Button.new()
	_skip.text = "Пропустити"
	_skip.focus_mode = Control.FOCUS_NONE
	_skip.anchor_left = 1.0
	_skip.anchor_right = 1.0
	_skip.offset_left = -190.0
	_skip.offset_right = -14.0
	_skip.offset_top = 12.0
	_skip.offset_bottom = 58.0
	UiTheme.jelly(_skip, "blue")
	_skip.visible = false
	_skip.pressed.connect(skip)
	add_child(_skip)

	_voice = AudioStreamPlayer.new()
	_voice.bus = &"Master"
	add_child(_voice)

func _set_bars(amount: float) -> void:
	_top.offset_bottom = BAR_HEIGHT * amount
	_bottom.offset_top = -BAR_HEIGHT * amount

# --- початок і кінець ---

## Почати сцену: смуги, своя камера. Камера стартує там, де була ігрова.
func begin(bars_time: float = BAR_TIME) -> void:
	skipping = false
	if active:
		return
	active = true
	# Крупний план обличчя — кадр дешевий, а різкість видно: роздільність вища.
	if sharp:
		PerfSettings.set_cinematic(true)
	var current := camera.get_viewport().get_camera_3d()
	if current != null and current != camera:
		camera.global_transform = current.global_transform
		_from = camera.global_position
		_to = _from
		_look_from = _from - camera.global_basis.z * 10.0
		_look_to = _look_from
		_fov_from = current.fov
		_fov_to = current.fov
		camera.fov = current.fov
	camera.current = true
	_skip.visible = true
	if bars_time <= 0.0:
		_set_bars(1.0)
	else:
		create_tween().tween_method(_set_bars, 0.0, 1.0, bars_time)
	started.emit()

## Кінець сцени: смуги геть, повернення ігрової камери (rig).
func end(rig_camera: Camera3D = null) -> void:
	if not active:
		return
	active = false
	PerfSettings.set_cinematic(false)
	_skip.visible = false
	_sub_box.visible = false
	_voice.stop()
	_title_box.modulate.a = 0.0
	create_tween().tween_method(_set_bars, 1.0, 0.0, BAR_TIME)
	if rig_camera != null:
		rig_camera.current = true
	skipping = false
	finished.emit()

func skip() -> void:
	if not active or skipping:
		return
	skipping = true
	_voice.stop()
	_sub_box.visible = false
	_title_box.modulate.a = 0.0
	skipped.emit()
	ticked.emit(0.0)

# --- камера ---

## Проїзд камери: з точки from (дивиться на look_from) до to (на look_to).
func shot(from: Vector3, look_from: Vector3, to: Vector3, look_to: Vector3, seconds: float,
		fov: float = 50.0, fov_end: float = -1.0) -> void:
	_from = from
	_look_from = look_from
	_to = to
	_look_to = look_to
	_move_time = maxf(seconds, 0.01)
	_move_at = 0.0
	_fov_from = fov
	_fov_to = fov if fov_end < 0.0 else fov_end
	_place_camera()

## Стати в точку без руху.
func cut(at: Vector3, look: Vector3, fov: float = 50.0) -> void:
	shot(at, look, at, look, 0.01, fov)

func shake(strength: float, seconds: float = 0.4) -> void:
	_shake = maxf(strength, _shake if _shake_left > 0.0 else 0.0)
	_shake_left = seconds
	_shake_time = seconds

## Різкий поштовх кадру: fov_kick градусів розширення й нахил roll, що гаснуть за seconds.
func punch(fov_kick: float, seconds: float = 0.35, roll: float = 0.0) -> void:
	_punch = fov_kick
	_punch_roll = roll
	_punch_time = maxf(seconds, 0.05)
	_punch_left = _punch_time

func _place_camera() -> void:
	if camera == null:
		return
	var t := clampf(_move_at / _move_time, 0.0, 1.0)
	var eased := t * t * (3.0 - 2.0 * t)
	var position := _from.lerp(_to, eased)
	var look := _look_from.lerp(_look_to, eased)
	# Ледь помітне «дихання» ручної камери, щоб кадр не був мертвим.
	var sway := Vector3(sin(_clock * 0.9), sin(_clock * 1.3 + 1.0), 0.0) * 0.035
	if _shake_left > 0.0:
		var k := _shake * (_shake_left / maxf(_shake_time, 0.01))
		sway += Vector3(randf_range(-k, k), randf_range(-k, k), randf_range(-k, k))
	camera.global_position = position + sway
	if position.distance_to(look) > 0.05:
		camera.look_at(look + sway * 0.5, Vector3.UP)
	var kick := pow(_punch_left / _punch_time, 2.0) if _punch_left > 0.0 else 0.0
	camera.fov = lerpf(_fov_from, _fov_to, eased) + _punch * kick
	if kick > 0.0 and _punch_roll != 0.0:
		camera.rotate_object_local(Vector3.FORWARD, deg_to_rad(_punch_roll * kick))

# --- голос і текст ---

## Репліка: титри (і записаний голос, якщо є). Гравець може торкнутись,
## щоб перейти далі.
func say(line_id: String, hold: float = -1.0) -> void:
	if skipping:
		return
	var line := StoryLines.text(line_id, female)
	if line == "":
		return
	_speaker.text = StoryLines.speaker_name(line_id)
	_speaker.add_theme_color_override("font_color", StoryLines.speaker_color(line_id))
	_text.text = line
	_text.visible_ratio = 0.0
	_reveal = 0.0
	_sub_box.visible = true
	var length := hold if hold > 0.0 else 1.5 + line.length() * 0.055
	var path := StoryLines.voice_path(line_id, female)
	if ResourceLoader.exists(path):
		_voice.stream = load(path) as AudioStream
		_voice.play()
		length = maxf(length, _voice.stream.get_length() + 0.3)
	_advance = false
	var left := length
	_line += 1
	var mine := _line
	while left > 0.0 and not skipping and mine == _line:
		var delta: float = await ticked
		left -= delta
		if _advance:
			_advance = false
			if _text.visible_ratio < 1.0:
				_reveal = 1.0
				_text.visible_ratio = 1.0
				left = maxf(left, 0.9)
			else:
				break
	if mine == _line:
		_voice.stop()
		_sub_box.visible = false

## Репліка посеред бою: без смуг і зупинок, сама зникне.
func bark(line_id: String) -> void:
	if active:
		return
	var line := StoryLines.text(line_id, female)
	_speaker.text = StoryLines.speaker_name(line_id)
	_speaker.add_theme_color_override("font_color", StoryLines.speaker_color(line_id))
	_text.text = line
	_text.visible_ratio = 1.0
	_sub_box.visible = true
	_sub_box.offset_bottom = -74.0
	_sub_box.offset_top = -190.0
	_bark_left = 1.6 + line.length() * 0.05
	var path := StoryLines.voice_path(line_id, female)
	if ResourceLoader.exists(path):
		_voice.stream = load(path) as AudioStream
		_voice.play()

var _bark_left := 0.0

## Великий напис посеред екрана (назва, ім'я героя).
## big — гігантський напис, що «влітає» ударом (назва гри, ім'я боса).
func title(text: String, sub: String, seconds: float, big: bool = false) -> void:
	if skipping:
		return
	_title.text = text
	_title_sub.text = sub
	_title.add_theme_font_size_override("font_size", 104 if big else 58)
	_title_box.pivot_offset = _title_box.size * 0.5
	_title_box.scale = Vector2.ONE * (1.6 if big else 1.0)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(_title_box, "modulate:a", 1.0, 0.12 if big else 0.35)
	if big:
		tween.tween_property(_title_box, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await wait(seconds)
	tween.kill()
	create_tween().tween_property(_title_box, "modulate:a", 0.0, 0.3)

## Затемнення (alpha 1 — повне) потрібним кольором.
func fade(alpha: float, seconds: float, color: Color = Color.BLACK) -> void:
	var from := _fade.color
	var to := Color(color.r, color.g, color.b, alpha)
	if from.a <= 0.001:
		from = Color(color.r, color.g, color.b, 0.0)
	if skipping or seconds <= 0.0:
		_fade.color = to
		return
	var at := 0.0
	while at < seconds:
		var delta: float = await ticked
		at += delta
		_fade.color = from.lerp(to, clampf(at / seconds, 0.0, 1.0))
		if skipping:
			break
	_fade.color = to

func set_fade(alpha: float, color: Color = Color.BLACK) -> void:
	_fade.color = Color(color.r, color.g, color.b, alpha)

func wait(seconds: float) -> void:
	var left := seconds
	while left > 0.0 and not skipping:
		var delta: float = await ticked
		left -= delta

func _process(delta: float) -> void:
	_clock += delta
	if active:
		_move_at += delta
		_shake_left = maxf(_shake_left - delta, 0.0)
		# Поштовх лічимо за справжнім часом: у сповільненні він не розтягується.
		_punch_left = maxf(_punch_left - delta / maxf(Engine.time_scale, 0.05), 0.0)
		_place_camera()
		if _sub_box.visible and _text.visible_ratio < 1.0:
			_reveal = minf(_reveal + delta * 42.0 / maxf(_text.text.length(), 1.0), 1.0)
			_text.visible_ratio = _reveal
		_sub_box.offset_top = -150.0
		_sub_box.offset_bottom = -14.0
	elif _bark_left > 0.0:
		_bark_left -= delta
		if _bark_left <= 0.0:
			_sub_box.visible = false
	ticked.emit(delta)

## Дотик будь-де під час репліки — далі.
func _input(event: InputEvent) -> void:
	if not active:
		return
	var tap := (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed) \
		or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventKey and (event as InputEventKey).pressed
			and (event as InputEventKey).keycode == KEY_SPACE)
	if tap:
		var at: Vector2 = Vector2.ZERO
		if event is InputEventScreenTouch:
			at = (event as InputEventScreenTouch).position
		elif event is InputEventMouseButton:
			at = (event as InputEventMouseButton).position
		if not _skip.get_global_rect().has_point(at):
			_advance = true
