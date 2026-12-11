extends Node

## Єдине оформлення всіх екранів. Тема будується кодом і вішається на
## корінь дерева сцен — звідти Godot роздає її всім вікнам і кнопкам
## автоматично, тож кожен екран не мусить знати про стилі нічого.
##
## СТИЛЬ «РУНІЧНА КАЗКА» (з 2026-11-15): зелене сукно в золотій рамі
## (панелі), сливові вставки (слоти, плашки), кнопки-«желейки» з жирним
## темно-коричневим контуром (зелена — головна дія, синя — решта, золота —
## преміум, червона — небезпечна), золота стрічка під заголовками,
## бірюзові руни — фірмовий акцент. Арт згенеровано (Adobe Firefly) і
## підготовлено скриптами D:\RuneHorde_work\scripts\prep_kit.py і
## prep_nine.py; лежить в assets/ui/kit (у kit/nine — уже зменшені під
## 9-slice). Шрифт — Nunito змінної ваги: UiTheme.font(700) і важче для
## заголовків. Немає файла текстури — лишається проста плоска рамка.
##
## ШРИФТ МУСИТЬ МАТИ КИРИЛИЦЮ (з і, ї, є, ґ). Попередній, Baloo 2, її не
## мав — і вся українська тихо малювалась тонким запасним шрифтом Godot,
## на який ще й вага не діяла: текст губився на темних панелях.

# Палітра «Рунічної казки»: смарагдове сукно, слива, золото, бірюзові руни.
const BG_DARK := Color(0.07, 0.045, 0.06)
const PANEL := Color(0.24, 0.13, 0.21)
const PANEL_LIGHT := Color(0.34, 0.19, 0.3)
const ACCENT := Color(1.0, 0.78, 0.25)
const ACCENT_DARK := Color(0.75, 0.52, 0.12)
const HEADING := Color(1.0, 0.95, 0.82)
const LINE := Color(0.91, 0.71, 0.29)
const TEXT := Color(1.0, 0.98, 0.94)
const TEXT_DIM := Color(0.86, 0.8, 0.72)
## Темно-коричневий контур — ним обведено все в стилі (і текст теж).
const OUTLINE := Color(0.16, 0.09, 0.05)
## Бірюза рун — фірмовий колір гри.
const RUNE := Color(0.36, 0.86, 0.72)
## Колір написів на золотій стрічці.
const RIBBON_TEXT := Color(0.29, 0.16, 0.06)
const TEXT_DARK := Color(0.1, 0.11, 0.12)
const GOLD := Color(1.0, 0.86, 0.4)
## Фіолетовий — як гем на іконці валюти (арт гравця).
const GEM := Color(0.86, 0.58, 1.0)
const DANGER := Color(1.0, 0.35, 0.35)

const THEME_DIR := "res://assets/ui/theme/"
const KIT_DIR := "res://assets/ui/kit/"
const NINE_DIR := "res://assets/ui/kit/nine/"
## Фони екранів (20:9) — kit/backgrounds/<назва>.jpg.
const BG_MENU := KIT_DIR + "backgrounds/bg_menu.jpg"
const BG_HEROES := KIT_DIR + "backgrounds/bg_heroes.jpg"
const BG_ARMORY := KIT_DIR + "backgrounds/bg_armory.jpg"
const BG_TALENTS := KIT_DIR + "backgrounds/bg_talents.jpg"
const BG_SHOP := KIT_DIR + "backgrounds/bg_shop.jpg"
const BG_DUNGEONS := KIT_DIR + "backgrounds/bg_dungeons.jpg"
const SPLASH := KIT_DIR + "backgrounds/splash.jpg"
const LOGO := KIT_DIR + "logo.png"
const CURSOR_DIR := "res://assets/ui/cursors/"
const FONT_PATH := "res://assets/ui/fonts/Nunito-Variable.ttf"

static var _font_cache: Dictionary = {}

## Розмір, під який зверстано всі екрани. На більшому екрані (телефон
## 2400×1080) інтерфейс пропорційно збільшується, а зайва ширина просто
## додає місця по боках.
const BASE_SIZE := Vector2i(1152, 648)

var theme: Theme

func _ready() -> void:
	theme = _build_theme()
	# Тема на корені вікна — успадковується всіма екранами гри. Але
	# CanvasLayer (HUD данжу й міста, вибір здібності, пауза) ланцюжок
	# теми рве: такі вузли брали стандартну тему Godot — сірі кнопки без
	# рамок. Тому ту саму тему вливаємо ще й у стандартну.
	get_tree().root.theme = theme
	ThemeDB.get_default_theme().merge_with(theme)
	_setup_scaling()
	_setup_cursors()

## Інтерфейс малюється в "логічних" пікселях BASE_SIZE і розтягується під
## екран. Без цього телефон малював би все у своїх дрібних пікселях:
## текст ледь читався, джойстик і кнопки — під ніготь, а не під палець.
## 3D від цього не залежить — його роздільність веде PerfSettings.
func _setup_scaling() -> void:
	var root := get_tree().root
	root.content_scale_size = BASE_SIZE
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND

## Nunito певної ваги (200-1000). Шрифт змінний (один файл, вага — вісь
## "wght"), тож важчі заголовки не тягнуть окремого файла. Результат
## кешується — FontVariation не створюємо заново на кожен виклик.
## Ключ осі — числовий тег, а не рядок "wght": рядкові ключі Godot звіряє
## зі своїми назвами ("weight"), тож {"wght": ...} мовчки ігнорувався і
## весь текст лишався найтоншим.
static func font(weight: int = 700) -> Font:
	if _font_cache.has(weight):
		return _font_cache[weight]
	var result: Font
	if ResourceLoader.exists(FONT_PATH):
		var base := load(FONT_PATH)
		var variant := FontVariation.new()
		variant.base_font = base
		var weight_tag := TextServerManager.get_primary_interface().name_to_tag("wght")
		variant.variation_opentype = {weight_tag: weight}
		result = variant
	_font_cache[weight] = result
	return result

## Заготовка прямокутника зі скругленням — для дрібних плашок (бафи,
## підкладки), де візерунчаста рамка була б завеликою.
static func make_box(color: Color, radius: int = 10, border: int = 0, border_color: Color = Color.TRANSPARENT) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	if border > 0:
		box.border_width_left = border
		box.border_width_right = border
		box.border_width_top = border
		box.border_width_bottom = border
		box.border_color = border_color
	return box

## Панель у тонкій золотій рамці з камінцями по кутах (make_frames.py).
## accent — відтінок рамки (біле — як є). Вміст починається за 22 px від
## краю: уся прикраса — в цих полях, тож текст і рядки на неї не налазять.
static func panel_box(accent: Color = Color.WHITE) -> StyleBox:
	var box := nine_box("panel_main.png", 28, 28, 22, 20)
	if box is StyleBoxTexture:
		(box as StyleBoxTexture).modulate_color = accent
	return box

## Та сама рамка, але тонша — для вузьких вікон (розмова біля краю екрана).
static func panel_box_compact(accent: Color = Color.WHITE) -> StyleBox:
	var box := nine_box("panel_compact.png", 20, 20, 16, 14)
	if box is StyleBoxTexture:
		(box as StyleBoxTexture).modulate_color = accent
	return box

## 9-slice з набору kit/nine: margin — краї, що не тягнуться (з боків і
## згори/знизу), content — відступ вмісту. Немає файла — плоска рамка.
static func nine_box(file: String, margin_h: int, margin_v: int, content_h: int, content_v: int) -> StyleBox:
	var path := NINE_DIR + file
	if not ResourceLoader.exists(path):
		var flat := make_box(PANEL, 10, 3, LINE)
		flat.content_margin_left = content_h
		flat.content_margin_right = content_h
		flat.content_margin_top = content_v
		flat.content_margin_bottom = content_v
		return flat
	var box := StyleBoxTexture.new()
	box.texture = load(path)
	box.texture_margin_left = margin_h
	box.texture_margin_right = margin_h
	box.texture_margin_top = margin_v
	box.texture_margin_bottom = margin_v
	box.content_margin_left = content_h
	box.content_margin_right = content_h
	box.content_margin_top = content_v
	box.content_margin_bottom = content_v
	return box

## Сливова вставка (плашка під текст, рядок списку).
static func inset_box(tint: Color = Color.WHITE) -> StyleBox:
	var box := nine_box("slot_wide.png", 24, 24, 18, 10)
	if box is StyleBoxTexture:
		(box as StyleBoxTexture).modulate_color = tint
	return box

## Кнопка-«желейка» з набору: green / blue / gold / red / grey.
static func jelly_box(color_name: String, tint: Color = Color.WHITE) -> StyleBox:
	var box := nine_box("btn_%s.png" % color_name, 22, 19, 24, 4)
	if box is StyleBoxTexture:
		(box as StyleBoxTexture).modulate_color = tint
	return box

## Зробити кнопку желейкою потрібного кольору (усі стани).
static func jelly(button: Button, color_name: String = "blue") -> void:
	button.add_theme_stylebox_override("normal", jelly_box(color_name))
	button.add_theme_stylebox_override("hover", jelly_box(color_name, Color(1.1, 1.1, 1.1)))
	button.add_theme_stylebox_override("pressed", jelly_box(color_name, Color(0.82, 0.82, 0.82)))
	button.add_theme_stylebox_override("disabled", jelly_box("grey"))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_font_override("font", font(900))
	for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		button.add_theme_color_override(state, Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.8))
	button.add_theme_color_override("font_outline_color", OUTLINE)
	button.add_theme_constant_override("outline_size", 7)

## КАРТКА ТОВАРУ (арт гравця): темна рамка з рунами по кутах і квадратний
## відсік під іконку зліва. Текстура вже зменшена до ITEM_CARD_HEIGHT, а
## лівий край разом із відсіком у 9-slice не тягнеться — відсік лишається
## квадратним, лише поки картка саме такої висоти. Тому висоту картки
## фіксуй (custom_minimum_size.y), а іконку ITEM_ICON став першою в ряд:
## content_margin_left уже виводить її рівно в центр відсіку.
const ITEM_CARD_HEIGHT := 120.0
const ITEM_ICON := 64.0
## Від іконки до тексту — щоб текст починався за відсіком, а не на ньому.
const ITEM_ICON_GAP := 36

static func item_card_box() -> StyleBox:
	# Сливова вставка в золотому канті; іконка — зліва, з відступом від краю.
	var box := nine_box("slot_wide.png", 24, 24, 28, 12)
	box.content_margin_left = 60 - ITEM_ICON * 0.5
	box.content_margin_right = 22
	return box

## Компактна картка (84 px) — та сама рамка з відсіком, менша: кнопки
## "Магазин" і "Скринька" в меню. Відсік — квадрат з центром на
## (ITEM_SMALL_SLOT_CENTER, посередині висоти); текст — від ITEM_SMALL_TEXT_X.
const ITEM_CARD_SMALL_HEIGHT := 84.0
const ITEM_ICON_SMALL := 44.0
const ITEM_SMALL_SLOT_CENTER := 42.0
const ITEM_SMALL_TEXT_X := 94.0

static func item_card_small_box(tint: Color = Color.WHITE) -> StyleBox:
	var box := nine_box("slot_wide.png", 24, 24, 20, 8)
	if box is StyleBoxTexture:
		(box as StyleBoxTexture).modulate_color = tint
	return box

## Рунна рамка (арт гравця, та сама, що в картки товару, але без відсіку):
## темна плашка з рунами по кутах — підкладка під іконку з підписом поверх
## строкатого арту (здібності на вітрині героя). Середина тягнеться як
## завгодно. tint — для наведення/натискання кнопки.
static func rune_frame_box(tint: Color = Color.WHITE) -> StyleBox:
	var box := nine_box("slot_square.png", 22, 22, 10, 8)
	if box is StyleBoxTexture:
		(box as StyleBoxTexture).modulate_color = tint
	return box

## Картка товару (Ринок, Храм) з іконкою у відсіку. Повертає картку; її
## єдиний нащадок — ряд (HBoxContainer), де вже стоять іконка й відступ за
## відсіком: додай туди опис і кнопку. tint — колір білої заглушки, коли
## власного арту ще немає (для готової картинки — WHITE).
static func make_item_card(icon: Texture2D, tint: Color = Color.WHITE) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", item_card_box())
	card.custom_minimum_size = Vector2(0, ITEM_CARD_HEIGHT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	card.add_child(row)
	var image := make_bare_icon(icon, ITEM_ICON)
	image.modulate = tint
	row.add_child(image)
	# Текст — за відсіком, а не на ньому (по 16 дає й separation ряду).
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(ITEM_ICON_GAP - 32, 0)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gap)
	return card

## Слот під іконку (зброя в арсеналі, здібність) — кольорове тло в рамці.
## accent — свій відтінок слота (колір прийому, зброї), як у зразку, де
## кожен предмет спорядження сидить у слоті свого кольору.
static func slot_box(accent: Color = Color.WHITE) -> StyleBox:
	var box := nine_box("slot_square.png", 22, 22, 9, 9)
	if box is StyleBoxTexture:
		(box as StyleBoxTexture).modulate_color = accent
	return box

## Панель поверх гри (здоров'я, золото в місті): та сама рамка, але
## тонші поля й прозоріша — щоб не затуляти бій.
static func hud_box() -> StyleBox:
	var box := nine_box("slot_wide.png", 24, 24, 16, 9)
	if box is StyleBoxTexture:
		(box as StyleBoxTexture).modulate_color = Color(1, 1, 1, 0.93)
	return box

## Текст просто поверх 3D-сцени — з темним контуром, щоб читався і на
## світлій траві, і на вогні.
static func hud_text(label: Label, font_size: int = 18, color: Color = TEXT) -> void:
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", OUTLINE)
	label.add_theme_constant_override("outline_size", 6)

## Колір валюти — для числа поруч з іконкою й облямівки плашки.
static func currency_color(kind: StringName) -> Color:
	return GEM if kind == &"gem" or kind == &"gems" else GOLD

## Правильна форма слова при числі: 1 гем, 2 геми, 5 гемів.
static func plural(count: int, one: String, few: String, many: String) -> String:
	if Loc.english():
		return Loc.t(one if absi(count) == 1 else many)
	var n := absi(count) % 100
	if n > 10 and n < 20:
		return many
	match n % 10:
		1:
			return one
		2, 3, 4:
			return few
	return many

## Число валюти розрядами: "134 056", а не "134056" — велике золото
## читається з першого погляду.
static func format_amount(value: int) -> String:
	var digits := str(absi(value))
	var groups := PackedStringArray()
	while digits.length() > 3:
		groups.insert(0, digits.right(3))
		digits = digits.left(digits.length() - 3)
	groups.insert(0, digits)
	return ("-" if value < 0 else "") + " ".join(groups)

## Квадратна кнопка з білою іконкою набору (пауза, меню). Поля рамки
## тонші, ніж у текстових кнопок, — інакше іконка не влізе.
static func make_icon_button(icon_name: String, side: float = 56.0, tooltip: String = "") -> Button:
	var button := Button.new()
	button.icon = control_icon(icon_name)
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.custom_minimum_size = Vector2(side, side)
	button.tooltip_text = tooltip
	# Кругла кнопка в золотому обідку (kit/btn_round): вся картинка
	# масштабується під розмір кнопки, без 9-slice.
	var round_path := KIT_DIR + "btn_round.png"
	if ResourceLoader.exists(round_path):
		var tints := {"normal": Color.WHITE, "hover": Color(1.12, 1.12, 1.12), "pressed": Color(0.8, 0.8, 0.8)}
		for state: String in tints:
			var box := StyleBoxTexture.new()
			box.texture = load(round_path)
			box.modulate_color = tints[state]
			var pad := side * 0.24
			box.content_margin_left = pad
			box.content_margin_right = pad
			box.content_margin_top = pad
			box.content_margin_bottom = pad
			button.add_theme_stylebox_override(state, box)
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return button

## Смуга (здоров'я, досвід) у кольорі fill.
static func make_bar(fill: Color, bar_size: Vector2) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = bar_size
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Заливка — пухка "желейка" свого кольору з темним контуром і
	# світлішою смужкою зверху; тло — темний жолоб із контуром.
	var radius := int(bar_size.y * 0.5)
	var fill_box := make_box(fill, radius, 2, OUTLINE)
	fill_box.border_width_top = 2
	fill_box.shadow_size = 0
	fill_box.content_margin_left = 0
	fill_box.content_margin_right = 0
	fill_box.content_margin_top = 0
	fill_box.content_margin_bottom = 0
	bar.add_theme_stylebox_override("fill", fill_box)
	var back := make_box(Color(0.13, 0.07, 0.1, 0.92), radius, 2, OUTLINE)
	back.content_margin_left = 0
	back.content_margin_right = 0
	back.content_margin_top = 0
	back.content_margin_bottom = 0
	bar.add_theme_stylebox_override("background", back)
	return bar

## Заголовок на кольоровій плашці-пігулці — як "Hero49.Darkest Dungeon" у
## зразку. Повертає PanelContainer; сам напис — його прямий (єдиний)
## нащадок-Label, тож "for child in title.get_children(): if child is
## Label" і далі працює як раніше.
static func make_title(text: String, font_size: int = 26, color: Color = HEADING) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pill.add_theme_stylebox_override("panel", ribbon_box())
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_font_override("font", font(900))
	# На золотій стрічці — темно-коричневий напис зі світлою обвідкою.
	label.add_theme_color_override("font_color", RIBBON_TEXT if color == HEADING else color)
	label.add_theme_color_override("font_outline_color", Color(1.0, 0.93, 0.7, 0.85))
	label.add_theme_constant_override("outline_size", 3)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pill.add_child(label)
	return pill

## Кнопка з намальованою текстурою (арт гравця) — 9-slice: кути margin_x ×
## margin_y не тягнуться. Наведена — трохи світліша, натиснута — темніша;
## вимкнена — окрема сіра текстура (disabled_path) або та сама, притемнена.
## margin_right — інший правий край (кнопка "Меню": ліворуч ширша частина
## з рисками); -1 — як лівий. Немає файла — кнопка лишається в темі.
static func art_button(button: Button, path: String, margin_x: int, margin_y: int, disabled_path: String = "", margin_right: int = -1) -> void:
	if not ResourceLoader.exists(path):
		return
	var texture: Texture2D = load(path)
	var tints := {"normal": Color.WHITE, "hover": Color(1.12, 1.12, 1.12), "pressed": Color(0.78, 0.78, 0.78)}
	for state: String in tints:
		var box := _art_box(texture, margin_x, margin_y, margin_right)
		box.modulate_color = tints[state]
		button.add_theme_stylebox_override(state, box)
	var disabled_texture := texture
	var disabled_tint := Color(0.55, 0.55, 0.58)
	if disabled_path != "" and ResourceLoader.exists(disabled_path):
		disabled_texture = load(disabled_path)
		disabled_tint = Color.WHITE
	var disabled_box := _art_box(disabled_texture, margin_x, margin_y, margin_right)
	disabled_box.modulate_color = disabled_tint
	button.add_theme_stylebox_override("disabled", disabled_box)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_font_override("font", font(800))
	for state: String in ["font_color", "font_hover_color", "font_focus_color"]:
		button.add_theme_color_override(state, Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color(0.9, 0.9, 0.9))
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.72))
	button.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	button.add_theme_constant_override("outline_size", 6)

## Кнопки з арту гравця (Зала героїв): зелена з золотими рунами — головна
## дія екрана ("Обрати", "Грати", "Забрати"), синя зі сріблом — решта
## ("Назад", "Магазин"). Зеленій нижче ~50 px кути вже не влізуть.
const ART_PRIMARY := THEME_DIR + "button_hero_select.png"
const ART_PRIMARY_DISABLED := THEME_DIR + "button_hero_select_disabled.png"
const ART_SECONDARY := THEME_DIR + "button_hero_back.png"

static func art_primary(button: Button) -> void:
	jelly(button, "green")

static func art_secondary(button: Button) -> void:
	jelly(button, "blue")

## Тло екрана з арту гравця: перша наявна картинка зі списку (своя для
## екрана, далі запасні), обрізана під екран. dim — наскільки притемнити
## (меню на світлому тлі читається гірше). Кладе першими нащадками
## parent, щоб усе інше малювалося поверх.
static func add_background(parent: Control, paths: Array, dim: float = 0.0) -> void:
	var base := ColorRect.new()
	base.color = BG_DARK
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(base)
	parent.move_child(base, 0)
	# Новий фон екрана (kit/backgrounds) має перевагу над старим, якщо
	# екран його ще не знає: вибір за ключовим словом у старому шляху.
	var kit_paths := []
	for path: String in paths:
		for key: String in BACKGROUND_KEYS:
			if path.contains(key):
				kit_paths.append(BACKGROUND_KEYS[key])
	for path: String in kit_paths + paths:
		if not ResourceLoader.exists(path):
			continue
		var art := TextureRect.new()
		art.texture = load(path)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(art)
		parent.move_child(art, 1)
		if dim > 0.0:
			var shade := ColorRect.new()
			shade.color = Color(0.02, 0.01, 0.05, dim)
			shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
			parent.add_child(shade)
			parent.move_child(shade, 2)
		return

## Старі назви фонів екранів -> нові фони набору.
const BACKGROUND_KEYS := {
	"menu": BG_MENU, "hero": BG_HEROES, "armory": BG_ARMORY, "weapon": BG_ARMORY,
	"temple": BG_TALENTS, "talent": BG_TALENTS, "shop": BG_SHOP, "market": BG_SHOP, "dungeon": BG_DUNGEONS,
}

static func _art_box(texture: Texture2D, margin_x: int, margin_y: int, margin_right: int = -1) -> StyleBoxTexture:
	var right := margin_x if margin_right < 0 else margin_right
	var box := StyleBoxTexture.new()
	box.texture = texture
	box.texture_margin_left = margin_x
	box.texture_margin_right = right
	box.texture_margin_top = margin_y
	box.texture_margin_bottom = margin_y
	box.content_margin_left = margin_x + 6
	box.content_margin_right = right + 6
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	return box

## Головна дія екрана — світла кнопка з темним текстом ("Грати",
## "Увійти", "Обрати").
static func make_primary(button: Button) -> void:
	button.theme_type_variation = &"PrimaryButton"

## Біла іконка з набору мобільного керування (assets/ui/controls/icon_*.png)
## — для кнопок бою й там, де своєї картинки ще немає.
static func control_icon(name: String) -> Texture2D:
	var path := "res://assets/ui/controls/icon_%s.png" % name
	return load(path) if ResourceLoader.exists(path) else null

## Картинка в слоті з рамкою (як предмет в інвентарі). tint — колір
## білої іконки-запаски.
static func make_slot(texture: Texture2D, side: float = 52.0, tint: Color = Color.WHITE) -> PanelContainer:
	var slot := PanelContainer.new()
	slot.add_theme_stylebox_override("panel", slot_box())
	slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var image := TextureRect.new()
	image.texture = texture
	image.custom_minimum_size = Vector2(side, side)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.modulate = tint
	slot.add_child(image)
	return slot

## Сама картинка, без рамки-слота: для готового арту (здібність, талант,
## товар) рамка лише забруднює малюнок — досить показати його трохи
## більшим, ніж був у слоті. Для заглушки (own_icon == null на виклику)
## і далі краще make_slot — порожня фігурка без тла губиться на екрані.
static func make_bare_icon(texture: Texture2D, side: float = 64.0) -> TextureRect:
	var image := TextureRect.new()
	image.texture = texture
	image.custom_minimum_size = Vector2(side, side)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return image

## Заокруглення кутів картинки в картці вибору — частка її сторони. Те
## саме число йде і в шейдер-маску, і в кільце, щоб краї збігались.
const PICKER_CORNER := 0.2
## Глянцеву рамку-слот прибрано: готовий арт (портрет, данж) у ній
## виглядав як фото, вклеєне в коробку. Тепер картинка сама обрізана по
## заокруглених кутах, а навколо — лише тонке кільце кольору предмета.
const ROUNDED_ART_SHADER := """
shader_type canvas_item;
uniform float corner = 0.2;
void fragment() {
	vec2 q = abs(UV - 0.5) - (0.5 - corner);
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - corner;
	float aa = max(fwidth(d), 0.0001);
	COLOR.a *= 1.0 - smoothstep(-aa, aa, d);
}
"""

static var _rounded_art_material: ShaderMaterial

## Один матеріал на всі картки: шейдер компілюється раз, а не на кожну.
static func rounded_art_material() -> ShaderMaterial:
	if _rounded_art_material == null:
		var shader := Shader.new()
		shader.code = ROUNDED_ART_SHADER
		_rounded_art_material = ShaderMaterial.new()
		_rounded_art_material.shader = shader
		_rounded_art_material.set_shader_parameter("corner", PICKER_CORNER)
	return _rounded_art_material

## КАРТКА ВИБОРУ (герой, зброя, рівень данжу). full_bleed — картинка на
## всю картку (портрет зі своїм тлом); інакше — трохи всередині, на темній
## підкладці (зброя чи данж на прозорому тлі не мають "висіти в повітрі").
##
## Кнопки в горизонтальному ScrollContainer за замовчуванням ковтають
## колесо миші й перетягування (Control.mouse_filter = STOP), і прокрутка
## працює лише в порожньому місці збоку. tag_scroll_pass() лікує це:
## робить кнопку й усе всередині "прозорими" для прокрутки, лишаючи клік.
static func make_picker_slot(texture: Texture2D, tint: Color, side: float = 84.0, full_bleed: bool = false) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(side, side)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.toggle_mode = true
	button.flat = true
	for state: String in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())

	var plate := Panel.new()
	plate.name = "Plate"
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(plate)

	var image := TextureRect.new()
	image.name = "Image"
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.texture = texture
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if full_bleed:
		image.material = rounded_art_material()
	else:
		var inset := roundf(side * 0.1)
		image.offset_left = inset
		image.offset_top = inset
		image.offset_right = -inset
		image.offset_bottom = -inset
	image.set_meta(&"tint", tint)
	image.modulate = tint
	button.add_child(image)

	var ring := Panel.new()
	ring.name = "Ring"
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(ring)

	var lock := TextureRect.new()
	lock.name = "Lock"
	lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock.texture = control_icon("lock")
	lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lock.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var lock_half := side * 0.2
	lock.offset_left = -lock_half
	lock.offset_top = -lock_half
	lock.offset_right = lock_half
	lock.offset_bottom = lock_half
	lock.modulate = Color(1, 1, 1, 0.9)
	lock.visible = false
	button.add_child(lock)

	tag_scroll_pass(button)
	return button

## Стан картки: обрана — яскрава, з товстішим кільцем свого кольору й
## сяйвом довкола; не обрана — притемнена, кільце ледь видно; закрита
## (не куплена / не пройдена) — темна, сіре кільце й замок посередині.
static func style_picker_slot(button: Button, selected: bool, available: bool, own_color: Color) -> void:
	var side := button.custom_minimum_size.x
	var radius := int(side * PICKER_CORNER)
	var image := button.get_node("Image") as TextureRect
	var tint: Color = image.get_meta(&"tint", Color.WHITE)

	# Сливова вставка в золотому канті (kit/nine/slot_square); обрана —
	# з бірюзовим сяйвом рун і золотим обідком, закрита — притемнена.
	var plate_box := slot_box(Color.WHITE if available else Color(0.55, 0.55, 0.6))
	(button.get_node("Plate") as Panel).add_theme_stylebox_override("panel", plate_box)

	var ring_box := StyleBoxFlat.new()
	ring_box.draw_center = false
	ring_box.set_corner_radius_all(radius)
	ring_box.anti_aliasing = true
	if selected:
		ring_box.border_color = Color(1.0, 0.84, 0.35)
		ring_box.set_border_width_all(4)
		ring_box.shadow_color = Color(RUNE, 0.65)
		ring_box.shadow_size = 12
	else:
		ring_box.border_color = Color(0, 0, 0, 0)
		ring_box.set_border_width_all(0)
	(button.get_node("Ring") as Panel).add_theme_stylebox_override("panel", ring_box)
	# Обрана трохи більша — "підстрибує".
	button.pivot_offset = button.custom_minimum_size * 0.5
	var target := Vector2.ONE * (1.1 if selected else 1.0)
	if not button.scale.is_equal_approx(target):
		button.create_tween().tween_property(button, "scale", target, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	if not available:
		image.modulate = tint * Color(0.32, 0.32, 0.36)
	elif selected:
		image.modulate = tint
	else:
		image.modulate = tint * Color(0.62, 0.62, 0.68)
	(button.get_node("Lock") as TextureRect).visible = not available
	button.modulate = Color.WHITE

## Ряд карток, що гортається вбік (герої, зброя, рівні данжу). Повертає
## {scroll, row}: додавай картки в row, а коли розмір відомий — гортай
## scroll_to_center(scroll, обрана_картка). Поки картки вміщаються, ряд
## стоїть посередині; відступи довкола — щоб сяйво обраної не обрізалось.
static func make_picker_row() -> Dictionary:
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 108)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	scroll.add_child(margin)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(row)
	return {"scroll": scroll, "row": row}

## Прогорнути так, щоб item опинився посередині scroll. Розмір контейнера
## відомий лише після розкладки, тож клич це через call_deferred.
static func scroll_to_center(scroll: ScrollContainer, item: Control) -> void:
	var row := item.get_parent() as Control
	var x := item.position.x + row.position.x
	scroll.scroll_horizontal = int(x - scroll.size.x * 0.5 + item.size.x * 0.5)

## Позначає вузол і все під ним "прозорим" для прокрутки (PASS): клік і
## наведення далі працюють, а колесо миші й перетягування, які цей вузол
## сам не використав, ідуть далі — до ScrollContainer над ним. Без цього
## прокрутка горизонтального ряду слотів ловиться лише в порожньому
## місці збоку, а не над самими іконками.
static func tag_scroll_pass(node: Control) -> void:
	if node.mouse_filter == Control.MOUSE_FILTER_STOP:
		node.mouse_filter = Control.MOUSE_FILTER_PASS
	for child in node.get_children():
		if child is Control:
			tag_scroll_pass(child as Control)

## Обгорнути вже наявний вузол екрана (заголовок, опис) плашкою-пігулкою
## — не перебудовуючи сцену.
static func add_dividers(label: Control) -> PanelContainer:
	var parent := label.get_parent()
	var index := label.get_index()
	var pill := PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pill.add_theme_stylebox_override("panel", ribbon_box())
	parent.remove_child(label)
	pill.add_child(label)
	parent.add_child(pill)
	parent.move_child(pill, index)
	return pill

## Золота стрічка під заголовок: хвости по боках не тягнуться, середина —
## так. Напис сидить у верхній (широкій) частині стрічки.
static func ribbon_box() -> StyleBox:
	var box := nine_box("ribbon.png", 56, 0, 64, 0)
	if box is StyleBoxTexture:
		var tex := box as StyleBoxTexture
		tex.texture_margin_top = 0
		tex.texture_margin_bottom = 0
		# Стрічка вигнута дугою: широка смуга — у верхній половині, внизу
		# лише хвости. Напис — по центру смуги.
		tex.content_margin_top = 0
		tex.content_margin_bottom = 40
	return box

## Покласти кілька сусідніх вузлів екрана на одну панель у рамці.
static func wrap_in_panel(nodes: Array[Control], accent: Color = Color.WHITE) -> PanelContainer:
	var parent := nodes[0].get_parent()
	var index := nodes[0].get_index()
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", panel_box(accent))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	for node in nodes:
		parent.remove_child(node)
		column.add_child(node)
	parent.add_child(panel)
	parent.move_child(panel, index)
	return panel

## Текстура з рамкою, що тягнеться лише серединою (кути лишаються як є).
static func _texture_box(file: String, margin: int, content_h: int, content_v: int) -> StyleBox:
	var path := THEME_DIR + file
	if not ResourceLoader.exists(path):
		var flat := make_box(PANEL, 6, 2, LINE)
		flat.content_margin_left = content_h
		flat.content_margin_right = content_h
		flat.content_margin_top = content_v
		flat.content_margin_bottom = content_v
		return flat
	var box := StyleBoxTexture.new()
	box.texture = load(path)
	box.texture_margin_left = margin
	box.texture_margin_right = margin
	box.texture_margin_top = margin
	box.texture_margin_bottom = margin
	box.content_margin_left = content_h
	box.content_margin_right = content_h
	box.content_margin_top = content_v
	box.content_margin_bottom = content_v
	return box

func _build_theme() -> Theme:
	var new_theme := Theme.new()
	new_theme.default_font_size = 18
	new_theme.default_font = font(700)

	# --- кнопки-«желейки»: звичайна — синя, головна — зелена ---
	_set_jelly(new_theme, &"Button", "blue")
	new_theme.set_font_size("font_size", "Button", 18)
	new_theme.set_type_variation(&"PrimaryButton", &"Button")
	_set_jelly(new_theme, &"PrimaryButton", "green")
	new_theme.set_type_variation(&"GoldButton", &"Button")
	_set_jelly(new_theme, &"GoldButton", "gold")
	new_theme.set_type_variation(&"DangerButton", &"Button")
	_set_jelly(new_theme, &"DangerButton", "red")

	# --- панелі ---
	new_theme.set_stylebox("panel", "PanelContainer", panel_box())
	new_theme.set_stylebox("panel", "Panel", panel_box())

	# --- текст: кремовий з коричневим контуром (читається і на сукні,
	# і на фоні-картині) ---
	new_theme.set_color("font_color", "Label", TEXT)
	new_theme.set_color("font_outline_color", "Label", OUTLINE)
	new_theme.set_constant("outline_size", "Label", 4)
	new_theme.set_font("font", "Label", font(800))
	new_theme.set_font_size("font_size", "Label", 18)
	new_theme.set_color("default_color", "RichTextLabel", TEXT)
	new_theme.set_color("font_outline_color", "RichTextLabel", OUTLINE)
	new_theme.set_constant("outline_size", "RichTextLabel", 4)

	# --- прокрутка: тонка кремова смужка замість сірої ---
	var grabber := make_box(Color(LINE, 0.55), 3)
	grabber.content_margin_left = 3
	grabber.content_margin_right = 3
	new_theme.set_stylebox("grabber", "VScrollBar", grabber)
	new_theme.set_stylebox("grabber_highlight", "VScrollBar", make_box(LINE, 3))
	new_theme.set_stylebox("grabber_pressed", "VScrollBar", make_box(Color.WHITE, 3))
	var track := make_box(Color(0, 0, 0, 0.25), 3)
	track.content_margin_left = 3
	track.content_margin_right = 3
	new_theme.set_stylebox("scroll", "VScrollBar", track)

	# --- смуги прогресу: темний жолоб і бірюзова рунічна заливка ---
	new_theme.set_stylebox("background", "ProgressBar", nine_box("bar_frame.png", 13, 12, 0, 0))
	new_theme.set_stylebox("fill", "ProgressBar", nine_box("bar_fill.png", 11, 10, 0, 0))
	new_theme.set_color("font_color", "ProgressBar", TEXT)

	return new_theme

func _set_jelly(target: Theme, type: StringName, color_name: String) -> void:
	target.set_stylebox("normal", type, jelly_box(color_name))
	target.set_stylebox("hover", type, jelly_box(color_name, Color(1.1, 1.1, 1.1)))
	target.set_stylebox("pressed", type, jelly_box(color_name, Color(0.82, 0.82, 0.82)))
	target.set_stylebox("disabled", type, jelly_box("grey"))
	target.set_stylebox("focus", type, StyleBoxEmpty.new())
	for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		target.set_color(state, type, Color.WHITE)
	target.set_color("font_disabled_color", type, Color(1, 1, 1, 0.8))
	target.set_color("font_outline_color", type, OUTLINE)
	target.set_constant("outline_size", type, 7)
	target.set_font("font", type, font(900))

## Курсор миші на ПК — піксельне лезо, над кнопками — рука з пальцем
## (Kenney Cursor Pixel Pack). На телефоні миші немає — нічого не робимо.
func _setup_cursors() -> void:
	if OS.has_feature("mobile"):
		return
	var blade_path := CURSOR_DIR + "cursor_blade.png"
	var hand_path := CURSOR_DIR + "cursor_hand.png"
	if ResourceLoader.exists(blade_path):
		Input.set_custom_mouse_cursor(load(blade_path), Input.CURSOR_ARROW, Vector2(2, 1))
	if ResourceLoader.exists(hand_path):
		Input.set_custom_mouse_cursor(load(hand_path), Input.CURSOR_POINTING_HAND, Vector2(11, 1))
		get_tree().node_added.connect(_on_node_added)

func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		(node as BaseButton).mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
