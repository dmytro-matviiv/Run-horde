extends Control
class_name NpcDialog

## Розмова з NPC — вузьке вікно біля лівого краю, як в Albion: герой і світ лишаються
## видимими. Згори — житель і назва завдання, посередині — що він каже, цілі й нагорода,
## унизу — кнопки дій. Хрестик закриває розмову ("bye").
## Хто що каже й які кнопки — вирішує відкритий світ (або старий Прихисток).

signal choice_made(id: String)
## Гравець обрав річ у вікні нагороди (індекс у списку «на вибір»).
signal pick_changed(index: int)

const WIDTH := 384.0
const MARGIN := 10.0
const PORTRAIT_SIZE := 58.0
const SLOT := Vector2(60, 76)
const PORTRAIT_DIR := "res://assets/ui/kit/portraits/"
const CLOSE_ICON := "res://assets/ui/kit/btn_close.png"

## Яку річ обрано серед нагород «на вибір» (-1 — ще ні).
var picked := -1

var _panel: PanelContainer
var _portrait: TextureRect
var _name: Label
var _subtitle: Label
var _scroll: ScrollContainer
var _body: VBoxContainer
var _text: Label
var _goals: VBoxContainer
var _reward_box: VBoxContainer
var _fixed_row: HFlowContainer
var _choose_box: VBoxContainer
var _choose_row: HBoxContainer
var _pick_info: Label
var _footer: VBoxContainer
var _pick_buttons: Array[Button] = []
var _pick_texts: Array[String] = []

## Портрет жителя (знятий із його ж 3D-моделі) у золотому медальйоні.
static func portrait_of(npc_id: StringName) -> Texture2D:
	var path := PORTRAIT_DIR + String(npc_id) + ".png"
	return load(path) if ResourceLoader.exists(path) else null

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.15)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiTheme.panel_box_compact())
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = MARGIN
	_panel.offset_right = MARGIN + WIDTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_panel.add_child(column)
	column.add_child(_build_header())
	var rule := ColorRect.new()
	rule.color = Color(UiTheme.GOLD, 0.45)
	rule.custom_minimum_size = Vector2(0, 2)
	column.add_child(rule)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 7)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)
	_text = _label(14, UiTheme.TEXT)
	_body.add_child(_text)
	_goals = VBoxContainer.new()
	_goals.add_theme_constant_override("separation", 1)
	_body.add_child(_goals)
	_reward_box = VBoxContainer.new()
	_reward_box.add_theme_constant_override("separation", 4)
	_reward_box.visible = false
	_body.add_child(_reward_box)
	var fixed_label := _label(14, UiTheme.GOLD)
	fixed_label.text = "Нагорода"
	_reward_box.add_child(fixed_label)
	_fixed_row = HFlowContainer.new()
	_fixed_row.add_theme_constant_override("h_separation", 6)
	_fixed_row.add_theme_constant_override("v_separation", 5)
	_reward_box.add_child(_fixed_row)
	_choose_box = VBoxContainer.new()
	_choose_box.add_theme_constant_override("separation", 4)
	_reward_box.add_child(_choose_box)
	var choose_label := _label(14, UiTheme.GOLD)
	choose_label.text = "Обери одну річ"
	_choose_box.add_child(choose_label)
	_choose_row = HBoxContainer.new()
	_choose_row.add_theme_constant_override("separation", 8)
	_choose_box.add_child(_choose_row)
	_pick_info = _label(13, Color(0.85, 0.95, 0.8))
	_choose_box.add_child(_pick_info)
	_footer = VBoxContainer.new()
	_footer.add_theme_constant_override("separation", 6)
	column.add_child(_footer)
	_body.minimum_size_changed.connect(_fit_later)

func _build_header() -> Control:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(PORTRAIT_SIZE, PORTRAIT_SIZE)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_portrait)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(names)
	_name = _label(19, UiTheme.GOLD)
	names.add_child(_name)
	_subtitle = _label(13, Color(0.88, 0.9, 0.82))
	names.add_child(_subtitle)
	var close := Button.new()
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(38, 38)
	close.icon = load(CLOSE_ICON)
	close.expand_icon = true
	for state: String in ["normal", "hover", "pressed", "focus"]:
		close.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close.pressed.connect(func() -> void: choice_made.emit("bye"))
	header.add_child(close)
	return header

## Напис із переносом по словах: так нічого не вилазить за вузьке вікно.
func _label(size: int, color: Color) -> Label:
	var label := Label.new()
	UiTheme.hud_text(label, size, color)
	label.add_theme_constant_override("outline_size", 5)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

## Показати репліку й кнопки: choices — [[id, напис, головна?], ...].
## quest — {"title", "note", "goals": [[напис, зроблено, треба], ...]} (коли мова про завдання).
func show_line(speaker: String, text: String, choices: Array, npc_id: StringName = &"", quest: Dictionary = {}) -> void:
	_portrait.texture = portrait_of(npc_id)
	_portrait.visible = _portrait.texture != null
	_name.text = speaker
	var sub := ""
	if quest.has("title"):
		var note := String(quest.get("note", ""))
		sub = "«%s»" % Loc.t(String(quest.title)) + ("" if note == "" else "\n" + Loc.t(note))
	_subtitle.text = sub
	_subtitle.visible = sub != ""
	_text.text = text
	clear_rewards()
	_show_goals(quest.get("goals", []))
	_show_buttons(choices)
	_scroll.scroll_vertical = 0
	visible = true
	_fit_later()

func _show_goals(goals: Array) -> void:
	_clear(_goals)
	_goals.visible = not goals.is_empty()
	if goals.is_empty():
		return
	var head := _label(14, UiTheme.GOLD)
	head.text = "Мета"
	_goals.add_child(head)
	for goal: Array in goals:
		var have := int(goal[1])
		var need := int(goal[2])
		var done := have >= need
		var line := _label(14, Color(0.6, 1.0, 0.6) if done else UiTheme.TEXT)
		# have < 0 — завдання ще не взяте: показуємо лише, скільки треба.
		var count := ""
		if need > 1:
			count = "  ×%d" % need if have < 0 else "  %d / %d" % [have, need]
		line.text = ("✔ " if done else "• ") + Loc.t(String(goal[0])) + count
		_goals.add_child(line)

## Головна кнопка — на всю ширину, решта — поруч під нею (багато — сіткою по дві).
## «До побачення» заміняє хрестик, тож лишається лише тоді, коли інших кнопок немає.
func _show_buttons(choices: Array) -> void:
	_clear(_footer)
	var shown: Array = choices.filter(func(c: Array) -> bool: return String(c[0]) != "bye")
	if shown.is_empty():
		shown = choices
	var main: Array = []
	var rest: Array = []
	for choice: Array in shown:
		if main.is_empty() and choice.size() > 2 and choice[2]:
			main = choice
		else:
			rest.append(choice)
	if not main.is_empty():
		_footer.add_child(_button(main, true))
	if not rest.is_empty():
		var row: Container
		if rest.size() > 3:
			var grid := GridContainer.new()
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", 6)
			grid.add_theme_constant_override("v_separation", 6)
			row = grid
		else:
			var box := HBoxContainer.new()
			box.add_theme_constant_override("separation", 6)
			row = box
		_footer.add_child(row)
		for choice: Array in rest:
			row.add_child(_button(choice, false))

func _button(choice: Array, primary: bool) -> Button:
	var button := Button.new()
	button.text = String(choice[1])
	button.custom_minimum_size = Vector2(0, 42 if primary else 38)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 17 if primary else 15)
	if primary:
		UiTheme.art_primary(button)
	else:
		UiTheme.art_secondary(button)
	button.pressed.connect(func() -> void: choice_made.emit(String(choice[0])))
	return button

## --- Нагорода ---

func clear_rewards() -> void:
	picked = -1
	_reward_box.visible = false
	_clear(_fixed_row)
	_clear(_choose_row)
	_pick_buttons.clear()
	_pick_texts.clear()
	_pick_info.text = ""

static func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

## Показати нагороду завдання: entries — QuestBook.reward_entries(). Річ «на вибір» обирається дотиком.
func show_rewards(entries: Dictionary) -> void:
	clear_rewards()
	for entry: Dictionary in entries.get("fixed", []):
		_fixed_row.add_child(_chip(entry))
	var choose: Array = entries.get("choose", [])
	_choose_box.visible = not choose.is_empty()
	var group := ButtonGroup.new()
	for i in choose.size():
		var slot := _slot(choose[i], i)
		slot.button_group = group
		_choose_row.add_child(slot)
		_pick_buttons.append(slot)
	if not choose.is_empty():
		_pick_info.text = "Торкнись речі, щоб побачити, що вона дає."
	_reward_box.visible = true
	_fit_later()

## Значок нагороди: картинка й коротке число чи назва в одному рядку.
func _chip(entry: Dictionary) -> Control:
	var icon: Texture2D = null
	var text := ""
	var color := Color(0.8, 0.8, 0.8)
	match String(entry.kind):
		"gold":
			icon = ArtSlots.currency_icon(&"gold")
			text = UiTheme.format_amount(int(entry.amount))
			color = UiTheme.currency_color(&"gold")
		"gems":
			icon = ArtSlots.currency_icon(&"gem")
			text = UiTheme.format_amount(int(entry.amount))
			color = UiTheme.currency_color(&"gem")
		"xp":
			icon = ArtSlots.kit_icon("meta_start_level")
			text = Loc.t("%d досвіду") % int(entry.amount)
			color = Color(0.6, 0.9, 1.0)
		"random":
			icon = ArtSlots.kit_icon("menu_chest")
			text = "випадкова річ"
			color = ItemDb.RARITY_COLORS.get(entry.rarity, color)
		"jewel":
			icon = ArtSlots.kit_icon("item_ring_sage")
			text = "прикраса"
			color = ItemDb.RARITY_COLORS.get(entry.rarity, color)
		"potion":
			text = "%s ×%d" % [Potions.title(String(entry.id)), int(entry.amount)]
			color = Potions.color(String(entry.id))
		"boon":
			icon = ArtSlots.kit_icon("boon_" + String(entry.id))
			text = String(Boons.BOONS.get(entry.id, {}).get("title", "підготовка"))
			color = UiTheme.GOLD
		_:
			var item := ItemDb.roll(String(entry.base), String(entry.rarity), ItemDb.item_level())
			icon = ItemDb.icon_of(item)
			text = ItemDb.title_of(item)
			color = ItemDb.color_of(item)
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.06, 0.1, 0.72)
	style.set_corner_radius_all(9)
	style.set_border_width_all(2)
	style.border_color = color.darkened(0.35)
	style.content_margin_left = 6
	style.content_margin_right = 9
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	chip.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	chip.add_child(row)
	if String(entry.kind) == "potion":
		row.add_child(PotionIcon.create(String(entry.id), 28.0))
	else:
		var picture := TextureRect.new()
		picture.texture = icon
		picture.custom_minimum_size = Vector2(28, 28)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(picture)
	var label := Label.new()
	UiTheme.hud_text(label, 15, color.lerp(Color.WHITE, 0.35))
	label.add_theme_constant_override("outline_size", 5)
	label.text = text
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	return chip

## Клітинка речі на вибір: картинка і для кого вона.
func _slot(entry: Dictionary, index: int) -> Button:
	var item := ItemDb.roll(String(entry.base), String(entry.rarity), ItemDb.item_level())
	var base := ItemDb.base_of(item)
	var hero_class := String(ItemDb.CLASSES.get(base.get("class", "any"), ""))
	var color := ItemDb.color_of(item)
	var button := Button.new()
	button.custom_minimum_size = SLOT
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = ItemDb.title_of(item)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.09, 0.07, 0.11, 0.85)
	normal.border_color = color.darkened(0.3)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(9)
	var selected := normal.duplicate() as StyleBoxFlat
	selected.bg_color = Color(0.34, 0.25, 0.07, 0.95)
	selected.border_color = UiTheme.GOLD
	selected.set_border_width_all(3)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", normal)
	button.add_theme_stylebox_override("pressed", selected)
	button.add_theme_stylebox_override("hover_pressed", selected)
	var picture := TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture = ItemDb.icon_of(item)
	picture.position = Vector2(5, 4)
	picture.size = Vector2(SLOT.x - 10.0, 50)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(picture)
	var caption := Label.new()
	UiTheme.hud_text(caption, 11, Color(0.86, 0.86, 0.9))
	caption.add_theme_constant_override("outline_size", 4)
	caption.text = hero_class
	caption.clip_text = true
	caption.position = Vector2(1, 55)
	caption.size = Vector2(SLOT.x - 2.0, 18)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(caption)
	var title := ItemDb.title_of(item) + ("" if hero_class == "" else " · " + Loc.t(hero_class))
	_pick_texts.append(title + "\n" + _item_details(item))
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
		parts.append("%s +%d%s" % [Loc.t(String(info.title)), int(stats[stat]), Loc.t(String(info.suffix))])
	var base := ItemDb.base_of(item)
	var set_id := String(base.get("set", ""))
	var text := ", ".join(parts)
	if set_id != "" and ItemDb.SETS.has(set_id):
		text += Loc.t(". Набір «%s»") % Loc.t(String(ItemDb.SETS[set_id].title))
	return text

## --- Висота ---

func _fit_later() -> void:
	_fit.call_deferred()

## Висота — за вмістом, але не вище за екран: довгий текст гортається, кнопки лишаються.
func _fit() -> void:
	if not is_inside_tree():
		return
	var box := _panel.get_theme_stylebox("panel")
	var column := _panel.get_child(0) as VBoxContainer
	var gap := float(column.get_theme_constant("separation"))
	var fixed := box.get_margin(SIDE_TOP) + box.get_margin(SIDE_BOTTOM)
	for child: Node in column.get_children():
		if child != _scroll and (child as Control).visible:
			fixed += (child as Control).get_combined_minimum_size().y + gap
	var room := get_viewport_rect().size.y - MARGIN * 2.0 - fixed
	var wanted := minf(_body.get_combined_minimum_size().y, maxf(room, 60.0))
	if absf(_scroll.custom_minimum_size.y - wanted) > 0.5:
		_scroll.custom_minimum_size.y = wanted
