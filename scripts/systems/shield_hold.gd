extends Node
class_name ShieldHold

## Щит у лівій руці. Коли рука опущена, він висить на ній, як припасовано
## (data/weapon_grips.json). Коли передпліччя лежить горизонтально (бойова
## стійка), щит не лягає набік разом із рукою: стоїть РІВНО, заокругленням
## донизу, плазом перед передпліччям і лицем уперед.

## Де за щитом кисть: частка ширини вбік від середини, частка висоти вгору
## від середини й відстань позаду задньої грані (метри).
const SIDE := 0.19
const RAISE := 0.14
const BEHIND := 0.085
## Горизонтальність передпліччя (0..1), з якої щит починає вирівнюватись.
const FLAT_FROM := 0.35
const FLAT_FULL := 0.7

var shield: Node3D
var body: Node3D
var grip := Transform3D.IDENTITY
## На скільки метрів рівний щит винесено далі від тіла (пишний одяг).
var clear := 0.0
var _pivot := Vector3.ZERO
## Положення щита в координатах скелета (разом із героєм рухається й без
## нової пози).
var _local := Transform3D.IDENTITY
var _skeleton: Skeleton3D

static func attach(shield_node: Node3D, model_root: Node3D, grip_xf: Transform3D) -> void:
	var hold := ShieldHold.new()
	hold.name = "ShieldHold"
	hold.shield = shield_node
	hold.body = model_root
	hold.grip = grip_xf
	shield_node.get_parent().add_child(hold)

func _ready() -> void:
	process_priority = 100
	var box := AABB()
	var first := true
	var meshes := shield.find_children("*", "MeshInstance3D", true, false)
	if shield is MeshInstance3D:
		meshes.append(shield)
	for mesh: MeshInstance3D in meshes:
		var xf := Transform3D.IDENTITY
		var node: Node = mesh
		while node != shield:
			xf = (node as Node3D).transform * xf
			node = node.get_parent()
		var local := xf * mesh.get_aabb()
		box = local if first else box.merge(local)
		first = false
	var center := box.get_center()
	_pivot = Vector3(center.x - box.size.x * SIDE, center.y + box.size.y * RAISE, box.position.z - BEHIND)
	var attachment := get_parent() as BoneAttachment3D
	if attachment != null and attachment.get_parent() is Skeleton3D:
		var skeleton := attachment.get_parent() as Skeleton3D
		# Пози після модифікаторів (кулак) видно лише в цю мить.
		skeleton.skeleton_updated.connect(_on_pose.bind(skeleton, attachment))

func _on_pose(skeleton: Skeleton3D, attachment: BoneAttachment3D) -> void:
	if body == null or not is_instance_valid(body) or not body.is_inside_tree() or not skeleton.is_inside_tree():
		return
	var hand_bone := attachment.bone_idx
	var elbow_bone := skeleton.get_bone_parent(hand_bone)
	if elbow_bone < 0:
		return
	var hand := skeleton.global_transform * skeleton.get_bone_global_pose(hand_bone)
	var elbow := skeleton.global_transform * skeleton.get_bone_global_pose(elbow_bone).origin
	var hung := hand * grip
	var arm := hand.origin - elbow
	var flat := Vector3(arm.x, 0.0, arm.z)
	var weight := smoothstep(FLAT_FROM, FLAT_FULL, flat.length() / maxf(arm.length(), 0.001))
	var result := hung
	if weight > 0.0:
		var yaw := body.global_rotation.y
		var forward := Vector3(sin(yaw), 0.0, cos(yaw))
		var left := Vector3(cos(yaw), 0.0, -sin(yaw))
		# Лице щита — упоперек передпліччя, уперед і трохи назовні.
		var face := Vector3.UP.cross(flat.normalized())
		if face.dot(forward + left * 0.4) < 0.0:
			face = -face
		face = face.slerp(forward, 0.25).normalized()
		var size := hung.basis.get_scale().x
		var upright := Basis(Vector3.UP.cross(face), Vector3.UP, face)
		var turn := hung.basis.orthonormalized().get_rotation_quaternion().slerp(upright.get_rotation_quaternion(), weight)
		var basis := Basis(turn).scaled(Vector3.ONE * size)
		var held := hand.origin - upright.scaled(Vector3.ONE * size) * _pivot
		var away := (forward + left * 0.5).normalized() * clear * weight
		result = Transform3D(basis, hung.origin.lerp(held, weight) + away)
	_local = skeleton.global_transform.affine_inverse() * result
	_skeleton = skeleton
	_place()

func _process(_delta: float) -> void:
	_place()

func _place() -> void:
	if _skeleton == null or not is_instance_valid(shield):
		return
	shield.top_level = true
	shield.global_transform = _skeleton.global_transform * _local
