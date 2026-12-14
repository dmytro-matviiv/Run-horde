extends Node

## Вартові на брамах: стоять 7, відповідають «де торгівці?», стрілки на землі
## ведуть до місця й зникають, коли герой дійшов.

var _fails := 0

func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("GP: ПОМИЛКА — %s" % what)

func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame

func _goto(world: Node, at: Vector3) -> void:
	world.player.global_position = Vector3(at.x, world.streamer.height_at(at.x, at.z) + 0.3, at.z)
	var waited := 0
	while not world.streamer.is_area_ready(world.player.global_position, 2) and waited < 900:
		await get_tree().physics_frame
		waited += 1
	await _frames(20)

func _buttons(node: Node) -> Array:
	var out: Array = []
	for child in node.find_children("*", "Button", true, false):
		out.append(child)
	return out

func _press(dialog: NpcDialog, text: String) -> bool:
	for button: Button in _buttons(dialog._footer):
		if button.text == text and not button.is_queued_for_deletion():
			button.pressed.emit()
			return true
	return false

func _ready() -> void:
	var world := (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(world)
	await _frames(30)
	var defs: Dictionary = world._npc_defs
	var gates: Array = []
	for id: StringName in defs:
		if WorldNpcs.is_gate(id):
			gates.append(id)
	_check(gates.size() == 7, "вартових %d, а не 7" % gates.size())
	for id: StringName in gates:
		_check(defs[id].look in WorldNpcs.GATE_LOOKS, "%s: вигляд %s" % [id, defs[id].look])
	# Портрет є в кожного жителя (у вартових брами — свій вигляд).
	for id: StringName in defs:
		var face: StringName = id if NpcDialog.portrait_of(id) != null else StringName(defs[id].look)
		_check(NpcDialog.portrait_of(face) != null, "%s без портрета" % id)
	# Городяни більше не стоять вартовими.
	for c in world.get_node("Townsfolk")._people:
		_check(c.look != "guard", "серед городян лишився вартовий")
	# До кожного вартового можна підійти, а від кожного — дійти куди веде.
	var nav := WorldNav.shared()
	var centre := Vector3(0, 0, 47)
	for id: StringName in gates + [&"guard"]:
		var at: Vector3 = defs[id].pos
		var path := nav.find_path(centre, at)
		var end: Vector3 = path[path.size() - 1] if not path.is_empty() else centre
		var miss := Vector2(end.x - at.x, end.z - at.z).length()
		_check(miss < HavenNpc.TALK_RADIUS - 0.2, "%s: шлях з міста не доходить (%.1f м)" % [id, miss])
		var worst := 0.0
		var worst_key := ""
		for way: Array in world.DIRECTIONS:
			var goal: Vector3 = world._place_of(String(way[0]))
			_check(goal != Vector3.INF, "нема місця «%s»" % way[0])
			var walk := nav.find_path(at, goal)
			var stop: Vector3 = walk[walk.size() - 1] if not walk.is_empty() else at
			var short := Vector2(stop.x - goal.x, stop.z - goal.z).length()
			if short > worst:
				worst = short
				worst_key = String(way[0])
		print("GP: від %s найдальший недохід %.1f м (%s)" % [id, worst, worst_key])
		_check(worst < world.DIRECTIONS_ARRIVE - 0.3, "%s: стрілки не доведуть до %s (%.1f м)" % [id, worst_key, worst])
	# Розмова з вартовим південної брами.
	var post: Vector3 = defs[&"gate_0"].pos
	await _goto(world, post + Vector3(1.6, 0, -2.0))
	var npc: HavenNpc = world._npcs.get(&"gate_0")
	_check(npc != null, "вартовий брами не з'явився")
	if npc == null:
		get_tree().quit(1)
		return
	var ground: float = world.streamer.height_at(npc.global_position.x, npc.global_position.z)
	print("GP: вартовий y %.2f, земля %.2f" % [npc.global_position.y, ground])
	_check(absf(npc.global_position.y - ground) < 0.3, "вартовий не на землі")
	world.interact_with(npc)
	await _frames(3)
	var dialog: NpcDialog = world._dialog
	_check(dialog.visible, "розмова не відкрилась")
	_check(dialog._name.text == "Вартовий брами", "ім'я «%s»" % dialog._name.text)
	_check(dialog._portrait.texture != null, "у вартового немає обличчя")
	var labels := []
	for b: Button in _buttons(dialog._footer):
		labels.append(b.text)
	print("GP: кнопки вартового: ", labels)
	_check(labels.size() == world.DIRECTIONS.size(), "напрямків %d" % labels.size())
	_check(dialog._panel.size.y < get_viewport().get_visible_rect().size.y, "вікно вище за екран (%.0f)" % dialog._panel.size.y)
	_check(_press(dialog, "Крамниця"), "немає кнопки «Крамниця»")
	await _frames(60)
	var trail: GuideTrail = world._trail
	_check(not dialog.visible, "вікно не закрилось")
	_check(trail.is_leading() and trail.shown_count() >= 6, "стрілок на землі %d" % trail.shown_count())
	var goal: Vector3 = world._place_of("merchant")
	_check(world._pointer._target.distance_to(goal + Vector3.UP * 3.4) < 0.6, "вказівник не на крамницю: %s" % world._pointer._target)
	# Стрілки лежать на землі, перша — попереду героя й дивиться вздовж шляху.
	var hero: Vector3 = world.player.global_position
	_check(trail.placed.size() == trail.shown_count(), "стрілок записано %d" % trail.placed.size())
	for i in trail.placed.size():
		var t: Transform3D = trail.placed[i]
		var under: float = world.streamer.height_at(t.origin.x, t.origin.z)
		_check(absf(t.origin.y - under - GuideTrail.LIFT) < 0.05, "стрілка %d не на землі" % i)
	var first: Transform3D = trail.placed[0]
	var ahead := first.origin - hero
	ahead.y = 0.0
	_check(ahead.length() > 0.8 and ahead.length() < 3.0, "перша стрілка за %.1f м" % ahead.length())
	_check(first.basis.z.normalized().dot(ahead.normalized()) > 0.7, "перша стрілка дивиться не туди")
	print("GP: стрілок %d, перша за %.1f м" % [trail.shown_count(), ahead.length()])
	# Дійшли — стрілки зникли.
	await _goto(world, goal + Vector3(2.0, 0, 2.0))
	_check(world._directions.is_empty() and not trail.is_leading(), "стрілки лишились біля крамниці")
	# Вартовий Ждан: окрема кнопка «Де торгівці?», потім напрямки.
	await _goto(world, defs[&"guard"].pos + Vector3(-2.0, 0, 0))
	var ivan: HavenNpc = world._npcs.get(&"guard")
	_check(ivan != null, "Ждан не з'явився")
	if ivan != null:
		world.interact_with(ivan)
		await _frames(3)
		_check(_press(dialog, "Де торгівці?"), "в Ждана немає «Де торгівці?»")
		await _frames(3)
		_check(_buttons(dialog._footer).size() >= world.DIRECTIONS.size(), "в Ждана немає напрямків")
		_check(_press(dialog, "Портал"), "немає кнопки «Портал»")
		await _frames(30)
		_check(trail.is_leading() and trail.shown_count() > 0, "до порталу стрілок немає")
		# Узяв нове завдання — стрілки до торгівців прибираються.
		var offers := QuestBook.available_all(&"guard")
		if not offers.is_empty():
			world.interact_with(ivan)
			await _frames(3)
			world._on_dialog_choice("accept:" + String(offers[0].id))
			await _frames(3)
			_check(world._directions.is_empty(), "після нового завдання стрілки лишились")
	print("GP: помилок %d" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)
