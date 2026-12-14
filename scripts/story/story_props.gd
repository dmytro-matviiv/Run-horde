class_name StoryProps
extends RefCounted

## Реквізит сюжету, складений із простих форм і готових моделей: крижана брила
## з листом, грибне коло сновид, напис на постаменті статуї.

static func _mesh(root: Node3D, mesh: Mesh, material: Material, at: Vector3, turn: Vector3 = Vector3.ZERO,
		size: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.rotation = turn
	node.scale = size
	root.add_child(node)
	return node

static func _flat(color: Color, rough: float = 0.85) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = rough
	if color.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material

static func _glow(at: Vector3, color: Color, size: float) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.texture = load("res://assets/textures/story/glow_spot.png")
	sprite.modulate = color
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.pixel_size = size / 256.0
	sprite.position = at
	return sprite

## Брила льоду на прилавку Твердислава: усередині згорнутий лист, на грані — руна.
static func ice_block() -> Node3D:
	var root := Node3D.new()
	root.name = "IceLetter"
	var table := BoxMesh.new()
	table.size = Vector3(1.0, 0.75, 0.75)
	_mesh(root, table, StoryDecor.textured("bark", 0.8, Color(0.8, 0.62, 0.45)), Vector3(0, 0.375, 0))
	var sheet := BoxMesh.new()
	sheet.size = Vector3(0.34, 0.06, 0.24)
	_mesh(root, sheet, _flat(Color(0.93, 0.86, 0.66)), Vector3(0, 0.98, 0), Vector3(0.1, 0.5, 0.06))
	var ice := BoxMesh.new()
	ice.size = Vector3(0.62, 0.5, 0.5)
	var frost := _flat(Color(0.62, 0.86, 1.0, 0.38), 0.08)
	frost.emission_enabled = true
	frost.emission = Color(0.25, 0.5, 0.85)
	frost.emission_energy_multiplier = 0.5
	_mesh(root, ice, frost, Vector3(0, 1.0, 0), Vector3(0.0, 0.35, 0.0))
	var chip := StoryDecor.rock_mesh()
	for i in 5:
		var angle := TAU * i / 5.0 + 0.4
		_mesh(root, chip, frost, Vector3(cos(angle) * 0.34, 0.8 + 0.04 * (i % 2), sin(angle) * 0.28),
			Vector3(i, i * 2.0, 0), Vector3.ONE * 0.1)
	var rune := _glow(Vector3(0, 1.02, 0.3), Color(1.0, 0.82, 0.35, 0.95), 0.45)
	root.add_child(rune)
	var light := OmniLight3D.new()
	light.light_color = Color(0.55, 0.8, 1.0)
	light.light_energy = 1.2
	light.omni_range = 3.5
	light.position.y = 1.4
	root.add_child(light)
	# Лід тане: краплі падають на прилавок і на землю.
	var drips := CPUParticles3D.new()
	drips.amount = 10
	drips.lifetime = 0.7
	var drop := SphereMesh.new()
	drop.radius = 0.014
	drop.height = 0.045
	drop.radial_segments = 4
	drop.rings = 2
	drop.material = _flat(Color(0.7, 0.9, 1.0))
	drips.mesh = drop
	drips.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	drips.emission_box_extents = Vector3(0.3, 0.02, 0.25)
	drips.direction = Vector3.DOWN
	drips.spread = 4.0
	drips.initial_velocity_min = 0.1
	drips.initial_velocity_max = 0.3
	drips.position.y = 0.76
	root.add_child(drips)
	return root

## Грибне коло, куди сходяться сновиди: гриби, спори, тьмяне світло.
static func sleep_ring(radius: float) -> Node3D:
	var root := Node3D.new()
	root.name = "SleepRing"
	var mush: Mesh = load("res://assets/world/veg/mush_l0.res")
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	for i in 16:
		var angle := TAU * i / 16.0 + rng.randf_range(-0.12, 0.12)
		var away := radius + rng.randf_range(-0.25, 0.25)
		var holder := Node3D.new()
		holder.position = Vector3(cos(angle) * away, 0.0, sin(angle) * away)
		root.add_child(holder)
		var node := MeshInstance3D.new()
		node.mesh = mush
		var box := mush.get_aabb()
		var height := rng.randf_range(0.35, 0.95)
		var scale_ := height / maxf(box.size.y, 0.01)
		node.scale = Vector3.ONE * scale_
		node.position.y = -box.position.y * scale_
		node.rotation.y = rng.randf() * TAU
		holder.add_child(node)
		if i % 4 == 0:
			holder.add_child(_glow(Vector3(0, height + 0.1, 0), Color(0.55, 0.95, 0.5, 0.7), 0.7))
	for i in 3:
		var light := OmniLight3D.new()
		light.light_color = Color(0.55, 0.95, 0.55) if i % 2 == 0 else Color(0.7, 0.45, 0.95)
		light.light_energy = 1.3
		light.omni_range = radius * 1.8
		var angle := TAU * i / 3.0
		light.position = Vector3(cos(angle) * radius * 0.6, 1.2, sin(angle) * radius * 0.6)
		root.add_child(light)
	var spores := CPUParticles3D.new()
	spores.amount = 60
	spores.lifetime = 4.0
	spores.preprocess = 3.0
	var mote := SphereMesh.new()
	mote.radius = 0.025
	mote.height = 0.05
	mote.radial_segments = 4
	mote.rings = 2
	var lit := StandardMaterial3D.new()
	lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lit.albedo_color = Color(0.75, 1.0, 0.6)
	mote.material = lit
	spores.mesh = mote
	spores.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	spores.emission_sphere_radius = radius
	spores.direction = Vector3.UP
	spores.spread = 25.0
	spores.gravity = Vector3(0, 0.05, 0)
	spores.initial_velocity_min = 0.1
	spores.initial_velocity_max = 0.35
	spores.position.y = 0.3
	root.add_child(spores)
	return root

## Напис на постаменті: імена, які читає Мирко.
static func inscription() -> Node3D:
	var root := Node3D.new()
	var plate := BoxMesh.new()
	plate.size = Vector3(1.6, 0.56, 0.05)
	_mesh(root, plate, _flat(Color(0.2, 0.19, 0.22), 0.6), Vector3(0, 0.36, 0.97))
	var text := Label3D.new()
	text.text = "РУННА ВАРТА\nСвятослав · Лада · Северин\nі Страж із руною\nне повернулись"
	text.font_size = 40
	text.pixel_size = 0.0022
	text.outline_size = 6
	text.modulate = Color(0.95, 0.82, 0.5)
	text.position = Vector3(0, 0.36, 1.0)
	root.add_child(text)
	return root
