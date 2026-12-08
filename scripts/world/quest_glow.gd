class_name QuestGlow
extends RefCounted

## ЗОЛОТІ ПОЗНАЧКИ ЗАВДАНЬ у світі: рунне кільце на землі, золотий самоцвіт над річчю
## чи метою й кілька іскор угору. Картинки малюються один раз прямо тут — без файлів.

const GOLD := Color(1.0, 0.8, 0.24)
const DARK := Color(0.32, 0.15, 0.02)

static var _textures := {}
static var _materials := {}

## Усе разом для речі, яку треба взяти чи використати; height — де висить самоцвіт.
static func highlight(height: float) -> Node3D:
	var holder := Node3D.new()
	holder.name = "QuestGlow"
	holder.add_child(ring(1.7))
	holder.add_child(sparkles())
	var gem := gem_sprite(0.42)
	gem.position.y = height
	holder.add_child(gem)
	bob(gem, height)
	return holder

## Кільце з рунами, що повільно крутиться під ногами речі.
static func ring(size: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	node.mesh = plane
	node.material_override = _material("ring")
	node.position.y = 0.08
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.ready.connect(func() -> void:
		var spin := node.create_tween().set_loops()
		spin.tween_property(node, "rotation:y", TAU, 9.0).from(0.0))
	return node

## Золотий самоцвіт, видимий і крізь дерева.
static func gem_sprite(size: float) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.add_to_group(&"quest_mark")
	sprite.texture = texture("gem")
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.no_depth_test = true
	sprite.shaded = false
	sprite.render_priority = 2
	sprite.pixel_size = size / 64.0
	return sprite

## Плавно гойдати вузол угору-вниз довкола height.
static func bob(node: Node3D, height: float) -> void:
	node.ready.connect(func() -> void:
		var tween := node.create_tween().set_loops()
		tween.tween_property(node, "position:y", height + 0.18, 0.7).set_trans(Tween.TRANS_SINE)
		tween.tween_property(node, "position:y", height, 0.7).set_trans(Tween.TRANS_SINE))

static func sparkles() -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.amount = 6
	particles.lifetime = 1.8
	particles.randomness = 0.6
	particles.preprocess = 1.0
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(0.55, 0.05, 0.55)
	particles.position.y = 0.15
	particles.direction = Vector3.UP
	particles.spread = 6.0
	particles.gravity = Vector3.ZERO
	particles.initial_velocity_min = 0.35
	particles.initial_velocity_max = 0.75
	particles.scale_amount_min = 0.6
	particles.scale_amount_max = 1.1
	var quad := QuadMesh.new()
	quad.size = Vector2(0.17, 0.17)
	quad.material = _material("spark")
	particles.mesh = quad
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 0.75, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	particles.color_ramp = fade
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return particles

static func _material(kind: String) -> StandardMaterial3D:
	if not _materials.has(kind):
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_texture = texture(kind)
		if kind == "spark":
			material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			material.vertex_color_use_as_albedo = true
		_materials[kind] = material
	return _materials[kind]

## "ring", "gem", "spark", "chevron" (стрілка під ногами героя).
static func texture(kind: String) -> Texture2D:
	if not _textures.has(kind):
		var side := 128 if kind == "ring" else 64
		var image := Image.create(side, side, true, Image.FORMAT_RGBA8)
		for y in side:
			for x in side:
				var p := Vector2((x + 0.5) / side, (y + 0.5) / side) * 2.0 - Vector2.ONE
				var color := Color(0, 0, 0, 0)
				match kind:
					"ring":
						color = _ring_pixel(p)
					"gem":
						color = _gem_pixel(p)
					"spark":
						var glint := clampf((1.0 - sqrt(absf(p.x)) - sqrt(absf(p.y))) * 2.2 + (1.0 - p.length() * 3.0), 0.0, 1.0)
						color = Color(1.0, 0.9, 0.55, glint)
					"chevron":
						var d := absf(p.y + absf(p.x) * 0.9 - 0.1)
						var inside := float(absf(p.x) < 0.84)
						color = Color(DARK, _edge(0.28 - d, side) * inside * 0.9)
						color = color.blend(Color(GOLD, _edge(0.18 - d, side) * float(absf(p.x) < 0.76)))
				image.set_pixel(x, y, color)
		image.generate_mipmaps()
		_textures[kind] = ImageTexture.create_from_image(image)
	return _textures[kind]

## Згладжений край: 1 усередині (distance > 0), 0 зовні.
static func _edge(distance: float, side: int) -> float:
	return clampf(distance * side * 0.5 + 0.5, 0.0, 1.0)

static func _band(r: float, from: float, to: float, side: int) -> float:
	return _edge(r - from, side) * _edge(to - r, side)

static func _ring_pixel(p: Vector2) -> Color:
	var r := p.length()
	var color := Color(1.0, 0.82, 0.35, clampf(1.0 - r / 0.62, 0.0, 1.0) * 0.28)
	color = color.blend(Color(DARK, _band(r, 0.79, 0.98, 128) * 0.55))
	color = color.blend(Color(GOLD, _band(r, 0.83, 0.93, 128)))
	color = color.blend(Color(GOLD, _band(r, 0.6, 0.645, 128) * 0.85))
	# Шість маленьких ромбів-рун між кільцями.
	for i in 6:
		var angle := TAU * i / 6.0
		var q := (p - Vector2(cos(angle), sin(angle)) * 0.735).rotated(-angle)
		var m := absf(q.x) + absf(q.y) * 1.7
		color = color.blend(Color(DARK, _edge(0.13 - m, 128) * 0.7))
		color = color.blend(Color(1.0, 0.9, 0.5, _edge(0.085 - m, 128)))
	return color

static func _gem_pixel(p: Vector2) -> Color:
	var q := p / 0.8
	var m := absf(q.x) * 1.4 + absf(q.y)
	var color := Color(GOLD, clampf((1.3 - m) / 0.3, 0.0, 1.0) * 0.35)
	color = color.blend(Color(DARK, _edge(1.0 - m, 64)))
	var face := Color(1.0, 0.93, 0.55).lerp(Color(0.97, 0.55, 0.05), clampf(q.y * 0.7 + 0.5, 0.0, 1.0))
	if q.x < 0.0:
		face = face.lerp(Color.WHITE, 0.35 if q.y < 0.0 else 0.12)
	elif q.y > 0.0:
		face = face.darkened(0.18)
	return color.blend(Color(face, _edge(0.78 - m, 64)))
