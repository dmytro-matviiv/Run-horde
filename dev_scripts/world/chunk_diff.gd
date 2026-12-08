extends Node

## Порівнює шматки світу за ЗМІСТОМ (файли щоразу різні байтами через випадкові id):
## res://tmp_before_chunks проти res://assets/world/chunks. Друкує лише ті, де щось справді змінилось.

func _ready() -> void:
	var changed := PackedStringArray()
	var names := DirAccess.get_files_at("res://assets/world/chunks")
	for file: String in names:
		if not file.ends_with(".scn"):
			continue
		var old_path := "res://tmp_before_chunks/" + file
		if not FileAccess.file_exists(old_path):
			changed.append(file + " (новий)")
			continue
		var before := _describe(old_path)
		var after := _describe("res://assets/world/chunks/" + file)
		if before == after:
			continue
		changed.append(file)
		var counts := {}
		for line: String in before:
			counts[line] = int(counts.get(line, 0)) - 1
		for line: String in after:
			counts[line] = int(counts.get(line, 0)) + 1
		var added := 0
		var removed := 0
		var sample := PackedStringArray()
		for line: String in counts:
			var d: int = counts[line]
			if d > 0:
				added += d
			elif d < 0:
				removed -= d
			if d != 0 and sample.size() < 4:
				sample.append("%s%s" % ["+" if d > 0 else "-", line.left(110)])
		print("CD: %s: додано %d, прибрано %d\n    %s" % [file, added, removed, "\n    ".join(sample)])
	print("CD: змінених шматків %d: %s" % [changed.size(), ", ".join(changed)])
	get_tree().quit()

func _describe(path: String) -> PackedStringArray:
	var out := PackedStringArray()
	var scene := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var root := scene.instantiate()
	_walk(root, out, "")
	root.free()
	out.sort()
	return out

func _walk(node: Node, out: PackedStringArray, parent: String) -> void:
	var text := node.get_class()
	if node is Node3D:
		var xf := (node as Node3D).transform
		text += " %s %s" % [xf.origin.snappedf(0.001), xf.basis.get_euler().snappedf(0.001)]
	if node is CollisionShape3D:
		var shape := (node as CollisionShape3D).shape
		text += " " + shape.get_class()
		if shape is BoxShape3D:
			text += str((shape as BoxShape3D).size.snappedf(0.001))
		elif shape is CylinderShape3D:
			text += "r%.3f h%.3f" % [(shape as CylinderShape3D).radius, (shape as CylinderShape3D).height]
		elif shape is ConvexPolygonShape3D:
			text += str((shape as ConvexPolygonShape3D).points.size()) + " " + str(hash(var_to_bytes((shape as ConvexPolygonShape3D).points)))
		elif shape is ConcavePolygonShape3D:
			text += str(hash(var_to_bytes((shape as ConcavePolygonShape3D).get_faces())))
	if node is MeshInstance3D:
		var mesh := (node as MeshInstance3D).mesh
		if mesh != null:
			for s in mesh.get_surface_count():
				var arrays := mesh.surface_get_arrays(s)
				var material := mesh.surface_get_material(s)
				out.append("%s/%s поверхня %s вершин %d %d" % [parent, text,
					material.resource_path.get_file() if material != null else "-",
					(arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), hash(var_to_bytes(arrays[Mesh.ARRAY_VERTEX]))])
	if node is MultiMeshInstance3D:
		var multi := (node as MultiMeshInstance3D).multimesh
		if multi != null:
			text += " копій %d %d %s" % [multi.instance_count, hash(var_to_bytes(multi.buffer)), multi.mesh.resource_path.get_file()]
	# рослинність: MultiMesh створюється лише в грі, тож порівнюємо дані вузла
	var transforms: Variant = node.get("transforms")
	if transforms is PackedFloat32Array:
		var plant := node.get("mesh") as Mesh
		text += " рослини %d %d %s" % [(transforms as PackedFloat32Array).size(), hash(var_to_bytes(transforms)), plant.resource_path.get_file() if plant != null else "-"]
	for key: StringName in node.get_meta_list():
		text += " %s=%s" % [key, str(node.get_meta(key))]
	out.append(parent + "/" + text)
	for child in node.get_children():
		_walk(child, out, parent + "/" + node.get_class())
