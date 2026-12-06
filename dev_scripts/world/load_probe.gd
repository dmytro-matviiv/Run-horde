extends Node

## Фонове завантаження відкритого світу так, як це робить екран завантаження (SceneLoader):
## load_threaded_request з підпотоками. Друкує прогрес; якщо за ліміт не завантажилось — повідомляє про зависання.

const PATH := "res://scenes/world/open/open_world.tscn"
const LIMIT_SEC := 90.0

func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	var error := ResourceLoader.load_threaded_request(PATH, "PackedScene", true)
	print("LP: запит err=", error)
	var last_print := -1.0
	while true:
		await get_tree().process_frame
		var progress := []
		var status := ResourceLoader.load_threaded_get_status(PATH, progress)
		var seconds := (Time.get_ticks_msec() - t0) / 1000.0
		if seconds - last_print >= 1.0:
			last_print = seconds
			print("LP: %.1f с, статус %d, прогрес %s" % [seconds, status, progress])
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var scene := ResourceLoader.load_threaded_get(PATH) as PackedScene
			print("LP: завантажено за %.1f с, сцена %s" % [seconds, scene])
			get_tree().quit(0)
			return
		if status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			print("LP: ПОМИЛКА завантаження, статус ", status)
			get_tree().quit(1)
			return
		if seconds > LIMIT_SEC:
			print("LP: ЗАВИСЛО довше за %d с, прогрес %s" % [LIMIT_SEC, progress])
			get_tree().quit(2)
			return
