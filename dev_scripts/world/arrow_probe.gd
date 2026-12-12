extends Node

## Стріли: кожен лук стріляє своєю моделлю (вістря вперед), уміння лука теж,
## влучання завдають шкоди, а лучник-ворог кидає стрілу, а не ніж.

var _fails := 0

func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("AR: ПОМИЛКА — %s" % what)

func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func _arrow_mesh(node: Node) -> Mesh:
	for child in node.get_children():
		var mesh := child as MeshInstance3D
		if mesh != null and mesh.mesh is ArrayMesh:
			return mesh.mesh
	return null

func _ready() -> void:
	for style: StringName in [&"hunter", &"ash", &"hawk", &"storm", &"dragon", &"enemy"]:
		var node := ArrowModels.instance(style)
		_check(node != null, "немає моделі стріли %s" % style)
		if node != null:
			var box := node.mesh.get_aabb()
			_check(box.position.z < -0.45 and box.end.z > 0.4 and box.size.x < 0.3 and box.size.y < 0.3,
				"стріла %s не лежить уздовж Z: %s" % [style, box])
			node.free()
	for base: String in ["hunter_bow", "ash_bow", "hawk_bow", "storm_bow", "dragon_bow"]:
		var def := ItemDb.weapon_def({"base": base})
		_check(def != null and def.arrow_style == StringName(base.trim_suffix("_bow")), "у %s не та стріла" % base)
	for base: String in ItemDb.BASES:
		if String(ItemDb.BASES[base].slot) == "weapon" and not base.ends_with("_bow"):
			var def := ItemDb.weapon_def({"base": base})
			_check(def == null or def.arrow_style == &"", "%s не лук, а має стрілу" % base)

	SaveManager.create_character("Пробник", {})
	var bow := ItemDb.roll("storm_bow", "rare", 3)
	ItemDb.give(bow)
	ItemDb.equip(bow.uid)
	var world := (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(world)
	for i in 30:
		await get_tree().process_frame
	var at := Vector3(0, 0, 150)
	world.player.global_position = Vector3(at.x, world.streamer.height_at(at.x, at.z) + 0.5, at.z)
	var waited := 0
	while not world.streamer.is_area_ready(world.player.global_position, 2) and waited < 600:
		await get_tree().physics_frame
		waited += 1
	world._set_safe(false, false)
	var player: Node = world.player
	player._invulnerable_left = 600.0
	_check(player.weapon_def != null and player.weapon_def.arrow_style == &"storm", "герой із грозовим луком без стріл")
	var spawner: WorldSpawner = world._spawner
	var target := spawner.spawn_mob("boar", at + Vector3(0, 0, 9), 3, at)
	await _frames(20)
	var hp := target.current_hp
	var bullet := PlayerProjectile.create(player, 1.0, Color(0.5, 0.8, 1.0), 1.0)
	world.add_child(bullet)
	var from: Vector3 = player.global_position + Vector3.UP * 1.2
	bullet.launch(from, (target.global_position + Vector3.UP * 0.6 - from).normalized(), 30.0)
	_check(_arrow_mesh(bullet) != null, "у пострілу немає моделі стріли")
	var forward := -bullet.global_transform.basis.z
	_check(forward.dot((target.global_position - from).normalized()) > 0.9, "стріла дивиться не туди")
	await _frames(40)
	_check(not is_instance_valid(bullet) or bullet.is_queued_for_deletion(), "стріла не влучила й летить далі")
	_check(target.current_hp < hp, "стріла не завдала шкоди")
	print("AR: грозова стріла: шкода %.1f" % (hp - target.current_hp))
	# Уміння лука — теж стрілами (віяло, дощ, пробивний).
	for skill_id: StringName in [&"arrow_volley", &"arrow_rain", &"piercing_shot"]:
		if not Skills3D.SKILLS.has(skill_id):
			continue
		var skill := Skills3D.create_skill(skill_id)
		var before := _count_arrows()
		var ok := skill.try_use(player)
		var seen := 0
		for i in 90:
			await get_tree().physics_frame
			skill.tick(player, get_physics_process_delta_time())
			seen = maxi(seen, _count_arrows() - before)
		_check(seen > 0, "вміння %s випустило не стріли (активація %s)" % [skill_id, ok])
		print("AR: %s — стріл %d" % [skill_id, seen])
	if is_instance_valid(target):
		target.take_damage(999999.0)
	# Лучник-ворог.
	var archer := spawner.spawn_mob("hunter", player.global_position + Vector3(7, 0, 0), 3, at)
	var shot: EnemyProjectile = null
	for i in 600:
		await get_tree().physics_frame
		for node in archer.get_children() if is_instance_valid(archer) else []:
			if node is EnemyProjectile:
				shot = node
		if shot != null:
			break
	_check(shot != null, "лучник так і не натягнув стрілу")
	if shot != null:
		_check(shot.shape == "arrow" and _arrow_mesh(shot) != null, "у лучника не стріла: %s" % shot.shape)
		var aim: Vector3 = player.global_position - archer.global_position
		aim.y = 0.0
		var way := -shot.global_transform.basis.z
		way.y = 0.0
		_check(way.normalized().dot(aim.normalized()) > 0.7, "під час замаху стріла дивиться не на героя")
		for i in 120:
			await get_tree().physics_frame
			if not is_instance_valid(shot) or shot._launched:
				break
		if is_instance_valid(shot):
			var flying := -shot.global_transform.basis.z
			_check(flying.dot(shot._velocity.normalized()) > 0.95, "стріла лучника летить боком")
	print("AR: помилок %d" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)

func _count_arrows() -> int:
	var count := 0
	for node in get_tree().root.find_children("*", "Node3D", true, false):
		if node is PlayerProjectile and _arrow_mesh(node) != null:
			count += 1
	return count
