extends "res://scripts/story/modes/story_mode.gd"

## ГОРНО: щит Святослава кують ударами в ритм. Слабка робота — щит крихкий,
## кувати ще раз.

const ENOUGH := 0.55

var _busy := false

func goal(text: String) -> Array:
	return world.call("_npc_goal", &"smith", text)

func busy() -> bool:
	return _busy

func talk(npc: HavenNpc) -> bool:
	if npc.id != &"smith":
		return false
	_busy = true
	get_tree().paused = true
	hud.forge(_done)
	return true

func _done(quality: float) -> void:
	get_tree().paused = false
	_busy = false
	if quality < 0.0:
		story.on_quests_changed()
		return
	if quality < ENOUGH:
		AudioManager.play(&"ui_error")
		story.toast(Loc.t("Щит вийшов крихкий. Ратибор кидає його назад у вогонь: «Ще раз, і слухай молот»."), Color(1.0, 0.7, 0.55))
		return
	Story.flags()["sviat_shield"] = quality
	var at := ground(npc_at(&"smith"))
	Fx.wave(self, at + Vector3.UP * 0.1, 4.0, Color(0.95, 0.8, 0.4), 0.8)
	Fx.puff(self, at + Vector3.UP * 1.2, Color(1.0, 0.75, 0.3), 1.6, 0.8)
	story.toast(Loc.t("Щит Святослава відкуто — він затулить від погляду Вія"), UiTheme.GOLD)
	story.bark("j_forged")
	complete()
