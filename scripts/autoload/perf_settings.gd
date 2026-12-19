extends Node

## Якість графіки й непомітне підлаштування під телефон.
##
## Головна ідея: гра сама з'ясовує, на що здатен телефон, і тихо
## підкручує картинку так, щоб кадри йшли рівно. Гравець нічого не
## налаштовує — він просто бачить, що гра не гальмує.
##
## Працює в три шари, від непомітного до помітного:
##
##  1. ДИНАМІЧНА РОЗДІЛЬНІСТЬ. Щосекунди міряємо кадри. Не встигаємо —
##     3D малюється в трохи меншій роздільності (інтерфейс лишається
##     різким). Є запас — роздільність тихо повертається.
##
##  2. РІВНІ ЯКОСТІ (низька / середня / висока) — що саме малювати (див.
##     PROFILES). Якщо в "Авто" навіть на мінімальній роздільності кадри не
##     встигають, гра сама опускає рівень. Вибір запам'ятовується.
##
##  3. ВИБІР ГРАВЦЯ. У меню можна примусово поставити рівень або лишити
##     "Авто". На ПК це ще й спосіб побачити, як гра виглядає на слабкому
##     телефоні, не встановлюючи її.
##
## Лічильник FPS (меню → «FPS: так») показує кадри, роздільність і скільки
## об'єктів малюється; два дотики по ньому запускають тест швидкості
## (PerfBench) — видно, що саме найдорожче на цьому телефоні.
##
## Геймплей на всіх рівнях однаковий: ті самі вороги, та сама шкода.

signal quality_changed(quality: int)

enum Quality {LOW, MEDIUM, HIGH}

const QUALITY_TITLES := ["Низька", "Середня", "Висока"]

## Налаштування пристрою зберігаються окремо від прогресу гри: якість
## графіки належить телефону, а не гравцеві, і не має переїжджати
## разом зі збереженням на інший пристрій.
const SETTINGS_PATH := "user://settings.cfg"

## Що міняє кожен рівень якості.
##   max_fps          — стеля кадрів.
##   render_scale_*   — межі динамічної роздільності 3D.
##   cine_scale_*     — те саме, поки йде кінокадр (обличчя крупним планом,
##                      зала в темряві): кадр там дешевий, а різкість видно.
##   shadows          — тіні від сонця.
##   lod_threshold    — наскільки охоче далекі моделі спрощуються.
##   terrain          — шейдер землі світу: lite (2 вибірки текстур на
##                      піксель), mid (6) чи full (8).
##   reflections      — відблиски неба на поверхнях.
##   sky              — малювати небо (інакше рівний колір: з камери зверху
##                      його однаково майже не видно).
##   chunk_radius     — скільки шматків світу тримати навколо героя (на
##                      малому радіусі додається ще ряд попереду).
##   world_detail     — дрібнота міста (квіти в ящиках, бур'ян).
##   hud_redraw       — як часто перемальовувати мінікарту, с.
##   particles        — частка частинок вогню та іскор.
##   dungeon_lights   — скільки найближчих смолоскипів справді світять.
##   view_distance    — на якій відстані від краю шматок данжу ховається.
##   decor_density    — частка дрібних прикрас (бочки, павутиння, трава).
##   enemy_awake      — далі за цю відстань ворог спить.
##   arena_max_enemies — скільки ворогів засідки живуть одночасно (решта
##                      хвилі чекає черги).
##   horde_size       — скільки дрібноти в орді засідки.
const PROFILES := {
	Quality.LOW: {
		"max_fps": 60,
		"render_scale_max": 0.6,
		"render_scale_min": 0.45,
		"cine_scale_max": 0.85,
		"cine_scale_min": 0.7,
		"shadows": false,
		"lod_threshold": 4.0,
		"terrain": "lite",
		"reflections": false,
		"sky": false,
		"chunk_radius": 1,
		"world_detail": false,
		"hud_redraw": 0.1,
		"particles": 0.4,
		"dungeon_lights": 0,
		"view_distance": 20.0,
		"decor_density": 0.4,
		"enemy_awake": 22.0,
		"arena_max_enemies": 9,
		"horde_size": 4,
	},
	Quality.MEDIUM: {
		"max_fps": 60,
		"render_scale_max": 0.75,
		"render_scale_min": 0.55,
		"cine_scale_max": 1.0,
		"cine_scale_min": 0.8,
		"shadows": true,
		"lod_threshold": 2.0,
		"terrain": "mid",
		"reflections": false,
		"sky": true,
		"chunk_radius": 2,
		"world_detail": true,
		"hud_redraw": 0.05,
		"particles": 0.7,
		"dungeon_lights": 4,
		"view_distance": 24.0,
		"decor_density": 0.75,
		"enemy_awake": 30.0,
		"arena_max_enemies": 12,
		"horde_size": 5,
	},
	Quality.HIGH: {
		"max_fps": 60,
		"render_scale_max": 1.0,
		"render_scale_min": 0.7,
		"cine_scale_max": 1.0,
		"cine_scale_min": 0.85,
		"shadows": true,
		"lod_threshold": 1.0,
		"terrain": "full",
		"reflections": true,
		"sky": true,
		"chunk_radius": 2,
		"world_detail": true,
		"hud_redraw": 0.0,
		"particles": 1.0,
		"dungeon_lights": 6,
		"view_distance": 30.0,
		"decor_density": 1.0,
		"enemy_awake": 34.0,
		"arena_max_enemies": 15,
		"horde_size": 6,
	},
}

## Динамічна роздільність: крок униз більший за крок угору. Коли
## гальмує — треба рятувати швидко; коли є запас — повертатись обережно,
## щоб не "гойдатись" туди-сюди.
const SCALE_STEP_DOWN := 0.07
const SCALE_STEP_UP := 0.04

## Скільки секунд поспіль має гальмувати на мінімальній роздільності,
## перш ніж гра опустить рівень якості.
const DOWNGRADE_AFTER_SEC := 6
## Скільки секунд поспіль має бути великий запас, щоб наступного разу
## (при переході між локаціями) спробувати рівень вище.
const UPGRADE_AFTER_SEC := 20
## Після переходу на іншу сцену перші секунди не міряємо: там
## завантаження, і кадри нерівні не через слабкий телефон.
const SETTLE_AFTER_SCENE_SEC := 2.5

var quality: int = Quality.MEDIUM
var auto_quality := true
var show_fps := false

## Тести вимикають збереження, щоб їхні експерименти з якістю не
## лишались у налаштуваннях справжньої гри.
var persist_settings := true
## Поки йде тест швидкості — нічого не підлаштовуємо.
var benching := false

var _render_scale := 1.0
## Іде кінокадр (див. set_cinematic): межі роздільності вищі.
var _cinematic := false
var _fps_cap := 60
var _adaptive := false
var _gpu_timing_ready := false

# Лічильники вікна вимірювання (одна секунда).
var _window_time := 0.0
var _window_frames := 0
var _window_cost_ms := 0.0
var _window_gpu_ms := 0.0
var _window_worst_frame := 0.0

var _struggle_seconds := 0
var _comfort_seconds := 0
var _upscale_wait := 3
var _just_upscaled := false
var _settle_left := 0.0
var _last_scene: Node
var _headroom := false
var _upgrade_blocked := false

var _fps_layer: CanvasLayer
var _fps_button: Button
var _fps_wait := 0.0
var _last_tap := -10.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_adaptive = OS.has_feature("mobile")
	_load_settings()
	_apply_static_settings()
	apply_quality(quality, false)
	get_tree().node_added.connect(_on_node_added)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_set_fps_visible(show_fps)

# --- публічне ---

## Значення з профілю поточного рівня, наприклад "dungeon_lights".
func get_value(key: String) -> Variant:
	return PROFILES[quality][key]

func get_quality_title() -> String:
	return QUALITY_TITLES[quality]

## Кількість дрібниць (частинки вогню, іскри) під рівень якості.
func scaled_count(count: int) -> int:
	var factor: float = PROFILES[quality].particles
	return maxi(1, ceili(count * factor))

## Кінокадр: поки камеру веде режисер, роздільність вища (на слабкому
## телефоні її тримали на 45–60 %, і обличчя боса в темряві розпливалось).
## Автоматика далі підлаштовується, але не нижче cine_scale_min.
func set_cinematic(on: bool) -> void:
	if _cinematic == on:
		return
	_cinematic = on
	_struggle_seconds = 0
	_comfort_seconds = 0
	_settle_left = maxf(_settle_left, 1.0)
	if on:
		_render_scale = _scale_max()
	else:
		_render_scale = minf(_render_scale, _scale_max())
	_apply_render_scale()

func _scale_max() -> float:
	var profile: Dictionary = PROFILES[quality]
	return maxf(float(profile.cine_scale_max), float(profile.render_scale_max)) if _cinematic else float(profile.render_scale_max)

func _scale_min() -> float:
	var profile: Dictionary = PROFILES[quality]
	return maxf(float(profile.cine_scale_min), float(profile.render_scale_min)) if _cinematic else float(profile.render_scale_min)

func get_fps_cap() -> int:
	return _fps_cap

## На низькій якості фігури навколо героя анімуються через кадр (30 разів за секунду замість 60):
## кожне оновлення скелета — це перерахунок усіх його вершин. Кликати щокадру.
func animate_half(anim: AnimationPlayer, delta: float) -> void:
	var low := quality == Quality.LOW
	var mode: AnimationMixer.AnimationCallbackModeProcess = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL \
		if low else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	if anim.callback_mode_process != mode:
		anim.callback_mode_process = mode
	if not low or not anim.active:
		return
	var waiting: float = anim.get_meta(&"half_wait", -1.0)
	if waiting < 0.0:
		anim.set_meta(&"half_wait", delta)
		return
	anim.set_meta(&"half_wait", -1.0)
	anim.advance(waiting + delta)

## Чи працює легкий рушій (OpenGL ES 3). На телефонах гра стартує саме в
## ньому: на слабких відеочипах він швидший за Vulkan у рази.
static func is_compatibility() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"

## Вибір у меню: -1 = "Авто", інакше конкретний рівень.
func set_user_choice(choice: int) -> void:
	auto_quality = choice < 0
	if not auto_quality:
		apply_quality(choice)
	else:
		_upgrade_blocked = false
	_save_settings()

func set_show_fps(enabled: bool) -> void:
	show_fps = enabled
	_set_fps_visible(enabled)
	_save_settings()

func apply_quality(level: int, save: bool = true) -> void:
	quality = clampi(level, Quality.LOW, Quality.HIGH)
	var profile: Dictionary = PROFILES[quality]
	_apply_fps_cap()
	_render_scale = _scale_max()
	_apply_render_scale()
	get_tree().root.mesh_lod_threshold = profile.lod_threshold
	for light in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		_apply_sun(light as DirectionalLight3D)
	for world in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		_apply_environment(world as WorldEnvironment)
	_struggle_seconds = 0
	_comfort_seconds = 0
	quality_changed.emit(quality)
	if save:
		_save_settings()

# --- стеля кадрів ---

## 60 на всіх рівнях. Раніше на екрані 90 Гц (Moto G32) стеля була 45, а
## важкі сцени падали на 30 — лічильник не міг показати більше, хоч що
## оптимізуй.
func _apply_fps_cap() -> void:
	_fps_cap = int(PROFILES[quality].max_fps)
	Engine.max_fps = _fps_cap
	# Фізика рахується стільки ж разів, скільки малюються кадри: тоді
	# рух плавний без додаткових хитрощів.
	Engine.physics_ticks_per_second = _fps_cap

## Телефон не тягне повні кадри — фізику рахуємо так само часто, як
## малюємо: інакше в частині кадрів випадає два кроки, і рух смикається.
func _follow_fps(fps: float) -> void:
	var ticks := _fps_cap
	if fps < _fps_cap * 0.93:
		ticks = clampi(roundi(fps / 5.0) * 5, 30, _fps_cap)
	Engine.physics_ticks_per_second = ticks

# --- що не залежить від рівня ---

func _apply_static_settings() -> void:
	# Якщо телефон не встигає, Godot намагається "наздогнати" фізику,
	# рахуючи по кілька кроків за кадр, — від цього кадр стає ще довшим,
	# і гра валиться в прірву. Обмежуємо наздоганяння: краще гра на мить
	# сповільниться, ніж зависне.
	Engine.max_physics_steps_per_frame = 3
	if not OS.has_feature("mobile"):
		return
	var root := get_tree().root
	# Згладжування на телефоні коштує помітно, а на щільному екрані його
	# майже не видно.
	root.msaa_3d = Viewport.MSAA_DISABLED
	root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	root.use_taa = false
	root.positional_shadow_atlas_size = 1024
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR

func _apply_render_scale() -> void:
	get_tree().root.scaling_3d_scale = _render_scale

# --- підлаштування об'єктів сцени ---

## Кожен новий вузол сцени проходить тут. Так налаштування діють і на
## те, що ви розставите в редакторі самі: нове сонце на острові одразу
## отримає тіні під рівень телефона.
func _on_node_added(node: Node) -> void:
	if node is DirectionalLight3D:
		_apply_sun(node as DirectionalLight3D)
	elif node is WorldEnvironment:
		_apply_environment(node as WorldEnvironment)

func _apply_sun(light: DirectionalLight3D) -> void:
	# Запам'ятовуємо, чи задумані тіні автором сцени, щоб при підвищенні
	# якості повернути саме задумане, а не вмикати їх усюди.
	if not light.has_meta(&"perf_shadow"):
		light.set_meta(&"perf_shadow", light.shadow_enabled)
	var wanted: bool = light.get_meta(&"perf_shadow")
	# У легкому рушії сонце з тінями малюється ще одним проходом поверх
	# уже освітленої сцени — світло подвоюється, трава стає кислотною. Тож
	# там тіні від сонця вимкнені: і правильні кольори, і дешевше.
	light.shadow_enabled = wanted and get_value("shadows") and not is_compatibility()
	if quality == Quality.HIGH:
		light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		light.directional_shadow_max_distance = 50.0
	else:
		# Одна карта тіні замість чотирьох: камера дивиться згори на
		# невеликий шматок світу, розбиття на зони тут нічого не дає.
		light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		light.directional_shadow_max_distance = 30.0

## Сяйво й об'ємний туман — найдорожчі ефекти оточення; відблиски неба й
## саме небо — зайва робота на кожен піксель. На низькій вимикаємо, на
## вищих повертаємо те, що задумав автор сцени.
func _apply_environment(world: WorldEnvironment) -> void:
	var environment := world.environment
	if environment == null:
		return
	if not environment.has_meta(&"perf_glow"):
		environment.set_meta(&"perf_glow", environment.glow_enabled)
		environment.set_meta(&"perf_volumetric", environment.volumetric_fog_enabled)
		environment.set_meta(&"perf_reflect", environment.reflected_light_source)
		environment.set_meta(&"perf_background", environment.background_mode)
		environment.set_meta(&"perf_background_color", environment.background_color)
	var low := quality == Quality.LOW
	environment.glow_enabled = environment.get_meta(&"perf_glow") and not low
	environment.volumetric_fog_enabled = environment.get_meta(&"perf_volumetric") and not low
	environment.reflected_light_source = environment.get_meta(&"perf_reflect") if get_value("reflections") \
		else Environment.REFLECTION_SOURCE_DISABLED
	if int(environment.get_meta(&"perf_background")) == Environment.BG_SKY:
		if get_value("sky"):
			environment.background_mode = Environment.BG_SKY
			environment.background_color = environment.get_meta(&"perf_background_color")
		else:
			var procedural := environment.sky.sky_material as ProceduralSkyMaterial if environment.sky != null else null
			environment.background_mode = Environment.BG_COLOR
			environment.background_color = procedural.sky_horizon_color if procedural != null else Color(0.6, 0.77, 0.95)

# --- визначення телефона ---

## Перший запуск: оцінюємо телефон за пам'яттю й відеочипом. Помилка не
## страшна — динамічне підлаштування виправить її за кілька секунд гри.
func _detect_quality() -> int:
	if not OS.has_feature("mobile"):
		return Quality.HIGH
	var memory_gb := float(OS.get_memory_info().get("physical", 0)) / 1073741824.0
	var gpu := RenderingServer.get_video_adapter_name().to_lower()
	var weak_gpu := false
	for marker in ["mali-t", "mali-g5", "mali-g31", "mali-g51", "mali-g52", "mali-g57",
			"adreno (tm) 5", "adreno (tm) 610", "adreno (tm) 612", "adreno (tm) 613",
			"adreno (tm) 618", "powervr", "img bxm"]:
		if gpu.contains(marker):
			weak_gpu = true
	if weak_gpu or (memory_gb > 0.0 and memory_gb <= 4.5) or OS.get_processor_count() < 8:
		return Quality.LOW
	if memory_gb > 0.0 and memory_gb < 7.5:
		return Quality.MEDIUM
	return Quality.HIGH

# --- вимірювання ---

func _process(delta: float) -> void:
	if _fps_layer != null and _fps_layer.visible:
		_fps_wait -= delta
		if _fps_wait <= 0.0:
			_fps_wait = 0.5
			_update_fps_text()

	if get_tree().current_scene != _last_scene:
		_on_scene_changed()
	if benching or not _adaptive:
		return
	if _settle_left > 0.0:
		_settle_left -= delta
		return
	# Міряємо лише справжню гру: 3D-сцену, не паузу й не меню.
	if get_tree().paused or get_viewport().get_camera_3d() == null:
		_reset_window()
		return

	_window_time += delta
	_window_frames += 1
	_window_worst_frame = maxf(_window_worst_frame, delta)
	var rid := get_viewport().get_viewport_rid()
	var gpu_ms := RenderingServer.viewport_get_measured_render_time_gpu(rid)
	var cpu_ms := RenderingServer.viewport_get_measured_render_time_cpu(rid) \
		+ RenderingServer.get_frame_setup_time_cpu() \
		+ (Performance.get_monitor(Performance.TIME_PROCESS)
			+ Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
	if gpu_ms > 0.0:
		_gpu_timing_ready = true
	_window_gpu_ms += gpu_ms
	_window_cost_ms += maxf(gpu_ms, cpu_ms)

	if _window_time >= 1.0:
		_evaluate_window()
		_reset_window()

func _reset_window() -> void:
	_window_time = 0.0
	_window_frames = 0
	_window_cost_ms = 0.0
	_window_gpu_ms = 0.0
	_window_worst_frame = 0.0

## Раз на секунду вирішуємо: гальмує, є запас чи все добре.
func _evaluate_window() -> void:
	# Секунда з кадром довшим за чверть секунди — це завантаження чи
	# збирання сміття, а не слабкий телефон. Не рахуємо її.
	if _window_worst_frame > 0.25 or _window_frames == 0:
		return
	var profile: Dictionary = PROFILES[quality]
	var target_fps := float(_fps_cap)
	var budget_ms := 1000.0 / target_fps
	var fps := _window_frames / _window_time
	var cost_ms := _window_cost_ms / _window_frames
	var gpu_ms := _window_gpu_ms / _window_frames
	_follow_fps(fps)

	if fps < target_fps * 0.88:
		_on_struggling(profile, budget_ms, gpu_ms)
	elif fps >= target_fps * 0.96:
		_on_comfortable(profile, cost_ms, gpu_ms, budget_ms)
	else:
		_struggle_seconds = 0
		_comfort_seconds = 0

func _on_struggling(profile: Dictionary, budget_ms: float, gpu_ms: float) -> void:
	_struggle_seconds += 1
	_comfort_seconds = 0
	# Щойно підняли роздільність і одразу загальмувало — наступного разу
	# чекаємо довше: цей телефон живе на межі.
	if _just_upscaled:
		_upscale_wait = mini(_upscale_wait * 2, 60)
	_just_upscaled = false

	# Зменшувати роздільність має сенс, лише коли не встигає відеочип.
	# Якщо не встигає процесор, менша картинка не допоможе.
	var gpu_bound := not _gpu_timing_ready or gpu_ms > budget_ms * 0.65
	if gpu_bound and _render_scale > _scale_min() + 0.001:
		_render_scale = maxf(_render_scale - SCALE_STEP_DOWN, _scale_min())
		_apply_render_scale()
		return
	if _struggle_seconds < DOWNGRADE_AFTER_SEC:
		return
	if auto_quality and quality > Quality.LOW:
		_upgrade_blocked = true
		apply_quality(quality - 1)

func _on_comfortable(profile: Dictionary, cost_ms: float, gpu_ms: float, budget_ms: float) -> void:
	_struggle_seconds = 0
	_comfort_seconds += 1
	_just_upscaled = false
	if _render_scale < _scale_max() - 0.001:
		if _comfort_seconds >= _upscale_wait and (not _gpu_timing_ready or gpu_ms < budget_ms * 0.7):
			_render_scale = minf(_render_scale + SCALE_STEP_UP, _scale_max())
			_apply_render_scale()
			_comfort_seconds = 0
			_just_upscaled = true
		return
	# Повна роздільність і великий запас: наступний рівень може потягти.
	# Перевіряємо чесно — вистачить  ЙОГО бюджету кадру, а не поточного.
	if not auto_quality or _upgrade_blocked or quality >= Quality.HIGH or not _gpu_timing_ready:
		return
	var next_budget := 1000.0 / float(PROFILES[quality + 1].max_fps)
	if cost_ms < next_budget * 0.6 and _comfort_seconds >= UPGRADE_AFTER_SEC:
		_headroom = true

## Підвищуємо якість лише між локаціями, а не посеред бою: зміна
## картинки на очах гравця — саме те, чого ми уникаємо.
func _on_scene_changed() -> void:
	_last_scene = get_tree().current_scene
	_settle_left = SETTLE_AFTER_SCENE_SEC
	_reset_window()
	_apply_fps_cap()
	_struggle_seconds = 0
	if _headroom:
		_headroom = false
		apply_quality(quality + 1)

# --- лічильник кадрів ---

func _update_fps_text() -> void:
	var draws := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var triangles := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	_fps_button.text = Loc.t("%d FPS  •  %s  •  %d%%  •  викл. %d  •  %d тис. тр.") % [
		Engine.get_frames_per_second(), Loc.t(get_quality_title()), roundi(_render_scale * 100.0), draws, triangles / 1000]

## Два дотики по лічильнику — тест швидкості.
func _on_fps_tapped() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_tap > 0.6:
		_last_tap = now
		return
	_last_tap = -10.0
	if not benching and get_viewport().get_camera_3d() != null:
		var bench := PerfBench.new()
		add_child(bench)
		bench.start()

func _set_fps_visible(enabled: bool) -> void:
	if enabled and _fps_layer == null:
		_fps_layer = CanvasLayer.new()
		_fps_layer.layer = 120
		_fps_button = Button.new()
		_fps_button.flat = true
		_fps_button.focus_mode = Control.FOCUS_NONE
		for state: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			_fps_button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		# Угорі посередині: ліворуч золото, праворуч кнопка меню, унизу
		# джойстик — а тут лічильник нічому не заважає.
		_fps_button.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_fps_button.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_fps_button.position.y = 0
		_fps_button.add_theme_font_size_override("font_size", 16)
		for color: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			_fps_button.add_theme_color_override(color, Color(0.6, 1.0, 0.6))
		_fps_button.add_theme_color_override("font_outline_color", Color.BLACK)
		_fps_button.add_theme_constant_override("outline_size", 4)
		_fps_button.pressed.connect(_on_fps_tapped)
		_fps_layer.add_child(_fps_button)
		add_child(_fps_layer)
		_fps_wait = 0.0
	if _fps_layer != null:
		_fps_layer.visible = enabled

# --- збереження ---

func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		quality = _detect_quality()
		auto_quality = true
		_save_settings()
		return
	auto_quality = config.get_value("graphics", "auto", true)
	quality = config.get_value("graphics", "quality", _detect_quality())
	show_fps = config.get_value("graphics", "show_fps", false)

func _save_settings() -> void:
	if not persist_settings:
		return
	var config := ConfigFile.new()
	config.set_value("graphics", "auto", auto_quality)
	config.set_value("graphics", "quality", quality)
	config.set_value("graphics", "show_fps", show_fps)
	config.save(SETTINGS_PATH)
