extends RefCounted
class_name QuestBook

## СТАН ЗАВДАНЬ: що взято, що виконано, що здано й що за це отримано. Самі завдання (дані) —
## QuestData; речі й події у світі — QuestWorld.
##
## Стан у GameState.quests: id -> {"state": "active"|"ready"|"done", "progress": [число на кожну ціль]}.
## "ready" — усе виконано, лишилось здати тому, хто має прийняти (turn, інакше — хто дав).
##
## ДОРУЧЕННЯ ДНЯ. Коли навчання позаду, Старійшина щодня має нове доручення (QuestData.DAILY_POOL,
## по колу) — за нього дають геми. Його id завжди "daily"; наступного дня воно оновлюється саме.
## ТИЖНЕВЕ ДОРУЧЕННЯ. Те саме, але в Сотника й на тиждень (QuestData.WEEKLY_POOL), id "weekly".

## Скільки завдань можна тримати одночасно.
const MAX_ACTIVE := 12
## Старі id збережень: якщо в старій грі це здано — нове завдання теж вважається зданим.
const LEGACY := {"s1_arrival": "welcome", "s5_boar": "path"}

static var _index := {}

## Сьогоднішній день (номер) — щоб знати, коли доручення застаріло.
static func today() -> int:
	return int(Time.get_unix_time_from_system() / 86400.0)

## Доручення дня як звичайний квест.
static func daily() -> Dictionary:
	var pick: Dictionary = QuestData.DAILY_POOL[today() % QuestData.DAILY_POOL.size()]
	return {"id": "daily", "giver": &"elder", "after": QuestData.DAILY_AFTER, "title": pick.title, "text": pick.text,
		"wait": "Загляни завтра — вправа нова.", "done_text": "Добра робота. Завтра приходь знову — справи в Прихистку не закінчуються.",
		"objectives": [pick.objective], "gold": pick.reward, "gems": pick.gems, "xp": 120, "lv": 3, "zone": "town"}

## Поточний тиждень (номер; тиждень починається в понеділок) — для тижневого доручення.
static func week() -> int:
	return int((Time.get_unix_time_from_system() / 86400.0 + 3.0) / 7.0)

## Тижневе доручення Сотника як звичайний квест. Його id завжди "weekly".
static func weekly() -> Dictionary:
	var pick: Dictionary = QuestData.WEEKLY_POOL[week() % QuestData.WEEKLY_POOL.size()]
	var quest := {"id": "weekly", "giver": &"captain", "after": QuestData.DAILY_AFTER, "title": pick.title, "text": pick.text,
		"wait": "Тиждень ще не скінчився — повертайся, коли впораєшся.", "done_text": pick.done,
		"objectives": [pick.objective], "gold": pick.reward, "gems": pick.gems, "xp": 500,
		"lv": clampi(GameState.max_dungeon_level + 1, 3, 15), "zone": "town"}
	for key: String in ["random", "jewel"]:
		if pick.has(key):
			quest[key] = pick[key]
	return quest

## Усі квести: постійні, сьогоднішнє й тижневе доручення. Учорашнє доручення (взяте чи здане)
## і торішнього тижня тут же забувається.
static func all_quests() -> Array:
	var entry: Dictionary = GameState.quests.get("daily", {})
	if not entry.is_empty() and int(entry.get("day", -1)) != today():
		GameState.quests.erase("daily")
	var weekly_entry: Dictionary = GameState.quests.get("weekly", {})
	if not weekly_entry.is_empty() and int(weekly_entry.get("week", -1)) != week():
		GameState.quests.erase("weekly")
	var result: Array = StoryChapters.QUESTS.duplicate()
	result.append_array(QuestData.QUESTS)
	result.append(daily())
	result.append(weekly())
	return result

static func get_quest(id: String) -> Dictionary:
	if id == "daily":
		return daily()
	if id == "weekly":
		return weekly()
	if _index.is_empty():
		for quest: Dictionary in StoryChapters.QUESTS + QuestData.QUESTS:
			_index[String(quest.id)] = quest
	return _index.get(id, {})

static func state_of(id: String) -> String:
	var entry: Dictionary = GameState.quests.get(id, {})
	return String(entry.get("state", ""))

static func is_done(id: String) -> bool:
	if state_of(id) == "done":
		return true
	return LEGACY.has(id) and state_of(String(LEGACY[id])) == "done"

## Кому здавати це завдання.
static func turn_of(quest: Dictionary) -> StringName:
	return StringName(quest.get("turn", quest.giver))

## Можна взяти: ще не брали, герой уже виріс до нього й попередні здано.
static func is_available(quest: Dictionary) -> bool:
	if state_of(quest.id) != "" or is_done(String(quest.id)):
		return false
	if GameState.hero_level < int(quest.get("min", 0)):
		return false
	var after: Variant = quest.get("after", "")
	if after is Array:
		for id: Variant in after:
			if not is_done(String(id)):
				return false
		return true
	return String(after) == "" or is_done(String(after))

## Що має сказати цей NPC: квест на здачу, далі нові квести, або нічого.
static func ready_for(npc: StringName) -> Dictionary:
	for quest: Dictionary in all_quests():
		if turn_of(quest) == npc and state_of(quest.id) == "ready":
			return quest
	return {}

static func available_all(npc: StringName) -> Array:
	var result := []
	for quest: Dictionary in all_quests():
		if quest.giver == npc and is_available(quest):
			result.append(quest)
	return result

static func available_for(npc: StringName) -> Dictionary:
	var list := available_all(npc)
	return list[0] if not list.is_empty() else {}

## Взяті, але ще не виконані квести, які цей житель має прийняти (щоб нагадав, що лишилось).
static func pending_for(npc: StringName) -> Array:
	var result := []
	for quest: Dictionary in all_quests():
		if turn_of(quest) == npc and state_of(quest.id) == "active":
			result.append(quest)
	return result

static func active_quests() -> Array:
	var result := []
	for quest: Dictionary in all_quests():
		if state_of(quest.id) in ["active", "ready"]:
			result.append(quest)
	return result

static func active_count() -> int:
	return active_quests().size()

static func accept(id: String) -> bool:
	var quest := get_quest(id)
	# Розділ сюжету береться навіть із повним журналом.
	if quest.is_empty() or (active_count() >= MAX_ACTIVE and not quest.get("story", false)):
		return false
	var progress := []
	for objective: Dictionary in quest.objectives:
		progress.append(0)
	GameState.quests[id] = {"state": "active", "progress": progress, "day": today(), "week": week()}
	_sync_state_objectives(quest)
	_check(id)
	GameState.quests_changed.emit()
	SaveManager.save_game()
	return true

## Відмовитись від завдання: прогрес пропадає, його можна взяти знову в того, хто давав.
static func abandon(id: String) -> void:
	if state_of(id) in ["active", "ready"]:
		GameState.quests.erase(id)
		GameState.quests_changed.emit()
		SaveManager.save_game()

## Здати квест. choice — яку з пропонованих речей обрав гравець (-1, якщо вибору немає).
## Повертає, що отримано: {"gold", "gems", "xp", "levels", "boon", "items": [назви], "item_list": [речі]}.
static func complete(id: String, choice: int = -1) -> Dictionary:
	if state_of(id) != "ready":
		return {}
	var quest := get_quest(id)
	var options: Array = quest.get("choose", [])
	if not options.is_empty() and (choice < 0 or choice >= options.size()):
		return {}
	GameState.quests[id]["state"] = "done"
	var result := {"gold": int(quest.get("gold", 0)), "gems": int(quest.get("gems", 0)), "boon": String(quest.get("boon", "")),
		"xp": xp_of(quest)}
	GameState.add_gold(result.gold)
	if result.gems > 0:
		GameState.add_gems(result.gems)
	if result.boon != "":
		Boons.grant(result.boon)
	var brews: Dictionary = quest.get("potions", {})
	for potion: String in brews:
		Potions.add(potion, int(brews[potion]))
	# Речі — у торбу (вдягаються в спорядженні).
	var made: Array = []
	for entry: Array in quest.get("items", []):
		made.append(ItemDb.roll(String(entry[0]), String(entry[1]), ItemDb.item_level()))
	if not options.is_empty():
		var picked: Array = options[choice]
		made.append(ItemDb.roll(String(picked[0]), String(picked[1]), ItemDb.item_level()))
	if quest.has("random"):
		made.append(LootTable.roll_reward(maxi(int(quest.get("lv", 1)) - 1, 0), String(quest.random)))
	if quest.has("jewel"):
		made.append(LootTable.roll_jewel(maxi(int(quest.get("lv", 1)) - 1, 0), String(quest.jewel)))
	var titles := []
	for item: Dictionary in made:
		ItemDb.give(item)
		titles.append(ItemDb.title_of(item))
	result["items"] = titles
	result["item_list"] = made
	result["levels"] = GameState.add_hero_xp(int(result.xp))
	# Розділ сюжету відкриває спогад (його показує місто після нагороди).
	if quest.has("memory"):
		StoryMemories.unlock(String(quest.memory))
		result["memory"] = String(quest.memory)
	GameState.quests_changed.emit()
	SaveManager.save_game()
	return result

## Досвід за завдання: або заданий у даних, або з нагороди.
static func xp_of(quest: Dictionary) -> int:
	if quest.has("xp"):
		return int(quest.xp)
	return 60 + int(quest.get("gold", 0)) / 2 + int(quest.get("gems", 0)) * 10

## Рядок нагороди для напису: "+200 золота, +5 гемів, +120 досвіду".
static func reward_text(quest: Dictionary) -> String:
	var parts := PackedStringArray()
	if int(quest.get("gold", 0)) > 0:
		parts.append(Loc.t("+%d золота") % int(quest.gold))
	if int(quest.get("gems", 0)) > 0:
		parts.append("+%d %s" % [int(quest.gems), UiTheme.plural(int(quest.gems), "гем", "геми", "гемів")])
	parts.append(Loc.t("+%d досвіду") % xp_of(quest))
	for entry: Array in quest.get("items", []):
		parts.append(Loc.t(String(ItemDb.BASES.get(entry[0], {}).get("title", "річ"))))
	if quest.has("choose"):
		parts.append(Loc.t("річ на вибір"))
	if quest.has("random"):
		parts.append(Loc.t("випадкова річ"))
	if quest.has("jewel"):
		parts.append(Loc.t("прикраса"))
	var brews: Dictionary = quest.get("potions", {})
	for potion: String in brews:
		parts.append("%s ×%d" % [Potions.title(potion), int(brews[potion])])
	return ", ".join(parts)

## Для вікна нагороди: що саме дадуть. fixed — завжди, choose — на вибір (іконки).
static func reward_entries(quest: Dictionary) -> Dictionary:
	var fixed := []
	if int(quest.get("gold", 0)) > 0:
		fixed.append({"kind": "gold", "amount": int(quest.gold)})
	if int(quest.get("gems", 0)) > 0:
		fixed.append({"kind": "gems", "amount": int(quest.gems)})
	fixed.append({"kind": "xp", "amount": xp_of(quest)})
	for entry: Array in quest.get("items", []):
		fixed.append({"kind": "item", "base": String(entry[0]), "rarity": String(entry[1])})
	if quest.has("random"):
		fixed.append({"kind": "random", "rarity": String(quest.random)})
	if quest.has("jewel"):
		fixed.append({"kind": "jewel", "rarity": String(quest.jewel)})
	if String(quest.get("boon", "")) != "":
		fixed.append({"kind": "boon", "id": String(quest.boon)})
	var brews: Dictionary = quest.get("potions", {})
	for potion: String in brews:
		fixed.append({"kind": "potion", "id": potion, "amount": int(brews[potion])})
	var choose := []
	for entry: Array in quest.get("choose", []):
		choose.append({"kind": "item", "base": String(entry[0]), "rarity": String(entry[1])})
	return {"fixed": fixed, "choose": choose}

## Подія гри: поговорив, зібрав, дійшов, пройшов рівень, випив зілля… Не вбивства у світі (report_kill).
static func report(kind: String, amount: int = 1, target: StringName = &"", pos: Vector3 = Vector3.INF) -> void:
	var changed := false
	var finished := false
	for quest: Dictionary in all_quests():
		if state_of(quest.id) != "active":
			continue
		var touched := false
		# Розділи сюжету — суворо по черзі: рахується лише поточна ціль.
		var only := current_objective(quest) if quest.get("story", false) else -1
		for i in quest.objectives.size():
			var objective: Dictionary = quest.objectives[i]
			if String(objective.kind) != kind or (only >= 0 and i != only):
				continue
			# Вбивства у світі йдуть через report_kill; тут — лише ті, що зараховуються за данж.
			if kind == "kill" and not bool(objective.get("dungeon", false)):
				continue
			if objective.has("target") and kind != "kill" and StringName(objective.target) != target:
				continue
			if pos != Vector3.INF and objective.has("at") and objective.has("radius"):
				var at: Vector2 = objective.at
				if Vector2(pos.x - at.x, pos.z - at.y).length() > float(objective.radius):
					continue
			if _advance(quest, i, amount):
				touched = true
		if touched:
			changed = true
			finished = _check(String(quest.id)) or finished
	_after(changed, finished, kind != "kill")

## Вбивство у світі: рахує «перемогти» (за id ворога й місцем) і «здобути» (річ із ворога за шансом).
static func report_kill(mob_id: String, pos: Vector3) -> void:
	var changed := false
	var finished := false
	for quest: Dictionary in all_quests():
		if state_of(quest.id) != "active":
			continue
		var touched := false
		for i in quest.objectives.size():
			var objective: Dictionary = quest.objectives[i]
			var kind := String(objective.kind)
			if kind == "kill" and not bool(objective.get("dungeon", false)):
				var targets: Array = objective.get("targets", [])
				if not targets.is_empty() and not targets.has(mob_id):
					continue
				if _near(objective, pos) and _advance(quest, i, 1):
					touched = true
			elif kind == "collect":
				var from: Array = objective.get("from", [])
				if from.has(mob_id) and _near(objective, pos, 90.0) and randf() < float(objective.get("chance", 0.7)) \
						and _advance(quest, i, 1):
					touched = true
		if touched:
			changed = true
			finished = _check(String(quest.id)) or finished
	_after(changed, finished, false)

static func _near(objective: Dictionary, pos: Vector3, default_radius: float = INF) -> bool:
	if not objective.has("at"):
		return true
	var radius := float(objective.get("radius", default_radius))
	if radius == INF:
		return true
	var at: Vector2 = objective.at
	return Vector2(pos.x - at.x, pos.z - at.y).length() <= radius

## Прогрес однієї цілі. Повертає true, якщо щось змінилось.
## Завданню додали ціль, а в збереженні масив коротший — доповнюємо.
static func _progress(quest: Dictionary) -> Array:
	var progress: Array = GameState.quests[quest.id].progress
	while progress.size() < quest.objectives.size():
		progress.append(0)
	return progress

static func _advance(quest: Dictionary, index: int, amount: int) -> bool:
	var progress := _progress(quest)
	var objective: Dictionary = quest.objectives[index]
	var before: int = progress[index]
	progress[index] = mini(before + amount, int(objective.count))
	if progress[index] == before:
		return false
	var label: String = String(objective.get("item", objective.get("label", "")))
	var need := int(objective.count)
	if need > 1 or objective.has("item"):
		GameState.quest_message.emit("%s: %d/%d" % [Loc.t(label), progress[index], need], progress[index] >= need)
	elif progress[index] >= need:
		GameState.quest_message.emit(Loc.t(String(objective.get("label", ""))), true)
	return true

static func _after(changed: bool, finished: bool, save: bool) -> void:
	if not changed:
		return
	GameState.quests_changed.emit()
	# Вороги падають десятками — сейв щоразу смикав би телефон; прогрес «перемогти»
	# збережеться з найближчим сейвом. Завершення завдання зберігаємо одразу.
	if save or finished:
		SaveManager.save_game()

static func objective_progress(id: String, index: int) -> int:
	var entry: Dictionary = GameState.quests.get(id, {})
	var progress: Array = entry.get("progress", [])
	return int(progress[index]) if index < progress.size() else 0

## Перша невиконана ціль: цілі йдуть по черзі (-1 — усі виконано).
static func current_objective(quest: Dictionary) -> int:
	for i in quest.objectives.size():
		if not objective_done(quest, i):
			return i
	return -1

## Чи виконана ціль (для підказок і міток).
static func objective_done(quest: Dictionary, index: int) -> bool:
	return objective_progress(String(quest.id), index) >= int(quest.objectives[index].count)

## Загублені скрині, які герой уже знайшов (їхні id).
static func found_caches() -> Array:
	if not GameState.haven.has("caches"):
		GameState.haven["caches"] = []
	return GameState.haven["caches"]

## Цілі, що залежать від стану, а не від події: «мати вдягнутими N речей».
static func _sync_state_objectives(quest: Dictionary) -> void:
	var progress := _progress(quest)
	for i in quest.objectives.size():
		var objective: Dictionary = quest.objectives[i]
		match String(objective.kind):
			"wear":
				progress[i] = mini(worn_count(), int(objective.count))
			"chest":
				progress[i] = mini(found_caches().size(), int(objective.count))

## Скільки частин броні зараз вдягнено (шолом, груди, штани, чоботи).
static func worn_count() -> int:
	var count := 0
	for slot: String in ["helmet", "chest", "legs", "boots"]:
		if GameState.equipment.has(slot):
			count += 1
	return count

## Оновити «мати вдягнутими» після зміни спорядження.
static func refresh_worn() -> void:
	var changed := false
	var finished := false
	for quest: Dictionary in active_quests():
		if state_of(quest.id) != "active":
			continue
		var progress: Array = GameState.quests[quest.id].progress
		for i in quest.objectives.size():
			if String(quest.objectives[i].kind) == "wear":
				var value := mini(worn_count(), int(quest.objectives[i].count))
				if value != int(progress[i]):
					progress[i] = value
					changed = true
					if value >= int(quest.objectives[i].count):
						GameState.quest_message.emit(Loc.t(String(quest.objectives[i].label)), true)
		if changed:
			finished = _check(String(quest.id)) or finished
	_after(changed, finished, true)

## Усе виконано? Тоді квест чекає здачі. Повертає true, якщо щойно став "ready".
static func _check(id: String) -> bool:
	var quest := get_quest(id)
	var entry: Dictionary = GameState.quests[id]
	if String(entry.get("state", "")) != "active":
		return false
	var progress := _progress(quest)
	for i in quest.objectives.size():
		if int(progress[i]) < int(quest.objectives[i].count):
			return false
	entry["state"] = "ready"
	GameState.quest_message.emit(Loc.t("Завдання виконано: %s") % Loc.t(quest.title), true)
	return true
