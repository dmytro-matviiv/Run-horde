class_name GuideTrail
extends Node3D

## СТРІЛКИ НА ЗЕМЛІ: ведуть героя вулицями до місця, яке показав вартовий.
## Шлях рахує WorldNav (обходить будинки й мури), стрілки «течуть» уперед.

const COLOR := Color(1.0, 0.82, 0.26)
const SPACING := 1.25          # м між стрілками
const AHEAD := 26.0            # далі не малюємо — щоб місто не тонуло в жовтому
const START := 1.3             # перша стрілка — трохи попереду героя
const FLOW := 1.6              # м/с, з якою стрілки біжать уперед
const LIFT := 0.14
const REPATH := 0.7            # як часто рахувати шлях наново

var _hero: Node3D
var _streamer: WorldStreamer
var _goal := Vector3.INF
var _path := PackedVector3Array()
var _wait := 0.0
var _time := 0.0
var _arrows: MultiMesh
## Де зараз стоять стрілки (для перевірок: без вікна MultiMesh позицій не віддає).
var placed: Array[Transform3D] = []

func setup(hero: Node3D, streamer: WorldStreamer) -> void:
	_hero = hero
	_streamer = streamer

func _ready() -> void:
	_arrows = MultiMesh.new()
	_arrows.transform_format = MultiMesh.TRANSFORM_3D
	_arrows.use_colors = true
	_arrows.mesh = _chevron()
	_arrows.instance_count = int(AHEAD / SPACING) + 2
	_arrows.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = _arrows
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Стрілки переїжджають по всьому місту — межі для відсікання задаємо з запасом.
	node.custom_aabb = AABB(Vector3(-300.0, -20.0, -300.0), Vector3(600.0, 80.0, 600.0))
	add_child(node)
	set_process(false)

## Вести до точки світу; Vector3.INF — прибрати стрілки.
func lead_to(goal: Vector3) -> void:
	_goal = goal
	_wait = 0.0
	_path = PackedVector3Array()
	placed.clear()
	if _arrows != null:
		_arrows.visible_instance_count = 0
	set_process(goal != Vector3.INF)

func is_leading() -> bool:
	return _goal != Vector3.INF

## Скільки стрілок зараз намальовано (для перевірок).
func shown_count() -> int:
	return _arrows.visible_instance_count if _arrows != null else 0

func _process(delta: float) -> void:
	if _hero == null or _goal == Vector3.INF:
		return
	_time += delta
	_wait -= delta
	if _wait <= 0.0:
		_wait = REPATH
		_path = WorldNav.shared().find_path(_hero.global_position, _goal)
	_place()

func _place() -> void:
	placed.clear()
	if _path.is_empty():
		_arrows.visible_instance_count = 0
		return
	# Ламана «герой → точки шляху»; стрілки — на рівних відстанях уздовж неї.
	var points := PackedVector3Array([_hero.global_position])
	points.append_array(_path)
	var shown := 0
	var want := START + fmod(_time * FLOW, SPACING)
	var walked := 0.0
	for i in range(1, points.size()):
		var from := points[i - 1]
		var step := points[i] - from
		step.y = 0.0
		var length := step.length()
		if length < 0.01:
			continue
		var heading := atan2(step.x, step.z)
		while want <= walked + length and want < AHEAD and shown < _arrows.instance_count:
			var at := from + step * ((want - walked) / length)
			at.y = _ground(at) + LIFT
			var fade := clampf((want - START) / 1.0, 0.0, 1.0) * clampf((AHEAD - want) / 7.0, 0.0, 1.0)
			var wave := 0.5 + 0.5 * sin(want * 1.4 - _time * 6.0)
			var size := 0.9 + 0.12 * wave
			var placing := Transform3D(Basis(Vector3.UP, heading).scaled(Vector3(size, 1.0, size)), at)
			placed.append(placing)
			_arrows.set_instance_transform(shown, placing)
			_arrows.set_instance_color(shown, Color(COLOR.lerp(Color.WHITE, wave * 0.35), fade * (0.65 + 0.35 * wave)))
			shown += 1
			want += SPACING
		walked += length
		if want >= AHEAD:
			break
	_arrows.visible_instance_count = shown

func _ground(at: Vector3) -> float:
	return _streamer.height_at(at.x, at.z) if _streamer != null else at.y

## Плаский кутик вістрям уздовж +Z із темною облямівкою (щоб читався й на піску).
static func _chevron() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for layer: Array in [[1.28, Color(0.22, 0.12, 0.02), 0.0], [1.0, Color.WHITE, 0.006]]:
		var k: float = layer[0]
		var first := vertices.size()
		for p: Vector2 in [Vector2(0.0, 0.34), Vector2(-0.3, -0.02), Vector2(-0.19, -0.16), Vector2(0.0, 0.07),
				Vector2(0.19, -0.16), Vector2(0.3, -0.02)]:
			var centred := (p - Vector2(0.0, 0.06)) * k + Vector2(0.0, 0.06)
			vertices.append(Vector3(centred.x, layer[2], centred.y))
			colors.append(layer[1])
		for tri: Array in [[0, 1, 2], [0, 2, 3], [0, 3, 4], [0, 4, 5]]:
			for corner: int in tri:
				indices.append(first + corner)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.render_priority = 1
	mesh.surface_set_material(0, material)
	return mesh
