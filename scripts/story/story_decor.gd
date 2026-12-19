class_name StoryDecor
extends RefCounted

## Оздоблення залів прологу: камінь із власними текстурами, кристали,
## світляні плями та стовпи, свічки, ланцюги, статуї скам'янілих воїнів,
## трава й каміння. Усе нерухоме зливається в кілька сіток (телефон).

const TEX := "res://assets/textures/story/"
const TEAL := Color(0.3, 1.0, 0.8)
const VIOLET := Color(0.66, 0.4, 1.0)
const EMBER := Color(1.0, 0.6, 0.25)
const GOLD := Color(1.0, 0.82, 0.4)

static var _cache := {}

# --- матеріали ---

## Камінь, земля чи кора: текстура з проєкцією з трьох боків і рельєфом.
## meters — скільки метрів займає один повтор.
static func textured(name: String, meters: float, tint: Color = Color.WHITE) -> StandardMaterial3D:
	var key := "t|%s|%.1f|%s" % [name, meters, tint.to_html()]
	if _cache.has(key):
		return _cache[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.albedo_texture = load(TEX + name + ".png")
	material.normal_enabled = true
	material.normal_texture = load(TEX + name + "_n.png")
	material.normal_scale = 1.0
	material.roughness = 0.92
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE / meters
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_cache[key] = material
	return material

## Світло, намальоване площиною: додається до того, що під ним.
static func additive(texture: String, color: Color) -> StandardMaterial3D:
	var key := "a|%s|%s" % [texture, color.to_html()]
	if _cache.has(key):
		return _cache[key]
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_texture = load(TEX + texture + ".png")
	material.albedo_color = color
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_cache[key] = material
	return material

static func _vivid() -> StandardMaterial3D:
	if not _cache.has("vivid"):
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_cache["vivid"] = material
	return _cache["vivid"]

static func _quiet(node: GeometryInstance3D) -> void:
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# --- світло ---

## Пляма світла на підлозі (замість справжньої лампи — майже безкоштовно).
static func pool(parent: Node3D, at: Vector3, radius: float, color: Color) -> MeshInstance3D:
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE * radius * 2.0
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.material_override = additive("glow_spot", color)
	node.position = at + Vector3(0, 0.05 + randf() * 0.012, 0)
	_quiet(node)
	parent.add_child(node)
	return node

## Стовп світла з темряви вгорі.
static func shaft(parent: Node3D, at: Vector3, radius: float, height: float, color: Color) -> void:
	var tube := CylinderMesh.new()
	tube.top_radius = radius * 0.45
	tube.bottom_radius = radius
	tube.height = height
	tube.radial_segments = 20
	tube.rings = 1
	tube.cap_top = false
	tube.cap_bottom = false
	var node := MeshInstance3D.new()
	node.mesh = tube
	node.material_override = additive("shaft", Color(color.r, color.g, color.b, color.a * 0.55))
	node.position = at + Vector3(0, height * 0.5, 0)
	node.rotation.z = 0.09
	_quiet(node)
	parent.add_child(node)
	pool(parent, at, radius * 1.5, Color(color.r, color.g, color.b, color.a * 0.9))

## Пилинки, що висять у повітрі.
static func motes(parent: Node3D, at: Vector3, extents: Vector3, color: Color, amount: int) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.11, 0.11)
	var material := additive("glow_spot", color).duplicate() as StandardMaterial3D
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	quad.material = material
	var dust := CPUParticles3D.new()
	dust.mesh = quad
	dust.amount = PerfSettings.scaled_count(amount)
	dust.lifetime = 9.0
	dust.preprocess = 9.0
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = extents
	dust.direction = Vector3(0.3, 1.0, 0.1)
	dust.spread = 70.0
	dust.gravity = Vector3.ZERO
	dust.initial_velocity_min = 0.06
	dust.initial_velocity_max = 0.25
	dust.scale_amount_min = 0.4
	dust.scale_amount_max = 1.3
	dust.position = at
	_quiet(dust)
	parent.add_child(dust)

# --- кристали ---

static func _crystal(tool: SurfaceTool, base: Transform3D, radius: float, height: float, color: Color) -> void:
	var low := color.darkened(0.62)
	var mid := color
	var tip := color.lightened(0.65)
	var ring_low: Array[Vector3] = []
	var ring_high: Array[Vector3] = []
	for i in 6:
		var a := TAU * i / 6.0
		ring_low.append(base * Vector3(cos(a) * radius * 0.75, 0.0, sin(a) * radius * 0.75))
		ring_high.append(base * Vector3(cos(a) * radius, height * 0.72, sin(a) * radius))
	var top := base * Vector3(0, height, 0)
	for i in 6:
		var j := (i + 1) % 6
		# Грані через одну світліші — видно, що це кристал.
		var shade := 1.0 if i % 2 == 0 else 0.72
		for pair: Array in [[ring_low[i], low], [ring_high[j], mid], [ring_high[i], mid],
				[ring_low[i], low], [ring_low[j], low], [ring_high[j], mid],
				[ring_high[i], mid], [ring_high[j], mid], [top, tip]]:
			var tone: Color = pair[1]
			tool.set_color(Color(tone.r * shade, tone.g * shade, tone.b * shade))
			tool.add_vertex(pair[0])

## Жмут кристалів із плямою світла; light — ще й справжня лампа.
static func crystals(parent: Node3D, at: Vector3, color: Color, size: float, light: bool = false, seed_: int = 0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_ + int(at.x * 31.0) + int(at.z * 17.0)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_crystal(tool, Transform3D.IDENTITY, size * 0.22, size * 1.25, color)
	for i in 6:
		var a := TAU * i / 6.0 + rng.randf_range(-0.3, 0.3)
		var lean := rng.randf_range(0.35, 0.75)
		var basis_ := Basis(Vector3(sin(a), 0, -cos(a)), -lean)
		var offset := Vector3(cos(a), 0, sin(a)) * size * rng.randf_range(0.2, 0.42)
		_crystal(tool, Transform3D(basis_, offset), size * rng.randf_range(0.09, 0.16), size * rng.randf_range(0.45, 0.85), color)
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = _vivid()
	node.position = at
	_quiet(node)
	parent.add_child(node)
	if at.y < 2.0:
		pool(parent, at, size * 2.2, Color(color.r, color.g, color.b, 0.5))
	if light:
		var lamp := OmniLight3D.new()
		lamp.light_color = color
		lamp.omni_range = 10.0
		lamp.light_energy = 1.8
		lamp.position = at + Vector3(0, size * 1.2, 0)
		parent.add_child(lamp)

# --- свічки й ланцюги ---

static func candles(parent: Node3D, at: Vector3, count: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(at.x * 97.0) + int(at.z * 13.0)
	var wax := PrologueWorld.rough(Color(0.92, 0.86, 0.7), 0.15)
	var flame := PrologueWorld.glow(Color(1.0, 0.72, 0.28))
	for i in count:
		var spot := at + Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5))
		var tall := rng.randf_range(0.18, 0.55)
		PrologueWorld.cylinder(parent, 0.055, 0.075, tall, spot + Vector3(0, tall * 0.5, 0), wax, 6)
		var drop := PrologueWorld.cylinder(parent, 0.0, 0.05, 0.16, spot + Vector3(0, tall + 0.1, 0), flame, 6)
		_quiet(drop)
	pool(parent, at, 1.7, Color(1.0, 0.6, 0.22, 0.45))

## Ланцюг, що провисає між двома точками.
static func chain(parent: Node3D, from: Vector3, to: Vector3, sag: float, scale_: float = 1.0) -> Node3D:
	var link := TorusMesh.new()
	link.inner_radius = 0.085 * scale_
	link.outer_radius = 0.14 * scale_
	link.rings = 8
	link.ring_segments = 5
	var count := maxi(int((from.distance_to(to) + sag) / (0.19 * scale_)), 2)
	var places: Array[Transform3D] = []
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = link
	multi.instance_count = count
	for i in count:
		var t := (i + 0.5) / count
		var at := from.lerp(to, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		var next := from.lerp(to, t + 0.5 / count) - Vector3(0, sag * 4.0 * (t + 0.5 / count) * (1.0 - t - 0.5 / count), 0)
		var along := (next - at).normalized()
		var side := along.cross(Vector3.UP if absf(along.y) < 0.95 else Vector3.RIGHT).normalized()
		var normal := side.cross(along).normalized()
		# Сусідні ланки повернуті на чверть оберту одна до одної.
		var axis := normal if i % 2 == 0 else side
		var basis_ := Basis(along, axis, along.cross(axis))
		var place := Transform3D(basis_.scaled(Vector3(1.35, 1.0, 1.0)), at)
		multi.set_instance_transform(i, place)
		places.append(place)
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.set_meta(&"places", places)
	node.material_override = iron()
	parent.add_child(node)
	return node

static func iron() -> StandardMaterial3D:
	if not _cache.has("iron"):
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.36, 0.33, 0.36)
		material.metallic = 0.7
		material.roughness = 0.45
		_cache["iron"] = material
	return _cache["iron"]

## Купа золотих монет: маленькі кружальця однією сіткою.
static func coins(parent: Node3D, at: Vector3, radius: float, count: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(at.x * 53.0) + int(at.z * 7.0) + count
	var coin := CylinderMesh.new()
	coin.top_radius = 0.13
	coin.bottom_radius = 0.13
	coin.height = 0.045
	coin.radial_segments = 7
	coin.rings = 0
	if not _cache.has("gold"):
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(1.0, 0.76, 0.24)
		material.metallic = 0.85
		material.roughness = 0.32
		material.emission_enabled = true
		material.emission = Color(0.55, 0.36, 0.05)
		_cache["gold"] = material
	var places: Array[Transform3D] = []
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = coin
	multi.instance_count = count
	for i in count:
		var away := sqrt(rng.randf()) * radius
		var a := rng.randf() * TAU
		var height := (1.0 - away / radius) * radius * 0.42 * rng.randf_range(0.6, 1.0)
		var tilt := Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5)))
		var place := Transform3D(tilt, at + Vector3(cos(a) * away, height + 0.03, sin(a) * away))
		multi.set_instance_transform(i, place)
		places.append(place)
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.set_meta(&"places", places)
	node.material_override = _cache["gold"]
	parent.add_child(node)

# --- каміння й трава ---

## Неправильна брила з пласкими гранями.
static func rock_mesh() -> ArrayMesh:
	if _cache.has("rock"):
		return _cache["rock"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 771
	var top := Vector3(0, 1, 0)
	var bottom := Vector3(0, -1, 0)
	var upper: Array[Vector3] = []
	var lower: Array[Vector3] = []
	for i in 6:
		var a := TAU * i / 6.0
		var b := a + TAU / 12.0
		upper.append(Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(0.75, 1.15) + Vector3(0, rng.randf_range(0.2, 0.6), 0))
		lower.append(Vector3(cos(b), 0.0, sin(b)) * rng.randf_range(0.75, 1.15) + Vector3(0, rng.randf_range(-0.6, -0.2), 0))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var faces: Array = []
	for i in 6:
		var j := (i + 1) % 6
		faces.append([top, upper[j], upper[i]])
		faces.append([upper[i], upper[j], lower[i]])
		faces.append([upper[j], lower[j], lower[i]])
		faces.append([bottom, lower[i], lower[j]])
	for face: Array in faces:
		var a: Vector3 = face[0]
		var b: Vector3 = face[1]
		var c: Vector3 = face[2]
		# Обхід — за годинниковою стрілкою, якщо дивитись ззовні.
		if (b - a).cross(c - a).dot(a + b + c) > 0.0:
			var swap := b
			b = c
			c = swap
		for point: Vector3 in [a, b, c]:
			tool.add_vertex(point)
	tool.generate_normals()
	_cache["rock"] = tool.commit()
	return _cache["rock"]

## Великі брили однією сіткою. spots — [[точка, радіус]].
static func boulders(parent: Node3D, spots: Array, material: Material, seed_: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var places: Array[Transform3D] = []
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = rock_mesh()
	multi.instance_count = spots.size()
	for i in spots.size():
		var radius: float = spots[i][1]
		var turn := Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4)))
		var grow := Vector3(radius * rng.randf_range(0.85, 1.2), radius * rng.randf_range(0.7, 1.15), radius * rng.randf_range(0.8, 1.1))
		var place := Transform3D(turn * Basis.from_scale(grow), spots[i][0])
		multi.set_instance_transform(i, place)
		places.append(place)
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.set_meta(&"places", places)
	node.material_override = material
	parent.add_child(node)

## Розкидане каміння однією сіткою. spots — [Vector3], size — середній радіус.
static func rubble(parent: Node3D, spots: Array, size: float, material: Material, seed_: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var places: Array[Transform3D] = []
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = rock_mesh()
	multi.instance_count = spots.size() * 4
	var index := 0
	for spot: Vector3 in spots:
		for i in 4:
			var radius := size * rng.randf_range(0.35, 1.0) * (1.6 if i == 0 else 1.0)
			var offset := Vector3(rng.randf_range(-0.8, 0.8), 0, rng.randf_range(-0.8, 0.8)) if i > 0 else Vector3.ZERO
			var basis_ := Basis.from_euler(Vector3(rng.randf() * 3.0, rng.randf() * 3.0, rng.randf() * 3.0)).scaled(Vector3(radius, radius * 0.7, radius))
			var place := Transform3D(basis_, spot + offset + Vector3(0, radius * 0.35, 0))
			multi.set_instance_transform(index, place)
			places.append(place)
			index += 1
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.set_meta(&"places", places)
	node.material_override = material
	parent.add_child(node)

## Кущики трави хрестом із двох площин.
static func tufts(parent: Node3D, spots: Array, seed_: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in 9:
		var a := TAU * blade / 9.0 + rng.randf()
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x) * 0.055
		var root := out * rng.randf_range(0.0, 0.16)
		var tip := root + out * rng.randf_range(0.1, 0.32) + Vector3(0, rng.randf_range(0.28, 0.62), 0)
		for pair: Array in [[root - side, Color(0.1, 0.24, 0.14)], [root + side, Color(0.1, 0.24, 0.14)], [tip, Color(0.42, 0.62, 0.3)]]:
			tool.set_color(pair[1])
			tool.set_normal(Vector3.UP)
			tool.add_vertex(pair[0])
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 1.0
	var places: Array[Transform3D] = []
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = tool.commit()
	multi.instance_count = spots.size()
	for i in spots.size():
		var grow := rng.randf_range(0.7, 1.5)
		var place := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * grow), spots[i])
		multi.set_instance_transform(i, place)
		places.append(place)
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.set_meta(&"places", places)
	node.material_override = material
	_quiet(node)
	parent.add_child(node)

# --- статуї ---

## Скам'янілі воїни: наші ж герої, застиглі в різних позах. Моделі
## запечені й спрощені наперед (dev_scripts/story/bake_statues.gd та
## lite_statues.py). specs — [{"id", "at", "yaw", "size"}].
const STATUES := "res://assets/models/story/statues/"

static func statues(parent: Node3D, specs: Array, tint: Color) -> void:
	var stone := textured("rock", 2.4, tint)
	for spec: Dictionary in specs:
		var path: String = STATUES + String(spec.id) + ".glb"
		if not ResourceLoader.exists(path):
			continue
		var node := (load(path) as PackedScene).instantiate() as Node3D
		node.position = spec.at
		node.rotation.y = spec.yaw
		node.scale = Vector3.ONE * float(spec.get("size", 1.0))
		for part: Node in node.find_children("*", "MeshInstance3D", true, false):
			(part as MeshInstance3D).material_override = stone
		parent.add_child(node)
