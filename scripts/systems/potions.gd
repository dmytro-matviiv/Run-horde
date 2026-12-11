extends RefCounted
class_name Potions

## ЗІЛЛЯ. П'ять видів і чотири яруси за рівнем героя (1–4, 5–9, 10–14, 15+). Торба — GameState.haven["potions"]
## (id -> скільки), комірка швидкого доступу — GameState.haven["potion_slot"]. Id: «heal_1» … «stone_4».
## П'є герой (player_3d.drink_potion), продає зіллярка (PotionShop), перекладають у торбі (інвентар).

const KINDS := ["heal", "mana", "speed", "power", "stone"]
const TIER_LEVELS := [1, 5, 10, 15]
const TIER_NAMES := ["Мале", "Добре", "Велике", "Могутнє"]
## power — частка (зцілення, мана) чи сила дії; time — секунди дії (0 — миттєво); price — ціна першого ярусу.
const INFO := {
	"heal": {"title": "зілля зцілення", "color": Color(0.93, 0.2, 0.24), "price": 25,
		"power": [0.30, 0.45, 0.60, 0.75], "time": [0, 0, 0, 0], "text": "Відновлює %d%% здоров'я."},
	"mana": {"title": "зілля мани", "color": Color(0.22, 0.48, 1.0), "price": 20,
		"power": [0.40, 0.60, 0.80, 1.0], "time": [0, 0, 0, 0], "text": "Відновлює %d%% мани."},
	"speed": {"title": "зілля прудкості", "color": Color(0.98, 0.84, 0.2), "price": 30,
		"power": [0.20, 0.25, 0.30, 0.35], "time": [12, 14, 16, 18], "text": "+%d%% швидкості на %d с."},
	"power": {"title": "зілля сили", "color": Color(1.0, 0.5, 0.1), "price": 40,
		"power": [0.15, 0.22, 0.30, 0.40], "time": [15, 16, 18, 20], "text": "+%d%% шкоди на %d с."},
	"stone": {"title": "кам'яне зілля", "color": Color(0.5, 0.78, 0.52), "price": 40,
		"power": [0.25, 0.32, 0.40, 0.48], "time": [12, 13, 14, 15], "text": "На %d%% менше шкоди по тобі на %d с."},
}
const PRICE_BY_TIER := [1.0, 2.2, 4.0, 6.5]
const SELL_FACTOR := 0.4
const STACK_LIMIT := 20
## Спільний відкат: пити частіше не вийде.
const COOLDOWN := 20.0

static func make_id(kind: String, tier: int) -> String:
	return "%s_%d" % [kind, tier + 1]

static func kind_of(id: String) -> String:
	return id.get_slice("_", 0)

static func tier_of(id: String) -> int:
	return clampi(int(id.get_slice("_", 1)) - 1, 0, TIER_LEVELS.size() - 1)

static func exists(id: String) -> bool:
	return INFO.has(kind_of(id))

static func title(id: String) -> String:
	return "%s %s" % [Loc.t(TIER_NAMES[tier_of(id)]), Loc.t(INFO[kind_of(id)].title)]

static func color(id: String) -> Color:
	return INFO[kind_of(id)].color

static func power(id: String) -> float:
	return float(INFO[kind_of(id)].power[tier_of(id)])

static func duration(id: String) -> float:
	return float(INFO[kind_of(id)].time[tier_of(id)])

static func description(id: String) -> String:
	var info: Dictionary = INFO[kind_of(id)]
	var percent := int(round(power(id) * 100.0))
	if duration(id) > 0.0:
		return Loc.t(String(info.text)) % [percent, int(duration(id))]
	return Loc.t(String(info.text)) % percent

static func level_needed(id: String) -> int:
	return TIER_LEVELS[tier_of(id)]

static func price(id: String) -> int:
	return int(round(float(INFO[kind_of(id)].price) * float(PRICE_BY_TIER[tier_of(id)])))

static func sell_price(id: String) -> int:
	return maxi(1, int(price(id) * SELL_FACTOR))

## Найвищий ярус, доступний герою зараз (0..3).
static func best_tier() -> int:
	var tier := 0
	for i in TIER_LEVELS.size():
		if GameState.hero_level >= TIER_LEVELS[i]:
			tier = i
	return tier

static func _bag() -> Dictionary:
	if not GameState.haven.has("potions"):
		GameState.haven["potions"] = {}
	# Давні зілля з казана Мудреця переїжджають у торбу.
	var boons: Dictionary = GameState.haven.get("boons", {})
	var old := int(boons.get("potion", 0))
	if old > 0:
		boons["potion"] = 0
		var bag: Dictionary = GameState.haven["potions"]
		bag["heal_1"] = int(bag.get("heal_1", 0)) + old
		if slot().is_empty():
			GameState.haven["potion_slot"] = "heal_1"
	return GameState.haven["potions"]

static func count(id: String) -> int:
	return int(_bag().get(id, 0))

## Усі зілля в торбі (id), від зцілення до кам'яного, кращі — після менших.
static func owned() -> Array:
	var result := []
	for kind: String in KINDS:
		for tier in TIER_LEVELS.size():
			var id := make_id(kind, tier)
			if count(id) > 0:
				result.append(id)
	return result

## Покласти в торбу (не більше STACK_LIMIT). Порожня комірка сама бере нове зілля.
static func add(id: String, amount: int = 1) -> int:
	var before := count(id)
	var now := mini(before + amount, STACK_LIMIT)
	_bag()[id] = now
	if slot().is_empty() or count(slot()) <= 0:
		GameState.haven["potion_slot"] = id
	GameState.quests_changed.emit()
	SaveManager.save_game()
	return now - before

static func remove(id: String, amount: int = 1) -> void:
	_bag()[id] = maxi(count(id) - amount, 0)
	if count(id) <= 0:
		_bag().erase(id)
		# Комірка спорожніла — бере інше зілля того самого виду, якщо є.
		if slot() == id:
			for other: String in owned():
				if kind_of(other) == kind_of(id):
					GameState.haven["potion_slot"] = other
	GameState.quests_changed.emit()
	SaveManager.save_game()

static func slot() -> String:
	var id := String(GameState.haven.get("potion_slot", ""))
	return id if id.is_empty() or exists(id) else ""

## Поставити зілля в комірку (порожній рядок — звільнити).
static func set_slot(id: String) -> void:
	GameState.haven["potion_slot"] = id
	AudioManager.play(&"pickup")
	if not id.is_empty():
		QuestBook.report("slot")
	GameState.quests_changed.emit()
	SaveManager.save_game()

## Чому не можна купити: порожній рядок — можна.
static func buy_problem(id: String) -> String:
	if GameState.hero_level < level_needed(id):
		return Loc.t("З %d-го рівня") % level_needed(id)
	if count(id) >= STACK_LIMIT:
		return "Торба повна"
	if GameState.gold < price(id):
		return "Бракує золота"
	return ""

static func buy(id: String) -> bool:
	if not buy_problem(id).is_empty():
		AudioManager.play(&"ui_error")
		return false
	GameState.gold -= price(id)
	AudioManager.play(&"buy")
	AudioManager.play_later(0.18, &"potion_open", -6.0)
	add(id, 1)
	return true

static func sell(id: String) -> bool:
	if count(id) <= 0:
		return false
	GameState.gold += sell_price(id)
	AudioManager.play(&"sell")
	remove(id, 1)
	return true
