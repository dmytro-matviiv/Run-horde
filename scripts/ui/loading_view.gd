extends Control

## Вигляд екрана завантаження. Усе намальовано кодом, жодної картини, що
## розтягується (стара заставка була вертикальна й на широкому екрані
## мильна): темний фон зі світлими плямами, дві рунічні кола, що повільно
## обертаються, логотип, іскри, смужка й порада з легендою, що змінюються.
## Усе рухається ПОСТІЙНО, навіть коли прогрес стоїть, тож завантаження
## не схоже на зависання.

const RuneBar := preload("res://scripts/ui/rune_bar.gd")
const RuneRing := preload("res://scripts/ui/rune_ring.gd")
const EmberField := preload("res://scripts/ui/ember_field.gd")

## Скільки секунд тримається одна порада і скільки триває її зміна.
const HINT_EVERY := 6.5
const HINT_FADE := 0.4

var bar: RuneBar
var title_label: Label
var hint_label: Label
var logo: TextureRect

var _kind_label: Label
var _status_label: Label
var _dots_label: Label
var _hint_box: Control
var _ring_outer: Control
var _ring_inner: Control
var _glow: Control
var _time := 0.0
var _sequence: Array = []
var _index := 0
var _hint_time := 0.0
var _hint_phase := 0   # 0 — читається, 1 — гасне, 2 — з'являється

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Екран ловить усі дотики: поки він на екрані, гравець не має
	# випадково натиснути щось у сцені під ним.
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()

func _build() -> void:
	var background := ColorRect.new()
	background.color = Color(0.045, 0.03, 0.06)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	# Сцена над смужкою: тут світіння, кола й логотип.
	var stage := Control.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.offset_bottom = -300.0
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)

	_glow = _radial(Color(1.0, 0.72, 0.3, 0.5), Color(0.5, 0.25, 0.7, 0.0), Vector2(0.5, 0.5), Vector2(0.5, 0.0), true)
	_pin_center(_glow, Vector2(760, 520))
	stage.add_child(_glow)

	_ring_outer = _make_ring(0, 340.0)
	stage.add_child(_ring_outer)
	_ring_inner = _make_ring(1, 230.0)
	stage.add_child(_ring_inner)

	if ResourceLoader.exists(UiTheme.LOGO):
		logo = TextureRect.new()
		logo.texture = load(UiTheme.LOGO)
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_pin_center(logo, Vector2(220, 220))
		stage.add_child(logo)

	var embers := EmberField.new()
	embers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(embers)

	# Темні краї: погляд іде до центру й до смужки.
	var vignette := _radial(Color(0, 0, 0, 0.0), Color(0.02, 0.01, 0.03, 0.82), Vector2(0.5, 0.45), Vector2(1.0, 0.45), false)
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(vignette)

	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	column.grow_vertical = Control.GROW_DIRECTION_BEGIN
	column.offset_left = -300.0
	column.offset_right = 300.0
	column.offset_top = -28.0
	column.offset_bottom = -28.0
	column.add_theme_constant_override("separation", 10)
	add_child(column)

	title_label = Label.new()
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 30)
	column.add_child(title_label)
	var ribbon := UiTheme.add_dividers(title_label)
	title_label.add_theme_font_override("font", UiTheme.font(900))
	title_label.add_theme_color_override("font_color", UiTheme.RIBBON_TEXT)
	title_label.add_theme_color_override("font_outline_color", Color(1.0, 0.93, 0.7, 0.85))
	title_label.add_theme_constant_override("outline_size", 3)
	ribbon.custom_minimum_size = Vector2(380, 84)

	bar = RuneBar.new()
	bar.custom_minimum_size = Vector2(0, 30)
	column.add_child(bar)

	var status_row := HBoxContainer.new()
	status_row.alignment = BoxContainer.ALIGNMENT_CENTER
	status_row.add_theme_constant_override("separation", 0)
	status_row.custom_minimum_size = Vector2(0, 44)
	column.add_child(status_row)
	_status_label = Label.new()
	_status_label.add_theme_font_override("font", UiTheme.font(800))
	_status_label.add_theme_font_size_override("font_size", 16)
	_status_label.add_theme_color_override("font_color", Color(UiTheme.RUNE, 0.9))
	status_row.add_child(_status_label)
	_dots_label = Label.new()
	_dots_label.custom_minimum_size = Vector2(26, 0)
	_dots_label.add_theme_font_override("font", UiTheme.font(800))
	_dots_label.add_theme_font_size_override("font_size", 16)
	_dots_label.add_theme_color_override("font_color", Color(UiTheme.RUNE, 0.9))
	status_row.add_child(_dots_label)

	# Порада чи легенда: стала висота, щоб смужка не стрибала від довжини тексту.
	_hint_box = VBoxContainer.new()
	_hint_box.custom_minimum_size = Vector2(0, 92)
	column.add_child(_hint_box)
	_kind_label = Label.new()
	_kind_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_kind_label.add_theme_font_override("font", UiTheme.font(900))
	_kind_label.add_theme_font_size_override("font_size", 14)
	_hint_box.add_child(_kind_label)
	hint_label = Label.new()
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.add_theme_font_size_override("font_size", 18)
	hint_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	_hint_box.add_child(hint_label)

## Радіальна пляма з кольору в колір (без картинок: градієнт малює рушій).
func _radial(inner: Color, outer: Color, from: Vector2, to: Vector2, additive: bool) -> TextureRect:
	var gradient := Gradient.new()
	gradient.set_color(0, inner)
	gradient.set_color(1, outer)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = from
	texture.fill_to = to
	texture.width = 128
	texture.height = 128
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if additive:
		var material := CanvasItemMaterial.new()
		material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		rect.material = material
	return rect

func _make_ring(kind: int, diameter: float) -> Control:
	var ring := RuneRing.new()
	ring.kind = kind
	_pin_center(ring, Vector2(diameter, diameter))
	return ring

## Поставити елемент точно в центр батька. Якорі по центру + симетричні відступи:
## виставляти position = -size/2 НЕ МОЖНА, бо тоді елемент іде в лівий верхній кут.
func _pin_center(node: Control, box: Vector2) -> void:
	node.anchor_left = 0.5
	node.anchor_right = 0.5
	node.anchor_top = 0.5
	node.anchor_bottom = 0.5
	node.offset_left = -box.x * 0.5
	node.offset_right = box.x * 0.5
	node.offset_top = -box.y * 0.5
	node.offset_bottom = box.y * 0.5
	node.pivot_offset = box * 0.5

## Підказки на цей перехід: practical (поради) і lore (легенди) чергуються.
func set_hints(tips: Array, lore: Array) -> void:
	var tip_list := tips.duplicate()
	var lore_list := lore.duplicate()
	tip_list.shuffle()
	lore_list.shuffle()
	_sequence.clear()
	for i in maxi(tip_list.size(), lore_list.size()):
		if i < tip_list.size():
			_sequence.append({"kind": "ПОРАДА", "text": tip_list[i]})
		if i < lore_list.size():
			_sequence.append({"kind": "ЛЕГЕНДА ОРДИ", "text": lore_list[i]})
	_index = 0
	_hint_time = 0.0
	_hint_phase = 0
	_hint_box.modulate.a = 1.0
	_show_current()

func _show_current() -> void:
	if _sequence.is_empty():
		return
	var entry: Dictionary = _sequence[_index % _sequence.size()]
	_kind_label.text = Loc.t(entry.kind)
	_kind_label.add_theme_color_override("font_color", _kind_color(entry.kind))
	hint_label.text = Loc.t(entry.text)

func _kind_color(kind: String) -> Color:
	if kind == "ПОРАДА":
		return UiTheme.GOLD
	return UiTheme.DANGER if kind == "УВАГА" else UiTheme.RUNE

func set_status(base: String, seconds: int = -1, note: String = "") -> void:
	var text := Loc.t(base)
	if seconds >= 0:
		text += "  ·  %d %s" % [seconds, Loc.t("с")]
	if note != "":
		text += "\n" + note
	_status_label.text = text

## Чесне попередження замість порад: обертання зупиняється.
func set_warning(text: String) -> void:
	_sequence = [{"kind": "УВАГА", "text": text}]
	_index = 0
	_hint_phase = 0
	_hint_box.modulate.a = 1.0
	_show_current()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_ring_outer.rotation = _time * 0.1
	_ring_inner.rotation = -_time * 0.16
	_glow.scale = Vector2.ONE * (1.0 + 0.06 * sin(_time * 1.3))
	if logo != null:
		logo.scale = Vector2.ONE * (1.0 + 0.025 * sin(_time * 2.8))
	_dots_label.text = ".".repeat(int(_time * 2.5) % 4)
	_tick_hint(delta)

## Порада гасне, міняється й проявляється знову.
func _tick_hint(delta: float) -> void:
	if _sequence.size() < 2:
		return
	_hint_time += delta
	match _hint_phase:
		0:
			if _hint_time >= HINT_EVERY:
				_hint_phase = 1
				_hint_time = 0.0
		1:
			_hint_box.modulate.a = 1.0 - clampf(_hint_time / HINT_FADE, 0.0, 1.0)
			if _hint_time >= HINT_FADE:
				_index = (_index + 1) % _sequence.size()
				_show_current()
				_hint_phase = 2
				_hint_time = 0.0
		2:
			_hint_box.modulate.a = clampf(_hint_time / HINT_FADE, 0.0, 1.0)
			if _hint_time >= HINT_FADE:
				_hint_phase = 0
				_hint_time = 0.0
