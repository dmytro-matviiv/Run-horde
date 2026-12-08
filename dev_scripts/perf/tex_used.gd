extends Node

## Які текстури справді тримає в пам'яті місто (без вікна): шлях і хто їх вживає. -- [quality=0] [spot=x,z]

func _ready() -> void:
	var quality := 0
	var spot := Vector2(0, 80)
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("quality="):
			quality = a.get_slice("=", 1).to_int()
		elif a.begins_with("spot="):
			spot = Vector2(a.get_slice("=", 1).get_slice(",", 0).to_float(), a.get_slice("=", 1).get_slice(",", 1).to_float())
	PerfSettings.persist_settings = false
	PerfSettings.auto_quality = false
	PerfSettings.apply_quality(quality, false)
	GameState.town_return_spot = Vector3(spot.x, WorldData.shared().height_at(spot.x, spot.y), spot.y)
	var world: Node = (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(world)
	for i in 240:
		await get_tree().physics_frame
	var used := {}   # шлях -> {вживачі}
	var stack: Array = [get_tree().root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children(true))
		var owner_name := _owner_of(node)
		var mats: Array = []
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.mesh != null:
				for s in mi.mesh.get_surface_count():
					mats.append(mi.get_active_material(s))
			mats.append(mi.material_override)
		elif node is MultiMeshInstance3D:
			var mm := node as MultiMeshInstance3D
			if mm.multimesh != null and mm.multimesh.mesh != null:
				for s in mm.multimesh.mesh.get_surface_count():
					mats.append(mm.multimesh.mesh.surface_get_material(s))
		elif node is CPUParticles3D:
			var p := node as CPUParticles3D
			if p.mesh != null:
				mats.append(p.mesh.surface_get_material(0))
			mats.append(p.material_override)
		elif node is Sprite3D:
			_add(used, (node as Sprite3D).texture, owner_name)
		elif node is TextureRect:
			_add(used, (node as TextureRect).texture, owner_name)
		elif node is NinePatchRect:
			_add(used, (node as NinePatchRect).texture, owner_name)
		for m: Variant in mats:
			if m is BaseMaterial3D:
				var b := m as BaseMaterial3D
				for prop in ["albedo_texture", "normal_texture", "roughness_texture", "metallic_texture", "ao_texture", "emission_texture"]:
					_add(used, b.get(prop), owner_name)
			elif m is ShaderMaterial and (m as ShaderMaterial).shader != null:
				var sm := m as ShaderMaterial
				for param: Dictionary in sm.shader.get_shader_uniform_list():
					var v: Variant = sm.get_shader_parameter(param.name)
					if v is Texture2D:
						_add(used, v, owner_name)
	for path: String in used:
		print("TX: %s\t%s" % [path, ",".join(used[path].keys())])
	get_tree().quit()

func _owner_of(node: Node) -> String:
	var p: Node = node
	while p != null:
		var n := String(p.name)
		if p is CharacterBody3D or n.begins_with("Npc_") or n == "Townsfolk" or n == "Fauna" or n == "HUD" or n.begins_with("Chunk_") or n == "Enemies":
			return n.get_slice("_", 0) if not n.begins_with("Chunk_") else "Chunk"
		p = p.get_parent()
	return "інше"

func _add(used: Dictionary, tex: Variant, who: String) -> void:
	if not (tex is Texture2D):
		return
	var path: String = (tex as Texture2D).resource_path
	if tex is AtlasTexture:
		path = (tex as AtlasTexture).atlas.resource_path
	if path == "":
		path = "<%s %dx%d>" % [tex.get_class(), (tex as Texture2D).get_width(), (tex as Texture2D).get_height()]
	if not used.has(path):
		used[path] = {}
	used[path][who] = true
