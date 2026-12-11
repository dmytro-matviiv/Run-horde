class_name AchievementsDialog
extends OrnateDialog

## Список досягнень: назва, що зробити, смужка поступу; здобуті — золоті.

func _init() -> void:
	super("Досягнення", null, UiTheme.GOLD, 640.0)
	process_mode = Node.PROCESS_MODE_ALWAYS
	Achievements.sync(false)
	add_text(Loc.t("Здобуто %d із %d") % [Achievements.done_count(), Achievements.LIST.size()], 16)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(600, 380)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	for entry: Dictionary in Achievements.LIST:
		list.add_child(_card(entry))
	add_button("Закрити", false)

func _card(entry: Dictionary) -> Control:
	var done := Achievements.is_done(entry.id)
	var goal := int(entry.goal)
	var now := goal if done else mini(Achievements.value(entry.stat), goal)
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_PASS   # щоб список тягнувся пальцем
	var box := UiTheme.make_box(Color(0.1, 0.06, 0.1, 0.75), 10, 2, UiTheme.GOLD if done else Color(1, 1, 1, 0.14))
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 6
	box.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(column)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(head)
	var title := _line(String(entry.title), 18, UiTheme.GOLD if done else UiTheme.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var progress := _line("Здобуто" if done else "%s / %s" % [UiTheme.format_amount(now), UiTheme.format_amount(goal)],
		15, Color(0.6, 0.95, 0.55) if done else UiTheme.TEXT_DIM)
	head.add_child(progress)
	column.add_child(_line(String(entry.text), 14, UiTheme.TEXT_DIM))
	var bar := UiTheme.make_bar(UiTheme.GOLD if done else Color(0.45, 0.65, 1.0), Vector2(0, 8))
	bar.max_value = goal
	bar.value = now
	column.add_child(bar)
	return card

func _line(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", UiTheme.font(800 if size >= 18 else 700))
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		close()
