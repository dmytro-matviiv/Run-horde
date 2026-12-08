extends Node

## Скільки трикутників і викликів у кожній моделі, з якої складається данж.

func _ready() -> void:
	var rows := []
	var batcher := MeshBatcher.new()
	var scenes: Array = []
	for title: String in DungeonBuilder.DECOR_SETS:
		for scene: PackedScene in DungeonBuilder.all_decor_scenes({"decor": title}):
			if not scenes.has(scene):
				scenes.append(scene)
	for scene: PackedScene in scenes:
		var tris := 0
		var surfaces := 0
		for part: Dictionary in batcher._get_parts(scene):
			var mesh: Mesh = part.mesh
			for s in mesh.get_surface_count():
				surfaces += 1
				var arrays := mesh.surface_get_arrays(s)
				var index: Variant = arrays[Mesh.ARRAY_INDEX]
				tris += (index as PackedInt32Array).size() / 3 if index != null \
					else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		rows.append([tris, surfaces, scene.resource_path.trim_prefix("res://assets/models/")])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for row: Array in rows:
		if row[0] >= 600 or String(row[2]).contains("floor") or String(row[2]).contains("wall"):
			print("DC: %6d тр. %2d пов.  %s" % row)
	get_tree().quit()
