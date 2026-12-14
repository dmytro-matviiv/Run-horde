class_name ViyFace
extends Node3D

## Очі Вія. Обличчя — самої моделі (заплющені щілини під важким чолом);
## коли повіки піднімаються, в очницях розходяться складки шкіри й
## відкривається сяйне око із зіницею. Повіконоші тягнуть ланцюги, вчеплені
## в кільця на скронях. lift 0 — очі закриті, 1 — широко розплющені.

## Очі в мірках моделі (зріст 1.72 м): кути щілини з боку носа та скроні
## і на скільки розходяться повіки вгору та вниз.
const EYE_IN := Vector2(0.027, 1.447)
const EYE_OUT := Vector2(0.074, 1.467)
const RISE := 0.0135
const DROP := 0.0085
const EYE_HEIGHT := 1.456
const EYE_GLOW := Color(0.55, 1.0, 0.86)
const SKIN := Color(0.50, 0.58, 0.60)
const CREASE := Color(0.09, 0.11, 0.14)
## Кільця для ланцюгів на скронях (права сторона; ліва — дзеркальна).
const HOOKS: Array[Vector3] = [Vector3(0.106, 1.492, 0.062), Vector3(0.114, 1.432, 0.070)]
const SEGMENTS := 18
const LINK_STEP := 0.24
const LINKS := 90

## Глибина поверхні обличчя біля очей: сітка 18×16 із кроком 5 мм від
## (0.010, 1.425), знята з моделі в Blender (tmp/viy/depth.py).
const GRID_FROM := Vector2(0.010, 1.425)
const GRID_STEP := 0.005
const GRID_W := 18
const GRID_H := 16
const DEPTH_LEFT: Array[float] = [
	0.190, 0.185, 0.181, 0.167, 0.151, 0.149, 0.146, 0.144, 0.142, 0.140, 0.136, 0.132, 0.126, 0.121, 0.102, 0.083, 0.076, 0.049,
	0.187, 0.182, 0.176, 0.167, 0.150, 0.148, 0.146, 0.144, 0.142, 0.139, 0.137, 0.133, 0.127, 0.123, 0.104, 0.081, 0.074, 0.050,
	0.182, 0.177, 0.169, 0.151, 0.149, 0.147, 0.145, 0.143, 0.141, 0.139, 0.137, 0.134, 0.129, 0.124, 0.105, 0.081, 0.072, 0.048,
	0.177, 0.172, 0.151, 0.148, 0.147, 0.146, 0.144, 0.142, 0.140, 0.138, 0.136, 0.134, 0.130, 0.125, 0.117, 0.083, 0.070, 0.046,
	0.172, 0.157, 0.145, 0.145, 0.144, 0.143, 0.142, 0.141, 0.139, 0.137, 0.135, 0.133, 0.130, 0.126, 0.118, 0.091, 0.046, 0.043,
	0.169, 0.150, 0.140, 0.137, 0.135, 0.136, 0.136, 0.136, 0.136, 0.136, 0.134, 0.131, 0.129, 0.126, 0.119, 0.110, 0.044, 0.041,
	0.164, 0.146, 0.143, 0.139, 0.135, 0.132, 0.129, 0.129, 0.130, 0.130, 0.130, 0.128, 0.125, 0.123, 0.117, 0.110, 0.041, 0.039,
	0.168, 0.168, 0.168, 0.144, 0.139, 0.136, 0.132, 0.129, 0.127, 0.124, 0.124, 0.124, 0.122, 0.120, 0.114, 0.107, 0.041, 0.038,
	0.169, 0.168, 0.168, 0.167, 0.166, 0.143, 0.137, 0.133, 0.131, 0.129, 0.125, 0.121, 0.118, 0.116, 0.111, 0.103, 0.047, 0.038,
	0.168, 0.168, 0.167, 0.167, 0.166, 0.164, 0.156, 0.141, 0.137, 0.135, 0.129, 0.125, 0.121, 0.117, 0.109, 0.096, 0.056, 0.040,
	0.166, 0.166, 0.166, 0.167, 0.166, 0.164, 0.163, 0.161, 0.151, 0.139, 0.134, 0.129, 0.125, 0.122, 0.116, 0.090, 0.059, 0.047,
	0.162, 0.162, 0.163, 0.163, 0.163, 0.163, 0.162, 0.160, 0.159, 0.156, 0.142, 0.134, 0.130, 0.127, 0.122, 0.083, 0.057, 0.056,
	0.158, 0.159, 0.159, 0.159, 0.159, 0.160, 0.160, 0.160, 0.158, 0.156, 0.154, 0.147, 0.138, 0.132, 0.129, 0.076, 0.056, 0.054,
	0.155, 0.155, 0.155, 0.155, 0.155, 0.156, 0.156, 0.157, 0.157, 0.156, 0.154, 0.151, 0.147, 0.140, 0.133, 0.075, 0.054, 0.052,
	0.152, 0.152, 0.152, 0.152, 0.151, 0.152, 0.152, 0.153, 0.153, 0.154, 0.153, 0.151, 0.148, 0.141, 0.132, 0.076, 0.046, 0.048,
	0.150, 0.149, 0.149, 0.148, 0.147, 0.146, 0.145, 0.146, 0.147, 0.148, 0.149, 0.149, 0.147, 0.142, 0.099, 0.077, 0.120, 0.120,
]
const DEPTH_RIGHT: Array[float] = [
	0.194, 0.189, 0.182, 0.175, 0.153, 0.150, 0.148, 0.145, 0.143, 0.141, 0.139, 0.136, 0.131, 0.126, 0.110, 0.088, 0.078, 0.068,
	0.192, 0.185, 0.179, 0.172, 0.151, 0.149, 0.147, 0.145, 0.143, 0.140, 0.138, 0.136, 0.131, 0.126, 0.115, 0.095, 0.074, 0.065,
	0.188, 0.181, 0.174, 0.159, 0.150, 0.148, 0.147, 0.144, 0.142, 0.140, 0.137, 0.135, 0.132, 0.127, 0.119, 0.101, 0.073, 0.048,
	0.183, 0.176, 0.166, 0.150, 0.148, 0.147, 0.146, 0.144, 0.142, 0.139, 0.137, 0.134, 0.132, 0.127, 0.121, 0.108, 0.071, 0.046,
	0.179, 0.171, 0.149, 0.145, 0.145, 0.144, 0.143, 0.143, 0.141, 0.139, 0.136, 0.134, 0.131, 0.127, 0.122, 0.113, 0.070, 0.044,
	0.174, 0.162, 0.145, 0.138, 0.137, 0.137, 0.137, 0.136, 0.136, 0.136, 0.135, 0.132, 0.129, 0.125, 0.120, 0.116, 0.074, 0.041,
	0.169, 0.151, 0.145, 0.141, 0.137, 0.134, 0.130, 0.130, 0.130, 0.130, 0.130, 0.130, 0.127, 0.122, 0.118, 0.113, 0.085, 0.041,
	0.168, 0.166, 0.163, 0.159, 0.141, 0.138, 0.134, 0.131, 0.128, 0.127, 0.127, 0.126, 0.124, 0.119, 0.115, 0.111, 0.089, 0.040,
	0.169, 0.169, 0.169, 0.169, 0.166, 0.161, 0.138, 0.135, 0.132, 0.129, 0.126, 0.123, 0.119, 0.117, 0.112, 0.108, 0.081, 0.039,
	0.169, 0.169, 0.168, 0.168, 0.167, 0.166, 0.164, 0.142, 0.135, 0.133, 0.129, 0.126, 0.122, 0.118, 0.114, 0.104, 0.073, 0.048,
	0.166, 0.166, 0.166, 0.166, 0.166, 0.165, 0.164, 0.162, 0.160, 0.139, 0.132, 0.129, 0.126, 0.124, 0.118, 0.100, 0.060, 0.057,
	0.162, 0.162, 0.162, 0.163, 0.163, 0.163, 0.164, 0.162, 0.160, 0.158, 0.147, 0.138, 0.131, 0.129, 0.123, 0.099, 0.059, 0.056,
	0.158, 0.158, 0.158, 0.158, 0.159, 0.159, 0.160, 0.160, 0.159, 0.157, 0.156, 0.154, 0.144, 0.134, 0.130, 0.098, 0.058, 0.056,
	0.155, 0.155, 0.154, 0.154, 0.155, 0.155, 0.155, 0.156, 0.156, 0.156, 0.154, 0.152, 0.150, 0.143, 0.136, 0.091, 0.051, 0.052,
	0.153, 0.153, 0.152, 0.151, 0.150, 0.151, 0.151, 0.152, 0.152, 0.153, 0.152, 0.151, 0.150, 0.146, 0.136, 0.089, 0.045, 0.045,
	0.150, 0.150, 0.149, 0.148, 0.147, 0.146, 0.147, 0.147, 0.148, 0.148, 0.149, 0.149, 0.148, 0.142, 0.133, 0.087, 0.120, 0.120,
]

var lift := 0.0:
	set(value):
		lift = clampf(value, 0.0, 1.0)
## Наскільки відкрита кожна повіка окремо (ланцюги цілі чи перебиті).
var side_factor := [1.0, 1.0]

var _eyes: Array[MeshInstance3D] = []
var _lids: Array[MeshInstance3D] = []
var _flares: Array[StandardMaterial3D] = []
var _light: OmniLight3D
var _anchors: Array = [null, null, null, null]
var _chains: Array[MultiMeshInstance3D] = []
var _shown := [-1.0, -1.0]
var _tint := EYE_GLOW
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
	var skin := StandardMaterial3D.new()
	skin.vertex_color_use_as_albedo = true
	skin.vertex_color_is_srgb = true
	skin.roughness = 0.55
	skin.cull_mode = BaseMaterial3D.CULL_DISABLED
	var shine := StandardMaterial3D.new()
	shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shine.vertex_color_use_as_albedo = true
	shine.vertex_color_is_srgb = true
	shine.cull_mode = BaseMaterial3D.CULL_DISABLED
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.34, 0.28, 0.2)
	iron.metallic = 0.6
	iron.roughness = 0.45
	var hoop := TorusMesh.new()
	hoop.inner_radius = 0.0068
	hoop.outer_radius = 0.0125
	hoop.rings = 12
	hoop.ring_segments = 6
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var eye := MeshInstance3D.new()
		eye.material_override = shine
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(eye)
		_eyes.append(eye)
		var lid := MeshInstance3D.new()
		lid.material_override = skin
		lid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(lid)
		_lids.append(lid)
		var flare := StoryDecor.additive("glow_spot", EYE_GLOW).duplicate() as StandardMaterial3D
		flare.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		flare.billboard_keep_scale = true
		var quad := QuadMesh.new()
		quad.size = Vector2(0.085, 0.06)
		var halo := MeshInstance3D.new()
		halo.mesh = quad
		halo.material_override = flare
		var middle := EYE_IN.lerp(EYE_OUT, 0.52)
		halo.position = Vector3(middle.x * side, middle.y, _depth(side, middle.x, middle.y) + 0.022)
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(halo)
		_flares.append(flare)
		# Залізні кільця на скронях — за них чіпляються ланцюги.
		for spot: Vector3 in HOOKS:
			var ring := MeshInstance3D.new()
			ring.mesh = hoop
			ring.material_override = iron
			ring.position = Vector3(spot.x * side, spot.y, spot.z)
			ring.rotation = Vector3(PI * 0.5, side * 1.0, 0)
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(ring)
	_light = OmniLight3D.new()
	_light.light_color = EYE_GLOW
	_light.omni_range = 9.0
	_light.light_energy = 0.0
	_light.position = Vector3(0, EYE_HEIGHT, 0.42)
	add_child(_light)
	# Обличчя в темній залі має читатись: м'яке підсвічення спереду-знизу.
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.8, 0.92, 1.0)
	fill.omni_range = 4.5
	fill.light_energy = 1.1
	fill.position = Vector3(0.12, EYE_HEIGHT - 0.06, 0.6)
	add_child(fill)
	_update(true)

## Глибина поверхні обличчя в точці (x — віддаль від перенісся вбік).
static func _depth(side: float, x: float, y: float) -> float:
	var grid: Array[float] = DEPTH_LEFT if side < 0.0 else DEPTH_RIGHT
	var u := clampf((x - GRID_FROM.x) / GRID_STEP, 0.0, GRID_W - 1.001)
	var v := clampf((y - GRID_FROM.y) / GRID_STEP, 0.0, GRID_H - 1.001)
	var i := int(u)
	var j := int(v)
	var low := lerpf(grid[j * GRID_W + i], grid[j * GRID_W + i + 1], u - i)
	var high := lerpf(grid[(j + 1) * GRID_W + i], grid[(j + 1) * GRID_W + i + 1], u - i)
	return lerpf(low, high, v - j)

## Точка на щілині ока: t — від носа до скроні, rise — вище чи нижче неї.
static func _on_face(side: float, t: float, rise: float, lift_: float) -> Vector3:
	var line := EYE_IN.lerp(EYE_OUT, t)
	var up := (EYE_OUT - EYE_IN).orthogonal().normalized()
	if up.y < 0.0:
		up = -up
	var at := line + up * rise
	# Біля перенісся над оком різко виступає брова — складка ховається під
	# нею, а не лізе нагору рваним краєм.
	var deep := minf(_depth(side, at.x, at.y), _depth(side, line.x, line.y) + 0.007)
	return Vector3(at.x * side, at.y, deep + lift_)

## Смуга між двома краями; кожен край — [підйом(t), виступ(t), колір].
static func _band(tool: SurfaceTool, side: float, rows: Array) -> void:
	for r in rows.size() - 1:
		for i in SEGMENTS:
			var t0 := float(i) / SEGMENTS
			var t1 := float(i + 1) / SEGMENTS
			for corner: Array in [[r, t0], [r, t1], [r + 1, t1], [r, t0], [r + 1, t1], [r + 1, t0]]:
				var row: Array = rows[corner[0]]
				var t: float = corner[1]
				tool.set_color(row[2])
				tool.add_vertex(_on_face(side, t, (row[0] as Callable).call(t), (row[1] as Callable).call(t)))

func _eye_mesh(side: float, open: float) -> ArrayMesh:
	var top := func(t: float) -> float: return RISE * open * pow(sin(PI * t), 0.75)
	var bottom := func(t: float) -> float: return -DROP * open * pow(sin(PI * t), 0.8)
	var middle := func(t: float) -> float: return (top.call(t) + bottom.call(t)) * 0.5
	var flat := func(_t: float) -> float: return 0.0042
	var proud := func(t: float) -> float: return 0.0044 + 0.0016 * sin(PI * t)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := _tint.darkened(0.78)
	_band(tool, side, [[top, flat, rim], [middle, proud, _tint.darkened(0.34)], [bottom, flat, rim]])
	var up := (top.call(0.52) as float)
	var down := (bottom.call(0.52) as float)
	var centre := (up + down) * 0.5
	var half := (up - down) * 0.5
	# Райдужка: темний обідок і насичене коло, обрізані повіками.
	for ring: Array in [[0.2, 1.08, _tint.darkened(0.72), 0.0084], [0.162, 0.92, _tint.lightened(0.3), 0.0096]]:
		for i in 16:
			var around: Array[Vector2] = [Vector2(0.52, centre)]
			for k in 2:
				var a := TAU * (i + k) / 16.0
				around.append(Vector2(0.52 + cos(a) * float(ring[0]), centre + clampf(sin(a) * half * float(ring[1]), -half * 0.9, half * 0.9)))
			for point: Vector2 in around:
				tool.set_color(ring[2])
				tool.add_vertex(_on_face(side, point.x, point.y, ring[3]))
	# Зіниця — вузька вертикальна щілина.
	for point: Array in [[0.52, centre + half * 0.88], [0.555, centre], [0.52, centre - half * 0.88],
			[0.52, centre + half * 0.88], [0.52, centre - half * 0.88], [0.485, centre]]:
		tool.set_color(CREASE)
		tool.add_vertex(_on_face(side, point[0], point[1], 0.0108))
	return tool.commit()

## Повіки: складки шкіри, що розійшлись, із темною кромкою по краю ока.
func _lid_mesh(side: float, open: float) -> ArrayMesh:
	var top := func(t: float) -> float: return RISE * open * pow(sin(PI * t), 0.75)
	var bottom := func(t: float) -> float: return -DROP * open * pow(sin(PI * t), 0.8)
	var fold := func(t: float) -> float: return (top.call(t) as float) + 0.0052 * pow(sin(PI * t), 0.5)
	var brim := func(t: float) -> float: return (top.call(t) as float) + 0.0016 * sin(PI * t)
	var under := func(t: float) -> float: return (bottom.call(t) as float) - 0.0036 * pow(sin(PI * t), 0.5)
	var seam := func(_t: float) -> float: return 0.0012
	var thick := func(t: float) -> float: return 0.0035 + 0.0075 * sin(PI * t)
	var edge := func(t: float) -> float: return 0.0048 + 0.0045 * sin(PI * t)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_band(tool, side, [[fold, seam, SKIN.darkened(0.04)], [brim, thick, SKIN.darkened(0.04)], [top, edge, CREASE]])
	_band(tool, side, [[bottom, edge, CREASE.lightened(0.15)], [under, seam, SKIN]])
	tool.generate_normals()
	return tool.commit()

static func _bezier(points: Array, t: float) -> Vector3:
	var a: Vector3 = (points[0] as Vector3).lerp(points[1], t)
	var b: Vector3 = (points[1] as Vector3).lerp(points[2], t)
	var c: Vector3 = (points[2] as Vector3).lerp(points[3], t)
	return a.lerp(b, t).lerp(b.lerp(c, t), t)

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
			var seen := open > 0.03
			_eyes[i].visible = seen
			_lids[i].visible = seen
			if seen:
				_eyes[i].mesh = _eye_mesh(side, open)
				_lids[i].mesh = _lid_mesh(side, open)
			_flares[i].albedo_color = Color(_tint.r, _tint.g, _tint.b, open * 0.5)
	_light.light_energy = glow * 3.5

## Кільце на скроні у світі: index 0,1 — ліва сторона, 2,3 — права.
func hook(index: int) -> Vector3:
	var side := -1.0 if index < 2 else 1.0
	var spot := HOOKS[index % 2]
	return global_transform * Vector3(spot.x * side, spot.y, spot.z)

## Лють: очі наливаються червоним.
func rage() -> void:
	_tint = Color(1.0, 0.3, 0.14)
	_light.light_color = Color(1.0, 0.32, 0.2)
	_update(true)

## Звідки б'є погляд.
func gaze_origin() -> Vector3:
	return global_transform * Vector3(0.0, EYE_HEIGHT, 0.2)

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
		link.inner_radius = 0.075
		link.outer_radius = 0.135
		link.rings = 8
		link.ring_segments = 5
		var iron := StandardMaterial3D.new()
		iron.albedo_color = Color(0.34, 0.29, 0.24)
		iron.metallic = 0.6
		iron.roughness = 0.5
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
		var from := hook(i)
		var to: Vector3 = (anchor as Node3D).global_position + Vector3.UP * 1.3
		_hang(_chains[i], from, to, (-1.0 if i < 2 else 1.0) * (1.0 if i % 2 == 0 else 0.72))

## Дуга ланцюга: від скроні вбік повз плечі, донизу провисає біля рук.
func _arc_point(from: Vector3, to: Vector3, t: float, wide: float) -> Vector3:
	var side := global_basis.x.normalized()
	var sag := (1.0 - lift) * 1.4 + 0.3
	return from.lerp(to, t) + side * wide * 2.4 * sin(PI * t) + Vector3.DOWN * sag * 6.0 * t * t * (1.0 - t)

## Ланки з рівним кроком уздовж дуги, кожна друга повернута на чверть.
func _hang(chain: MultiMeshInstance3D, from: Vector3, to: Vector3, wide: float) -> void:
	chain.visible = true
	var multi := chain.multimesh
	var previous := from
	var travelled := 0.0
	var used := 0
	for step in range(1, 61):
		var point := _arc_point(from, to, step / 60.0, wide)
		var span := previous.distance_to(point)
		var forward := (point - previous) / maxf(span, 0.0001)
		while travelled + span >= LINK_STEP and used < LINKS:
			var cut := LINK_STEP - travelled
			previous += forward * cut
			span -= cut
			travelled = 0.0
			var side := forward.cross(Vector3.UP if absf(forward.y) < 0.9 else Vector3.RIGHT).normalized()
			var up := side.cross(forward).normalized()
			# Тор лежить у площині XZ — кладемо вздовж ланцюга, трохи видовженим.
			var turn := Basis(-side, up, forward * 1.45) if used % 2 == 0 else Basis(up, side, forward * 1.45)
			multi.set_instance_transform(used, Transform3D(turn, previous - forward * LINK_STEP * 0.5))
			used += 1
		travelled += span
		previous = point
	multi.visible_instance_count = used
