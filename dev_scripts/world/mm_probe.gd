extends Node

## Діагностика: що лежить у MultiMesh шматка. godot_real.sh res://dev_scripts/world/mm_probe.tscn -- cx cz [частина_імені]
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var path := "res://assets/world/chunks/c_%02d_%02d.scn" % [int(a[0]), int(a[1])]
	var root := (load(path) as PackedScene).instantiate() as Node3D
	for node in root.find_children("*", "MultiMeshInstance3D", true, false):
		if a.size() > 2 and not String(node.name).contains(a[2]):
			continue
		var mm := (node as MultiMeshInstance3D).multimesh
		var aabb := mm.mesh.get_aabb()
		print("MM %s: екземплярів %d, меш AABB %s, видимість %.0f..%.0f" % [node.name, mm.instance_count, aabb, (node as GeometryInstance3D).visibility_range_begin, (node as GeometryInstance3D).visibility_range_end])
		for k in mini(2, mm.instance_count):
			var xf := mm.get_instance_transform(k)
			print("   #%d basis %s origin %s" % [k, xf.basis, xf.origin])
	root.free()
	get_tree().quit(0)
