extends Node3D

## Вивантажує зали прологу в GLB (для огляду рендером у Blender).

const OUT := "D:/RuneHorde_work/tmp/render/"

func _ready() -> void:
	SaveManager.create_character("Проба", {"gender": "male", "skin": 1, "hair": 1, "hair_color": 2, "beard": false, "eyes": 1})
	for id: String in ["field", "court", "hall"]:
		var began := Time.get_ticks_msec()
		var zone := Node3D.new()
		zone.name = id
		add_child(zone)
		var data: Dictionary = PrologueWorld.field(zone) if id == "field" else (PrologueCourt.build(zone) if id == "court" else PrologueWorld.hall(zone))
		var hero := StoryActor.character({"gender": "male", "skin": 1, "hair": 1, "hair_color": 2, "beard": false, "eyes": 1},
			{"chest": {"parts": ["Sword5_Body"], "tint": Color.WHITE, "rarity": "epic"}, "legs": {"parts": ["Sword5_Legs"], "tint": Color.WHITE, "rarity": "epic"},
			"boots": {"parts": ["Sword5_Feet"], "tint": Color.WHITE, "rarity": "epic"}, "helmet": {"parts": ["Sword5_Head"], "tint": Color.WHITE, "rarity": "epic"}})
		zone.add_child(hero)
		var at := {"field": Vector3(0, 0, 8), "court": Vector3(200, 0, 26), "hall": Vector3(400, 0, 4)}
		hero.position = at[id]
		hero.rotation.y = PI
		if id == "hall":
			var viy := (load("res://assets/models/story/viy.glb") as PackedScene).instantiate() as Node3D
			zone.add_child(viy)
			viy.scale = Vector3.ONE * (9.0 / 1.72)
			viy.position = data.throne
			var face := ViyFace.attach(viy)
			face.lift = 0.42
			# Ланцюги до місць Повіконош — окремими ланками, бо мультисітка тут порожня.
			var link := TorusMesh.new()
			link.inner_radius = 0.075
			link.outer_radius = 0.135
			link.rings = 8
			link.ring_segments = 5
			var iron := StoryDecor.iron()
			for i in 2:
				await get_tree().process_frame
			for i in 4:
				var from := face.hook(i)
				var to: Vector3 = (data.bearers[i] as Vector3) + Vector3.UP * 1.3
				var wide := (-1.0 if i < 2 else 1.0) * (1.0 if i % 2 == 0 else 0.72)
				var previous := from
				var travelled := 0.0
				for step in range(1, 241):
					var point := face._arc_point(from, to, step / 240.0, wide)
					travelled += previous.distance_to(point)
					if travelled >= 0.24:
						travelled = 0.0
						var ahead := (point - previous).normalized()
						var across := ahead.cross(Vector3.UP).normalized()
						var copy := MeshInstance3D.new()
						copy.mesh = link
						copy.material_override = iron
						zone.add_child(copy)
						copy.global_transform = Transform3D(Basis(-across, across.cross(ahead), ahead * 1.45), point)
					previous = point
		print("BUILD ", id, " ms=", Time.get_ticks_msec() - began)
		if data.has("gate_eye") and OS.get_cmdline_user_args().has("open"):
			StoryGate.set_open(data.gate_eye, 1.0)
			for chain: Node3D in data.gate_eye.chains:
				chain.free()
			(data.doors[0] as Node3D).rotation.y = 1.9
			(data.doors[1] as Node3D).rotation.y = -1.9
		await get_tree().process_frame
		await get_tree().process_frame
		var lights: Array = []
		for node: Node in zone.find_children("*", "OmniLight3D", true, false):
			var lamp := node as OmniLight3D
			var p := lamp.global_position
			lights.append({"pos": [p.x, p.y, p.z], "color": [lamp.light_color.r, lamp.light_color.g, lamp.light_color.b],
				"energy": lamp.light_energy, "range": lamp.omni_range})
		var file := FileAccess.open(OUT + id + ".json", FileAccess.WRITE)
		file.store_string(JSON.stringify(lights))
		file.close()
		for node: Node in zone.find_children("*", "CPUParticles3D", true, false):
			node.free()
		for node: Node in zone.find_children("*", "OmniLight3D", true, false):
			node.free()
		for node: Node in zone.find_children("*", "MultiMeshInstance3D", true, false):
			var group := node as MultiMeshInstance3D
			for place: Transform3D in group.get_meta(&"places", []):
				var copy := MeshInstance3D.new()
				copy.mesh = group.multimesh.mesh
				copy.material_override = group.material_override
				copy.transform = group.transform * place
				group.get_parent().add_child(copy)
			group.free()
		_prepare(zone)
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		var error := document.append_from_scene(zone, state)
		if error == OK:
			error = document.write_to_filesystem(state, OUT + id + ".glb")
		var tris := 0
		var heavy := {}
		for node: Node in zone.find_children("*", "MeshInstance3D", true, false):
			var mesh := (node as MeshInstance3D).mesh
			if mesh != null:
				for surface in mesh.get_surface_count():
					var arrays: Array = mesh.surface_get_arrays(surface) if mesh is ArrayMesh else (mesh as PrimitiveMesh).get_mesh_arrays()
					var here: int = (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3 if arrays[Mesh.ARRAY_INDEX] != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
					tris += here
					var owner_name := String((node as Node).get_parent().name) + "/" + String((node as Node).name)
					var material := (node as MeshInstance3D).material_override
					if material == null and mesh is ArrayMesh:
						material = (mesh as ArrayMesh).surface_get_material(surface)
					if material != null and material.resource_name != "":
						owner_name = material.resource_name
					heavy[owner_name] = int(heavy.get(owner_name, 0)) + here
		var names := heavy.keys()
		names.sort_custom(func(a: String, b: String) -> bool: return heavy[a] > heavy[b])
		for i in mini(names.size(), 12):
			print("HEAVY ", names[i], " ", heavy[names[i]])
		print("EXPORT ", id, " ", error, " draws=", zone.find_children("*", "GeometryInstance3D", true, false).size(), " tris=", tris)
		zone.queue_free()
		await get_tree().process_frame
	get_tree().quit()

var _made := {}
var _names := {}

func _named(material: Material) -> Material:
	if not _names.has(material):
		_names[material] = _rename(material)
	return _names[material]

func _rename(material: Material) -> Material:
	if material is ShaderMaterial:
		var flat := StandardMaterial3D.new()
		flat.albedo_texture = (material as ShaderMaterial).get_shader_parameter("art")
		flat.cull_mode = BaseMaterial3D.CULL_DISABLED
		return flat
	var standard := material as StandardMaterial3D
	if standard == null:
		return material
	if standard.blend_mode == BaseMaterial3D.BLEND_MODE_ADD:
		var copy := StandardMaterial3D.new()
		var c := standard.albedo_color
		copy.resource_name = "ADD|%s|%.2f,%.2f,%.2f,%.2f|%.2f,%.2f" % [standard.albedo_texture.resource_path.get_file().get_basename(), c.r, c.g, c.b, c.a,
			standard.uv1_scale.x, standard.uv1_offset.x]
		return copy
	if standard.uv1_triplanar and standard.albedo_texture != null and standard.albedo_texture.resource_path != "":
		var copy := StandardMaterial3D.new()
		var t := standard.albedo_color
		copy.resource_name = "TRI|%s|%.4f|%.2f,%.2f,%.2f" % [standard.albedo_texture.resource_path.get_file().get_basename(),
			standard.uv1_scale.x, t.r, t.g, t.b]
		return copy
	return material

func _prepare(zone: Node3D) -> void:
	for node: Node in zone.find_children("*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		var override := geometry.material_override
		if override == null:
			continue
		var named := _named(override)
		var mesh: Mesh = null
		if node is MeshInstance3D:
			mesh = (node as MeshInstance3D).mesh
		if mesh == null:
			continue
		var key := str(mesh.get_instance_id()) + "|" + str(named.get_instance_id())
		if _made.has(key):
			(node as MeshInstance3D).mesh = _made[key]
			geometry.material_override = null
			continue
		var array := ArrayMesh.new()
		for surface in mesh.get_surface_count():
			var arrays: Array
			if mesh is PrimitiveMesh:
				arrays = (mesh as PrimitiveMesh).get_mesh_arrays()
			else:
				arrays = (mesh as ArrayMesh).surface_get_arrays(surface)
			array.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			array.surface_set_material(surface, named)
		geometry.material_override = null
		(node as MeshInstance3D).mesh = array
		_made[key] = array
