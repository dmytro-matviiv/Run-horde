extends CanvasLayer

## Плавний перехід між локаціями: екран завантаження + фонове
## завантаження сцени.
##
## Раніше перехід на острів чи в данж робився одним викликом, який
## вантажив усе й одразу. На слабкому телефоні екран на секунду-дві
## "замерзав", і здавалось, що гра зависла. Тепер:
##   1. плавно з'являється екран завантаження;
##   2. сцена вантажиться в окремому потоці — картинка живе, смужка
##      заповнюється;
##   3. нова сцена може попросити почекати (SceneLoader.hold()), поки
##      сама не збере важке. Данж так будує найближчі зали й карту
##      прохідності, і гравець бачить смужку, а не ривки першої секунди.
##
## Користування: SceneLoader.change_scene("res://...", "Назва локації")

const FADE_IN_TIME := 0.18
const FADE_OUT_TIME := 0.3

## Щоб екран завантаження не був порожнім. Заодно навчає гравця.
const HINTS := [
	"Права половина екрана крутить камеру, короткий дотик по ній — удар.",
	"Стрільці не бачать крізь стіни: зайди за ріг, щоб сховатись.",
	"Вороги помічають героя не одразу — у кожного своя дальність агро.",
	"Після боса відчиняється вихід: на базу або на рівень складніше.",
	"За кожен рівень героя в данжі — нова здібність на вибір.",
]

## Підказки для відкритого світу: там герой керується торканням землі.
const WORLD_HINTS := [
	"Торкнись землі — герой піде туди. Торкнись ворога — вдарить.",
	"Торкнись жителя чи вогнища — герой підійде й заговорить.",
	"Тримай палець на землі — герой іде за ним. Джойстик — у лівому нижньому куті.",
	"Бій лише за межами міста: у Прихистку безпечно.",
	"Карта світу — клавіша M, журнал завдань — клавіша J.",
]

## Скільки секунд смужка може стояти, перш ніж у журнал гри піде звіт, що саме ще вантажиться.
const STALL_REPORT_FIRST := 8.0
const STALL_REPORT_EVERY := 5.0
## Від скількох секунд показуємо під підказкою лічильник очікування.
const WAIT_TEXT_AFTER := 6.0
## Якщо справжній прогрес стоїть так довго — чесно кажемо про це на екрані (а не крутимо смужку нескінченно).
const LONG_WAIT_AFTER := 60.0

## Сцени з великим віялом залежностей (скрипти, сцени, моделі): з підпотоками це десятки завдань пулу потоків Godot.
## Пул одночасно запускає лише low_priority_thread_ratio від усіх потоків «фонових» завдань (за замовчуванням 30%:
## 4 слоти на 16 потоках, 2 — на телефоні з 8 ядрами). Коли всі слоти зайняті завданнями, що самі чекають на ще не
## запущені підзавдання, решта лишається в черзі назавжди — смужка стоїть (знайдено в дампі зависшої гри: 5 завдань
## чекають, 13 у черзі, 12 потоків вільні). Тому, якщо слотів мало, ці сцени вантажаться одним завданням.
const WIDE_SCENES := ["res://scenes/world/open/open_world.tscn"]
## Ці сцени вантажаться одним завданням ЗАВЖДИ: з паралельними залежностями перехід із міста
## в данж застрягав на 67% («компілюються скрипти»), хоч слотів у пулі й вистачало.
const SINGLE_TASK_SCENES := ["res://scenes/dungeon/dungeon.tscn"]
const MIN_SLOTS_FOR_SUB_THREADS := 8

enum State {IDLE, FADING_IN, LOADING, WAITING_SCENE, FADING_OUT}

var _state := State.IDLE
var _path := ""
var _holds := 0
var _timer := 0.0
var _frames_after_change := 0
var _shown_progress := 0.0
var _hint_text := ""
var _load_time := 0.0
var _stall := 0.0
var _last_real := -1.0
var _next_report := STALL_REPORT_FIRST
var _shown_seconds := -1
## Для проб: через скільки секунд стояння смужки друкувати звіт.
var stall_report_first := STALL_REPORT_FIRST

var _root: Control
var _title_label: Label
var _hint_label: Label
var _bar: ProgressBar
var _logo: TextureRect
## Перший перехід після старту гри (з main.tscn у меню).
var first_boot := false

func _ready() -> void:
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	visible = false

## Перейти на іншу сцену через екран завантаження.
func change_scene(path: String, title: String = "") -> void:
	if _state != State.IDLE:
		return
	_path = path
	_holds = 0
	_timer = 0.0
	_shown_progress = 0.0
	_bar.value = 0.0
	_title_label.text = title if title != "" else "Завантаження"
	_hint_text = _pick_hint(path)
	# Перший запуск гри — одразу видно, без проявлення (до цього лише
	# темний екран Godot).
	if first_boot:
		first_boot = false
		_root.modulate.a = 1.0
		visible = true
		_hint_label.text = _hint_text
		_start_loading()
		return
	_hint_label.text = _hint_text
	_root.modulate.a = 0.0
	visible = true
	_state = State.FADING_IN

## Нова сцена просить потримати екран, поки вона готується.
func _pick_hint(path: String) -> String:
	var pool: Array = WORLD_HINTS if path.contains("open_world") else HINTS
	return pool[randi() % pool.size()]

func hold() -> void:
	_holds += 1

func release() -> void:
	_holds = maxi(_holds - 1, 0)

func is_busy() -> bool:
	return _state != State.IDLE

func _process(delta: float) -> void:
	# Логотип ледь "дихає", поки вантажиться.
	if _logo != null and _state != State.IDLE:
		_logo.scale = Vector2.ONE * (1.0 + 0.025 * sin(Time.get_ticks_msec() * 0.0028))
	match _state:
		State.FADING_IN:
			_timer += delta
			_root.modulate.a = clampf(_timer / FADE_IN_TIME, 0.0, 1.0)
			if _timer >= FADE_IN_TIME:
				_start_loading()
		State.LOADING:
			_poll_loading(delta)
		State.WAITING_SCENE:
			_frames_after_change += 1
			# Поки нова сцена готується, смужка повільно доповзає до кінця:
			# гравець бачить, що гра жива.
			_set_progress(lerpf(_shown_progress, 0.98, 1.0 - exp(-delta * 1.5)))
			if _frames_after_change >= 3 and _holds == 0:
				_set_progress(1.0)
				_timer = 0.0
				_state = State.FADING_OUT
		State.FADING_OUT:
			_timer += delta
			_root.modulate.a = 1.0 - clampf(_timer / FADE_OUT_TIME, 0.0, 1.0)
			if _timer >= FADE_OUT_TIME:
				visible = false
				_state = State.IDLE

func _start_loading() -> void:
	get_tree().paused = false
	# Про всяк випадок: якщо перехід стався посеред "заморожування" кадру
	# від удару, нова сцена має стартувати з нормальною швидкістю.
	Engine.time_scale = 1.0
	_load_time = 0.0
	_stall = 0.0
	_last_real = -1.0
	_next_report = stall_report_first
	_shown_seconds = -1
	# Окремі потоки для залежностей: моделі ворогів, стін і прикрас
	# вантажаться паралельно, на кількох ядрах телефона.
	# Для ПК ліміт «фонових» слотів піднято в project.godot (threading/worker_pool/low_priority_thread_ratio.pc = 1.0);
	# див. WIDE_SCENES. Перевірка слотів: dev_scripts/world/pool_probe.tscn.
	var error := ResourceLoader.load_threaded_request(_path, "PackedScene", _use_sub_threads(_path))
	if error != OK:
		push_warning("Фонове завантаження не вдалося, вантажу напряму: %s" % _path)
		get_tree().change_scene_to_file(_path)
		_after_scene_change()
		return
	_state = State.LOADING

## Чи можна вантажити залежності сцени паралельно (див. WIDE_SCENES).
func _use_sub_threads(path: String) -> bool:
	if SINGLE_TASK_SCENES.has(path):
		return false
	return not WIDE_SCENES.has(path) or pool_slots() >= MIN_SLOTS_FOR_SUB_THREADS

## Скільки «фонових» (низькопріоритетних) слотів дає пул потоків Godot — так само, як рахує сам рушій.
static func pool_slots() -> int:
	var threads := int(ProjectSettings.get_setting_with_override("threading/worker_pool/max_threads"))
	if threads < 0:
		threads = OS.get_processor_count()
	var ratio := float(ProjectSettings.get_setting_with_override("threading/worker_pool/low_priority_thread_ratio"))
	return clampi(int(threads * ratio), 1, maxi(threads - 1, 1))

func _poll_loading(delta: float) -> void:
	var progress := []
	var status := ResourceLoader.load_threaded_get_status(_path, progress)
	match status:
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			var real := float(progress[0])
			_load_time += delta
			if real > _last_real + 0.0001:
				_last_real = real
				_stall = 0.0
				_next_report = stall_report_first
			else:
				_stall += delta
				if _stall >= _next_report:
					_next_report += STALL_REPORT_EVERY
					_report_stall(real)
			# Справжній прогрес може довго стояти (скрипти компілюються): смужка сама повільно повзе, щоб було видно — гра жива.
			var creep := minf(_shown_progress + delta * 0.012, 0.74)
			_set_progress(maxf(maxf(_shown_progress, real * 0.8), creep))
			_show_wait_text()
		ResourceLoader.THREAD_LOAD_LOADED:
			var scene := ResourceLoader.load_threaded_get(_path) as PackedScene
			_set_progress(0.85)
			get_tree().change_scene_to_packed(scene)
			_after_scene_change()
		_:
			push_warning("Не вдалося завантажити %s" % _path)
			get_tree().change_scene_to_file(_path)
			_after_scene_change()

## Під підказкою — лічильник секунд очікування (щоб відрізнити повільне завантаження від зависання).
func _show_wait_text() -> void:
	if _load_time < WAIT_TEXT_AFTER:
		return
	var seconds := int(_load_time)
	if seconds == _shown_seconds:
		return
	_shown_seconds = seconds
	_hint_label.text = Loc.t("%s\nГотую світ… %d с") % [Loc.t(_hint_text), seconds]
	if _stall >= LONG_WAIT_AFTER:
		_hint_label.text += "\n" + Loc.t("Завантаження триває довше, ніж зазвичай. Якщо нічого не змінюється — закрий гру й запусти знову.")

## Діагностика: смужка стоїть — що саме ще вантажиться. Через printerr, щоб рядок одразу потрапив у журнал гри.
func _report_stall(real: float) -> void:
	var waiting := PackedStringArray()
	var queue: Array[String] = [_path]
	var seen := {_path: true}
	while not queue.is_empty() and seen.size() < 800:
		var current: String = queue.pop_front()
		for dependency: String in ResourceLoader.get_dependencies(current):
			var dependency_path := _dependency_path(dependency)
			if dependency_path == "" or seen.has(dependency_path):
				continue
			seen[dependency_path] = true
			if ResourceLoader.load_threaded_get_status(dependency_path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				waiting.append(dependency_path)
			queue.append(dependency_path)
	printerr("[Завантаження] смужка стоїть %.0f с на %.0f%% (кадрів гри %d, %d FPS). Ще вантажиться: %s" % [
		_stall, real * 100.0, Engine.get_process_frames(), int(Engine.get_frames_per_second()),
		", ".join(waiting) if not waiting.is_empty() else "окремих залежностей у роботі не видно (компілюються скрипти)"])

static func _dependency_path(dependency: String) -> String:
	var parts := dependency.split("::")
	for i in range(parts.size() - 1, -1, -1):
		if parts[i].begins_with("res://"):
			return parts[i]
	return ""

func _after_scene_change() -> void:
	_frames_after_change = 0
	_state = State.WAITING_SCENE

func _set_progress(value: float) -> void:
	_shown_progress = value
	_bar.value = value * 100.0

# --- вигляд ---

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Екран завантаження ловить усі дотики: поки він на екрані, гравець
	# не має випадково натиснути щось у сцені під ним.
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	# Заставка «Рунічної казки»: картина селища з порталом, притемнена знизу,
	# логотип, назва місця на золотій стрічці й бірюзова рунічна смужка.
	var background := ColorRect.new()
	background.color = UiTheme.BG_DARK
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(background)
	if ResourceLoader.exists(UiTheme.SPLASH):
		var art := TextureRect.new()
		art.texture = load(UiTheme.SPLASH)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.set_anchors_preset(Control.PRESET_FULL_RECT)
		_root.add_child(art)
		var shade := TextureRect.new()
		var gradient := Gradient.new()
		gradient.set_color(0, Color(0, 0, 0, 0.0))
		gradient.set_color(1, Color(0.04, 0.02, 0.03, 0.85))
		var ramp := GradientTexture2D.new()
		ramp.gradient = gradient
		ramp.fill_from = Vector2(0.5, 0.35)
		ramp.fill_to = Vector2(0.5, 1.0)
		shade.texture = ramp
		shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shade.set_anchors_preset(Control.PRESET_FULL_RECT)
		_root.add_child(shade)

	if ResourceLoader.exists(UiTheme.LOGO):
		_logo = TextureRect.new()
		_logo.texture = load(UiTheme.LOGO)
		_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_logo.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_logo.custom_minimum_size = Vector2(300, 300)
		_logo.size = Vector2(300, 300)
		_logo.position = Vector2(-150, 18)
		_logo.pivot_offset = Vector2(150, 150)
		_root.add_child(_logo)

	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	column.custom_minimum_size = Vector2(560, 0)
	column.position = Vector2(-280, -200)
	column.add_theme_constant_override("separation", 12)
	_root.add_child(column)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 30)
	column.add_child(_title_label)
	var ribbon := UiTheme.add_dividers(_title_label)
	_title_label.add_theme_font_override("font", UiTheme.font(900))
	_title_label.add_theme_color_override("font_color", UiTheme.RIBBON_TEXT)
	_title_label.add_theme_color_override("font_outline_color", Color(1.0, 0.93, 0.7, 0.85))
	_title_label.add_theme_constant_override("outline_size", 3)
	ribbon.custom_minimum_size = Vector2(380, 84)

	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 28)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_bar)

	_hint_label = Label.new()
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.add_theme_font_size_override("font_size", 18)
	_hint_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	column.add_child(_hint_label)
