extends Node

## Поверхні шматків: матеріал, трикутники, висота (низька = можна без «вікна»). -- 8,10 8,11

func _ready() -> void:
	var cells: Array = []
	for a: String in OS.get_cmdline_user_args():
		cells.append(Vector2i(a.get_slice(",", 0).to_int(), a.get_slice(",", 1).to_int()))
	for cell: Vector2i in cells:
		var node := (load(WorldStreamer.cell_path(cell)) as PackedScene).instantiate() as Node3D
		var nodes: Array = node.find_children("*", "GeometryInstance3D", true, false)
		var kinds := {}
		print("CH: === шматок %s, вузлів %d" % [cell, node.find_children("*", "", true, false).size()])
		for n: Node in nodes:
			kinds[n.get_class()] = int(kinds.get(n.get_class(), 0)) + 1
		print("CH:   геометрія: ", kinds)
		for n: Node in nodes:
			var mi := n as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			print("CH:   меш «%s» (%s), поверхонь %d, видимість до %.0f" % [mi.name, mi.mesh.get_class(), mi.mesh.get_surface_count(), mi.visibility_range_end])
			for s in mi.mesh.get_surface_count():
				var arrays := mi.mesh.surface_get_arrays(s)
				var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var idx: Variant = arrays[Mesh.ARRAY_INDEX]
				var tris: int = (idx as PackedInt32Array).size() / 3 if idx != null and (idx as PackedInt32Array).size() > 0 else v.size() / 3
				var low := INF
				var high := -INF
				for p in v:
					low = minf(low, p.y)
					high = maxf(high, p.y)
				var m := mi.get_surface_override_material(s)
				if m == null:
					m = mi.mesh.surface_get_material(s)
				var title := "?"
				var extra := ""
				if m is BaseMaterial3D:
					var b := m as BaseMaterial3D
					title = b.resource_name if b.resource_name != "" else b.resource_path.get_file()
					extra = "%s tex=%s col=%s cull=%d vc=%s" % ["scissor" if b.transparency == 2 else ("прозорий" if b.transparency != 0 else ""),
						b.albedo_texture.resource_path.get_file() if b.albedo_texture != null else "-", b.albedo_color.to_html(), b.cull_mode,
						b.vertex_color_use_as_albedo]
				print("CH:     %-28s тр %6d  висота %.1f..%.1f  %s" % [title, tris, low, high, extra])
		var multi := {}
		for n: Node in nodes:
			var mm := n as MultiMeshInstance3D
			if mm != null and mm.multimesh != null and mm.multimesh.mesh != null:
				var key := mm.multimesh.mesh.resource_path.get_file() + " " + mm.multimesh.mesh.resource_name
				var e: Array = multi.get(key, [0, 0, 0])
				e[0] += 1
				e[1] += mm.multimesh.instance_count
				e[2] = mm.multimesh.mesh.get_surface_count()
				multi[key] = e
		for key: String in multi:
			print("CH:   партія %-32s вузлів %d, копій %d, поверхонь %d" % [key, multi[key][0], multi[key][1], multi[key][2]])
	get_tree().quit()
