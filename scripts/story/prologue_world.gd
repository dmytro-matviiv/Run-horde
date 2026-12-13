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
static func embroidery() -> ImageTexture:
	if _materials.has("embroidery"):
		return _materials["embroidery"]
	var image := Image.create(48, 112, false, Image.FORMAT_RGB8)
	image.fill(LINEN)
	for y in 112:
		for x in 48:
			var cx := absi(x - 24)
			var border := x < 2 or x > 45
			var band := y < 26 or (y > 86 and y < 108)
			var cell_y := (y % 20) - 10
			var diamond := cx / 2 + absi(cell_y) / 2
			var colour := LINEN
			if border:
				colour = RED
			elif band:
				var k := (cx / 2 + y / 2) % 6
				var m := absi((cx % 14) - 7) / 2 + absi((y % 14) - 7) / 2
				if m == 3:
					colour = RED
				elif m == 1:
					colour = BLACK
				elif k == 0 and m > 4:
					colour = RED
			elif y > 32 and y < 80:
				# Велика ружа-оберіг посередині.
				var r := cx / 2 + absi(y - 56) / 2
				if r == 11 or r == 7:
					colour = RED
				elif r == 9 or r <= 2:
					colour = BLACK
				elif r < 7 and (cx / 2 == absi(y - 56) / 2):
					colour = RED
			if diamond == 0 and y > 30 and y < 84 and cx > 17:
				colour = BLACK
			image.set_pixel(x, y, colour)
	var texture := ImageTexture.create_from_image(image)
	_materials["embroidery"] = texture
	return texture

## Стяг на жердині: полотно ледь колишеться.
static func banner(parent: Node3D, at: Vector3, yaw: float, height: float = 4.6) -> Node3D:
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
	material.set_shader_parameter("art", embroidery())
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
	cylinder(parent, 0.08, 0.12, 1.1, at + Vector3(0, 0.55, 0), iron, 7)
	cylinder(parent, 0.42, 0.22, 0.34, at + Vector3(0, 1.22, 0), iron, 8)
	cylinder(parent, 0.34, 0.34, 0.06, at + Vector3(0, 1.38, 0), glow(Color(1.0, 0.45, 0.1)), 8)
	var fire := Fx.make_particles("flame_01", Color(1.0, 0.6, 0.22), 12, 0.6, 0.75, true)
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

# --- майданчики ---

## Поле битви. Повертає {"pillars": [...], "gate_doors": [2 вузли], "gate": Vector3}.
static func field(parent: Node3D) -> Dictionary:
	var earth := rough(Color(0.19, 0.17, 0.13), 0.45)
	var fixed := still(parent)
	box(fixed, Vector3(64, 1, 96), FIELD + Vector3(0, -0.5, -4), earth)
	solid(parent, Vector3(64, 1, 96), FIELD + Vector3(0, -0.5, -4))
	# Витоптана дорога від фортеці до гори.
	box(fixed, Vector3(5.5, 0.04, 62), FIELD + Vector3(0, 0.01, -3), rough(Color(0.27, 0.22, 0.16), 0.3))
	for side: float in [-1.0, 1.0]:
		solid(parent, Vector3(2, 6, 70), FIELD + Vector3(side * 19.0, 3, -4))
		for i in 9:
			var z := 24.0 - i * 7.2
			prop(parent, GRAVE + ("dead_tree.glb" if i % 2 == 0 else "rocks.glb"),
				FIELD + Vector3(side * (19.5 + (i % 3)), 0, z), i * 1.7, 4.5 if i % 2 == 0 else 1.8)
	# Фортеця за спиною: брама, стіни, вежі, стяги.
	prop(parent, ENV + "Wooden Fortress Gate.glb", FIELD + Vector3(0, 0, 27), PI, 7.5)
	for side: float in [-1.0, 1.0]:
		prop(parent, ENV + "Wooden Wall.glb", FIELD + Vector3(side * 8.5, 0, 27.5), 0.0, 3.6)
		prop(parent, ENV + "Wooden Wall.glb", FIELD + Vector3(side * 14.5, 0, 26.5), side * 0.35, 3.6)
		prop(parent, ENV + "Watch Tower.glb", FIELD + Vector3(side * 17.0, 0, 23), -side * 0.6, 8.0)
		banner(fixed, FIELD + Vector3(side * 5.2, 0, 23.0), PI, 5.2)
		banner(fixed, FIELD + Vector3(side * 12.0, 0, 21.0), PI + side * 0.2, 4.4)
		brazier(fixed, FIELD + Vector3(side * 7.0, 0, 16.0), true)
		brazier(fixed, FIELD + Vector3(side * 9.0, 0, -16.0), true)
	solid(parent, Vector3(42, 6, 2), FIELD + Vector3(0, 3, 29))
	# Рунні стовпи-печаті.
	var pillars := []
	for spot: Vector3 in [Vector3(-9, 0, 4), Vector3(9, 0, -2), Vector3(-11, 0, -13), Vector3(11, 0, -17)]:
		pillars.append(rune_pillar(parent, FIELD + spot, pillars.size() < 2))
		solid(parent, Vector3(1.8, 4, 1.8), FIELD + spot + Vector3(0, 2, 0))
	# Гора з брамою в підземелля.
	var rock := rough(Color(0.2, 0.2, 0.23), 0.5)
	for side: float in [-1.0, 1.0]:
		box(fixed, Vector3(16, 13, 6), FIELD + Vector3(side * 11.6, 6.5, -37), rock, Vector3(0, side * 0.12, side * 0.03))
		solid(parent, Vector3(16, 13, 6), FIELD + Vector3(side * 11.6, 6.5, -37), side * 0.12)
		cylinder(fixed, 0.4, 5.0, 8.0, FIELD + Vector3(side * 8.0, 15.5, -38), rock, 7)
		brazier(fixed, FIELD + Vector3(side * 4.6, 0, -32.5), false)
	box(fixed, Vector3(9, 5, 6), FIELD + Vector3(0, 10.5, -37), rock)
	cylinder(fixed, 0.5, 7.0, 9.0, FIELD + Vector3(0, 17.0, -38), rock, 7)
	rune_glyph(fixed, FIELD + Vector3(0, 10.2, -33.9), 0.0, 2.4, 4, glow(RUNE_COLOR, 0.8))
	var doors := []
	var wood := rough(Color(0.16, 0.13, 0.12), 0.3)
	for side: float in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.position = FIELD + Vector3(side * 3.6, 0, -34.2)
		parent.add_child(hinge)
		box(hinge, Vector3(3.6, 8.0, 0.5), Vector3(-side * 1.8, 4.0, 0), wood)
		for k in 3:
			box(hinge, Vector3(3.7, 0.22, 0.62), Vector3(-side * 1.8, 1.4 + k * 2.5, 0), rough(Color(0.25, 0.24, 0.24), 0.2))
		doors.append(hinge)
	merge(fixed)
	for hinge: Node3D in doors:
		merge(hinge)
	var door_body := solid(parent, Vector3(7.4, 8, 0.8), FIELD + Vector3(0, 4, -34.2))
	return {"pillars": pillars, "doors": doors, "door_body": door_body, "gate": FIELD + Vector3(0, 0, -32.0)}

## Брама відчиняється: стулки всередину, прохід вільний.
static func open_gate(data: Dictionary, seconds: float) -> void:
	var doors: Array = data.doors
	for i in doors.size():
		var hinge := doors[i] as Node3D
		var side := -1.0 if i == 0 else 1.0
		hinge.create_tween().tween_property(hinge, "rotation:y", -side * 1.9, seconds) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	(data.door_body as StaticBody3D).collision_layer = 0
	AudioManager.play(&"stone_break", -1.0, 2.0, 0.5)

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
	var floor_stone := rough(Color(0.22, 0.22, 0.24), 0.35)
	var wall := rough(Color(0.27, 0.27, 0.3), 0.45)
	var fixed := still(parent)
	box(fixed, Vector3(13, 1, 58), CORRIDOR + Vector3(0, -0.5, 0), floor_stone)
	solid(parent, Vector3(13, 1, 58), CORRIDOR + Vector3(0, -0.5, 0))
	for side: float in [-1.0, 1.0]:
		box(fixed, Vector3(1.6, 6.5, 58), CORRIDOR + Vector3(side * 6.9, 3.25, 0), wall)
		solid(parent, Vector3(1.6, 6.5, 58), CORRIDOR + Vector3(side * 6.9, 3.25, 0))
		for i in 10:
			box(fixed, Vector3(0.7, 6.8, 1.1), CORRIDOR + Vector3(side * 5.95, 3.4, 27.0 - i * 6.0), rough(Color(0.2, 0.2, 0.22)))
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
		cylinder(fixed, 0.8, 0.95, 3.4, spot + Vector3(0, 1.7, 0), rough(Color(0.33, 0.33, 0.35)), 10)
		cylinder(fixed, 1.1, 1.1, 0.35, spot + Vector3(0, 3.55, 0), rough(Color(0.25, 0.25, 0.27)), 10)
		solid(parent, Vector3(1.6, 3.4, 1.6), spot + Vector3(0, 1.7, 0))
		cover.append(spot)
	rune_glyph(fixed, CORRIDOR + Vector3(0, 3.6, -28.9), 0.0, 2.6, 2, glow(RUNE_COLOR, 0.8))
	merge(fixed)
	return {"eyes": eyes, "cover": cover, "start": CORRIDOR + Vector3(0, 0, 25), "end": CORRIDOR + Vector3(0, 0, -25)}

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
	var floor_stone := rough(Color(0.2, 0.21, 0.22), 0.4)
	var wall := rough(Color(0.17, 0.17, 0.2), 0.5)
	var bark := rough(Color(0.2, 0.14, 0.09), 0.5)
	var fixed := still(parent)
	solid(parent, Vector3(40, 1, 40), HALL + Vector3(0, -0.5, 0))
	# Підлога з плит — щоб потім розсипатись.
	var slabs: Array[MeshInstance3D] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 4021
	for x in 6:
		for z in 6:
			var at := HALL + Vector3(-16.6 + x * 6.64, -0.45, -16.6 + z * 6.64)
			slabs.append(box(parent, Vector3(6.6, 0.9, 6.6), at, floor_stone))
	# Рунне коло посеред зали.
	var circle := TorusMesh.new()
	circle.inner_radius = 8.3
	circle.outer_radius = 8.55
	circle.rings = 64
	circle.ring_segments = 3
	var seal := mesh(parent, circle, HALL + Vector3(0, -0.03, 0), glow(RUNE_COLOR, 0.55))
	seal.scale.y = 0.2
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
		cylinder(fixed, 4.6 - k * 0.7, 4.9 - k * 0.7, 0.14, throne + Vector3(0, 0.07 + k * 0.001, -1.2), rough(Color(0.24, 0.24, 0.27)), 20)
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
		var stone := rough(Color(0.34, 0.35, 0.38))
		cylinder(holder, 1.0, 1.2, 0.5, Vector3(0, 0.25, 0), stone, 9)
		cylinder(holder, 0.82, 0.92, 4.2, Vector3(0, 2.4, 0), stone, 9)
		cylinder(holder, 1.15, 0.9, 0.5, Vector3(0, 4.7, 0), stone, 9)
		rune_glyph(holder, Vector3(0, 2.6, 0.9), 0.0, 0.9, pillars.size(), glow(RUNE_COLOR, 0.5))
		merge(holder)
		var body := solid(parent, Vector3(1.8, 5, 1.8), HALL + spot + Vector3(0, 2.5, 0))
		pillars.append({"node": holder, "body": body, "pos": HALL + spot, "radius": 1.1, "hits": 3})
	# Свічки, черепи, ланцюги під стінами.
	for i in 14:
		var a := TAU * i / 14.0 + 0.45
		var at := HALL + Vector3(sin(a) * 15.6, 0, cos(a) * 15.6)
		var path: String = [GRAVE + "skull_candle.glb", PROPS + "Chain_Coil.gltf", GRAVE + "candles.glb", GRAVE + "ribcage.glb"][i % 4]
		prop(parent, path, at, a, 0.8 if i % 4 != 1 else 0.5)
	for side: float in [-1.0, 1.0]:
		brazier(fixed, HALL + Vector3(side * 12.5, 0, 9.0), true)
		brazier(fixed, HALL + Vector3(side * 11.0, 0, -10.0), true)
		banner(fixed, HALL + Vector3(side * 4.5, 0, 15.0), PI, 4.6)
	merge(fixed)
	var bearers: Array[Vector3] = [HALL + Vector3(-9.0, 0, -10.0), HALL + Vector3(-7.5, 0, -6.0),
		HALL + Vector3(9.0, 0, -10.0), HALL + Vector3(7.5, 0, -6.0)]
	return {"pillars": pillars, "throne": throne, "entry": HALL + Vector3(0, 0, 14.0), "center": HALL,
		"bearers": bearers, "slabs": slabs, "seal": seal}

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
