class_name EpicFx
extends Node

## Дешеві «кіношні» засоби епічного прологу: спалахи екрана, віньєтка
## серцебиття, написи-удари, сповільнення часу, блискавка по небу, душі-вогні
## над долиною, град стріл, стовпи світла. Нічого важкого: кілька кольорових
## прямокутників на екрані, один MultiMesh та короткі tween-и. На слабкому
## телефоні частинок менше (PerfSettings.scaled_count).

var _sun: DirectionalLight3D
var _env: Environment
var _flash: ColorRect
var _vignette: TextureRect
var _banner_box: VBoxContainer
var _banner_title: Label
var _banner_sub: Label
var _flash_tween: Tween
var _vignette_tween: Tween
var _banner_tween: Tween
var _slow_tween: Tween
var _sky_tween: Tween

func setup(sun: DirectionalLight3D, env: Environment) -> void:
	_sun = sun
	_env = env
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)

	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 0.0))
	gradient.set_color(1, Color(1, 1, 1, 1.0))
	gradient.set_offset(0, 0.45)
	var ramp := GradientTexture2D.new()
	ramp.gradient = gradient
	ramp.fill = GradientTexture2D.FILL_RADIAL
	ramp.fill_from = Vector2(0.5, 0.5)
	ramp.fill_to = Vector2(1.0, 0.5)
	ramp.width = 128
	ramp.height = 128
	_vignette = TextureRect.new()
	_vignette.texture = ramp
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.self_modulate = Color(0, 0, 0, 0)
	layer.add_child(_vignette)

	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_flash)

	# Написи-удари (назва хвилі, «ВІЙ»): влітають і гаснуть.
	_banner_box = VBoxContainer.new()
	_banner_box.set_anchors_preset(Control.PRESET_CENTER)
	_banner_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	_banner_box.offset_left = -450.0
	_banner_box.offset_right = 450.0
	_banner_box.offset_top = -120.0
	_banner_box.offset_bottom = -120.0
	_banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_box.modulate.a = 0.0
	layer.add_child(_banner_box)
	_banner_title = Label.new()
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.add_theme_font_override("font", UiTheme.font(900))
	UiTheme.hud_text(_banner_title, 62, UiTheme.GOLD)
	_banner_box.add_child(_banner_title)
	_banner_sub = Label.new()
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.hud_text(_banner_sub, 22, UiTheme.TEXT)
	_banner_box.add_child(_banner_sub)

func _exit_tree() -> void:
	reset()

## Повернути час у норму (вихід зі сцени, пропуск).
func reset() -> void:
	if _slow_tween != null:
		_slow_tween.kill()
	Engine.time_scale = 1.0

# --- екран ---

## Спалах кольору на весь екран, що швидко гасне.
func flash(color: Color, peak: float = 0.8, seconds: float = 0.5) -> void:
	if _flash_tween != null:
		_flash_tween.kill()
	_flash.color = Color(color, peak)
	_flash_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).set_ignore_time_scale(true)
	_flash_tween.tween_property(_flash, "color:a", 0.0, seconds)

## Краї екрана на мить темніють (або червоніють) — серцебиття, удар страху.
func pulse(color: Color, strength: float = 0.5, seconds: float = 0.5) -> void:
	if _vignette_tween != null:
		_vignette_tween.kill()
	_vignette.self_modulate = Color(color, 0.0)
	_vignette_tween = create_tween().set_ignore_time_scale(true)
	_vignette_tween.tween_property(_vignette, "self_modulate:a", strength, 0.07)
	_vignette_tween.tween_property(_vignette, "self_modulate:a", 0.0, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## Один удар серця: звук і темна віньєтка.
func beat(strength: float = 0.5) -> void:
	AudioManager.play(&"story_heart", 0.0, 0.0)
	pulse(Color(0.28, 0.0, 0.04), strength, 0.55)

## Великий напис по центру: влітає зі збільшення, тримається, гасне.
func banner(text: String, sub: String = "", hold: float = 1.8, color: Color = UiTheme.GOLD) -> void:
	if _banner_tween != null:
		_banner_tween.kill()
	_banner_title.text = text
	_banner_title.add_theme_color_override("font_color", color)
	_banner_sub.text = sub
	_banner_sub.visible = sub != ""
	_banner_box.pivot_offset = _banner_box.size * 0.5
	_banner_box.scale = Vector2.ONE * 1.7
	_banner_box.modulate.a = 0.0
	_banner_tween = create_tween().set_ignore_time_scale(true)
	_banner_tween.set_parallel(true)
	_banner_tween.tween_property(_banner_box, "modulate:a", 1.0, 0.1)
	_banner_tween.tween_property(_banner_box, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tween.chain().tween_interval(hold)
	_banner_tween.chain().tween_property(_banner_box, "modulate:a", 0.0, 0.5)

## Сповільнення часу на мить: scale — швидкість (0.25 = учетверо повільніше).
func slowmo(scale: float, hold: float = 0.8, ramp_in: float = 0.12, ramp_out: float = 0.5) -> void:
	if _slow_tween != null:
		_slow_tween.kill()
	_slow_tween = create_tween().set_ignore_time_scale(true)
	_slow_tween.tween_property(Engine, "time_scale", scale, ramp_in)
	_slow_tween.tween_interval(hold)
	_slow_tween.tween_property(Engine, "time_scale", 1.0, ramp_out)

# --- небо ---

## Блискавка: небо й земля на мить біліють двічі, потім — грім.
func lightning(strength: float = 1.0, thunder_delay: float = 0.4) -> void:
	flash(Color(0.82, 0.9, 1.0), 0.55 * strength, 0.5)
	if _sun != null and _env != null:
		if _sky_tween != null:
			_sky_tween.kill()
		var sun_energy := _sun.light_energy
		var ambient := _env.ambient_light_energy
		_sky_tween = create_tween()
		_sky_tween.tween_property(_sun, "light_energy", sun_energy + 3.5 * strength, 0.04)
		_sky_tween.parallel().tween_property(_env, "ambient_light_energy", ambient + 2.2 * strength, 0.04)
		_sky_tween.tween_property(_sun, "light_energy", sun_energy, 0.08)
		_sky_tween.parallel().tween_property(_env, "ambient_light_energy", ambient, 0.08)
		_sky_tween.tween_property(_sun, "light_energy", sun_energy + 4.5 * strength, 0.04)
		_sky_tween.parallel().tween_property(_env, "ambient_light_energy", ambient + 2.8 * strength, 0.04)
		_sky_tween.tween_property(_sun, "light_energy", sun_energy, 0.5).set_ease(Tween.EASE_OUT)
		_sky_tween.parallel().tween_property(_env, "ambient_light_energy", ambient, 0.5).set_ease(Tween.EASE_OUT)
	get_tree().create_timer(thunder_delay, true, false, true).timeout.connect(func() -> void:
		AudioManager.play(&"story_thunder", 0.0, 2.0 * strength - 2.0))

# --- світ ---

## Стовп світла з землі в небо: печать розривається, руна спалахує.
func column(parent: Node3D, at: Vector3, color: Color, height: float = 22.0, seconds: float = 1.1, width: float = 0.9) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.3
	mesh.bottom_radius = 1.0
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(color, 0.0)
	var beam := MeshInstance3D.new()
	beam.mesh = mesh
	beam.material_override = material
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(beam)
	beam.global_position = at + Vector3(0, height * 0.5, 0)
	beam.scale = Vector3(width * 0.3, 1.0, width * 0.3)
	var tween := beam.create_tween().set_parallel(true)
	tween.tween_property(beam, "scale:x", width, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(beam, "scale:z", width, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.75, 0.12)
	tween.chain().tween_property(material, "albedo_color:a", 0.0, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(beam, "scale:x", width * 0.15, seconds)
	tween.parallel().tween_property(beam, "scale:z", width * 0.15, seconds)
	tween.chain().tween_callback(beam.queue_free)

## Печать розривається: стовп світла, ударна хвиля, пил, блискавка зверху, бас і грім.
func seal_burst(parent: Node3D, at: Vector3, big: float = 1.0) -> void:
	var tint := Color(0.55, 1.0, 0.85)
	column(parent, at, tint, 26.0, 1.2, 1.1 * big)
	CombatVfx.shockwave(parent, at + Vector3.UP * 0.1, 8.0 + 4.0 * big, Color(tint, 0.9), 0.7)
	CombatVfx.sky_beam(parent, at, tint)
	for i in PerfSettings.scaled_count(4):
		Fx.puff(parent, at + Vector3(randf_range(-2.5, 2.5), 0.3, randf_range(-2.5, 2.5)), Color(0.5, 0.52, 0.5), 3.0, 0.9)
	AudioManager.play(&"story_impact", -1.0, 1.0)
	AudioManager.play(&"story_rumble", -1.0, -2.0)
	flash(Color(0.75, 1.0, 0.92), 0.5 * big, 0.45)

## Душі-вогні над землею: тисячі блідих вогників орди, що мерехтять. Один MultiMesh.
func wisps(parent: Node3D, center: Vector3, width: float, depth: float, count: int, tint: Color = Color(0.45, 1.0, 0.8)) -> MultiMeshInstance3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.vertex_color_use_as_albedo = true
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	var glow := GradientTexture2D.new()
	glow.gradient = gradient
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1.0, 0.5)
	glow.width = 64
	glow.height = 64
	material.albedo_texture = glow
	var quad := QuadMesh.new()
	quad.size = Vector2(0.55, 0.8)
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = quad
	multi.instance_count = count
	var rng := RandomNumberGenerator.new()
	rng.seed = 4417
	for i in count:
		var at := center + Vector3(rng.randf_range(-width, width), rng.randf_range(1.2, 2.6), rng.randf_range(-depth, 0.0))
		var size := rng.randf_range(0.6, 1.5)
		multi.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), at))
		multi.set_instance_color(i, Color(tint.lerp(Color(1, 0.8, 0.45), rng.randf() * 0.35), rng.randf_range(0.5, 1.0)))
	var holder := MultiMeshInstance3D.new()
	holder.multimesh = multi
	holder.material_override = material
	holder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(holder)
	# Мерехтіння: вся хмара вогників «дихає» разом.
	var tween := holder.create_tween().set_loops()
	tween.tween_property(material, "albedo_color:a", 0.55, 0.9).set_trans(Tween.TRANS_SINE)
	tween.tween_property(material, "albedo_color:a", 1.0, 0.9).set_trans(Tween.TRANS_SINE)
	return holder

## Град стріл: кожна летить дугою на свою ціль і встромляється.
func arrow_volley(parent: Node3D, from: Vector3, targets: Array, seconds: float = 0.9) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(1.0, 0.92, 0.65)
	var shaft := BoxMesh.new()
	shaft.size = Vector3(0.06, 0.06, 1.1)
	for i in targets.size():
		var to: Vector3 = targets[i]
		var arrow := MeshInstance3D.new()
		arrow.mesh = shaft
		arrow.material_override = material
		arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(arrow)
		arrow.global_position = from
		var lift := randf_range(7.0, 11.0)
		var delay := randf_range(0.0, 0.35)
		var tween := arrow.create_tween()
		tween.tween_interval(delay)
		tween.tween_callback(func() -> void: AudioManager.play(&"bow_shot", 0.1, -6.0, randf_range(0.9, 1.2)))
		tween.tween_method(_fly_arrow.bind(arrow, from, to, lift), 0.0, 1.0, seconds)
		tween.tween_callback(func() -> void:
			Fx.puff(parent, to, Color(0.7, 0.6, 0.5), 0.8, 0.6)
			AudioManager.play_at(&"arrow_hit", to, -4.0))
		tween.tween_interval(0.5)
		tween.tween_callback(arrow.queue_free)

func _fly_arrow(t: float, arrow: Node3D, from: Vector3, to: Vector3, lift: float) -> void:
	if not is_instance_valid(arrow):
		return
	var now := from.lerp(to, t) + Vector3.UP * sin(t * PI) * lift
	var back := maxf(t - 0.02, 0.0)
	var before := from.lerp(to, back) + Vector3.UP * sin(back * PI) * lift
	if now.distance_to(before) > 0.001:
		arrow.global_position = now
		arrow.look_at(now + (now - before), Vector3.UP)

func _fire_step(t: float, wall: Node3D, radius: float) -> void:
	if is_instance_valid(wall):
		Fx.update_fire_wall(wall, lerpf(1.0, radius, t), 2.6 * (1.0 - t * 0.4), 1.0 - t * t)

## Вогняне кільце від точки назовні (шторм Лади): сильніший варіант — лише на хорошій якості.
func fire_ring(parent: Node3D, at: Vector3, radius: float = 13.0, seconds: float = 1.0) -> void:
	AudioManager.play(&"fire_burst", -1.0, 2.0)
	AudioManager.play(&"ab_fire", -1.0, 0.0)
	CombatVfx.shockwave(parent, at + Vector3.UP * 0.1, radius, Color(1.0, 0.55, 0.2, 0.9), seconds)
	flash(Color(1.0, 0.6, 0.25), 0.35, 0.5)
	if PerfSettings.quality == PerfSettings.Quality.LOW:
		for i in 6:
			var angle := TAU * i / 6.0 + 0.3
			var spot := at + Vector3(cos(angle), 0.0, sin(angle)) * radius * 0.6
			Fx.puff(parent, spot, Color(1.0, 0.5, 0.2), 2.4, 0.0)
		return
	var wall := Fx.make_fire_wall()
	parent.add_child(wall)
	wall.global_position = at
	var tween := wall.create_tween()
	tween.tween_method(_fire_step.bind(wall, radius), 0.0, 1.0, seconds)
	tween.tween_callback(wall.queue_free)

## Щитова хвиля: золоте кільце й дрижання землі навколо точки.
func shield_wave(parent: Node3D, at: Vector3, radius: float = 10.0) -> void:
	AudioManager.play(&"story_impact", -1.0, 0.0)
	AudioManager.play(&"ab_metal", -1.0, 3.0)
	var gold := Color(1.0, 0.85, 0.4)
	CombatVfx.shockwave(parent, at + Vector3.UP * 0.1, radius, Color(gold, 0.95), 0.8)
	CombatVfx.ground_hit(parent, at, radius * 0.5)
	column(parent, at, gold, 9.0, 0.7, 1.6)
	flash(gold, 0.3, 0.4)
	for i in PerfSettings.scaled_count(5):
		Fx.puff(parent, at + Vector3(randf_range(-4, 4), 0.2, randf_range(-4, 4)), Color(0.6, 0.58, 0.52), 2.4, 0.9)

## Кого зачепило: усі живі вороги в колі навколо точки (для режисерських ударів).
static func in_radius(enemies: Array, at: Vector3, radius: float) -> Array:
	var hit: Array = []
	for enemy: Variant in enemies:
		if is_instance_valid(enemy) and (enemy as Enemy3D).is_alive():
			var gap := Vector2((enemy as Enemy3D).global_position.x - at.x, (enemy as Enemy3D).global_position.z - at.z).length()
			if gap <= radius:
				hit.append(enemy)
	return hit
