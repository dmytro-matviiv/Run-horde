extends Node3D

## Данж: побудований рівень, а не арена з напливом ворогів.
##
## Порядок такий, як просив замовник:
##  1. Герой заходить у порожню кімнату — на вході ворогів немає.
##  2. Одразу вибирає ОДНУ здібність із трьох.
##  3. Іде коридорами, б'є ворогів, збирає з них досвід; на новому
##     рівні знову вибирає здібність.
##  4. У кінці — бос, а за ним вихід: на базу або на наступний рівень.
##
## РІВНІ (DungeonLevels) різні не лише картою: у кожного своя тема
## (колір каменю, туман, світло, прикраси), свої вороги й бос, і кожен
## наступний міцніший (множники stats: здоров'я, шкода, золото).
##
## Вороги не проходять крізь стіни й не застрягають за кутами: у данжі
## будується карта прохідності (NavigationRegion3D), по якій вони
## рахують маршрут.

const LEVEL_UP_CHOICE_SCENE := preload("res://scenes/ui/level_up_choice.tscn")
const PAUSE_MENU_SCENE := preload("res://scenes/ui/pause_menu.tscn")
const JOYSTICK_SCENE := preload("res://scenes/ui/virtual_joystick.tscn")
const CAMERA_TOUCH_SCENE := preload("res://scenes/ui/camera_touch.tscn")
const COMBAT_BUTTONS_SCRIPT := preload("res://scenes/ui/combat_buttons.gd")
const ENEMY_SCRIPT := preload("res://scenes/dungeon/enemy_3d.gd")
## Портал виходу — та сама арка з вихровою пеленою, що й прохід у данж у
## Прихистку (scenes/world/haven).
const EXIT_ARCH_SCENE := preload("res://assets/models/dungeon/Arch.fbx")
const PORTAL_SHADER := preload("res://scenes/world/portal.gdshader")
## Арка в данжі менша, ніж у місті (там 1.75): стіни тут по 2 м.
const EXIT_ARCH_SCALE := 0.9
## Пелена в арці міста — 4.4 x 5.9 м при масштабі арки 1.75.
const PORTAL_SIZE := Vector2(4.4, 5.9) / 1.75 * EXIT_ARCH_SCALE
## Підійшов ближче — з'являється кнопка виходу.
const EXIT_REACH := 3.0
## Наскільки арка відступає від межі клітинок у кімнату: стіни данжу
## стоять на межі й виступають у кімнату до ~0.35 м, арка завглибшки
## ~0.9 м — так її спина впирається в лице стіни, а пелена вся перед нею.
const PORTAL_WALL_OFFSET := 0.8

## Скільки підмоги Грибного Короля може бути живою одночасно —
## і складність, і запобіжник для слабкого телефона.
const MAX_SUMMONS := 6

const MAIN_MENU_PATH := "res://scenes/ui/main_menu.tscn"
const DUNGEON_SCENE_PATH := "res://scenes/dungeon/dungeon.tscn"
## Воскресіння за відео: частка здоров'я й щит (с). Раз за похід.
const REVIVE_HP := 0.8
const REVIVE_SHIELD := 3.0

## Скільки досвіду треба на наступний рівень героя в данжі.
const XP_PER_LEVEL := 12

## ПРЕДМЕТИ В ЗАЛАХ: сила вибуху бочки й удару шипів — з силою рівня
## (по ворогах множиться на їхнє здоров'я, по герою — на шкоду рівня).
const BARREL_BLAST := 45.0
const BARREL_HERO_DAMAGE := 12.0
const TRAP_ENEMY_DAMAGE := 22.0
const TRAP_HERO_DAMAGE := 10.0

## ЗАСІДКИ: нагорода зі скрині (золото множиться на золотість рівня).
const ARENA_CHEST_GOLD := 45
const ARENA_CHEST_XP := 8
## Дрібнота орди й ватажок: частки від звичайного ворога рівня.
const MINION_HP := 0.3
const MINION_DAMAGE := 0.5
const MINION_SIZE := 0.72
## Ватажок ще й еліта з двома рисами — тож власні множники скромні.
const CHAMPION_HP := 1.4
const CHAMPION_DAMAGE := 1.1
const CHAMPION_SIZE := 1.1

## ЕЛІТА: шанс, що звичайний ворог рівня виявиться елітним (EliteAffixes),
## і скільки золота дає елітний ворог порівняно зі звичайним.
const ELITE_CHANCE := [0.07, 0.1, 0.13]
const ELITE_GOLD := 3

## СЕРІЯ УДАРІВ (ComboMeter): нагороди на порогах 10 / 25 / 50 ударів
## без пропущеного удару по собі.
const COMBO_ATTACK_SPEED := 1.15
const COMBO_DAMAGE := 1.3
const COMBO_HEAL := 0.15
const COMBO_BUFF_TIME := 6.0
const COMBO_COLOR := Color(1.0, 0.86, 0.4)
const PERFECT_DODGE_COLOR := Color(0.5, 0.95, 1.0)

## СФЕРИ ЗДОРОВ'Я (HealthOrb): шанс, що випаде зі звичайного ворога й з еліти.
const HEALTH_ORB_CHANCE := 0.1
const HEALTH_ORB_ELITE_CHANCE := 0.7

## ВІДЧУТТЯ ВБИВСТВА. Кожне вбивство на мить пригальмовує гру, а бос —
## майже на секунду: перемога має відчуватись.
const KILL_HITSTOP := 0.05
const BOSS_SLOWMO_SECONDS := 0.9
const BOSS_SLOWMO_SCALE := 0.3

## КАМЕРА. У данжі вона дивиться круто згори і не нахиляється пологіше
## за CAMERA_MAX_PITCH: з пологого кута було видно горизонт, далекі зали
## й темряву між ними. Гравцеві потрібна його зала, а не весь рівень.
const CAMERA_PITCH := -54.0
const CAMERA_MIN_PITCH := -66.0
const CAMERA_MAX_PITCH := -46.0

## ЗОЛОТО ЗА ПОХІД (числа тимчасові — баланс підженемо, коли буде більше
## рівнів). Талант "Приріст золота" додає свої відсотки, а талант
## "Удача" покращує вибір здібностей, "Стартовий рівень" дає зайвий
## вибір на вході.
const GOLD_PER_KILL := 4
const GOLD_PER_BOSS := 60
const GOLD_FOR_CLEAR := 120
const TALENT_GOLD_PER_LEVEL := 0.07
const TALENT_LUCK_PER_LEVEL := 0.04

## ПОТОКОВЕ ПІДВАНТАЖЕННЯ
##
## Данж ріжеться на шматки (див. DungeonBuilder). Тут вирішується, який
## шматок збудувати, а який сховати. Відстані залежать від якості
## графіки (PerfSettings): на слабкому телефоні видно трохи ближче, але
## завжди далі, ніж захоплює камера, тож "дірок" гравець не бачить.
##   view_distance        — далі за це (від краю шматка) шматок ховається;
##   + BUILD_AHEAD         — на цій відстані шматок починають будувати,
##                           щоб гравець підійшов уже до готового.
## Перевіряємо не щокадру, а раз на STREAM_INTERVAL — цього вистачає,
## бо герой не встигає пробігти шматок за чверть секунди.
const BUILD_AHEAD := 12.0
const STREAM_INTERVAL := 0.25

## Вороги ближче за це анімуються щокадру, далі — через кадр: на такій
## відстані різниці не видно, а скелетна анімація найдорожча на телефоні.
const ENEMY_FULL_DETAIL_DISTANCE := 13.0

@onready var player: CharacterBody3D = $Player
@onready var level_root: Node3D = $NavigationRegion3D
@onready var enemies_root: Node3D = $Enemies
@onready var hud: CanvasLayer = $HUD
@onready var status_label: Label = $HUD/StatusLabel
@onready var health_label: Label = $HUD/HealthLabel
@onready var exit_button: Button = $HUD/ExitButton

var _level_index := 0
var _xp := 0
var _hero_level := 1
var _alive_enemies := 0
var _boss_defeated := false
var _exit_position := Vector3.ZERO
var _exit_open := false
## Ближче за це до порталу — вихід сам, без кнопки.
const EXIT_WALK_IN := 0.9
var _boss_spot := Vector3.ZERO
## Скільки секунд триває похід (для підсумків) і чи вже воскресали.
var _run_time := 0.0
var _revive_used := false
var _results: RunResults
## Похід закінчився поразкою.
var _lost := false
var _exit_guide: ExitGuide
var _map_rows: Array = []
var _chunks: Array = []
var _lights: Array = []
var _stream_left := 0.0
var _run_gold := 0
var _level: Dictionary = {}
var _theme: Dictionary = {}
var _hp_scale := 1.0
## Звичайні вороги (не боси) міцніші: з 1-2 ударів падати не мають.
const MOB_HP_FACTOR := 2.6
const MOB_DAMAGE_FACTOR := 1.15
## Боси: бій має тривати, а їхні удари — відчуватись.
const BOSS_HP_FACTOR := 1.8
const BOSS_DAMAGE_FACTOR := 1.2
var _damage_scale := 1.0
var _gold_scale := 1.0
var _models: Dictionary = {}
var _alive_summons := 0
## Що герой уже взяв у цьому поході: id здібності -> рівень.
var _run_upgrades: Dictionary = {}
var _loot: LootSwarm
## Розкладка бочок, пасток і святилищ (DungeonBuilder.place_props).
var _props_plan: Dictionary = {}
var _shrine_label: Label
## Мітки ворогів усередині засідок: такі вороги не стоять із самого
## початку, а вилазять хвилями.
var _arena_spawns: Array = []
var _arena_status := ""
var _banner: Control
var _callout: Control
var _combo: ComboMeter
var _last_hp := 0.0
var _offering_ability := false
## НАВИЧКИ ПОХОДУ: новий рівень не зупиняє бій — вибір чекає, поки гравець
## сам натисне кнопку-зірку під панеллю здоров'я (на ній лічильник "+N").
var _pending_picks := 0
var _skills_button: Button
var _skills_badge: Label
var _skills_pulse: Tween
var _skills_menu: OrnateDialog
## Бос рівня і його велика смуга здоров'я внизу екрана.
var _boss: Enemy3D
## Темрява в залі боса ("darkness" в описі, остання фаза): факели згасли.
var _darkness := false
var _ambient_energy := 1.0
const DARK_AMBIENT := 0.12
var _boss_panel: Control
var _boss_bar: ProgressBar
## Мега-бос (boss_gate у описі рівня): бос не стоїть від початку, а чекає,
## поки ворота зачиняться й відгримить вступне кіно (BossIntro).
var _boss_gate: BossGate
var _pending_boss_position := Vector3.ZERO
var _hud_title: Label
var _hud_gold: CurrencyBadge
var _frame: UnitFrame
var _pause_menu: Control
var _run_over := false

## Збирання рівня розкладене на кілька кадрів і сховане за екраном
## завантаження (SceneLoader.hold): гравець бачить плавну смужку, а не
## застиглий екран. Карта прохідності печеться в окремому потоці.
func _ready() -> void:
	SceneLoader.hold()
	AudioManager.play_music(&"dungeon")
	_level_index = GameState.dungeon_level
	var level := DungeonLevels.get_level(_level_index)
	_level = level
	_theme = level.get("theme", DungeonBuilder.DEFAULT_THEME)
	_setup_sound()
	# Колір попереджень данжу: свій ("danger") або колір смолоскипів теми.
	# Ним же фарбуються ВСІ червоні попередження здібностей (CombatVfx).
	var torch: Color = _theme.get("torch", Color(1.0, 0.7, 0.35))
	Enemy3D.danger_color = _theme.get("danger", Color(torch, 0.88))
	CombatVfx.danger = Enemy3D.danger_color
	# Розумні вороги (перехоплення, оточення, ривок за втікачем) — з 5-го данжу.
	Enemy3D.smart = _level_index >= 4
	_hp_scale = float(level.stats.hp)
	_damage_scale = float(level.stats.damage)
	_gold_scale = float(level.stats.gold)
	_apply_theme()
	_map_rows = level.map
	var markers := DungeonBuilder.build_base(level.map, level_root, _theme)
	# Де стоятимуть бочки, пастки й святилища — до збирання шматків, щоб
	# прикраси не лягли на ті самі клітинки.
	_props_plan = DungeonBuilder.place_props(level.map, markers, 7919 * (_level_index + 1),
		1 if _level_index == 0 else 2)
	_chunks = markers.chunks
	_lights = markers.lights

	player.global_position = markers.start + Vector3(0, 0.2, 0)
	_exit_position = markers.exit
	_boss_spot = markers.boss
	_setup_hud(level.title)
	player.died.connect(_on_player_died)
	GameState.hero_leveled.connect(_on_hero_leveled)
	Lang.changed.connect(_on_language_changed)
	player.health_changed.connect(_on_player_health_changed)
	# Здобич з убитих ворогів летить до героя й зараховується, коли долетить.
	_loot = LootSwarm.new()
	add_child(_loot)
	_loot.setup(player)
	_loot.collected.connect(_on_loot_collected)
	PerfSettings.quality_changed.connect(_on_quality_changed)

	# Карту прохідності печемо ПІСЛЯ того, як перешкоди створено: інакше
	# ворогам не буде по чому рахувати маршрут. Печеться у фоні — тим
	# часом по одному шматку за кадр збираємо найближчі зали.
	# Меблі, скрині, мотлох завбільшки з бочку — тверді (і на карті
	# прохідності теж: вороги їх обходять, а не застрягають).
	DungeonBuilder.add_decor_obstacles(level_root.get_node("Obstacles") as StaticBody3D, _map_rows, _chunks,
		PerfSettings.get_value("decor_density"), _theme, _props_plan.reserved)
	level_root.bake_navigation_mesh(true)
	# Збираємо ВСІ шматки одразу, по одному за кадр, поки гравець дивиться
	# на смужку завантаження. На слабкому телефоні збирання шматка посеред
	# гри давало ривок щоразу, як герой заходив у нову залу; тепер під
	# час гри шматки лише ховаються й показуються — це безкоштовно.
	while _build_next_chunk():
		await get_tree().process_frame
	_update_streaming()
	if level_root.is_baking():
		await level_root.bake_finished

	_spawn_enemies(markers)
	_spawn_props()
	_spawn_arenas()
	_spawn_boss_gate()
	_spawn_throne()
	_spawn_trace()
	await _warm_up_rendering()
	_update_streaming()
	SceneLoader.release()

	# Вхідна кімната порожня, і перше, що робить гравець, — обирає
	# здібність. Талант "Стартовий рівень" дає зайві вибори одразу.
	var start_picks := 1 + GameState.get_meta_level(GameState.selected_hero_id, &"meta_start_level")
	for i in start_picks:
		await _offer_ability(true)

func _setup_hud(title: String) -> void:
	_style_hud()
	var joystick: Control = JOYSTICK_SCENE.instantiate()
	hud.add_child(joystick)
	joystick.direction_changed.connect(_on_joystick_moved)

	# Права половина екрана крутить камеру, короткий дотик по ній — удар.
	var camera_touch: Control = CAMERA_TOUCH_SCENE.instantiate()
	hud.add_child(camera_touch)
	$CameraRig.set_world_collision(false)
	$CameraRig.set_pitch_limits(CAMERA_MIN_PITCH, CAMERA_MAX_PITCH, CAMERA_PITCH)
	camera_touch.rotate_requested.connect($CameraRig.rotate_by)
	camera_touch.pitch_requested.connect($CameraRig.pitch_by)
	camera_touch.attack_held_changed.connect(player.set_attack_held)

	# Бойові кнопки — поверх зони камери: дотик по кнопці забирає кнопка.
	var combat_buttons: Control = COMBAT_BUTTONS_SCRIPT.new()
	hud.add_child(combat_buttons)
	combat_buttons.setup(player)
	_build_boss_bar()
	# Серія ударів — праворуч над бойовими кнопками.
	_combo = ComboMeter.new()
	hud.add_child(_combo)
	_combo.tier_reached.connect(_on_combo_tier)
	player.hit_landed.connect(func(_amount: float, _crit: bool) -> void: _combo.add_hit())
	player.combo_step.connect(_combo.set_combo_step)
	player.perfect_dodge.connect(_on_perfect_dodge)
	if not OS.has_feature("mobile"):
		_add_keyboard_hint()
	_add_pause_button()

	hud.move_child(exit_button, hud.get_child_count() - 1)

	UiTheme.make_primary(exit_button)
	exit_button.visible = false
	exit_button.pressed.connect(_on_exit_pressed)
	_update_status(title)
	# Підготовка в Прихистку: вечеря, гостре лезо, зілля в торбі.
	var boons := Boons.begin_run(player)
	# Здоров'я й мана — ті, з якими герой зайшов у портал.
	player.restore_vitals()
	player.potion_used.connect(func(id: String, _left: int) -> void:
		_show_banner(Potions.title(id) + "!", Potions.description(id)))
	_on_player_health_changed(player.current_hp, player.max_hp)
	if not boons.is_empty():
		get_tree().create_timer(1.2, false).timeout.connect(func() -> void:
			_show_banner("Підготовка з Прихистку", ", ".join(boons)))

## Лівий верхній кут — рамка героя (UnitFrame, як в Albion): здоров'я, мана, витривалість, досвід
## походу кільцем навколо портрета. Під нею дрібно — данж, золото, вороги; квести не показуємо.
func _style_hud() -> void:
	var corner := VBoxContainer.new()
	corner.position = Vector2(10, 8)
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corner.add_theme_constant_override("separation", 2)
	hud.add_child(corner)
	hud.move_child(corner, 0)

	_frame = UnitFrame.new()
	corner.add_child(_frame)
	_frame.set_title(String(GameState.character.get("name", "Мандрівник")))
	_frame.refresh_portrait()
	health_label.visible = false

	player.mana_changed.connect(_frame.set_mana)
	_frame.set_mana(player.mana, player.max_mana)
	_frame.set_stamina(player.stamina, player.MAX_STAMINA)
	player.stamina_changed.connect(func(current: float, maximum: float) -> void:
		if current < 0.0:
			# Спроба перекату без сил — риска блимає червоним.
			_frame.flash_stamina()
			return
		_frame.set_stamina(current, maximum))

	_hud_title = Label.new()
	UiTheme.hud_text(_hud_title, 13, UiTheme.HEADING)
	corner.add_child(_hud_title)

	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 8)
	status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corner.add_child(status_row)
	_hud_gold = CurrencyBadge.new(&"gold", 13, false)
	status_row.add_child(_hud_gold)
	status_label.reparent(status_row, false)
	UiTheme.hud_text(status_label, 13, UiTheme.TEXT_DIM.lightened(0.25))

	# Сила святилища, поки діє: назва й скільки секунд лишилось.
	_shrine_label = Label.new()
	UiTheme.hud_text(_shrine_label, 15)
	_shrine_label.visible = false

	corner.add_child(_shrine_label)
	# Кнопка навичок походу — замість плашок під панеллю (екран вільніший).
	var skills_row := HBoxContainer.new()
	skills_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corner.add_child(skills_row)
	_skills_button = UiTheme.make_icon_button("star", 52.0, "Навички походу")
	_skills_button.focus_mode = Control.FOCUS_NONE
	_skills_button.pressed.connect(_open_skills_menu)
	skills_row.add_child(_skills_button)
	_skills_badge = Label.new()
	UiTheme.hud_text(_skills_badge, 20, UiTheme.GOLD)
	_skills_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skills_badge.position = Vector2(34, -8)
	_skills_badge.visible = false
	_skills_button.add_child(_skills_badge)

## Пауза — угорі праворуч, іконка з набору. На ПК те саме робить Esc, на
## телефоні — ще й системна кнопка "назад".
func _add_pause_button() -> void:
	var button := UiTheme.make_icon_button("pause", 56.0, "Пауза")
	button.anchor_left = 1.0
	button.anchor_right = 1.0
	button.offset_left = -68.0
	button.offset_right = -12.0
	button.offset_top = 12.0
	button.offset_bottom = 68.0
	button.pressed.connect(_open_pause)
	hud.add_child(button)
	var gear := SettingsDialog.gear_button(56.0)
	gear.anchor_left = 1.0
	gear.anchor_right = 1.0
	gear.offset_left = -134.0
	gear.offset_right = -78.0
	gear.offset_top = 12.0
	gear.offset_bottom = 68.0
	gear.pressed.connect(func() -> void:
		if not _run_over and not get_tree().paused:
			SettingsDialog.open(hud))
	hud.add_child(gear)

func _open_pause() -> void:
	if _run_over or get_tree().paused or _pause_menu != null or _results != null or SceneLoader.is_busy():
		return
	get_tree().paused = true
	_pause_menu = PAUSE_MENU_SCENE.instantiate()
	_pause_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	hud.add_child(_pause_menu)
	# У данжі золото зараховується одразу — вихід забирає лише здібності
	# цього походу, тож і попередження інше, ніж у старому рані.
	_pause_menu.configure("Бій зупинено. Золото з цього походу вже твоє.",
		"Покинути данж",
		"Здібності цього походу зникнуть, золото лишиться. Вийти в місто?",
		"Так, у місто")
	_pause_menu.resumed.connect(_close_pause)
	_pause_menu.quit_confirmed.connect(func() -> void:
		_close_pause()
		_run_over = true
		_leave_to(GameState.TOWN_SCENE, "Прихисток"))

func _close_pause() -> void:
	if _pause_menu != null:
		_pause_menu.queue_free()
		_pause_menu = null
	get_tree().paused = false

## Кнопка навичок: "+N", поки є невибрані навички, — і легко пульсує.
func _update_buffs() -> void:
	if _skills_badge == null:
		return
	_skills_badge.visible = _pending_picks > 0
	_skills_badge.text = "+%d" % _pending_picks
	if _pending_picks > 0 and _skills_pulse == null:
		_skills_button.pivot_offset = _skills_button.size * 0.5
		_skills_pulse = _skills_button.create_tween().set_loops()
		_skills_pulse.tween_property(_skills_button, "scale", Vector2.ONE * 1.12, 0.45).set_trans(Tween.TRANS_SINE)
		_skills_pulse.tween_property(_skills_button, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_SINE)
	elif _pending_picks <= 0 and _skills_pulse != null:
		_skills_pulse.kill()
		_skills_pulse = null
		_skills_button.scale = Vector2.ONE

## МЕНЮ НАВИЧОК ПОХОДУ (кнопка-зірка): гра на паузі; якщо є невибрані —
## кнопка "Обрати навичку"; нижче — усі взяті навички (дотик — що робить).
func _open_skills_menu() -> void:
	if _run_over or get_tree().paused or _skills_menu != null or _results != null or _pause_menu != null:
		return
	get_tree().paused = true
	var dialog := OrnateDialog.new("Навички походу", UiTheme.control_icon("star"), UiTheme.GOLD, 620.0,
		Loc.t("рівень героя %d") % _hero_level)
	dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	_skills_menu = dialog
	dialog.closed.connect(func() -> void:
		_skills_menu = null
		if not _offering_ability:
			get_tree().paused = false)
	if _pending_picks > 0:
		dialog.add_text(Loc.t("Можна обрати нову навичку: %d") % _pending_picks, 20, UiTheme.GOLD)
	var owned: Array = []
	for upgrade: Dictionary in RunUpgrades.UPGRADES:
		if int(_run_upgrades.get(upgrade.id, 0)) > 0:
			owned.append(upgrade)
	var details := Label.new()
	if owned.is_empty():
		dialog.add_text("Поки нічого не взято — навички дають рівні героя й скрині засідок.", 16,
			Color(1, 1, 1, 0.7))
	else:
		var grid := HFlowContainer.new()
		grid.alignment = FlowContainer.ALIGNMENT_CENTER
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		dialog.body.add_child(grid)
		for upgrade: Dictionary in owned:
			grid.add_child(_skill_chip(upgrade, details))
		details = dialog.add_text("Торкнись навички — побачиш, що вона робить.", 16, Color(1, 1, 1, 0.7))
	if _pending_picks > 0:
		dialog.add_button("Обрати навичку" if _pending_picks == 1 else Loc.t("Обрати навички (%d)") % _pending_picks, true, func() -> void:
			dialog.close()
			# Усі накопичені вибори — одразу один за одним, без повернення в меню.
			while _pending_picks > 0:
				_pending_picks -= 1
				_update_buffs()
				await _offer_ability(true)
			_update_buffs())
	dialog.add_button("До бою", _pending_picks <= 0)
	hud.add_child(dialog)

## Плашка взятої навички в меню: назва й рівень; дотик — опис нижче.
func _skill_chip(upgrade: Dictionary, details: Label) -> Button:
	var level := int(_run_upgrades.get(upgrade.id, 0))
	var personal: bool = not (upgrade.scope in ["any", "melee", "ranged", "spell"])
	var accent: Color = player.hero_def.color if personal else UiTheme.GOLD
	var chip := Button.new()
	chip.focus_mode = Control.FOCUS_NONE
	chip.text = upgrade.title if level == 1 else "%s  ×%d" % [Loc.t(upgrade.title), level]
	chip.add_theme_font_size_override("font_size", 16)
	for state: String in ["normal", "hover", "pressed"]:
		var box := UiTheme.make_box(Color(UiTheme.PANEL, 0.9 if state == "normal" else 1.0), 6, 2,
			Color(accent, 0.55 if state == "normal" else 1.0))
		box.content_margin_left = 12
		box.content_margin_right = 12
		box.content_margin_top = 6
		box.content_margin_bottom = 6
		chip.add_theme_stylebox_override(state, box)
	chip.pressed.connect(func() -> void:
		if is_instance_valid(details):
			details.text = Loc.t("%s (рівень %d з %d): %s") % [Loc.t(upgrade.title), level, int(upgrade.max), Loc.t(upgrade.text)]
			details.add_theme_color_override("font_color", Color(1, 1, 1, 0.95)))
	return chip

## Підказка для ПК: які клавіші що роблять.
func _add_keyboard_hint() -> void:
	var hint := Label.new()
	# Підписи — з того, що вміє саме цей герой: у Чарівниці не "вихор".
	var action := "чари" if player.is_caster() else ("постріл" if player.is_ranged() else "удар")
	var parts: Array[String] = [Loc.t("Пробіл / ЛКМ — %s (утримуй — серія)") % Loc.t(action), Loc.t("Shift — перекат")]
	var skills: Array = player.get_skills()
	for index in mini(skills.size(), 2):
		parts.append("%s — %s" % [["E", "Q"][index], Loc.t((skills[index] as HeroSkill3D).title).to_lower()])
	parts.append(Loc.t("ПКМ — камера"))
	parts.append(Loc.t("Esc — пауза"))
	hint.text = "   •   ".join(parts)
	UiTheme.hud_text(hint, 15, Color(UiTheme.TEXT, 0.7))
	# Угорі між панеллю здоров'я і паузою: унизу рядок налазив на підписи
	# бойових кнопок.
	hint.set_anchors_preset(Control.PRESET_TOP_WIDE)
	hint.offset_left = 360.0
	hint.offset_right = -84.0
	hint.offset_top = 26.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(hint)

## Тема рівня: туман, загальне світло, тло. Колір каменю й прикраси
## задає будівельник (DungeonBuilder) — тут лише повітря й світло.
func _apply_theme() -> void:
	var environment: Environment = $WorldEnvironment.environment.duplicate()
	environment.background_color = _theme.get("background", environment.background_color)
	environment.fog_light_color = _theme.get("fog", environment.fog_light_color)
	environment.fog_density = float(_theme.get("fog_density", environment.fog_density))
	environment.ambient_light_color = _theme.get("ambient", environment.ambient_light_color)
	environment.ambient_light_energy = float(_theme.get("ambient_energy", environment.ambient_light_energy))
	$WorldEnvironment.environment = environment

## Вороги за мітками карти. Хто саме стоїть на мітці — вирішує опис
## рівня: "m" у склепах — орк, у печерах — грибовик.
func _spawn_enemies(markers: Dictionary) -> void:
	var enemies: Dictionary = _level.enemies
	var arenas: Array = _level.get("arenas", [])
	_arena_spawns.clear()
	for i in arenas.size():
		_arena_spawns.append([])
	var boss_room := _boss_hall()
	for spawn: Dictionary in markers.spawns:
		# У залі боса — лише бос (і ті, кого він кличе сам).
		if boss_room.has(DungeonBuilder.cell_of(spawn.position)):
			continue
		var arena_index := _arena_at(DungeonBuilder.cell_of(spawn.position))
		if arena_index >= 0:
			_arena_spawns[arena_index].append(spawn)
			continue
		var variants: Array = enemies.get(spawn.symbol, [])
		if variants.is_empty():
			continue
		var definition: Dictionary = variants[randi() % variants.size()]
		var group := int(definition.get("group", 1))
		for i in group:
			# Рій стоїть купкою навколо мітки, а не в одній точці.
			var offset := Vector3.ZERO
			if group > 1:
				var angle := TAU * i / group
				offset = Vector3(cos(angle), 0.0, sin(angle)) * 1.1
			_spawn_enemy(spawn.position + offset, definition, false)
	_spawn_sentinels()
	if markers.boss != Vector3.ZERO:
		if _level.get("boss_gate", false):
			# Мега-бос не виходить одразу: чекає за воротами (_spawn_boss_gate).
			_pending_boss_position = markers.boss
		else:
			_spawn_enemy(markers.boss, _level.boss, true)

## Ожилі вартові на місці частини статуй (DungeonBuilder.sentinel_spots):
## стоять кам'яні, доки герой не підійде.
func _spawn_sentinels() -> void:
	var definition: Dictionary = {}
	for group: Array in _level.enemies.values():
		for candidate: Dictionary in group:
			if candidate.has("dormant"):
				definition = candidate
	if definition.is_empty():
		return
	var boss_room := _boss_hall()
	for spot in DungeonBuilder.sentinel_spots(_map_rows):
		if not boss_room.has(DungeonBuilder.cell_of(spot)):
			_spawn_enemy(spot, definition, false)

## Клітинки зали боса, де не ставимо інших ворогів. Є ворота
## ("boss_arena") — це саме їхній прямокутник: заливання
## DungeonBuilder.boss_room у залах, відкритих у сусідні кімнати
## (грибні нетрі, скарбниця, село), захоплювало й ті кімнати — і там
## (разом із засідками) лишалось порожньо.
func _boss_hall() -> Dictionary:
	var rect: Rect2i = _level.get("boss_arena", Rect2i())
	if not _level.get("boss_gate", false) or not rect.has_area():
		return DungeonBuilder.boss_room(_map_rows)
	var hall := {}
	for z in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			hall[Vector2i(x, z)] = true
	return hall

func _arena_at(cell: Vector2i) -> int:
	var arenas: Array = _level.get("arenas", [])
	for i in arenas.size():
		if (arenas[i] as Rect2i).has_point(cell):
			return i
	return -1

## Ворота боса (рівень з "boss_gate"): ворота на всю залу з босом — герой
## заходить, виходи зачиняються, а сам бос виходить лише після вступного
## кіно (_start_boss_encounter; без кіно, якщо "boss_intro": false).
func _spawn_boss_gate() -> void:
	if not _level.get("boss_gate", false) or _pending_boss_position == Vector3.ZERO:
		return
	var rect: Rect2i = _level.get("boss_arena", Rect2i())
	_boss_gate = BossGate.new()
	add_child(_boss_gate)
	_boss_gate.setup(player, _map_rows, rect)
	_boss_gate.sealed.connect(_start_boss_encounter)

## Ворота щойно зачинились: пауза, вступне кіно (модель боса й агресивний
## напис), і лише тоді бос виринає з підлоги в бій.
var _boss_started := false

## Фон і кроки за оздобленням данжу; крижані скарбниці — сніг і вітер.
func _setup_sound() -> void:
	var decor := String(_theme.get("decor", "crypt"))
	var floor_color: Color = _theme.get("floor", Color.WHITE)
	var cold := decor in ["vault", "citadel"] and floor_color.b > floor_color.r * 1.15
	var floor_sound := &"snow" if cold else AudioManager.Map.dungeon_floor(decor)
	AudioManager.surface_provider = func(_at: Vector3) -> StringName: return floor_sound
	AudioManager.set_ambient(&"snow" if cold else AudioManager.Map.dungeon_ambient(decor))

func _start_boss_encounter() -> void:
	# Лише раз: повторний сигнал воріт не має кликати другого боса.
	if _boss_started:
		return
	_boss_started = true
	AudioManager.play_music(&"boss")
	AudioManager.play(&"boss_intro")
	var boss_def: Dictionary = _level.boss
	if _throne != null:
		await _throne_intro(boss_def)
		return
	if _level.get("boss_intro", true):
		get_tree().paused = true
		var intro := BossIntro.new()
		intro.process_mode = Node.PROCESS_MODE_ALWAYS
		hud.add_child(intro)
		intro.setup(_model(boss_def.model), boss_def.get("tint", Color.WHITE), boss_def.get("glow", Color.BLACK),
			_level.get("boss_title", boss_def.get("name", "Бос")), _level.get("boss_flavor", ""))
		await intro.finished
		intro.queue_free()
		get_tree().paused = false
	else:
		# Звичайний бос ("boss_intro": false): без кіно, лише банер.
		_show_banner(String(boss_def.get("name", "Бос")), "ворота зачинились")
	var boss := _spawn_enemy(_pending_boss_position, boss_def, true)
	var reveal_color: Color = boss_def.get("tint", Color(0.85, 0.16, 0.2))
	if reveal_color == Color.WHITE:
		reveal_color = Color(0.85, 0.16, 0.2)
	CombatVfx.shockwave(self, boss.global_position, 3.5, reveal_color, 0.5)
	CombatVfx.impact(self, boss.global_position + Vector3.UP * boss.target_height * 0.6, reveal_color, true)
	boss.emerge(1.1)
	player.shake_camera(0.2)

## Трон фінального боса ("throne" в описі рівня): стоїть у залі з самого
## початку. Бос сидить на ньому, поки герой не зайде й ворота не зачиняться.
var _throne: Node3D

func _spawn_throne() -> void:
	var info: Dictionary = _level.get("throne", {})
	if info.is_empty() or _pending_boss_position == Vector3.ZERO:
		return
	_throne = (load(String(info.model)) as PackedScene).instantiate()
	add_child(_throne)
	var height := float(info.get("height", 4.2))
	var box := AABB()
	for mesh: MeshInstance3D in _throne.find_children("*", "MeshInstance3D", true, false):
		box = box.merge(mesh.get_aabb()) if box.size != Vector3.ZERO else mesh.get_aabb()
	var size := height / maxf(box.size.y, 0.01)
	_throne.scale = Vector3.ONE * size
	# Спинкою до дальньої (північної) стіни, лицем до входу; трохи
	# втоплений у підлогу — щоб сидіння було на висоті стегон боса.
	_throne.global_position = _pending_boss_position + Vector3(0, DungeonBuilder.FLOOR_TOP - float(info.get("sink", 0.35)), -float(info.get("back", 0.45)))

## Заставка: камера на троні, бос сидить — тоді пафосно встає й ричить,
## і лише тоді починається бій. Герой тим часом стоїть.
func _throne_intro(boss_def: Dictionary) -> void:
	player.combat_input_enabled = false
	player.set_move_input(Vector2.ZERO)
	# Герой стоїть, поки йде заставка (без зеленого кола кореня).
	player.root(5.4)
	var marker: Node3D = player.get("_root_marker")
	if marker != null:
		marker.visible = false
	hud.visible = false
	var boss := _spawn_enemy(_pending_boss_position, boss_def, true)
	boss.hold_still(5.2)
	boss.face_point(boss.global_position + Vector3.BACK)
	boss.play_loop("Sit")
	var rig := get_tree().get_first_node_in_group(&"camera_rig")
	if rig != null:
		rig.set_focus(boss)
	_show_banner(String(_level.get("boss_title", boss_def.get("name", "Бос"))), String(_level.get("boss_flavor", "")))
	await get_tree().create_timer(1.6).timeout
	boss.play_once(["StandUp"])
	await get_tree().create_timer(2.3).timeout
	boss.play_once(["Roar"])
	AudioManager.play(&"boss_roar")
	CombatVfx.shockwave(self, boss.global_position, 6.0, Color(0.6, 0.3, 1.0), 0.7)
	player.shake_camera(0.3)
	await get_tree().create_timer(1.2).timeout
	if rig != null:
		rig.set_focus(null)
	hud.visible = true
	player.combat_input_enabled = true

## Засідки: зали, що зачиняються, щойно герой зайде, і вороги вилазять
## хвилями (ArenaAmbush).
func _spawn_arenas() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4201 + _level_index
	var arenas: Array = _level.get("arenas", [])
	for i in arenas.size():
		var arena := ArenaAmbush.new()
		add_child(arena)
		# Остання засідка рівня (з другого рівня) — завжди з ватажком.
		var final := i == arenas.size() - 1 and _level_index > 0
		arena.setup(player, _map_rows, arenas[i], _plan_arena_waves(_arena_spawns[i], rng, final),
			func(position: Vector3, definition: Dictionary) -> Enemy3D:
				return _spawn_enemy(position, definition, false),
			PerfSettings.get_value("arena_max_enemies"))
		arena.started.connect(_shut_out_around.bind(arena))
		arena.wave_started.connect(_on_arena_wave)
		arena.cleared.connect(_on_arena_cleared)

## Засідка почалась: вороги поза залою героя "не чують", доки вона триває,
## — інакше сусідня кімната збігалась до ґраток. Ті, хто встиг забігти
## в залу, б'ються разом із хвилями.
func _shut_out_around(arena: ArenaAmbush) -> void:
	for node in enemies_root.get_children():
		var enemy := node as Enemy3D
		if enemy != null and enemy.is_alive():
			enemy.shut_out = not arena.contains(enemy.global_position)
			# Ті, хто вже в залі, б'ються з хвилями — і теж ідуть на героя.
			if not enemy.shut_out:
				enemy.hunting = true
				enemy.alert()

func _release_shut_out() -> void:
	for node in enemies_root.get_children():
		var enemy := node as Enemy3D
		if enemy != null:
			enemy.shut_out = false
			enemy.hunting = false

## ХВИЛІ ЗАСІДКИ: 1) половина тих, хто жив у залі; 2) решта разом з
## ордою дрібноти; 3) у великій залі чи в останній засідці рівня — ще
## загін і ватажок.
func _plan_arena_waves(spawns: Array, rng: RandomNumberGenerator, final: bool) -> Array:
	var entries: Array = []
	for spawn: Dictionary in spawns:
		var variants: Array = _level.enemies.get(spawn.symbol, [])
		if variants.is_empty():
			continue
		var definition: Dictionary = variants[rng.randi() % variants.size()]
		var group := int(definition.get("group", 1))
		for i in group:
			var offset := Vector3.ZERO
			if group > 1:
				offset = Vector3(cos(TAU * i / group), 0.0, sin(TAU * i / group)) * 1.1
			entries.append({"position": spawn.position + offset, "definition": definition})
	DungeonBuilder.shuffle(entries, rng)
	var half := ceili(entries.size() / 2.0)
	var waves: Array = [entries.slice(0, half), entries.slice(half)]
	for i in int(PerfSettings.get_value("horde_size")):
		waves[1].append({"position": Vector3.INF, "definition": _minion_definition(rng)})
	if (spawns.size() >= 6 or final) and not entries.is_empty():
		var last: Array = []
		for i in ceili(entries.size() / 3.0):
			var entry: Dictionary = entries[rng.randi() % entries.size()]
			last.append({"position": entry.position, "definition": entry.definition})
		last.append({"position": Vector3.INF, "definition": _champion_definition()})
		waves.append(last)
	return waves

## Дрібнота орди: звичайний боєць рівня, але менший і слабкий — гине з
## одного-двох ударів. Косити натовп — у цьому й сенс орди.
func _minion_definition(rng: RandomNumberGenerator) -> Dictionary:
	var pool := _horde_pool()
	var base: Dictionary = pool[rng.randi() % pool.size()]
	var minion := base.duplicate()
	minion.hp = float(base.hp) * MINION_HP
	minion.damage = float(base.damage) * MINION_DAMAGE
	minion.height = float(base.height) * MINION_SIZE
	minion.speed = float(base.speed) * 1.15
	minion.xp = 1
	minion.no_elite = true
	minion.erase("group")
	return minion

## З кого набирати орду: бійці "m" рівня. Якщо їх у рівні немає (крижана
## цитадель — вартового прибрано), то наземні вороги будь-якої мітки, крім
## тотемів і сплячих статуй.
func _horde_pool() -> Array:
	var pool: Array = _level.enemies.get("m", [])
	if not pool.is_empty():
		return pool
	pool = []
	for symbol: String in _level.enemies:
		for definition: Dictionary in _level.enemies[symbol]:
			var kind: String = definition.get("kind", "melee")
			if kind in ["melee", "charger", "tank"] and not definition.has("dormant"):
				pool.append(definition)
	if pool.is_empty():
		for symbol: String in _level.enemies:
			pool.append_array(_level.enemies[symbol])
	return pool

## Ватажок: найміцніший ближній боєць рівня, більший і вдвічі з гаком
## живучіший. Дає багато досвіду.
func _champion_definition() -> Dictionary:
	var best: Dictionary = {}
	var pool := _horde_pool()
	for definition: Dictionary in pool:
		if definition.get("kind", "melee") == "melee" and (best.is_empty() or float(definition.hp) > float(best.hp)):
			best = definition
	if best.is_empty():
		best = pool[0]
	var champion := best.duplicate()
	champion.name = "Ватажок"
	champion.hp = float(best.hp) * CHAMPION_HP
	champion.damage = float(best.damage) * CHAMPION_DAMAGE
	champion.height = float(best.height) * CHAMPION_SIZE
	champion.xp = int(best.get("xp", 3)) * 3
	champion.elite = 2
	champion.erase("group")
	return champion

func _on_arena_wave(index: int, total: int) -> void:
	_arena_status = Loc.t("засідка: хвиля %d/%d") % [index, total]
	if index == 1:
		_show_banner("Засідка!", Loc.t("Виходи зачинено — вистояти %d хвилі") % total)
	else:
		_show_banner(Loc.t("Хвиля %d") % index, "остання!" if index == total else "")
	_update_status()

func _on_arena_cleared(center: Vector3) -> void:
	_arena_status = ""
	_release_shut_out()
	_show_banner("Засідку відбито!", "Скриня посеред зали")
	_update_status()
	var chest := RewardChest.new()
	chest.setup(player)
	add_child(chest)
	chest.global_position = center + Vector3(0, DungeonBuilder.FLOOR_TOP, 0)
	chest.opened.connect(_on_chest_opened)

## Нагорода засідки: золото, досвід і ще одна здібність на вибір.
func _on_chest_opened(position: Vector3) -> void:
	_loot.burst(position, LootSwarm.Kind.GOLD, int(round(ARENA_CHEST_GOLD * _gold_scale)), 10)
	_loot.burst(position, LootSwarm.Kind.XP, ARENA_CHEST_XP, 4)
	_offer_ability()

## Вільне місце для ворога поруч із бажаним: стіл, саркофаг чи колона на
## місці появи — шукаємо найближче вільне по колах довкола.
func _clear_spot(position: Vector3) -> Vector3:
	var world := get_world_3d()
	if Enemy3D.is_spot_clear(world, position):
		return position
	for ring in [0.9, 1.6, 2.4, 3.2]:
		for i in 8:
			var angle := TAU * i / 8.0
			var spot: Vector3 = position + Vector3(cos(angle), 0.0, sin(angle)) * ring
			var cell := DungeonBuilder.cell_of(spot)
			if DungeonBuilder.is_walkable(_map_rows, cell.x, cell.y) and Enemy3D.is_spot_clear(world, spot):
				return spot
	return position

## Бос перейшов у нову фазу — великий напис.
func _on_boss_phase(phase: int, title: String) -> void:
	_show_banner(title, "швидший і небезпечніший" if phase == 2 else "останній ривок!")
	if phase == 3 and _boss != null and is_instance_valid(_boss) and _boss.definition.get("darkness", false):
		_set_darkness()

## Рев гасить факели: загальне світло й факели згасають, світиться лише
## ліхтар героя та свічки на плечі боса.
func _set_darkness() -> void:
	_darkness = true
	var environment: Environment = $WorldEnvironment.environment
	_ambient_energy = environment.ambient_light_energy
	var tween := create_tween().set_parallel(true)
	tween.tween_property(environment, "ambient_light_energy", DARK_AMBIENT, 0.8)
	for light: OmniLight3D in _lights:
		if not light.has_meta("energy"):
			light.set_meta("energy", light.light_energy)
		tween.tween_property(light, "light_energy", 0.0, 0.5 + randf() * 0.4)
	player.set_torch_enabled(true)
	_boss.light_candles()

## Бос упав у темряві — факели спалахують знову, один за одним.
func _relight(center: Vector3) -> void:
	_darkness = false
	var environment: Environment = $WorldEnvironment.environment
	var tween := create_tween().set_parallel(true)
	tween.tween_property(environment, "ambient_light_energy", _ambient_energy, 1.6).set_delay(0.3)
	for light: OmniLight3D in _lights:
		var delay := 0.3 + light.global_position.distance_to(center) * 0.04
		var energy: float = light.get_meta("energy", 1.0)
		tween.tween_property(light, "light_energy", energy * 1.8, 0.25).set_delay(delay)
		tween.chain().tween_property(light, "light_energy", energy, 0.6)
	CombatVfx.shockwave(self, center, 12.0, Color(1.0, 0.75, 0.35), 1.2)

## Смуга здоров'я боса внизу посередині: видно, щойно бій почався.
func _build_boss_bar() -> void:
	_boss_panel = VBoxContainer.new()
	_boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_boss_panel.offset_left = -230.0
	_boss_panel.offset_right = 230.0
	_boss_panel.offset_top = -78.0
	_boss_panel.offset_bottom = -30.0
	_boss_panel.add_theme_constant_override("separation", 2)
	var name_label := Label.new()
	name_label.name = "Name"
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.hud_text(name_label, 18, UiTheme.HEADING)
	_boss_panel.add_child(name_label)
	_boss_bar = UiTheme.make_bar(Color(0.8, 0.16, 0.2), Vector2(460, 16))
	_boss_panel.add_child(_boss_bar)
	# Позначки фаз: на половині й чверті здоров'я бос змінюється.
	for threshold: float in BossPhases.THRESHOLDS:
		var tick := ColorRect.new()
		tick.color = Color(UiTheme.LINE, 0.8)
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tick.size = Vector2(2, 16)
		tick.position = Vector2(460.0 * threshold - 1.0, 0)
		_boss_bar.add_child(tick)
	_boss_panel.visible = false
	hud.add_child(_boss_panel)

func _update_boss_bar() -> void:
	if _boss_panel == null:
		return
	var shown := _boss != null and is_instance_valid(_boss) and _boss.is_aggro()
	_boss_panel.visible = shown
	if shown:
		(_boss_panel.get_node("Name") as Label).text = _boss.display_name
		_boss_bar.max_value = _boss.max_hp
		_boss_bar.value = _boss.current_hp

func _on_combo_tier(tier: int, title: String) -> void:
	var reward := ""
	match tier:
		1:
			player.add_attack_speed(COMBO_ATTACK_SPEED, COMBO_BUFF_TIME)
			reward = "удари швидші"
		2:
			player.add_damage_buff(COMBO_DAMAGE, COMBO_BUFF_TIME)
			reward = "+30% шкоди"
		3:
			player.heal(player.max_hp * COMBO_HEAL)
			reward = "+15% здоров'я"
	_show_callout(title, reward, COMBO_COLOR)

func _on_perfect_dodge() -> void:
	_show_callout("Ідеально!", "2 с усі удари критичні", PERFECT_DODGE_COLOR)

## Короткий напис посеред екрана ("Ідеально!", "Серія!") — вискакує й
## тане за секунду, не заважаючи бою.
func _show_callout(title: String, subtitle: String, color: Color) -> void:
	if _callout != null and is_instance_valid(_callout):
		_callout.queue_free()
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 0)
	var heading := Label.new()
	heading.text = title
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.hud_text(heading, 32, color)
	column.add_child(heading)
	if subtitle != "":
		var line := Label.new()
		line.text = subtitle
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UiTheme.hud_text(line, 16)
		column.add_child(line)
	var holder := CenterContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_and_offsets_preset(Control.PRESET_HCENTER_WIDE)
	holder.offset_top = -150.0
	holder.offset_bottom = -70.0
	holder.add_child(column)
	hud.add_child(holder)
	_callout = holder
	holder.pivot_offset = Vector2(get_viewport().get_visible_rect().size.x * 0.5, 40)
	holder.scale = Vector2.ONE * 1.35
	var tween := holder.create_tween()
	tween.tween_property(holder, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.7)
	tween.tween_property(holder, "modulate:a", 0.0, 0.35)
	tween.tween_callback(holder.queue_free)

## Великий напис угорі посередині ("Засідка!", "Хвиля 2") — на пару
## секунд, потім тане.
func _show_banner(title: String, subtitle: String) -> void:
	if _banner != null and is_instance_valid(_banner):
		_banner.queue_free()
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	holder.offset_top = 96.0
	holder.offset_bottom = 190.0
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2)
	holder.add_child(column)
	var title_row := UiTheme.make_title(title, 36)
	for child in title_row.get_children():
		if child is Label:
			UiTheme.hud_text(child as Label, 36, UiTheme.HEADING)
	column.add_child(title_row)
	if subtitle != "":
		var label := Label.new()
		label.text = subtitle
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UiTheme.hud_text(label, 17)
		column.add_child(label)
	hud.add_child(holder)
	hud.move_child(holder, 1)
	_banner = holder
	holder.modulate.a = 0.0
	var tween := holder.create_tween()
	tween.tween_property(holder, "modulate:a", 1.0, 0.2)
	tween.tween_interval(1.8)
	tween.tween_property(holder, "modulate:a", 0.0, 0.5)
	tween.tween_callback(holder.queue_free)

## Вибухові бочки, шипи й святилища — там, де їх розклав place_props.
func _spawn_props() -> void:
	var props := Node3D.new()
	props.name = "Props"
	add_child(props)
	var floor_top := Vector3(0, DungeonBuilder.FLOOR_TOP, 0)
	for position: Vector3 in _props_plan.barrels:
		var barrel := ExplosiveBarrel.new()
		barrel.collision_layer = 4
		barrel.collision_mask = 0
		var shape := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		cylinder.radius = 0.5
		cylinder.height = ExplosiveBarrel.HEIGHT
		shape.shape = cylinder
		shape.position.y = ExplosiveBarrel.HEIGHT * 0.5
		barrel.add_child(shape)
		props.add_child(barrel)
		barrel.global_position = position + floor_top
		barrel.setup(player, null)
		barrel.blast_damage = BARREL_BLAST * _hp_scale
		barrel.hero_damage = BARREL_HERO_DAMAGE * _damage_scale
	var line_index := 0
	for line: Array in _props_plan.trap_lines:
		line_index += 1
		# Плити одного рядка б'ють разом, різні рядки — зі зсувом.
		var phase := 1.0 + 0.7 * line_index
		for position: Vector3 in line:
			var trap := SpikeTrap.new()
			props.add_child(trap)
			trap.global_position = position + floor_top
			trap.setup(player, phase, 1000 + line_index)
			trap.enemy_damage = TRAP_ENEMY_DAMAGE * _hp_scale
			trap.hero_damage = TRAP_HERO_DAMAGE * _damage_scale
	for plan: Dictionary in _props_plan.shrines:
		var shrine := Shrine.new()
		shrine.setup(player, plan.kind)
		props.add_child(shrine)
		shrine.global_position = plan.position + floor_top

func _spawn_enemy(position: Vector3, definition: Dictionary, is_boss: bool) -> Enemy3D:
	var enemy: Enemy3D = ENEMY_SCRIPT.new()
	enemy.collision_layer = 4
	enemy.collision_mask = 1
	if is_boss:
		enemy.configure_boss(definition, _hp_scale * BOSS_HP_FACTOR, _damage_scale * BOSS_DAMAGE_FACTOR)
	else:
		enemy.configure(definition, _hp_scale * MOB_HP_FACTOR, _damage_scale * MOB_DAMAGE_FACTOR)
		# Еліта: риси задані в описі ("affixes"), або їх кількість ("elite"),
		# або випадок (ELITE_CHANCE). "no_elite" — ніколи (дрібнота орди).
		var affixes: Array = definition.get("affixes", [])
		var affix_count := int(definition.get("elite", 0))
		if affixes.is_empty() and affix_count == 0 and not definition.get("no_elite", false) \
				and randf() < ELITE_CHANCE[mini(_level_index, ELITE_CHANCE.size() - 1)]:
			affix_count = 1
		if affixes.is_empty() and affix_count > 0:
			affixes = EliteAffixes.INFO.keys()
			affixes.shuffle()
			affixes = affixes.slice(0, affix_count)
		if not affixes.is_empty():
			enemy.make_elite(affixes)

	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	# Капсула за зростом: великий голем не має бути "тонким" для ударів.
	var height: float = maxf(enemy.target_height, 1.0)
	capsule.radius = clampf(height * 0.28, 0.35, 0.9)
	capsule.height = maxf(height, capsule.radius * 2.0)
	shape.shape = capsule
	shape.position = Vector3(0, capsule.height * 0.5, 0)
	enemy.add_child(shape)

	enemies_root.add_child(enemy)
	enemy.global_position = _clear_spot(position) + Vector3(0, 0.2, 0)
	enemy.setup(player, _model(definition.model))
	# Тимчасове (з часом життя) — без здобичі й досвіду, як і no_loot.
	enemy.died.connect(_on_enemy_died.bind(enemy.kind, enemy.elite != null,
		bool(definition.get("no_loot", false)) or definition.has("lifetime") or String(definition.get("kind", "")) == "decoy"))
	enemy.spawn_requested.connect(_on_spawn_requested)
	enemy.ward_broken.connect(_on_ward_broken.bind(enemy))
	if is_boss:
		enemy.summon_requested.connect(_on_summon_requested)
		enemy.phases.phase_changed.connect(_on_boss_phase)
		_boss = enemy
	_alive_enemies += 1
	return enemy

func _model(path: String) -> PackedScene:
	if not _models.has(path):
		_models[path] = load(path)
	return _models[path]

## Грибний Король кличе підмогу: кілька грибочків довкола нього. Скільки
## їх може бути живими водночас — обмежено, щоб бій лишався чесним, а
## телефон — живим.
func _on_summon_requested(position: Vector3, count: int) -> void:
	var definition: Dictionary = _level.boss.get("summon", {})
	# Свого виклику немає — бос кличе звичайних ворогів свого данжу (не
	# тотеми й не здорованів), без еліти й без здобичі.
	if definition.is_empty():
		var pool: Array = []
		for group: Array in (_level.get("enemies", {}) as Dictionary).values():
			for candidate: Dictionary in group:
				if String(candidate.get("kind", "")) in ["melee", "ranged"] and float(candidate.get("hp", 0.0)) <= 130.0:
					pool.append(candidate)
		if pool.is_empty():
			return
		definition = (pool.pick_random() as Dictionary).duplicate(true)
		definition["no_elite"] = true
		definition["no_loot"] = true
		definition.erase("group")
	for i in count:
		if _alive_summons >= MAX_SUMMONS:
			return
		var angle := TAU * i / count + randf() * 0.5
		var spot := position + Vector3(cos(angle), 0.0, sin(angle)) * 2.2
		var enemy := _spawn_enemy(spot, definition, false)
		enemy.died.connect(func(_p: Vector3, _xp: int) -> void: _alive_summons -= 1)
		_alive_summons += 1
		# Покликаний виривається з-під землі.
		CombatVfx.ground_hit(level_root, spot, 0.9)

## Здібність кличе істоту (RaiseDead — мерців, Split — половинки слизу,
## Pylons — пілони довкола боса). source рахує своїх живих (summons_alive)
## — Pylons так дізнається, коли впав останній.
func _on_spawn_requested(position: Vector3, definition: Dictionary, source: Enemy3D) -> void:
	var enemy := _spawn_enemy(position, definition, false)
	if source != null and is_instance_valid(source):
		source.summons_alive += 1
		enemy.died.connect(func(_p: Vector3, _xp: int) -> void:
			if is_instance_valid(source):
				source.summons_alive -= 1)
		# Двійники живуть, лише поки живий їхній господар.
		if definition.get("kind", "") == "decoy":
			source.died.connect(func(_p: Vector3, _xp: int) -> void:
				if is_instance_valid(enemy) and enemy.is_alive():
					enemy.expire())

## Пілони боса всі впали — він на кілька секунд відкритий для ударів.
func _on_ward_broken(boss: Enemy3D) -> void:
	_show_banner(Loc.t("%s знесилений!") % Loc.t(boss.display_name), "б'є щосили")

func _on_enemy_died(position: Vector3, xp_reward: int, kind: Enemy3D.Kind, is_elite: bool, no_loot := false) -> void:
	_alive_enemies -= 1
	# Кущі з насіння, порожні панцирі — без здобичі (інакше їх фармили б).
	if no_loot:
		_update_status()
		return
	QuestBook.report("kill")
	Achievements.count("kills")
	if kind == Enemy3D.Kind.BOSS:
		Achievements.count("bosses")
	# Досвід героя (рівні 1..30, таланти): за кожного переможеного.
	GameState.add_hero_xp((80 if kind == Enemy3D.Kind.BOSS else 3) + GameState.dungeon_level, false)
	player.add_mana(player.MANA_PER_KILL)
	var is_boss := kind == Enemy3D.Kind.BOSS
	if is_boss:
		AudioManager.play_music(&"dungeon")
	# Золото й досвід вилітають фонтаном і зараховуються, коли долетять до
	# героя (_on_loot_collected). Еліта сипле втричі щедріше.
	var gold := int(round((GOLD_PER_BOSS if is_boss else GOLD_PER_KILL) * _gold_scale * (ELITE_GOLD if is_elite else 1)))
	var pieces := 12 if is_boss else (8 if is_elite else clampi(gold / 3, 1, 4))
	_loot.burst(position, LootSwarm.Kind.GOLD, gold, pieces)
	_loot.burst(position, LootSwarm.Kind.XP, xp_reward, 6 if is_boss or is_elite else clampi(xp_reward, 1, 3))
	_drop_items(position, is_boss, is_elite)
	if not is_boss and randf() < (HEALTH_ORB_ELITE_CHANCE if is_elite else HEALTH_ORB_CHANCE):
		var orb := HealthOrb.new()
		orb.setup(player)
		add_child(orb)
		orb.global_position = position + Vector3(0, DungeonBuilder.FLOOR_TOP, 0)
	if is_boss:
		_boss_defeated = true
		QuestBook.report("boss")
		if _darkness:
			_relight(position)
		_celebrate_boss(position)
		_free_mykola()
		_open_exit()
		if _boss_gate != null:
			_boss_gate.open()
	elif is_elite:
		# Упала еліта — довша зупинка кадру (без кільця на підлозі).
		CombatVfx.hitstop(get_tree(), KILL_HITSTOP * 2.0)
		player.shake_camera(0.12)
	else:
		CombatVfx.hitstop(get_tree(), KILL_HITSTOP)
	_update_status()

## Здобич: речі падають на підлогу (LootTable) — у свого героя.
var found_items: Array = []
func _drop_items(position: Vector3, is_boss: bool, is_elite: bool) -> void:
	if GameState.character.is_empty():
		return
	var drops := LootTable.roll_drop(_level_index, is_boss, is_elite)
	for i in drops.size():
		var dropped := DroppedItem.create(drops[i], player)
		add_child(dropped)
		var spread := Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * (0.0 if drops.size() == 1 else 1.3)
		dropped.global_position = position + spread + Vector3(0, DungeonBuilder.FLOOR_TOP, 0)
		dropped.picked.connect(_on_item_picked)

func _on_item_picked(item: Dictionary) -> void:
	found_items.append(item)
	QuestBook.report("loot")
	AudioManager.play(&"pickup")
	AudioManager.play(&"equip_leather", -1.0, -6.0)
	_show_banner(ItemDb.title_of(item), "Знайдено — уже в торбі")

func _on_loot_collected(kind: int, amount: int) -> void:
	if kind == LootSwarm.Kind.GOLD:
		AudioManager.play(&"gold")
		_add_gold(amount)
	else:
		AudioManager.play(&"xp")
		_add_xp(amount)

## Бос упав: сповільнення, велика хвиля й трус камери.
func _celebrate_boss(position: Vector3) -> void:
	CombatVfx.hitstop(get_tree(), BOSS_SLOWMO_SECONDS, BOSS_SLOWMO_SCALE)
	CombatVfx.shockwave(self, position, 7.0, Color(1.0, 0.78, 0.4), 0.8)
	CombatVfx.impact(self, position + Vector3.UP * 1.6, Color(1.0, 0.85, 0.45), true)
	player.shake_camera(0.35)

## Мімік вкрав золото з походу: повертає, скільки справді забрав.
func steal_gold(amount: int) -> int:
	var taken := mini(amount, _run_gold)
	if taken <= 0:
		return 0
	_run_gold -= taken
	GameState.gold = maxi(GameState.gold - taken, 0)
	_update_status()
	return taken

## Золото фонтаном на підлозі (мімік віддає вкрадене з лишком).
func drop_gold(position: Vector3, amount: int) -> void:
	if amount > 0:
		_loot.burst(position, LootSwarm.Kind.GOLD, amount, clampi(amount / 10, 3, 12))

## Золото з походу. Талант "Приріст золота" множить здобич, а
## зараховується вона одразу — щоб прогрес не пропав, якщо гравець
## загине на виході.
func _add_gold(amount: int) -> void:
	var levels := GameState.get_meta_level(GameState.selected_hero_id, &"meta_gold_gain")
	var total := int(round(amount * (1.0 + TALENT_GOLD_PER_LEVEL * levels + player.talent("gold_find") / 100.0)))
	_run_gold += total
	GameState.add_gold(total)
	_update_status()

## Досвід збирається з ворогів; за кожен рівень — нова здібність.
func _add_xp(amount: int) -> void:
	_xp += amount
	while _xp >= XP_PER_LEVEL * _hero_level:
		_xp -= XP_PER_LEVEL * _hero_level
		_hero_level += 1
		_offer_ability()
	_update_status()

## Нова навичка. Посеред бою гру не зупиняємо: вибір чекає на кнопці
## "Навички" (лічильник +N). now — показати вибір одразу (на старті походу
## й коли гравець сам натиснув "Обрати навичку" в меню).
func _offer_ability(now: bool = false) -> void:
	if not now:
		_pending_picks += 1
		_update_buffs()
		AudioManager.play(&"pickup")
		_show_callout("Новий рівень!", "навичка чекає на кнопці ★", UiTheme.GOLD)
		return
	# Вікна вибору йдуть по черзі: два вікна одночасно зняли б паузу, поки
	# друге ще відкрите.
	while _offering_ability:
		await get_tree().process_frame
	_offering_ability = true
	await _show_ability_choice()
	_offering_ability = false

func _show_ability_choice() -> void:
	var luck := TALENT_LUCK_PER_LEVEL * GameState.get_meta_level(GameState.selected_hero_id, &"meta_luck")
	# Здібності підбираються під ГЕРОЯ та його зброю: стрільцю — набої й
	# перезарядка, мечниці — замахи й лють.
	var choices := RunUpgrades.pick(player, _run_upgrades, luck)
	if choices.is_empty():
		return
	get_tree().paused = true
	AudioManager.play(&"level_up")
	var choice_ui: Node = LEVEL_UP_CHOICE_SCENE.instantiate()
	choice_ui.process_mode = Node.PROCESS_MODE_ALWAYS
	hud.add_child(choice_ui)
	choice_ui.setup_cards(_hero_level, choices)
	var picked: StringName = await choice_ui.upgrade_chosen
	AudioManager.play(&"upgrade_pick")
	choice_ui.queue_free()
	get_tree().paused = false
	_run_upgrades[picked] = int(_run_upgrades.get(picked, 0)) + 1
	_update_buffs()
	player.apply_run_upgrade(picked)
	_update_status()

## Вихід відчиняється лише після боса: у стіні кімнати боса розкривається
## портал (як прохід у данж у місті), а довкола героя з'являється
## стрілка, що веде до нього (ExitGuide).
func _open_exit() -> void:
	_exit_open = true
	var face := _exit_position
	var inward := Vector3.BACK
	var spot := _boss_spot if _boss_spot != Vector3.ZERO else _exit_position
	var wall := DungeonBuilder.portal_wall(_map_rows, DungeonBuilder.cell_of(spot))
	if not wall.is_empty():
		face = wall.face
		inward = wall.inward
	AudioManager.play(&"portal")
	var gate := _make_exit_portal()
	level_root.add_child(gate)
	gate.position = Vector3(face.x, 0.0, face.z) + inward * PORTAL_WALL_OFFSET
	gate.rotation.y = atan2(inward.x, inward.z)
	# Кнопка виходу — коли герой стоїть перед порталом.
	_exit_position = gate.position + inward * 1.2
	# Портал розкривається: виростає з нуля.
	gate.scale = Vector3(1.0, 0.05, 1.0)
	var tween := gate.create_tween()
	tween.tween_property(gate, "scale", Vector3.ONE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	CombatVfx.shockwave(self, _exit_position, 2.4, Color(0.66, 0.45, 1.0), 0.6)

	_exit_guide = ExitGuide.new()
	add_child(_exit_guide)
	_exit_guide.setup(player, _exit_position)
	_update_status()

## Арка з вихровою пеленою й фіолетовим сяйвом — дивиться вздовж +Z.
func _make_exit_portal() -> Node3D:
	var gate := Node3D.new()
	gate.name = "ExitPortal"
	var arch: Node3D = EXIT_ARCH_SCENE.instantiate()
	arch.scale = Vector3.ONE * EXIT_ARCH_SCALE
	gate.add_child(arch)
	var veil := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = PORTAL_SIZE
	veil.mesh = quad
	var material := ShaderMaterial.new()
	material.shader = PORTAL_SHADER
	veil.material_override = material
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	veil.position = Vector3(0.0, PORTAL_SIZE.y * 0.5 + 0.06, 0.12)
	gate.add_child(veil)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.66, 0.45, 1.0)
	glow.light_energy = 3.0
	glow.omni_range = 9.0
	glow.position = Vector3(0.0, 1.8, 1.6)
	gate.add_child(glow)
	return gate

## Те, що завдання просять знайти в перших склепах: лопата гробаря в малій залі
## на шляху до засідки (її не проминути), а згодом і сам Микола в залі боса.
const SHOVEL_CELL := Vector2i(16, 22)
const MYKOLA_CELL := Vector2i(13, 3)
const TRACE_REACH := 2.8
var _trace: Node3D

func _spawn_trace() -> void:
	if _level_index != 0 or QuestBook.state_of("first_dive") != "active":
		return
	_trace = QuestTrace.shovel()
	level_root.add_child(_trace)
	_trace.global_position = DungeonBuilder.cell_center(SHOVEL_CELL) + Vector3(0, DungeonBuilder.FLOOR_TOP, 0)

func _check_trace() -> void:
	if _trace == null or player.global_position.distance_to(_trace.global_position) > TRACE_REACH:
		return
	QuestBook.report("find", 1, &"mykola_shovel")
	_show_banner("Лопата гробаря Миколи", "ліхтар ще горить — він пішов глибше")
	var glow := _trace.get_node_or_null("QuestGlow")
	if glow != null:
		glow.queue_free()
	_trace = null

func _free_mykola() -> void:
	if _level_index != 0 or QuestBook.state_of("deeper") != "active":
		return
	var look := WorldNpcs.look_of(&"gravedigger", &"gravedigger")
	var mykola := (load(WorldNpcs.NPC_DIR + String(look) + ".scn") as PackedScene).instantiate() as Node3D
	level_root.add_child(mykola)
	mykola.global_position = DungeonBuilder.cell_center(MYKOLA_CELL) + Vector3(0, DungeonBuilder.FLOOR_TOP, 0)
	var players := mykola.find_children("*", "AnimationPlayer", true, false)
	var idle := String(mykola.get_meta(&"idle_anim", ""))
	if not players.is_empty() and idle != "":
		(players[0] as AnimationPlayer).play(idle)
	var away := player.global_position - mykola.global_position
	mykola.rotation.y = atan2(away.x, away.z)
	mykola.add_child(QuestGlow.highlight(2.6))
	QuestBook.report("find", 1, &"mykola")
	get_tree().create_timer(2.4, false).timeout.connect(func() -> void:
		_show_banner("Микола живий!", "«Я ховався в ніші… Дякую тобі!»"))

func _process(delta: float) -> void:
	if not _run_over:
		_run_time += delta
	_check_trace()
	_update_shrine_label()
	_update_boss_bar()
	_stream_left -= delta
	if _stream_left <= 0.0:
		_stream_left = STREAM_INTERVAL
		_update_streaming()

	if not _exit_open:
		return
	# Підійшов до відчиненого виходу — можна йти далі. Коли вже обирає,
	# куди йти, кнопка не потрібна.
	var offset := player.global_position - _exit_position
	offset.y = 0.0
	exit_button.visible = _results == null and offset.length() < EXIT_REACH
	# Зайшов просто в портал — одразу екран завершення (кнопка — запасна).
	if _results == null and offset.length() < EXIT_WALK_IN:
		_on_exit_pressed()

func _update_shrine_label() -> void:
	var buff: Dictionary = player.get_shrine_buff()
	var text := ""
	if not buff.is_empty():
		var info: Dictionary = Shrine.KINDS[buff.kind]
		text = Loc.t("%s — ще %d с") % [Loc.t(info.title), ceili(buff.left)]
		_shrine_label.add_theme_color_override("font_color", info.color)
	if text != _shrine_label.text:
		_shrine_label.text = text
		_shrine_label.visible = text != ""

## Будує те, що попереду, ховає те, що позаду, і присипляє далеких
## ворогів. Гравець цього не помічає: він просто йде коридором.
func _update_streaming() -> void:
	var origin := player.global_position
	var view_distance: float = PerfSettings.get_value("view_distance")
	var built_one := false
	for chunk: Dictionary in _chunks:
		var distance := _distance_to_chunk(origin, chunk)
		if not chunk.built and distance < view_distance + BUILD_AHEAD and not built_one:
			# За раз будуємо лише один шматок: так навіть найповільніший
			# телефон не отримає ривка посеред бігу.
			DungeonBuilder.build_chunk(_map_rows, chunk, PerfSettings.get_value("decor_density"), _theme,
				_props_plan.get("reserved", {}))
			built_one = true
		chunk.node.visible = chunk.built and distance < view_distance

	_update_lights(origin, view_distance)
	_update_enemies(origin)

## Під час завантаження: будує наступний ще не збудований шматок.
## Повертає false, коли всі зібрані.
func _build_next_chunk() -> bool:
	for chunk: Dictionary in _chunks:
		if not chunk.built:
			DungeonBuilder.build_chunk(_map_rows, chunk, PerfSettings.get_value("decor_density"), _theme,
				_props_plan.get("reserved", {}))
			return true
	return false

## ПРОГРІВ ГРАФІКИ.
##
## Відеочип готує програму малювання (шейдер) для кожного виду об'єкта
## тоді, коли вперше бачить його в кадрі. На слабкому телефоні це
## десяті частки секунди — саме такі "зависання" бували на першому ударі,
## першому снаряді, першій зустрічі з босом.
##
## Тож поки на екрані смужка завантаження, ми на кілька кадрів ставимо
## перед камерою по одному зразку всього, що з'явиться в данжі: кожного
## ворога, боса, двері виходу, всі прикраси, всі ефекти бою. Гравець
## цього не бачить (екран завантаження зверху), а шейдери вже готові.
func _warm_up_rendering() -> void:
	var holder := Node3D.new()
	add_child(holder)
	var center := player.global_position + Vector3(0, 1.0, 0)
	var models: Array = [EXIT_ARCH_SCENE, ExplosiveBarrel.BARREL_SCENE, SpikeTrap.PLATE_SCENE,
		SpikeTrap.SPIKES_SCENE, Shrine.PEDESTAL_SCENE, ArenaAmbush.BARS_SCENE, RewardChest.CHEST_SCENE]
	for symbol: String in _level.enemies:
		for definition: Dictionary in _level.enemies[symbol]:
			models.append(_model(definition.model))
	models.append(_model(_level.boss.model))
	if _level.boss.has("summon"):
		models.append(_model(_level.boss.summon.model))
	# Кого кличуть здібності (мерці, тотеми, череп) і що вони кидають (коса):
	# перша поява теж не має смикати кадр.
	var extra: Array[String] = []
	_collect_models(_level.enemies, extra)
	_collect_models(_level.boss.get("abilities", []), extra)
	for path in extra:
		var scene := _model(path)
		if not models.has(scene):
			models.append(scene)
	var step := 0
	for scene: PackedScene in models:
		var model: Node3D = scene.instantiate()
		holder.add_child(model)
		model.global_position = center + Vector3((step % 3 - 1) * 0.6, -0.8, (step / 3) * 0.6)
		model.scale = Vector3.ONE * 0.3
		step += 1
		CombatVfx.flash_model(model, Color.WHITE, 0.5)

	# Прикраси малюються пакетами (MultiMesh) — у пакета свій варіант
	# шейдера, тож і прогріваємо пакетом.
	var batcher := MeshBatcher.new()
	for scene: PackedScene in DungeonBuilder.all_decor_scenes(_theme):
		batcher.add(scene, Transform3D(Basis().scaled(Vector3.ONE * 0.3), center + Vector3(0, -0.8, 0)))
	batcher.flush(holder)

	CombatVfx.slash(holder, center, 0.0, 2.0, 150.0, Color(0.72, 0.87, 1.0), false, 0.0, 0.5)
	CombatVfx.thrust(holder, center, 0.0, 2.0, Color(0.72, 0.87, 1.0))
	# Чари: розряд блискавки й лід (кристали, уламки) — свої шейдери.
	var spark_path: Array[Vector3] = [center, center + Vector3(1.0, 0.0, 0.0)]
	CombatVfx.lightning(holder, spark_path, Color(1.0, 0.92, 0.45))
	var ice := IceVfx.make_cluster(1.0, 0.4, 0)
	holder.add_child(ice)
	ice.global_position = center - Vector3(0, 0.8, 0)
	IceVfx.chips(holder, center)
	var fire := Fx.make_fire_wall()
	holder.add_child(fire)
	fire.global_position = center - Vector3(0, 0.8, 0)
	Fx.update_fire_wall(fire, 1.0, 1.0, 1.0)
	CombatVfx.impact(holder, center, Color(1.0, 0.65, 0.25), true)
	CombatVfx.damage_number(holder, center, 12.0, true)
	CombatVfx.shockwave(holder, center, 1.5, Color(0.35, 0.95, 1.0), 0.5)
	_loot.warm_up(center)
	var marker := CombatVfx.make_ground_marker(Color(1.0, 0.22, 0.15, 0.85), 1.0, 1.0)
	holder.add_child(marker)
	marker.global_position = center - Vector3(0, 0.9, 0)
	var line := CombatVfx.make_line_marker(Color(1.0, 0.3, 0.2, 0.85), 2.0, 1.0)
	holder.add_child(line)
	line.global_position = center - Vector3(0, 0.9, 0)
	var telegraph := CombatVfx.make_telegraph(Color(1.0, 0.22, 0.15, 0.85), 1.2, PI, true)
	holder.add_child(telegraph)
	telegraph.global_position = center - Vector3(0, 0.9, 0)
	var strip := CombatVfx.make_line_telegraph(Color(1.0, 0.3, 0.2, 0.85), 2.0, 1.0)
	holder.add_child(strip)
	strip.global_position = center - Vector3(0, 0.9, 0)
	CombatVfx.impact_decal(holder, center - Vector3(0, 0.9, 0), 1.0, Color(1.0, 0.45, 0.1))
	var portal := _make_exit_portal()
	holder.add_child(portal)
	portal.global_position = center - Vector3(0, 0.9, 0)
	portal.scale = Vector3.ONE * 0.2
	var guide := ExitGuide.new()
	holder.add_child(guide)
	guide.setup(player, center + Vector3(0, 0, 20))
	var shot := EnemyProjectile.create(0.0)
	holder.add_child(shot)
	shot.global_position = center
	var bar: HealthBar3D = HealthBar3D.new()
	holder.add_child(bar)
	bar.setup(Color(0.95, 0.25, 0.25), 0.5, true)
	bar.global_position = center
	# Шейдери ефектів босів і мобів (лава, лід, вода-порожнеча, примарний
	# обідок, дим, руни, полум'я): кожен — по зразку.
	var floor_y := center - Vector3(0, 0.9, 0)
	for material: Material in [BossFx.lava_material(1.0, 1.0), BossFx.lava_material(0.5, 0.5), BossFx.ice_material(),
			BossFx.void_material(), BossFx.smoke_material(), BossFx.ghost_material(Color(1.0, 0.8, 0.4), Color(0.05, 0.03, 0.03, 0.9))]:
		var plane := BossFx.floor_plane(material, Vector2(0.6, 0.6))
		holder.add_child(plane)
		plane.global_position = floor_y
		var disc := BossFx.floor_disc(material, 0.3)
		holder.add_child(disc)
		disc.global_position = floor_y
	var glyph := BossFx.rune_glyph(Color(0.6, 0.35, 1.0, 0.8), 0.5)
	holder.add_child(glyph)
	glyph.global_position = floor_y
	for art in ["flame_05", "flame_06", "circle_05", "smoke_07"]:
		var particles := Fx.make_particles(art, Color(1.0, 0.6, 0.2, 0.9), 4, 0.5, 0.3, art.begins_with("flame"))
		holder.add_child(particles)
		particles.global_position = center
	Fx.flipbook(holder, floor_y, "fire_ring", 1.0, Color(1.0, 0.45, 0.1), 0.3, true, false, true)
	var trail := CombatVfx.make_trail(Color(0.8, 0.9, 1.0), 0.3)
	holder.add_child(trail)
	trail.global_position = center
	var themed := CombatVfx.make_telegraph(Enemy3D.danger_color, 1.0, 0.6, true)
	holder.add_child(themed)
	themed.global_position = floor_y
	var themed_line := CombatVfx.make_line_telegraph(Enemy3D.danger_color, 2.0, 1.0)
	holder.add_child(themed_line)
	themed_line.global_position = floor_y
	# Темні вихори з набору Dark Magic — лише там, де вони є (Безодня, фінал).
	if StringName(_level.get("id", &"")) in [&"abyss", &"shadow_lord"]:
		BossFx.dark_effect(holder, BossFx.DARK_AREA, floor_y, 0.3, 0.2)

	for i in 4:
		await get_tree().process_frame
	holder.queue_free()

## Шляхи до моделей усередині описів здібностей ("model", "prop", "shell").
func _collect_models(value: Variant, out: Array[String]) -> void:
	if value is Dictionary:
		for key: Variant in value:
			var item: Variant = value[key]
			if key in ["model", "prop", "shell"] and item is String and String(item).ends_with(".glb"):
				if not out.has(item):
					out.append(item)
			else:
				_collect_models(item, out)
	elif value is Array:
		for item: Variant in value:
			_collect_models(item, out)

## Відстань від героя до найближчої точки шматка на площині.
func _distance_to_chunk(origin: Vector3, chunk: Dictionary) -> float:
	var bounds: Rect2 = chunk.bounds
	var point := Vector2(origin.x, origin.z)
	var closest := point.clamp(bounds.position, bounds.end)
	return point.distance_to(closest)

## Світять лише кілька НАЙБЛИЖЧИХ смолоскипів — скільки саме, вирішує
## якість графіки. Кожне увімкнене джерело світла телефон рахує для
## кожного пікселя, тож далекі гасимо: гравець їх однаково не бачить.
func _update_lights(origin: Vector3, view_distance: float) -> void:
	var allowed: int = PerfSettings.get_value("dungeon_lights")
	var by_distance := _lights.duplicate()
	by_distance.sort_custom(func(a: OmniLight3D, b: OmniLight3D) -> bool:
		return origin.distance_squared_to(a.global_position) < origin.distance_squared_to(b.global_position))
	for i in by_distance.size():
		var light: OmniLight3D = by_distance[i]
		light.visible = i < allowed and origin.distance_to(light.global_position) < view_distance + 10.0

## Далекі вороги сплять, середні анімуються рідше, близькі — щокадру.
func _update_enemies(origin: Vector3) -> void:
	var awake_distance: float = PerfSettings.get_value("enemy_awake")
	# На низькій якості — удвічі рідше: орда оновлює багато скелетів одразу.
	var step := 2 if PerfSettings.quality == PerfSettings.Quality.LOW else 1
	for enemy in enemies_root.get_children():
		if not enemy is Enemy3D:
			continue
		var distance := origin.distance_to((enemy as Node3D).global_position)
		# Ворог засідки не спить, хоч би як далеко був у великій залі: інакше
		# частина хвилі завмирала б, і героя змушувало б її шукати.
		(enemy as Enemy3D).set_sleeping(distance > awake_distance and not (enemy as Enemy3D).hunting)
		(enemy as Enemy3D).set_animation_step(step if distance < ENEMY_FULL_DETAIL_DISTANCE else step + 1)

## Якість змінилась (гравець у меню або автоматика) — одразу
## перераховуємо світло й дальність, не чекаючи наступної перевірки.
func _on_quality_changed(_quality: int) -> void:
	_update_streaming()

func _update_status(title: String = "") -> void:
	if title != "":
		status_label.set_meta("title", title)
	var level_title: String = status_label.get_meta("title", "Данж")
	var state := Loc.t("бос попереду") if not _boss_defeated else Loc.t("вихід відчинено")
	if _arena_status != "":
		state = _arena_status
	_hud_title.text = level_title
	_frame.set_level(_hero_level)
	_hud_gold.set_amount(_run_gold)
	status_label.text = Loc.t("•   ворогів %d   •   %s") % [_alive_enemies, state]
	# Кільце досвіду — скільки лишилось до наступного вибору здібності.
	_frame.set_experience(_xp, XP_PER_LEVEL * _hero_level)

## Герой загинув — це має бути видно, а не виглядати як "застряг".
## Герой упав. Раз за похід можна повернутись у бій за відео (80%
## здоров'я й щит на 3 с); відмовився — підсумки поразки.
## Новий рівень ГЕРОЯ (не походу): очки в дерево талантів.
func _on_language_changed() -> void:
	_update_status()

func _on_hero_leveled(level: int) -> void:
	if not is_inside_tree():
		return
	_show_banner(Loc.t("Рівень героя %d!") % level, Loc.t("+%d очки талантів — вивчи їх у Мудреця") % TalentTree.POINTS_PER_LEVEL)

func _exit_tree() -> void:
	if GameState.hero_leveled.is_connected(_on_hero_leveled):
		GameState.hero_leveled.disconnect(_on_hero_leveled)
	DungeonBuilder.release_models()

func _on_player_died() -> void:
	# Мить на анімацію падіння, а вже тоді вікно.
	await get_tree().create_timer(1.1).timeout
	if _revive_used:
		_show_results(false)
		return
	_offer_revive()

func _offer_revive() -> void:
	get_tree().paused = true
	var dialog := OrnateDialog.new("Ти впав!", null, Color(1.0, 0.4, 0.35), 560.0, "Останній шанс")
	dialog.closable = false
	dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	dialog.add_text("Переглянь коротке відео — і повернешся в бій з 80% здоров'я та золотим щитом на 3 секунди.")
	dialog.add_text("Перезарядка здібностей лишиться, як була, а перекат буде готовий одразу.", 15,
		Color(1, 1, 1, 0.75))
	dialog.add_button("Відео: воскреснути", true, func() -> void:
		dialog.close()
		AdsManager.show_rewarded_ad(_on_revive_watched, _on_revive_skipped), 300.0)
	dialog.add_button("Здатися", false, func() -> void:
		dialog.close()
		_show_results(false), 200.0)
	hud.add_child(dialog)

func _on_revive_watched() -> void:
	_revive_used = true
	get_tree().paused = false
	player.revive(REVIVE_HP, REVIVE_SHIELD)
	_show_banner("Знову в бою!", Loc.t("щит на %d с") % int(REVIVE_SHIELD))

## Відео закрили раніше — пропозиція лишається (можна передумати й здатись).
func _on_revive_skipped() -> void:
	_offer_revive()

## ПІДСУМКИ ПОХОДУ (RunResults): табличка перемоги чи поразки — шкода
## героя, золото, час, дві здібності й зброя.
func _show_results(victory: bool) -> void:
	if _results != null:
		return
	_run_over = true
	_lost = not victory
	get_tree().paused = true
	_results = RunResults.new()
	_results.process_mode = Node.PROCESS_MODE_ALWAYS
	_results.setup(_results_data(victory))
	_results.home_pressed.connect(_leave_to.bind(GameState.TOWN_SCENE, "Прихисток"))
	_results.next_pressed.connect(_on_results_next.bind(victory))
	_results.double_pressed.connect(_on_double_gold_pressed)
	hud.add_child(_results)

func _results_data(victory: bool) -> Dictionary:
	var meter: Dictionary = player.damage_by_source
	var total := 0.0
	for value: float in meter.values():
		total += value
	var rows := _damage_rows(meter)
	return {
		"victory": victory,
		"level_title": _level.title,
		"seconds": int(_run_time),
		"gold": _run_gold,
		"total_damage": total,
		"hero_id": player.hero_def.id if player.hero_def != null else &"",
		"rows": rows,
		"loot": found_items,
		"can_double": _run_gold > 0,
	}

## Удари, що йдуть від самої зброї: подвійний, контрудар, ланцюгова блискавка.
const WEAPON_SOURCES: Array[StringName] = [&"weapon", &"double", &"counter", &"chain"]

## Три найбільші джерела шкоди: зброя, вміння (і звірині прийоми друїда),
## шипи. Якщо шкоди ще немає — поточні вміння й зброя з нулями.
func _damage_rows(meter: Dictionary) -> Array:
	var rows := {}
	var order: Array = []
	var weapon_row := _weapon_row()
	for source: StringName in meter:
		var key: StringName = &"weapon" if source in WEAPON_SOURCES else source
		if not rows.has(key):
			var row := weapon_row.duplicate() if key == &"weapon" else _source_row(key)
			if row.is_empty():
				continue
			row["damage"] = 0.0
			rows[key] = row
			order.append(key)
		rows[key].damage += float(meter[source])
	var sorted: Array = []
	var shown: Array = []
	order = order.filter(func(key: StringName) -> bool: return rows[key].damage > 0.0)
	order.sort_custom(func(a: StringName, b: StringName) -> bool: return rows[a].damage > rows[b].damage)
	for key: StringName in order.slice(0, 3):
		sorted.append(rows[key])
		shown.append(key)
	var spare: Array = [&"weapon"]
	for skill: HeroSkill3D in player.get_skills():
		spare.append(skill.id)
	for key: StringName in spare:
		if sorted.size() >= 3 or key in shown:
			continue
		var row := weapon_row.duplicate() if key == &"weapon" else _source_row(key)
		if not row.is_empty():
			row["damage"] = 0.0
			sorted.append(row)
	return sorted

## Рядок зброї: назва й іконка саме тієї речі, що в руках.
func _weapon_row() -> Dictionary:
	var weapon: WeaponDef = player.weapon_def
	if weapon == null:
		return {}
	var item: Dictionary = ItemDb.equipped_items().get("weapon", {})
	var icon: Texture2D = ItemDb.icon_of(item) if not item.is_empty() else null
	if icon == null:
		icon = ArtSlots.weapon_icon(weapon.id, weapon.icon)
	if icon == null:
		icon = ArtSlots.combat_icon("attack")
	var title: String = ItemDb.title_of(item) if not item.is_empty() else weapon.title
	return {"title": title, "icon": ArtSlots.icon_or_placeholder(icon, weapon.color), "color": weapon.color}

## Рядок вміння чи особливого джерела.
func _source_row(source: StringName) -> Dictionary:
	if source == &"form":
		var beast := ArtSlots.skill_icon(&"fenrir_form" if player.form == &"fenrir" else &"bear_form")
		return {"title": "Удари звіра", "icon": ArtSlots.icon_or_placeholder(beast, Color(0.6, 0.9, 0.4)),
			"color": Color(0.6, 0.9, 0.4)}
	if source == &"thorns":
		return {"title": "Шипи", "icon": ArtSlots.kit_icon("stat_armor"), "color": Color(0.8, 0.8, 0.9)}
	var skill := Skills3D.create_skill(source)
	if skill == null:
		return {}
	var icon := ArtSlots.skill_icon(skill.id)
	if icon == null:
		icon = ArtSlots.combat_icon(skill.icon_kind)
	return {"title": skill.title, "icon": ArtSlots.icon_or_placeholder(icon, skill.color), "color": skill.color}

## Жовта кнопка: відео — і золото походу ще раз.
func _on_double_gold_pressed() -> void:
	AdsManager.show_rewarded_ad(func() -> void:
		GameState.add_gold(_run_gold)
		_run_gold *= 2
		if _results != null:
			_results.set_double_done(true, _run_gold),
		func() -> void:
			if _results != null:
				_results.allow_double_again())

## Зелена кнопка підсумків: після перемоги — наступний данж (після
## останнього — місто), після поразки — цей самий данж ще раз.
func _on_results_next(victory: bool) -> void:
	var index := GameState.dungeon_level + (1 if victory else 0)
	if index >= DungeonLevels.get_level_count():
		_leave_to(GameState.TOWN_SCENE, "Прихисток")
		return
	GameState.select_dungeon_level(index)
	_leave_to(DUNGEON_SCENE_PATH, DungeonLevels.get_level(GameState.dungeon_level).title)

func _leave_to(path: String, title: String) -> void:
	get_tree().paused = false
	# Із чим герой вийшов, з тим і буде далі; після поразки — половина сил.
	if _lost:
		GameState.haven["vitals"] = [0.5, 0.5]
	else:
		player.store_vitals()
	SaveManager.save_game()
	SceneLoader.change_scene(path, title)

func _on_player_health_changed(current: float, maximum: float) -> void:
	# Пропустив удар — серія згорає.
	if _combo != null and current < _last_hp - 0.01:
		_combo.reset()
	_last_hp = current
	_frame.set_health(current, maximum)

func _on_joystick_moved(direction: Vector2) -> void:
	player.set_move_input(Vector2(direction.x, -direction.y))

## Біля порталу виходу: нагорода за рівень і табличка перемоги.
func _on_exit_pressed() -> void:
	if _results != null:
		return
	_add_gold(int(round(GOLD_FOR_CLEAR * _gold_scale)))
	GameState.unlock_next_dungeon_level()
	QuestBook.report("clear")
	GameState.add_hero_xp(100 + 40 * GameState.dungeon_level)
	exit_button.visible = false
	_show_results(true)

## Удар, перекат і вихір з клавіатури герой ловить сам (див. player_3d).
## Esc і «назад» на телефоні — пауза (закриває її саме меню паузи: на паузі
## сюди нічого не доходить).
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_open_pause()
