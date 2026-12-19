extends CanvasLayer

## Плавний перехід між локаціями: екран завантаження + фонове
## завантаження сцени.
##
## Раніше перехід на острів чи в данж робився одним викликом, який
## вантажив усе й одразу. На слабкому телефоні екран на секунду-дві
## "замерзав", і здавалось, що гра зависла. Тепер:
##   1. плавно з'являється екран завантаження;
##   2. моделі й текстури вантажаться у фонових потоках, а скрипти — по
##      кілька за кадр у головному: картинка живе, смужка заповнюється;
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

## Легенди Орди: читаються на екрані завантаження між порадами.
const LORE := [
	"Вій спить під горою вже тисячу літ. Повіки його з каменю, а погляд — смерть.",
	"Чотири печаті Варти тримають Орду. Тріснула остання — і ніч не мине.",
	"Руна на твоїй долоні пам'ятає кожного Стража, що ходив до тебе.",
	"Святослав каже: «Я тримаю — ти б'єш». Ще жодного разу він не схибив.",
	"Лада палить не ворогів, а страх. Решту доробляє вогонь.",
	"Северин стріляє з тіні: ворог ще шукає його, а стріла вже в дорозі.",
	"Повіконоші тягнуть гачками важкі повіки Вія. Він ще не прокинувся, а вже дивиться.",
	"Таранник Орди ходить так, що здригається земля під самою Вартою.",
	"Кажуть, у Прихистку завжди світиться вогнище. Хто його запалив — ніхто не пам'ятає.",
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
## Коли стільки скриптів ще не скомпільовано — це перший вхід за сеанс, про паузу попереджаємо.
const FIRST_TIME_SCRIPTS := 40
const FIRST_TIME_NOTE := "Перший раз це триває трохи довше: картинка може на мить завмерти."

## Що тягне за собою кожна велика сцена (dev_scripts/world/make_load_lists.gd).
const LoadLists := preload("res://scripts/autoload/load_lists.gd")
## Скільки «чистих» ресурсів одночасно вантажиться у фонових потоках.
const MAX_IN_FLIGHT := 4
## Скільки мілісекунд за кадр віддаємо на скрипти в головному потоці (одна довга сходинка може взяти більше).
const STEP_BUDGET_MS := 50

enum State {IDLE, FADING_IN, LOADING, WAITING_SCENE, FADING_OUT}

var _state := State.IDLE
var _path := ""
var _holds := 0
var _timer := 0.0
var _frames_after_change := 0
var _shown_progress := 0.0
var _status_key := ""
var _warned := false
var _note := ""
var _load_time := 0.0
var _stall := 0.0
var _last_real := -1.0
var _next_report := STALL_REPORT_FIRST
## Черга фонових ресурсів, ті, що вже вантажаться, і сходинки головного потоку (остання — сама сцена).
var _queue: Array = []
var _in_flight: Array = []
var _steps: Array = []
## Тримаємо завантажене, доки нова сцена не запуститься.
var _held: Array = []
var _total := 0
var _done := 0
## Для проб: через скільки секунд стояння смужки друкувати звіт.
var stall_report_first := STALL_REPORT_FIRST

var _root: Control
var _title_label: Label
var _hint_label: Label
const LoadingView := preload("res://scripts/ui/loading_view.gd")
const RuneBar := preload("res://scripts/ui/rune_bar.gd")

var _view: LoadingView
var _bar: RuneBar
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
	_status_key = ""
	_warned = false
	_view.set_hints(_tips_for(path), LORE)
	_view.set_status("Збираю світ")
	# Перший запуск гри — одразу видно, без проявлення (до цього лише
	# темний екран Godot).
	if first_boot:
		first_boot = false
		_root.modulate.a = 1.0
		visible = true
		_start_loading()
		return
	_root.modulate.a = 0.0
	visible = true
	_state = State.FADING_IN

## Нова сцена просить потримати екран, поки вона готується.
func _tips_for(path: String) -> Array:
	return WORLD_HINTS if path.contains("open_world") else HINTS

func hold() -> void:
	_holds += 1

func release() -> void:
	_holds = maxi(_holds - 1, 0)

func is_busy() -> bool:
	return _state != State.IDLE

func _process(delta: float) -> void:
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
				_held.clear()

func _start_loading() -> void:
	get_tree().paused = false
	# Про всяк випадок: якщо перехід стався посеред "заморожування" кадру
	# від удару, нова сцена має стартувати з нормальною швидкістю.
	Engine.time_scale = 1.0
	_load_time = 0.0
	_stall = 0.0
	_last_real = -1.0
	_next_report = stall_report_first
	_status_key = ""
	# Скрипти НЕ можна вантажити у фонових потоках: коли два потоки компілюють їх одночасно,
	# Godot 4.7 зависає назавжди (дамп: один тримає dungeon.gd і чекає вікно здібностей, а
	# другий вантажить це вікно й чекає на перший). Тому у фоні — лише ресурси без скриптів,
	# а скрипти — по кілька за кадр у головному потоці.
	_queue = []
	for path: String in LoadLists.PURE.get(_path, []):
		if ResourceLoader.exists(path) and not ResourceLoader.has_cached(path):
			_queue.append(path)
	_steps = LoadLists.STEPS.get(_path, []).duplicate()
	_steps.append(_path)
	_in_flight = []
	_held = []
	_total = _queue.size() + _steps.size()
	_done = 0
	var fresh := 0
	for path: String in _steps:
		if path.ends_with(".gd") and not ResourceLoader.has_cached(path):
			fresh += 1
	# Попередження має встигнути намалюватись до довгої сходинки.
	_note = Loc.t(FIRST_TIME_NOTE) if fresh >= FIRST_TIME_SCRIPTS else ""
	_view.set_status("Завантажую ресурси", -1, _note)
	_state = State.LOADING

func _poll_loading(delta: float) -> void:
	_load_time += delta
	if not _queue.is_empty() or not _in_flight.is_empty():
		_load_pure()
	elif not _load_steps():
		return
	var real := float(_done) / float(maxi(_total, 1))
	if real > _last_real + 0.0001:
		_last_real = real
		_stall = 0.0
		_next_report = stall_report_first
	else:
		_stall += delta
		if _stall >= _next_report:
			_next_report += STALL_REPORT_EVERY
			_report_stall(real)
	# Один великий ресурс може вантажитись довго: смужка сама повільно повзе, щоб було видно — гра жива.
	var creep := minf(_shown_progress + delta * 0.012, 0.74)
	_set_progress(maxf(maxf(_shown_progress, real * 0.85), creep))
	_show_wait_text()

## Фонові потоки: ресурс замовляється лише тоді, коли все, на що він посилається, вже завантажене,
## тож жодне завдання пулу не чекає на інше.
func _load_pure() -> void:
	var i := 0
	while i < _queue.size() and _in_flight.size() < MAX_IN_FLIGHT:
		var path: String = _queue[i]
		if _dependencies_cached(path) or (_in_flight.is_empty() and i == _queue.size() - 1):
			_queue.remove_at(i)
			if ResourceLoader.load_threaded_request(path) == OK:
				_in_flight.append(path)
			else:
				_done += 1
		else:
			i += 1
	for path: String in _in_flight.duplicate():
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_held.append(ResourceLoader.load_threaded_get(path))
		_in_flight.erase(path)
		_done += 1

func _dependencies_cached(path: String) -> bool:
	for dependency: String in ResourceLoader.get_dependencies(path):
		var dependency_path := _dependency_path(dependency)
		if dependency_path != "" and not ResourceLoader.has_cached(dependency_path):
			return false
	return true

## Головний потік. Повертає false, коли нова сцена вже запущена.
func _load_steps() -> bool:
	var began := Time.get_ticks_msec()
	var last: Resource = null
	while not _steps.is_empty() and Time.get_ticks_msec() - began < STEP_BUDGET_MS:
		var path: String = _steps.pop_front()
		if ResourceLoader.exists(path):
			last = load(path)
			_held.append(last)
		_done += 1
	if not _steps.is_empty():
		return true
	var scene := last as PackedScene
	_set_progress(0.85)
	if scene != null:
		get_tree().change_scene_to_packed(scene)
	else:
		push_warning("Не вдалося завантажити %s" % _path)
		get_tree().change_scene_to_file(_path)
	_after_scene_change()
	return false

## Під смужкою — що саме робиться і, коли довго, лічильник секунд (щоб відрізнити повільне завантаження від зависання).
func _show_wait_text() -> void:
	var stage := "Завантажую ресурси" if (not _queue.is_empty() or not _in_flight.is_empty()) else "Готую світ"
	var seconds := int(_load_time) if _load_time >= WAIT_TEXT_AFTER else -1
	var key := "%s|%d" % [stage, seconds]
	if key != _status_key:
		_status_key = key
		_view.set_status(stage, seconds, _note)
	if _stall >= LONG_WAIT_AFTER and not _warned:
		_warned = true
		_view.set_warning(Loc.t("Завантаження триває довше, ніж зазвичай. Якщо нічого не змінюється — закрий гру й запусти знову."))

## Діагностика: смужка стоїть — що саме ще вантажиться. Через printerr, щоб рядок одразу потрапив у журнал гри.
func _report_stall(real: float) -> void:
	printerr("[Завантаження] смужка стоїть %.0f с на %.0f%% (кадрів гри %d, %d FPS). У фоні: %s; у черзі: %d, сходинок: %d" % [
		_stall, real * 100.0, Engine.get_process_frames(), int(Engine.get_frames_per_second()),
		", ".join(PackedStringArray(_in_flight)) if not _in_flight.is_empty() else "-", _queue.size(), _steps.size()])

static func _dependency_path(dependency: String) -> String:
	var parts := dependency.split("::")
	for i in range(parts.size() - 1, -1, -1):
		if parts[i].begins_with("res://"):
			return parts[i]
	return ""

func _after_scene_change() -> void:
	_view.set_status("Запускаю")
	_frames_after_change = 0
	_state = State.WAITING_SCENE

func _set_progress(value: float) -> void:
	_shown_progress = value
	_bar.value = value * 100.0

# --- вигляд ---

func _build_ui() -> void:
	_view = LoadingView.new()
	add_child(_view)
	_root = _view
	_title_label = _view.title_label
	_hint_label = _view.hint_label
	_bar = _view.bar
