extends Node

## ПЕРЕВІРКА ВІКНА ДО ГЕРОЯ без вікна: замінює матеріали всіх шматків і дерев, звіряє, що кожен
## варіант шейдера компілюється (є параметри), а стовбури/трава лишились звичайними.
## Запуск: godot_test.sh res://dev_scripts/world/see_through_probe.tscn [-- --broken]

func _ready() -> void:
	if OS.get_cmdline_user_args().has("--broken"):
		var broken := Shader.new()
		broken.code = "shader_type spatial;\nvoid fragment() { ALBEDO = нема; }\n"
		print("ST: зламаний шейдер, параметрів %d" % broken.get_shader_uniform_list().size())
		get_tree().quit()
		return
	var converted := 0
	var solid := {}
	var leftover := {}
	var chunks := DirAccess.open("res://assets/world/chunks/")
	for file: String in chunks.get_files():
		if not file.ends_with(".scn"):
			continue
		var chunk := (load("res://assets/world/chunks/" + file) as PackedScene).instantiate()
		add_child(chunk)
		SeeThrough.apply(chunk)
		for node: Node in chunk.find_children("*", "GeometryInstance3D", true, false):
			var mesh: Mesh = null
			if node is MeshInstance3D:
				mesh = (node as MeshInstance3D).mesh
			elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null:
				mesh = (node as MultiMeshInstance3D).multimesh.mesh
			if mesh == null:
				continue
			for i in mesh.get_surface_count():
				var material := mesh.surface_get_material(i)
				if material is ShaderMaterial:
					converted += 1
				elif material is BaseMaterial3D:
					var name_of := material.resource_name if material.resource_name != "" else material.resource_path.get_file()
					if name_of.begins_with("Bark") or name_of.begins_with("Grass") or name_of.begins_with("Mushrooms"):
						solid[name_of] = true
					else:
						leftover[name_of] = (material as BaseMaterial3D).transparency
		chunk.free()
	var bad := 0
	var seen := {}
	for material: ShaderMaterial in SeeThrough._materials.values():
		if seen.has(material.shader):
			continue
		seen[material.shader] = true
		var names := PackedStringArray()
		for entry: Dictionary in material.shader.get_shader_uniform_list():
			names.append(String(entry.name))
		if not names.has("albedo_texture") or not names.has("near_fade"):
			bad += 1
	print("ST: поверхонь із вікном %d, матеріалів %d, варіантів шейдера %d, не скомпілювались %d" %
		[converted, SeeThrough._materials.size(), seen.size(), bad])
	print("ST: суцільні: %s" % ", ".join(PackedStringArray(solid.keys())))
	print("ST: лишились як були (прозорість): %s" % str(leftover))
	var camera := Camera3D.new()
	add_child(camera)
	camera.look_at_from_position(Vector3(0, 9, 8.5), Vector3(0, 1, 0))
	var hero := Node3D.new()
	add_child(hero)
	SeeThrough.update(camera, hero)
	print("ST: герой у камері %s" % str(RenderingServer.global_shader_parameter_get(&"see_through_hero")))
	get_tree().quit()
