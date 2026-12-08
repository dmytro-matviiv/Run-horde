extends Node

## Перевірка даних завдань без сцени світу: у кого вони, чи існують нагороди й іконки,
## вороги, речі у світі й супровід. Без вікна: godot --headless res://dev_scripts/world/quest_static_probe.tscn

var _problems := 0

func _fail(text: String) -> void:
	_problems += 1
	print("QS: ПОМИЛКА ", text)

func _ready() -> void:
	var ids := {}
	var quests: Array = QuestData.QUESTS
	print("QS: завдань ", quests.size())
	for quest: Dictionary in quests:
		var id := String(quest.id)
		if ids.has(id):
			_fail("повторний id " + id)
		ids[id] = true
	var role_ids := HavenNpc.ROLES.keys()
	var spawn_ids := {}
	for quest: Dictionary in quests:
		for spec: Dictionary in quest.get("spawns", []):
			spawn_ids[String(spec.id)] = true
	for quest: Dictionary in quests:
		var id := String(quest.id)
		for field in ["giver", "title", "text", "wait", "done_text", "objectives"]:
			if not quest.has(field):
				_fail("%s: немає поля %s" % [id, field])
		if not role_ids.has(quest.giver):
			_fail("%s: дає невідомий житель %s" % [id, quest.giver])
		if quest.has("turn") and not role_ids.has(quest.turn):
			_fail("%s: здавати невідомому жителю %s" % [id, quest.turn])
		var after: Variant = quest.get("after", "")
		var afters: Array = after if after is Array else [after]
		for dependency: Variant in afters:
			if String(dependency) != "" and not ids.has(String(dependency)):
				_fail("%s: after %s не існує" % [id, dependency])
		if (quest.objectives as Array).is_empty():
			_fail("%s: немає цілей" % id)
		for objective: Dictionary in quest.objectives:
			_check_objective(id, objective, spawn_ids)
		_check_rewards(id, quest)
	for escort_id: String in QuestData.ESCORTS:
		var spec: Dictionary = QuestData.ESCORTS[escort_id]
		if spec.has("animal") and not ResourceLoader.exists(String(spec.animal)):
			_fail("супровід %s: немає моделі %s" % [escort_id, spec.animal])
		if spec.has("look") and not WorldNpcs.all().has(spec.look):
			_fail("супровід %s: немає жителя %s" % [escort_id, spec.look])
		if spec.to is StringName and not WorldNpcs.all().has(spec.to):
			_fail("супровід %s: мета %s — невідомий житель" % [escort_id, spec.to])
		for wave: Array in spec.get("waves", []):
			for entry: Array in wave[1]:
				if WorldMobs.definition(String(entry[0])).is_empty():
					_fail("супровід %s: невідомий ворог %s" % [escort_id, entry[0]])
	# жителі
	var npcs := WorldNpcs.all()
	for id: StringName in role_ids:
		if not npcs.has(id):
			print("QS: житель без місця у світі (лише Прихисток?) ", id)
	for id: StringName in npcs:
		var look: StringName = npcs[id].look
		if not ResourceLoader.exists(WorldNpcs.NPC_DIR + String(look) + ".scn"):
			_fail("житель %s: немає сцени %s" % [id, look])
		if look != id:
			print("QS: житель ", id, " стоїть зі збірним виглядом ", look)
		if not HavenNpc.ROLES.has(id):
			_fail("житель %s без ролі" % id)
	# вигляд речей у світі
	for kind: String in QuestWorld.NODE_KINDS:
		var spec: Dictionary = QuestWorld.NODE_KINDS[kind]
		var path := String(spec.get("mesh", spec.get("scene", "")))
		if not ResourceLoader.exists(path):
			_fail("річ %s: немає %s" % [kind, path])
	print("QS: готово, помилок ", _problems)
	get_tree().quit(1 if _problems > 0 else 0)

func _check_objective(id: String, objective: Dictionary, spawn_ids: Dictionary) -> void:
	var kind := String(objective.get("kind", ""))
	if not kind in ["talk", "kill", "collect", "gather", "use", "reach", "escort", "wear", "clear", "potion", "loot", "equip", "chest", "boss", "find", "slot"]:
		_fail("%s: невідомий вид цілі %s" % [id, kind])
	if not objective.has("count"):
		_fail("%s: у цілі %s немає count" % [id, kind])
	if not objective.has("label"):
		_fail("%s: у цілі %s немає label" % [id, kind])
	match kind:
		"talk":
			if not WorldNpcs.all().has(objective.target) and not HavenNpc.ROLES.has(objective.target):
				_fail("%s: розмова з невідомим %s" % [id, objective.target])
		"kill":
			if not bool(objective.get("dungeon", false)):
				if not objective.has("at"):
					print("QS: ", id, " — вбивство без місця (рахується скрізь)")
				for target: String in objective.get("targets", []):
					if not spawn_ids.has(target) and WorldMobs.definition(target).is_empty():
						_fail("%s: невідомий ворог %s" % [id, target])
		"collect":
			for source: String in objective.get("from", []):
				if WorldMobs.definition(source).is_empty():
					_fail("%s: збір із невідомого ворога %s" % [id, source])
			if not objective.has("item"):
				_fail("%s: у збору немає назви речі" % id)
		"gather", "use":
			var node := String(objective.get("node", ""))
			if not QuestWorld.NODE_KINDS.has(node):
				_fail("%s: невідомий вид речі %s" % [id, node])
			if not objective.has("at") and not objective.has("points"):
				_fail("%s: у %s немає місця" % [id, kind])
			else:
				var points: Array = QuestData.node_points(id, 0, objective)
				if points.size() < int(objective.count):
					_fail("%s: точок %d менше, ніж треба (%d)" % [id, points.size(), objective.count])
		"reach":
			if not objective.has("at"):
				_fail("%s: reach без місця" % id)
		"escort":
			if not QuestData.ESCORTS.has(String(objective.get("target", ""))):
				_fail("%s: невідомий супровід %s" % [id, objective.get("target", "")])
			if not objective.has("at"):
				_fail("%s: escort без місця" % id)

func _check_rewards(id: String, quest: Dictionary) -> void:
	for entry: Array in quest.get("items", []):
		_check_item(id, entry)
	var options: Array = quest.get("choose", [])
	for entry: Array in options:
		_check_item(id, entry)
	if not options.is_empty() and options.size() < 2:
		_fail("%s: вибір із однієї речі" % id)
	if quest.has("random") and not ItemDb.RARITIES.has(String(quest.random)):
		_fail("%s: невідома рідкість %s" % [id, quest.random])
	if String(quest.get("boon", "")) != "" and not Boons.BOONS.has(String(quest.boon)):
		_fail("%s: невідомий бонус %s" % [id, quest.boon])
	var rewards := QuestBook.reward_entries(quest)
	for entry: Dictionary in (rewards.fixed as Array) + (rewards.choose as Array):
		if entry.kind == "item":
			var icon := ItemDb.icon_of({"base": entry.base, "rarity": entry.rarity})
			if icon == null:
				_fail("%s: немає іконки для %s" % [id, entry.base])

func _check_item(id: String, entry: Array) -> void:
	var base := String(entry[0])
	if not ItemDb.BASES.has(base):
		_fail("%s: невідома річ %s" % [id, base])
		return
	if not ItemDb.RARITIES.has(String(entry[1])):
		_fail("%s: невідома рідкість %s" % [id, entry[1]])
	var own := ArtSlots.kit_icon("item_" + base)
	if own == null:
		print("QS: ", id, " — для ", base, " немає власної іконки (буде запасна)")
