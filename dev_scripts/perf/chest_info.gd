extends Node

## Скільки окремих монеток у золотій скрині.

func _ready() -> void:
	var tool := preload("res://dev_scripts/perf/lite_tiles.gd").new()
	var root: Node3D = (load("res://assets/models/dungeon/Chest_Gold.fbx") as PackedScene).instantiate()
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		var to_root: Transform3D = tool._relative(instance, root)
		for s in instance.mesh.get_surface_count():
			var boxes: Array = tool._stones(instance.mesh, s, to_root)
			var sizes := PackedStringArray()
			for box: AABB in boxes.slice(0, 4):
				sizes.append(str(box.size.snappedf(0.001)))
			print("CH: %s #%d %s шматків %d, приклади %s" % [instance.name, s,
				(instance.get_active_material(s) as Material).resource_name, boxes.size(), ", ".join(sizes)])
	root.free()
	tool.free()
	get_tree().quit()
