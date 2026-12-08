extends Node

## Вікно розмови з жителем на всіх завданнях: чи влазить в екран, чи не обрізане, значки на місці.
## -- [WxH ...] ; знімки йдуть у D:/RuneHorde_work/tmp/ui_audit/dialog_*.json

const UiDump = preload("res://dev_scripts/ui/ui_dump.gd")
const OUT := "D:/RuneHorde_work/tmp/ui_audit/"
const SHOTS := ["s1_arrival", "mi_wolves", "s5_boar"]

func _ready() -> void:
	GameState.quests = {}
	GameState.hero_level = 12
	var sizes: Array = []
	for arg: String in OS.get_cmdline_user_args():
		var parts := arg.split("x")
		if parts.size() == 2:
			sizes.append(Vector2i(int(parts[0]), int(parts[1])))
	if sizes.is_empty():
		sizes = [Vector2i(1152, 648)]
	var ids: Array = []
	for quest: Dictionary in QuestBook.all_quests():
		ids.append(String(quest.id))
	var worst := 0.0
	var worst_id := ""
	var bad := 0
	for size: Vector2i in sizes:
		for id: String in ids:
			for state: String in ["offer", "ready"]:
				var vp := SubViewport.new()
				vp.size = size
				add_child(vp)
				var dialog := NpcDialog.new()
				vp.add_child(dialog)
				var quest := QuestBook.get_quest(id)
				_open(dialog, quest, state)
				for i in 4:
					await get_tree().process_frame
				var dump := UiDump.new()
				var name := "%s_%s_%dx%d" % [id, state, size.x, size.y]
				var shot: bool = (SHOTS.has(id) and state == "offer") or (id == "s1_arrival" and state == "ready")
				dump.dump(dialog, Vector2(size), OUT + ("dialog_%s.json" % name) if shot else OUT + "scratch.json", name)
				var panel := _panel_of(dialog)
				var rect := panel.get_global_rect()
				var share := rect.size.y / float(size.y)
				if share > worst:
					worst = share
					worst_id = name
				if not dump.problems.is_empty() or rect.position.y < -0.5 or rect.end.y > size.y + 0.5:
					bad += 1
				vp.queue_free()
				await get_tree().process_frame
	print("DIALOG: завдань %d, вікон із вадами %d, найвище вікно %.0f%% висоти (%s)" % [ids.size(), bad, worst * 100.0, worst_id])
	get_tree().quit()

func _panel_of(dialog: Node) -> Control:
	for child in dialog.get_children():
		if child is PanelContainer:
			return child
	return dialog

func _open(dialog: NpcDialog, quest: Dictionary, state: String) -> void:
	var giver: StringName = quest.get("giver", &"")
	var name := String(HavenNpc.ROLES.get(giver, {}).get("name", "Житель"))
	var choices: Array = []
	var text := ""
	var goals: Array = []
	for o: Dictionary in quest.get("objectives", []):
		goals.append([String(o.label), -1, int(o.count)])
	var about := {"title": String(quest.title), "note": "рівень %d" % int(quest.get("lv", 1)), "goals": goals}
	if state == "ready":
		text = String(quest.get("done_text", "Дякую!"))
		about = {"title": String(quest.title), "note": "виконано"}
		choices.append(["claim", "Забрати нагороду", true])
	else:
		text = String(quest.text)
		choices.append(["accept", "Взяти завдання", true])
		choices.append(["next", "Інше (3)", false])
		choices.append(["open", "Обрати спорядження", false])
	choices.append(["bye", "До побачення", false])
	dialog.show_line(name, text, choices, giver, about)
	dialog.show_rewards(QuestBook.reward_entries(quest))
	if state == "ready" and not dialog._pick_buttons.is_empty():
		dialog._pick_buttons[1].button_pressed = true
		dialog._pick_buttons[1].pressed.emit()
