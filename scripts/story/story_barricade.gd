class_name StoryBarricade
extends CharacterBody3D

## Барикада на брамі під час облоги: колоди, бочки й щити з власною
## міцністю. Частина орди ламає її замість того, щоб гнатись за героєм;
## упаде — облогу програно.

signal broken

var max_hp := 600.0
var hp := 600.0

var _body: Node3D
var _shake := 0.0

## facing — напрям «назовні» (звідки йде орда).
func setup(health: float, facing: Vector2) -> void:
	max_hp = health
	hp = health
	collision_layer = 1
	collision_mask = 0
	rotation.y = atan2(facing.x, facing.y)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(5.6, 2.0, 0.9)
	shape.shape = box
	shape.position.y = 1.0
	add_child(shape)
	_body = Node3D.new()
	add_child(_body)
	var wood := StoryDecor.textured("bark", 0.7, Color(0.95, 0.75, 0.55))
	var log_mesh := CylinderMesh.new()
	log_mesh.top_radius = 0.16
	log_mesh.bottom_radius = 0.16
	log_mesh.height = 5.8
	log_mesh.radial_segments = 8
	for i in 3:
		var beam := MeshInstance3D.new()
		beam.mesh = log_mesh
		beam.material_override = wood
		beam.position = Vector3(0, 0.34 + i * 0.44, 0.05 * (i % 2))
		beam.rotation = Vector3(0, 0, PI * 0.5 + 0.015 * (i - 1))
		_body.add_child(beam)
	# Стовпи, що тримають колоди, й загострені верхівки над ними.
	var post := CylinderMesh.new()
	post.top_radius = 0.14
	post.bottom_radius = 0.17
	post.height = 1.7
	post.radial_segments = 7
	var point := CylinderMesh.new()
	point.top_radius = 0.0
	point.bottom_radius = 0.14
	point.height = 0.36
	point.radial_segments = 7
	for i in 6:
		var x := -2.75 + i * 1.1
		var tall := 1.0 + 0.09 * sin(i * 2.3)
		for part: Array in [[post, Vector3(x, 0.85 * tall, -0.2), Vector3(1, tall, 1)], [point, Vector3(x, 1.7 * tall + 0.18, -0.2), Vector3.ONE]]:
			var node := MeshInstance3D.new()
			node.mesh = part[0]
			node.material_override = wood
			node.position = part[1]
			node.scale = part[2]
			_body.add_child(node)
	# Загострені палі назустріч орді.
	var stake := CylinderMesh.new()
	stake.top_radius = 0.0
	stake.bottom_radius = 0.1
	stake.height = 1.8
	stake.radial_segments = 6
	for i in 9:
		var spike := MeshInstance3D.new()
		spike.mesh = stake
		spike.material_override = wood
		spike.position = Vector3(-2.6 + i * 0.65, 0.68, 0.55)
		spike.rotation = Vector3(0.75, 0, 0.08 * (i % 3 - 1))
		_body.add_child(spike)
	for entry: Array in [["res://assets/models/haven/props/Barrel.gltf", Vector3(-3.1, 0, -0.1), 0.3],
			["res://assets/models/haven/props/Crate_Wooden.gltf", Vector3(3.15, 0, -0.15), 0.5],
			["res://assets/models/haven/props/Shield_Wooden.gltf", Vector3(-1.2, 1.1, 0.24), 0.0],
			["res://assets/models/haven/props/Shield_Wooden.gltf", Vector3(1.3, 1.0, 0.24), 0.0],
			["res://assets/models/village/bags.glb", Vector3(-2.1, 0, -0.75), 0.4],
			["res://assets/models/village/bags.glb", Vector3(1.9, 0, -0.75), -0.7],
			["res://assets/models/haven/props/Barrel.gltf", Vector3(0.2, 0, -0.85), 1.1],
			["res://assets/models/haven/props/WeaponStand.gltf", Vector3(-0.9, 0, -1.0), 0.0]]:
		if not ResourceLoader.exists(String(entry[0])):
			continue
		var prop := (load(String(entry[0])) as PackedScene).instantiate() as Node3D
		prop.position = entry[1]
		prop.rotation.y = float(entry[2])
		_body.add_child(prop)

func is_targetable() -> bool:
	return hp > 0.0

func ratio() -> float:
	return clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)

func take_damage(amount: float) -> bool:
	if hp <= 0.0:
		return false
	hp -= amount
	_shake = 0.25
	AudioManager.play_at(&"hit_wood", global_position, -2.0)
	if hp <= 0.0:
		hp = 0.0
		AudioManager.play(&"stone_break")
		Fx.puff(get_parent(), global_position + Vector3.UP * 0.6, Color(0.55, 0.42, 0.3), 3.6, 1.2)
		_body.visible = false
		collision_layer = 0
		broken.emit()
	return true

func _process(delta: float) -> void:
	if _shake <= 0.0:
		return
	_shake = maxf(_shake - delta, 0.0)
	_body.position = Vector3(randf_range(-0.04, 0.04), 0.0, randf_range(-0.04, 0.04)) * (_shake / 0.25)
