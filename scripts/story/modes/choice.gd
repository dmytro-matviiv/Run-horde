extends "res://scripts/story/modes/story_mode.gd"

## ВИБІР У РОЗМОВІ: хто пам'ятає не так (розділ 6), доля ватажка (розділ 8),
## молодість Лади (розділ 10).

const LIAR := "farmer"

func goal(text: String) -> Array:
	return world.call("_npc_goal", StringName(objective.target), text)

func talk(npc: HavenNpc) -> bool:
	if npc.id != StringName(objective.target):
		return false
	match String(objective.kind):
		"judge":
			_ask("Хто пам'ятає не так?", "Три свідки, три розповіді. Одна не сходиться з тим, що ти бачив сам.",
				[["elder", "Боримир: щит пішов униз на спині"], ["miller", "Будимир: щитоносець тримав слово"],
					["farmer", "Горазд: щит лишився біля брами"], ["later", "Ще подумаю"]], _judge)
		"youth":
			_ask("Якою їй лишитись?", "Мара мовчить і дивиться на свої руки. Руна на твоїй долоні може дещо повернути. Але не задарма.",
				[["give", "Віддати частину сили руни — повернути молодість"], ["keep", "Прийняти її такою, якою вона стала"],
					["later", "Ще не тепер"]], _youth)
		"mercy":
			_ask("Доля ватажка", "Ватажок чекає під замком. Його батька ти колись не врятував.",
				[["spare", "Пощадити"], ["kill", "Стратити"], ["later", "Ще подумаю"]], _mercy)
		_:
			return false
	return true

func _ask(title: String, text: String, options: Array, done: Callable) -> void:
	var list: Array = []
	for option: Array in options:
		list.append([option[0], Loc.t(String(option[1])), option[0] != "later"])
	get_tree().paused = true
	hud.choose(Loc.t(title), Loc.t(text), list, func(id: String) -> void:
		get_tree().paused = false
		if id != "later":
			done.call(id))

func _judge(id: String) -> void:
	if id != LIAR:
		AudioManager.play(&"ui_error")
		story.toast(Loc.t("Щит тріснув ще на ковадлі: щось у розповіді не так. Згадай, що бачив сам."), Color(1.0, 0.7, 0.55))
		return
	story.bark("j_right")
	complete()

func _youth(id: String) -> void:
	Story.flags()["lada_youth"] = id == "give"
	var def: Dictionary = world.get("_npc_defs").get(&"witch", {})
	if not def.is_empty():
		var at: Vector3 = def.pos
		var spot_at := ground(Vector2(at.x, at.z))
		var color := Color(1.0, 0.7, 0.35) if id == "give" else Color(0.6, 0.55, 0.95)
		Fx.wave(self, spot_at + Vector3.UP * 0.1, 4.0, color, 0.9)
		Fx.puff(self, spot_at + Vector3.UP * 1.3, color, 1.8, 1.0)
	AudioManager.play(&"ab_nature")
	story.bark("y_give" if id == "give" else "y_keep")
	complete()

func _mercy(id: String) -> void:
	Story.flags()["bandit_spared"] = id == "spare"
	story.bark("v_spare" if id == "spare" else "v_kill")
	complete()
