class_name QuestTrace
extends RefCounted

## Сліди гробаря Третяка в склепах (завдання «Тиша під каплицею»): горбик землі, застромлена лопата й
## ліхтар, що ще горить. Збирається з простих форм — без окремих моделей.

static func shovel() -> Node3D:
	var root := Node3D.new()
	root.name = "MykolaShovel"
	var mound := SphereMesh.new()
	mound.radius = 0.55
	mound.height = 0.36
	mound.radial_segments = 12
	mound.rings = 4
	_part(root, mound, Color(0.3, 0.2, 0.13), Vector3(0.0, 0.0, 0.0))
	var pole := CylinderMesh.new()
	pole.top_radius = 0.035
	pole.bottom_radius = 0.035
	pole.height = 1.15
	pole.radial_segments = 6
	_part(root, pole, Color(0.52, 0.34, 0.18), Vector3(0.05, 0.62, 0.0), Vector3(0.0, 0.0, -0.22))
	var grip := BoxMesh.new()
	grip.size = Vector3(0.24, 0.06, 0.06)
	_part(root, grip, Color(0.4, 0.26, 0.14), Vector3(0.175, 1.18, 0.0), Vector3(0.0, 0.0, -0.22))
	var blade := BoxMesh.new()
	blade.size = Vector3(0.26, 0.32, 0.05)
	_part(root, blade, Color(0.42, 0.44, 0.5), Vector3(-0.075, 0.1, 0.0), Vector3(0.0, 0.0, -0.22), 0.7)
	var lamp := BoxMesh.new()
	lamp.size = Vector3(0.18, 0.24, 0.18)
	var glass := _part(root, lamp, Color(1.0, 0.75, 0.3), Vector3(-0.6, 0.14, 0.25))
	var glow := glass.material_override as StandardMaterial3D
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.62, 0.2)
	glow.emission_energy_multiplier = 1.6
	var cap := BoxMesh.new()
	cap.size = Vector3(0.24, 0.05, 0.24)
	_part(root, cap, Color(0.16, 0.14, 0.14), Vector3(-0.6, 0.29, 0.25), Vector3.ZERO, 0.6)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.35)
	light.light_energy = 1.4
	light.omni_range = 4.0
	light.position = Vector3(-0.6, 0.5, 0.25)
	root.add_child(light)
	root.add_child(QuestGlow.highlight(1.9))
	return root

## Сліди біля цвинтаря (перший розділ): ліхтар, ланцюжок слідів, лопата. null — не слід.
static func clue(kind: String) -> Node3D:
	if kind == "clue_shovel":
		var spot := shovel()
		# Ліхтар тут окремим слідом, тож лишаємо тільки лопату й горбик.
		for child: Node in spot.get_children():
			if child is Node3D and (child as Node3D).position.x < -0.4:
				child.free()
		return spot
	if kind == "clue_lantern":
		var root := Node3D.new()
		var lamp := BoxMesh.new()
		lamp.size = Vector3(0.24, 0.32, 0.24)
		var glass := _part(root, lamp, Color(1.0, 0.75, 0.3), Vector3(0.0, 0.18, 0.0))
		var glow := glass.material_override as StandardMaterial3D
		glow.emission_enabled = true
		glow.emission = Color(1.0, 0.62, 0.2)
		glow.emission_energy_multiplier = 1.8
		var cap := BoxMesh.new()
		cap.size = Vector3(0.32, 0.07, 0.32)
		_part(root, cap, Color(0.16, 0.14, 0.14), Vector3(0.0, 0.37, 0.0), Vector3.ZERO, 0.6)
		_part(root, cap, Color(0.16, 0.14, 0.14), Vector3(0.0, 0.0, 0.0), Vector3.ZERO, 0.6)
		var ring := TorusMesh.new()
		ring.inner_radius = 0.08
		ring.outer_radius = 0.11
		ring.rings = 12
		_part(root, ring, Color(0.2, 0.18, 0.18), Vector3(0.0, 0.48, 0.0), Vector3(PI * 0.5, 0.0, 0.0), 0.7)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.7, 0.35)
		light.light_energy = 1.6
		light.omni_range = 4.5
		light.position.y = 0.6
		root.add_child(light)
		return root
	if kind == "clue_tracks":
		var root := Node3D.new()
		var print_mesh := CylinderMesh.new()
		print_mesh.top_radius = 0.11
		print_mesh.bottom_radius = 0.11
		print_mesh.height = 0.02
		print_mesh.radial_segments = 10
		for i in 9:
			var mark := _part(root, print_mesh, Color(0.11, 0.08, 0.06), Vector3(0.17 if i % 2 == 0 else -0.17, 0.02, -2.2 + i * 0.5))
			mark.scale = Vector3(1.0, 1.0, 1.7)
		var slab := BoxMesh.new()
		slab.size = Vector3(1.3, 0.14, 1.0)
		_part(root, slab, Color(0.42, 0.42, 0.46), Vector3(0.1, 0.05, 2.7), Vector3(0.0, 0.18, 0.03))
		var crack := BoxMesh.new()
		crack.size = Vector3(1.1, 0.02, 0.05)
		_part(root, crack, Color(0.08, 0.07, 0.08), Vector3(0.1, 0.13, 2.7), Vector3(0.0, -0.45, 0.0))
		return root
	return null

static func _part(root: Node3D, mesh: Mesh, color: Color, at: Vector3, turn: Vector3 = Vector3.ZERO,
		metallic: float = 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = 0.85 - metallic * 0.5
	node.material_override = material
	node.position = at
	node.rotation = turn
	root.add_child(node)
	return node
