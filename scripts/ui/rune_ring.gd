extends Control

## Рунічне коло для заставок: малюється один раз, далі його лише обертають
## (rotation), тож майже нічого не коштує. kind 0 — велике коло з рунами,
## kind 1 — менше, з дугами й ромбами.

var kind := 0

## Руни старшого футарка, прості лінії в квадраті -1..1 (пари точок).
const GLYPHS := [
	[Vector2(0, -1), Vector2(0, 1), Vector2(0, -0.9), Vector2(0.6, -0.3), Vector2(0, -0.2), Vector2(0.6, 0.4)],
	[Vector2(-0.5, -1), Vector2(-0.5, 1), Vector2(-0.5, -1), Vector2(0.5, -0.2), Vector2(0.5, -0.2), Vector2(0.5, 1)],
	[Vector2(0, -1), Vector2(0, 1), Vector2(0, -0.55), Vector2(0.55, 0), Vector2(0.55, 0), Vector2(0, 0.55)],
	[Vector2(0, -1), Vector2(0, 1), Vector2(0, -1), Vector2(0.6, -0.4), Vector2(0, -0.1), Vector2(0.6, 0.5)],
	[Vector2(0, -1), Vector2(0, 1), Vector2(0, -1), Vector2(0.55, -0.5), Vector2(0.55, -0.5), Vector2(0, 0), Vector2(0, 0), Vector2(0.55, 1)],
	[Vector2(0.5, -0.8), Vector2(-0.4, 0), Vector2(-0.4, 0), Vector2(0.5, 0.8)],
	[Vector2(-0.5, -0.9), Vector2(0.5, 0.9), Vector2(0.5, -0.9), Vector2(-0.5, 0.9)],
	[Vector2(0, -1), Vector2(0, 1), Vector2(0, -1), Vector2(0.55, -0.5), Vector2(0.55, -0.5), Vector2(0, 0)],
	[Vector2(-0.4, -1), Vector2(-0.4, 1), Vector2(0.4, -1), Vector2(0.4, 1), Vector2(-0.4, -0.2), Vector2(0.4, 0.2)],
	[Vector2(0, -1), Vector2(0, 1), Vector2(-0.5, -0.4), Vector2(0.5, 0.4)],
	[Vector2(0, -1), Vector2(0, 1)],
	[Vector2(0, -1), Vector2(0, 1), Vector2(0, -1), Vector2(-0.5, -0.5), Vector2(0, 1), Vector2(0.5, 0.5)],
]

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	pivot_offset = size * 0.5

func _draw() -> void:
	if kind == 0:
		_draw_outer()
	else:
		_draw_inner()

func _draw_outer() -> void:
	var center := size * 0.5
	var radius := size.x * 0.5 - 4.0
	var gold := Color(UiTheme.GOLD, 0.5)
	draw_arc(center, radius, 0.0, TAU, 160, gold, 3.0, true)
	draw_arc(center, radius - 14.0, 0.0, TAU, 160, Color(UiTheme.GOLD, 0.22), 1.5, true)
	for i in 72:
		var angle := TAU * i / 72.0
		var long := i % 6 == 0
		var from := center + Vector2.from_angle(angle) * (radius - (22.0 if long else 14.0))
		var to := center + Vector2.from_angle(angle) * (radius - 4.0)
		draw_line(from, to, Color(UiTheme.GOLD, 0.45 if long else 0.2), 2.0 if long else 1.0)
	var glyph_radius := radius - 52.0
	var scale := Vector2.ONE * (radius * 0.07)
	for i in 12:
		var angle := TAU * i / 12.0
		draw_set_transform(center + Vector2.from_angle(angle) * glyph_radius, angle + PI * 0.5, scale)
		var strokes: Array = GLYPHS[i]
		for j in range(0, strokes.size(), 2):
			draw_line(strokes[j], strokes[j + 1], Color(UiTheme.RUNE, 0.7), 0.28, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_arc(center, radius - 86.0, 0.0, TAU, 128, Color(UiTheme.RUNE, 0.3), 2.0, true)

func _draw_inner() -> void:
	var center := size * 0.5
	var radius := size.x * 0.5 - 4.0
	for i in 6:
		var start := TAU * i / 6.0 + 0.1
		draw_arc(center, radius, start, start + TAU / 6.0 - 0.35, 24, Color(UiTheme.RUNE, 0.42), 3.0, true)
	draw_arc(center, radius - 18.0, 0.0, TAU, 96, Color(UiTheme.GOLD, 0.2), 1.5, true)
	for i in 6:
		var angle := TAU * (i + 0.5) / 6.0
		var at := center + Vector2.from_angle(angle) * (radius - 9.0)
		var points := PackedVector2Array([at + Vector2(0, -8), at + Vector2(6, 0), at + Vector2(0, 8), at + Vector2(-6, 0)])
		draw_colored_polygon(points, Color(UiTheme.GOLD, 0.55))
