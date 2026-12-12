extends Control

## АУКЦІОН МИРОНА (як ринок в Albion):
##   «Купити»   — лоти торговців, фільтр за видом речі, картка з порівнянням.
##   «Продати»  — речі з торби; ціну обираєш сам, одразу видно, коли куплять.
##   «Мої лоти» — виставлене, продане (забрати золото) й повернуте.
## Усі дії — через AuctionService.

const FILTERS := [["all", "Усе"], ["weapon", "Зброя"], ["helmet", "Шоломи"], ["chest", "Нагрудники"],
	["legs", "Штани"], ["boots", "Взуття"], ["ring", "Кільця"], ["amulet", "Талісмани"]]
const ROW_HEIGHT := 72.0
const ICON := 56.0
## Крок зміни ціни: частка ринкової.
const PRICE_STEP := 0.1

var _tab := "buy"
var _filter := "all"
var _lot_id := 0
var _uid := ""
var _price := 0

var _gold_badge: CurrencyBadge
var _status: Label
var _tab_buttons := {}
var _filter_buttons := {}
var _filter_col: VBoxContainer
var _head: Label
var _list: VBoxContainer
var _detail: VBoxContainer
var _timer := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UiTheme.add_background(self, [UiTheme.BG_SHOP], 0.55)

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 88.0
	root.offset_right = -16.0
	root.offset_top = 12.0
	root.offset_bottom = -10.0
	root.add_theme_constant_override("separation", 8)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	root.add_child(top)
	for tab: Array in [["buy", "Купити"], ["sell", "Продати"], ["mine", "Мої лоти"]]:
		var button := Button.new()
		button.text = tab[1]
		button.custom_minimum_size = Vector2(160, 48)
		button.add_theme_font_size_override("font_size", 18)
		button.pressed.connect(func() -> void:
			_tab = tab[0]
			_lot_id = 0
			_uid = ""
			_status.text = ""
			_refresh())
		top.add_child(button)
		_tab_buttons[tab[0]] = button
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	_status = Label.new()
	UiTheme.hud_text(_status, 16, UiTheme.HEADING)
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_status)
	_gold_badge = CurrencyBadge.new(&"gold", 19)
	top.add_child(_gold_badge)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	root.add_child(body)

	_filter_col = VBoxContainer.new()
	_filter_col.add_theme_constant_override("separation", 6)
	_filter_col.custom_minimum_size = Vector2(140, 0)
	body.add_child(_filter_col)
	for entry: Array in FILTERS:
		var button := Button.new()
		button.text = entry[1]
		button.custom_minimum_size = Vector2(140, 42)
		button.add_theme_font_size_override("font_size", 16)
		button.pressed.connect(func() -> void:
			_filter = entry[0]
			_lot_id = 0
			_refresh())
		_filter_col.add_child(button)
		_filter_buttons[entry[0]] = button

	var center := PanelContainer.new()
	center.add_theme_stylebox_override("panel", _panel())
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.clip_contents = true
	body.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	center.add_child(column)
	_head = Label.new()
	UiTheme.hud_text(_head, 15, UiTheme.TEXT_DIM)
	_head.clip_text = true
	column.add_child(_head)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)

	var side := PanelContainer.new()
	side.add_theme_stylebox_override("panel", _panel())
	side.custom_minimum_size = Vector2(350, 0)
	body.add_child(side)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 6)
	side.add_child(_detail)

	var back := TextureButton.new()
	back.texture_normal = load(UiTheme.KIT_DIR + "btn_back.png")
	back.ignore_texture_size = true
	back.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	back.size = Vector2(58, 58)
	back.position = Vector2(18, 14)
	back.pressed.connect(func() -> void: GameState.return_from_ui())
	add_child(back)
	_refresh()

## Ринок живе, поки вікно відкрите: покупки й продажі з'являються самі.
func _process(delta: float) -> void:
	_timer += delta
	if _timer >= 5.0:
		_timer = 0.0
		var sold := AuctionService.tick()
		if not sold.is_empty():
			_status.text = Loc.t("Купили: ") + ", ".join(sold)
			AudioManager.play(&"gold", 0.0)
			_refresh()

func _panel() -> StyleBox:
	return UiTheme.panel_box()

func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func _refresh() -> void:
	_gold_badge.set_amount(GameState.gold)
	var waiting := AuctionService.waiting_gold()
	(_tab_buttons["mine"] as Button).text = "Мої лоти ★" if waiting > 0 else "Мої лоти"
	for tab: String in _tab_buttons:
		UiTheme.jelly(_tab_buttons[tab], "green" if tab == _tab else "blue")
	for id: String in _filter_buttons:
		UiTheme.jelly(_filter_buttons[id], "gold" if id == _filter else "blue")
	_filter_col.visible = _tab == "buy"
	_clear(_list)
	_clear(_detail)
	match _tab:
		"buy":
			_build_buy()
		"sell":
			_build_sell()
		_:
			_build_mine()

# --- купити ---

func _build_buy() -> void:
	var lots := AuctionService.listings().filter(func(lot: Dictionary) -> bool:
		return _filter == "all" or ItemDb.slot_of(lot.item) == _filter)
	_head.text = "Речі торговців · ціни змінюються з часом"
	if lots.is_empty():
		_list.add_child(_dim("Зараз таких речей ніхто не продає. Зазирни пізніше."))
		_detail.add_child(_dim("Обери річ"))
		return
	var ids := lots.map(func(lot: Dictionary) -> int: return int(lot.id))
	if not ids.has(_lot_id):
		_lot_id = ids[0]
	for lot: Dictionary in lots:
		var id := int(lot.id)
		var price := int(lot.price)
		_list.add_child(_row(lot.item, "%s · %s" % [Loc.t(String(lot.get("seller", ""))), AuctionService.time_text(AuctionService.seconds_left(lot))],
			price, UiTheme.TEXT_DIM, id == _lot_id, func() -> void:
				_lot_id = id
				_status.text = ""
				_refresh()))
		if id == _lot_id:
			_show_lot(lot)

func _show_lot(lot: Dictionary) -> void:
	var item: Dictionary = lot.item
	var body := _item_card(item, true)
	_text(body, Loc.t("Ринкова ціна: %s") % UiTheme.format_amount(AuctionService.market_value(item)), 13, UiTheme.TEXT_DIM)
	var price := int(lot.price)
	var rich := GameState.gold >= price
	var id := int(lot.id)
	_action(Loc.t("Купити · %s") % UiTheme.format_amount(price) if rich else Loc.t("Бракує золота · %s") % UiTheme.format_amount(price),
		"gold", rich, func() -> void:
			var title := ItemDb.title_of(item)
			var error := AuctionService.buy(id)
			_status.text = Loc.t("Куплено: ") + title if error == "" else error
			if error == "":
				AudioManager.play(&"purchase", 0.0)
			_lot_id = 0
			_refresh())

# --- продати ---

func _build_sell() -> void:
	var count := AuctionService.my_lots().size()
	_head.text = Loc.t("Твоя торба · місць на аукціоні %d із %d") % [AuctionService.MAX_MY_LOTS - count, AuctionService.MAX_MY_LOTS]
	var items: Array = GameState.inventory.duplicate()
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return AuctionService.market_value(a) > AuctionService.market_value(b))
	if items.is_empty():
		_list.add_child(_dim("У торбі порожньо — продавати нічого."))
		_detail.add_child(_dim("Речі випадають у данжах і даються за завдання."))
		return
	var uids := items.map(func(item: Dictionary) -> String: return String(item.uid))
	if not uids.has(_uid):
		_uid = uids[0]
		_price = AuctionService.market_value(items[0])
	for item: Dictionary in items:
		var uid := String(item.uid)
		_list.add_child(_row(item, "ринкова ціна", AuctionService.market_value(item), UiTheme.TEXT, uid == _uid, func() -> void:
			_uid = uid
			_price = AuctionService.market_value(ItemDb.find(uid))
			_status.text = ""
			_refresh()))
		if uid == _uid:
			_show_sale(item)

func _show_sale(item: Dictionary) -> void:
	_item_card(item, false)
	var value := AuctionService.market_value(item)
	var step := maxi(5, AuctionService.round_price(value * PRICE_STEP))

	var picker := HBoxContainer.new()
	picker.add_theme_constant_override("separation", 8)
	picker.alignment = BoxContainer.ALIGNMENT_CENTER
	var less := _small_button("-", func() -> void:
		_price = maxi(10, _price - step)
		_refresh())
	picker.add_child(less)
	var price_box := CurrencyBadge.new(&"gold", 22)
	price_box.set_amount(_price)
	price_box.custom_minimum_size = Vector2(150, 0)
	picker.add_child(price_box)
	var more := _small_button("+", func() -> void:
		_price = _price + step
		_refresh())
	picker.add_child(more)
	_detail.add_child(picker)

	var entry := AuctionService.outlook(_price, value)
	var color := UiTheme.DANGER if entry.is_empty() else (Color(0.7, 1.0, 0.6) if float(entry.ratio) <= 1.05 else UiTheme.HEADING)
	_note("За таку ціну ніхто не купить" if entry.is_empty() else String(entry.text), 15, color)
	_note(Loc.t("Ринкова %s · тобі %s (комісія %d%%)") % [UiTheme.format_amount(value),
		UiTheme.format_amount(AuctionService.income_of(_price)), roundi(AuctionService.FEE * 100.0)], 12, UiTheme.TEXT_DIM)

	var free := AuctionService.my_lots().size() < AuctionService.MAX_MY_LOTS
	var uid := String(item.uid)
	_action("Виставити на продаж" if free else "Немає вільних місць", "green", free, func() -> void:
		var title := ItemDb.title_of(item)
		var error := AuctionService.put_up(uid, _price)
		_status.text = Loc.t("Виставлено: ") + title if error == "" else error
		_uid = ""
		_refresh())

# --- мої лоти ---

func _build_mine() -> void:
	var lots := AuctionService.my_lots()
	_head.text = Loc.t("Виставлене тобою · %d із %d") % [lots.size(), AuctionService.MAX_MY_LOTS]
	if lots.is_empty():
		_list.add_child(_dim("Ти ще нічого не виставляв. Речі з торби продаються на вкладці «Продати»."))
		_detail.add_child(_dim("Золото за продане з'явиться тут."))
		return
	var order := {"sold": 0, "expired": 1, "open": 2}
	lots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(order.get(String(a.status), 3)) < int(order.get(String(b.status), 3)))
	var ids := lots.map(func(lot: Dictionary) -> int: return int(lot.id))
	if not ids.has(_lot_id):
		_lot_id = ids[0]
	for lot: Dictionary in lots:
		var id := int(lot.id)
		var state := String(lot.status)
		var note := Loc.t("виставлено · ") + AuctionService.time_text(AuctionService.seconds_left(lot))
		var color := UiTheme.TEXT
		if state == "sold":
			note = Loc.t("ПРОДАНО · купує %s") % Loc.t(String(lot.get("buyer", "")))
			color = Color(0.7, 1.0, 0.6)
		elif state == "expired":
			note = "ніхто не купив — забери річ"
			color = UiTheme.DANGER
		_list.add_child(_row(lot.item, note, int(lot.price), color, id == _lot_id, func() -> void:
			_lot_id = id
			_status.text = ""
			_refresh()))
		if id == _lot_id:
			_show_mine(lot)

func _show_mine(lot: Dictionary) -> void:
	_item_card(lot.item, false)
	var state := String(lot.status)
	var id := int(lot.id)
	if state == "sold":
		_note(Loc.t("%s купує за %s") % [Loc.t(String(lot.get("buyer", "Покупець"))), UiTheme.format_amount(int(lot.price))], 15, UiTheme.HEADING)
		_note(Loc.t("Після комісії %d%% твоїх — %s") % [roundi(AuctionService.FEE * 100.0), UiTheme.format_amount(AuctionService.income(lot))], 12, UiTheme.TEXT_DIM)
		_action(Loc.t("Забрати %s") % UiTheme.format_amount(AuctionService.income(lot)), "gold", true, func() -> void:
			var gold := AuctionService.collect(id)
			_status.text = Loc.t("Отримано %s золота") % UiTheme.format_amount(gold)
			AudioManager.play(&"gold", 0.0)
			_lot_id = 0
			_refresh())
	else:
		var entry := AuctionService.outlook(int(lot.price), AuctionService.market_value(lot.item))
		if state == "expired":
			_note("Покупця не знайшлося — спробуй дешевше", 14, UiTheme.TEXT_DIM)
		else:
			_note("За таку ціну навряд чи куплять" if entry.is_empty() else String(entry.text), 14, UiTheme.TEXT_DIM)
		_action("Забрати річ" if state == "expired" else "Зняти з продажу", "blue", true, func() -> void:
			var error := AuctionService.take_back(id)
			_status.text = "Річ знову в торбі" if error == "" else error
			_lot_id = 0
			_refresh())
	var waiting := AuctionService.waiting_gold()
	if waiting > 0 and state != "sold":
		_action(Loc.t("Забрати все золото · %s") % UiTheme.format_amount(waiting), "gold", true, func() -> void:
			var gold := AuctionService.collect_all()
			_status.text = Loc.t("Отримано %s золота") % UiTheme.format_amount(gold)
			AudioManager.play(&"gold", 0.0)
			_refresh())

# --- спільні шматки ---

## Рядок списку: значок у рамці рідкості, назва й опис, праворуч — ціна.
func _row(item: Dictionary, note: String, price: int, note_color: Color, selected: bool, on_press: Callable) -> Button:
	var row := Button.new()
	row.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := UiTheme.make_box(Color(0, 0, 0, 0.38), 12, 3 if selected else 1,
		UiTheme.GOLD if selected else Color(1, 0.85, 0.55, 0.25))
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		row.add_theme_stylebox_override(state, box)
	var line := HBoxContainer.new()
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 8.0
	line.offset_right = -12.0
	line.add_theme_constant_override("separation", 10)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	line.add_child(_icon(item, ICON))
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.add_theme_constant_override("separation", 0)
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := Label.new()
	UiTheme.hud_text(title, 17, ItemDb.color_of(item))
	title.text = ItemDb.title_of(item)
	title.clip_text = true
	names.add_child(title)
	var sub := Label.new()
	UiTheme.hud_text(sub, 12, UiTheme.TEXT_DIM)
	sub.text = Loc.t("%s · %d рівень") % [Loc.t(ItemDb.SLOT_TITLES.get(ItemDb.slot_of(item), "")), int(item.get("level", 1))]
	sub.clip_text = true
	names.add_child(sub)
	var info := Label.new()
	UiTheme.hud_text(info, 12, note_color)
	info.text = note
	info.clip_text = true
	names.add_child(info)
	line.add_child(names)
	var tag := CurrencyBadge.new(&"gold", 17, false)
	tag.set_amount(price)
	# Не по кишені — ціна червона.
	if _tab == "buy" and GameState.gold < price:
		tag.modulate = Color(1.0, 0.5, 0.45)
	line.add_child(tag)
	row.pressed.connect(on_press)
	return row

func _icon(item: Dictionary, side: float) -> Control:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UiTheme.slot_box(ItemDb.color_of(item)))
	frame.custom_minimum_size = Vector2(side, side)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art := TextureRect.new()
	art.texture = ItemDb.icon_of(item)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(art)
	return frame

## Шапка картки праворуч і прокручувана частина з числами. compare — стрілки проти надітого.
func _item_card(item: Dictionary, compare: bool) -> VBoxContainer:
	var base := ItemDb.base_of(item)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.add_child(_icon(item, 76.0))
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	var title := Label.new()
	UiTheme.hud_text(title, 19, ItemDb.color_of(item))
	title.text = ItemDb.title_of(item)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	names.add_child(title)
	var sub := Label.new()
	UiTheme.hud_text(sub, 12, UiTheme.TEXT_DIM)
	sub.text = "%s · %s · %s" % [Loc.t(ItemDb.RARITY_TITLES.get(item.rarity, "")), Loc.t(ItemDb.SLOT_TITLES.get(base.get("slot", ""), "")),
		Loc.t(ItemDb.CLASSES.get(base.get("class", "any"), ""))]
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	names.add_child(sub)
	head.add_child(names)
	_detail.add_child(head)
	_detail.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 4)
	scroll.add_child(body)

	var stats: Dictionary = item.get("stats", {})
	var worn := compare and GameState.equipment.has(ItemDb.target_slot(item))
	var diff := ItemDb.compare(item) if worn else {}
	var keys := stats.keys()
	for stat: String in diff:
		if not keys.has(stat):
			keys.append(stat)
	for stat: String in keys:
		if not ItemDb.STATS.has(stat):
			continue
		var row := HBoxContainer.new()
		var name_label := Label.new()
		UiTheme.hud_text(name_label, 15, UiTheme.TEXT_DIM)
		name_label.text = String(ItemDb.STATS[stat].title)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var value := Label.new()
		UiTheme.hud_text(value, 15, UiTheme.TEXT)
		value.text = "%d%s" % [int(stats.get(stat, 0)), Loc.t(ItemDb.STATS[stat].suffix)]
		row.add_child(value)
		if worn:
			var delta := int(diff.get(stat, 0))
			var arrow := Label.new()
			arrow.custom_minimum_size = Vector2(62, 0)
			arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			UiTheme.hud_text(arrow, 14, Color(0.55, 1.0, 0.5) if delta > 0 else (Color(1.0, 0.45, 0.4) if delta < 0 else UiTheme.TEXT_DIM))
			arrow.text = "▲ %d" % delta if delta > 0 else ("▼ %d" % -delta if delta < 0 else "=")
			row.add_child(arrow)
		body.add_child(row)
	if String(base.get("unique_text", "")) != "":
		_text(body, "★ " + Loc.t(String(base.unique_text)), 13, ItemDb.color_of(item))
	var set_id := String(base.get("set", ""))
	if set_id != "" and ItemDb.SETS.has(set_id):
		var info: Dictionary = ItemDb.SETS[set_id]
		var count := int(ItemDb.worn_sets().get(set_id, 0))
		_text(body, Loc.t("%s (надіто %d з 4)") % [Loc.t(info.title), count], 14, ItemDb.color_of(item))
		for need: int in info.bonus:
			_text(body, Loc.t("%d речі: %s") % [need, ItemDb.describe_effects(info.bonus[need])], 12,
				Color(0.6, 1.0, 0.55) if count >= need else UiTheme.TEXT_DIM)
	if worn:
		_text(body, "Стрілки — порівняння з надітим.", 12, UiTheme.TEXT_DIM)
	return body

func _small_button(text: String, on_press: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(54, 48)
	button.add_theme_font_size_override("font_size", 24)
	UiTheme.jelly(button, "blue")
	button.pressed.connect(on_press)
	return button

func _action(text: String, color_name: String, enabled: bool, on_press: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 52)
	button.add_theme_font_size_override("font_size", 17)
	UiTheme.jelly(button, color_name)
	button.disabled = not enabled
	button.pressed.connect(on_press)
	_detail.add_child(button)

## Рядок під прокруткою картки (завжди на виду).
func _note(text: String, font_size: int, color: Color) -> void:
	var label := Label.new()
	UiTheme.hud_text(label, font_size, color)
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_child(label)

func _text(parent: Control, text: String, font_size: int, color: Color) -> void:
	var label := Label.new()
	UiTheme.hud_text(label, font_size, color)
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)

func _dim(text: String) -> Label:
	var label := Label.new()
	UiTheme.hud_text(label, 17, UiTheme.TEXT_DIM)
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
