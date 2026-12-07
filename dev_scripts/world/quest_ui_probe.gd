extends Node

## Журнал завдань і стеження без вікна: відкрити, побачити картки, стежити, відмовитись, закрити.

var _ok := 0
var _bad := 0

func check(cond: bool, text: String) -> void:
	if cond:
		_ok += 1
		print("QU: ок — ", text)
	else:
		_bad += 1
		print("QU: ПОМИЛКА — ", text)

func _buttons(node: Node, text: String, out: Array) -> void:
	if node is Button and (node as Button).text == text:
		out.append(node)
	for child in node.get_children():
		_buttons(child, text, out)

func _ready() -> void:
	GameState.quests = {}
	GameState.haven = {}
	GameState.inventory = []
	GameState.equipped_store = []
	GameState.equipment = {}
	GameState.hero_level = 3
	GameState.town_return_spot = Vector3.INF
	var world: Node = (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(world)
	for i in 30:
		await get_tree().process_frame
	QuestBook.accept("s1_arrival")
	QuestBook.accept("g_patrol")
	QuestBook.accept("mi_hay")
	await get_tree().process_frame
	world._open_journal()
	await get_tree().process_frame
	await get_tree().process_frame
	var journal: QuestJournal = world._journal
	check(journal != null and is_instance_valid(journal), "журнал відкрився")
	var cards := journal._list.get_child_count()
	check(cards >= 6, "у журналі є картки (%d елементів)" % cards)
	var follow: Array = []
	_buttons(journal, "Показати шлях", follow)
	check(follow.size() == 3, "три кнопки «Показати шлях» (%d)" % follow.size())
	if not follow.is_empty():
		(follow[follow.size() - 1] as Button).pressed.emit()
		await get_tree().process_frame
		await get_tree().process_frame
	var tracked := String(GameState.haven.get("tracked_quest", ""))
	check(tracked != "", "стежимо за «%s»" % tracked)
	var first: Dictionary = world._ordered_actives()[0]
	check(String(first.id) == tracked, "трекер ставить це завдання першим")
	var drop: Array = []
	_buttons(journal, "Відмовитись", drop)
	check(drop.size() == 3, "три кнопки «Відмовитись» (%d)" % drop.size())
	var count_before := QuestBook.active_count()
	if not drop.is_empty():
		(drop[0] as Button).pressed.emit()
		await get_tree().process_frame
		await get_tree().process_frame
		check(QuestBook.active_count() == count_before, "перше натискання лише питає підтвердження")
		var sure: Array = []
		_buttons(journal, "Точно відмовитись?", sure)
		check(sure.size() == 1, "кнопка перепитує")
		if not sure.is_empty():
			(sure[0] as Button).pressed.emit()
			await get_tree().process_frame
			await get_tree().process_frame
		check(QuestBook.active_count() == count_before - 1, "друге натискання відмовляє (%d -> %d)" % [count_before, QuestBook.active_count()])
	journal.close_journal()
	await get_tree().process_frame
	await get_tree().process_frame
	check(world._journal == null, "журнал закрито")
	print("QU: підсумок: ок ", _ok, ", помилок ", _bad)
	get_tree().quit(1 if _bad > 0 else 0)
