extends "res://scripts/story/modes/story_mode.gd"

## ВІДЬМА МАРА: перед Крижаною Безоднею — спогад, у якому граєш за Ладу.

const SCENE := "res://scripts/story/echo_scene.gd"

var _scene: CanvasLayer

func goal(text: String) -> Array:
	return world.call("_npc_goal", &"witch", text)

func busy() -> bool:
	return _scene != null

func talk(npc: HavenNpc) -> bool:
	if npc.id != &"witch" or _scene != null:
		return false
	_scene = (load(SCENE) as GDScript).new()
	_scene.connect(&"finished", _done)
	world.add_child(_scene)
	return true

func _done() -> void:
	var won: bool = _scene.get("success")
	_scene = null
	if won:
		complete()
	else:
		story.toast(Loc.t("Повернись до Мари, коли будеш готовий згадати"), Color(1.0, 0.8, 0.6))
