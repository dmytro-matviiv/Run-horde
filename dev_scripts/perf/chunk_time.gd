extends Node

## Скільки коштує додати шматок світу в сцену (ривки під час бігу), мс на цьому ПК.

const CELLS := [Vector2i(8, 9), Vector2i(8, 10), Vector2i(7, 9), Vector2i(9, 10), Vector2i(8, 8), Vector2i(10, 9),
	Vector2i(7, 7), Vector2i(8, 11)]

func _ready() -> void:
	PerfSettings.persist_settings = false
	PerfSettings.apply_quality(0, false)
	await get_tree().physics_frame
	var total := [0.0, 0.0, 0.0, 0.0]
	for round in 2:
		for cell: Vector2i in CELLS:
			var path := WorldStreamer.cell_path(cell)
			var t0 := Time.get_ticks_usec()
			var scene := load(path) as PackedScene
			var t1 := Time.get_ticks_usec()
			var node := scene.instantiate() as Node3D
			var t2 := Time.get_ticks_usec()
			add_child(node)
			var t3 := Time.get_ticks_usec()
			SeeThrough.apply(node)
			var t4 := Time.get_ticks_usec()
			await get_tree().physics_frame
			var t5 := Time.get_ticks_usec()
			if round == 0:
				print("CT: %s читання %.1f, створення %.1f, додавання %.1f, вікно %.1f, перший крок %.1f; вузлів %d" % [cell,
					(t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0, (t4 - t3) / 1000.0, (t5 - t4) / 1000.0,
					node.find_children("*", "", true, false).size()])
			else:
				total[0] += (t2 - t1) / 1000.0
				total[1] += (t3 - t2) / 1000.0
				total[2] += (t4 - t3) / 1000.0
			node.queue_free()
			await get_tree().process_frame
	print("CT: повторно, середнє: створення %.1f, додавання %.1f, вікно %.1f мс" % [total[0] / CELLS.size(),
		total[1] / CELLS.size(), total[2] / CELLS.size()])
	get_tree().quit()
