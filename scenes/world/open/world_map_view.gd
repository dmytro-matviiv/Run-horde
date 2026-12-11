extends Control
class_name WorldMapView

## ВЕЛИКА КАРТА СВІТУ (вікно поверх гри, клавіша M): намальована карта, назви районів і місць, золоті «!» / «?»
## над жителями із завданнями, золоті цілі взятих завдань, портал, стрілка героя. Праворуч — умовні позначки.

signal closed

const SIDE_WIDTH := 270.0
const GOLD := Color(1.0, 0.82, 0.18)
const SILVER := Color(0.8, 0.84, 0.92)
const GOAL := Color(1.0, 0.62, 0.12)
const PORTAL := Color(0.72, 0.52, 1.0)
const DARK := Color(0.2, 0.1, 0.02, 0.95)

var _player: Node3D
var _zone_name := ""
var _side := 480.0
var _canvas: Control
var _marks: Control
var _t := 0.0

func setup(player: Node3D, zone_name: String) -> void:
	_player = player
	_zone_name = zone_name

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

func _ready() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.66)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var view_h := get_viewport_rect().size.y
	_side = clampf(view_h - 176.0, 300.0, 520.0)
	var box_width := _side + SIDE_WIDTH + 130.0
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.panel_box())
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -box_width * 0.5
	panel.offset_right = box_width * 0.5
	panel.offset_top = -(_side + 110.0) * 0.5
	panel.offset_bottom = (_side + 110.0) * 0.5
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	# заголовок і «Закрити»
	var header := HBoxContainer.new()
	column.add_child(header)
	var title := Label.new()
	title.text = "Карта світу — Долина Прихистку"
	UiTheme.hud_text(title, 26, UiTheme.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close := Button.new()
	close.text = "Закрити"
	close.custom_minimum_size = Vector2(140, 42)
	close.add_theme_font_size_override("font_size", 18)
	UiTheme.art_secondary(close)
	close.pressed.connect(close_map)
	header.add_child(close)
	# карта + бокова колонка
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	column.add_child(row)
	_canvas = Control.new()
	_canvas.custom_minimum_size = Vector2(_side, _side)
	_canvas.clip_contents = true
	_canvas.draw.connect(_draw_canvas)
	row.add_child(_canvas)
	_marks = Control.new()
	_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	_canvas.add_child(_marks)
	_add_labels()
	row.add_child(_build_side())
	GameState.quests_changed.connect(_marks.queue_redraw)

func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if event.is_action_pressed("ui_cancel") or (key != null and key.pressed and not key.echo and key.keycode == KEY_M):
		get_viewport().set_input_as_handled()
		close_map()

func close_map() -> void:
	closed.emit()
	queue_free()

func _process(delta: float) -> void:
	_t += delta
	_marks.queue_redraw()

func _px(p: Vector2) -> Vector2:
	return MapData.to_uv(p.x, p.y) * _side

# --- малюнок -------------------------------------------------------------------

func _draw_canvas() -> void:
	var tex := MapData.texture()
	if tex != null:
		_canvas.draw_texture_rect(tex, Rect2(Vector2.ZERO, Vector2(_side, _side)), false)
	_canvas.draw_rect(Rect2(Vector2.ZERO, Vector2(_side, _side)), Color(0.32, 0.2, 0.08, 1.0), false, 3.0)

func _add_labels() -> void:
	var zones: Array = MapData.zone_labels()
	for zone: Dictionary in zones:
		var text := Loc.t(String(zone.name))
		var level := String(zone.lv)
		if level != "":
			text += "\n" + Loc.t("рівні %s") % level
		_place_label(text, zone.pos as Vector2, 15, UiTheme.GOLD)
	for place: Dictionary in MapData.place_labels():
		_place_label(String(place.name), (place.pos as Vector2) + Vector2(0.0, 11.0), 12, Color(1, 0.97, 0.88))

func _place_label(text: String, world_pos: Vector2, font_size: int, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.hud_text(label, font_size, color)
	label.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.0, 0.95))
	label.add_theme_constant_override("outline_size", 7)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(label)
	var extent := label.get_combined_minimum_size()
	label.size = extent
	var at := _px(world_pos) - extent * 0.5
	label.position = Vector2(clampf(at.x, 2.0, _side - extent.x - 2.0), clampf(at.y, 2.0, _side - extent.y - 2.0))
	# позначки малюються поверх підписів
	_canvas.move_child(_marks, _canvas.get_child_count() - 1)

func _draw_marks() -> void:
	var font: Font = UiTheme.font(800)
	# портал у підземелля
	var portal := _px(MapData.portal_pos())
	var pulse := 1.0 + 0.12 * sin(_t * 3.0)
	_marks.draw_arc(portal, 11.0 * pulse, 0.0, TAU, 28, DARK, 5.0)
	_marks.draw_arc(portal, 11.0 * pulse, 0.0, TAU, 28, PORTAL, 3.0)
	for marker: Dictionary in MapData.goal_markers():
		var p := _px(marker.pos as Vector2)
		if marker.has("radius"):
			var size := _px((marker.pos as Vector2) + Vector2(float(marker.radius), 0.0)).x - p.x
			_marks.draw_circle(p, size, Color(1.0, 0.55, 0.08, 0.32))
			_marks.draw_arc(p, size, 0.0, TAU, 48, Color(1.0, 0.55, 0.08, 0.95), 3.0 if bool(marker.get("tracked", false)) else 2.0)
			continue
		var bob := 2.0 * sin(_t * 4.0)
		if bool(marker.get("tracked", false)):
			# за цим завданням веде стрілка — велике кільце навколо
			_marks.draw_arc(p, 19.0 + bob, 0.0, TAU, 32, DARK, 6.0)
			_marks.draw_arc(p, 19.0 + bob, 0.0, TAU, 32, GOAL, 3.0)
		var diamond := PackedVector2Array([p + Vector2(0, -11 + bob), p + Vector2(8, bob), p + Vector2(0, 11 + bob), p + Vector2(-8, bob)])
		_marks.draw_colored_polygon(diamond, GOAL)
		_marks.draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), DARK, 2.0)
	for marker: Dictionary in MapData.npc_markers():
		var p2 := _px(marker.pos as Vector2)
		var kind := String(marker.kind)
		var color := GOLD if kind != "wait" else SILVER
		_marks.draw_circle(p2, 11.0, DARK)
		_marks.draw_circle(p2, 9.2, color)
		_marks.draw_string(font, p2 + Vector2(-6.0, 7.0), "!" if kind == "new" else "?", HORIZONTAL_ALIGNMENT_CENTER, 12.0, 19, Color(0.25, 0.12, 0.0))
	if _player != null:
		var here := _px(Vector2(_player.global_position.x, _player.global_position.z))
		var model: Node3D = _player.get_node_or_null("Model")
		var yaw := model.global_rotation.y if model != null else 0.0
		var angle := atan2(sin(yaw), -cos(yaw))
		var tip := Vector2(0, -13.0).rotated(angle)
		var left := Vector2(-8.0, 9.0).rotated(angle)
		var right := Vector2(8.0, 9.0).rotated(angle)
		var notch := Vector2(0, 4.0).rotated(angle)
		_marks.draw_colored_polygon(PackedVector2Array([here + tip * 1.2, here + left * 1.2, here + notch, here + right * 1.2]), DARK)
		_marks.draw_colored_polygon(PackedVector2Array([here + tip, here + left, here + notch, here + right]), Color(1.0, 0.96, 0.7))

# --- бокова колонка: умовні позначки --------------------------------------------

func _build_side() -> Control:
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(SIDE_WIDTH, _side)
	column.add_theme_constant_override("separation", 10)
	if _zone_name != "":
		var here := Label.new()
		here.text = Loc.t("Ти зараз: %s") % Loc.t(_zone_name)
		here.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UiTheme.hud_text(here, 18, UiTheme.GOLD)
		column.add_child(here)
	var heading := Label.new()
	heading.text = "Позначки"
	UiTheme.hud_text(heading, 20, UiTheme.TEXT)
	column.add_child(heading)
	var entries := [
		["new", "Нове завдання"], ["ready", "Завдання можна здати"], ["wait", "Завдання взято"],
		["goal", "Куди йти за завданням"], ["portal", "Портал у підземелля"], ["hero", "Ти"],
	]
	for entry: Array in entries:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		column.add_child(line)
		var icon := Control.new()
		icon.custom_minimum_size = Vector2(30, 28)
		var kind := String(entry[0])
		icon.draw.connect(func() -> void: _draw_legend_icon(icon, kind))
		line.add_child(icon)
		var text := Label.new()
		text.text = String(entry[1])
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UiTheme.hud_text(text, 16, UiTheme.TEXT_DIM)
		line.add_child(text)
	var tip := Label.new()
	tip.text = "Золотий «!» над головою жителя — є завдання. Натисни M або Esc, щоб закрити карту."
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiTheme.hud_text(tip, 14, UiTheme.TEXT_DIM)
	tip.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	column.add_child(tip)
	return column

func _draw_legend_icon(icon: Control, kind: String) -> void:
	var c := Vector2(15, 14)
	var font: Font = UiTheme.font(800)
	match kind:
		"new", "ready", "wait":
			icon.draw_circle(c, 11.0, DARK)
			icon.draw_circle(c, 9.2, SILVER if kind == "wait" else GOLD)
			icon.draw_string(font, c + Vector2(-6.0, 7.0), "!" if kind == "new" else "?", HORIZONTAL_ALIGNMENT_CENTER, 12.0, 19, Color(0.25, 0.12, 0.0))
		"goal":
			var diamond := PackedVector2Array([c + Vector2(0, -11), c + Vector2(8, 0), c + Vector2(0, 11), c + Vector2(-8, 0)])
			icon.draw_colored_polygon(diamond, GOAL)
			icon.draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), DARK, 2.0)
		"portal":
			icon.draw_arc(c, 10.0, 0.0, TAU, 24, DARK, 5.0)
			icon.draw_arc(c, 10.0, 0.0, TAU, 24, PORTAL, 3.0)
		"hero":
			icon.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -13) * 1.1, c + Vector2(-8, 9) * 1.1, c + Vector2(0, 4), c + Vector2(8, 9) * 1.1]), DARK)
			icon.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -13), c + Vector2(-8, 9), c + Vector2(0, 4), c + Vector2(8, 9)]), Color(1.0, 0.96, 0.7))
