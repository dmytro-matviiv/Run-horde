extends Node

## Де руки жителя в момент удару анімації (щоб ковадло стояло там, куди б'є коваль).
## Результат — у координатах жителя: +Z — вперед (куди дивиться), +Y — вгору.

func _ready() -> void:
	var path := "res://scenes/world/haven/npcs/smith.scn"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		path = args[0]
	var root: Node3D = (load(path) as PackedScene).instantiate()
	add_child(root)
	var ap: AnimationPlayer = root.find_children("*", "AnimationPlayer", true, false)[0]
	var sk: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]
	print("ANIMS: ", ap.get_animation_list())
	var bones := []
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		if n.contains("hand") or n.contains("foot") or n == "head":
			bones.append(n)
	print("BONES: ", bones)
	var idle := String(root.get_meta(&"idle_anim", "TreeChopping"))
	var anim_name := idle if ap.has_animation(idle) else ap.get_animation_list()[0]
	ap.play(anim_name)
	var length := ap.get_animation(anim_name).length
	print("ANIM ", anim_name, " length ", length, " loop ", ap.get_animation(anim_name).loop_mode)
	await get_tree().process_frame
	var hr := sk.find_bone("hand_r")
	var hl := sk.find_bone("hand_l")
	var inv := root.global_transform.affine_inverse()
	var low := 1e9
	var low_t := 0.0
	var samples := []
	var t := 0.0
	while t <= length + 0.001:
		ap.seek(t, true)
		sk.force_update_all_bone_transforms()
		var r: Vector3 = inv * (sk.global_transform * sk.get_bone_global_pose(hr)).origin
		var l: Vector3 = inv * (sk.global_transform * sk.get_bone_global_pose(hl)).origin
		var mid := (r + l) * 0.5
		samples.append([snappedf(t, 0.01), mid])
		if mid.y < low:
			low = mid.y
			low_t = t
		t += 0.05
	for s in samples:
		print("t=", s[0], " mid=", Vector3(snappedf(s[1].x, 0.01), snappedf(s[1].y, 0.01), snappedf(s[1].z, 0.01)))
	print("LOWEST at t=", low_t, " y=", low)
	get_tree().quit(0)
