extends SceneTree

## Габарити й матеріали моделей набору poi (make_poi_props.py): для точного розставляння.
##   godot --headless --script res://dev_scripts/world/poi_models_probe.gd

const DIR := "res://assets/models/haven/poi/"

func _init() -> void:
	var names: Array = []
	for file in DirAccess.get_files_at(DIR):
		if file.ends_with(".glb"):
			names.append(file.get_basename())
	names.sort()
	for model: String in names:
		var scene := load(DIR + model + ".glb") as PackedScene
		if scene == null:
			print("PM: ПОМИЛКА ", model)
			continue
		var node := scene.instantiate() as Node3D
		var box := AABB()
		var first := true
		var mats := {}
		var tris := 0
		var stack: Array = [[node, Transform3D.IDENTITY]]
		while not stack.is_empty():
			var item: Array = stack.pop_back()
			var n: Node3D = item[0]
			var xf: Transform3D = (item[1] as Transform3D) * n.transform
			if n is MeshInstance3D:
				var mi := n as MeshInstance3D
				var b: AABB = xf * mi.get_aabb()
				box = b if first else box.merge(b)
				first = false
				for s in mi.mesh.get_surface_count():
					var mat := mi.get_active_material(s) as BaseMaterial3D
					tris += (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
					if mat != null:
						mats[mat.resource_name] = "%s c%d%s%s" % [mat.albedo_color.to_html(false), mat.cull_mode,
							" tex" if mat.albedo_texture != null else "", " emit" if mat.emission_enabled else ""]
			for child in n.get_children():
				if child is Node3D:
					stack.append([child, xf])
		print("PM: %-16s x %.2f..%.2f  y %.2f..%.2f  z %.2f..%.2f  тр %d  %s" % [model,
			box.position.x, box.end.x, box.position.y, box.end.y, box.position.z, box.end.z, tris, mats])
		node.free()
	quit(0)
