extends Node

## ШВИДКІСТЬ ЛАП І МОМЕНТ УКУСУ. Для кожної тварини (масштаб як у грі) — з якою швидкістю (м/с) лапи
## "відштовхуються" в Walk і Gallop (щоб біг не ковзав) і на якій секунді Attack морда найдалі вперед.
## Запуск: godot_test.sh res://dev_scripts/world/animal_anim_probe.tscn [-- Fox:0.7 Wolf:1.05]

const DIR := "res://assets/models/animals/"
const STEPS := 120

func _ready() -> void:
	var list: Array = Array(OS.get_cmdline_user_args())
	if list.is_empty():
		list = ["Fox:0.7", "Wolf:1.05"]
	for item: String in list:
		var parts := item.split(":")
		_check(parts[0], float(parts[1]) if parts.size() > 1 else 1.0)
	get_tree().quit()

func _check(kind: String, height: float) -> void:
	var model := (load(DIR + kind + ".gltf") as PackedScene).instantiate() as Node3D
	add_child(model)
	var bounds := _bounds(model)
	var factor := height / bounds.size.y
	var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var animation := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	print("%s: висота моделі %.2f, масштаб у грі %.3f, довжина %.2f м" % [kind, bounds.size.y, factor, bounds.size.z * factor])
	var feet := []
	for bone: String in ["FF.L", "FF.R", "FFB.L", "FFB.R"]:
		if skeleton.find_bone(bone) >= 0:
			feet.append(skeleton.find_bone(bone))
	for clip: String in ["Walk", "Gallop"]:
		var speeds := []
		var length := animation.get_animation(clip).length
		for bone: int in feet:
			var points := []
			for step in STEPS:
				animation.play(clip)
				animation.seek(length * step / STEPS, true)
				points.append(_at(skeleton, model, bone) * factor)
			var low := 1.0e9
			var high := -1.0e9
			for p: Vector3 in points:
				low = minf(low, p.y)
				high = maxf(high, p.y)
			var floor_line := low + (high - low) * 0.15
			var sum := 0.0
			var count := 0
			for i in STEPS:
				var a: Vector3 = points[i]
				var b: Vector3 = points[(i + 1) % STEPS]
				if a.y <= floor_line and b.y <= floor_line and b.z < a.z:
					sum += (a.z - b.z) / (length / STEPS)
					count += 1
			if count > 0:
				speeds.append(sum / count)
		var total := 0.0
		for s: float in speeds:
			total += s
		print("  %-6s %.2f с: лапи %.2f м/с (%s)" % [clip, length, total / maxi(speeds.size(), 1),
			", ".join(PackedStringArray(speeds.map(func(s: float) -> String: return "%.1f" % s)))])
	var jump_length := animation.get_animation("Gallop_Jump").length
	var jump := "  Gallop_Jump %.2f с, тулуб і найнижча лапа (y м):" % jump_length
	for step in 13:
		animation.play("Gallop_Jump")
		animation.seek(jump_length * step / 12.0, true)
		var low := 1.0e9
		for bone: int in feet:
			low = minf(low, _at(skeleton, model, bone).y * factor)
		jump += "
    t=%.2f тулуб %.2f лапа %.2f" % [jump_length * step / 12.0, _at(skeleton, model, 0).y * factor, low]
	print(jump)
	var head := skeleton.find_bone("Head")
	var attack_length := animation.get_animation("Attack").length
	var line := "  Attack %.2f с, морда (z м, y м) за часом:" % attack_length
	for step in 17:
		animation.play("Attack")
		animation.seek(attack_length * step / 16.0, true)
		var p := _at(skeleton, model, head) * factor
		line += "\n    t=%.2f z=%+.2f y=%.2f" % [attack_length * step / 16.0, p.z, p.y]
	print(line)
	model.queue_free()

func _at(skeleton: Skeleton3D, model: Node3D, bone: int) -> Vector3:
	var to_model := Transform3D.IDENTITY
	var node: Node3D = skeleton
	while node != null and node != model:
		to_model = node.transform * to_model
		node = node.get_parent() as Node3D
	return to_model * skeleton.get_bone_global_pose(bone).origin

func _bounds(model: Node3D) -> AABB:
	var to_local := model.global_transform.affine_inverse()
	var bounds := AABB()
	var first := true
	for child in model.find_children("*", "VisualInstance3D", true, false):
		var instance := child as VisualInstance3D
		var box: AABB = to_local * (instance.global_transform * instance.get_aabb())
		bounds = box if first else bounds.merge(box)
		first = false
	return bounds
