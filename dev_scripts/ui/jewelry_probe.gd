extends Node

## Кільця й талісмани: іконки, сила від данжу, торгівці слабші, дві руки,
## здобич босів, нагороди завдань, аукціон і Коваль.

var _fails := 0

func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("JW: ПОМИЛКА — %s" % what)

func _average(base: String, level: int, quality: Vector2) -> float:
	var total := 0.0
	for i in 200:
		total += ItemDb.score(ItemDb.roll(base, "common", level, quality))
	return total / 200.0

func _ready() -> void:
	var jewels: Array = []
	for base: String in ItemDb.BASES:
		if String(ItemDb.BASES[base].slot) in ItemDb.JEWELRY_SLOTS:
			jewels.append(base)
			_check(ArtSlots.kit_icon("item_" + base) != null, "немає іконки %s" % base)
	_check(jewels.size() == 19, "прикрас %d, а не 19" % jewels.size())
	# Той самий перстень — ті самі характеристики; з дальшого данжу — сильніший.
	for base: String in ["ring_blood", "talisman_dragon", "ring_copper"]:
		var keys: Array = ItemDb.roll(base, "common", 1).stats.keys()
		keys.sort()
		for level: int in [1, 6, 14]:
			var other: Array = ItemDb.roll(base, "legendary", level).stats.keys()
			other.sort()
			_check(other == keys, "%s: різні характеристики на різних рівнях" % base)
		var low := _average(base, 1, ItemDb.DROP_QUALITY)
		var mid := _average(base, 8, ItemDb.DROP_QUALITY)
		var high := _average(base, 15, ItemDb.DROP_QUALITY)
		var shop := _average(base, 1, ItemDb.MERCHANT_QUALITY)
		print("JW: %s — торгівець %.1f, данж1 %.1f, данж8 %.1f, данж15 %.1f" % [base, shop, low, mid, high])
		_check(shop < low and low < mid and mid < high, "%s: сила не росте з данжем" % base)
	var shop_sword := _average("iron_sword", 1, ItemDb.MERCHANT_QUALITY)
	_check(shop_sword < _average("iron_sword", 1, ItemDb.DROP_QUALITY), "торгівець не слабший за здобич (меч)")

	SaveManager.create_character("Пробник", {})
	GameState.gold = 10000000
	# Покращення зберігає різницю: кращий з данжу лишається кращим і на +10.
	var bought := ItemDb.roll("ring_blood", "epic", 1, ItemDb.MERCHANT_QUALITY)
	var dropped := ItemDb.roll("ring_blood", "epic", 6)
	_check(ItemDb.sell_price(dropped) > ItemDb.sell_price(bought), "річ з дальшого данжу не дорожча")
	ItemDb.give(bought)
	ItemDb.give(dropped)
	for i in ItemDb.MAX_PLUS:
		ItemDb.upgrade(bought.uid)
		ItemDb.upgrade(dropped.uid)
	_check(ItemDb.score(ItemDb.find(dropped.uid)) > ItemDb.score(ItemDb.find(bought.uid)), "на +10 куплене наздогнало здобуте")
	print("JW: +10: куплений %s, здобутий %s" % [ItemDb.find(bought.uid).stats, ItemDb.find(dropped.uid).stats])
	ItemDb.sell(bought.uid)
	ItemDb.sell(dropped.uid)

	# Вдягання: до 10 рівня — ні; потім — два кільця на дві руки й талісман.
	GameState.hero_level = 9
	var first := ItemDb.roll("ring_copper", "common", 1)
	ItemDb.give(first)
	_check(not ItemDb.can_equip(first), "кільце вдягається до 10 рівня")
	GameState.hero_level = 12
	var second := ItemDb.roll("ring_silver", "common", 1)
	var third := ItemDb.roll("ring_shadow", "legendary", 10)
	var charm := ItemDb.roll("talisman_sun", "rare", 5)
	for item: Dictionary in [second, third, charm]:
		ItemDb.give(item)
	ItemDb.equip(first.uid)
	ItemDb.equip(second.uid)
	_check(GameState.equipment.get("ring1", "") == first.uid and GameState.equipment.get("ring2", "") == second.uid, "два кільця не стали на дві руки")
	var weaker := ItemDb.target_slot(third)
	var expect := "ring1" if ItemDb.score(first) < ItemDb.score(second) else "ring2"
	_check(weaker == expect, "третє кільце міняє не слабше")
	_check(ItemDb.is_upgrade(third), "легендарне кільце не «краще за вдягнене»")
	ItemDb.equip(third.uid)
	ItemDb.equip(charm.uid)
	_check(GameState.equipment.get(expect, "") == third.uid and GameState.equipment.get("amulet", "") == charm.uid, "не вдяглись кільце чи талісман")
	var total := ItemDb.total_stats()
	_check(int(total.get("damage", 0)) >= int(third.stats.get("damage", 0)) and int(total.get("armor", 0)) >= int(charm.stats.get("armor", 0)), "числа прикрас не додаються")
	var look := ItemDb.gear_look()
	_check(not look.has("ring1") and not look.has("ring2") and not look.has("amulet"), "прикраси видно на тілі")
	ItemDb.unequip(ItemDb.equipped_slot(third.uid), true)
	_check(ItemDb.equipped_slot(third.uid) == "" and GameState.equipment.has("amulet"), "зняття кільця зачепило інше")

	# Здобич: боси інколи, мега-боси завжди, звичайні вороги — ніколи.
	var boss_jewels := 0
	var mob_jewels := 0
	for i in 400:
		for item: Dictionary in LootTable.roll_drop(2, true, false):
			if ItemDb.slot_of(item) in ItemDb.JEWELRY_SLOTS:
				boss_jewels += 1
		for item: Dictionary in LootTable.roll_drop(7, false, true):
			if ItemDb.slot_of(item) in ItemDb.JEWELRY_SLOTS:
				mob_jewels += 1
	_check(boss_jewels > 90 and boss_jewels < 230, "прикраси з босів: %d із 400" % boss_jewels)
	_check(mob_jewels == 0, "прикраси падають не лише з босів")
	var mega := LootTable.roll_drop(9, true, false)
	_check(mega.any(func(item: Dictionary) -> bool: return ItemDb.slot_of(item) in ItemDb.JEWELRY_SLOTS), "мега-бос без прикраси")

	# Аукціон: щонайменше 3 прикраси, усе в торгівців — 1-го рівня.
	AuctionService.tick()
	var market: Array = GameState.haven["auction"].market
	var on_sale := market.filter(func(lot: Dictionary) -> bool: return ItemDb.slot_of(lot.item) in ItemDb.JEWELRY_SLOTS).size()
	_check(on_sale >= AuctionService.JEWEL_LOTS, "на аукціоні прикрас %d" % on_sale)
	_check(market.all(func(lot: Dictionary) -> bool: return int(lot.item.level) == 1), "у торгівців є речі не 1-го рівня")
	print("JW: аукціон — прикрас %d з %d" % [on_sale, market.size()])

	# Коваль прикрас не кує.
	var forge: Node = (load("res://scenes/ui/forge.tscn") as PackedScene).instantiate()
	add_child(forge)
	await get_tree().process_frame
	forge._class = "any"
	for list: String in ["weapons", "other"]:
		for id: String in forge._class_lists()[list]:
			_check(not String(ItemDb.BASES[id].slot) in ItemDb.JEWELRY_SLOTS, "у Коваля є прикраса %s" % id)
	forge.queue_free()

	# Нагороди завдань.
	var rewarded := 0
	for quest: Dictionary in QuestData.QUESTS:
		if quest.has("jewel"):
			rewarded += 1
			_check(QuestBook.reward_entries(quest).fixed.any(func(e: Dictionary) -> bool: return e.kind == "jewel"), "%s: нагорода без прикраси у вікні" % quest.id)
	_check(rewarded == 6, "завдань із прикрасою %d" % rewarded)
	GameState.quests["h_king"] = {"state": "ready"}
	var result := QuestBook.complete("h_king")
	var got: Array = result.get("item_list", [])
	_check(got.any(func(item: Dictionary) -> bool: return ItemDb.slot_of(item) in ItemDb.JEWELRY_SLOTS), "за «h_king» прикрасу не дали")
	print("JW: помилок %d" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)
