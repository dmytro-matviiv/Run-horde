extends Node

## Вхід у відкритий світ через справжній екран завантаження (SceneLoader), як у грі після кнопки «Грати».
## Друкує смужку й підказку раз на секунду, звіти про «смужка стоїть» (їх тут просимо рано) і підсумок.

func _ready() -> void:
	PerfSettings.persist_settings = false
	SceneLoader.stall_report_first = 1.0
	var dummy := Node.new()
	get_tree().root.add_child.call_deferred(dummy)
	await get_tree().process_frame
	get_tree().current_scene = dummy
	var started := Time.get_ticks_msec()
	SceneLoader.change_scene(GameState.TOWN_SCENE, "Прихисток")
	var frames := 0
	var worst := 0.0
	var last_print := -1.0
	while SceneLoader.is_busy():
		await get_tree().process_frame
		frames += 1
		worst = maxf(worst, get_process_delta_time())
		var seconds := (Time.get_ticks_msec() - started) / 1000.0
		if seconds - last_print >= 2.0:
			last_print = seconds
			print("LW: %.1f с, етап %d, смужка %.1f%%, підказка «%s»" % [seconds, SceneLoader._state, SceneLoader._bar.value, SceneLoader._hint_label.text.replace("\n", " | ")])
		if seconds > 120.0:
			print("LW: ЗАВИСЛО понад 120 с")
			get_tree().quit(2)
			return
	print("LW: перехід за %d мс, кадрів %d, найдовший кадр %d мс, сцена %s" % [Time.get_ticks_msec() - started, frames, int(worst * 1000.0), get_tree().current_scene.name])
	get_tree().quit(0)
