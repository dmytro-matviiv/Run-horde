class_name TitleCard
extends Control

## Титульна картка кіно (назва фільму/розділу): розжарене сяйво за літерами, повільне коло з рун,
## іскри, що здіймаються знизу, золотий (або смарагдовий, сріблястий) напис, який «збирається»
## з широкого розрядки, промінь світла, що пробігає по літерах, і орнамент-розділювач.
## Увесь стан — функція часу: Film щокадру кличе update(секунди_від_початку, тривалість).

const PALETTES := {
	"gold": {
		"accent": Color(1.0, 0.74, 0.30), "glow": Color(1.0, 0.52, 0.14),
		"top": Color(1.0, 0.97, 0.78), "mid": Color(1.0, 0.80, 0.34), "bottom": Color(0.72, 0.40, 0.08),
		"sub": Color(0.97, 0.91, 0.78),
	},
	"teal": {
		"accent": Color(0.42, 1.0, 0.82), "glow": Color(0.10, 0.80, 0.62),
		"top": Color(0.92, 1.0, 0.97), "mid": Color(0.50, 0.96, 0.80), "bottom": Color(0.08, 0.50, 0.44),
		"sub": Color(0.82, 0.97, 0.92),
	},
	"silver": {
		"accent": Color(0.66, 0.76, 1.0), "glow": Color(0.34, 0.46, 0.90),
		"top": Color(1.0, 1.0, 1.0), "mid": Color(0.82, 0.87, 0.97), "bottom": Color(0.42, 0.48, 0.66),
		"sub": Color(0.86, 0.90, 0.98),
	},
}

## Руни кола: ламані в одиничному квадраті (x вправо, y вниз), стовбур по центру.
const RUNES := [
	[[0, -1, 0, 1], [0, -0.4, 0.6, -0.9], [0, 0.1, 0.6, -0.4]],
	[[0, 1, 0, -1], [0, -1, 0.6, -0.5], [0.6, -0.5, 0.6, 1]],
	[[0, -1, 0, 1], [0, -0.7, 0.6, -0.15], [0.6, -0.15, 0, 0.4]],
	[[0, -1, 0, 1], [0, -1, 0.6, -0.5], [0, -0.3, 0.6, 0.2]],
	[[0, -1, 0, 1], [0, 1, 0.6, 0.3], [0, 0.1, 0.6, -0.6], [0, -1, -0.6, -0.3]],
	[[-0.5, -1, 0.5, 1], [0.5, -1, -0.5, 1]],
	[[0, -1, 0, 1], [0, -1, 0.55, -0.3], [0, -1, -0.55, -0.3]],
	[[0, -1, 0, 1], [-0.55, -0.3, 0, 0.2], [0.55, -0.3, 0, 0.2]],
]

var _palette: Dictionary = PALETTES["gold"]
var _glow: TextureRect
var _ring: Control
var _embers: CPUParticles2D
var _ornament: Control
var _streak: Control
var _streak_t := 0.0
var _title_back: Label
var _title: Label
var _sub: Label
var _font_big: FontVariation
var _font_sub: FontVariation
var _gold: ShaderMaterial
var _scale := 1.0
var _orn := 0.0
var _text := ""
var _text_sub := ""
var _fit_size := 90
var _built := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	resized.connect(_layout)

## Показати картку з новим текстом і палітрою ("gold", "teal", "silver").
func begin(text: String, sub: String, palette: String = "gold") -> void:
	_palette = PALETTES.get(palette, PALETTES["gold"])
	_text = text
	_text_sub = sub
	if not _built:
		_build()
	_apply_palette()
	_title_back.text = text.to_upper()
	_title.text = text.to_upper()
	_sub.text = sub.to_upper()
	_layout()
	_embers.emitting = true
	_embers.restart()
	visible = true

func finish() -> void:
	if _built:
		_embers.emitting = false
	visible = false

func text() -> String:
	return _text

func update(u: float, length: float) -> void:
	if not _built:
		return
	var fade_in := _ease_out(clampf(u / 0.9, 0.0, 1.0))
	var fade_out := clampf((length - u) / 0.8, 0.0, 1.0)
	modulate.a = minf(fade_in, fade_out)
	_glow.modulate.a = 0.78 + 0.22 * sin(u * 2.4)
	_glow.scale = Vector2.ONE * (0.92 + 0.08 * _ease_out(clampf(u / 2.5, 0.0, 1.0)))
	_ring.rotation = -0.18 + u * 0.07
	_ring.scale = Vector2.ONE * (0.93 + 0.07 * _ease_out(clampf(u / 2.2, 0.0, 1.0)))
	# напис «збирається»: розрядка стискається, літери трохи збільшені й наближаються
	var settle := _ease_out(clampf(u / 1.7, 0.0, 1.0))
	_font_big.spacing_glyph = int(lerpf(22.0, 8.0, settle) * _scale)
	var title_alpha := _ease_out(clampf((u - 0.1) / 0.8, 0.0, 1.0))
	_title.modulate.a = title_alpha
	_title_back.modulate.a = title_alpha
	for label: Label in [_title, _title_back]:
		label.pivot_offset = label.size * 0.5
		label.scale = Vector2.ONE * lerpf(1.07, 1.0, settle)
	# промінь пробігає по літерах один раз
	var sweep := clampf((u - 1.05) / 1.15, 0.0, 1.0)
	_gold.set_shader_parameter("shine", lerpf(-0.35, 1.35, sweep) if sweep > 0.0 and sweep < 1.0 else -2.0)
	_gold.set_shader_parameter("pulse", 0.5 + 0.5 * sin(u * 3.0))
	_orn = _ease_out(clampf((u - 0.45) / 1.1, 0.0, 1.0))
	_ornament.queue_redraw()
	_streak_t = _ease_out(clampf(u / 1.4, 0.0, 1.0))
	_streak.queue_redraw()
	var sub_alpha := _ease_out(clampf((u - 0.95) / 0.8, 0.0, 1.0))
	_sub.modulate.a = sub_alpha
	_sub.position.y = _sub_y() + (1.0 - sub_alpha) * 12.0 * _scale

# --- побудова ---

func _build() -> void:
	_built = true
	var radial := GradientTexture2D.new()
	radial.width = 256
	radial.height = 256
	radial.fill = GradientTexture2D.FILL_RADIAL
	radial.fill_from = Vector2(0.5, 0.5)
	radial.fill_to = Vector2(1.0, 0.5)
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.38, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0.50), Color(1, 1, 1, 0.16), Color(1, 1, 1, 0.0)])
	radial.gradient = ramp
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow = TextureRect.new()
	_glow.texture = radial
	_glow.stretch_mode = TextureRect.STRETCH_SCALE
	_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glow.material = additive
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_glow)
	_ring = Control.new()
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_ring)
	add_child(_ring)
	_embers = CPUParticles2D.new()
	_embers.amount = 90
	_embers.lifetime = 8.0
	_embers.preprocess = 6.0
	_embers.local_coords = false
	_embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_embers.direction = Vector2(0, -1)
	_embers.spread = 22.0
	_embers.gravity = Vector2.ZERO
	_embers.lifetime_randomness = 0.45
	_embers.material = additive
	var dot := GradientTexture2D.new()
	dot.width = 16
	dot.height = 16
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	var dot_ramp := Gradient.new()
	dot_ramp.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	dot_ramp.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.0)])
	dot.gradient = dot_ramp
	_embers.texture = dot
	add_child(_embers)
	_streak = Control.new()
	_streak.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_streak.material = additive
	_streak.draw.connect(_draw_streak)
	add_child(_streak)
	_ornament = Control.new()
	_ornament.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ornament.draw.connect(_draw_ornament)
	add_child(_ornament)
	_font_big = _variable_font(900)
	_font_sub = _variable_font(700)
	_title_back = _make_label(_font_big)
	add_child(_title_back)
	_title = _make_label(_font_big)
	_gold = ShaderMaterial.new()
	_gold.shader = _gold_shader()
	_title.material = _gold
	add_child(_title)
	_sub = _make_label(_font_sub)
	add_child(_sub)

## Той самий шрифт, що й в інтерфейсі, з вагою і керованою розрядкою літер.
func _variable_font(weight: int) -> FontVariation:
	var variant := FontVariation.new()
	variant.base_font = load(UiTheme.FONT_PATH) as Font
	var weight_tag := TextServerManager.get_primary_interface().name_to_tag("wght")
	variant.variation_opentype = {weight_tag: weight}
	return variant

func _make_label(font: Font) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", font)
	return label

func _apply_palette() -> void:
	var accent: Color = _palette["accent"]
	var glow: Color = _palette["glow"]
	_glow.modulate = Color(glow.r, glow.g, glow.b, 1.0)
	_ring.modulate = Color(1, 1, 1, 1)
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.12, 0.7, 1.0])
	ramp.colors = PackedColorArray([Color(accent, 0.0), Color(accent, 0.95), Color(glow, 0.55), Color(glow, 0.0)])
	_embers.color_ramp = ramp
	_title_back.add_theme_color_override("font_color", Color(0, 0, 0, 0))
	_title_back.add_theme_color_override("font_outline_color", Color(0.04, 0.025, 0.02, 0.96))
	_title_back.add_theme_color_override("font_shadow_color", Color(glow, 0.55))
	_title.add_theme_color_override("font_color", Color.WHITE)
	_gold.set_shader_parameter("top", _palette["top"])
	_gold.set_shader_parameter("mid", _palette["mid"])
	_gold.set_shader_parameter("bottom", _palette["bottom"])
	_gold.set_shader_parameter("shine_color", Color(1.0, 0.97, 0.88))
	_sub.add_theme_color_override("font_color", _palette["sub"])
	_sub.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.02, 0.9))
	_ring.queue_redraw()
	_ornament.queue_redraw()

func _title_y() -> float:
	return size.y * 0.43

func _sub_y() -> float:
	return size.y * 0.43 + _fit_size * _scale * 0.0 + _title_height() * 0.5 + 62.0 * _scale

func _title_height() -> float:
	return float(_fit_size) * 1.3

func _layout() -> void:
	if not _built:
		return
	_scale = clampf(size.y / 720.0, 0.5, 2.2)
	var width := size.x
	# розмір напису підганяється під ширину екрана
	var fs0 := int(96.0 * _scale)
	var final_spacing := int(8.0 * _scale)
	_font_big.spacing_glyph = final_spacing
	var measured := _font_big.get_string_size(_text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs0).x
	_fit_size = int(float(fs0) * minf(1.0, width * 0.80 / maxf(measured, 1.0)))
	var title_h := _title_height()
	for label: Label in [_title, _title_back]:
		label.add_theme_font_size_override("font_size", _fit_size)
		label.size = Vector2(width, title_h)
		label.position = Vector2(0, _title_y() - title_h * 0.5)
	_title_back.add_theme_constant_override("outline_size", int(18.0 * _scale))
	_title_back.add_theme_constant_override("shadow_offset_x", 0)
	_title_back.add_theme_constant_override("shadow_offset_y", int(7.0 * _scale))
	_title_back.add_theme_constant_override("shadow_outline_size", int(10.0 * _scale))
	_title.add_theme_constant_override("outline_size", 0)
	_gold.set_shader_parameter("box", _title.size)
	_font_sub.spacing_glyph = int(6.0 * _scale)
	_sub.add_theme_font_size_override("font_size", int(26.0 * _scale))
	_sub.add_theme_constant_override("outline_size", int(5.0 * _scale))
	_sub.size = Vector2(width, 44.0 * _scale)
	_sub.position = Vector2(0, _sub_y())
	# сяйво й коло з рун центруються на написі
	var halo := size.y * 1.5
	_glow.size = Vector2(halo * 1.5, halo)
	_glow.position = Vector2(width * 0.5 - halo * 0.75, _title_y() - halo * 0.5)
	_glow.pivot_offset = _glow.size * 0.5
	var radius := size.y * 0.40
	_ring.size = Vector2(radius * 2.0, radius * 2.0)
	_ring.position = Vector2(width * 0.5 - radius, _title_y() - radius)
	_ring.pivot_offset = _ring.size * 0.5
	_ring.queue_redraw()
	_streak.size = Vector2(width, 60.0 * _scale)
	_streak.position = Vector2(0, _title_y() - 30.0 * _scale)
	_streak.queue_redraw()
	_ornament.size = Vector2(width, 40.0 * _scale)
	_ornament.position = Vector2(0, _title_y() + title_h * 0.5 + 8.0 * _scale)
	_ornament.queue_redraw()
	_embers.position = Vector2(width * 0.5, size.y + 12.0)
	_embers.emission_rect_extents = Vector2(width * 0.5, 6.0)
	_embers.initial_velocity_min = 38.0 * _scale
	_embers.initial_velocity_max = 105.0 * _scale
	_embers.scale_amount_min = 0.35 * _scale
	_embers.scale_amount_max = 1.05 * _scale

# --- малювання ---

func _draw_ring() -> void:
	var centre := _ring.size * 0.5
	var radius := _ring.size.x * 0.5
	var accent: Color = _palette["accent"]
	var width := 2.0 * _scale
	for k in 4:
		var start := k * TAU / 4.0 + 0.18
		_ring.draw_arc(centre, radius * 0.995, start, start + TAU / 4.0 - 0.42, 48, Color(accent, 0.30), width, true)
	for k in 6:
		var start2 := k * TAU / 6.0
		_ring.draw_arc(centre, radius * 0.80, start2, start2 + TAU / 6.0 - 0.30, 32, Color(accent, 0.16), width * 0.7, true)
	for i in 72:
		var a := TAU * i / 72.0
		var long := i % 6 == 0
		var from := centre + Vector2.from_angle(a) * radius * (0.955 if long else 0.972)
		var to := centre + Vector2.from_angle(a) * radius * 0.992
		_ring.draw_line(from, to, Color(accent, 0.34 if long else 0.18), width * (1.0 if long else 0.7), true)
	var rune_size := radius * 0.062
	for i in RUNES.size():
		var a2 := TAU * (i + 0.5) / RUNES.size()
		var at := centre + Vector2.from_angle(a2) * radius * 0.885
		var turn := a2 + PI * 0.5
		for stroke: Array in RUNES[i]:
			var p0 := Vector2(float(stroke[0]), float(stroke[1])) * rune_size
			var p1 := Vector2(float(stroke[2]), float(stroke[3])) * rune_size
			_ring.draw_line(at + p0.rotated(turn), at + p1.rotated(turn), Color(accent, 0.42), width * 1.2, true)

## Тонка горизонтальна смуга світла крізь напис (як кінематографічний відблиск).
func _draw_streak() -> void:
	var accent: Color = _palette["accent"]
	var cy := _streak.size.y * 0.5
	var half := _streak.size.x * 0.5 * _streak_t
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var soft := PackedColorArray()
	for k in 41:
		var t := float(k) / 40.0
		var x := _streak.size.x * 0.5 + (t * 2.0 - 1.0) * half
		var fade := pow(sin(t * PI), 1.6)
		points.append(Vector2(x, cy))
		colors.append(Color(accent, 0.30 * fade))
		soft.append(Color(accent, 0.07 * fade))
	_streak.draw_polyline_colors(points, soft, 26.0 * _scale, true)
	_streak.draw_polyline_colors(points, colors, 2.0 * _scale, true)

func _draw_ornament() -> void:
	var accent: Color = _palette["accent"]
	var glow: Color = _palette["glow"]
	var cx := _ornament.size.x * 0.5
	var cy := _ornament.size.y * 0.5
	var reach := _ornament.size.x * 0.27 * _orn
	var gap := 22.0 * _scale
	if reach > gap + 2.0:
		for sign_: float in [-1.0, 1.0]:
			var points := PackedVector2Array()
			var colors := PackedColorArray()
			var points2 := PackedVector2Array()
			var colors2 := PackedColorArray()
			for k in 25:
				var t := float(k) / 24.0
				var x: float = cx + sign_ * lerpf(gap, reach, t)
				var fade := pow(1.0 - t, 1.3)
				points.append(Vector2(x, cy))
				colors.append(Color(accent, 0.95 * fade))
				points2.append(Vector2(x, cy + 6.0 * _scale))
				colors2.append(Color(glow, 0.42 * fade))
			_ornament.draw_polyline_colors(points, colors, 2.2 * _scale, true)
			_ornament.draw_polyline_colors(points2, colors2, 1.2 * _scale, true)
			var tip: float = cx + sign_ * (gap + 14.0 * _scale)
			_diamond(Vector2(tip, cy), 3.4 * _scale, Color(accent, 0.9 * _orn))
	var size_d := 11.0 * _scale * _orn
	_diamond(Vector2(cx, cy), size_d + 2.4 * _scale, Color(glow, 0.65 * _orn))
	_diamond(Vector2(cx, cy), size_d, Color(accent, _orn))
	_diamond(Vector2(cx, cy), size_d * 0.52, Color(0.06, 0.03, 0.02, 0.92 * _orn))
	_ornament.draw_circle(Vector2(cx, cy), 1.9 * _scale, Color(1.0, 0.95, 0.8, _orn))

func _diamond(at: Vector2, radius: float, color: Color) -> void:
	_ornament.draw_colored_polygon(PackedVector2Array([
		at + Vector2(0, -radius), at + Vector2(radius, 0), at + Vector2(0, radius), at + Vector2(-radius, 0)]), color)

static func _ease_out(t: float) -> float:
	return 1.0 - pow(1.0 - t, 3.0)

static func _gold_shader() -> Shader:
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform vec4 top : source_color = vec4(1.0, 0.97, 0.78, 1.0);
uniform vec4 mid : source_color = vec4(1.0, 0.8, 0.34, 1.0);
uniform vec4 bottom : source_color = vec4(0.72, 0.4, 0.08, 1.0);
uniform vec4 shine_color : source_color = vec4(1.0, 0.97, 0.88, 1.0);
uniform vec2 box = vec2(800.0, 120.0);
uniform float shine = -2.0;
uniform float pulse = 0.5;
varying vec2 lp;
void vertex() {
	lp = VERTEX;
}
void fragment() {
	float g = clamp(lp.y / box.y, 0.0, 1.0);
	// світла верхівка, золотий середній пояс, темніша «важка» нижня частина літер
	vec3 col = mix(top.rgb, mid.rgb, smoothstep(0.18, 0.46, g));
	col = mix(col, bottom.rgb, smoothstep(0.50, 0.80, g));
	float s = (lp.x + lp.y * 0.45) / (box.x + box.y * 0.45);
	float band = smoothstep(0.075, 0.0, abs(s - shine));
	col += shine_color.rgb * band * 0.85;
	col *= 0.94 + 0.06 * pulse;
	COLOR = vec4(col, COLOR.a * texture(TEXTURE, UV).a);
}
"""
	return shader
