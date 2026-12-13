extends Node3D
class_name UprightGrip

## Посох у руці чаклуна: рука його тримає (посох іде за кистю), але стоїть
## він РІВНО — вертикально вгору від землі, лише трохи нахилений уперед,
## як у справжніх чарівників. Поворот кисті в анімації на нього не впливає,
## тож посох не лізе в голову, хоч би що робила рука.
##
## Вузол висить на кістці кисті (BoneAttachment3D), але top_level — поворот
## кістки не успадковує (інакше посох хитався б із запізненням на кадр).
## Модель посоха — його дитина без власного повороту. Щокадру ставимо
## світове положення самі: точка — кисть, поворот — лише свій, рівний.

## Нахил верхівки вперед, градуси.
const LEAN_DEG := 6.0
## Де рука тримає посох: частка довжини від низу.
const HOLD_AT := 0.45
## Ближче до осі тіла посох не підходить (метри) — щоб не пройшов крізь
## голову, коли рука перед грудьми: його відсуває вбік, на праву руку.
const MIN_SIDE := 0.36

## Корінь моделі героя — звідти беремо, куди він дивиться.
var body: Node3D
## Масштаб посоха відносно масштабу кисті (як у звичайному хваті).
var scale_ratio := 1.0
## Точка хвату в координатах моделі посоха (на її довгій осі Y).
var hold_point := Vector3.ZERO
## Свій герой: точка хвату посеред кулака, у локальних координатах кисті
## (та сама, що в мечів). INF — старі герої, посох у зап'ясті.
var palm := Vector3.INF
## Та сама точка в координатах скелета — з пози ПІСЛЯ кулака (GripFist).
var _palm_posed := Vector3.INF

## Обгортає вже зібрану модель посоха.
static func wrap(staff: Node3D, model_root: Node3D, ratio: float) -> UprightGrip:
	var grip := UprightGrip.new()
	grip.body = model_root
	grip.scale_ratio = ratio
	grip.add_child(staff)
	staff.transform = Transform3D.IDENTITY
	grip.hold_point = _hold_point(staff)
	return grip

func _ready() -> void:
	top_level = true
	process_priority = 100   # після анімації (кістки вже на місці)
	var attachment := get_parent() as BoneAttachment3D
	if palm != Vector3.INF and attachment != null and attachment.get_parent() is Skeleton3D:
		# Модифікатори (кулак, поворот кисті) видно лише в цю мить.
		var skeleton := attachment.get_parent() as Skeleton3D
		skeleton.skeleton_updated.connect(_on_pose.bind(skeleton, attachment))
	_place()

func _on_pose(skeleton: Skeleton3D, attachment: BoneAttachment3D) -> void:
	_palm_posed = skeleton.get_bone_global_pose(attachment.bone_idx) * palm
	_place()

func _process(_delta: float) -> void:
	_place()

func _place() -> void:
	var hand := get_parent() as Node3D
	if hand == null or body == null or not is_instance_valid(body) or not body.is_inside_tree() or not is_inside_tree():
		return
	var held_by := hand as BoneAttachment3D
	var fist: GripFist = null
	if palm != Vector3.INF and held_by != null and held_by.get_parent() is Skeleton3D:
		var rig := held_by.get_parent() as Skeleton3D
		fist = rig.get_node_or_null("GripFist" + String(rig.get_bone_name(held_by.bone_idx)).right(2)) as GripFist
	var yaw := Basis(Vector3.UP, body.global_rotation.y)
	var basis := Basis(yaw.x, deg_to_rad(LEAN_DEG)) * yaw
	if fist != null and fist.bow_pose > 0:
		# Лук: своя орієнтація (спокій — біля стегна, бій — вертикально).
		basis = GripFist.bow_frame(fist.bow_pose, Vector3.UP, yaw.z, yaw.x)
	var world_scale := scale_ratio * hand.global_basis.get_scale().x
	var scaled := basis.scaled(Vector3.ONE * world_scale)
	# Кисть — з пози кістки (BoneAttachment може ще не оновитись у цьому кадрі).
	var at := hand.global_position
	var attachment := hand as BoneAttachment3D
	if attachment != null and attachment.get_parent() is Skeleton3D:
		var skeleton := attachment.get_parent() as Skeleton3D
		var pose := skeleton.get_bone_global_pose(attachment.bone_idx)
		at = skeleton.global_transform * pose.origin
		if palm != Vector3.INF:
			# Свій герой: посох точно крізь кулак; від тіла його тримає поза
			# руки (GripFist), тож нікуди не відсуваємо.
			var posed := _palm_posed if _palm_posed != Vector3.INF else pose * palm
			global_transform = Transform3D(scaled, skeleton.global_transform * posed - scaled * hold_point)
			if fist != null:
				fist.staff_axis = basis.y
			return
	# Відстань від осі тіла (по горизонталі). Замало — відсуваємо назовні,
	# змішуючи напрямок руки з правим боком героя.
	var axis := body.global_position
	var flat := Vector3(at.x - axis.x, 0.0, at.z - axis.z)
	if flat.length() < MIN_SIDE:
		# Відсуваємо в бік руки, що тримає (а не на праву: посох у лівій
		# опинявся за спиною).
		var right := -yaw.x
		var outward := flat.normalized() if flat.length() > 0.05 else right
		outward = outward.lerp(right, 0.5).normalized()
		at = Vector3(axis.x, at.y, axis.z) + outward * MIN_SIDE
	global_transform = Transform3D(scaled, at - scaled * hold_point)

## Точка хвату. Моделі з items/ уже мають її в початку координат (вісь
## древка — Y); для решти — на осі посоха на HOLD_AT довжини від низу.
static func _hold_point(staff: Node3D) -> Vector3:
	var box := AABB()
	var first := true
	for node in staff.find_children("*", "MeshInstance3D", true, false) + ([staff] if staff is MeshInstance3D else []):
		var mesh := node as MeshInstance3D
		if mesh == null or mesh.mesh == null:
			continue
		var local := _relative(staff, mesh) * mesh.get_aabb()
		box = local if first else box.merge(local)
		first = false
	if first:
		return Vector3.ZERO
	if box.position.y < -0.1 and box.end.y > 0.1:
		return Vector3.ZERO
	var center := box.get_center()
	return Vector3(center.x, box.position.y + box.size.y * HOLD_AT, center.z)

static func _relative(root: Node3D, node: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != root:
		if current is Node3D:
			xf = (current as Node3D).transform * xf
		current = current.get_parent()
	return xf
