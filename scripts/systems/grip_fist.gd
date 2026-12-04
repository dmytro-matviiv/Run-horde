extends SkeletonModifier3D
class_name GripFist

## РУКА ЗІ ЗБРОЄЮ — поверх будь-якої анімації:
##  - кулак: пальці зімкнуті як у лівій руці Idle_Torch (там рука справді
##    стискає держак); для правої руки — той самий кулак, віддзеркалений;
##  - wrist_tilt: кисть опущена (ліктьове відведення) — у спокої меч
##    дивиться лезом униз-вперед, як у лицаря на картині;
##  - torch_arm: уся рука (ключиця, плече, передпліччя, кисть) — у позі
##    Idle_Torch: зігнута, кисть біля грудей; так маг тримає посох рівно
##    і в місті, і в бою (друга рука вільна для чар).

const SOURCE := "res://assets/animations/character/Idle_Torch.res"
const FINGERS := ["index", "middle", "ring", "pinky", "thumb"]
const ARM := ["clavicle", "upperarm", "lowerarm", "hand"]
## Як віддзеркалити кватерніон лівої кістки на праву.
static var MIRROR := Vector4(1, -1, -1, 1)

var side := "_r"
var wrist_tilt := 0.0
## Руку відведено від тулуба на стільки градусів (щоб зброя в опущеній
## руці не чіпляла стегно й броню).
var arm_out := 0.0
var torch_arm := false
## Рука тримає вертикальний посох (UprightGrip): лікоть трохи вперед і вбік,
## передпліччя зігнуте, кисть доповернута так, щоб вісь руків'я в кулаці
## (grip_axis) збіглася з віссю посоха (staff_axis) — тоді пальці справді
## обхоплюють держак, а не встромлені в нього.
var staff_upright := false
## Рука з луком (ліва): 0 — немає лука, 1 — спокій (лук біля стегна майже
## горизонтально, тятивою догори), 2 — бій (лук вертикально перед тілом,
## тятивою до себе).
var bow_pose := 0
## Для лука в бою: точка хвату лівої та правої кисті (локально) і вісь
## кулака правої; права рука береться за тятиву, що на string_depth метрів
## позаду руків'я.
var bow_palm := Vector3.ZERO
var draw_palm := Vector3.ZERO
var draw_axis := Vector3(0, 0, 1)
var string_depth := 0.16
## Вісь руків'я в кулаці, у локальних координатах кисті (від мізинця до
## великого пальця).
var grip_axis := Vector3(0, 0, 1)
## Куди дивиться верхівка посоха, у світі (задає UprightGrip).
var staff_axis := Vector3.UP
## Передпліччя не опускається нижче цього кута від прямовисної, градуси.
const MIN_BEND := 78.0
## Плече: найменша частка напрямку вперед і вбік від тіла.
const UPPER_FORWARD := 0.06
const UPPER_OUT := 0.3
const FORE_OUT := 0.08
## Наскільки ключиця подається до тятиви лука, градуси.
const COLLAR_DEG := 24.0

## Сторона -> {кістка: поворот} (кулак) і рука смолоскипа (лише ліва).
static var _fists := {}
static var _arm := {}
var _bones: Array = []
var _arm_bones: Array = []
var _hand := -1

static func _source() -> Animation:
	return load(SOURCE)

static func _fist(side_suffix: String) -> Dictionary:
	if _fists.has(side_suffix):
		return _fists[side_suffix]
	var result := {}
	var anim := _source()
	for t in anim.get_track_count():
		if anim.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		var bone_name := String(anim.track_get_path(t)).get_slice(":", 1)
		for finger: String in FINGERS:
			if bone_name.begins_with(finger + "_") and bone_name.ends_with("_l") and not bone_name.contains("leaf"):
				var q := anim.rotation_track_interpolate(t, 0.0)
				if side_suffix == "_r":
					q = Quaternion(q.x * MIRROR.x, q.y * MIRROR.y, q.z * MIRROR.z, q.w * MIRROR.w)
				result[bone_name.trim_suffix("_l") + side_suffix] = q
	_fists[side_suffix] = result
	return result

static func _torch_arm() -> Dictionary:
	if not _arm.is_empty():
		return _arm
	var anim := _source()
	for t in anim.get_track_count():
		if anim.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		var bone_name := String(anim.track_get_path(t)).get_slice(":", 1)
		if not bone_name.ends_with("_l"):
			continue
		for part: String in ARM:
			if bone_name.begins_with(part):
				_arm[bone_name] = anim.rotation_track_interpolate(t, 0.0)
	return _arm

func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	if _bones.is_empty():
		var pose := _fist(side)
		for bone_name: String in pose:
			var bone := skeleton.find_bone(bone_name)
			if bone >= 0:
				_bones.append([bone, pose[bone_name]])
		_hand = skeleton.find_bone("hand" + side)
		if torch_arm and side == "_l":
			var arm := _torch_arm()
			for bone_name: String in arm:
				var bone := skeleton.find_bone(bone_name)
				if bone >= 0:
					_arm_bones.append([bone, arm[bone_name]])
	for entry: Array in _arm_bones:
		skeleton.set_bone_pose_rotation(entry[0], entry[1])
	for entry: Array in _bones:
		skeleton.set_bone_pose_rotation(entry[0], entry[1])
	if wrist_tilt != 0.0 and _hand >= 0:
		var q := skeleton.get_bone_pose_rotation(_hand)
		skeleton.set_bone_pose_rotation(_hand, q * Quaternion(Vector3.RIGHT, deg_to_rad(wrist_tilt)))
	if arm_out != 0.0 and _hand >= 0:
		_open_arm(skeleton)
	if staff_upright and _hand >= 0:
		_hold_staff(skeleton)
	if bow_pose > 0 and _hand >= 0:
		_hold_bow(skeleton)

## Наскільки рука зі зброєю відставлена вбік заради широкого одягу.
func _spread() -> float:
	return tan(deg_to_rad(arm_out))

func _open_arm(skeleton: Skeleton3D) -> void:
	var upper := skeleton.get_bone_parent(skeleton.get_bone_parent(_hand))
	if upper < 0:
		return
	var right := skeleton.get_bone_global_rest(skeleton.find_bone("hand_r")).origin
	right -= skeleton.get_bone_global_rest(skeleton.find_bone("hand_l")).origin
	var outward := right.normalized() * (-1.0 if side == "_l" else 1.0)
	var d := _direction(skeleton, upper, _hand)
	_turn(skeleton, upper, Quaternion(d, (d + outward * tan(deg_to_rad(arm_out))).normalized()))

## Напрямки героя в координатах скелета: [вгору, уперед, назовні від тіла
## з боку цієї руки].
func _sides(skeleton: Skeleton3D) -> Array:
	var up := (skeleton.global_transform.basis.orthonormalized().inverse() * Vector3.UP).normalized()
	var right := skeleton.get_bone_global_rest(skeleton.find_bone("hand_r")).origin \
			- skeleton.get_bone_global_rest(skeleton.find_bone("hand_l")).origin
	right = (right - up * right.dot(up)).normalized()
	var forward := up.cross(right).normalized()
	return [up, forward, -right if side == "_l" else right]

## Положення лука: Y — уздовж плечей, Z — спинка (куди летить стріла).
static func bow_frame(pose: int, up: Vector3, forward: Vector3, left: Vector3) -> Basis:
	var along: Vector3
	var face: Vector3
	if pose == 1:
		along = (left * 0.95 + up * 0.31).normalized()
		face = -up * 0.86 + forward * 0.5
	else:
		along = (up * 0.985 + left * 0.17).normalized()
		# Трохи довернутий, щоб тятива проходила повз передпліччя.
		face = (forward + left * 0.55).normalized()
	face = (face - along * face.dot(along)).normalized()
	return Basis(along.cross(face), along, face)

func _hold_staff(skeleton: Skeleton3D) -> void:
	var lower := skeleton.get_bone_parent(_hand)
	var upper := skeleton.get_bone_parent(lower) if lower >= 0 else -1
	if upper < 0:
		return
	var sides := _sides(skeleton)
	var up: Vector3 = sides[0]
	var forward: Vector3 = sides[1]
	var outward: Vector3 = sides[2]
	# Плече: лікоть не заходить за спину й не притискається до тулуба.
	var d := _direction(skeleton, upper, lower)
	var want := d
	want += forward * maxf(UPPER_FORWARD - want.dot(forward), 0.0)
	want += outward * maxf(UPPER_OUT + _spread() - want.dot(outward), 0.0)
	_turn(skeleton, upper, Quaternion(d, want.normalized()))
	# Передпліччя: опущену руку згинаємо вперед, як із посохом-ціпком.
	d = _direction(skeleton, lower, _hand)
	var angle := d.angle_to(-up)
	if angle < deg_to_rad(MIN_BEND) or d.dot(forward) < 0.35:
		var bend := maxf(angle, deg_to_rad(MIN_BEND))
		var ahead := (forward + outward * 0.25).normalized()
		want = -up * cos(bend) + ahead * sin(bend)
		_turn(skeleton, lower, Quaternion(d, want.normalized()))
	# І не заходить перед грудьми досередини — інакше держак перед обличчям.
	d = _direction(skeleton, lower, _hand)
	if d.dot(outward) < FORE_OUT + _spread() * 0.5:
		want = d + outward * (FORE_OUT + _spread() * 0.5 - d.dot(outward))
		_turn(skeleton, lower, Quaternion(d, want.normalized()))
	var inv := skeleton.global_transform.basis.orthonormalized().inverse()
	_close_around(skeleton, lower, (inv * staff_axis).normalized())

func _hold_bow(skeleton: Skeleton3D) -> void:
	var lower := skeleton.get_bone_parent(_hand)
	var upper := skeleton.get_bone_parent(lower) if lower >= 0 else -1
	if upper < 0:
		return
	var sides := _sides(skeleton)
	var up: Vector3 = sides[0]
	var forward: Vector3 = sides[1]
	var outward: Vector3 = sides[2]
	# Коли тулуб лежить чи перекочується, руку лишаємо анімації.
	var spine := _direction(skeleton, skeleton.find_bone("pelvis"), skeleton.find_bone("neck_01"))
	var weight := smoothstep(0.55, 0.8, spine.dot(up))
	if weight <= 0.0:
		return
	var upper_want: Vector3
	var lower_want: Vector3
	if bow_pose == 1:
		# Пишний одяг: кисть із луком ще й трохи вперед та вище, інакше
		# нижнє плече лука тоне в полах.
		upper_want = -up * 0.94 + forward * (0.05 + _spread() * 2.2) + outward * (0.34 + _spread())
		lower_want = -up * (0.45 - _spread() * 1.3) + forward * 0.88 - outward * (0.12 - _spread() * 0.5)
	else:
		upper_want = -up * 0.57 + forward * 0.64 + outward * 0.38
		lower_want = up * 0.1 + forward * 0.97 - outward * 0.16
	var d := _direction(skeleton, upper, lower)
	_turn(skeleton, upper, Quaternion(d, d.slerp(upper_want.normalized(), weight).normalized()))
	d = _direction(skeleton, lower, _hand)
	_turn(skeleton, lower, Quaternion(d, d.slerp(lower_want.normalized(), weight).normalized()))
	var axis := bow_frame(bow_pose, up, forward, outward).y
	if bow_pose == 1:
		# Біля стегна байдуже, яким боком кулак: беремо природніший.
		var now := skeleton.get_bone_global_pose(_hand).basis.orthonormalized() * grip_axis
		if now.dot(axis) < 0.0:
			axis = -axis
	_close_around(skeleton, lower, axis)
	if bow_pose == 2:
		_draw_string(skeleton, bow_frame(2, up, forward, outward), up, forward, -outward, weight)

## Права рука бере тятиву біля середини: двокісткова досяжність, лікоть
## убік і трохи вниз, кулак довкола тятиви.
func _draw_string(skeleton: Skeleton3D, bow: Basis, up: Vector3, forward: Vector3, right: Vector3, weight: float) -> void:
	var hand := skeleton.find_bone("hand_r")
	if hand < 0 or draw_palm == Vector3.ZERO:
		return
	var lower := skeleton.get_bone_parent(hand)
	var upper := skeleton.get_bone_parent(lower)
	var metre := 1.0 / maxf(skeleton.global_transform.basis.get_scale().x, 0.0001)
	var at := skeleton.get_bone_global_pose(_hand) * bow_palm - bow.z * string_depth * metre
	var fingers := _fist("_r")
	for bone_name: String in fingers:
		var bone := skeleton.find_bone(bone_name)
		if bone >= 0:
			skeleton.set_bone_pose_rotation(bone, fingers[bone_name])
	var collar := skeleton.get_bone_parent(upper)
	var bones := [collar, upper, lower, hand]
	var before := bones.map(func(b: int) -> Quaternion: return skeleton.get_bone_pose_rotation(b))
	# Плече подається вперед за рукою — інакше кисть не дістає тятиви.
	var out := _direction(skeleton, collar, upper)
	var reach := (at - skeleton.get_bone_global_pose(collar).origin).normalized()
	var turn := minf(out.angle_to(reach), deg_to_rad(COLLAR_DEG))
	if out.cross(reach).length() > 0.001:
		_turn(skeleton, collar, Quaternion(out.cross(reach).normalized(), turn))
	var pole := (right - up * 0.35 - forward * 0.15).normalized()
	for _pass in 3:
		var pose := skeleton.get_bone_global_pose(hand)
		_reach(skeleton, upper, lower, hand, at - (pose * draw_palm - pose.origin), pole)
		var now := (skeleton.get_bone_global_pose(hand).basis.orthonormalized() * draw_axis).normalized()
		_turn(skeleton, hand, Quaternion(now, bow.y if now.dot(bow.y) >= 0.0 else -bow.y))
	for i in bones.size():
		var q: Quaternion = before[i]
		skeleton.set_bone_pose_rotation(bones[i], q.slerp(skeleton.get_bone_pose_rotation(bones[i]), weight))

static func _reach(skeleton: Skeleton3D, upper: int, lower: int, hand: int, target: Vector3, pole: Vector3) -> void:
	var shoulder := skeleton.get_bone_global_pose(upper).origin
	var a := shoulder.distance_to(skeleton.get_bone_global_pose(lower).origin)
	var b := skeleton.get_bone_global_pose(lower).origin.distance_to(skeleton.get_bone_global_pose(hand).origin)
	var toward := (target - shoulder).normalized()
	var length := clampf(shoulder.distance_to(target), absf(a - b) * 1.05, (a + b) * 0.995)
	var side_way := (pole - toward * pole.dot(toward)).normalized()
	var cosine := clampf((a * a + length * length - b * b) / (2.0 * a * length), -1.0, 1.0)
	var elbow := shoulder + (toward * cosine + side_way * sqrt(1.0 - cosine * cosine)) * a
	_turn(skeleton, upper, Quaternion(_direction(skeleton, upper, lower), (elbow - shoulder).normalized()))
	var end := shoulder + toward * length
	_turn(skeleton, lower, Quaternion(_direction(skeleton, lower, hand),
			(end - skeleton.get_bone_global_pose(lower).origin).normalized()))

## Скрут передпліччя (поворот долоні) і доворот кисті: вісь руків'я в кулаці
## збігається з axis.
func _close_around(skeleton: Skeleton3D, lower: int, axis: Vector3) -> void:
	var d := _direction(skeleton, lower, _hand)
	var now := skeleton.get_bone_global_pose(_hand).basis.orthonormalized() * grip_axis
	var from := now - d * now.dot(d)
	var to := axis - d * axis.dot(d)
	if from.length() > 0.05 and to.length() > 0.05:
		_turn(skeleton, lower, Quaternion(d, from.normalized().signed_angle_to(to.normalized(), d)))
	now = (skeleton.get_bone_global_pose(_hand).basis.orthonormalized() * grip_axis).normalized()
	_turn(skeleton, _hand, Quaternion(now, axis))

static func _direction(skeleton: Skeleton3D, from: int, to: int) -> Vector3:
	return (skeleton.get_bone_global_pose(to).origin - skeleton.get_bone_global_pose(from).origin).normalized()

## Доповернути кістку на q (у координатах скелета) разом із усім, що нижче.
static func _turn(skeleton: Skeleton3D, bone: int, q: Quaternion) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var gp := skeleton.get_bone_global_pose(bone).basis.orthonormalized()
	var pg := skeleton.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	skeleton.set_bone_pose_rotation(bone, (pg.inverse() * (Basis(q) * gp)).get_rotation_quaternion())
