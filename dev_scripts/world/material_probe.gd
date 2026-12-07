extends Node

## ЯКІ МАТЕРІАЛИ У СВІТІ: для кожного меша рослинності та кількох шматків — клас, назва, текстура,
## прозорість, відсікання, тінювання, затухання. Запуск: godot_test.sh res://dev_scripts/world/material_probe.tscn

func _ready() -> void:
	var seen := {}
	var veg := DirAccess.open("res://assets/world/veg/")
	for file: String in veg.get_files():
		if not file.ends_with(".res"):
			continue
		var mesh := load("res://assets/world/veg/" + file) as Mesh
		if mesh == null:
			continue
		var parts := PackedStringArray()
		for i in mesh.get_surface_count():
			parts.append(_describe(mesh.surface_get_material(i)))
		print("VEG %s: %s" % [file, " | ".join(parts)])
	var chunks := DirAccess.open("res://assets/world/chunks/")
	for file: String in chunks.get_files():
		if not file.ends_with(".scn"):
			continue
		var chunk := (load("res://assets/world/chunks/" + file) as PackedScene).instantiate()
		for node: Node in chunk.find_children("*", "GeometryInstance3D", true, false) + [chunk]:
			if node is MeshInstance3D:
				var mesh := (node as MeshInstance3D).mesh
				for i in mesh.get_surface_count():
					var text := _describe((node as MeshInstance3D).get_active_material(i))
					if not seen.has(text):
						seen[text] = node.name
			elif node is MultiMeshInstance3D:
				pass
			elif node is GeometryInstance3D:
				var key := "інший вузол %s" % node.get_class()
				if not seen.has(key):
					seen[key] = node.name
		chunk.free()
	for key: String in seen:
		print("CHUNK %s (%s)" % [key, seen[key]])
	get_tree().quit()

func _describe(material: Material) -> String:
	if material == null:
		return "без матеріалу"
	var base := material as BaseMaterial3D
	if base == null:
		return "%s %s %s" % [material.get_class(), material.resource_name, material.resource_path.get_file()]
	var texture := base.albedo_texture.resource_path.get_file() if base.albedo_texture != null else "-"
	return "%s tex=%s tr=%d cull=%d shade=%d fade=%d vc=%s em=%s" % [base.resource_name if base.resource_name != "" else base.resource_path.get_file(),
		texture, base.transparency, base.cull_mode, base.shading_mode, base.distance_fade_mode, base.vertex_color_use_as_albedo, base.emission_enabled]
