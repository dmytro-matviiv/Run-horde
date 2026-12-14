extends RefCounted
class_name AuctionService

## АУКЦІОН ПРИХИСТКУ. Поки гра не мережева, торгують жителі: торговці виставляють свої речі,
## а покупці з часом купують те, що виставив гравець. Екран (scenes/ui/auction.gd) знає лише
## ці статичні функції — коли з'явиться сервер, зміниться тільки цей файл.
##
## Стан зберігається разом із персонажем у GameState.haven["auction"]:
##   "next" — номер наступного лота; "market" — лоти торговців; "mine" — лоти гравця.

const MARKET_SIZE := 16
const MAX_MY_LOTS := 8
## Комісія аукціону з проданого.
const FEE := 0.05
## Скільки живе лот торговця (секунди: від і до).
const NPC_LIFE := Vector2i(20 * 60, 70 * 60)
## Скільки лот гравця чекає покупця, перш ніж повернутись.
const MY_LIFE := 24 * 3600
## Торговці просять дорожче за ринкову ціну — вигідніше продавати самому.
const NPC_MARKUP := Vector2(1.15, 1.55)
## Ціна відносно ринкової -> коли куплять (секунди: від і до). Дорожче за останній рядок — не куплять.
const OUTLOOK := [
	{"ratio": 0.8, "wait": Vector2i(20, 60), "text": "Розберуть миттю"},
	{"ratio": 1.05, "wait": Vector2i(60, 240), "text": "Куплять за кілька хвилин"},
	{"ratio": 1.2, "wait": Vector2i(10 * 60, 40 * 60), "text": "Доведеться почекати"},
	{"ratio": 1.45, "wait": Vector2i(3600, 4 * 3600), "text": "Куплять нескоро"},
]
const RARITY_WEIGHTS := {"common": 36.0, "uncommon": 32.0, "rare": 20.0, "epic": 9.0, "legendary": 3.0}
const SLOTS := ["weapon", "helmet", "chest", "legs", "boots", "ring", "amulet"]
## Скільки лотів торгівців — прикраси (щонайменше).
const JEWEL_LOTS := 3
const TRADERS := ["Торговка Милава", "Коваль Ратибор", "Купець Жадан", "Мисливиця Зоремила", "Мандрівник Борислав",
	"Ткаля Доброслава", "Рибалка Войнег", "Травниця Красава", "Возій Судимир", "Лицарка Бранимира"]

# --- читання ---

## Лоти торговців, найдешевші — зверху.
static func listings() -> Array:
	tick()
	var list: Array = (_state().market as Array).duplicate()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.price) < int(b.price))
	return list

static func my_lots() -> Array:
	tick()
	return (_state().mine as Array).duplicate()

## Скільки проданих лотів чекають, поки заберуть золото.
static func waiting_gold() -> int:
	var total := 0
	for lot: Dictionary in my_lots():
		if String(lot.status) == "sold":
			total += income(lot)
	return total

## Ринкова ціна речі: рідкість, вид, рівень і вкладене в покращення.
static func market_value(item: Dictionary) -> int:
	var price := float(ItemDb.BUY_PRICE.get(String(item.get("rarity", "common")), 120))
	if ItemDb.slot_of(item) == "weapon":
		price *= 1.3
	price *= 1.0 + 0.07 * float(int(item.get("level", 1)) - 1)
	price += float(item.get("upgrade_spent", 0)) * 0.8
	return round_price(price)

static func round_price(value: float) -> int:
	var step := 5.0 if value < 500.0 else (25.0 if value < 3000.0 else 100.0)
	return maxi(10, int(roundf(value / step) * step))

## Що буде з лотом за таку ціну; порожньо — за стільки не куплять.
static func outlook(price: int, value: int) -> Dictionary:
	var ratio := float(price) / float(maxi(1, value))
	for entry: Dictionary in OUTLOOK:
		if ratio <= float(entry.ratio) + 0.001:
			return entry
	return {}

## Скільки гравець отримає за проданий лот (мінус комісія).
static func income(lot: Dictionary) -> int:
	return income_of(int(lot.price))

static func income_of(price: int) -> int:
	return int(floorf(float(price) * (1.0 - FEE)))

static func seconds_left(lot: Dictionary) -> int:
	return maxi(0, int(lot.until) - _now())

static func time_text(seconds: int) -> String:
	if seconds >= 3600:
		return Loc.t("ще %d год") % int(ceilf(seconds / 3600.0))
	return Loc.t("ще %d хв") % maxi(1, int(ceilf(seconds / 60.0)))

# --- дії (повертають "" або чому не вийшло) ---

static func buy(lot_id: int) -> String:
	tick()
	var market: Array = _state().market
	for lot: Dictionary in market:
		if int(lot.id) != lot_id:
			continue
		var price := int(lot.price)
		if GameState.gold < price:
			return "Бракує золота"
		GameState.gold -= price
		market.erase(lot)
		var item: Dictionary = (lot.item as Dictionary).duplicate(true)
		item["uid"] = "a%d_%d" % [_now(), lot_id]
		ItemDb.give(item)
		return ""
	return "Цю річ уже забрали"

## Виставити річ із торби за price.
static func put_up(uid: String, price: int) -> String:
	tick()
	var state := _state()
	var mine: Array = state.mine
	if mine.size() >= MAX_MY_LOTS:
		return Loc.t("Усі %d місць зайняті") % MAX_MY_LOTS
	var item := {}
	for candidate: Dictionary in GameState.inventory:
		if String(candidate.uid) == uid:
			item = candidate
	if item.is_empty():
		return "Цієї речі вже немає в торбі"
	price = maxi(10, price)
	var now := _now()
	var entry := outlook(price, market_value(item))
	var sell_at := 0
	if not entry.is_empty():
		var wait: Vector2i = entry.wait
		sell_at = now + randi_range(wait.x, wait.y)
	var id := int(state.next)
	state["next"] = id + 1
	GameState.inventory.erase(item)
	mine.append({"id": id, "item": item, "price": price, "until": now + MY_LIFE, "sell_at": sell_at, "status": "open"})
	GameState.equipment_changed.emit()
	SaveManager.save_game()
	return ""

## Зняти свій лот (або забрати непроданий) — річ повертається в торбу.
static func take_back(lot_id: int) -> String:
	tick()
	var mine: Array = _state().mine
	for lot: Dictionary in mine:
		if int(lot.id) != lot_id:
			continue
		if String(lot.status) == "sold":
			return "Цю річ уже купили — забери золото"
		mine.erase(lot)
		ItemDb.give(lot.item)
		return ""
	return "Такого лота вже немає"

## Забрати золото за проданий лот; повертає, скільки отримано.
static func collect(lot_id: int) -> int:
	tick()
	var mine: Array = _state().mine
	for lot: Dictionary in mine:
		if int(lot.id) == lot_id and String(lot.status) == "sold":
			var gold := income(lot)
			mine.erase(lot)
			GameState.gold += gold
			SaveManager.save_game()
			return gold
	return 0

static func collect_all() -> int:
	var total := 0
	for lot: Dictionary in my_lots():
		if String(lot.status) == "sold":
			total += collect(int(lot.id))
	return total

# --- життя ринку ---

## Оновити ринок: прибрати прострочене, додати нове, «купити» лоти гравця.
## Повертає назви щойно проданих речей гравця (щоб сказати про це на екрані).
static func tick(now: int = -1) -> PackedStringArray:
	if now < 0:
		now = _now()
	var state := _state()
	var changed := false
	var market: Array = state.market
	for lot: Dictionary in market.duplicate():
		_fix_numbers(lot)
		# Торгівці продають лише речі 1-го рівня: старі лоти вищих рівнів прибираються.
		if int(lot.until) <= now or ItemDb.base_of(lot.item).is_empty() or int(lot.item.level) > 1:
			market.erase(lot)
			changed = true
	var jewels := 0
	for lot: Dictionary in market:
		if ItemDb.slot_of(lot.item) in ItemDb.JEWELRY_SLOTS:
			jewels += 1
	while market.size() < MARKET_SIZE:
		var fresh := _trader_lot(state, now, jewels < JEWEL_LOTS)
		if ItemDb.slot_of(fresh.item) in ItemDb.JEWELRY_SLOTS:
			jewels += 1
		market.append(fresh)
		changed = true
	var sold := PackedStringArray()
	for lot: Dictionary in state.mine:
		_fix_numbers(lot)
		if String(lot.get("status", "open")) != "open":
			continue
		var sell_at := int(lot.sell_at)
		if sell_at > 0 and sell_at <= now and sell_at <= int(lot.until):
			lot["status"] = "sold"
			lot["buyer"] = TRADERS[int(lot.id) % TRADERS.size()]
			sold.append(ItemDb.title_of(lot.item))
			changed = true
		elif int(lot.until) <= now:
			lot["status"] = "expired"
			changed = true
	if changed:
		SaveManager.save_game()
	return sold

static func _trader_lot(state: Dictionary, now: int, jewel: bool = false) -> Dictionary:
	var rarity := _pick_rarity()
	var base_id := String(LootTable.jewel_bases(rarity).pick_random()) if jewel else _pick_base(rarity)
	# Торгівці продають нові речі 1-го рівня з числами нижче середніх.
	var item := ItemDb.roll(base_id, rarity, 1, ItemDb.MERCHANT_QUALITY)
	var price := round_price(market_value(item) * randf_range(NPC_MARKUP.x, NPC_MARKUP.y))
	var id := int(state.next)
	state["next"] = id + 1
	return {"id": id, "item": item, "price": price, "seller": TRADERS[randi() % TRADERS.size()],
		"until": now + randi_range(NPC_LIFE.x, NPC_LIFE.y), "sell_at": 0}

static func _pick_rarity() -> String:
	var total := 0.0
	for rarity: String in RARITY_WEIGHTS:
		total += float(RARITY_WEIGHTS[rarity])
	var roll := randf() * total
	for rarity: String in RARITY_WEIGHTS:
		roll -= float(RARITY_WEIGHTS[rarity])
		if roll <= 0.0:
			return rarity
	return "common"

## Заготовка тієї рідкості; половина лотів — під клас зброї в руках.
static func _pick_base(rarity: String) -> String:
	var cls := TalentTree.current_class()
	var own := cls != "" and randf() < 0.5
	var pool: Array[String] = []
	var any_pool: Array[String] = []
	for id: String in ItemDb.BASES:
		var base: Dictionary = ItemDb.BASES[id]
		if not String(base.slot) in SLOTS or String(base.get("rarity", rarity)) != rarity:
			continue
		any_pool.append(id)
		if not own or String(base.get("class", "any")) in [cls, "any"]:
			pool.append(id)
	if pool.is_empty():
		pool = any_pool
	return pool[randi() % pool.size()] if not pool.is_empty() else "iron_sword"

static func _state() -> Dictionary:
	if not GameState.haven.has("auction"):
		GameState.haven["auction"] = {"next": 1, "market": [], "mine": []}
	return GameState.haven["auction"]

## JSON читає числа як дробові — повертаємо цілі.
static func _fix_numbers(lot: Dictionary) -> void:
	for key: String in ["id", "price", "until", "sell_at"]:
		lot[key] = int(lot.get(key, 0))
	var item: Dictionary = lot.get("item", {})
	item["level"] = int(item.get("level", 1))
	var stats: Dictionary = item.get("stats", {})
	for stat: String in stats:
		stats[stat] = int(stats[stat])

static func _now() -> int:
	return int(Time.get_unix_time_from_system())
