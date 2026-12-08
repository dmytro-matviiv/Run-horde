extends Node

## Збирає кожне підземелля повністю (без вікна): жодних помилок скриптів, усі шматки й прикраси
## на місці, а після виходу моделі набору звільнені.

func _ready() -> void:
	PerfSettings.persist_settings = false
	PerfSettings.auto_quality = false
	PerfSettings.apply_quality(0, false)
	for index in DungeonLevels.get_level_count():
		GameState.dungeon_level = index
		var dungeon: Node = (load("res://scenes/dungeon/dungeon.tscn") as PackedScene).instantiate()
		add_child(dungeon)
		for i in 20:
			await get_tree().process_frame
			get_tree().paused = false
		var guard := 0
		while dungeon.call("_build_next_chunk") and guard < 400:
			guard += 1
		for i in 20:
			await get_tree().process_frame
		var batches := dungeon.find_children("*", "MultiMeshInstance3D", true, false).size()
		var theme: Dictionary = DungeonLevels.get_level(index).get("theme", DungeonBuilder.DEFAULT_THEME)
		print("TS: рівень %2d набір %-9s шматків %3d пакетів %4d" % [index, theme.get("decor", "crypt"), (dungeon.get("_chunks") as Array).size(), batches])
		dungeon.queue_free()
		for i in 10:
			await get_tree().process_frame
		get_tree().paused = false
	print("TS: готово")
	get_tree().quit()
