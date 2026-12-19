extends Control

## Смужка завантаження «Рунічної казки». Намальована кодом, а не розтягнутою
## картинкою, тож чітка на будь-якому екрані. Навіть коли справжній прогрес
## стоїть, по ній біжить відблиск, а на краю пульсує іскра: видно, що гра жива.

## Заповнення, 0..100 (так само, як було в ProgressBar).
var value := 0.0:
	set(new_value):
		value = clampf(new_value, 0.0, 100.0)

const BORDER := 3.0
const TROUGH := Color(0.07, 0.04, 0.07)
const FILL := Color(0.30, 0.82, 0.68)
const FILL_LIGHT := Color(0.62, 1.0, 0.9)

var _time := 0.0
var _trough_box := StyleBoxFlat.new()
var _fill_box := StyleBoxFlat.new()
var _shine_box := StyleBoxFlat.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0, 30)
	_trough_box.bg_color = TROUGH
	_trough_box.border_color = UiTheme.ACCENT_DARK
	_trough_box.set_border_width_all(int(BORDER))
	_trough_box.shadow_color = Color(UiTheme.GOLD, 0.22)
	_trough_box.shadow_size = 6
	_fill_box.bg_color = FILL
	_shine_box.bg_color = Color(1, 1, 1, 0.26)

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	queue_redraw()

func _draw() -> void:
	var height := size.y
	var radius := int(height * 0.5)
	_trough_box.set_corner_radius_all(radius)
	draw_style_box(_trough_box, Rect2(Vector2.ZERO, size))

	var inner := Rect2(Vector2.ONE * BORDER, size - Vector2.ONE * BORDER * 2.0)
	var width := inner.size.x * value / 100.0
	if value > 0.0:
		width = maxf(width, inner.size.y)
	if width > 0.0:
		var fill := Rect2(inner.position, Vector2(width, inner.size.y))
		_fill_box.set_corner_radius_all(radius - int(BORDER))
		draw_style_box(_fill_box, fill)
		var shine := Rect2(fill.position + Vector2(fill.size.y * 0.35, 2), Vector2(maxf(fill.size.x - fill.size.y * 0.7, 0.0), fill.size.y * 0.34))
		_shine_box.set_corner_radius_all(int(shine.size.y * 0.5))
		if shine.size.x > 2.0:
			draw_style_box(_shine_box, shine)
		_draw_sweep(fill)
		_draw_tip(fill)
	# Насічки на чверті шляху, як на мірній лінійці.
	for part in range(1, 4):
		var x := inner.position.x + inner.size.x * part * 0.25
		draw_line(Vector2(x, inner.position.y + 3), Vector2(x, inner.end.y - 3), Color(0, 0, 0, 0.35), 2.0)
	var text := "%d%%" % int(value)
	var font := UiTheme.font(900)
	var font_size := int(height * 0.58)
	var at := Vector2(0, height * 0.5 + font_size * 0.35)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, 5, Color(0.1, 0.05, 0.06, 0.9))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, Color(1, 0.97, 0.88))

## Світла смуга, що біжить зліва направо по заповненій частині.
func _draw_sweep(fill: Rect2) -> void:
	var left := fill.position.x + fill.size.y * 0.5
	var right := fill.end.x - fill.size.y * 0.5
	if right - left < 8.0:
		return
	var span := right - left + 120.0
	var center := left - 60.0 + fmod(_time * 0.5, 1.0) * span
	for i in range(-12, 13):
		var x := center + i * 2.0
		if x < left or x > right:
			continue
		var strength := 1.0 - absf(i) / 13.0
		draw_line(Vector2(x + 5.0, fill.position.y + 3), Vector2(x - 5.0, fill.end.y - 3), Color(1, 1, 1, 0.34 * strength), 2.0)

## Світна іскра на краю заповнення: пульсує, поки смужка стоїть.
func _draw_tip(fill: Rect2) -> void:
	var at := Vector2(clampf(fill.end.x - fill.size.y * 0.4, fill.position.x + fill.size.y * 0.4, fill.end.x), fill.position.y + fill.size.y * 0.5)
	var pulse := 0.5 + 0.5 * sin(_time * 5.0)
	draw_circle(at, fill.size.y * (0.95 + 0.25 * pulse), Color(FILL_LIGHT, 0.16))
	draw_circle(at, fill.size.y * 0.6, Color(FILL_LIGHT, 0.32))
	draw_circle(at, fill.size.y * 0.3, Color(1, 1, 0.95, 0.9))
