extends Node

## Рівні спрощення (LOD) мешів: -- <шлях сцени> [...]

func _ready() -> void:
	for path: String in OS.get_cmdline_user_args():
		var root: Node3D = (load(path) as PackedScene).instantiate()
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			var mesh := (node as MeshInstance3D).mesh
			var scale := (node as MeshInstance3D).transform.basis.get_scale().x
			for s in mesh.get_surface_count():
				var data := RenderingServer.mesh_get_surface(mesh.get_rid(), s)
				var small: bool = int(data.get("vertex_count", 0)) <= 65535
				var text := "LOD: %s #%d вершин %d тр. %d масштаб %.1f" % [path.get_file(), s, data.get("vertex_count", 0),
					int(data.get("index_count", 0)) / 3, scale]
				for lod: Dictionary in data.get("lods", []):
					var count := (lod.index_data as PackedByteArray).size() / (2 if small else 4)
					text += " | %.4f→%d" % [lod.edge_length * scale, count / 3]
				print(text)
		root.free()
	get_tree().quit()
