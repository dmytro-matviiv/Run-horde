class_name PotionIcon
extends Control

## Намальована пляшечка зілля (без картинок-файлів): колір і білий знак — вид, крапки знизу — ярус.

const OUTLINE := Color(0.09, 0.05, 0.08)

var id := "":
	set(value):
		id = value
		queue_redraw()

static func create(potion_id: String, side: float) -> PotionIcon:
	var icon := PotionIcon.new()
	icon.id = potion_id
	icon.custom_minimum_size = Vector2(side, side)
	icon.size = Vector2(side, side)
	return icon

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	if id.is_empty() or not Potions.exists(id):
		return
	paint(self, Rect2(Vector2.ZERO, size), id)

## Намалювати пляшечку в прямокутнику (для кнопки в HUD і значків у вікнах).
static func paint(canvas: CanvasItem, rect: Rect2, potion_id: String, alpha: float = 1.0) -> void:
	var side := minf(rect.size.x, rect.size.y)
	var origin := rect.position + (rect.size - Vector2(side, side)) * 0.5
	var color: Color = Potions.color(potion_id)
	var center := origin + Vector2(0.5, 0.6) * side
	var radius := 0.31 * side
	var line := maxf(1.5, side * 0.045)
	# Горлечко й корок.
	var neck := Rect2(origin + Vector2(0.41, 0.17) * side, Vector2(0.18, 0.2) * side)
	canvas.draw_rect(neck.grow(line), Color(OUTLINE, alpha))
	canvas.draw_rect(neck, Color(0.78, 0.9, 0.95, 0.85 * alpha))
	var cork := Rect2(origin + Vector2(0.38, 0.07) * side, Vector2(0.24, 0.12) * side)
	canvas.draw_rect(cork.grow(line), Color(OUTLINE, alpha))
	canvas.draw_rect(cork, Color(0.65, 0.42, 0.2, alpha))
	# Колба: обідок, скло, рідина до трьох чвертей.
	canvas.draw_circle(center, radius + line, Color(OUTLINE, alpha), true, -1.0, true)
	canvas.draw_circle(center, radius, Color(0.78, 0.9, 0.95, 0.85 * alpha), true, -1.0, true)
	var liquid := PackedVector2Array()
	for i in 25:
		var angle := lerpf(-0.12 * PI, 1.12 * PI, i / 24.0)
		liquid.append(center + Vector2(cos(angle), sin(angle)) * (radius - line * 0.4))
	canvas.draw_colored_polygon(liquid, Color(color, alpha))
	canvas.draw_arc(center, radius * 0.68, PI * 0.95, PI * 1.35, 10, Color(1, 1, 1, 0.75 * alpha), line, true)
	_glyph(canvas, center + Vector2(0.0, radius * 0.28), radius * 0.42, Potions.kind_of(potion_id), Color(1, 1, 1, 0.95 * alpha))
	var tier := Potions.tier_of(potion_id) + 1
	for i in tier:
		var dot := origin + Vector2(0.5 + (i - (tier - 1) * 0.5) * 0.13, 0.955) * side
		canvas.draw_circle(dot, side * 0.052, Color(OUTLINE, alpha), true, -1.0, true)
		canvas.draw_circle(dot, side * 0.032, Color(1.0, 0.82, 0.3, alpha), true, -1.0, true)

static func _glyph(canvas: CanvasItem, at: Vector2, r: float, kind: String, color: Color) -> void:
	var points := PackedVector2Array()
	match kind:
		"heal":
			canvas.draw_rect(Rect2(at + Vector2(-0.28, -0.85) * r, Vector2(0.56, 1.7) * r), color)
			canvas.draw_rect(Rect2(at + Vector2(-0.85, -0.28) * r, Vector2(1.7, 0.56) * r), color)
			return
		"mana":
			points = PackedVector2Array([Vector2(0, -1), Vector2(0.62, 0.1), Vector2(0.45, 0.65), Vector2(0, 0.9),
				Vector2(-0.45, 0.65), Vector2(-0.62, 0.1)])
		"speed":
			points = PackedVector2Array([Vector2(0.25, -1), Vector2(-0.6, 0.15), Vector2(-0.05, 0.15), Vector2(-0.25, 1),
				Vector2(0.6, -0.15), Vector2(0.05, -0.15)])
		"power":
			for i in 10:
				var angle := -PI * 0.5 + TAU * i / 10.0
				points.append(Vector2(cos(angle), sin(angle)) * (1.0 if i % 2 == 0 else 0.45))
		_:
			points = PackedVector2Array([Vector2(-0.7, -0.75), Vector2(0.7, -0.75), Vector2(0.65, 0.2), Vector2(0, 0.95),
				Vector2(-0.65, 0.2)])
	for i in points.size():
		points[i] = at + points[i] * r
	canvas.draw_colored_polygon(points, color)
