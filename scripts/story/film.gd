class_name Film
extends CanvasLayer

## Відеоролик із гри (кіно прологу): зняте на ПК у високій якості відео Theora (.ogv),
## окремий звук обраної мови (.ogg: музика, ефекти й голос) і список реплік (.json) для субтитрів.
## Файли: res://assets/film/<назва>.ogv, <назва>_en.ogg, <назва>.json.
## Знімає dev_scripts/cutscenes (cut_*.gd) через tmp-скрипти render.py та encode.py.
##
## Використання:  var film := Film.play(self, "intro");  await film.finished

signal finished(skipped: bool)

const DIR := "res://assets/film/"
const ASPECT := 1280.0 / 544.0
## Палітра титульної картки за фільмом: золото (початок), смарагд (Вій), срібло (час спливає).
const CARD_STYLE := {"intro": "gold", "lift": "teal", "fall": "silver"}

var _video: VideoStreamPlayer
var _audio: AudioStreamPlayer
var _lines: Array = []
var _titles: Array = []
var _card: TitleCard
var _film_name := ""
var _shown := -1
var _stage: Control
var _speaker: Label
var _text: Label
var _sub_box: VBoxContainer
var _skip: Button
var _done := false
var _started := false
var _guard := 0.0

## Чи є що показувати (на сервері без екрана чи без файлів — одразу далі).
static func available(film_name: String) -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	return ResourceLoader.exists(DIR + film_name + ".ogv")

static func play(host: Node, film_name: String) -> Film:
	var film := Film.new()
	film.layer = 80
	film.process_mode = Node.PROCESS_MODE_ALWAYS
	host.add_child(film)
	film._begin(film_name)
	return film

func _begin(film_name: String) -> void:
	if not available(film_name):
		_finish.call_deferred(true)
		return
	_film_name = film_name
	var backdrop := ColorRect.new()
	backdrop.color = Color.BLACK
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	_video = VideoStreamPlayer.new()
	_video.stream = load(DIR + film_name + ".ogv") as VideoStream
	_video.expand = true
	_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_video)
	# Голос лише англійський; титри йдуть мовою гри.
	var sound_path := DIR + film_name + "_en.ogg"
	_audio = AudioStreamPlayer.new()
	_audio.bus = &"Master"
	if ResourceLoader.exists(sound_path):
		_audio.stream = load(sound_path) as AudioStream
	add_child(_audio)
	var json_path := DIR + film_name + ".json"
	if FileAccess.file_exists(json_path):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
		if data is Dictionary:
			_lines = (data as Dictionary).get("lines", [])
			_titles = (data as Dictionary).get("titles", [])
	_build_ui()
	get_viewport().size_changed.connect(_fit)
	_fit()
	AudioManager.stop_music(0.4)
	AudioManager.set_ambient(&"")
	_video.finished.connect(_finish.bind(false))
	_video.play()
	if _audio.stream != null:
		_audio.play()
	_started = true

func _build_ui() -> void:
	_sub_box = VBoxContainer.new()
	_sub_box.anchor_left = 0.08
	_sub_box.anchor_right = 0.92
	_sub_box.anchor_top = 1.0
	_sub_box.anchor_bottom = 1.0
	_sub_box.offset_top = -150.0
	_sub_box.offset_bottom = -18.0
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
	_card = TitleCard.new()
	add_child(_card)
	_skip = Button.new()
	_skip.text = Loc.t("Пропустити")
	_skip.focus_mode = Control.FOCUS_NONE
	_skip.anchor_left = 1.0
	_skip.anchor_right = 1.0
	_skip.offset_left = -190.0
	_skip.offset_right = -14.0
	_skip.offset_top = 12.0
	_skip.offset_bottom = 58.0
	UiTheme.jelly(_skip, "blue")
	_skip.pressed.connect(skip)
	add_child(_skip)

## Відео вписується в екран без розтягування (чорні смуги за потреби).
func _fit() -> void:
	var box := get_viewport().get_visible_rect().size
	var size := Vector2(box.x, box.x / ASPECT)
	if size.y > box.y:
		size = Vector2(box.y * ASPECT, box.y)
	_video.position = (box - size) * 0.5
	_video.size = size

func skip() -> void:
	if _done:
		return
	var tween := create_tween()
	tween.tween_property(_audio, "volume_db", -60.0, 0.25)
	tween.tween_callback(_finish.bind(true))

func _unhandled_input(event: InputEvent) -> void:
	if _started and not _done and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		skip()

func _process(delta: float) -> void:
	if _done or not _started:
		return
	var position := _video.stream_position
	# звук підганяється під кадр, якщо розійшлись більш ніж на 0.15 с
	if _audio.stream != null and _audio.playing and position > 0.3:
		var heard := _audio.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
		if absf(heard - position) > 0.12:
			_audio.seek(position)
	_update_subtitles(position)
	_update_titles(position)
	# запобіжник: якщо відео не рушило (немає декодера), не зависаємо
	if position <= 0.0 and not _video.is_playing():
		_guard += delta
		if _guard > 3.0:
			_finish(true)

func _update_subtitles(position: float) -> void:
	var current := -1
	for i in _lines.size():
		var line: Dictionary = _lines[i]
		if position >= float(line["t"]) and position <= float(line["t"]) + float(line["len"]) + 0.25:
			current = i
	if current == _shown:
		return
	_shown = current
	if current < 0:
		_sub_box.visible = false
		return
	var id: String = _lines[current]["id"]
	_speaker.text = StoryLines.speaker_name(id)
	_speaker.add_theme_color_override("font_color", StoryLines.speaker_color(id))
	_text.text = StoryLines.text(id)
	_sub_box.visible = true

## Назва фільму поверх кадру (титульна картка): з'являється, тримається, гасне; мовою гравця.
func _update_titles(position: float) -> void:
	for entry: Dictionary in _titles:
		var start := float(entry["t"])
		var length := float(entry["len"])
		if position < start or position > start + length:
			continue
		var text := Loc.t(String(entry["text"]))
		if _card.text() != text or not _card.visible:
			_card.begin(text, Loc.t(String(entry["sub"])), String(entry.get("style", CARD_STYLE.get(_film_name, "gold"))))
		_card.update(position - start, length)
		return
	if _card.visible:
		_card.finish()

func _finish(skipped: bool) -> void:
	if _done:
		return
	_done = true
	if _video != null:
		_video.stop()
	if _audio != null:
		_audio.stop()
	finished.emit(skipped)
	queue_free()
