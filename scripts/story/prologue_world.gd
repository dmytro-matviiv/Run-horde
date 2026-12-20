class_name PrologueWorld
extends RefCounted

## Декорації прологу (docs/СЮЖЕТ.md): поле перед брамою дерев'яної фортеці
## з вишитими стягами й рунними стовпами, коридор із кам'яними очима та
## тронна зала Вія з корінням і колонами. Три майданчики стоять окремо;
## видно лише той, де зараз герой.

const FIELD := Vector3(0, 0, 0)
const CORRIDOR := Vector3(200, 0, 0)
const HALL := Vector3(400, 0, 0)

const ENV := "res://assets/models/environment/"
const PROPS := "res://assets/models/haven/props/"
const GRAVE := "res://assets/models/graveyard/"
const RUNE_COLOR := Color(0.35, 0.95, 0.8)
const LINEN := Color(0.93, 0.89, 0.8)
const RED := Color(0.62, 0.09, 0.07)
const BLACK := Color(0.08, 0.06, 0.06)

static var _materials := {}

# --- матеріали й прості форми ---

## Камінь чи земля: колір + плями з шуму (триплан, щоб не тяглось).
static func rough(color: Color, grain: float = 0.35) -> StandardMaterial3D:
	var key := "%s|%.2f" % [color.to_html(), grain]
	if _materials.has(key):
		return _materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.97
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.frequency = 0.02
	noise.fractal_octaves = 3
	var texture := NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.noise = noise
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0 - grain, 1.0 - grain, 1.0 - grain))
	ramp.set_color(1, Color(1.08, 1.08, 1.08))
	texture.color_ramp = ramp
	material.albedo_texture = texture
	material.uv1_triplanar = true
	material.uv1_scale = Vector3(0.22, 0.22, 0.22)
	_materials[key] = material
	return material

static func glow(color: Color, energy: float = 1.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color * energy
	material.albedo_color.a = color.a
	return material

static func mesh(parent: Node3D, shape: Mesh, at: Vector3, material: Material, turn: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.material_override = material
	node.position = at
	node.rotation = turn
	parent.add_child(node)
	return node

static func box(parent: Node3D, size: Vector3, at: Vector3, material: Material, turn: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	return mesh(parent, shape, at, material, turn)

static func cylinder(parent: Node3D, top: float, bottom: float, height: float, at: Vector3, material: Material,
		sides: int = 10, turn: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = top
	shape.bottom_radius = bottom
	shape.height = height
	shape.radial_segments = sides
	shape.rings = 1
	return mesh(parent, shape, at, material, turn)

## Тверда перешкода (стіна, колона) — для героя, ворогів і карти проходу.
static func solid(parent: Node3D, size: Vector3, at: Vector3, turn: float = 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var volume := BoxShape3D.new()
	volume.size = size
	shape.shape = volume
	body.add_child(shape)
	body.position = at
	body.rotation.y = turn
	parent.add_child(body)
	return body

## Модель із набору: масштаб під потрібну висоту (або ширину) і на землю.
static func prop(parent: Node3D, path: String, at: Vector3, yaw: float, height: float) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var node := (load(path) as PackedScene).instantiate() as Node3D
	parent.add_child(node)
	var bounds := _bounds(node)
	var factor := height / maxf(bounds.size.y, 0.01)
	node.scale = Vector3.ONE * factor
	node.position = at + Vector3(0, -bounds.position.y * factor, 0)
	node.rotation.y = yaw
	return node

static func _bounds(node: Node3D) -> AABB:
	var inverse := node.global_transform.affine_inverse()
	var total := AABB()
	var first := true
	for child: Node in node.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		var box_in := inverse * part.global_transform * part.get_aabb()
		total = box_in if first else total.merge(box_in)
		first = false
	return total

## Те саме, що prop(), але з колізією за габаритом моделі: герой і друзі не заходять
## у візки, діжки, башти. cap — найбільша висота колізії; shrink — яку частку габариту
## займає перешкода (щоб не чіплялось за краї).
static func prop_solid(parent: Node3D, path: String, at: Vector3, yaw: float, height: float, shrink: float = 0.85, cap: float = 3.0) -> Node3D:
	var node := prop(parent, path, at, yaw, height)
	if node == null:
		return null
	var bounds := _bounds(node)
	var size := bounds.size * node.scale
	var tall := minf(maxf(size.y, 0.5), cap)
	var middle := (bounds.position + bounds.size * 0.5) * node.scale
	var body := solid(parent, Vector3(maxf(size.x * shrink, 0.3), tall, maxf(size.z * shrink, 0.3)), at, yaw)
	body.global_position = node.global_position + Basis(Vector3.UP, yaw) * Vector3(middle.x, 0.0, middle.z) + Vector3(0, tall * 0.5, 0)
	return node

## Нерухомі шматки з однаковим матеріалом зливаються в одну сітку: замість
## сотень команд малювання — по одній на матеріал (важливо для телефона).
static func merge(holder: Node3D, skip: Node = null) -> void:
	var tools := {}
	var gone: Array[MeshInstance3D] = []
	var inverse := holder.global_transform.affine_inverse()
	for child: Node in holder.find_children("*", "MeshInstance3D", true, false):
		if skip != null and (child == skip or skip.is_ancestor_of(child)):
			continue
		var part := child as MeshInstance3D
		var material := part.material_override as StandardMaterial3D
		if material == null or part.mesh == null or not part.visible:
			continue
		if not tools.has(material):
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[material] = tool
		(tools[material] as SurfaceTool).append_from(part.mesh, 0, inverse * part.global_transform)
		gone.append(part)
	for material: StandardMaterial3D in tools:
		var node := MeshInstance3D.new()
		node.mesh = (tools[material] as SurfaceTool).commit()
		node.material_override = material
		holder.add_child(node)
	for part: MeshInstance3D in gone:
		part.free()

static func still(parent: Node3D) -> Node3D:
	var node := Node3D.new()
	parent.add_child(node)
	return node

# --- вишиті стяги й руни (малюються кодом) ---

## Полотнище з хрестиковим орнаментом: ромби й гачки червоною і чорною ниткою.
static func embroidery(cloth_color: Color = LINEN, thread: Color = RED, dark: Color = BLACK) -> ImageTexture:
	var key := "embroidery|" + cloth_color.to_html() + thread.to_html()
	if _materials.has(key):
		return _materials[key]
	var image := Image.create(48, 112, false, Image.FORMAT_RGB8)
	image.fill(cloth_color)
	for y in 112:
		for x in 48:
			var cx := absi(x - 24)
			var border := x < 2 or x > 45
			var band := y < 26 or (y > 86 and y < 108)
			var cell_y := (y % 20) - 10
			var diamond := cx / 2 + absi(cell_y) / 2
			var colour := cloth_color
			if border:
				colour = thread
			elif band:
				var k := (cx / 2 + y / 2) % 6
				var m := absi((cx % 14) - 7) / 2 + absi((y % 14) - 7) / 2
				if m == 3:
					colour = thread
				elif m == 1:
					colour = dark
				elif k == 0 and m > 4:
					colour = thread
			elif y > 32 and y < 80:
				# Велика ружа-оберіг посередині.
				var r := cx / 2 + absi(y - 56) / 2
				if r == 11 or r == 7:
					colour = thread
				elif r == 9 or r <= 2:
					colour = dark
				elif r < 7 and (cx / 2 == absi(y - 56) / 2):
					colour = thread
			if diamond == 0 and y > 30 and y < 84 and cx > 17:
				colour = dark
			image.set_pixel(x, y, colour)
	var texture := ImageTexture.create_from_image(image)
	_materials[key] = texture
	return texture

## Стяг на жердині: полотно ледь колишеться.
static func banner(parent: Node3D, at: Vector3, yaw: float, height: float = 4.6, art: ImageTexture = null) -> Node3D:
	var holder := Node3D.new()
	holder.position = at
	holder.rotation.y = yaw
	parent.add_child(holder)
	var wood := rough(Color(0.3, 0.2, 0.12), 0.25)
	cylinder(holder, 0.07, 0.09, height, Vector3(0, height * 0.5, 0), wood, 7)
	cylinder(holder, 0.05, 0.05, 1.45, Vector3(0, height - 0.12, 0), wood, 6, Vector3(0, 0, PI * 0.5))
	var cloth := MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2(1.3, height * 0.62)
	quad.orientation = PlaneMesh.FACE_Z
	quad.subdivide_width = 6
	quad.subdivide_depth = 10
	cloth.mesh = quad
	var shader := Shader.new()
	shader.code = "shader_type spatial;\nrender_mode cull_disabled;\nuniform sampler2D art : source_color, filter_nearest;\n" \
		+ "void vertex() { float k = (0.5 - UV.y) ; VERTEX.z += sin(TIME * 2.1 + VERTEX.x * 2.4 + UV.y * 5.0) * 0.12 * UV.y; }\n" \
		+ "void fragment() { ALBEDO = texture(art, UV).rgb; ROUGHNESS = 0.9; }"
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("art", art if art != null else embroidery())
	cloth.material_override = material
	cloth.position = Vector3(0, height - 0.16 - height * 0.31, 0.06)
	holder.add_child(cloth)
	return holder

## Знак руни зі штрихів на площині.
static func rune_glyph(parent: Node3D, at: Vector3, yaw: float, size: float, index: int, material: Material) -> void:
	const GLYPHS := [
		[[0, -1, 0, 1], [0, 1, 0.55, 0.45], [0, 0.35, 0.55, -0.2]],
		[[-0.45, -1, -0.45, 1], [-0.45, 1, 0.45, 0.4], [-0.45, 0.2, 0.45, -1]],
		[[0, -1, 0, 1], [0, 0.1, -0.55, 0.9], [0, 0.1, 0.55, 0.9]],
		[[-0.45, -1, 0.45, 1], [0.45, -1, -0.45, 1], [-0.45, -1, -0.45, 1]],
		[[0, -1, 0.55, 0], [0.55, 0, 0, 1], [0, 1, -0.55, 0], [-0.55, 0, 0, -1]],
	]
	var holder := Node3D.new()
	holder.position = at
	holder.rotation.y = yaw
	parent.add_child(holder)
	for stroke: Array in GLYPHS[index % GLYPHS.size()]:
		var a := Vector2(float(stroke[0]), float(stroke[1])) * size * 0.5
		var b := Vector2(float(stroke[2]), float(stroke[3])) * size * 0.5
		var line := box(holder, Vector3(size * 0.09, a.distance_to(b), 0.04), Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, 0), material)
		line.rotation.z = -atan2(b.x - a.x, b.y - a.y)

## Рунний стовп-печать: сяє, доки не трісне. Повертає {"node", "top", "light", "glow"}.
static func rune_pillar(parent: Node3D, at: Vector3, light: bool) -> Dictionary:
	var holder := Node3D.new()
	holder.position = at
	parent.add_child(holder)
	var stone := rough(Color(0.45, 0.47, 0.5))
	cylinder(holder, 0.95, 1.15, 0.5, Vector3(0, 0.25, 0), stone, 8)
	cylinder(holder, 0.6, 0.72, 2.2, Vector3(0, 1.6, 0), stone, 8)
	var top := Node3D.new()
	top.position = Vector3(0, 2.7, 0)
	holder.add_child(top)
	cylinder(top, 0.42, 0.6, 1.9, Vector3(0, 0.95, 0), stone, 8)
	cylinder(top, 0.02, 0.55, 0.6, Vector3(0, 2.2, 0), stone, 8)
	var shine := glow(RUNE_COLOR)
	for i in 4:
		var yaw := PI * 0.5 * i
		var out := Vector3(sin(yaw), 0, cos(yaw))
		rune_glyph(holder, out * 0.68 + Vector3(0, 1.7, 0), yaw, 0.9, i, shine)
		rune_glyph(top, out * 0.53 + Vector3(0, 0.9, 0), yaw, 0.7, i + 2, shine)
	var lamp: OmniLight3D = null
	if light:
		lamp = OmniLight3D.new()
		lamp.light_color = RUNE_COLOR
		lamp.omni_range = 9.0
		lamp.light_energy = 1.6
		lamp.position = Vector3(0, 3.0, 0)
		holder.add_child(lamp)
		lamp.add_to_group(StoryPerf.LAMP_GROUP)
	merge(holder, top)
	merge(top)
	return {"node": holder, "top": top, "light": lamp, "glow": shine}

## Печать тріскає: спалах, верх ламається й валиться, руни гаснуть.
static func crack_pillar(pillar: Dictionary, fx_parent: Node3D) -> void:
	var top := pillar.top as Node3D
	var material := pillar.glow as StandardMaterial3D
	var tween := top.create_tween()
	tween.tween_property(material, "albedo_color", Color(1.6, 1.8, 1.7), 0.12)
	tween.tween_property(material, "albedo_color", Color(0.12, 0.14, 0.14), 0.45)
	tween.parallel().tween_property(top, "rotation:z", 1.35, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(top, "position", top.position + Vector3(-1.4, -2.2, 0.2), 0.9) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if pillar.light != null:
		tween.parallel().tween_property(pillar.light, "light_energy", 0.0, 0.5)
	var at: Vector3 = (pillar.node as Node3D).global_position
	Fx.puff(fx_parent, at + Vector3.UP * 2.8, Color(0.7, 0.75, 0.72), 2.6)
	AudioManager.play_at(&"stone_break", at, 6.0, 0.8)

## Жаровня з вогнем.
static func brazier(parent: Node3D, at: Vector3, light: bool) -> void:
	var iron := rough(Color(0.18, 0.16, 0.15), 0.2)
	solid(parent, Vector3(0.9, 1.5, 0.9), at + Vector3(0, 0.75, 0))
	cylinder(parent, 0.08, 0.12, 1.1, at + Vector3(0, 0.55, 0), iron, 7)
	cylinder(parent, 0.42, 0.22, 0.34, at + Vector3(0, 1.22, 0), iron, 8)
	cylinder(parent, 0.34, 0.34, 0.06, at + Vector3(0, 1.38, 0), glow(Color(1.0, 0.45, 0.1)), 8)
	var fire := Fx.make_particles("flame_01", Color(1.0, 0.6, 0.22), PerfSettings.scaled_count(12), 0.6, 0.75, true)
	fire.position = at + Vector3(0, 1.55, 0)
	fire.direction = Vector3.UP
	fire.spread = 14.0
	fire.initial_velocity_min = 0.5
	fire.initial_velocity_max = 1.3
	fire.gravity = Vector3.ZERO
	parent.add_child(fire)
	fire.emitting = true
	if light:
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.62, 0.3)
		lamp.omni_range = 11.0
		lamp.light_energy = 2.2
		lamp.position = at + Vector3(0, 2.0, 0)
		parent.add_child(lamp)
		lamp.add_to_group(StoryPerf.LAMP_GROUP)

# --- майданчики ---

## Поле битви. Повертає {"pillars": [...], "gate_doors": [2 вузли], "gate": Vector3}.
static func field(parent: Node3D) -> Dictionary:
	var earth := StoryDecor.textured("earth", 7.0, Color(0.82, 0.85, 0.9))
	var fixed := still(parent)
	box(fixed, Vector3(64, 1, 96), FIELD + Vector3(0, -0.5, -4), earth)
	solid(parent, Vector3(64, 1, 96), FIELD + Vector3(0, -0.5, -4))
	# Витоптана дорога від фортеці до гори.
	box(fixed, Vector3(5.5, 0.04, 62), FIELD + Vector3(0, 0.01, -3), StoryDecor.textured("flagstone", 6.0, Color(0.72, 0.66, 0.56)))
	for side: float in [-1.0, 1.0]:
		solid(parent, Vector3(2, 6, 70), FIELD + Vector3(side * 19.0, 3, -4))
		for i in 9:
			var z := 24.0 - i * 7.2
			# Раніше тут стояли ще й «rocks.glb», розтягнуті до 30 м плит: вони накривали
			# півполя, жаровні стояли всередині каменя. Лишаємо тільки сухі дерева.
			if i % 2 == 0:
				prop(parent, GRAVE + "dead_tree.glb", FIELD + Vector3(side * (19.5 + (i % 3)), 0, z), i * 1.7, 4.5)
	# Фортеця за спиною: брама, стіни, вежі, стяги.
	prop(parent, ENV + "Wooden Fortress Gate.glb", FIELD + Vector3(0, 0, 27), PI, 7.5)
	for side: float in [-1.0, 1.0]:
		prop(parent, ENV + "Wooden Wall.glb", FIELD + Vector3(side * 8.5, 0, 27.5), 0.0, 3.6)
		prop(parent, ENV + "Wooden Wall.glb", FIELD + Vector3(side * 14.5, 0, 26.5), side * 0.35, 3.6)
		prop_solid(parent, ENV + "Watch Tower.glb", FIELD + Vector3(side * 17.0, 0, 23), -side * 0.6, 8.0)
		banner(fixed, FIELD + Vector3(side * 5.2, 0, 23.0), PI, 5.2)
		banner(fixed, FIELD + Vector3(side * 12.0, 0, 21.0), PI + side * 0.2, 4.4)
		brazier(fixed, FIELD + Vector3(side * 7.0, 0, 16.0), true)
		brazier(fixed, FIELD + Vector3(side * 9.0, 0, -16.0), true)
	solid(parent, Vector3(42, 6, 2), FIELD + Vector3(0, 3, 27.0))
	# Рунні стовпи-печаті.
	var pillars := []
	for spot: Vector3 in [Vector3(-9, 0, 4), Vector3(9, 0, -2), Vector3(-11, 0, -13), Vector3(11, 0, -17)]:
		pillars.append(rune_pillar(parent, FIELD + spot, pillars.size() < 2))
		solid(parent, Vector3(1.8, 4, 1.8), FIELD + spot + Vector3(0, 2, 0))
	# Гора з брамою в підземелля.
	var rock := StoryDecor.textured("rock", 8.0, Color(0.6, 0.64, 0.8))
	for side: float in [-1.0, 1.0]:
		box(fixed, Vector3(16, 13, 6), FIELD + Vector3(side * 11.6, 6.5, -37), rock, Vector3(0, side * 0.12, side * 0.03))
		solid(parent, Vector3(16, 13, 6), FIELD + Vector3(side * 11.6, 6.5, -37), side * 0.12)
		cylinder(fixed, 0.4, 5.0, 8.0, FIELD + Vector3(side * 9.0, 15.5, -39.5), rock, 7)
		cylinder(fixed, 0.0, 2.6, 7.0, FIELD + Vector3(side * 5.4, 19.5, -39.0), rock, 6, Vector3(0, 0, -side * 0.14))
	box(fixed, Vector3(11, 10, 6), FIELD + Vector3(0, 13.0, -37), rock)
	cylinder(fixed, 0.0, 3.2, 8.0, FIELD + Vector3(0, 21.5, -39.0), rock, 7)
	var gate_eye := StoryGate.build(parent, fixed, FIELD + Vector3(0, 0, -34.0))
	var doors := []
	var wood := StoryDecor.textured("bark", 2.6, Color(0.55, 0.45, 0.42))
	for side: float in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.position = FIELD + Vector3(side * 3.6, 0, -34.2)
		parent.add_child(hinge)
		box(hinge, Vector3(3.6, 8.0, 0.5), Vector3(-side * 1.8, 4.0, 0), wood)
		_door_art(hinge, side)
		doors.append(hinge)
	_dress_field(parent, fixed)
	merge(fixed)
	for hinge: Node3D in doors:
		merge(hinge)
	var door_body := solid(parent, Vector3(7.4, 8, 0.8), FIELD + Vector3(0, 4, -34.2))
	return {"pillars": pillars, "doors": doors, "door_body": door_body, "gate": FIELD + Vector3(0, 0, -32.0),
		"gate_eye": gate_eye}

## Оздоба поля: трава, каміння, частокіл, багаття, вози, стяги, статуї-вартові,
## ліс на обрії та місяць.
static func _dress_field(parent: Node3D, fixed: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7021
	# Схил гори з брил — щоб не була пласкою стіною.
	var cliff: Array = []
	for side: float in [-1.0, 1.0]:
		for i in 46:
			var x := rng.randf_range(4.8, 20.0)
			var y := rng.randf_range(0.0, 13.5)
			var size := rng.randf_range(0.7, 1.7) * (1.5 if y < 2.0 else 1.0)
			var back := -35.3 if x < 13.0 else -34.6
			cliff.append([FIELD + Vector3(side * (x + size * 0.4), y, back + rng.randf_range(-0.6, 0.3) - y * 0.05), size])
		for i in 12:
			cliff.append([FIELD + Vector3(side * rng.randf_range(8.0, 20.0), rng.randf_range(12.5, 14.5), -36.2), rng.randf_range(1.4, 2.6)])
	StoryDecor.boulders(parent, cliff, StoryDecor.textured("rock", 3.5, Color(0.68, 0.72, 0.9)), 31)
	var grass: Array = []
	var stones: Array = []
	for i in 620:
		var side := -1.0 if i % 2 == 0 else 1.0
		grass.append(FIELD + Vector3(side * rng.randf_range(3.2, 18.0), 0.0, rng.randf_range(-31.0, 25.0)))
	for i in 46:
		var side := -1.0 if i % 2 == 0 else 1.0
		stones.append(FIELD + Vector3(side * rng.randf_range(4.0, 17.5), 0.0, rng.randf_range(-30.0, 22.0)))
	StoryDecor.tufts(parent, grass, 11)
	StoryDecor.rubble(parent, stones, 0.26, StoryDecor.textured("rock", 2.0, Color(0.85, 0.88, 0.96)), 12)
	var stake := StoryDecor.textured("bark", 1.6, Color(0.9, 0.78, 0.68))
	for side: float in [-1.0, 1.0]:
		# Частокіл, нахилений у бік орди.
		for row: float in [-24.0, -9.0, 10.0]:
			for i in 9:
				var at := FIELD + Vector3(side * (15.2 + rng.randf_range(-0.3, 0.3)), 0, row + i * 0.55)
				var lean := Vector3(rng.randf_range(-0.55, -0.35), 0, side * 0.18)
				cylinder(fixed, 0.02, 0.16, rng.randf_range(1.5, 2.2), at + Vector3(0, 0.8, 0), stake, 7, lean)
		for i in 7:
			prop(parent, ENV + "Pine Trees.glb", FIELD + Vector3(side * (25.0 + (i % 3) * 2.5), 0, 22.0 - i * 9.0), i * 2.1, 8.0 + (i % 3) * 1.6)
		prop_solid(parent, ENV + "Logs.glb", FIELD + Vector3(side * 13.0, 0, 14.0), side * 0.7, 1.1)
		prop_solid(parent, "res://assets/models/village/cart.glb", FIELD + Vector3(side * 10.5, 0, 19.0), side * 2.2, 1.7)
		for i in 3:
			prop_solid(parent, "res://assets/models/village/barrel.glb", FIELD + Vector3(side * (8.6 + i * 0.75), 0, 21.6 + (i % 2) * 0.7), i * 1.3, 1.05)
			prop_solid(parent, "res://assets/models/village/crate.glb", FIELD + Vector3(side * (13.4 + i * 0.8), 0, 18.0 - (i % 2) * 0.9), i * 0.9, 0.8)
		prop_solid(parent, PROPS + "WeaponStand.gltf", FIELD + Vector3(side * 6.4, 0, 20.0), side * 1.3, 1.5)
		# Багаття з іскрами й теплим світлом на землі.
		var fire_at := FIELD + Vector3(side * 12.5, 0, 6.0 if side < 0 else -5.0)
		prop_solid(parent, "res://assets/models/village/bonfire.glb", fire_at, 0.0, 0.7)
		var fire := Fx.make_particles("flame_01", Color(1.0, 0.6, 0.22), PerfSettings.scaled_count(16), 0.7, 1.15, true)
		fire.position = fire_at + Vector3(0, 0.55, 0)
		fire.direction = Vector3.UP
		fire.spread = 16.0
		fire.initial_velocity_min = 0.6
		fire.initial_velocity_max = 1.6
		fire.gravity = Vector3.ZERO
		parent.add_child(fire)
		fire.emitting = true
		StoryDecor.pool(fixed, fire_at, 5.0, Color(1.0, 0.55, 0.18, 0.5))
		StoryDecor.pool(fixed, FIELD + Vector3(side * 7.0, 0, 16.0), 4.2, Color(1.0, 0.6, 0.2, 0.42))
		StoryDecor.pool(fixed, FIELD + Vector3(side * 9.0, 0, -16.0), 4.2, Color(1.0, 0.6, 0.2, 0.42))
		# Синьо-золоті стяги варти.
		var royal := embroidery(Color(0.13, 0.2, 0.46), Color(0.95, 0.76, 0.3), Color(0.9, 0.92, 0.98))
		banner(fixed, FIELD + Vector3(side * 8.6, 0, 25.4), PI, 6.2, royal)
		banner(fixed, FIELD + Vector3(side * 14.0, 0, 12.0), PI - side * 0.5, 4.2, royal)
		# Бік орди: черепи на палях, кістки й чорно-червоні стяги.
		var dread := embroidery(Color(0.14, 0.09, 0.11), Color(0.75, 0.12, 0.08), Color(0.35, 0.95, 0.8))
		banner(fixed, FIELD + Vector3(side * 13.6, 0, -27.0), -side * 0.2, 5.6, dread)
		banner(fixed, FIELD + Vector3(side * 14.5, 0, -18.0), side * 0.4, 4.6, dread)
		for i in 3:
			prop_solid(parent, GRAVE + "post_skull.glb", FIELD + Vector3(side * (10.6 + i * 2.6), 0, -24.0 + (i % 2) * 3.0 - i * 1.5), -side * 1.2, 3.0)
			prop(parent, GRAVE + "ribcage.glb", FIELD + Vector3(side * (6.5 + i * 3.1), 0, -19.0 - i * 3.0), i * 1.9, 0.75)
		StoryDecor.crystals(fixed, FIELD + Vector3(side * 16.5, 0, -30.0), StoryDecor.VIOLET, 2.4)
		StoryDecor.crystals(fixed, FIELD + Vector3(side * 17.5, 0, -6.0), StoryDecor.TEAL, 1.5)
	# Двоє кам'яних велетнів-вартових біля брами під горою.
	for side: float in [-1.0, 1.0]:
		box(fixed, Vector3(3.2, 1.6, 3.2), FIELD + Vector3(side * 8.6, 0.8, -31.6), StoryDecor.textured("wall", 3.0))
		solid(parent, Vector3(3.2, 6, 3.2), FIELD + Vector3(side * 8.6, 3, -31.6))
	StoryDecor.statues(parent, [
		{"id": "warden", "at": FIELD + Vector3(-8.6, 1.6, -31.6), "yaw": 0.35, "size": 3.2},
		{"id": "warden", "at": FIELD + Vector3(8.6, 1.6, -31.6), "yaw": -0.35, "size": 3.2},
	], Color(0.8, 0.86, 0.98))
	# Місяць із сяйвом.
	var moon := glow(Color(0.86, 0.92, 1.0))
	moon.disable_fog = true
	var ball := SphereMesh.new()
	ball.radius = 6.0
	ball.height = 12.0
	var orb := mesh(parent, ball, FIELD + Vector3(-44, 46, -120), moon)
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	StoryDecor.motes(parent, FIELD + Vector3(0, 3.0, -4.0), Vector3(17, 2.5, 26), Color(0.55, 0.85, 1.0, 0.7), 80)

## Різьблення на стулці: половина великої картинки та її сяйво.
static func _door_art(hinge: Node3D, side: float) -> void:
	var half := Vector3(0.0 if side < 0.0 else 0.5, 0, 0)
	var face := StandardMaterial3D.new()
	face.albedo_texture = load(StoryDecor.TEX + "door.png")
	face.normal_enabled = true
	face.normal_texture = load(StoryDecor.TEX + "door_n.png")
	face.roughness = 0.62
	face.metallic = 0.2
	face.uv1_scale = Vector3(0.5, 1, 1)
	face.uv1_offset = half
	var quad := QuadMesh.new()
	quad.size = Vector2(3.6, 8.0)
	mesh(hinge, quad, Vector3(-side * 1.8, 4.0, 0.26), face)
	var light := StoryDecor.additive("door_glow", Color(0.6, 1.0, 0.85, 0.9)).duplicate() as StandardMaterial3D
	light.uv1_scale = face.uv1_scale
	light.uv1_offset = half
	mesh(hinge, quad, Vector3(-side * 1.8, 4.0, 0.29), light)
	var handle := TorusMesh.new()
	handle.inner_radius = 0.28
	handle.outer_radius = 0.42
	mesh(hinge, handle, Vector3(-side * 3.05, 2.4, 0.4), StoryDecor.textured("rock", 1.0, Color(1.6, 1.15, 0.4)), Vector3(PI * 0.5, 0, 0))

## Брама відчиняється: спершу Око розплющується й рве ланцюги, тоді
## стулки йдуть усередину і прохід вільний.
const GATE_DELAY := 2.4

static func open_gate(data: Dictionary, seconds: float) -> void:
	var delay := 0.0
	if data.has("gate_eye"):
		StoryGate.open_eye(data.gate_eye, 1.7)
		delay = GATE_DELAY
	var doors: Array = data.doors
	for i in doors.size():
		var hinge := doors[i] as Node3D
		var side := -1.0 if i == 0 else 1.0
		var tween := hinge.create_tween()
		tween.tween_interval(delay)
		if i == 0:
			tween.tween_callback(func() -> void:
				(data.door_body as StaticBody3D).collision_layer = 0
				AudioManager.play(&"stone_break", -1.0, 2.0, 0.5))
		tween.tween_property(hinge, "rotation:y", -side * 1.9, seconds) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

## Кам'яне око в стіні: повіки-півкулі розходяться, в очах спалахує світло.
static func stone_eye(parent: Node3D, at: Vector3, yaw: float) -> Dictionary:
	var holder := Node3D.new()
	holder.position = at
	holder.rotation.y = yaw
	parent.add_child(holder)
	var stone := rough(Color(0.36, 0.37, 0.38))
	var socket := TorusMesh.new()
	socket.inner_radius = 0.55
	socket.outer_radius = 0.95
	socket.rings = 16
	socket.ring_segments = 8
	mesh(holder, socket, Vector3.ZERO, stone, Vector3(PI * 0.5, 0, 0))
	var ball := SphereMesh.new()
	ball.radius = 0.52
	ball.height = 1.04
	ball.radial_segments = 16
	ball.rings = 8
	var iris := glow(Color(0.5, 1.0, 0.82))
	mesh(holder, ball, Vector3(0, 0, -0.18), rough(Color(0.62, 0.64, 0.6), 0.15))
	var pupil := SphereMesh.new()
	pupil.radius = 0.2
	pupil.height = 0.4
	mesh(holder, pupil, Vector3(0, 0, 0.3), iris)
	mesh(holder, pupil, Vector3(0, 0, 0.42), glow(Color(0.03, 0.08, 0.07))).scale = Vector3(0.35, 0.8, 0.3)
	var lids := []
	for side: float in [1.0, -1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(0, 0, -0.1)
		holder.add_child(pivot)
		var half := SphereMesh.new()
		half.radius = 0.66
		half.height = 0.66
		half.is_hemisphere = true
		half.radial_segments = 16
		half.rings = 6
		var lid := mesh(pivot, half, Vector3.ZERO, stone)
		if side < 0.0:
			lid.rotation.z = PI
		lids.append(pivot)
	return {"node": holder, "lids": lids, "open": 0.0}

static func set_eye(eye: Dictionary, open: float) -> void:
	eye.open = open
	var lids: Array = eye.lids
	(lids[0] as Node3D).rotation.x = -open * 1.35
	(lids[1] as Node3D).rotation.x = open * 1.35

## Коридор очей. Повертає {"eyes": [{eye..., "at", "dir"}], "cover": [Vector3], "start", "end"}.
static func corridor(parent: Node3D) -> Dictionary:
	var floor_stone := StoryDecor.textured("flagstone", 6.0, Color(0.92, 0.94, 1.0))
	var wall := StoryDecor.textured("wall", 5.0, Color(0.86, 0.86, 1.0))
	var trim := StoryDecor.textured("wall", 3.0, Color(0.6, 0.58, 0.72))
	var fixed := still(parent)
	box(fixed, Vector3(13, 1, 58), CORRIDOR + Vector3(0, -0.5, 0), floor_stone)
	solid(parent, Vector3(13, 1, 58), CORRIDOR + Vector3(0, -0.5, 0))
	for side: float in [-1.0, 1.0]:
		box(fixed, Vector3(1.6, 6.5, 58), CORRIDOR + Vector3(side * 6.9, 3.25, 0), wall)
		solid(parent, Vector3(1.6, 6.5, 58), CORRIDOR + Vector3(side * 6.9, 3.25, 0))
		for i in 10:
			var at := CORRIDOR + Vector3(side * 5.95, 0, 27.0 - i * 6.0)
			box(fixed, Vector3(0.7, 6.8, 1.1), at + Vector3(0, 3.4, 0), trim)
			box(fixed, Vector3(1.0, 0.5, 1.5), at + Vector3(0, 0.25, 0), trim)
			box(fixed, Vector3(1.0, 0.4, 1.5), at + Vector3(0, 6.7, 0), trim)
		for i in 4:
			brazier(fixed, CORRIDOR + Vector3(side * 5.2, 0, 22.0 - i * 13.0), i % 2 == (0 if side < 0 else 1))
	for z: float in [29.6, -29.6]:
		solid(parent, Vector3(13, 6, 1), CORRIDOR + Vector3(0, 3, z))
	box(fixed, Vector3(13, 6.5, 1), CORRIDOR + Vector3(0, 3.25, 29.6), wall)
	var eyes := []
	var cover: Array[Vector3] = []
	var places := [[12.0, -1.0], [3.0, 1.0], [-7.0, -1.0], [-16.0, 1.0]]
	for i in places.size():
		var z: float = places[i][0]
		var side: float = places[i][1]
		var at := CORRIDOR + Vector3(side * 5.9, 2.4, z)
		var eye := stone_eye(parent, at, -side * PI * 0.5)
		eye["at"] = at
		eye["dir"] = Vector3(-side, 0, 0)
		set_eye(eye, 0.0)
		eyes.append(eye)
		# Укриття: колона посеред коридору навпроти ока.
		var spot := CORRIDOR + Vector3(side * 1.6, 0, z + 1.0)
		cylinder(fixed, 0.8, 0.95, 3.4, spot + Vector3(0, 1.7, 0), wall, 12)
		cylinder(fixed, 1.1, 1.1, 0.35, spot + Vector3(0, 3.55, 0), trim, 12)
		cylinder(fixed, 1.15, 1.2, 0.3, spot + Vector3(0, 0.15, 0), trim, 12)
		solid(parent, Vector3(1.6, 3.4, 1.6), spot + Vector3(0, 1.7, 0))
		cover.append(spot)
	rune_glyph(fixed, CORRIDOR + Vector3(0, 3.6, -28.9), 0.0, 2.6, 2, glow(RUNE_COLOR, 0.8))
	_dress_corridor(parent, fixed)
	merge(fixed)
	return {"eyes": eyes, "cover": cover, "start": CORRIDOR + Vector3(0, 0, 25), "end": CORRIDOR + Vector3(0, 0, -25)}

## Оздоба коридору: статуї тих, хто зазирнув в очі, кристали, ланцюги,
## черепи, свічки, стяги з оком і стовпи світла.
static func _dress_corridor(parent: Node3D, fixed: Node3D) -> void:
	var specs: Array = []
	var poses := [[1.0, 24.0, "hit"], [-1.0, 18.0, "archer"], [1.0, 12.0, "mage"], [-1.0, 0.0, "shield"],
		[1.0, -6.0, "strike"], [-1.0, -18.0, "roll"], [1.0, -24.0, "plea"]]
	var base := StoryDecor.textured("wall", 2.0, Color(0.7, 0.68, 0.82))
	for pose: Array in poses:
		var at := CORRIDOR + Vector3(float(pose[0]) * 5.1, 0, float(pose[1]))
		box(fixed, Vector3(1.3, 0.35, 1.3), at + Vector3(0, 0.17, 0), base)
		solid(parent, Vector3(1.3, 3, 1.3), at + Vector3(0, 1.5, 0))
		specs.append({"id": pose[2], "at": at + Vector3(0, 0.35, 0), "yaw": -float(pose[0]) * PI * 0.5 + 0.2, "size": 1.12})
		StoryDecor.pool(fixed, at, 1.9, Color(0.35, 0.8, 1.0, 0.35))
	StoryDecor.statues(parent, specs, Color(0.9, 0.96, 1.0))
	var dread := embroidery(Color(0.2, 0.08, 0.3), Color(0.9, 0.72, 0.3), Color(0.35, 0.95, 0.8))
	var bones := [GRAVE + "skull_candle.glb", PROPS + "Vase_Rubble_Medium.gltf", GRAVE + "ribcage.glb", PROPS + "Chain_Coil.gltf", GRAVE + "candles.glb"]
	var heights := [0.55, 0.35, 0.7, 0.18, 0.6]
	var k := 0
	for side: float in [-1.0, 1.0]:
		for i in 9:
			var z := 24.0 - i * 6.0
			k += 1
			prop(parent, bones[k % bones.size()], CORRIDOR + Vector3(side * 5.3, 0, z + (1.9 if k % 2 == 0 else -1.9)), k * 1.3, heights[k % heights.size()])
			# Ланцюги гірляндами між пілястрами.
			StoryDecor.chain(parent, CORRIDOR + Vector3(side * 5.55, 6.3, z + 3.0), CORRIDOR + Vector3(side * 5.55, 6.3, z - 3.0), 1.1)
			if i % 3 == 1:
				banner(fixed, CORRIDOR + Vector3(side * 5.55, 0, z), -side * PI * 0.5, 5.6, dread)
			if i % 2 == 0:
				StoryDecor.crystals(fixed, CORRIDOR + Vector3(side * 5.6, 0, z - 2.6), StoryDecor.TEAL if (i / 2) % 2 == 0 else StoryDecor.VIOLET, 0.9)
		StoryDecor.candles(fixed, CORRIDOR + Vector3(side * 4.9, 0, 27.0), 7)
		StoryDecor.candles(fixed, CORRIDOR + Vector3(side * 4.9, 0, -27.0), 7)
		StoryDecor.crystals(fixed, CORRIDOR + Vector3(side * 4.6, 0, -28.4), StoryDecor.TEAL, 1.8)
	var stones: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 3107
	for i in 26:
		stones.append(CORRIDOR + Vector3((-1.0 if i % 2 == 0 else 1.0) * rng.randf_range(4.2, 5.8), 0, rng.randf_range(-27.0, 27.0)))
	StoryDecor.rubble(parent, stones, 0.17, StoryDecor.textured("rock", 1.6, Color(0.88, 0.86, 1.0)), 5)
	for z: float in [16.0, -2.0, -22.0]:
		StoryDecor.shaft(fixed, CORRIDOR + Vector3(-1.5 if z > 0 else 1.5, 0, z), 1.8, 9.0, Color(0.55, 0.8, 1.0, 0.16))
	StoryDecor.motes(parent, CORRIDOR + Vector3(0, 3.0, 0), Vector3(5.5, 2.6, 27), Color(0.5, 1.0, 0.85, 0.75), 90)

## Корінь: вигнута труба, що тоншає.
static func root(parent: Node3D, points: Array, radius: float, material: Material) -> void:
	var sides := 7
	var steps := 14
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in steps + 1:
		var t := float(i) / steps
		var centre := ViyFace._bezier(points, t)
		var tangent := (ViyFace._bezier(points, minf(t + 0.04, 1.0)) - ViyFace._bezier(points, maxf(t - 0.04, 0.0))).normalized()
		var side := tangent.cross(Vector3.UP if absf(tangent.y) < 0.95 else Vector3.RIGHT).normalized()
		var up := side.cross(tangent)
		var r := radius * (1.0 - 0.8 * t) * (1.0 + 0.16 * sin(t * 23.0))
		for j in sides:
			var a := TAU * j / sides
			var normal := side * cos(a) + up * sin(a)
			vertices.append(centre + normal * r)
			normals.append(normal)
	for i in steps:
		for j in sides:
			var a := i * sides + j
			var b := i * sides + (j + 1) % sides
			indices.append_array(PackedInt32Array([a, a + sides, b, b, a + sides, b + sides]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var tube := ArrayMesh.new()
	tube.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node := MeshInstance3D.new()
	node.mesh = tube
	node.material_override = material
	parent.add_child(node)

## Тронна зала. Повертає {"pillars": [...для ViyBoss], "throne", "entry", "center", "bearers": [Vector3], "floor": [плити]}.
static func hall(parent: Node3D) -> Dictionary:
	var floor_stone := StoryDecor.textured("flagstone", 6.6, Color(0.86, 0.9, 1.0))
	var wall := StoryDecor.textured("wall", 5.5, Color(0.72, 0.7, 0.92))
	var bark := StoryDecor.textured("bark", 2.8, Color(0.78, 0.66, 0.66))
	var fixed := still(parent)
	solid(parent, Vector3(40, 1, 40), HALL + Vector3(0, -0.5, 0))
	# Підлога з плит — щоб потім розсипатись.
	var slabs: Array[MeshInstance3D] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 4021
	for x in 6:
		for z in 6:
			var at := HALL + Vector3(-16.6 + x * 6.64, -0.45, -16.6 + z * 6.64)
			# Малюнок продовжується з плити на плиту, а під час падіння
			# лишається на своїй.
			var own := floor_stone.duplicate() as StandardMaterial3D
			own.uv1_offset = (at - HALL) * own.uv1_scale
			slabs.append(box(parent, Vector3(6.64, 0.9, 6.64), at, own))
	# Печать з оком посеред зали: сяє, доки підлога ціла.
	var disc := PlaneMesh.new()
	disc.size = Vector2.ONE * 19.0
	var seal := mesh(parent, disc, HALL + Vector3(0, 0.04, 0), StoryDecor.additive("seal", Color(0.75, 1.0, 0.95, 0.46)))
	seal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Стіни по колу: кам'яні брили різної висоти.
	for i in 26:
		var a := TAU * i / 26.0
		var at := HALL + Vector3(sin(a) * 18.6, 0, cos(a) * 18.6)
		var tall := rng.randf_range(7.0, 11.0)
		box(fixed, Vector3(5.0, tall, 2.6), at + Vector3(0, tall * 0.5, 0), wall, Vector3(0, a, rng.randf_range(-0.05, 0.05)))
		solid(parent, Vector3(5.0, 8, 2.6), at + Vector3(0, 4, 0), a)
		if i % 3 == 1:
			var inward := Vector3(-sin(a), 0, -cos(a))
			rune_glyph(fixed, at + inward * 1.45 + Vector3(0, 3.4, 0), atan2(inward.x, inward.z), 1.6, i, glow(RUNE_COLOR, 0.45))
	# Коріння з темряви вгорі.
	for i in 16:
		var a := TAU * i / 16.0 + 0.2
		var rim := HALL + Vector3(sin(a) * 17.6, 0, cos(a) * 17.6)
		var high := rim + Vector3(0, rng.randf_range(9.0, 12.0), 0)
		var mid := rim.lerp(HALL, 0.12) + Vector3(rng.randf_range(-1.5, 1.5), rng.randf_range(5.0, 8.0), 0)
		var low := rim.lerp(HALL, 0.05) + Vector3(rng.randf_range(-2.0, 2.0), 0.1, rng.randf_range(-2.0, 2.0))
		root(fixed, [high, mid, rim.lerp(HALL, 0.18) + Vector3(0, 2.0, 0), low], rng.randf_range(0.35, 0.75), bark)
	# Трон-гніздо Вія з коренів і сходинок.
	var throne := HALL + Vector3(0, 0, -12.0)
	for k in 3:
		cylinder(fixed, 4.6 - k * 0.7, 4.9 - k * 0.7, 0.14, throne + Vector3(0, 0.07 + k * 0.14 - 0.1, -1.2),
			StoryDecor.textured("flagstone", 3.0, Color(0.75, 0.62, 0.8)), 24)
	for i in 11:
		var a := lerpf(-2.1, 2.1, i / 10.0) + PI
		var base := throne + Vector3(sin(a) * 4.0, 0, cos(a) * 3.0)
		var tip := throne + Vector3(sin(a) * 2.2, rng.randf_range(7.0, 11.5), cos(a) * 1.5 - 2.0)
		root(fixed, [base, base + Vector3(0, 3.0, -0.8), tip + Vector3(sin(a) * 2.0, -2.0, -1.0), tip], rng.randf_range(0.45, 0.85), bark)
	# Колони-укриття від погляду.
	var pillars := []
	for spot: Vector3 in [Vector3(-6.5, 0, -3), Vector3(6.5, 0, -3), Vector3(-9.5, 0, 4), Vector3(9.5, 0, 4),
			Vector3(-3.4, 0, 3.6), Vector3(3.4, 0, 3.6)]:
		var holder := Node3D.new()
		holder.position = HALL + spot
		parent.add_child(holder)
		var stone := StoryDecor.textured("wall", 3.2, Color(0.95, 0.93, 1.05))
		var band := StoryDecor.textured("bark", 2.0, Color(0.85, 0.72, 0.7))
		cylinder(holder, 1.0, 1.2, 0.5, Vector3(0, 0.25, 0), stone, 12)
		cylinder(holder, 0.82, 0.92, 4.2, Vector3(0, 2.4, 0), stone, 12)
		cylinder(holder, 1.15, 0.9, 0.5, Vector3(0, 4.7, 0), stone, 12)
		cylinder(holder, 0.96, 0.96, 0.22, Vector3(0, 0.95, 0), band, 12)
		cylinder(holder, 0.9, 0.9, 0.22, Vector3(0, 3.85, 0), band, 12)
		rune_glyph(holder, Vector3(0, 2.6, 0.9), 0.0, 0.9, pillars.size(), glow(RUNE_COLOR, 0.5))
		merge(holder)
		var body := solid(parent, Vector3(1.8, 5, 1.8), HALL + spot + Vector3(0, 2.5, 0))
		pillars.append({"node": holder, "body": body, "pos": HALL + spot, "radius": 1.1, "hits": 3})
	# Свічки, черепи, ланцюги під стінами.
	for i in 14:
		var a := TAU * i / 14.0 + 0.45
		var at := HALL + Vector3(sin(a) * 15.6, 0, cos(a) * 15.6)
		var path: String = [GRAVE + "skull_candle.glb", PROPS + "Chain_Coil.gltf", GRAVE + "candles.glb", GRAVE + "ribcage.glb"][i % 4]
		prop(parent, path, at, a, 0.8 if i % 4 != 1 else 0.16)
	for side: float in [-1.0, 1.0]:
		brazier(fixed, HALL + Vector3(side * 12.5, 0, 9.0), true)
		brazier(fixed, HALL + Vector3(side * 11.0, 0, -10.0), true)
		banner(fixed, HALL + Vector3(side * 4.5, 0, 15.0), PI, 4.6)
	_dress_hall(parent, fixed, throne)
	merge(fixed)
	var bearers: Array[Vector3] = [HALL + Vector3(-9.0, 0, -10.0), HALL + Vector3(-7.5, 0, -6.0),
		HALL + Vector3(9.0, 0, -10.0), HALL + Vector3(7.5, 0, -6.0)]
	return {"pillars": pillars, "throne": throne, "entry": HALL + Vector3(0, 0, 14.0), "center": HALL,
		"bearers": bearers, "slabs": slabs, "seal": seal}

## Оздоба тронної зали: спинка трону, кам'яні велетні, великі кристали,
## люстри на ланцюгах, клітки, скарби, стяги, свічки й пилинки.
static func _dress_hall(parent: Node3D, fixed: Node3D, throne: Vector3) -> void:
	var stone := StoryDecor.textured("wall", 3.5, Color(0.62, 0.56, 0.8))
	var gold := StoryDecor.textured("wall", 2.0, Color(1.35, 1.02, 0.45))
	# Спинка трону: високі кам'яні зуби за Вієм із золотими поясками.
	for i in 7:
		var x := (i - 3) * 1.25
		var tall := 11.5 - absf(i - 3) * 1.6
		box(fixed, Vector3(1.05, tall, 0.8), throne + Vector3(x, tall * 0.5, -3.1 - absf(i - 3) * 0.1), stone)
		box(fixed, Vector3(1.15, 0.28, 0.9), throne + Vector3(x, tall - 1.2, -3.1 - absf(i - 3) * 0.1), gold)
		cylinder(fixed, 0.0, 0.7, 1.7, throne + Vector3(x, tall + 0.85, -3.1 - absf(i - 3) * 0.1), stone, 4)
	solid(parent, Vector3(9.5, 10, 1.0), throne + Vector3(0, 5, -3.3))
	for i in 9:
		prop(parent, "res://assets/models/dungeon/Skull.fbx", throne + Vector3(-3.6 + i * 0.9, 0.35, -1.9 - absf(i - 4) * 0.1), PI * 0.5, 0.42)
	# Стіни: пілястри, карниз і стяги.
	var dread := embroidery(Color(0.22, 0.06, 0.26), Color(0.95, 0.74, 0.28), Color(0.4, 1.0, 0.82))
	var crimson := embroidery(Color(0.42, 0.05, 0.08), Color(0.95, 0.76, 0.3), Color(0.12, 0.05, 0.06))
	for i in 26:
		var a := TAU * (i + 0.5) / 26.0
		var out := Vector3(sin(a), 0, cos(a))
		var at := HALL + out * 17.35
		cylinder(fixed, 0.34, 0.46, 6.8, at + Vector3(0, 3.4, 0), stone, 8)
		cylinder(fixed, 0.66, 0.4, 0.5, at + Vector3(0, 7.0, 0), stone, 8)
		box(fixed, Vector3(4.3, 0.45, 0.5), HALL + Vector3(sin(a), 0, cos(a)) * 17.5 + Vector3(0, 6.9, 0), stone, Vector3(0, a, 0))
		if i % 4 == 1:
			var on_wall := TAU * i / 26.0
			var spot := HALL + Vector3(sin(on_wall), 0, cos(on_wall)) * 16.9
			banner(fixed, spot, on_wall + PI, 6.4, dread if i % 8 == 1 else crimson)
	# Четверо кам'яних велетнів — ті, хто приходив до Вія раніше.
	var giants: Array = []
	for entry: Array in [[-7.6, -13.4, 0.55, "warden"], [7.6, -13.4, -0.55, "sage"],
			[-14.2, 0.5, 1.5, "champion"], [14.2, 0.5, -1.5, "huntress"]]:
		var at := HALL + Vector3(entry[0], 0, entry[1])
		box(fixed, Vector3(3.0, 1.0, 3.0), at + Vector3(0, 0.5, 0), stone)
		box(fixed, Vector3(3.3, 0.25, 3.3), at + Vector3(0, 1.1, 0), gold)
		solid(parent, Vector3(3.0, 6, 3.0), at + Vector3(0, 3, 0))
		StoryDecor.pool(fixed, at, 3.8, Color(0.6, 0.45, 1.0, 0.4))
		giants.append({"id": entry[3], "at": at + Vector3(0, 1.22, 0), "yaw": entry[2], "size": 2.9})
		# Кам'яний меч, увіткнутий у постамент перед велетнем.
		var front := at + Vector3(sin(float(entry[2])), 0, cos(float(entry[2]))) * 1.35
		var turn := Vector3(0, float(entry[2]), 0)
		box(fixed, Vector3(0.42, 3.1, 0.14), front + Vector3(0, 2.7, 0), stone, turn)
		box(fixed, Vector3(1.5, 0.2, 0.34), front + Vector3(0, 4.3, 0), gold, turn)
		box(fixed, Vector3(0.18, 0.8, 0.18), front + Vector3(0, 4.8, 0), stone, turn)
		cylinder(fixed, 0.17, 0.17, 0.28, front + Vector3(0, 5.3, 0), gold, 8)
	StoryDecor.statues(parent, giants, Color(0.92, 0.9, 1.08))
	# Великі кристали під стінами.
	var spots := [[0.9, StoryDecor.VIOLET, 3.2, true], [-0.9, StoryDecor.VIOLET, 3.2, true], [1.95, StoryDecor.TEAL, 2.5, false],
		[-1.95, StoryDecor.TEAL, 2.5, false], [2.55, StoryDecor.VIOLET, 2.0, false], [-2.55, StoryDecor.VIOLET, 2.0, false],
		[0.3, StoryDecor.TEAL, 1.7, false], [-0.3, StoryDecor.TEAL, 1.7, false]]
	for spot: Array in spots:
		var a := float(spot[0])
		var at := HALL + Vector3(sin(a), 0, cos(a)) * 15.8
		StoryDecor.crystals(fixed, at, spot[1], spot[2], spot[3])
		solid(parent, Vector3(1.6, 3, 1.6), at + Vector3(0, 1.5, 0))
	# Люстри зі свічками на ланцюгах.
	for at: Vector3 in [Vector3(-9.0, 8.2, -5.0), Vector3(9.0, 8.2, -5.0)]:
		var lamp := prop(parent, PROPS + "Chandelier.gltf", HALL + at, at.x, 3.0)
		if lamp != null:
			StoryDecor.chain(parent, HALL + at + Vector3(0, 3.0, 0), HALL + at + Vector3(0, 12.0, 0), 0.0, 1.8)
		var flame := glow(Color(1.0, 0.72, 0.3))
		for k in 8:
			var ring := TAU * k / 8.0
			cylinder(fixed, 0.0, 0.09, 0.3, HALL + at + Vector3(cos(ring) * 1.1, 1.0, sin(ring) * 1.1), flame, 6)
		StoryDecor.pool(fixed, HALL + Vector3(at.x, 0, at.z), 5.2, Color(1.0, 0.66, 0.26, 0.42))
	# Клітки з тими, хто чекав милості.
	for at: Vector3 in [Vector3(-13.0, 5.2, -8.0), Vector3(13.0, 5.2, -8.0), Vector3(-13.6, 4.6, 10.0), Vector3(13.6, 4.6, 10.0)]:
		prop_solid(parent, PROPS + "Cage_Small.gltf", HALL + at, at.z * 0.3, 2.2)
		prop(parent, GRAVE + "ribcage.glb", HALL + at + Vector3(0, 0.15, 0), at.x, 1.1)
		StoryDecor.chain(parent, HALL + at + Vector3(0, 2.2, 0), HALL + at + Vector3(0, 11.0, 0), 0.0, 1.6)
	# Скарби біля трону.
	for side: float in [-1.0, 1.0]:
		StoryDecor.coins(parent, throne + Vector3(side * 4.9, 0, 0.2), 1.6, 150)
		StoryDecor.coins(parent, throne + Vector3(side * 3.9, 0, 1.9), 0.8, 50)
		prop_solid(parent, "res://assets/models/dungeon/Chest_Gold.fbx", throne + Vector3(side * 5.6, 0, 1.6), -side * 2.2, 1.1)
		StoryDecor.pool(fixed, throne + Vector3(side * 5.2, 0, 0.6), 2.6, Color(1.0, 0.78, 0.3, 0.45))
		StoryDecor.candles(fixed, throne + Vector3(side * 3.6, 0, 2.6), 9)
		StoryDecor.candles(fixed, HALL + Vector3(side * 8.8, 0, 9.0), 8)
		StoryDecor.candles(fixed, HALL + Vector3(side * 15.2, 0, 4.5), 8)
		StoryDecor.shaft(fixed, HALL + Vector3(side * 8.0, 0, -9.0), 2.4, 13.0, Color(0.7, 0.55, 1.0, 0.16))
		StoryDecor.shaft(fixed, HALL + Vector3(side * 6.0, 0, 7.0), 2.0, 13.0, Color(0.45, 0.95, 0.85, 0.13))
	var stones: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 6113
	for i in 44:
		var a := rng.randf() * TAU
		stones.append(HALL + Vector3(sin(a), 0, cos(a)) * rng.randf_range(13.0, 16.8))
	StoryDecor.rubble(parent, stones, 0.22, StoryDecor.textured("rock", 1.8, Color(0.86, 0.82, 1.02)), 9)
	# Безодня під залою: сяйво далеко внизу (видно, коли підлога падає).
	StoryDecor.pool(parent, HALL + Vector3(0, -30.0, 0), 30.0, Color(0.25, 0.9, 0.75, 0.55))
	StoryDecor.pool(parent, HALL + Vector3(3, -34.0, 4), 42.0, Color(0.5, 0.25, 0.9, 0.55))
	for side: float in [-1.0, 1.0]:
		StoryDecor.pool(fixed, HALL + Vector3(side * 10.0, 0, 8.0), 4.6, Color(1.0, 0.66, 0.26, 0.34))
		StoryDecor.candles(fixed, HALL + Vector3(side * 10.4, 0, 12.6), 10)
	StoryDecor.motes(parent, HALL + Vector3(0, 4.0, 0), Vector3(15, 3.5, 15), Color(0.55, 1.0, 0.85, 0.8), 130)
	StoryDecor.motes(parent, throne + Vector3(0, 2.0, 2.0), Vector3(6, 2, 3), Color(1.0, 0.7, 0.3, 0.8), 40)

## Коріння піднімає зруйновану колону назад.
static func restore_pillar(entry: Dictionary, fx_parent: Node3D) -> void:
	if int(entry.hits) >= 3:
		return
	entry.hits = 3
	var node := entry.node as Node3D
	(entry.body as StaticBody3D).collision_layer = 1
	var tween := node.create_tween()
	tween.tween_property(node, "scale", Vector3.ONE, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(node, "rotation:z", 0.0, 0.5)
	Fx.puff(fx_parent, node.global_position + Vector3.UP * 0.5, Color(0.55, 0.45, 0.35), 2.6, 1.0)
	AudioManager.play_at(&"stone_break", node.global_position, -4.0, 0.6)

## Світна тріщина в підлозі: ламана смуга від from у бік yaw.
static func crack(parent: Node3D, from: Vector3, yaw: float, length: float, rng: RandomNumberGenerator) -> Node3D:
	var holder := Node3D.new()
	parent.add_child(holder)
	var shine := glow(Color(0.45, 1.0, 0.82))
	var at := from
	var turn := yaw
	var steps := int(length / 1.3)
	for i in steps:
		turn = yaw + rng.randf_range(-0.65, 0.65)
		var step := Vector3(sin(turn), 0, cos(turn)) * 1.3
		var width := 0.16 * (1.0 - float(i) / (steps + 1))
		box(holder, Vector3(width, 0.04, 1.38), at + step * 0.5 + Vector3(0, 0.03, 0), shine, Vector3(0, turn, 0))
		at += step
	return holder

## Колона тріскає під поглядом; на третьому разі розсипається.
static func damage_pillar(entry: Dictionary, fx_parent: Node3D) -> void:
	entry.hits = int(entry.hits) - 1
	var node := entry.node as Node3D
	var at := node.global_position
	Fx.puff(fx_parent, at + Vector3.UP * 2.5, Color(0.65, 0.65, 0.68), 2.0)
	AudioManager.play_at(&"stone_break", at, 2.0, 0.9 + 0.1 * int(entry.hits))
	if int(entry.hits) > 0:
		var tween := node.create_tween()
		tween.tween_property(node, "rotation:z", 0.04 * (3 - int(entry.hits)), 0.08)
		return
	(entry.body as StaticBody3D).collision_layer = 0
	var tween := node.create_tween()
	tween.tween_property(node, "scale", Vector3(1.15, 0.08, 1.15), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	Fx.puff(fx_parent, at + Vector3.UP * 0.6, Color(0.6, 0.6, 0.62), 3.4)
