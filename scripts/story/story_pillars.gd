class_name StoryPillars
extends Node

## Колони тронної зали під час бою: та, що затуляє від камери героя, Вія,
## повіконош чи мерців, стає напівпрозорою; слід на підлозі видно завжди, а
## коли Вій дивиться (треба ховатись) — кільця біля основи й угорі золотіють.

const GHOST := 0.22
const HEIGHT := 5.2
const GOLD := Color(1.0, 0.78, 0.25)

var boss: ViyBoss
var hero: Node3D
## () -> Array: кого ще не можна затуляти (повіконоші, мерці, клітка).
var extra: Callable
## {"entry", "parts": [[MeshInstance3D, solid, ghost]], "alpha", "rings": Array, "ring": StandardMaterial3D}
var _items: Array[Dictionary] = []
var _time := 0.0

func setup(pillars: Array) -> void:
	for entry: Dictionary in pillars:
		var holder := entry.node as Node3D
		var parts: Array = []
		for child: Node in holder.find_children("*", "MeshInstance3D", true, false):
			var part := child as MeshInstance3D
			var solid := part.material_override as StandardMaterial3D
			if solid == null:
				continue
			var ghost := solid.duplicate() as StandardMaterial3D
			ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			ghost.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
			parts.append([part, solid, ghost])
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		glow.albedo_color = Color(GOLD, 0.22)
		var rings: Array[MeshInstance3D] = []
		for level: float in [0.08, 5.0]:
			var torus := TorusMesh.new()
			torus.inner_radius = 1.28
			torus.outer_radius = 1.5
			torus.rings = 24
			torus.ring_segments = 4
			var ring := MeshInstance3D.new()
			ring.mesh = torus
			ring.material_override = glow
			ring.scale = Vector3(1.0, 0.3, 1.0)
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			(holder.get_parent() as Node3D).add_child(ring)
			ring.global_position = Vector3(holder.global_position.x, level, holder.global_position.z)
			rings.append(ring)
		_items.append({"entry": entry, "parts": parts, "alpha": 1.0, "rings": rings, "ring": glow})

## Показати напівпрозорі колони на кадр (поки екран темний) — щоб шейдер
## зібрався не посеред бою.
func warm() -> void:
	for item: Dictionary in _items:
		item.alpha = 0.9
		for part: Array in item.parts:
			(part[0] as MeshInstance3D).material_override = part[2]

func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or boss == null or not is_instance_valid(boss):
		return
	_time += delta
	var fighting := boss.fighting
	var gazing := fighting and boss.is_gazing()
	var targets: Array[Vector3] = []
	if fighting:
		targets = _targets()
	for item: Dictionary in _items:
		var entry: Dictionary = item.entry
		var standing := int(entry.hits) > 0
		var wanted := 1.0
		if standing:
			for target: Vector3 in targets:
				if _blocks(camera.global_position, target, entry):
					# Під час погляду колону видно чіткіше — за нею ховаються.
					wanted = GHOST * (1.8 if gazing else 1.0)
					break
		var alpha := move_toward(float(item.alpha), wanted, delta * 4.0)
		if not is_equal_approx(alpha, float(item.alpha)):
			item.alpha = alpha
			for part: Array in item.parts:
				var mesh := part[0] as MeshInstance3D
				var ghost := part[2] as StandardMaterial3D
				ghost.albedo_color.a = alpha
				mesh.material_override = ghost if alpha < 0.98 else part[1]
		var ring := item.ring as StandardMaterial3D
		var shine := 0.0
		if fighting and standing:
			shine = 0.75 + 0.25 * sin(_time * 9.0) if gazing else (0.3 if alpha < 0.98 else 0.12)
		ring.albedo_color.a = shine
		for i in 2:
			var mark := (item.rings as Array)[i] as MeshInstance3D
			# Верхнє кільце — лише коли треба знайти укриття.
			mark.visible = shine > 0.01 and (i == 0 or gazing)

func _targets() -> Array[Vector3]:
	var result: Array[Vector3] = [hero.global_position + Vector3.UP * 1.1,
		boss.global_position + Vector3.UP * 3.4, boss.global_position + Vector3.UP * 7.0]
	if extra.is_valid():
		for node: Variant in extra.call():
			if is_instance_valid(node):
				result.append((node as Node3D).global_position + Vector3.UP * 1.1)
	return result

## Чи стоїть колона між камерою та точкою.
func _blocks(from: Vector3, to: Vector3, entry: Dictionary) -> bool:
	var pos: Vector3 = entry.pos
	var line := Vector2(to.x - from.x, to.z - from.z)
	var length := line.length()
	if length < 0.5:
		return false
	var along := Vector2(pos.x - from.x, pos.z - from.z).dot(line) / (length * length)
	# Колона за самою точкою її не затуляє.
	if along <= 0.0 or along >= 1.0 - 0.3 / length:
		return false
	var near := from.lerp(to, along)
	return Vector2(near.x - pos.x, near.z - pos.z).length() < float(entry.radius) + 0.45 and near.y < HEIGHT
