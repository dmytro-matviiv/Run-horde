class_name ViyFace
extends Node3D

## Повіки Вія: дві довгі кам'яні повіки, що звисають мало не до пояса,
## очі, що світяться за ними, і ланцюги, якими Повіконоші тягнуть повіки
## вгору. lift 0 — очі закриті, 1 — повіки піднято.

## Очі в мірках моделі (зріст 1.72 м, см. tmp/viy/eyes.py).
const EYE := Vector3(0.042, 1.497, 0.162)
const EYE_GLOW := Color(0.55, 1.0, 0.86)
const STONE := Color(0.42, 0.45, 0.45)
const SEGMENTS := 14
const LINKS := 26

var lift := 0.0:
	set(value):
		lift = clampf(value, 0.0, 1.0)
## Наскільки відкрита кожна повіка окремо (ланцюги цілі чи перебиті).
var side_factor := [1.0, 1.0]

var _lids: Array[MeshInstance3D] = []
var _eyes: Array[MeshInstance3D] = []
var _light: OmniLight3D
var _anchors: Array = [null, null, null, null]
var _chains: Array[MultiMeshInstance3D] = []
var _shown := [-1.0, -1.0]
var _lid_material: StandardMaterial3D
var _eye_material: StandardMaterial3D
var _model_scale := 1.0

## Причепити до кістки голови (model — корінь моделі Вія).
static func attach(model: Node3D) -> ViyFace:
	var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var head := skeleton.find_bone("head")
	var holder := BoneAttachment3D.new()
	holder.bone_name = "head"
	skeleton.add_child(holder)
	var face := ViyFace.new()
	holder.add_child(face)
	# Простір кістки -> мірки моделі, щоб далі все задавати в метрах моделі.
	var skeleton_in_model := model.global_transform.affine_inverse() * skeleton.global_transform
	var rest := skeleton_in_model * skeleton.get_bone_global_rest(head)
	face.transform = rest.affine_inverse()
	face._build()
	return face

func _build() -> void:
	_lid_material = StandardMaterial3D.new()
	_lid_material.albedo_color = STONE
	_lid_material.roughness = 0.95
	_lid_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_eye_material = StandardMaterial3D.new()
	_eye_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_eye_material.albedo_color = EYE_GLOW
	var sphere := SphereMesh.new()
	sphere.radius = 0.017
	sphere.height = 0.022
	sphere.radial_segments = 8
	sphere.rings = 4
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var eye := MeshInstance3D.new()
		eye.mesh = sphere
		eye.material_override = _eye_material
		eye.position = Vector3(EYE.x * side, EYE.y, EYE.z)
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(eye)
		_eyes.append(eye)
		var lid := MeshInstance3D.new()
		lid.material_override = _lid_material
		lid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(lid)
		_lids.append(lid)
	_light = OmniLight3D.new()
	_light.light_color = EYE_GLOW
	_light.omni_range = 9.0
	_light.light_energy = 0.0
	_light.position = Vector3(0, EYE.y, EYE.z + 0.25)
	add_child(_light)
	_update(true)

## Контрольні точки повіки: закрита — звисає поверх бороди, піднята — кінець
## відтягнутий угору й убік ланцюгами.
func _curve(side: float, open: float) -> Array:
	var top := Vector3(EYE.x * side, EYE.y + 0.028, EYE.z + 0.006)
	var closed := [top, top + Vector3(0.004 * side, -0.06, 0.055), top + Vector3(0.012 * side, -0.24, 0.07),
		top + Vector3(0.028 * side, -0.46, 0.075)]
	var opened := [top, top + Vector3(0.055 * side, 0.052, 0.07), top + Vector3(0.2 * side, 0.08, 0.075),
		top + Vector3(0.34 * side, -0.035, 0.03)]
	var result := []
	for i in 4:
		result.append((closed[i] as Vector3).lerp(opened[i], open))
	return result

static func _bezier(points: Array, t: float) -> Vector3:
	var a: Vector3 = (points[0] as Vector3).lerp(points[1], t)
	var b: Vector3 = (points[1] as Vector3).lerp(points[2], t)
	var c: Vector3 = (points[2] as Vector3).lerp(points[3], t)
	return a.lerp(b, t).lerp(b.lerp(c, t), t)

func _lid_mesh(side: float, open: float) -> ArrayMesh:
	var points := _curve(side, open)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in SEGMENTS + 1:
		var t := float(i) / SEGMENTS
		var centre := _bezier(points, t)
		var tangent := (_bezier(points, minf(t + 0.05, 1.0)) - _bezier(points, maxf(t - 0.05, 0.0))).normalized()
		var across := tangent.cross(Vector3.BACK).normalized()
		if across.length() < 0.5:
			across = Vector3.RIGHT
		# Вузька біля брови, ширша посередині, гострий кінець із гачком.
		var width := lerpf(0.03, 0.043, sin(PI * minf(t * 1.4, 1.0))) * (1.0 - 0.55 * smoothstep(0.7, 1.0, t))
		# Кам'яні складки.
		var ripple := sin(t * 31.0 + side) * 0.0035
		var front := across.cross(tangent).normalized()
		if front.z < 0.0:
			front = -front
		for j in 3:
			var u := float(j) - 1.0
			vertices.append(centre + across * width * u + front * (0.012 * (1.0 - u * u) + ripple))
			normals.append((front + across * u * 0.6).normalized())
	for i in SEGMENTS:
		for j in 2:
			var a := i * 3 + j
			indices.append_array(PackedInt32Array([a, a + 1, a + 3, a + 1, a + 4, a + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func open_amount(index: int) -> float:
	return lift * float(side_factor[index])

func _update(force: bool = false) -> void:
	var glow := 0.0
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var open := open_amount(i)
		glow += open * 0.5
		if force or absf(open - float(_shown[i])) > 0.004:
			_shown[i] = open
			_lids[i].mesh = _lid_mesh(side, open)
		_eyes[i].visible = open > 0.08
	_light.light_energy = glow * 5.0

## Кінчик повіки у світі — за нього чіпляється ланцюг.
func tip(index: int, along: float = 1.0) -> Vector3:
	var side := -1.0 if index == 0 else 1.0
	return global_transform * _bezier(_curve(side, open_amount(index)), along)

## Звідки б'є погляд.
func gaze_origin() -> Vector3:
	return global_transform * Vector3(0.0, EYE.y, EYE.z + 0.04)

# --- ланцюги ---

## Ланцюг index (0,1 — ліва повіка; 2,3 — права) до вузла anchor (руки
## Повіконоші). chain_parent — куди класти сітку ланок (світ).
func set_chain(index: int, anchor: Node3D, chain_parent: Node3D) -> void:
	_anchors[index] = anchor
	while _chains.size() < 4:
		var chain := MultiMeshInstance3D.new()
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		var link := TorusMesh.new()
		link.inner_radius = 0.055
		link.outer_radius = 0.11
		link.rings = 8
		link.ring_segments = 6
		var iron := StandardMaterial3D.new()
		iron.albedo_color = Color(0.3, 0.26, 0.22)
		iron.metallic = 0.6
		iron.roughness = 0.55
		link.material = iron
		multi.mesh = link
		multi.instance_count = LINKS
		chain.multimesh = multi
		chain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chain_parent.add_child(chain)
		_chains.append(chain)

func break_chain(index: int) -> void:
	_anchors[index] = null
	if index < _chains.size():
		_chains[index].visible = false
	_recount()

func restore_chain(index: int, anchor: Node3D) -> void:
	_anchors[index] = anchor
	if index < _chains.size():
		_chains[index].visible = true
	_recount()

func intact_chains() -> int:
	var count := 0
	for anchor: Variant in _anchors:
		if anchor != null:
			count += 1
	return count

## Повіка тримається на двох ланцюгах: один перебитий — наполовину.
func _recount() -> void:
	for side in 2:
		var held := 0
		for k in 2:
			if _anchors[side * 2 + k] != null:
				held += 1
		side_factor[side] = [0.0, 0.62, 1.0][held]

func _process(_delta: float) -> void:
	_update()
	for i in _chains.size():
		var anchor: Variant = _anchors[i]
		if anchor == null or not is_instance_valid(anchor):
			_chains[i].visible = false
			continue
		var side := 0 if i < 2 else 1
		var from := tip(side, 0.92 if i % 2 == 0 else 1.0)
		var to: Vector3 = (anchor as Node3D).global_position + Vector3.UP * 1.3
		_hang(_chains[i], from, to)

## Ланки вздовж провислої дуги, кожна друга повернута на чверть.
func _hang(chain: MultiMeshInstance3D, from: Vector3, to: Vector3) -> void:
	chain.visible = true
	var sag := (1.0 - lift) * 1.6 + 0.25
	var multi := chain.multimesh
	var previous := from
	for i in LINKS:
		var t := float(i + 1) / (LINKS + 1)
		var point := from.lerp(to, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		var forward := point - previous
		previous = point
		if forward.length() < 0.001:
			forward = Vector3.DOWN
		forward = forward.normalized()
		var side := forward.cross(Vector3.UP if absf(forward.y) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(forward).normalized()
		var basis := Basis(-side, up, forward) if i % 2 == 0 else Basis(up, side, forward)
		# Тор лежить у площині XZ — кладемо його вздовж ланцюга, трохи видовженим.
		multi.set_instance_transform(i, Transform3D(Basis(basis.x, basis.y, basis.z * 1.45), point))
