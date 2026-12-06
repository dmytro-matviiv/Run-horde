extends Node

## Перевірка мінікарти й великої карти: HUD збирається, мініатюра малює, вікно карти відкривається й закривається.

func _ready() -> void:
	var world := (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(world)
	for i in 40:
		await get_tree().process_frame
	var ok := 0
	var bad := 0
	var mini: MiniMap = world._mini_map
	print("MP: мінікарта ", mini != null, " розмір ", mini.size if mini != null else Vector2.ZERO)
	if mini != null:
		ok += 1
	else:
		bad += 1
	print("MP: текстура карти ", MapData.texture() != null, " ", MapData.texture().get_size() if MapData.texture() != null else Vector2.ZERO)
	var tex_ok := MapData.texture() != null and MapData.texture().get_width() == 1024
	if tex_ok:
		ok += 1
	else:
		bad += 1
	var npc_marks: Array = MapData.npc_markers()
	var goals: Array = MapData.goal_markers()
	print("MP: позначок жителів ", npc_marks.size(), " цілей ", goals.size(), " районів ", MapData.zone_labels().size(), " місць ", MapData.place_labels().size())
	if MapData.zone_labels().size() == 10 and MapData.place_labels().size() >= 8:
		ok += 1
	else:
		bad += 1
	# відкриваємо вікно карти
	world._open_map()
	for i in 6:
		await get_tree().process_frame
	var view: WorldMapView = world._map_view
	print("MP: вікно карти відкрите ", view != null and is_instance_valid(view))
	if view != null and is_instance_valid(view):
		ok += 1
		var labels := 0
		for child in view._canvas.get_children():
			if child is Label:
				labels += 1
		print("MP: підписів на карті ", labels, " сторона карти ", view._side)
		if labels >= 15:
			ok += 1
		else:
			bad += 1
		view.close_map()
		for i in 4:
			await get_tree().process_frame
		print("MP: після закриття ", world._map_view == null)
		if world._map_view == null:
			ok += 1
		else:
			bad += 1
	else:
		bad += 1
	# мітка квесту над жителем
	var elder: HavenNpc = world._npcs.get(&"elder")
	if elder != null:
		print("MP: мітка над старійшиною видима ", elder._mark.visible, " текст ", elder._mark.text)
	print("MP: підсумок ок ", ok, " помилок ", bad)
	get_tree().quit(0 if bad == 0 else 1)
