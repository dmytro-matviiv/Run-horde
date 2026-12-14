extends Control
class_name QuestJournal

## ЖУРНАЛ ЗАВДАНЬ. Дві частини: «Взято» (цілі з лічильниками, нагорода, кнопки «Стежити»
## й «Відмовитись») та «Можна взяти» (у кого, де, за що) — щоб було видно, куди йти далі.
## «Показати шлях» — до цього завдання веде золота стрілка.

signal closed
signal track_changed(quest_id: String)

const BOX_WIDTH := 900.0
const SMALL_ICON := 30.0
const OFFER_TEXT_LIMIT := 150

var tracked := ""
## Дає рядок «Куди: 25 м на захід» для взятого завдання (ставить відкритий світ).
var where_of := Callable()
var _list: VBoxContainer
var _title: Label
var _armed := ""

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.panel_box())
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -BOX_WIDTH * 0.5
	panel.offset_right = BOX_WIDTH * 0.5
	panel.offset_top = 18.0
	panel.offset_bottom = -18.0
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	_title = Label.new()
	UiTheme.hud_text(_title, 28, UiTheme.GOLD)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	var close := Button.new()
	close.text = "Закрити"
	close.custom_minimum_size = Vector2(150, 46)
	close.add_theme_font_size_override("font_size", 19)
	UiTheme.art_secondary(close)
	close.pressed.connect(close_journal)
	header.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 10)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	GameState.quests_changed.connect(refresh)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_journal()

func close_journal() -> void:
	closed.emit()
	queue_free()

# --- наповнення ---

func refresh() -> void:
	if not is_inside_tree() and _list == null:
		return
	for child in _list.get_children():
		child.queue_free()
	var active: Array = []
	for quest: Dictionary in QuestBook.active_quests():
		active.append(quest)
	active.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := 0 if QuestBook.state_of(String(a.id)) == "ready" else 1
		var rb := 0 if QuestBook.state_of(String(b.id)) == "ready" else 1
		if String(a.id) == tracked:
			ra = -1
		if String(b.id) == tracked:
			rb = -1
		# Розділ сюжету — перший серед решти.
		if ra == 1 and a.get("story", false):
			ra = 0
		if rb == 1 and b.get("story", false):
			rb = 0
		if ra != rb:
			return ra < rb
		return int(a.get("lv", 1)) < int(b.get("lv", 1)))
	_title.text = Loc.t("Журнал завдань   %d / %d") % [active.size(), QuestBook.MAX_ACTIVE]
	_add_heading("Взяті завдання")
	if active.is_empty():
		_add_note("Поки порожньо. Поговори з жителями — над головою того, у кого є справа, світиться знак «!».")
	for quest: Dictionary in active:
		_list.add_child(_card(quest, "ready" if QuestBook.state_of(String(quest.id)) == "ready" else "active"))
	var offers: Array = []
	for quest: Dictionary in QuestBook.all_quests():
		if QuestBook.is_available(quest) and WorldNpcs.present(quest.giver):
			offers.append(quest)
	offers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.get("story", false) != b.get("story", false):
			return a.get("story", false)
		if int(a.get("lv", 1)) != int(b.get("lv", 1)):
			return int(a.get("lv", 1)) < int(b.get("lv", 1))
		return String(a.id) < String(b.id))
	_add_heading(Loc.t("Можна взяти (%d)") % offers.size())
	if offers.is_empty():
		_add_note("Усе, що відкрите для твого рівня, вже взято. Виросту — з'являться нові справи.")
	for quest: Dictionary in offers:
		_list.add_child(_card(quest, "offer"))
	var done := 0
	for id: String in GameState.quests:
		if String(GameState.quests[id].get("state", "")) == "done":
			done += 1
	_add_note(Loc.t("Виконано завдань: %d") % done)
	_add_memories()

## Відкриті спогади: кожен можна переглянути ще раз.
func _add_memories() -> void:
	var memories := StoryMemories.unlocked()
	if memories.is_empty():
		return
	_add_heading(Loc.t("Спогади (%d з %d)") % [memories.size(), StoryMemories.TOTAL])
	for id: String in memories:
		var button := Button.new()
		button.text = Loc.t("Пригадати: %s") % Loc.t(StoryMemories.title(id))
		button.custom_minimum_size = Vector2(0, 46)
		button.add_theme_font_size_override("font_size", 18)
		UiTheme.art_secondary(button)
		button.pressed.connect(func() -> void: MemoryScene.play(get_tree().current_scene, id))
		_list.add_child(button)

func _add_heading(text: String) -> void:
	var label := Label.new()
	UiTheme.hud_text(label, 21, UiTheme.ACCENT)
	label.text = text
	_list.add_child(label)

func _add_note(text: String) -> void:
	var label := Label.new()
	UiTheme.hud_text(label, 16, UiTheme.TEXT_DIM)
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(label)

static func _zone_name(id: String) -> String:
	for zone: Dictionary in WorldLayoutData.DATA.zones:
		if String(zone.id) == id:
			return String(zone.name)
	return ""

## Картка одного завдання: mode — "active", "ready" або "offer".
func _card(quest: Dictionary, mode: String) -> Control:
	var id := String(quest.id)
	var box := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.07, 0.12, 0.85)
	style.set_corner_radius_all(8)
	style.set_border_width_all(2)
	style.border_color = Color(0.4, 0.3, 0.2)
	if mode == "ready":
		style.border_color = Color(0.4, 0.85, 0.45)
	elif id == tracked and mode != "offer":
		style.border_color = UiTheme.GOLD
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	box.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	box.add_child(column)
	if quest.get("story", false):
		var chapter := Label.new()
		UiTheme.hud_text(chapter, 14, Color(0.6, 0.95, 0.85))
		chapter.text = StoryChapters.chapter_title(quest)
		column.add_child(chapter)
	# назва й рівень
	var head := HBoxContainer.new()
	column.add_child(head)
	var title := Label.new()
	UiTheme.hud_text(title, 21, UiTheme.GOLD if mode != "offer" else UiTheme.TEXT)
	title.text = ("◆ " if id == tracked and mode != "offer" else "") + String(quest.title)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var level := Label.new()
	UiTheme.hud_text(level, 15, UiTheme.TEXT_DIM)
	level.text = Loc.t("рівень %d") % int(quest.get("lv", 1))
	head.add_child(level)
	# де й у кого
	var role: Dictionary = HavenNpc.ROLES.get(quest.giver, {})
	var where := PackedStringArray()
	var zone := _zone_name(String(quest.get("zone", "")))
	if zone != "":
		where.append(Loc.t("Де: ") + Loc.t(zone))
	where.append(Loc.t("Дає: ") + Loc.t(String(role.get("name", "житель"))))
	var meta := Label.new()
	UiTheme.hud_text(meta, 14, UiTheme.TEXT_DIM)
	meta.text = " · ".join(where)
	column.add_child(meta)
	if mode == "offer":
		var blurb := Label.new()
		UiTheme.hud_text(blurb, 15, UiTheme.TEXT)
		blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		blurb.text = _short(String(quest.text))
		column.add_child(blurb)
	elif mode == "ready":
		var line := Label.new()
		UiTheme.hud_text(line, 16, Color(0.6, 1.0, 0.6))
		line.text = Loc.t("✔ Усе виконано — повернись %s") % Loc.t(String(HavenNpc.ROLES.get(QuestBook.turn_of(quest), {}).get("to", "до жителя")))
		column.add_child(line)
	else:
		for i in (quest.objectives as Array).size():
			var objective: Dictionary = quest.objectives[i]
			var have := QuestBook.objective_progress(id, i)
			var need := int(objective.count)
			var done := have >= need
			var line := Label.new()
			UiTheme.hud_text(line, 16, Color(0.6, 1.0, 0.6) if done else UiTheme.TEXT)
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			line.text = ("✔ " if done else "• ") + Loc.t(String(objective.label)) + ("" if need == 1 else "   %d / %d" % [have, need])
			column.add_child(line)
		if where_of.is_valid():
			var way_text := String(where_of.call(quest))
			if way_text != "":
				var way := Label.new()
				UiTheme.hud_text(way, 16, Color(1.0, 0.82, 0.36))
				way.text = way_text
				column.add_child(way)
		var hint := Label.new()
		UiTheme.hud_text(hint, 14, UiTheme.TEXT_DIM)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.text = String(quest.get("wait", ""))
		if hint.text != "":
			column.add_child(hint)
	column.add_child(_rewards(quest))
	if mode != "offer":
		var buttons := HBoxContainer.new()
		buttons.add_theme_constant_override("separation", 12)
		buttons.alignment = BoxContainer.ALIGNMENT_END
		column.add_child(buttons)
		var follow := Button.new()
		follow.custom_minimum_size = Vector2(170, 44)
		follow.add_theme_font_size_override("font_size", 17)
		if id == tracked:
			follow.text = "Веду туди ✔"
			UiTheme.art_primary(follow)
		else:
			follow.text = "Показати шлях"
			UiTheme.art_secondary(follow)
		follow.pressed.connect(func() -> void:
			tracked = id
			track_changed.emit(id)
			refresh())
		buttons.add_child(follow)
		var drop := Button.new()
		drop.custom_minimum_size = Vector2(190, 44)
		drop.add_theme_font_size_override("font_size", 17)
		drop.text = "Точно відмовитись?" if _armed == id else "Відмовитись"
		UiTheme.art_secondary(drop)
		drop.pressed.connect(func() -> void: _on_drop(id))
		buttons.add_child(drop)
	return box

func _on_drop(id: String) -> void:
	if _armed != id:
		_armed = id
		refresh()
		get_tree().create_timer(3.0).timeout.connect(func() -> void:
			if is_instance_valid(self) and _armed == id:
				_armed = ""
				refresh())
		return
	_armed = ""
	if tracked == id:
		tracked = ""
		track_changed.emit("")
	QuestBook.abandon(id)

## Перше речення (або початок) тексту пропозиції.
static func _short(text: String) -> String:
	var cut := text.find(". ")
	var first := text if cut < 0 else text.substr(0, cut + 1)
	if first.length() > OFFER_TEXT_LIMIT:
		first = first.substr(0, OFFER_TEXT_LIMIT).strip_edges() + "…"
	return first

## Рядок нагороди значками: золото, гем, досвід, речі; «на вибір» — іконки варіантів.
func _rewards(quest: Dictionary) -> Control:
	var entries := QuestBook.reward_entries(quest)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 14)
	row.add_theme_constant_override("v_separation", 4)
	for entry: Dictionary in entries.fixed:
		match String(entry.kind):
			"gold":
				row.add_child(_chip(ArtSlots.currency_icon(&"gold"), str(int(entry.amount)), UiTheme.currency_color(&"gold")))
			"gems":
				row.add_child(_chip(ArtSlots.currency_icon(&"gem"), str(int(entry.amount)), UiTheme.currency_color(&"gem")))
			"xp":
				row.add_child(_chip(ArtSlots.kit_icon("meta_start_level"), Loc.t("%d досвіду") % int(entry.amount), Color(0.6, 0.9, 1.0)))
			"random":
				row.add_child(_chip(ArtSlots.kit_icon("menu_chest"), "випадкова річ", ItemDb.RARITY_COLORS.get(entry.rarity, Color.WHITE)))
			"jewel":
				row.add_child(_chip(ArtSlots.kit_icon("item_ring_sage"), "прикраса", ItemDb.RARITY_COLORS.get(entry.rarity, Color.WHITE)))
			"boon":
				row.add_child(_chip(ArtSlots.kit_icon("boon_" + String(entry.id)), "підготовка до походу", UiTheme.GOLD))
			"potion":
				var brew := Label.new()
				UiTheme.hud_text(brew, 16, Potions.color(String(entry.id)).lerp(Color.WHITE, 0.3))
				brew.text = "%d × %s" % [int(entry.amount), Potions.title(String(entry.id))]
				row.add_child(brew)
			_:
				var item := {"base": entry.base, "rarity": entry.rarity}
				row.add_child(_chip(ItemDb.icon_of(item), String(ItemDb.BASES.get(entry.base, {}).get("title", "річ")), ItemDb.color_of(item)))
	var choose: Array = entries.choose
	if not choose.is_empty():
		var label := Label.new()
		UiTheme.hud_text(label, 15, UiTheme.TEXT_DIM)
		label.text = "на вибір:"
		row.add_child(label)
		for entry: Dictionary in choose:
			var icon := TextureRect.new()
			icon.texture = ItemDb.icon_of({"base": entry.base, "rarity": entry.rarity})
			icon.custom_minimum_size = Vector2(SMALL_ICON, SMALL_ICON)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.tooltip_text = String(ItemDb.BASES.get(entry.base, {}).get("title", ""))
			row.add_child(icon)
	return row

func _chip(icon: Texture2D, text: String, color: Color) -> Control:
	var holder := HBoxContainer.new()
	holder.add_theme_constant_override("separation", 5)
	var picture := TextureRect.new()
	picture.texture = icon
	picture.custom_minimum_size = Vector2(SMALL_ICON, SMALL_ICON)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	holder.add_child(picture)
	var label := Label.new()
	UiTheme.hud_text(label, 16, color.lerp(Color.WHITE, 0.3))
	label.text = text
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.add_child(label)
	return holder
