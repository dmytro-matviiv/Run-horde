extends RefCounted
class_name Boons

## ПІДГОТОВКА ДО ПОХОДУ. Те, заради чого варто збирати ресурси в
## Прихистку: кожен ресурс перетворюється на перевагу в данжі.
##
##   meal   — вечеря біля багаття в таборі (дерево): більше здоров'я
##            в наступному поході;
##   sharp  — гостріння зброї на точилі Коваля (камінь): більше шкоди
##            в наступному поході;
##   potion — казан Мудреця варить зілля зцілення (Potions) у торбу.
##
## Кожну перевагу відкриває свій квест (quest): нарубав дров — багаття
## знову горить і біля нього можна вечеряти, і так далі.
##
## Запас лежить у GameState.haven["boons"]: id -> кількість.

const BOONS := {
	"meal": {"title": "Вечеря в «Золотому Кабані»", "verb": "Повечеряти", "quest": "tavern",
		"cost": {"gold": 60}, "limit": 1, "short": "Вечеря",
		"effect": "+20% здоров'я в наступному поході",
		"done": "Ситна вечеря! У наступному поході — на 20% більше здоров'я.",
		"full": "Ти вже ситий — вечеря чекає наступного походу."},
	"sharp": {"title": "Гостре лезо", "verb": "Нагострити", "quest": "temper",
		"cost": {"gold": 90}, "limit": 1, "short": "Гостре лезо",
		"effect": "+15% шкоди в наступному поході",
		"done": "Зброя гостра як бритва! У наступному поході — на 15% більше шкоди.",
		"full": "Зброя вже нагострена — гостріша не стане."},
	"potion": {"title": "Зілля зцілення", "verb": "Зварити зілля", "quest": "elixir",
		"cost": {"gold": 20}, "limit": 20, "short": "Зілля",
		"effect": "казан варить зілля зцілення в торбу",
		"done": "Зілля готове — воно в торбі.",
		"full": "Більше такого зілля в торбу не влізе."},
}

const RESOURCE_TITLES := {"gold": "Золото", "wood": "Дерево", "stone": "Камінь", "herb": "Трави"}

const MEAL_HP_FACTOR := 1.2
const SHARP_DAMAGE_FACTOR := 1.15
## Квестова нагорода «зілля» — стільки штук у торбу.
const POTION_GIFT := 3

static func _store() -> Dictionary:
	if not GameState.haven.has("boons"):
		GameState.haven["boons"] = {}
	return GameState.haven["boons"]

static func count(id: String) -> int:
	if id == "potion":
		return Potions.count(_potion_id())
	return int(_store().get(id, 0))

## Яке зілля варить казан: зцілення найкращого доступного ярусу.
static func _potion_id() -> String:
	return Potions.make_id("heal", Potions.best_tier())

static func cost_of(id: String) -> Dictionary:
	if id == "potion":
		return {"gold": int(round(Potions.price(_potion_id()) * 0.8))}
	return BOONS[id].cost

static func is_unlocked(id: String) -> bool:
	return QuestBook.state_of(String(BOONS[id].quest)) == "done"

## "Дерево ×2" — ціна для напису на кнопці.
static func cost_text(id: String) -> String:
	var parts := PackedStringArray()
	var cost := cost_of(id)
	for resource: String in cost:
		parts.append("%s ×%d" % [Loc.t(RESOURCE_TITLES.get(resource, resource)), int(cost[resource])])
	return ", ".join(parts)

## Чому зараз не можна: порожній рядок — можна.
static func problem(id: String) -> String:
	var boon: Dictionary = BOONS[id]
	if count(id) >= int(boon.limit):
		return String(boon.full)
	var cost := cost_of(id)
	for resource: String in cost:
		var have := GameState.gold if resource == "gold" else int(GameState.resources.get(resource, 0))
		if have < int(cost[resource]):
			return Loc.t("Потрібно: %s (у тебе %d)") % [cost_text(id), have]
	return ""

## Зробити перевагу за ресурси. Повертає false, якщо не вийшло.
static func craft(id: String) -> bool:
	if problem(id) != "":
		return false
	var cost := cost_of(id)
	for resource: String in cost:
		if resource == "gold":
			GameState.gold -= int(cost[resource])
		else:
			GameState.resources[resource] = int(GameState.resources.get(resource, 0)) - int(cost[resource])
	grant(id, 1)
	return true

## Подарувати (нагорода квесту) — у межах того, що можна нести.
static func grant(id: String, amount: int = POTION_GIFT) -> void:
	if id == "potion":
		Potions.add(_potion_id(), amount)
		return
	_store()[id] = mini(count(id) + amount, int(BOONS[id].limit))
	GameState.quests_changed.emit()
	SaveManager.save_game()

## Що герой бере з собою: для рядка в кутку екрана.
static func summary() -> String:
	var parts := PackedStringArray()
	for id: String in BOONS:
		var have := count(id) if id != "potion" else 0
		if have > 0:
			parts.append(Loc.t(String(BOONS[id].short)) + (" ×%d" % have if int(BOONS[id].limit) > 1 else ""))
	return ", ".join(parts)

## Початок походу в данж: вечеря й гостріння спрацьовують і витрачаються. Повертає рядки для повідомлення гравцеві.
static func begin_run(player: Node) -> PackedStringArray:
	var notes := PackedStringArray()
	var hp_factor := 1.0
	var damage_factor := 1.0
	var store := _store()
	if count("meal") > 0:
		store["meal"] = count("meal") - 1
		hp_factor = MEAL_HP_FACTOR
		notes.append(Loc.t("вечеря: +20% здоров'я"))
	if count("sharp") > 0:
		store["sharp"] = count("sharp") - 1
		damage_factor = SHARP_DAMAGE_FACTOR
		notes.append(Loc.t("гостре лезо: +15% шкоди"))
	if player != null and player.has_method("apply_boons"):
		player.call("apply_boons", hp_factor, damage_factor)
	if not notes.is_empty():
		SaveManager.save_game()
	return notes
