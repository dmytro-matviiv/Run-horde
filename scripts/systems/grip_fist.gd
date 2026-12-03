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

func _open_arm(skeleton: Skeleton3D) -> void:
	var upper := skeleton.get_bone_parent(skeleton.get_bone_parent(_hand))
	if upper < 0:
		return
	var right := skeleton.get_bone_global_rest(skeleton.find_bone("hand_r")).origin
	right -= skeleton.get_bone_global_rest(skeleton.find_bone("hand_l")).origin
	var outward := right.normalized() * (-1.0 if side == "_l" else 1.0)
	var d := _direction(skeleton, upper, _hand)
	_turn(skeleton, upper, Quaternion(d, (d + outward * tan(deg_to_rad(arm_out))).normalized()))

func _hold_staff(skeleton: Skeleton3D) -> void:
	var lower := skeleton.get_bone_parent(_hand)
	var upper := skeleton.get_bone_parent(lower) if lower >= 0 else -1
	if upper < 0:
		return
	var inv := skeleton.global_transform.basis.orthonormalized().inverse()
	var up := (inv * Vector3.UP).normalized()
	var right_hand := skeleton.get_bone_global_rest(skeleton.find_bone("hand_r")).origin
	var left_hand := skeleton.get_bone_global_rest(skeleton.find_bone("hand_l")).origin
	var right := right_hand - left_hand
	right = (right - up * right.dot(up)).normalized()
	var forward := up.cross(right).normalized()
	var outward := -right if side == "_l" else right
	# Плече: лікоть не заходить за спину й не притискається до тулуба.
	var d := _direction(skeleton, upper, lower)
	var want := d
	want += forward * maxf(UPPER_FORWARD - want.dot(forward), 0.0)
	want += outward * maxf(UPPER_OUT - want.dot(outward), 0.0)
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
	if d.dot(outward) < FORE_OUT:
		want = d + outward * (FORE_OUT - d.dot(outward))
		_turn(skeleton, lower, Quaternion(d, want.normalized()))
	var axis := (inv * staff_axis).normalized()
	# Скрут передпліччя (поворот долоні), щоб кисть доверталась якнайменше.
	d = _direction(skeleton, lower, _hand)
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
