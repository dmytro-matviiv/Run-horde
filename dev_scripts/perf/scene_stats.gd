extends Node

## СКІЛЬКИ КОШТУЄ КАДР (без вікна). Рахує те, що бачить камера гри: виклики малювання (поверхні),
## трикутники, прозорі/«дірчасті» матеріали, скелети, світильники, частинки; плюс час процесора.
## -- [quality=0] [spots=x,z;x,z] [dungeon]

var quality := 0
var detail := false
var level := 0
var by_mesh := {}
var by_material := {}
var in_view := [0, 0]
var spots: Array = [Vector2(0, 66), Vector2(0, 100), Vector2(48, 150)]

func _ready() -> void:
	# вікно телефона (20:9): без цього в тесті кадр квадратний і вдвічі вужчий
	get_tree().root.size = Vector2i(2400, 1080)
	var dungeon := false
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("quality="):
			quality = a.get_slice("=", 1).to_int()
		elif a.begins_with("spots="):
			spots = []
			for s: String in a.get_slice("=", 1).split(";"):
				spots.append(Vector2(s.get_slice(",", 0).to_float(), s.get_slice(",", 1).to_float()))
		elif a == "dungeon":
			dungeon = true
		elif a == "detail":
			detail = true
		elif a.begins_with("level="):
			level = a.get_slice("=", 1).to_int()
	PerfSettings.persist_settings = false
	PerfSettings.auto_quality = false
	PerfSettings.apply_quality(quality, false)
	if dungeon:
		await _dungeon()
	else:
		await _world()
	get_tree().quit()

func _world() -> void:
	GameState.town_return_spot = Vector3.INF
	var world: Node = (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(world)
	for i in 60:
		await get_tree().process_frame
	for spot: Vector2 in spots:
		world.player.global_position = Vector3(spot.x, world.streamer.height_at(spot.x, spot.y) + 0.5, spot.y)
		var frames := 0
		while not world.streamer.is_area_ready(world.player.global_position, 1) and frames < 600:
			await get_tree().physics_frame
			frames += 1
		for i in 90:
			await get_tree().physics_frame
		await _report("місто %s" % spot, world)

func _dungeon() -> void:
	GameState.dungeon_level = level
	var dungeon: Node = (load("res://scenes/dungeon/dungeon.tscn") as PackedScene).instantiate()
	add_child(dungeon)
	for i in 240:
		await get_tree().process_frame
		get_tree().paused = false
	var player: Node3D = dungeon.get_node("Player")
	var places: Array = [player.global_position, Vector3(38, 0.2, 30)]
	if level != 0:
		# середина карти рівня: там коридори й зали, а не лише вхід
		var chunks: Array = dungeon.get("_chunks")
		var middle: Rect2 = chunks[chunks.size() / 2].bounds
		places = [player.global_position, Vector3(middle.get_center().x, 0.2, middle.get_center().y)]
	for at: Vector3 in places:
		player.global_position = at
		for i in 90:
			await get_tree().physics_frame
		await _report("данж %s" % at, dungeon)

func _report(title: String, root: Node) -> void:
	var camera := get_viewport().get_camera_3d()
	var planes := camera.get_frustum()
	var eye := camera.global_position
	var groups := {}   # група -> [поверхні, трикутники, дірчасті/прозорі, об'єкти]
	var lights := 0
	var particles := 0
	var skeletons := 0
	var processing := 0
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children(true))
		if node.is_processing() or node.is_physics_processing():
			processing += 1
		if node is OmniLight3D or node is SpotLight3D:
			if (node as Node3D).is_visible_in_tree():
				lights += 1
		if node is Skeleton3D and (node as Node3D).is_visible_in_tree():
			skeletons += 1
		if node is GPUParticles3D or node is CPUParticles3D:
			if node.get("emitting") and (node as Node3D).is_visible_in_tree():
				particles += 1
		var geo := node as GeometryInstance3D
		if geo == null or not geo.is_visible_in_tree():
			continue
		var box: AABB = _batch_box(geo as MultiMeshInstance3D, root) if geo is MultiMeshInstance3D \
			else geo.global_transform * geo.get_aabb()
		var centre := box.get_center()
		var dist := eye.distance_to(centre)
		if geo.visibility_range_end > 0.0 and dist > geo.visibility_range_end:
			continue
		if geo.visibility_range_begin > 0.0 and dist < geo.visibility_range_begin:
			continue
		if not _in_frustum(box, planes):
			continue
		var mesh: Mesh = null
		var copies := 1
		var group := "інше"
		if geo is MultiMeshInstance3D:
			var mm := (geo as MultiMeshInstance3D).multimesh
			if mm == null:
				continue
			mesh = mm.mesh
			copies = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			group = "рослини"
		elif geo is MeshInstance3D:
			mesh = (geo as MeshInstance3D).mesh
			var skinned := (geo as MeshInstance3D).skeleton != NodePath("") and (geo as MeshInstance3D).skin != null
			group = "персонажі" if skinned else ("шматки світу" if _under(geo, "Chunk") or String(geo.get_path()).contains("Streamer") else "інше")
		if mesh == null or copies == 0:
			continue
		var entry: Array = groups.get(group, [0, 0, 0, 0])
		entry[3] += 1
		for s in mesh.get_surface_count():
			entry[0] += 1
			var arrays := mesh.surface_get_arrays(s)
			var index: Variant = arrays[Mesh.ARRAY_INDEX]
			var tris: int = (index as PackedInt32Array).size() / 3 if index != null and (index as PackedInt32Array).size() > 0 \
				else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
			entry[1] += tris * copies
			# скільки з них справді в кадрі (решта шматка — за екраном, але відеочип її теж обробляє)
			if detail and geo is MeshInstance3D and group == "шматки світу" and index != null:
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var ids := index as PackedInt32Array
				var xf := (geo as MeshInstance3D).global_transform
				for t in range(0, ids.size(), 3):
					var mid: Vector3 = xf * ((verts[ids[t]] + verts[ids[t + 1]] + verts[ids[t + 2]]) / 3.0)
					var inside := true
					for plane: Plane in planes:
						if plane.is_point_over(mid):
							inside = false
							break
					in_view[0] += 1 if inside else 0
					in_view[1] += 1
			if detail:
				var source: String = mesh.resource_path if mesh.resource_path != "" else mesh.resource_name
				var name_key := "%s #%d" % [source.get_file(), s]
				var row: Array = by_mesh.get(name_key, [0, 0, tris])
				row[0] += tris * copies
				row[1] += copies
				by_mesh[name_key] = row
			var material: Material = null
			if geo is MeshInstance3D:
				material = (geo as MeshInstance3D).get_active_material(s)
			if material == null:
				material = mesh.surface_get_material(s)
			if geo.material_override != null:
				material = geo.material_override
			if detail and material != null:
				var kind: String = material.resource_name
				if kind == "":
					kind = material.resource_path.get_file()
				if material is ShaderMaterial:
					var tex: Variant = (material as ShaderMaterial).get_shader_parameter(&"albedo_texture")
					if tex is Texture2D:
						kind += " [%s]" % (tex as Texture2D).resource_path.get_file()
				elif material is BaseMaterial3D and (material as BaseMaterial3D).albedo_texture != null:
					kind += " [%s]" % (material as BaseMaterial3D).albedo_texture.resource_path.get_file()
				var sum: Array = by_material.get(kind, [0, 0])
				sum[0] += tris * copies
				sum[1] += 1
				by_material[kind] = sum
			if material is ShaderMaterial and (material as ShaderMaterial).shader != null \
					and (material as ShaderMaterial).shader.code.contains("discard"):
				entry[2] += 1
			elif material is BaseMaterial3D and (material as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				entry[2] += 1
		groups[group] = entry
	var total_s := 0
	var total_t := 0
	print("ST: === ", title, " (якість ", quality, ", шматків ", _loaded(root), ")")
	for g: String in groups:
		var e: Array = groups[g]
		total_s += int(e[0])
		total_t += int(e[1])
		print("ST:   %-13s об'єктів %4d  викликів %4d  трикутників %7d  дірчастих/прозорих %4d" % [g, e[3], e[0], e[1], e[2]])
	if detail:
		var names := by_mesh.keys()
		names.sort_custom(func(a: String, b: String) -> bool: return by_mesh[a][0] > by_mesh[b][0])
		for i in mini(names.size(), 18):
			var row: Array = by_mesh[names[i]]
			print("ST:     %7d тр. = %4d × %5d  %s" % [row[0], row[1], row[2], names[i]])
		by_mesh.clear()
		var kinds := by_material.keys()
		kinds.sort_custom(func(a: String, b: String) -> bool: return by_material[a][0] > by_material[b][0])
		for i in mini(kinds.size(), 16):
			print("ST:     матеріал %7d тр., викликів %3d  %s" % [by_material[kinds[i]][0], by_material[kinds[i]][1], kinds[i]])
		by_material.clear()
		if in_view[1] > 0:
			print("ST:     з трикутників шматків у кадрі %d із %d (%.0f%%)" % [in_view[0], in_view[1], 100.0 * in_view[0] / in_view[1]])
		in_view = [0, 0]
	var t_process := 0.0
	var t_physics := 0.0
	for i in 60:
		await get_tree().process_frame
		t_process += Performance.get_monitor(Performance.TIME_PROCESS)
		t_physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	print("ST:   РАЗОМ викликів %d, трикутників %d; світильників %d, частинок %d, скелетів %d, вузлів з _process %d" % [
		total_s, total_t, lights, particles, skeletons, processing])
	print("ST:   процесор: кадр %.2f мс, фізика %.2f мс (на цьому ПК)" % [t_process / 60.0 * 1000.0, t_physics / 60.0 * 1000.0])

## Без відеодрайвера MultiMesh не тримає положень: рослинність має власний буфер, а пакетам
## данжу беремо межі їхнього шматка.
func _batch_box(geo: MultiMeshInstance3D, root: Node) -> AABB:
	var raw: Variant = geo.get("transforms")
	if raw is PackedFloat32Array and (raw as PackedFloat32Array).size() >= 12:
		var data := raw as PackedFloat32Array
		var box := AABB(Vector3(data[3], data[7], data[11]), Vector3.ZERO)
		for i in range(12, data.size(), 12):
			box = box.expand(Vector3(data[i + 3], data[i + 7], data[i + 11]))
		return geo.global_transform * box.grow(2.0)
	var chunks: Variant = root.get("_chunks")
	if chunks is Array:
		for chunk: Dictionary in chunks:
			if (chunk.node as Node).is_ancestor_of(geo):
				var rect: Rect2 = chunk.bounds
				return AABB(Vector3(rect.position.x, 0, rect.position.y), Vector3(rect.size.x, 4, rect.size.y))
	return geo.global_transform * geo.get_aabb()

func _loaded(root: Node) -> int:
	var streamer: Variant = root.get("streamer")
	return streamer.loaded_cells().size() if streamer != null else 0

func _under(node: Node, prefix: String) -> bool:
	var parent := node.get_parent()
	while parent != null:
		if String(parent.name).begins_with(prefix) or String(parent.name).begins_with("c_"):
			return true
		parent = parent.get_parent()
	return false

func _in_frustum(box: AABB, planes: Array[Plane]) -> bool:
	for plane: Plane in planes:
		var outside := true
		for i in 8:
			if not plane.is_point_over(box.get_endpoint(i)):
				outside = false
				break
		if outside:
			return false
	return true
