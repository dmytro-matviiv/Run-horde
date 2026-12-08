extends Node

## Ланцюжок завдань: з нуля проходимо все, що відкривається, і перевіряємо, що кожне
## завдання досяжне, а на старті доступне лише одне.

func _ready() -> void:
	SaveManager.create_character("Пробник", {})
	var npcs := WorldNpcs.all()
	var fails := 0
	var done := {}
	var steps := 0
	var first := _open(npcs)
	print("CHAIN: на старті доступно %d: %s" % [first.size(), ", ".join(PackedStringArray(first))])
	if first != ["s1_arrival"]:
		fails += 1
	var widest := 0
	while steps < 200:
		var open := _open(npcs)
		widest = maxi(widest, open.size())
		if open.is_empty():
			break
		var id: String = open[0]
		var quest := QuestBook.get_quest(id)
		if not npcs.has(quest.giver) or not npcs.has(QuestBook.turn_of(quest)):
			print("CHAIN: немає жителя для ", id)
			fails += 1
		if not QuestBook.accept(id):
			print("CHAIN: не вдалось узяти ", id)
			fails += 1
			break
		var entry: Dictionary = GameState.quests[id]
		for i in quest.objectives.size():
			entry.progress[i] = int(quest.objectives[i].count)
		QuestBook._check(id)
		var reward := QuestBook.complete(id, 0 if quest.has("choose") else -1)
		if reward.is_empty():
			print("CHAIN: не вдалось здати ", id)
			fails += 1
			break
		done[id] = true
		steps += 1
		var next := _open(npcs).filter(func(n: String) -> bool: return not open.has(n))
		if not next.is_empty():
			print("CHAIN: %-12s -> %s" % [id, ", ".join(PackedStringArray(next))])
	var missing := []
	for quest: Dictionary in QuestData.QUESTS:
		if not done.has(String(quest.id)):
			missing.append(String(quest.id))
	print("CHAIN: пройдено %d із %d, рівень %d, найбільше пропозицій водночас %d" % [done.size(), QuestData.QUESTS.size(), GameState.hero_level, widest])
	if not missing.is_empty():
		print("CHAIN: недосяжні: ", missing)
		fails += 1
	print("CHAIN: помилок %d" % fails)
	get_tree().quit()

## Доступні зараз завдання (без щоденного), по жителях.
func _open(npcs: Dictionary) -> Array:
	var result := []
	for id: StringName in npcs:
		for quest: Dictionary in QuestBook.available_all(id):
			if String(quest.id) != "daily":
				result.append(String(quest.id))
	result.sort()
	return result
