extends Control

## ЗІЛЛЯ МИРОСЛАВИ. Ліворуч — крамниця: доступні за рівнем яруси (і наступний, замкнений, щоб було видно,
## заради чого рости). Праворуч — твоя торба: продати чи покласти в комірку швидкого доступу.

const ROW_HEIGHT := 68.0
const ICON := 52.0

var _gold_badge: CurrencyBadge
var _status: Label
var _stock: VBoxContainer
var _bag: VBoxContainer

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
	top.add_theme_constant_override("separation", 12)
	top.custom_minimum_size.y = 48.0
	root.add_child(top)
	var title := Label.new()
	UiTheme.hud_text(title, 22, UiTheme.HEADING)
	title.text = "Зілля Мирослави"
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	_status = Label.new()
	UiTheme.hud_text(_status, 16, UiTheme.GOLD)
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_status)
	_gold_badge = CurrencyBadge.new(&"gold", 19)
	top.add_child(_gold_badge)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	root.add_child(body)
	_stock = _column(body, "Купити (кращі — з вищим рівнем)", 1.35)
	_bag = _column(body, "Твоя торба", 1.0)

	var back := TextureButton.new()
	back.texture_normal = load(UiTheme.KIT_DIR + "btn_back.png")
	back.ignore_texture_size = true
	back.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	back.size = Vector2(58, 58)
	back.position = Vector2(18, 14)
	back.pressed.connect(func() -> void: GameState.return_from_ui())
	add_child(back)
	_refresh()

func _column(body: HBoxContainer, heading: String, share: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.07, 0.11, 0.86)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = share
	panel.clip_contents = true
	body.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var head := Label.new()
	UiTheme.hud_text(head, 15, UiTheme.TEXT_DIM)
	head.text = heading
	head.clip_text = true
	column.add_child(head)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	return list

func _refresh() -> void:
	_gold_badge.set_amount(GameState.gold)
	for list: VBoxContainer in [_stock, _bag]:
		for child: Node in list.get_children():
			list.remove_child(child)
			child.queue_free()
	var best := Potions.best_tier()
	for kind: String in Potions.KINDS:
		# Найкращий доступний ярус, попередній (дешевший) і наступний — замкнений.
		for tier in range(maxi(best - 1, 0), mini(best + 2, Potions.TIER_LEVELS.size())):
			_stock.add_child(_stock_row(Potions.make_id(kind, tier)))
	var owned := Potions.owned()
	if owned.is_empty():
		var empty := Label.new()
		UiTheme.hud_text(empty, 15, UiTheme.TEXT_DIM)
		empty.text = "Порожньо. Купи зілля — воно саме стане в комірку."
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_bag.add_child(empty)
	for id: String in owned:
		_bag.add_child(_bag_row(id))

func _row(id: String, subtitle: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = ROW_HEIGHT
	row.add_theme_constant_override("separation", 8)
	var icon := PotionIcon.create(id, ICON)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.add_theme_constant_override("separation", 0)
	row.add_child(texts)
	var name_label := Label.new()
	UiTheme.hud_text(name_label, 16, Potions.color(id).lerp(Color.WHITE, 0.45))
	name_label.text = Potions.title(id)
	name_label.clip_text = true
	texts.add_child(name_label)
	var info := Label.new()
	UiTheme.hud_text(info, 13, UiTheme.TEXT_DIM)
	info.text = subtitle
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texts.add_child(info)
	return row

func _button(text: String, width: float, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(width, 46)
	button.add_theme_font_size_override("font_size", 15)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(action)
	return button

func _stock_row(id: String) -> Control:
	var row := _row(id, Potions.description(id))
	var locked := GameState.hero_level < Potions.level_needed(id)
	var button := _button(Loc.t("З %d рівня") % Potions.level_needed(id) if locked else Loc.t("%d зол.") % Potions.price(id), 118.0,
		func() -> void:
			var problem := Potions.buy_problem(id)
			if problem.is_empty():
				Potions.buy(id)
				_status.text = Loc.t("Куплено: %s") % Potions.title(id)
				AudioManager.play(&"pickup")
			else:
				_status.text = problem
			_refresh())
	button.disabled = locked
	row.add_child(button)
	if locked:
		row.modulate = Color(1, 1, 1, 0.55)
	return row

func _bag_row(id: String) -> Control:
	var slotted := Potions.slot() == id
	var row := _row(id, "×%d%s" % [Potions.count(id), Loc.t("  •  у комірці") if slotted else ""])
	if not slotted:
		row.add_child(_button("У комірку", 108.0, func() -> void:
			Potions.set_slot(id)
			_status.text = Loc.t("У комірці: %s") % Potions.title(id)
			_refresh()))
	row.add_child(_button(Loc.t("Продати +%d") % Potions.sell_price(id), 124.0, func() -> void:
		Potions.sell(id)
		_status.text = Loc.t("Продано: %s") % Potions.title(id)
		_refresh()))
	return row
