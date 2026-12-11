extends Control
class_name QuestPointer

## Стрілка на краю екрана до мети завдання, коли та поза кадром (як в Albion), із відстанню.
## Коли мета в кадрі, стрілки немає: там уже світиться значок у самому світі.

const COLOR := Color(1.0, 0.8, 0.24)
const DARK := Color(0.28, 0.13, 0.02, 0.95)
## Відступи від країв екрана: там рамка героя, кнопки, мінікарта й уміння.
const SIDE := 170.0
const TOP := 150.0
const BOTTOM := 190.0

var _camera: Camera3D
var _hero: Node3D
var _target := Vector3.INF
var _at := Vector2.ZERO
var _direction := Vector2.UP
var _shown := false
var _distance: Label

func setup(camera: Camera3D, hero: Node3D) -> void:
	_camera = camera
	_hero = hero

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_distance = Label.new()
	UiTheme.hud_text(_distance, 18, COLOR)
	_distance.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_distance.add_theme_constant_override("outline_size", 6)
	_distance.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_distance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_distance.size = Vector2(90.0, 24.0)
	_distance.visible = false
	add_child(_distance)

## Вести до точки світу; Vector3.INF — нікуди.
func point_to(target: Vector3) -> void:
	_target = target

func is_showing() -> bool:
	return _shown

func _process(_delta: float) -> void:
	var show := _target != Vector3.INF and _camera != null and _hero != null
	if show:
		var view := get_viewport_rect().size
		var inside := not _camera.is_position_behind(_target) \
			and Rect2(Vector2.ZERO, view).grow(-60.0).has_point(_camera.unproject_position(_target))
		show = not inside
		if show:
			_place(view)
	if show != _shown:
		_shown = show
		_distance.visible = show
		queue_redraw()
	elif show:
		queue_redraw()

func _place(view: Vector2) -> void:
	# Напрямок на екрані — з напрямку по землі відносно камери (годиться й для точок за спиною камери).
	var offset := _target - _hero.global_position
	var basis := _camera.global_basis
	var right := Vector2(basis.x.x, basis.x.z).normalized()
	var forward := Vector2(-basis.z.x, -basis.z.z).normalized()
	var flat := Vector2(offset.x, offset.z)
	_direction = Vector2(flat.dot(right), -flat.dot(forward)).normalized()
	var inner := Rect2(SIDE, TOP, maxf(view.x - SIDE * 2.0, 100.0), maxf(view.y - TOP - BOTTOM, 100.0))
	var half := inner.size * 0.5
	var reach := minf(half.x / maxf(absf(_direction.x), 0.001), half.y / maxf(absf(_direction.y), 0.001))
	_at = inner.get_center() + _direction * reach
	_distance.text = Loc.t("%d м") % int(round(flat.length()))
	_distance.position = _at - _direction * 38.0 - _distance.size * 0.5

func _draw() -> void:
	if not _shown:
		return
	var pulse := 1.0 + 0.12 * sin(Time.get_ticks_msec() * 0.006)
	var side := Vector2(-_direction.y, _direction.x)
	var tip := _at + _direction * 20.0 * pulse
	var points := PackedVector2Array([tip, _at - _direction * 10.0 + side * 16.0 * pulse, _at - _direction * 3.0,
		_at - _direction * 10.0 - side * 16.0 * pulse])
	var outline := PackedVector2Array([points[0], points[1], points[2], points[3], points[0]])
	draw_polyline(outline, DARK, 7.0, true)
	draw_colored_polygon(points, COLOR)
