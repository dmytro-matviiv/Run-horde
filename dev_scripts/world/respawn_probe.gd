extends Node

## ЧИ НЕ ОЖИВАЄ ТАБІР ОДРАЗУ: оживити лисячий табір біля героя, перебити всіх і стежити, що 30 с
## нікого нового немає, а після RESPAWN — з'являються знову. Запуск: godot_test.sh …/respawn_probe.tscn

func _ready() -> void:
	var world := (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(world)
	for i in 30:
		await get_tree().process_frame
	var spawner: WorldSpawner = world._spawner
	var camp: Dictionary = {}
	for each: Dictionary in spawner.camps:
		if str(each.mobs).contains("fox") and String(each.id).begins_with("meadow"):
			camp = each
			break
	var pos: Vector3 = camp.pos
	var player = world.player
	var beside := pos + Vector3(20, 0, 0)
	player.global_position = Vector3(beside.x, world.streamer.height_at(beside.x, beside.z) + 1.0, beside.z)
	player.max_hp = 100000.0
	player.current_hp = 100000.0
	var frames := 0
	while not world.streamer.is_area_ready(player.global_position, 2) and frames < 900:
		await get_tree().physics_frame
		frames += 1
	world._set_safe(false, false)
	for i in 120:
		await get_tree().physics_frame
	print("RP: табір %s, ожило %d" % [camp.id, (camp.alive as Array).size()])
	for enemy: Enemy3D in (camp.alive as Array).duplicate():
		enemy.take_damage(99999.0)
	for i in 60:
		await get_tree().physics_frame
	var reborn := 0
	for i in 1800:
		await get_tree().physics_frame
		reborn = maxi(reborn, (camp.alive as Array).size())
	print("RP: за 30 с після перемоги з'явилось %d (чекати лишилось %.0f с)" % [reborn, float(camp.ready_at) - spawner._clock])
	spawner._clock += WorldSpawner.RESPAWN
	for i in 90:
		await get_tree().physics_frame
	print("RP: після відпочинку табір знову має %d (живих у світі %d, межа %d, безпечно %s)" % [(camp.alive as Array).size(),
		spawner.alive_count(), WorldSpawner.ALIVE_CAP[PerfSettings.quality], spawner._player_safe])
	get_tree().quit()
