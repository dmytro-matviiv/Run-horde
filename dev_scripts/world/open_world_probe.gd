extends Node

## Перевірка сцени відкритого світу без вікна: збирається, шматки вантажаться, жителі,
## портал і місця на місці, герой стоїть на землі в різних районах.

func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	var world := (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(world)
	for i in 40:
		await get_tree().process_frame
	print("OW: сцена зібрана за ", Time.get_ticks_msec() - t0, " мс; шматків ", world.streamer.loaded_cells().size())
	print("OW: жителі ", world._npcs.keys(), " портал ", world._portal != null, " місць ", world._spots.size())
	print("OW: район ", world._zone_id, " безпечно ", world._safe, " позиція ", world.player.global_position)
	var points := {
		"брама": Vector3(0, 0, 118), "луки": Vector3(0, 0, 160), "ферма": Vector3(-102, 0, 96), "маєток": Vector3(108, 0, 52),
		"ліс": Vector3(-104, 0, -56), "каменярня": Vector3(120, 0, -78), "цвинтар": Vector3(8, 0, -108),
		"болото": Vector3(125, 0, 155), "табір": Vector3(-194, 0, 30), "перевал": Vector3(0, 0, -205),
		"місто": Vector3(0, 0, 66), "портал": Vector3(0, 0, 4),
	}
	for label: String in points:
		var at: Vector3 = points[label]
		var ground: float = world.streamer.height_at(at.x, at.z)
		world.player.global_position = Vector3(at.x, ground + 1.5, at.z)
		world.player.velocity = Vector3.ZERO
		var frames := 0
		while not world.streamer.is_area_ready(world.player.global_position, 2) and frames < 600:
			await get_tree().physics_frame
			frames += 1
		for i in 20:
			await get_tree().physics_frame
		var gap: float = world.player.global_position.y - ground
		print("OW: ", label, " кадрів ", frames, " шматків ", world.streamer.loaded_cells().size(), " на землі ",
			world.player.is_on_floor(), " над землею ", snappedf(gap, 0.01), " район ", world._zone_id, " безпечно ", world._safe,
			" жителі ", world._npcs.keys().size())
	print("OW: готово за ", Time.get_ticks_msec() - t0, " мс")
	get_tree().quit(0)
