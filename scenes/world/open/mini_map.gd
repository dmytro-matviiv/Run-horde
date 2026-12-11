extends Control
class_name MiniMap

## МІНІКАРТА (кружечок у кутку, як в Albion): малюнок світу навколо героя, північ угорі, стрілка героя,
## золоті «!» / «?» над жителями із завданнями, золота мітка мети. Натиснути — відкрити велику карту.

signal pressed

const DIAMETER := 176.0
## Скільки метрів видно поперек кружечка.
const VIEW_METERS := 110.0
const GOLD := Color(1.0, 0.82, 0.18)
const SILVER := Color(0.8, 0.84, 0.92)
const GOAL := Color(1.0, 0.62, 0.12)
const RING_DARK := Color(0.2, 0.1, 0.02, 0.95)

const SHADER_CODE := """
shader_type canvas_item;
uniform vec2 center = vec2(0.5);
uniform float span = 0.2;
void fragment() {
	vec2 p = UV - vec2(0.5);
	float r = length(p) * 2.0;
	vec4 c = texture(TEXTURE, center + p * span);
	float inside = 1.0 - smoothstep(0.97, 1.0, r);
	float ring = smoothstep(0.93, 0.95, r);
	vec3 col = mix(c.rgb * (1.0 - 0.22 * smoothstep(0.5, 0.92, r)), vec3(0.46, 0.29, 0.12), ring);
	COLOR = vec4(col, inside);
}
"""

var _player: Node3D
var _view: TextureRect
var _material: ShaderMaterial
var _overlay: Control
var _zone: Label
var _markers: Array = []
var _refresh := 0.0
var _redraw := 0.0

func setup(player: Node3D) -> void:
	_player = player

func _ready() -> void:
	custom_minimum_size = Vector2(DIAMETER, DIAMETER)
	size = Vector2(DIAMETER, DIAMETER)
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Карта (M)"
	var shader := Shader.new()
	shader.code = SHADER_CODE
	_material = ShaderMaterial.new()
	_material.shader = shader
	_view = TextureRect.new()
	_view.texture = MapData.texture()
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_view.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	_view.material = _material
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_view)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	# назва району під кружечком
	_zone = Label.new()
	UiTheme.hud_text(_zone, 15, UiTheme.GOLD)
	_zone.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_zone.add_theme_constant_override("outline_size", 6)
	_zone.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zone.position = Vector2(-30.0, DIAMETER + 2.0)
	_zone.size = Vector2(DIAMETER + 60.0, 22.0)
	_zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_zone)
	GameState.quests_changed.connect(_refresh_markers)
	_refresh_markers()

func set_zone_name(text: String) -> void:
	if _zone != null:
		_zone.text = text

func _refresh_markers() -> void:
	_markers = MapData.npc_markers() + MapData.goal_markers()
	if _overlay != null:
		_overlay.queue_redraw()

func _gui_input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	var mouse := event as InputEventMouseButton
	if (touch != null and touch.pressed) or (mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT):
		accept_event()
		pressed.emit()

func _process(delta: float) -> void:
	if _player == null or not is_visible_in_tree():
		return
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = 1.5
		_refresh_markers()
	var at := _player.global_position
	_material.set_shader_parameter("center", MapData.to_uv(at.x, at.z))
	_material.set_shader_parameter("span", VIEW_METERS / MapData.WORLD_SIZE)
	# Мітки й стрілку на слабкому телефоні перемальовуємо рідше (оку не видно, а процесору легше).
	_redraw -= delta
	if _redraw <= 0.0:
		_redraw = float(PerfSettings.get_value("hud_redraw"))
		_overlay.queue_redraw()

func _facing() -> Vector2:
	var model: Node3D = _player.get_node_or_null("Model")
	var yaw := model.global_rotation.y if model != null else _player.global_rotation.y
	return Vector2(sin(yaw), cos(yaw))

func _draw_overlay() -> void:
	if _player == null:
		return
	var mid := Vector2(DIAMETER, DIAMETER) * 0.5
	var radius := DIAMETER * 0.5 - 9.0
	var scale_px := DIAMETER / VIEW_METERS
	var here := Vector2(_player.global_position.x, _player.global_position.z)
	var t := Time.get_ticks_msec() / 1000.0
	var font: Font = UiTheme.font(800)
	# мітки: у межах кола — на місці, за межами лише мета (стрілочка на краю)
	var following := _markers.any(func(m: Dictionary) -> bool: return bool(m.get("tracked", false)))
	for marker: Dictionary in _markers:
		var offset: Vector2 = ((marker.pos as Vector2) - here) * scale_px
		var kind := String(marker.kind)
		var inside := offset.length() <= radius
		# ділянка пошуку: прозоре помаранчеве коло замість точки
		if marker.has("radius") and offset.length() - float(marker.radius) * scale_px < radius - 6.0:
			_draw_area(mid, mid + offset, float(marker.radius) * scale_px, radius)
			continue
		if not inside:
			if kind != "goal" or (following and not bool(marker.get("tracked", false))):
				continue
			offset = offset.normalized() * radius
		var p := mid + offset
		if kind == "goal":
			var bob := 1.5 * sin(t * 4.0)
			_overlay.draw_circle(p + Vector2(0, bob), 6.5, RING_DARK)
			_overlay.draw_circle(p + Vector2(0, bob), 4.6, GOAL)
			if not inside:
				var dir := offset.normalized()
				var side := Vector2(-dir.y, dir.x)
				_overlay.draw_colored_polygon(PackedVector2Array([p + dir * 11.0, p + side * 5.0 + dir * 4.0, p - side * 5.0 + dir * 4.0]), GOAL)
			continue
		var color := GOLD if kind != "wait" else SILVER
		var glyph := "!" if kind == "new" else "?"
		_overlay.draw_circle(p, 9.5, RING_DARK)
		_overlay.draw_circle(p, 8.0, color)
		_overlay.draw_string(font, p + Vector2(-5.0, 6.0), glyph, HORIZONTAL_ALIGNMENT_CENTER, 10.0, 17, Color(0.25, 0.12, 0.0))
	# герой: стрілка за напрямком обличчя
	var dir2 := _facing()
	var angle := atan2(dir2.x, -dir2.y)
	var tip := Vector2(0, -11.0).rotated(angle)
	var left := Vector2(-6.5, 7.0).rotated(angle)
	var right := Vector2(6.5, 7.0).rotated(angle)
	var notch := Vector2(0, 3.0).rotated(angle)
	_overlay.draw_colored_polygon(PackedVector2Array([mid + tip * 1.18, mid + left * 1.18, mid + notch, mid + right * 1.18]), RING_DARK)
	_overlay.draw_colored_polygon(PackedVector2Array([mid + tip, mid + left, mid + notch, mid + right]), Color(1.0, 0.96, 0.7))
	# північ (маленька літера на ободі)
	_overlay.draw_string(font, Vector2(mid.x - 5.0, 15.0), Loc.t("Пн"), HORIZONTAL_ALIGNMENT_CENTER, 14.0, 12, Color(1, 0.95, 0.8, 0.9))

## Коло «шукай тут», обрізане краєм мінікарти.
func _draw_area(mid: Vector2, at: Vector2, size: float, limit: float) -> void:
	var circle := PackedVector2Array()
	var disc := PackedVector2Array()
	for i in 40:
		var step := Vector2.from_angle(TAU * i / 40.0)
		circle.append(at + step * size)
		disc.append(mid + step * limit)
	for part: PackedVector2Array in Geometry2D.intersect_polygons(circle, disc):
		_overlay.draw_colored_polygon(part, Color(1.0, 0.55, 0.08, 0.32))
		part.append(part[0])
		_overlay.draw_polyline(part, Color(1.0, 0.55, 0.08, 0.95), 2.0)
