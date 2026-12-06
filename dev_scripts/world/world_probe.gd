extends Node

## Перевірка землі без вікна: шматки вантажаться, колізія збігається з картою висот.

func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	var wd := WorldData.shared()
	print("PROBE: висот ", wd.heights.size(), " h(0,104)=", wd.height_at(0, 104), " h(0,66)=", wd.height_at(0, 66), " h(0,-2)=", wd.height_at(0, -2))
	var streamer := WorldStreamer.new()
	add_child(streamer)
	var focus := Node3D.new()
	focus.position = Vector3(0, 0, 104)
	add_child(focus)
	streamer.focus = focus
	streamer.preload_blocking(focus.position, 2)
	print("PROBE: шматків ", streamer.loaded_cells().size(), " за ", Time.get_ticks_msec() - t0, " мс")
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_viewport().world_3d.direct_space_state
	var bad := 0
	var worst := 0.0
	var pts := [Vector2(0, 104), Vector2(0, 66), Vector2(10, 90), Vector2(-30, 60), Vector2(20, 70), Vector2(0, 90), Vector2(5, 120), Vector2(-20, 100), Vector2(0, 150), Vector2(40, 130), Vector2(-40, 110), Vector2(60, 80)]
	for p: Vector2 in pts:
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 60, p.y), Vector3(p.x, -30, p.y))
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			print("PROBE: немає удару в ", p)
			bad += 1
			continue
		var gy: float = hit.position.y
		var hy := wd.height_at(p.x, p.y)
		worst = maxf(worst, absf(gy - hy))
		print("PROBE: ", p, " промінь ", snappedf(gy, 0.001), " карта ", snappedf(hy, 0.001))
	print("PROBE: помилок ", bad, ", найбільша різниця ", snappedf(worst, 0.001))
	get_tree().quit(0)
