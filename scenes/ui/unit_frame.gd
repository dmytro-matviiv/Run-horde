class_name UnitFrame
extends Control

## РАМКА ГЕРОЯ, як в Albion: круглий портрет у залізному обідку (кільце досвіду й кружечок рівня),
## пергаментна табличка з іменем і дві тонкі смужки — здоров'я та мана з числами. Витривалість — тонка
## риска під ними, видно лише поки не повна. Займає 204×70 у кутку замість великої панелі.
## Портрет — голова самого персонажа, намальована один раз (і заново після перевдягання).

signal portrait_pressed

const SIZE := Vector2(204, 70)
const CENTER := Vector2(32, 33)
const RADIUS := 31.0
const PLATE := Rect2(52, 3, 138, 19)
const HEALTH := Rect2(52, 24, 150, 16)
const MANA := Rect2(52, 41, 150, 14)
const PORTRAIT_PIXELS := 128

var _title := ""
var _level := 1
var _badge := 0
var _health := 1.0
var _health_max := 1.0
var _mana := 0.0
var _mana_max := 0.0
var _stamina := 1.0
var _stamina_max := 1.0
var _experience := 0.0
var _experience_max := 1.0
var _flash := 0.0
var _viewport: SubViewport
var _portrait: Texture2D
var _boxes := {}

func _init() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)

func _ready() -> void:
	# Дотик по портрету — вікно персонажа.
	var touch := Button.new()
	touch.flat = true
	touch.focus_mode = Control.FOCUS_NONE
	touch.position = CENTER - Vector2.ONE * RADIUS
	touch.size = Vector2.ONE * RADIUS * 2.0
	for state: String in ["normal", "hover", "pressed", "focus"]:
		touch.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	touch.pressed.connect(func() -> void: portrait_pressed.emit())
	add_child(touch)

# --- значення ---

func set_title(text: String) -> void:
	_title = text
	queue_redraw()

## Ім'я малюється кодом (draw_string не перекладає саме) — після зміни мови перемалювати.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()

func set_level(level: int) -> void:
	if level != _level:
		_level = level
		queue_redraw()

## Зелена позначка на портреті (вільні очки талантів); 0 — без неї.
func set_badge(count: int) -> void:
	if count != _badge:
		_badge = count
		queue_redraw()

func set_health(current: float, maximum: float) -> void:
	_health = current
	_health_max = maxf(maximum, 1.0)
	queue_redraw()

func set_mana(current: float, maximum: float) -> void:
	_mana = current
	_mana_max = maximum
	queue_redraw()

func set_stamina(current: float, maximum: float) -> void:
	_stamina = current
	_stamina_max = maxf(maximum, 1.0)
	queue_redraw()

## Спроба без сил — риска блимає червоним.
func flash_stamina() -> void:
	_flash = 0.35
	set_process(true)
	queue_redraw()

func set_experience(current: float, maximum: float) -> void:
	_experience = current
	_experience_max = maxf(maximum, 1.0)
	queue_redraw()

func _process(delta: float) -> void:
	_flash -= delta
	if _flash <= 0.0:
		_flash = 0.0
		set_process(false)
	queue_redraw()

# --- портрет ---

## Голова персонажа крупним планом: один кадр в окремому маленькому вікні.
func refresh_portrait() -> void:
	if GameState.character.is_empty():
		return
	if _viewport == null:
		_viewport = studio(PORTRAIT_PIXELS)
		add_child(_viewport)
	shoot(_viewport)
	_portrait = _viewport.get_texture()
	queue_redraw()

## «Фотостудія» для портрета: окремий маленький світ із камерою й трьома лампами.
static func studio(pixels: int) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(pixels, pixels)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.world_3d = World3D.new()
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	var camera := Camera3D.new()
	camera.name = "Camera"
	camera.fov = 30.0
	viewport.add_child(camera)
	for light: Array in [[Vector3(-30, 35, 0), 1.5, Color.WHITE], [Vector3(-10, -60, 0), 0.7, Color(0.8, 0.85, 1.0)],
			[Vector3(-20, 160, 0), 1.2, Color(1.0, 0.9, 0.75)]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = light[0]
		sun.light_energy = light[1]
		sun.light_color = light[2]
		viewport.add_child(sun)
	return viewport

## Один кадр власного персонажа (як вдягнений зараз). Студія вже має стояти в дереві.
static func shoot(viewport: SubViewport, back: float = 1.0) -> void:
	var old := viewport.get_node_or_null("Hero")
	if old != null:
		viewport.remove_child(old)
		old.queue_free()
	var hero := CharacterBuilder.build(GameState.character.get("look", {}), ItemDb.gear_look())
	hero.name = "Hero"
	viewport.add_child(hero)
	_stand(hero)
	var head := _head_of(hero)
	var camera := viewport.get_node("Camera") as Camera3D
	camera.look_at_from_position(head + Vector3(0.2, 0.08, 0.72) * back, head + Vector3(0.0, 0.04 - (back - 1.0) * 0.18, 0.0))
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

## Спокійна стійка замість «літачка» (руки не лізуть у кадр).
static func _stand(hero: Node3D) -> void:
	var path := "res://assets/animations/character/Idle.res"
	if not ResourceLoader.exists(path):
		return
	var player := AnimationPlayer.new()
	hero.add_child(player)
	player.root_node = player.get_path_to(hero)
	var library := AnimationLibrary.new()
	library.add_animation(&"Idle", load(path) as Animation)
	player.add_animation_library(&"", library)
	player.play(&"Idle")
	player.seek(0.0, true)
	player.pause()

static func _head_of(hero: Node3D) -> Vector3:
	for node: Node in hero.find_children("*", "Skeleton3D", true, false):
		var skeleton := node as Skeleton3D
		var bone := skeleton.find_bone("head")
		if bone < 0:
			bone = skeleton.find_bone("Head")
		if bone >= 0:
			return skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin
	return Vector3(0.0, 1.62, 0.0)

# --- малювання ---

func _draw() -> void:
	var font := UiTheme.font(800)
	# Табличка з іменем заходить під обідок портрета.
	draw_style_box(_box("plate", Color(0.93, 0.86, 0.71, 0.95), Color(0.23, 0.14, 0.08), 6, 2), PLATE)
	_text(font, PLATE, Loc.t(_title), 13, Color(0.27, 0.15, 0.07), 0)
	_bar(font, HEALTH, _health / _health_max, Color(0.76, 0.16, 0.12), "%d / %d" % [ceili(_health), int(_health_max)], 12)
	var under := HEALTH.end.y + 1.0
	if _mana_max > 0.0:
		_bar(font, MANA, _mana / _mana_max, Color(0.09, 0.5, 0.8), "%d / %d" % [int(_mana), int(_mana_max)], 11)
		under = MANA.end.y + 1.0
	if _stamina < _stamina_max - 0.5 or _flash > 0.0:
		var line := Rect2(58.0, under, 134.0, 4.0)
		draw_rect(line, Color(0.08, 0.05, 0.07, 0.9))
		var color := Color(1.0, 0.3, 0.25) if _flash > 0.0 else Color(0.97, 0.8, 0.27)
		var ratio := 1.0 if _flash > 0.0 else clampf(_stamina / _stamina_max, 0.0, 1.0)
		draw_rect(Rect2(line.position + Vector2(1, 1), Vector2((line.size.x - 2.0) * ratio, 2.0)), color)
	# Залізний обідок, портрет і кільце досвіду.
	draw_circle(CENTER, RADIUS + 1.0, Color(0.09, 0.08, 0.11), true, -1.0, true)
	draw_circle(CENTER, RADIUS - 0.5, Color(0.45, 0.45, 0.52), true, -1.0, true)
	draw_circle(CENTER, RADIUS - 2.5, Color(0.16, 0.14, 0.2), true, -1.0, true)
	_portrait_disc(RADIUS - 6.0)
	draw_arc(CENTER, RADIUS - 4.5, 0.0, TAU, 48, Color(0.07, 0.06, 0.09), 3.0, true)
	var earned := clampf(_experience / _experience_max, 0.0, 1.0)
	if earned > 0.0:
		draw_arc(CENTER, RADIUS - 4.5, -PI * 0.5, -PI * 0.5 + TAU * earned, 48, Color(1.0, 0.78, 0.22), 3.0, true)
	var level_at := CENTER + Vector2(0.0, RADIUS - 2.0)
	draw_circle(level_at, 10.5, Color(0.09, 0.08, 0.11), true, -1.0, true)
	draw_arc(level_at, 9.5, 0.0, TAU, 28, Color(1.0, 0.8, 0.32), 1.5, true)
	_text(font, Rect2(level_at - Vector2(11, 8), Vector2(22, 16)), str(_level), 11, Color.WHITE, 0)
	if _badge > 0:
		var at := CENTER + Vector2(RADIUS - 7.0, -RADIUS + 5.0)
		draw_circle(at, 9.0, Color(0.15, 0.6, 0.24), true, -1.0, true)
		_text(font, Rect2(at - Vector2(11, 8), Vector2(22, 16)), "+%d" % _badge, 10, Color.WHITE, 0)

func _portrait_disc(radius: float) -> void:
	if _portrait == null:
		return
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 40:
		var direction := Vector2.from_angle(TAU * i / 40.0)
		points.append(CENTER + direction * radius)
		uvs.append(Vector2(0.5, 0.5) + direction * 0.5)
	draw_colored_polygon(points, Color.WHITE, uvs, _portrait)

func _bar(font: Font, rect: Rect2, ratio: float, fill: Color, text: String, font_size: int) -> void:
	draw_style_box(_box("back", Color(0.09, 0.06, 0.08, 0.92), Color(0.05, 0.03, 0.05), 4, 2), rect)
	var inner := rect.grow(-2.0)
	var width := inner.size.x * clampf(ratio, 0.0, 1.0)
	if width > 0.5:
		draw_rect(Rect2(inner.position, Vector2(width, inner.size.y)), fill)
		draw_rect(Rect2(inner.position, Vector2(width, inner.size.y * 0.4)), Color(1, 1, 1, 0.18))
	_text(font, rect, text, font_size, Color.WHITE, 4)

func _text(font: Font, rect: Rect2, text: String, font_size: int, color: Color, outline: int) -> void:
	var baseline := rect.position.y + (rect.size.y + font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	var at := Vector2(rect.position.x, baseline)
	if outline > 0:
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, outline, Color(0, 0, 0, 0.8))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, color)

func _box(key: String, fill: Color, border: Color, radius: int, width: int) -> StyleBoxFlat:
	if not _boxes.has(key):
		var box := StyleBoxFlat.new()
		box.bg_color = fill
		box.border_color = border
		box.set_border_width_all(width)
		box.set_corner_radius_all(radius)
		_boxes[key] = box
	return _boxes[key]
