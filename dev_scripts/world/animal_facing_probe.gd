extends Node

## КУДИ ДИВИТЬСЯ ТВАРИНА: для кожної моделі набору й кожного руху — вектор «хвіст → голова» у просторі
## моделі. Ворог у грі обертається так, ніби морда дивиться в +Z (enemy_3d._face), тож z має бути > 0.
## Запуск: godot_test.sh res://dev_scripts/world/animal_facing_probe.tscn [-- Fox Wolf]

const DIR := "res://assets/models/animals/"
const ALL := ["Alpaca", "Bull", "Cow", "Deer", "Donkey", "Fox", "Horse", "Horse_White", "Husky", "ShibaInu", "Stag", "Wolf"]

func _ready() -> void:
	var kinds: Array = Array(OS.get_cmdline_user_args())
	var verbose := kinds.has("-v")
	kinds.erase("-v")
	if kinds.is_empty():
		kinds = ALL
	for kind: String in kinds:
		_check(kind, verbose)
	get_tree().quit()

func _check(kind: String, verbose: bool) -> void:
	var model := (load(DIR + kind + ".gltf") as PackedScene).instantiate() as Node3D
	add_child(model)
	var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var animation := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var names: Array = []
	for i in skeleton.get_bone_count():
		names.append(skeleton.get_bone_name(i))
	if verbose:
		print(kind, " bones: ", ", ".join(PackedStringArray(names)))
	var head := _bone(names, ["Head"])
	var tail := _bone(names, ["Tail"])
	var root := _bone(names, ["Hips", "Body", "Root", "Torso"])
	print("%s: head=%s tail=%s root=%s" % [kind, names[head] if head >= 0 else "?", names[tail] if tail >= 0 else "?", names[root] if root >= 0 else "?"])
	if head < 0 or tail < 0:
		model.queue_free()
		return
	animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip: String in animation.get_animation_list():
		var length := animation.get_animation(clip).length
		var line := "  %-16s %.2f с:" % [clip, length]
		for step in 8:
			animation.play(clip)
			animation.seek(length * step / 8.0, true)
			var at_head := _at(skeleton, model, head)
			var at_tail := _at(skeleton, model, tail)
			var d := at_head - at_tail
			var yaw := rad_to_deg(atan2(d.x, d.z))
			line += " %4d°(%+.1f)" % [roundi(yaw), (at_head.z + at_tail.z) * 0.5]
		print(line)
	model.queue_free()

func _bone(names: Array, wanted: Array) -> int:
	for part: String in wanted:
		for i in names.size():
			if String(names[i]).to_lower() == part.to_lower():
				return i
	for part: String in wanted:
		for i in names.size():
			if String(names[i]).to_lower().contains(part.to_lower()):
				return i
	return -1

func _at(skeleton: Skeleton3D, model: Node3D, bone: int) -> Vector3:
	var to_model := Transform3D.IDENTITY
	var node: Node3D = skeleton
	while node != null and node != model:
		to_model = node.transform * to_model
		node = node.get_parent() as Node3D
	return to_model * skeleton.get_bone_global_pose(bone).origin
