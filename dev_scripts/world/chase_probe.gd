extends Node

## Проба: ворог у світі огинає перешкоду маршрутом, а заклинання лягають по рельєфу.
func _ready() -> void:
	var nav := WorldNav.shared()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var pair := []
	for i in 4000:
		var a := Vector2(rng.randf_range(-60, 60), rng.randf_range(-60, 60))
		var b := a + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(10, 20)
		if not nav.point_clear(a.x, a.y) or not nav.point_clear(b.x, b.y) or nav.line_clear(a, b):
			continue
		var path := nav.find_path(Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y))
		if not path.is_empty() and not nav.last_partial:
			pair = [a, b, path.size()]
			break
	print("пара з перешкодою: ", pair)
	var enemy := Enemy3D.new()
	enemy.open_world = true
	add_child(enemy)
	var hero := CharacterBody3D.new()
	add_child(hero)
	if not pair.is_empty():
		enemy.global_position = Vector3(pair[0].x, 0, pair[0].y)
		hero.global_position = Vector3(pair[1].x, 0, pair[1].y)
		enemy.set("_player", hero)
		enemy.call("_open_refresh")
		var route: PackedVector3Array = enemy.get("_open_path")
		print("маршрут з ", route.size(), " точок, partial=", enemy.get("_open_partial"))
	DungeonBuilder.ground_hook = func(x: float, _z: float) -> float: return x * 0.4
	print("floor_at на схилі x=10: ", DungeonBuilder.floor_at(10.0, 0.0), " (земля 4.0, найвища сусідня 4.48)")
	DungeonBuilder.ground_hook = Callable()
	print("floor_at у данжі: ", DungeonBuilder.floor_at(10.0, 0.0))
	get_tree().quit()
