extends Node

## Аукціон без вікна: торги (купити, виставити, продати, повернути), збереження в сейві
## й розкладка трьох вкладок. -- [WxH ...]; знімки — D:/RuneHorde_work/tmp/ui_audit/auction_*.json

const UiDump = preload("res://dev_scripts/ui/ui_dump.gd")
const OUT := "D:/RuneHorde_work/tmp/ui_audit/"
const SCREEN := "res://scenes/ui/auction.tscn"

var fails := 0

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	SaveManager.create_character("Пробник", {})
	GameState.gold = 50000
	for base: String in ["iron_sword", "peasant_shirt", "knight_rare_chest", "tank_epic_helmet"]:
		if ItemDb.BASES.has(base):
			ItemDb.give(ItemDb.roll(base, ItemDb.rarity_of_base(base), 3))
	_trade()
	_persist()
	var sizes: Array = []
	for arg: String in OS.get_cmdline_user_args():
		var parts := arg.split("x")
		if parts.size() == 2:
			sizes.append(Vector2i(int(parts[0]), int(parts[1])))
	if sizes.is_empty():
		sizes = [Vector2i(1152, 648)]
	for size: Vector2i in sizes:
		await _screens(size)
	print("AUCTION: помилок %d" % fails)
	get_tree().quit()

func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
	print("AUCTION %s: %s" % ["ok" if ok else "ПОМИЛКА", what])

func _trade() -> void:
	var lots := AuctionService.listings()
	_check(lots.size() == AuctionService.MARKET_SIZE, "на ринку %d лотів" % lots.size())
	var cheap := 0
	var rarities := {}
	for lot: Dictionary in lots:
		if int(lot.price) < AuctionService.market_value(lot.item):
			cheap += 1
		rarities[lot.item.rarity] = int(rarities.get(lot.item.rarity, 0)) + 1
	_check(cheap == 0, "торговці не дешевші за ринок (%s)" % str(rarities))
	var lot: Dictionary = lots[lots.size() - 1]
	var gold := GameState.gold
	var bag := GameState.inventory.size()
	_check(AuctionService.buy(int(lot.id)) == "", "купівля пройшла")
	_check(GameState.gold == gold - int(lot.price) and GameState.inventory.size() == bag + 1, "золото списано, річ у торбі")
	_check(AuctionService.buy(int(lot.id)) != "", "той самий лот удруге не купити")
	_check(AuctionService.listings().size() == AuctionService.MARKET_SIZE, "на місце купленого прийшов новий")
	GameState.gold = 0
	var rest := AuctionService.listings()
	_check(AuctionService.buy(int(rest[0].id)) == "Бракує золота", "без золота не купити")

	var item: Dictionary = GameState.inventory[0]
	var value := AuctionService.market_value(item)
	_check(AuctionService.put_up(String(item.uid), value) == "", "виставлено за ринковою ціною %d" % value)
	_check(not GameState.inventory.has(item), "виставлена річ пішла з торби")
	var mine := AuctionService.my_lots()
	_check(mine.size() == 1 and String(mine[0].status) == "open" and int(mine[0].sell_at) > 0, "лот чекає покупця")
	var now := int(Time.get_unix_time_from_system())
	var sold := AuctionService.tick(now + 5 * 3600)
	_check(sold.size() == 1, "покупець знайшовся: %s" % ", ".join(sold))
	_check(AuctionService.waiting_gold() == AuctionService.income_of(value), "золото чекає: %d" % AuctionService.waiting_gold())
	_check(AuctionService.collect_all() == AuctionService.income_of(value) and GameState.gold == AuctionService.income_of(value), "золото забрано")
	_check(AuctionService.my_lots().is_empty(), "проданий лот зник")

	var second: Dictionary = GameState.inventory[0]
	_check(AuctionService.put_up(String(second.uid), AuctionService.market_value(second) * 3) == "", "виставлено втридорога")
	mine = AuctionService.my_lots()
	_check(int(mine[0].sell_at) == 0, "за таку ціну не куплять")
	AuctionService.tick(now + 25 * 3600)
	mine = AuctionService.my_lots()
	_check(String(mine[0].status) == "expired", "через добу лот знято")
	_check(AuctionService.take_back(int(mine[0].id)) == "", "річ повернено")
	_check(GameState.inventory.has(second) and AuctionService.my_lots().is_empty(), "вона знову в торбі")
	GameState.gold = 50000

## Лоти переживають збереження й завантаження (числа з JSON лишаються цілими).
func _persist() -> void:
	var item: Dictionary = GameState.inventory[0]
	AuctionService.put_up(String(item.uid), AuctionService.market_value(item))
	var before := AuctionService.listings()
	var id := SaveManager.active_id()
	SaveManager.save_game()
	GameState.reset_progress()
	SaveManager.select_character(id)
	var after := AuctionService.listings()
	var mine := AuctionService.my_lots()
	_check(after.size() == before.size() and mine.size() == 1, "після перезапуску лоти на місці")
	_check(mine.size() == 1 and typeof(mine[0].price) == TYPE_INT and typeof(mine[0].item.level) == TYPE_INT, "числа цілі")

func _screens(size: Vector2i) -> void:
	var vp := SubViewport.new()
	vp.size = size
	add_child(vp)
	var screen: Control = (load(SCREEN) as PackedScene).instantiate()
	vp.add_child(screen)
	for i in 4:
		await get_tree().process_frame
	for tab: String in ["buy", "sell", "mine"]:
		screen._tab = tab
		screen._lot_id = 0
		screen._uid = ""
		screen._refresh()
		for i in 6:
			await get_tree().process_frame
		var dump := UiDump.new()
		dump.dump(screen, Vector2(size), OUT + "auction_%s_%dx%d.json" % [tab, size.x, size.y], "%s %dx%d" % [tab, size.x, size.y])
		var rows := 0
		for child in screen._list.get_children():
			if child is Button:
				rows += 1
		_check(rows > 0, "вкладка %s: рядків %d, вад %d" % [tab, rows, dump.problems.size()])
		_check(dump.problems.is_empty(), "вкладка %s %dx%d без вад розкладки" % [tab, size.x, size.y])
	screen._tab = "buy"
	screen._lot_id = 0
	screen._refresh()
	for i in 3:
		await get_tree().process_frame
	var bag := GameState.inventory.size()
	var pressed := _press(screen._detail, "Купити")
	_check(pressed and GameState.inventory.size() == bag + 1, "кнопка «Купити» купує")
	screen._tab = "sell"
	screen._uid = ""
	screen._refresh()
	for i in 3:
		await get_tree().process_frame
	var lots := AuctionService.my_lots().size()
	pressed = _press(screen._detail, "Виставити")
	_check(pressed and AuctionService.my_lots().size() == lots + 1, "кнопка «Виставити» виставляє")
	vp.queue_free()
	await get_tree().process_frame

func _press(box: Node, prefix: String) -> bool:
	for child in box.get_children():
		if child is Button and (child as Button).text.begins_with(prefix) and not (child as Button).disabled:
			(child as Button).pressed.emit()
			return true
	return false
