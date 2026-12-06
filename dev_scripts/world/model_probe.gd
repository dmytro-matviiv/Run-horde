extends Node

## Розміри моделей (м) і кількість трикутників — щоб ставити реквізит по-людськи.
## Запуск: godot_real.sh res://dev_scripts/world/model_probe.tscn -- шлях1 шлях2 ... (без .gltf, від res://assets/models/)

const BakeLib = preload("res://dev_scripts/world/bake_lib.gd")

func _ready() -> void:
	var bake := BakeLib.new()
	var names := OS.get_cmdline_user_args()
	for name in names:
		var path := "res://assets/models/" + name
		if not ResourceLoader.exists(path):
			path = "res://assets/models/" + name + ".gltf"
		if not ResourceLoader.exists(path):
			print("MODEL ", name, ": немає")
			continue
		var node := (load(path) as PackedScene).instantiate() as Node3D
		var box := bake.bounds_of(node)
		var tris := 0
		for mi in node.find_children("*", "MeshInstance3D", true, false):
			var mesh := (mi as MeshInstance3D).mesh
			for s in mesh.get_surface_count():
				var arr := mesh.surface_get_arrays(s)
				tris += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		print("MODEL %s: розмір %s центр %s низ %.3f трикутників %d" % [name, snapped_vec(box.size), snapped_vec(box.get_center()), box.position.y, tris])
		node.free()
	get_tree().quit(0)

func snapped_vec(v: Vector3) -> String:
	return "(%.2f, %.2f, %.2f)" % [v.x, v.y, v.z]
