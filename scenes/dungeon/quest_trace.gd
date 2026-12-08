class_name QuestTrace
extends RefCounted

## Сліди гробаря Миколи в склепах (завдання «Тиша під каплицею»): горбик землі, застромлена лопата й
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
