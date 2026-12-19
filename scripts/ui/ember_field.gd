extends Control

## Іскри, що пливуть угору, для заставок. Один вузол, кілька десятків кіл:
## дешево навіть на слабкому телефоні.

const COUNT := 38

var _x := PackedFloat32Array()
var _y := PackedFloat32Array()
var _speed := PackedFloat32Array()
var _size := PackedFloat32Array()
var _phase := PackedFloat32Array()
var _teal := PackedByteArray()
var _time := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in COUNT:
		_x.append(randf())
		_y.append(randf())
		_speed.append(randf_range(0.04, 0.12))
		_size.append(randf_range(1.4, 3.6))
		_phase.append(randf() * TAU)
		_teal.append(1 if randf() < 0.28 else 0)

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	for i in COUNT:
		_y[i] -= _speed[i] * delta
		if _y[i] < -0.05:
			_y[i] = 1.05
			_x[i] = randf()
	queue_redraw()

func _draw() -> void:
	for i in COUNT:
		var fade := clampf(_y[i] * 3.0, 0.0, 1.0) * clampf((1.0 - _y[i]) * 6.0, 0.0, 1.0)
		var flicker := 0.65 + 0.35 * sin(_time * 3.0 + _phase[i])
		var base := UiTheme.RUNE if _teal[i] == 1 else Color(1.0, 0.62, 0.24)
		var at := Vector2((_x[i] + 0.02 * sin(_time * 0.7 + _phase[i])) * size.x, _y[i] * size.y)
		draw_circle(at, _size[i] * 2.4, Color(base, 0.1 * fade * flicker))
		draw_circle(at, _size[i], Color(base.lerp(Color.WHITE, 0.35), 0.85 * fade * flicker))
