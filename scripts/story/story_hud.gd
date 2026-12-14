class_name StoryHud
extends CanvasLayer

## Написи й вікна механік сюжету: смужка стану (стеження, варта, облога),
## вибір із кількох відповідей і торги за лист у льоду.

var _status_box: PanelContainer
var _status: Label
var _meter: ProgressBar
var _window: Control

func _ready() -> void:
	layer = 8
	_status_box = PanelContainer.new()
	_status_box.add_theme_stylebox_override("panel", _style(Color(0.08, 0.06, 0.12, 0.82), Color(0.55, 0.45, 0.25)))
	_status_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_status_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_status_box.offset_top = 108.0
	_status_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_box.visible = false
	add_child(_status_box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_box.add_child(column)
	_status = Label.new()
	UiTheme.hud_text(_status, 19, Color(1, 0.95, 0.85))
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_status)
	_meter = ProgressBar.new()
	_meter.custom_minimum_size = Vector2(280, 12)
	_meter.show_percentage = false
	_meter.max_value = 1.0
	_meter.step = 0.001
	_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_meter)

static func _style(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style

## Смужка стану: meter < 0 — без шкали.
func status(text: String, color: Color = Color(1, 0.95, 0.85), meter: float = -1.0) -> void:
	_status_box.visible = text != ""
	_status.text = text
	_status.add_theme_color_override("font_color", color)
	_meter.visible = meter >= 0.0
	if meter >= 0.0:
		_meter.value = clampf(meter, 0.0, 1.0)

func hide_status() -> void:
	_status_box.visible = false

func busy() -> bool:
	return _window != null and is_instance_valid(_window)

func close_window() -> void:
	if busy():
		_window.queue_free()
	_window = null

func _new_window(title: String) -> VBoxContainer:
	close_window()
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0, 0, 0, 0.55)
	add_child(shade)
	_window = shade
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(Color(0.1, 0.07, 0.13, 0.97), UiTheme.GOLD))
	panel.custom_minimum_size = Vector2(620, 0)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var head := Label.new()
	UiTheme.hud_text(head, 26, UiTheme.GOLD)
	head.text = title
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(head)
	return column

func _line(column: VBoxContainer, size: int, color: Color) -> Label:
	var label := Label.new()
	UiTheme.hud_text(label, size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size.x = 580
	column.add_child(label)
	return label

func _button(row: Control, text: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(180, 56)
	button.add_theme_font_size_override("font_size", 20)
	if primary:
		UiTheme.art_primary(button)
	else:
		UiTheme.art_secondary(button)
	row.add_child(button)
	return button

## Вікно з питанням: options — [[id, напис, головна]], done(id).
func choose(title: String, text: String, options: Array, done: Callable) -> void:
	var column := _new_window(title)
	_line(column, 19, UiTheme.TEXT).text = text
	for option: Array in options:
		var button := _button(column, String(option[1]), option.size() > 2 and bool(option[2]))
		button.custom_minimum_size = Vector2(580, 56)
		button.pressed.connect(func() -> void:
			AudioManager.play(&"ui_click")
			close_window()
			done.call(String(option[0])))

var _action_button: Button
var _action_call := Callable()

## Кнопка дії посеред гри (руна «тоді / тепер»).
func action(text: String, pressed: Callable) -> void:
	if _action_button == null:
		_action_button = Button.new()
		_action_button.custom_minimum_size = Vector2(260, 58)
		_action_button.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_action_button.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_action_button.offset_top = 176.0
		_action_button.focus_mode = Control.FOCUS_NONE
		_action_button.add_theme_font_size_override("font_size", 20)
		UiTheme.art_primary(_action_button)
		add_child(_action_button)
		_action_button.pressed.connect(func() -> void:
			if _action_call.is_valid() and not get_tree().paused:
				_action_call.call())
	_action_call = pressed
	_action_button.text = text
	_action_button.visible = true

func hide_action() -> void:
	if _action_button != null:
		_action_button.visible = false

## Горно: вісім ударів у такт. done(якість 0..1; -1 — відклав).
func forge(done: Callable) -> void:
	var column := _new_window(Loc.t("Горно: щит Святослава"))
	var game := ForgeGame.new()
	_window.add_child(game)
	_line(column, 17, UiTheme.TEXT_DIM).text = Loc.t("Бий, коли жарина в золотій смузі. Вісім ударів.")
	var track := Control.new()
	track.custom_minimum_size = Vector2(580, 46)
	column.add_child(track)
	var back := ColorRect.new()
	back.color = Color(0.16, 0.11, 0.12)
	back.size = Vector2(580, 46)
	track.add_child(back)
	var zone := ColorRect.new()
	zone.color = Color(0.95, 0.72, 0.25, 0.75)
	track.add_child(zone)
	var mark := ColorRect.new()
	mark.color = Color(1.0, 0.35, 0.15)
	mark.size = Vector2(10, 46)
	track.add_child(mark)
	var result := _line(column, 24, UiTheme.GOLD)
	result.text = Loc.t("Удар %d з %d") % [1, ForgeGame.STRIKES]
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	column.add_child(row)
	var hit := _button(row, Loc.t("Удар!"), true)
	hit.custom_minimum_size = Vector2(320, 72)
	var leave := _button(row, Loc.t("Відкласти"), false)
	var redraw := func() -> void:
		zone.position = Vector2((game.center - game.width * 0.5) * 580.0, 0)
		zone.size = Vector2(game.width * 580.0, 46)
		mark.position.x = game.pos * 570.0
	game.moved.connect(redraw)
	game.struck.connect(func(word: String) -> void:
		result.text = "%s · %s" % [Loc.t(word), Loc.t("Удар %d з %d") % [mini(game.strikes + 1, ForgeGame.STRIKES), ForgeGame.STRIKES]])
	game.ended.connect(func(quality: float) -> void:
		close_window()
		done.call(quality))
	hit.button_down.connect(game.strike)
	leave.pressed.connect(func() -> void:
		close_window()
		done.call(-1.0))
	redraw.call()

## Торги. done(won: bool, price: int). Покупець підвищує, доки ціна не перевищить його
## межу; лід тане — чия ставка остання, той і забирає.
func auction(wallet: int, done: Callable) -> void:
	var column := _new_window(Loc.t("Торги: лист у брилі льоду"))
	var bidder := AuctionBid.new()
	bidder.setup(wallet)
	_window.add_child(bidder)
	var who := _line(column, 21, Color(0.85, 0.95, 1.0))
	var price := _line(column, 34, UiTheme.GOLD)
	var purse := _line(column, 16, UiTheme.TEXT_DIM)
	var jab := _line(column, 17, Color(0.78, 0.68, 1.0))
	jab.text = " "
	var jabs := [Loc.t("Незнайомець: «Цей лист не для тебе.»"), Loc.t("Незнайомець: «Відступися, поки можеш.»"),
		Loc.t("Твердислав: «Раз!.. Хто більше? Лід не чекає!»"), Loc.t("Незнайомець: «Ти навіть не пам'ятаєш, хто це писав.»")]
	var jumps := [0]
	bidder.jumped.connect(func() -> void:
		jab.text = String(jabs[jumps[0] % jabs.size()])
		jumps[0] += 1)
	var ice := ProgressBar.new()
	ice.show_percentage = false
	ice.max_value = 1.0
	ice.step = 0.001
	ice.custom_minimum_size = Vector2(580, 20)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.55, 0.82, 1.0)
	fill.set_corner_radius_all(6)
	ice.add_theme_stylebox_override("fill", fill)
	column.add_child(ice)
	_line(column, 15, UiTheme.TEXT_DIM).text = Loc.t("Лід тане. Чия ставка буде останньою — тому й лист.")
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	column.add_child(row)
	var small := _button(row, "+%d" % bidder.small, true)
	var big := _button(row, "+%d" % bidder.big, true)
	var leave := _button(row, Loc.t("Відступити"), false)
	small.pressed.connect(func() -> void: bidder.raise(bidder.small))
	big.pressed.connect(func() -> void: bidder.raise(bidder.big))
	leave.pressed.connect(func() -> void:
		close_window()
		done.call(false, 0))
	bidder.changed.connect(func() -> void:
		who.text = Loc.t("Веде: ти") if bidder.mine else (Loc.t("Веде: незнайомець у каптурі") if bidder.price > bidder.start else Loc.t("Стартова ціна"))
		who.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6) if bidder.mine else Color(1.0, 0.75, 0.6))
		price.text = Loc.t("%d золота") % bidder.price
		purse.text = Loc.t("У тебе: %d") % wallet
		ice.value = bidder.ice
		small.disabled = bidder.mine or bidder.price + bidder.small > wallet
		big.disabled = bidder.mine or bidder.price + bidder.big > wallet)
	bidder.ended.connect(func(won: bool) -> void:
		close_window()
		done.call(won, bidder.price))
	bidder.changed.emit()

## Кування: жарина бігає смугою, удар у золоту частину — добрий.
class ForgeGame extends Node:
	signal moved
	signal struck(word: String)
	signal ended(quality: float)

	const STRIKES := 8

	var pos := 0.0
	var center := 0.6
	var width := 0.24
	var speed := 0.85
	var strikes := 0
	var score := 0.0
	var _way := 1.0

	func strike() -> void:
		if strikes >= STRIKES:
			return
		var far := absf(pos - center)
		var word := "Мимо"
		if far <= width * 0.5:
			score += 1.0
			word = "Дзвінко!"
		elif far <= width:
			score += 0.5
			word = "Майже"
		strikes += 1
		AudioManager.play(&"anvil", -1.0, 0.0 if far <= width else -8.0)
		if strikes >= STRIKES:
			set_process(false)
			ended.emit(score / STRIKES)
			return
		struck.emit(word)
		center = randf_range(0.2, 0.8)
		speed += 0.07

	func _process(delta: float) -> void:
		pos += _way * speed * delta
		if pos >= 1.0:
			pos = 1.0
			_way = -1.0
		elif pos <= 0.0:
			pos = 0.0
			_way = 1.0
		moved.emit()

## Хід торгів: ставки покупця й танення льоду.
class AuctionBid extends Node:
	signal changed
	signal ended(won: bool)
	## Покупець перебив ставку.
	signal jumped

	const ICE_TIME := 26.0

	var wallet := 0
	var limit := 0
	var small := 10
	var big := 30
	var start := 20
	var price := 20
	var mine := false
	var ice := 1.0
	var _answer := -1.0

	func setup(gold: int) -> void:
		wallet = gold
		# Покупець ніколи не піде далі половини гаманця: перемогти можна завжди.
		limit = int(gold * randf_range(0.35, 0.5))
		small = maxi(int(round(gold * 0.04 / 5.0)) * 5, 5)
		big = small * 3
		start = small * 2
		price = start

	func raise(step: int) -> void:
		if mine or price + step > wallet:
			return
		price += step
		mine = true
		_answer = randf_range(0.8, 2.0)
		# Підняв ставку — покупець вагається, лід трохи почекає.
		ice = minf(ice + 0.06, 1.0)
		AudioManager.play(&"coin", -1.0, -4.0)
		changed.emit()

	func _process(delta: float) -> void:
		ice -= delta / ICE_TIME
		if mine and _answer > 0.0:
			_answer -= delta
			if _answer <= 0.0 and price + small <= limit:
				var jump := big if price + big <= limit and randf() < 0.3 else small
				price += jump
				mine = false
				AudioManager.play(&"coin", -1.0, -9.0)
				jumped.emit()
		# Покупець спасував: після паузи лот твій.
		var sold := mine and _answer <= -1.6
		if mine and _answer <= 0.0:
			_answer -= delta
		if sold or ice <= 0.0:
			set_process(false)
			ice = maxf(ice, 0.0)
			ended.emit(mine)
			return
		changed.emit()
