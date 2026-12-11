extends Node

## ДОСЯГНЕННЯ — спільні для всіх персонажів (лежать у списку персонажів, як
## геми). Лічильники (вороги, боси, перекати, зілля, покращення) рахуються за
## подіями, решта читається з прогресу персонажа: раз на секунду звіряємось і
## про здобуте показуємо табличку зі звуком. Здобуте раніше (до появи
## досягнень чи на іншому персонажі) зараховується тихо.

const LIST: Array[Dictionary] = [
	{"id": "first_blood", "stat": "kills", "goal": 1, "title": "Перша кров", "text": "Переможи першого ворога."},
	{"id": "hunter", "stat": "kills", "goal": 250, "title": "Мисливець на нечисть", "text": "Переможи 250 ворогів."},
	{"id": "horde_bane", "stat": "kills", "goal": 2500, "title": "Гроза орди", "text": "Переможи 2500 ворогів."},
	{"id": "boss_first", "stat": "bosses", "goal": 1, "title": "Переможець боса", "text": "Переможи боса."},
	{"id": "boss_veteran", "stat": "bosses", "goal": 20, "title": "Легенда підземель", "text": "Переможи 20 босів."},
	{"id": "dodger", "stat": "dodges", "goal": 30, "title": "Невловимий", "text": "Зроби 30 вдалих перекатів."},
	{"id": "dungeon_1", "stat": "dungeons", "goal": 1, "title": "Перший крок", "text": "Пройди перше підземелля."},
	{"id": "dungeon_7", "stat": "dungeons", "goal": 7, "title": "Пів шляху", "text": "Пройди 7 підземель."},
	{"id": "dungeon_14", "stat": "dungeons", "goal": 14, "title": "Володар рун", "text": "Пройди всі 14 підземель."},
	{"id": "level_10", "stat": "level", "goal": 10, "title": "Бувалий", "text": "Досягни 10-го рівня."},
	{"id": "level_30", "stat": "level", "goal": 30, "title": "Вершина майстерності", "text": "Досягни 30-го рівня."},
	{"id": "talents_10", "stat": "talents", "goal": 10, "title": "Мудрість предків", "text": "Вклади 10 очок у таланти."},
	{"id": "quest_1", "stat": "quests", "goal": 1, "title": "Помічник", "text": "Виконай перше завдання."},
	{"id": "quest_20", "stat": "quests", "goal": 20, "title": "Друг містян", "text": "Виконай 20 завдань."},
	{"id": "quest_50", "stat": "quests", "goal": 50, "title": "Герой Прихистку", "text": "Виконай 50 завдань."},
	{"id": "rare_item", "stat": "rare", "goal": 1, "title": "Гарна знахідка", "text": "Здобудь рідкісну річ."},
	{"id": "epic_item", "stat": "epic", "goal": 1, "title": "Пурпурове сяйво", "text": "Здобудь епічну річ."},
	{"id": "legendary_item", "stat": "legendary", "goal": 1, "title": "Справжня легенда", "text": "Здобудь легендарну річ."},
	{"id": "full_gear", "stat": "slots", "goal": 8, "title": "Озброєний до зубів", "text": "Вдягни речі в усі вісім комірок."},
	{"id": "smith", "stat": "upgrades", "goal": 10, "title": "Учень коваля", "text": "Покращ речі в коваля 10 разів."},
	{"id": "rich", "stat": "gold", "goal": 10000, "title": "Повна скарбничка", "text": "Назбирай 10 000 золота."},
	{"id": "potions", "stat": "potions", "goal": 25, "title": "Алхімік", "text": "Випий 25 зілля."},
]

const CHECK_SEC := 1.0
const TOAST_SEC := 2.8

var _wait := 0.0
var _character := ""
var _queue: Array[Dictionary] = []
var _toast: CanvasLayer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	sync(true)

func _process(delta: float) -> void:
	_wait += delta
	if _wait >= CHECK_SEC:
		_wait = 0.0
		sync(SaveManager.active_id() != _character)

## Подія гри: +amount до лічильника.
func count(stat: String, amount: int = 1) -> void:
	GameState.stats[stat] = value(stat) + amount
	_check(false)

func value(stat: String) -> int:
	return int(GameState.stats.get(stat, 0))

func is_done(id: String) -> bool:
	return GameState.achievements.has(id)

func done_count() -> int:
	var total := 0
	for entry: Dictionary in LIST:
		if is_done(entry.id):
			total += 1
	return total

## Те, що видно з прогресу персонажа. silent — без табличок.
func sync(silent: bool) -> void:
	_character = SaveManager.active_id()
	if _character == "":
		return
	_raise("dungeons", GameState.max_dungeon_level)
	_raise("level", GameState.hero_level)
	_raise("talents", TalentTree.points_spent())
	var done := 0
	for id: String in GameState.quests:
		if String((GameState.quests[id] as Dictionary).get("state", "")) == "done":
			done += 1
	_raise("quests", done)
	_raise("gold", GameState.gold)
	_raise("slots", GameState.equipment.size())
	for items: Array in [GameState.inventory, GameState.equipped_store, GameState.stash]:
		for item: Dictionary in items:
			var rarity := String(item.get("rarity", ""))
			if rarity in ["rare", "epic", "legendary"]:
				_raise(rarity, 1)
	_check(silent)

func _raise(stat: String, now: int) -> void:
	if now > value(stat):
		GameState.stats[stat] = now

func _check(silent: bool) -> void:
	var fresh := false
	for entry: Dictionary in LIST:
		if is_done(entry.id) or value(entry.stat) < int(entry.goal):
			continue
		GameState.achievements[entry.id] = int(Time.get_unix_time_from_system())
		fresh = true
		if not silent:
			_queue.append(entry)
	if fresh:
		SaveManager.save_game()
		_show_next()

## Табличка згори: по одній, одна за одною.
func _show_next() -> void:
	if _toast != null or _queue.is_empty():
		return
	var entry: Dictionary = _queue.pop_front()
	_toast = CanvasLayer.new()
	_toast.layer = 110
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.hud_box())
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_top = 96.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE   # табличка не ловить дотики
	panel.add_child(column)
	var head := Label.new()
	UiTheme.hud_text(head, 14, UiTheme.TEXT_DIM)
	head.text = "Досягнення здобуто"
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(head)
	var title := Label.new()
	UiTheme.hud_text(title, 22, UiTheme.GOLD)
	title.text = String(entry.title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	add_child(_toast)
	AudioManager.play(&"quest_complete")
	panel.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(panel, "modulate:a", 1.0, 0.25)
	tween.tween_interval(TOAST_SEC)
	tween.tween_property(panel, "modulate:a", 0.0, 0.4)
	tween.tween_callback(func() -> void:
		_toast.queue_free()
		_toast = null
		_show_next())
