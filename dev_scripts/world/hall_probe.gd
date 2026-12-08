extends Node

## Зали, куди можна зайти, і прилавок Аукціону (без вікна): дах ховається всередині, двері прохідні,
## стіни тверді, жителі й робочі місця на місці, кнопки відкривають те, що треба.

var world: Node
var fails := 0

func _ready() -> void:
	world = (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(world)
	for i in 40:
		await get_tree().process_frame
	await _go(Vector2(36, 57))
	_check(_covers("smithy").size() > 0, "дах кузні є у світі")
	_check(_all_visible("smithy"), "зовні дах кузні видно")
	_check(_walk(Vector2(36, 55), Vector2(36, 50.5)), "двері кузні прохідні")
	_check(not _walk(Vector2(36, 50), Vector2(36, 43)), "задня стіна кузні тверда")
	_check(not _walk(Vector2(40, 50), Vector2(46, 50)), "бічна стіна кузні тверда")
	await _go(Vector2(36, 50.5))
	_check(not _all_visible("smithy"), "усередині дах кузні сховано")
	_check(world._npcs.has(&"smith"), "коваль у кузні")
	await _talk_check(&"smith", ["Кузня"], ["Зброя"])
	await _go(Vector2(40.4, 48.9))
	_check_action("Кувати зброю й броню")
	_check(_walk(Vector2(-36, 55), Vector2(-36, 50)), "двері казарми прохідні")
	await _go(Vector2(-36, 49.5))
	_check(not _all_visible("barracks"), "усередині дах казарми сховано")
	_check(_all_visible("smithy"), "дах кузні знову видно")
	_check(world._npcs.has(&"mentor"), "Наставниця в казармі")
	await _talk_check(&"mentor", ["Таланти"], [])
	await _go(Vector2(-39.9, 49.9))
	_check_action("Тренуватися: таланти")
	await _go(Vector2(13.4, 58.3))
	_check(world._npcs.has(&"auctioneer"), "аукціоніст у світі")
	if world._npcs.has(&"auctioneer"):
		var npc: Node3D = world._npcs[&"auctioneer"]
		_check(npc.global_position.z < 56.6, "аукціоніст за прилавком (z=%.2f)" % npc.global_position.z)
		_check(not _walk(Vector2(13.4, 58.3), Vector2(13.4, 56.2)), "прилавок не пройти наскрізь")
	_check_action("Говорити")
	await _talk_check(&"auctioneer", ["Аукціон"], [])
	if world._npcs.has(&"auctioneer"):
		world._talk(world._npcs[&"auctioneer"])
		await get_tree().process_frame
		world._on_dialog_choice("open")
		for i in 30:
			await get_tree().process_frame
		var shown: Control = world._screen_layer.get_child(0) if world.has_screen() else null
		_check(shown != null and String(shown.get_script().resource_path).ends_with("auction.gd"), "кнопка відкриває вікно аукціону")
		GameState.return_from_ui()
		for i in 30:
			await get_tree().process_frame
		_check(not world.has_screen() and world.visible, "«Назад» повертає у місто")
	var folk: Node = world.get_node_or_null("Townsfolk")
	_check(folk != null, "городяни є")
	if folk != null:
		await _go(Vector2(0, 74))
		var before: Array = []
		for c in folk._people:
			if c.kind == "walk" and c.shown:
				before.append(c.pos)
		for i in 120:
			await get_tree().process_frame
		var moved := 0
		var k := 0
		for c in folk._people:
			if c.kind == "walk" and c.shown and k < before.size():
				if c.pos.distance_to(before[k]) > 0.2:
					moved += 1
				k += 1
		_check(folk.shown_count() >= 8 and folk.shown_count() <= 18, "біля фонтана людей: %d" % folk.shown_count())
		_check(moved > 0, "перехожі ходять (%d)" % moved)
		await _go(Vector2(-102, 96))
		for i in 30:
			await get_tree().process_frame
		_check(folk.shown_count() == 0, "на фермі міських немає (%d)" % folk.shown_count())
	print("HALL: помилок ", fails)
	get_tree().quit(0 if fails == 0 else 1)

func _go(at: Vector2) -> void:
	var ground: float = world.streamer.height_at(at.x, at.y)
	world.player.global_position = Vector3(at.x, ground + 0.3, at.y)
	world.player.velocity = Vector3.ZERO
	var frames := 0
	while not world.streamer.is_area_ready(world.player.global_position, 1) and frames < 600:
		await get_tree().physics_frame
		frames += 1
	for i in 30:
		await get_tree().physics_frame
	await get_tree().process_frame

func _covers(id: String) -> Array:
	return world._covers.filter(func(c: Node3D) -> bool: return is_instance_valid(c) and String(c.name).begins_with("Cover_" + id))

func _all_visible(id: String) -> bool:
	return _covers(id).all(func(c: Node3D) -> bool: return c.visible)

## Чи пройде тіло героя відрізком без перешкод.
func _walk(from: Vector2, to: Vector2) -> bool:
	var ground: float = world.streamer.height_at(from.x, from.y)
	var xf := Transform3D(world.player.global_transform.basis, Vector3(from.x, ground + 0.12, from.y))
	return not world.player.test_move(xf, Vector3(to.x - from.x, 0.0, to.y - from.y))

func _talk_check(id: StringName, wanted: Array, also_any: Array) -> void:
	if not world._npcs.has(id):
		return
	world._talk(world._npcs[id])
	await get_tree().process_frame
	var texts: Array = []
	for b: Node in world._dialog.find_children("*", "Button", true, false):
		if (b as Button).is_visible_in_tree():
			texts.append((b as Button).text)
	print("HALL: ", id, " кнопки ", texts)
	for w: String in wanted:
		_check(texts.has(w) or also_any.any(func(a: String) -> bool: return texts.has(a)), "у %s є кнопка «%s»" % [id, w])
	world._dialog.visible = false

func _check_action(text: String) -> void:
	world._refresh_action()
	_check(world._action_button.visible and world._action_button.text == text, "кнопка дії «%s» (зараз «%s»)" % [text, world._action_button.text])

func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
	print("HALL: ", "OK " if ok else "FAIL ", what)
