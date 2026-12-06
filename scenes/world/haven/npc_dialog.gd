extends Control
class_name NpcDialog

## Розмова з NPC: панель унизу екрана — ім'я, що він каже, і кнопки дій
## ("Обрати героя", "Взяти завдання", "Здати завдання", "До побачення").
## Хто що каже й які кнопки — вирішує Прихисток (haven.gd).

signal choice_made(id: String)
## Гравець обрав річ у вікні нагороди (індекс у списку «на вибір»).
signal pick_changed(index: int)

const BOX_WIDTH := 820.0
const PORTRAIT_SIZE := 132.0
const PORTRAIT_DIR := "res://assets/ui/kit/portraits/"

var _name: Label
var _text: Label
var _buttons: HFlowContainer
var _portrait: TextureRect
var _panel: PanelContainer
## Яку річ обрано серед нагород «на вибір» (-1 — ще ні).
var picked := -1
var _reward_box: VBoxContainer
var _fixed_row: HFlowContainer
var _choose_label: Label
var _choose_row: HFlowContainer
var _pick_info: Label
var _pick_buttons: Array[Button] = []
var _pick_texts: Array[String] = []

## Портрет жителя (знятий із його ж 3D-моделі) у золотому медальйоні.
static func portrait_of(npc_id: StringName) -> Texture2D:
	var path := PORTRAIT_DIR + String(npc_id) + ".png"
	return load(path) if ResourceLoader.exists(path) else null

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Затемнення знизу: розмова — на першому плані, світ — тлом.
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.25)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var panel := PanelContainer.new()
	_panel = panel
	panel.add_theme_stylebox_override("panel", UiTheme.panel_box(UiTheme.ACCENT))
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -BOX_WIDTH * 0.5
	panel.offset_right = BOX_WIDTH * 0.5
	panel.offset_bottom = -18.0
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	panel.add_child(row)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(PORTRAIT_SIZE, PORTRAIT_SIZE)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(_portrait)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)
	_name = Label.new()
	UiTheme.hud_text(_name, 24, UiTheme.GOLD)
	column.add_child(_name)
	_text = Label.new()
	UiTheme.hud_text(_text, 19, UiTheme.TEXT)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(BOX_WIDTH - 60.0 - PORTRAIT_SIZE - 16.0, 0)
	column.add_child(_text)
	# Нагорода за завдання: що дадуть і (за потреби) що обрати — іконками.
	_reward_box = VBoxContainer.new()
	_reward_box.add_theme_constant_override("separation", 6)
	_reward_box.visible = false
	column.add_child(_reward_box)
	var fixed_label := Label.new()
	UiTheme.hud_text(fixed_label, 16, UiTheme.GOLD)
	fixed_label.text = "Нагорода:"
	_reward_box.add_child(fixed_label)
	_fixed_row = HFlowContainer.new()
	_fixed_row.add_theme_constant_override("h_separation", 10)
	_fixed_row.add_theme_constant_override("v_separation", 6)
	_reward_box.add_child(_fixed_row)
	_choose_label = Label.new()
	UiTheme.hud_text(_choose_label, 16, UiTheme.GOLD)
	_choose_label.text = "Обери одну річ:"
	_reward_box.add_child(_choose_label)
	_choose_row = HFlowContainer.new()
	_choose_row.add_theme_constant_override("h_separation", 10)
	_choose_row.add_theme_constant_override("v_separation", 6)
	_reward_box.add_child(_choose_row)
	_pick_info = Label.new()
	UiTheme.hud_text(_pick_info, 15, Color(0.85, 0.95, 0.8))
	_pick_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pick_info.custom_minimum_size = Vector2(BOX_WIDTH - 60.0 - PORTRAIT_SIZE - 16.0, 0)
	_reward_box.add_child(_pick_info)
	# Кнопки переносяться на новий рядок, якщо не влазять (довгі нагороди).
	_buttons = HFlowContainer.new()
	_buttons.add_theme_constant_override("h_separation", 14)
	_buttons.add_theme_constant_override("v_separation", 8)
	_buttons.alignment = FlowContainer.ALIGNMENT_END
	column.add_child(_buttons)

## Показати репліку й кнопки: choices — [[id, напис, головна?], ...].
func show_line(speaker: String, text: String, choices: Array, npc_id: StringName = &"") -> void:
	_portrait.texture = portrait_of(npc_id)
	_portrait.visible = _portrait.texture != null
	_name.text = speaker
	_text.text = text
	# Панель не ширша за екран (вузькі телефони, вікно на ПК).
	var width := minf(BOX_WIDTH, get_viewport_rect().size.x - 32.0)
	_panel.offset_left = -width * 0.5
	_panel.offset_right = width * 0.5
	var portrait_space := (PORTRAIT_SIZE + 16.0) if _portrait.visible else 0.0
	_text.custom_minimum_size.x = width - 60.0 - portrait_space
	clear_rewards()
	for child in _buttons.get_children():
		child.queue_free()
	for choice: Array in choices:
		var button := Button.new()
		button.text = choice[1]
		button.custom_minimum_size = Vector2(170, 52)
		button.add_theme_font_size_override("font_size", 18 if String(choice[1]).length() < 30 else 15)
		if choice.size() > 2 and choice[2]:
			UiTheme.art_primary(button)
		else:
			UiTheme.art_secondary(button)
		button.pressed.connect(func() -> void: choice_made.emit(String(choice[0])))
		_buttons.add_child(button)
	visible = true

## --- Нагорода іконками ---

func clear_rewards() -> void:
	picked = -1
	_reward_box.visible = false
	for child in _fixed_row.get_children():
		child.queue_free()
	for child in _choose_row.get_children():
		child.queue_free()
	_pick_buttons.clear()
	_pick_texts.clear()
	_pick_info.text = ""

## Показати нагороду завдання: entries — QuestBook.reward_entries(). Річ «на вибір» обирається дотиком.
func show_rewards(entries: Dictionary) -> void:
	clear_rewards()
	for entry: Dictionary in entries.get("fixed", []):
		_fixed_row.add_child(_reward_tile(entry, false, -1))
	var choose: Array = entries.get("choose", [])
	_choose_label.visible = not choose.is_empty()
	_choose_row.visible = not choose.is_empty()
	_pick_info.visible = not choose.is_empty()
	var group := ButtonGroup.new()
	for i in choose.size():
		var tile := _reward_tile(choose[i], true, i)
		(tile as Button).button_group = group
		_choose_row.add_child(tile)
		_pick_buttons.append(tile as Button)
	if not choose.is_empty():
		_pick_info.text = "Торкнись речі, щоб побачити, що вона дає."
	_reward_box.visible = true

## Одна плитка нагороди: іконка, назва, підпис. selectable — річ на вибір (перемикач).
func _reward_tile(entry: Dictionary, selectable: bool, index: int) -> Control:
	var icon: Texture2D = null
	var title := ""
	var sub := ""
	var color := Color(0.8, 0.8, 0.8)
	var details := ""
	match String(entry.kind):
		"gold":
			icon = ArtSlots.currency_icon(&"gold")
			title = "%d" % int(entry.amount)
			sub = "золота"
			color = UiTheme.currency_color(&"gold")
		"gems":
			icon = ArtSlots.currency_icon(&"gems")
			title = "%d" % int(entry.amount)
			sub = "гемів"
			color = UiTheme.currency_color(&"gems")
		"xp":
			icon = ArtSlots.kit_icon("meta_start_level")
			title = "%d" % int(entry.amount)
			sub = "досвіду"
			color = Color(0.6, 0.9, 1.0)
		"random":
			icon = ArtSlots.kit_icon("menu_chest")
			title = "Річ"
			sub = "випадкова (%s+)" % String(ItemDb.RARITY_TITLES.get(entry.rarity, "")).to_lower()
			color = ItemDb.RARITY_COLORS.get(entry.rarity, color)
		"boon":
			icon = ArtSlots.kit_icon("boon_" + String(entry.id))
			title = "Підготовка"
			sub = String(Boons.BOONS.get(entry.id, {}).get("title", ""))
			color = UiTheme.GOLD
		_:
			var item := ItemDb.roll(String(entry.base), String(entry.rarity), ItemDb.item_level())
			icon = ItemDb.icon_of(item)
			title = ItemDb.title_of(item)
			var base := ItemDb.base_of(item)
			sub = String(ItemDb.CLASSES.get(base.get("class", "any"), ""))
			color = ItemDb.color_of(item)
			details = _item_details(item)
	var button := Button.new()
	button.custom_minimum_size = Vector2(112, 124) if selectable else Vector2(86, 104)
	button.toggle_mode = selectable
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP if selectable else Control.MOUSE_FILTER_IGNORE
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.1, 0.07, 0.12, 0.85)
	normal.border_color = color.darkened(0.35)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(8)
	var selected := normal.duplicate() as StyleBoxFlat
	selected.bg_color = Color(0.28, 0.2, 0.08, 0.95)
	selected.border_color = UiTheme.GOLD
	selected.set_border_width_all(4)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", normal)
	button.add_theme_stylebox_override("pressed", selected)
	button.add_theme_stylebox_override("hover_pressed", selected)
	button.add_theme_stylebox_override("disabled", normal)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 1)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	button.add_child(column)
	var picture := TextureRect.new()
	picture.texture = icon
	picture.custom_minimum_size = Vector2(60, 60) if selectable else Vector2(46, 46)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(picture)
	var title_label := Label.new()
	UiTheme.hud_text(title_label, 14 if selectable else 15, color.lerp(Color.WHITE, 0.35))
	title_label.text = title
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(title_label)
	if sub != "":
		var sub_label := Label.new()
		UiTheme.hud_text(sub_label, 12, Color(0.8, 0.8, 0.85))
		sub_label.text = sub
		sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(sub_label)
	if selectable:
		_pick_texts.append("%s (%s). %s" % [title, sub, details])
		button.pressed.connect(func() -> void: _on_pick(index))
	return button

func _on_pick(index: int) -> void:
	picked = index
	if index >= 0 and index < _pick_texts.size():
		_pick_info.text = _pick_texts[index]
	pick_changed.emit(index)

## Що дає річ: «Броня 5, Здоров'я 6».
func _item_details(item: Dictionary) -> String:
	var parts := PackedStringArray()
	var stats: Dictionary = item.get("stats", {})
	for stat: String in stats:
		var info: Dictionary = ItemDb.STATS.get(stat, {})
		if info.is_empty():
			continue
		parts.append("%s +%d%s" % [String(info.title), int(stats[stat]), String(info.suffix)])
	var base := ItemDb.base_of(item)
	var set_id := String(base.get("set", ""))
	var text := ", ".join(parts)
	if set_id != "" and ItemDb.SETS.has(set_id):
		text += ". Частина набору «%s»" % String(ItemDb.SETS[set_id].title)
	return text
