class_name ViyFace
extends Node3D

## Повіки Вія: дві важкі кам'яні повіки з віями накривають очі й довгими
## кінцями звисають повз щоки (ніс, вуса й борода лишаються видимими), за
## кінці їх тягнуть ланцюги Повіконош. lift 0 — очі закриті, 1 — повіки
## розсунуті й очі світяться. Форма підібрана рендером моделі в Blender.

## Очі в мірках моделі (зріст 1.72 м, см. tmp/viy/eyes.py).
const EYE := Vector3(0.042, 1.485, 0.165)
const EYE_GLOW := Color(0.55, 1.0, 0.86)
## Крива правої повіки (ліва — дзеркальна): закрита і піднята.
const CLOSED: Array[Vector3] = [Vector3(0.043, 1.504, 0.168), Vector3(0.048, 1.466, 0.208),
	Vector3(0.078, 1.392, 0.230), Vector3(0.097, 1.272, 0.238)]
const OPENED: Array[Vector3] = [Vector3(0.045, 1.513, 0.170), Vector3(0.078, 1.520, 0.196),
	Vector3(0.128, 1.500, 0.200), Vector3(0.168, 1.380, 0.198)]
## Піврозміри повіки вздовж кривої: (частка довжини, ширина).
const WIDTHS: Array[Vector2] = [Vector2(0.0, 0.022), Vector2(0.10, 0.030), Vector2(0.21, 0.027),
	Vector2(0.36, 0.015), Vector2(0.70, 0.010), Vector2(1.0, 0.004)]
const FLATNESS := 0.42
const SKIN := Color(0.46, 0.56, 0.60)
const RIM := Color(0.25, 0.32, 0.36)
const LASH := Color(0.10, 0.11, 0.13)
const SEGMENTS := 22
const SIDES := 8
const LINKS := 26

var lift := 0.0:
	set(value):
		lift = clampf(value, 0.0, 1.0)
## Наскільки відкрита кожна повіка окремо (ланцюги цілі чи перебиті).
var side_factor := [1.0, 1.0]

var _lids: Array[MeshInstance3D] = []
var _rings: Array[MeshInstance3D] = []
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
	_lid_material.vertex_color_use_as_albedo = true
	_lid_material.vertex_color_is_srgb = true
	_lid_material.roughness = 0.9
	_lid_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_eye_material = StandardMaterial3D.new()
	_eye_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_eye_material.albedo_color = EYE_GLOW
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.3, 0.24, 0.17)
	iron.metallic = 0.6
	iron.roughness = 0.5
	var sphere := SphereMesh.new()
	sphere.radius = 0.014
	sphere.height = 0.017
	sphere.radial_segments = 8
	sphere.rings = 4
	var hoop := TorusMesh.new()
	hoop.inner_radius = 0.0062
	hoop.outer_radius = 0.0118
	hoop.rings = 10
	hoop.ring_segments = 6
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
		# Залізне кільце на кінці — за нього чіпляється ланцюг.
		var ring := MeshInstance3D.new()
		ring.mesh = hoop
		ring.material_override = iron
		ring.rotation.x = PI * 0.5
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		_rings.append(ring)
	_light = OmniLight3D.new()
	_light.light_color = EYE_GLOW
	_light.omni_range = 9.0
	_light.light_energy = 0.0
	_light.position = Vector3(0, EYE.y, EYE.z + 0.25)
	add_child(_light)
	# Обличчя в темній залі має читатись: м'яке підсвічення спереду-знизу.
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.8, 0.92, 1.0)
	fill.omni_range = 4.5
	fill.light_energy = 1.3
	fill.position = Vector3(0.12, EYE.y - 0.06, EYE.z + 0.42)
	add_child(fill)
	_update(true)

## Контрольні точки повіки між закритою та піднятою.
func _curve(side: float, open: float) -> Array:
	var result := []
	for i in 4:
		var point := CLOSED[i].lerp(OPENED[i], open)
		result.append(Vector3(point.x * side, point.y, point.z))
	return result

static func _bezier(points: Array, t: float) -> Vector3:
	var a: Vector3 = (points[0] as Vector3).lerp(points[1], t)
	var b: Vector3 = (points[1] as Vector3).lerp(points[2], t)
	var c: Vector3 = (points[2] as Vector3).lerp(points[3], t)
	return a.lerp(b, t).lerp(b.lerp(c, t), t)

static func _width(t: float) -> float:
	for i in range(1, WIDTHS.size()):
		if t <= WIDTHS[i].x:
			return lerpf(WIDTHS[i - 1].y, WIDTHS[i].y, inverse_lerp(WIDTHS[i - 1].x, WIDTHS[i].x, t))
	return WIDTHS[WIDTHS.size() - 1].y

## Напрямки перерізу в точці кривої: [уздовж, упоперек, уперед].
static func _frame(points: Array, t: float) -> Array[Vector3]:
	var along := (_bezier(points, minf(t + 0.04, 1.0)) - _bezier(points, maxf(t - 0.04, 0.0))).normalized()
	var across := along.cross(Vector3.BACK).normalized()
	if across.length() < 0.5:
		across = Vector3.RIGHT
	return [along, across, across.cross(along).normalized()]

## Пласка трубка з кольорами у вершинах (складки темніші) і віями під очима.
func _lid_mesh(side: float, open: float) -> ArrayMesh:
	var points := _curve(side, open)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for i in SEGMENTS + 1:
		var t := float(i) / SEGMENTS
		var centre := _bezier(points, t)
		var frame := _frame(points, t)
		var width := _width(t)
		for k in SIDES:
			var angle := TAU * k / SIDES
			vertices.append(centre + frame[1] * cos(angle) * width + frame[2] * sin(angle) * width * FLATNESS)
			normals.append((frame[1] * cos(angle) + frame[2] * sin(angle) / FLATNESS).normalized())
			var color := RIM if absf(cos(angle)) > 0.9 or sin(angle) < -0.1 else SKIN
			if i == 5 or (i > 7 and i % 4 == 0):
				color = color.darkened(0.38)
			colors.append(color)
	for i in SEGMENTS:
		for k in SIDES:
			var a := i * SIDES + k
			var b := i * SIDES + (k + 1) % SIDES
			indices.append_array(PackedInt32Array([a, b, b + SIDES, a, b + SIDES, a + SIDES]))
	# Верх повіки закрито.
	for k in range(1, SIDES - 1):
		indices.append_array(PackedInt32Array([0, k + 1, k]))
	# Вії: п'ять коротких кам'яних шипів уздовж нижнього краю.
	var frame := _frame(points, 0.21)
	var centre := _bezier(points, 0.21)
	var width := _width(0.21)
	for n in 5:
		var u := (n - 2) / 2.0
		var base := centre + frame[1] * u * width * 0.85 + frame[2] * width * 0.36
		var tip_point := base + frame[0] * (0.026 - 0.005 * absf(u)) + frame[2] * 0.012 + frame[1] * u * 0.008
		var start := vertices.size()
		for k in 4:
			var angle := TAU * k / 4.0
			var out := frame[1] * cos(angle) + frame[2] * sin(angle)
			vertices.append(base + out * 0.0038)
			normals.append(out)
			colors.append(LASH)
		vertices.append(tip_point)
		normals.append(frame[0])
		colors.append(LASH)
		for k in 4:
			indices.append_array(PackedInt32Array([start + k, start + (k + 1) % 4, start + 4]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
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
			_rings[i].position = _bezier(_curve(side, open), 1.0)
		_eyes[i].visible = open > 0.08
	_light.light_energy = glow * 5.0

## Кінчик повіки у світі — за нього чіпляється ланцюг.
func tip(index: int, along: float = 1.0) -> Vector3:
	var side := -1.0 if index == 0 else 1.0
	return global_transform * _bezier(_curve(side, open_amount(index)), along)

## Звідки б'є погляд.
## Лють: очі наливаються червоним.
func rage() -> void:
	_eye_material.albedo_color = Color(1.0, 0.25, 0.12)
	_light.light_color = Color(1.0, 0.32, 0.2)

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
