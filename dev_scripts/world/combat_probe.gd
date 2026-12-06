extends Node

## Бій у відкритому світі без вікна: табір оживає, вороги біжать на героя, б'ють, гинуть,
## здобич зараховується, а в безпечній зоні ворог кидає погоню.

func _ready() -> void:
	var world := (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(world)
	for i in 30:
		await get_tree().process_frame
	var spawner: WorldSpawner = world._spawner
	print("CP: таборів ", spawner.camps.size())
	var zones := {}
	for camp in spawner.camps:
		var z := String(camp.id).get_slice("_", 0)
		zones[z] = int(zones.get(z, 0)) + 1
	print("CP: за районами ", zones)
	# вийти за браму до луків
	var at := Vector3(0, 0, 150)
	world.player.global_position = Vector3(at.x, world.streamer.height_at(at.x, at.z) + 1.5, at.z)
	world.player.velocity = Vector3.ZERO
	var frames := 0
	while not world.streamer.is_area_ready(world.player.global_position, 2) and frames < 600:
		await get_tree().physics_frame
		frames += 1
	var kills := []
	spawner.enemy_killed.connect(func(id: String, level: int, _p: Vector3, elite: bool) -> void: kills.append([id, level, elite]))
	var xp_before := GameState.hero_xp
	var gold_before := GameState.gold
	var hp_before: float = world.player.current_hp
	# табір просто на герої: вороги мають одразу помітити
	var made: Array = []
	for id in ["slime", "wolf", "bandit", "skeleton", "boar", "raven"]:
		var enemy := spawner.spawn_mob(id, at + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4)), 2, at)
		print("CP: ", id, " -> ", enemy != null)
		if enemy != null:
			made.append(enemy)
	world._set_safe(false, false)
	for i in 300:
		await get_tree().physics_frame
	var aggro := 0
	for enemy: Enemy3D in made:
		if is_instance_valid(enemy) and enemy.is_aggro():
			aggro += 1
	print("CP: в погоні ", aggro, " з ", made.size(), "; здоров'я героя ", snappedf(world.player.current_hp, 0.1), " (було ", hp_before, ")")
	# безпечна зона: герой заходить у місто — погоня припиняється
	world.player.global_position = Vector3(0, world.streamer.height_at(0, 112) + 1.0, 112)
	world.player.velocity = Vector3.ZERO
	for i in 200:
		await get_tree().physics_frame
	print("CP: герой у зоні ", world._zone_id, " безпечно ", world._safe, " здоров'я ворогів ", made.map(func(e): return snappedf(e.current_hp, 0.1) if is_instance_valid(e) else -1.0))
	aggro = 0
	for enemy: Enemy3D in made:
		if is_instance_valid(enemy) and enemy.is_aggro():
			aggro += 1
	print("CP: у безпечній зоні в погоні ", aggro)
	# добити всіх
	for enemy: Enemy3D in made:
		if is_instance_valid(enemy) and enemy.is_alive():
			enemy.take_damage(99999.0)
	for i in 240:
		await get_tree().physics_frame
	print("CP: вбито ", kills.size(), " ", kills)
	print("CP: золото +", GameState.gold - gold_before, ", досвід героя ", xp_before, " -> ", GameState.hero_xp, ", рівень ", GameState.hero_level)
	get_tree().quit(0)
