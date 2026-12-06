extends Node

## Які LOD дає ImporterMesh для моделі: розмір (похибка) і число трикутників на кожному рівні.
const BakeLib = preload("res://dev_scripts/world/bake_lib.gd")

func _ready() -> void:
	for name in OS.get_cmdline_user_args():
		var path := "res://assets/models/" + name + ".gltf"
		var node := (load(path) as PackedScene).instantiate() as Node3D
		for mi in node.find_children("*", "MeshInstance3D", true, false):
			var mesh := (mi as MeshInstance3D).mesh
			for s in mesh.get_surface_count():
				var importer := ImporterMesh.new()
				importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, BakeLib.plain_arrays(mesh.surface_get_arrays(s)))
				importer.generate_lods(60.0, 25.0, [])
				var arrays := importer.get_surface_arrays(0)
				var line := "LOD %s [%d]: base %d |" % [name, s, (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3]
				for lod in importer.get_surface_lod_count(0):
					line += " (%.4f -> %d)" % [importer.get_surface_lod_size(0, lod), importer.get_surface_lod_indices(0, lod).size() / 3]
				print(line)
		node.free()
	get_tree().quit(0)
