extends CharacterBody3D
class_name Enemy3D

## Ворог у данжі.
##
## 1. НЕ ПРОХОДИТЬ КРІЗЬ СТІНИ — справжнє фізичне тіло, рух через
##    move_and_slide(), а не телепортацією до героя.
## 2. НЕ ТУПИЙ І НЕ ЗАСТРЯГАЄ — шлях рахує NavigationAgent3D по карті
##    прохідності. Зайшов за ріг — ворог обходить кут, а не стоїть носом
##    у стіну.
## 3. НЕ Б'Є Й НЕ СТРІЛЯЄ КРІЗЬ СТІНИ — перед ударом перевіряє, чи
##    бачить героя.
##
## БІЙ, ЯКИЙ МОЖНА ЧИТАТИ Й ОБІГРАВАТИ:
##  - Перед ударом ворог ЗАМАХУЄТЬСЯ: на підлозі з'являється червона
##    зона, яка заповнюється до моменту удару. Вийшов із неї чи зробив
##    перекат — удар пройшов повз.
##  - Бос кожен третій удар б'є об землю: велике коло навколо себе.
##  - Стрілець пускає видимий снаряд, від якого можна ухилитись; підійшов
##    упритул — він відступає, щоб тримати дистанцію.
##  - Удар героя відкидає ворога, а сильний (удар ногою, вихор) ще й
##    збиває замах — агресивна гра винагороджується.
##
## ЕКОНОМІЯ НА СЛАБКИХ ТЕЛЕФОНАХ (гравцеві непомітна): маршрут і
## видимість рахуються кілька разів на секунду з розсинхроном між
## ворогами; анімація поза кадром на паузі, удалині — через кадр; ворог
## без діла не рахує фізику руху.

signal died(position: Vector3, xp_reward: int)
## Бос-закликач просить данж привести йому підмогу.
signal summon_requested(position: Vector3, count: int)
## Здібність просить данж створити істоту (мерці некроманта, половинки
## слизу, пілони боса). source — хто кличе (рахує своїх живих), або null.
signal spawn_requested(position: Vector3, definition: Dictionary, source: Enemy3D)
## Бос утратив захист пілонів — данж покаже напис.
signal ward_broken

## MELEE — б'є впритул, RANGED — стріляє, BOSS — бос, EXPLODER — біжить
## до героя й вибухає, CHARGER — розганяється по прямій.
## Голем — це MELEE з tank = true.
enum Kind {MELEE, RANGED, BOSS, EXPLODER, CHARGER}

const HEALTH_BAR_SCRIPT := preload("res://scenes/dungeon/health_bar_3d.gd")

## Колір смужки ворога. Бос отримує ту саму, але помітнішу.
const ENEMY_BAR_COLOR := Color(0.95, 0.25, 0.25)
const TELEGRAPH_COLOR := Color(1.0, 0.22, 0.15, 0.85)
const SLAM_COLOR := Color(1.0, 0.45, 0.1, 0.9)
const HIT_COLOR := Color(1.0, 0.95, 0.8)
const HEAVY_HIT_COLOR := Color(1.0, 0.65, 0.25)
## ЕЛІТА (EliteAffixes): у скільки разів більше здоров'я, шкоди, зросту
## й досвіду; смужка здоров'я золота.
const ELITE_HP := 1.8
const ELITE_DAMAGE := 1.25
const ELITE_SIZE := 1.25
const ELITE_XP := 4
const ELITE_BAR_COLOR := Color(1.0, 0.78, 0.3)

## Смерть: блідо-блакитні іскри й хвиля ("душа розвіюється") — не
## помаранчеві, щоб не плутати з червоними зонами замаху. Тіло лежить,
## поки дограє анімація, а тоді провалюється під підлогу.
const DEATH_COLOR := Color(0.78, 0.88, 1.0)
const DEATH_LINGER := 1.2
const SINK_TIME := 0.6

const GRAVITY := 20.0

const REPATH_INTERVAL := 0.3
const SIGHT_INTERVAL := 0.2

## Як швидко гасне відкидання (м/с за секунду).
const KNOCKBACK_DECAY := 28.0

## Замах: скільки секунд від початку до удару. Саме стільки гравець має,
## щоб вийти з червоної зони.
const MELEE_WINDUP := 0.55
const RANGED_WINDUP := 0.5
const BOSS_WINDUP := 0.75
const SLAM_WINDUP := 1.0
const SLAM_RADIUS := 3.6
const SLAM_EVERY := 3
## Ідеальний перекат: герой почав перекат у червоній зоні не раніше, ніж
## за стільки секунд до удару, — і вискочив.
const LATE_DODGE_WINDOW := 0.3

## Під час замаху ворог повільно довертається за героєм — достатньо, щоб
## влучити в того, хто стоїть, але не в того, хто відскочив убік.
const WINDUP_TURN_SPEED := 2.5

## Стрілець тримається не ближче за це.
const RANGED_MIN_DISTANCE := 3.5

## ВИБУХОВИЙ: підбіг — запалює ґніт (коло на підлозі), за мить вибухає.
## Убив раніше — вибуху не буде: це й є спосіб грати проти нього.
const FUSE_DISTANCE := 2.2
const FUSE_TIME := 0.95
const EXPLODE_RADIUS := 3.0
const EXPLODE_COLOR := Color(1.0, 0.55, 0.15, 0.9)

## ТАРАН: показує смугу, куди розженеться, і мчить по ній. Ухилитись —
## крок убік. Врізався в стіну — довше оговтується.
const CHARGE_WINDUP := 0.85
const CHARGE_SPEED := 13.0
const CHARGE_TIME := 0.7
const CHARGE_RECOVER := 1.0
const CHARGE_WALL_STUN := 1.6
const CHARGE_MIN_DISTANCE := 3.5
const CHARGE_MAX_DISTANCE := 13.0
const CHARGE_COLOR := Color(1.0, 0.3, 0.2, 0.85)

## Боси.
const SUMMON_COOLDOWN := 9.0
const SUMMON_COUNT := 3
const SUMMON_COLOR := Color(0.5, 1.0, 0.4, 0.9)
const VOLLEY_COOLDOWN := 5.0
const DRAGON_CHARGE_COOLDOWN := 7.5


@export var kind: Kind = Kind.MELEE
@export var max_hp := 30.0
@export var damage := 8.0
@export var move_speed := 2.8
@export var xp_reward := 3

## Радіус, у якому ворог помічає героя, і більший радіус, у якому вже
## не втрачає його з поля зору.
@export var aggro_range := 11.0
@export var leash_range := 24.0

@export var attack_range := 2.2
@export var attack_cooldown := 1.4

## Звідки "дивиться" стрілець, коли перевіряє видимість цілі.
@export var eye_height := 1.2

## Зріст ворога на екрані в метрах. Моделі з різних наборів приходять
## у зовсім різному масштабі, тож приводимо кожну до потрібного розміру.
@export var target_height := 1.7

## Налаштування з опису рівня (DungeonLevels), див. configure().
var display_name := ""
## Риси еліти; null — звичайний ворог.
var elite: EliteAffixes
## Фази боса (лише в боса).
var phases: BossPhases
## Аура фінального боса (опис "aura") — див. BossAura.
var aura: BossAura
## Опис ворога з рівня (здібності беруть із нього налаштування).
var definition: Dictionary = {}
## Зграя ("pack" в описі): поруч щонайменше count таких самих (та сама
## назва) у радіусі radius — б'є швидше в attack_speed разів. Під
## ногами тоді жевріє червоне коло: видно, що зграю краще розбити.
var _pack_factor := 1.0
var _pack_left := 0.0
## Здібності (EnemyAbility): мерехтіння, кидки, павутина, тотем...
var abilities: Array[EnemyAbility] = []
## Чи влучив останній звичайний удар (для on_strike здібностей).
var strike_landed := false
## Ваги розплати: шкода ділиться між пов'язаними ворогами (FateScaleAbility).
var fate_scale: EnemyAbility
## Тотем: стоїть на місці й сам не б'є.
var stationary := false
## Скільки живих істот, яких покликав цей ворог.
var summons_alive := 0
var _hidden := false
var _ward_factor := 1.0
var _ward_until := 0
## Пофарбовані матеріали моделей (тон і світіння з опису ворога).
static var _painted: Dictionary = {}
## Ворог за ґратами засідки: поки вона триває, героя він не помічає — не
## біжить до ґраток і не збирається там юрбою, а після бою не вривається
## в залу всією кімнатою. Вмикає й вимикає данж.
var shut_out := false
var tank := false
var slam_every := 0
var boss_style := "demon"
## Скільки метрів ворог ширяє над землею (летючі істоти).
var hover := 0.0
var projectile_color := Color(0.75, 0.35, 1.0)
var projectile_speed := 10.0
var volley := 1

var _fuse_left := -1.0
var _flash_left := 0.0
## 0 — нічого, 1 — прицілюється, 2 — мчить, 3 — оговтується.
var _charge_state := 0
var _charge_left := 0.0
var _charge_dir := Vector3.ZERO
var _charge_hit := false
## Таран за описом ("charge"): своя перезарядка (а не перерва між
## ударами), своя анімація бігу, збиває героя з ніг, після стіни —
## довше оглушення, і тоді кам'яний щит не захищає.
var _charge_cooldown_left := 0.0
var _wall_stunned := false
var _stun_stars: Node3D
## Темний щит від чаклуна: скільки шкоди ще поглине і скільки секунд діє.
var _absorb := 0.0
## Хто вдарив останнім (Player3D.deal_damage: &"weapon" чи id здібності).
var last_hit_source: StringName = &""
## Крижаний щит голема ("ice_shield"): спершу б'ють щит (жовта смуга), поки
## він цілий — здоров'я не міняється; вогонь розтоплює його одразу, і далі
## голем отримує більше ("melt_vuln").
var _shield_hp := 0.0
var _shield_max := 0.0
var _damage_taken := 1.0
## Морозна аура ("frost_aura"): поруч — герой повільніший.
var _aura_left := 0.0
var _aura_marker: MeshInstance3D
## Прикидається статуєю ("dormant"): стоїть кам'яний, доки герой не підійде.
var _dormant := false
var _visor: MeshInstance3D
## Скільки ще живе (стіна льоду: "lifetime").
var _life_left := -1.0
## Невразливий (дракон у небі).
var invulnerable := false
## Приціл героя сюди не наводиться (бос розсипався купою кісток — бити
## треба череп поруч).
var untargetable := false
## Колір попередження звичайних ударів у цьому данжі (тема рівня "danger");
## прозорий — звичайний червоний. Задає Dungeon на старті.
static var danger_color := Color(0, 0, 0, 0)
## Розумна поведінка (з 5-го данжу; dungeon.gd вмикає): вороги біжать на
## перехоплення, заходять з різних боків, наздоганяють ривком того, хто
## тікає, а стрільці цілять на випередження.
static var smart := false
const KITE_TIME := 2.2
const SPRINT_TIME := 2.0
const SPRINT_SPEED := 1.6
## Яку анімацію грати, падаючи (бос, що вже лежить купою кісток, — "Down").
var death_anims: Array = ["Death"]
## Висота моделі в стійці (після _normalize_size) — сюди вертається emerge().
var _model_rest_y := 0.0
## Літає крізь стіни й надгробки ("phasing" в описі): іде навпростець, без
## зіткнень, бачить героя крізь стіни.
var phasing := false
## Посилення тотема: шкода множиться, поки нитка тримається.
var _base_damage := 0.0
var _empower_left := 0.0
## Кістяний щит тотема ("bone_shield"): ударили — щит на seconds, він
## поглинає перший наступний удар; після того cooldown секунд нового нема.
const BONE_SHIELD_COLOR := Color(0.95, 0.9, 0.7)
var _bone_shield_left := 0.0
var _bone_shield_wait := 0.0
var _absorb_left := 0.0
var _absorb_bubble: MeshInstance3D
var _summon_left := 4.0
var _volley_left := 3.0
var _dragon_charge_left := 5.0
var _special := ""

var current_hp := 0.0
var _player: Node3D
var _agent: NavigationAgent3D
var _model: Node3D
var _animation: AnimationPlayer
## Модель помітно довертається (більше TURN_ANIM_ANGLE) — грає "Turn".
var _turning := false
const TURN_ANIM_ANGLE := 0.35
var _attack_left := 0.0
var _aggro := false
var _dying := false
var _boss_stride := 0.0
var _health_bar: HealthBar3D
var _sleeping := false

var _repath_left := 0.0
var _kite_time := 0.0
var _sprint_left := 0.0
var _last_distance := 0.0
var _sight_left := 0.0
var _can_see := false
var _on_screen := true
var _animation_step := 1
var _animation_frame := 0
var _animation_time := 0.0
var _animation_cache: Dictionary = {}
## Поки триває (с), стійка й хода не перебивають разову анімацію (удар, виття, стрибок).
var _anim_hold := 0.0
var _hit_counter := 0
## Перехід між ходою й бігом ("gait" в описі), с.
const GAIT_BLEND := 0.15

## Висота землі під точкою (x, z) — у відкритому світі її дає WorldStreamer; у данжі — підлога.
var ground_at := Callable()

var _knockback := Vector3.ZERO
## Розштовхування: вороги не стоять один в одному. Вектор, куди
## відсунутись від сусідів, рахується раз на SEPARATION_INTERVAL.
var _separation := Vector3.ZERO
var _separation_left := 0.0
const SEPARATION_INTERVAL := 0.15
const SEPARATION_SPEED := 3.0
## Втеча (палій): обраний напрямок, що не впирається в стіну.
var _flee_dir := Vector3.ZERO
var _flee_left := 0.0
const FLEE_LOOK := 2.5
## Таран: поки замахується, довертається за героєм (рад/с); останні
## CHARGE_LOCK секунд — уже ні, щоб можна було відскочити.
const CHARGE_AIM_SPEED := 2.6
const CHARGE_LOCK := 0.25
var _stagger_left := 0.0
## Удар не смикає й не зупиняє (тік кровотечі, отрути, вогню): ставить
## той, хто б'є, перед take_damage. Скидається після удару.
var quiet_next := false
## Між реакціями на звичайні удари — пауза: інакше часті постріли чи тіки
## тримали б ворога на місці («можна стояти й стріляти»).
const REACT_GAP := 0.7
var _react_left := 0.0
## Тимчасова перешкода/виклик зникає тихо: без цифри, без здобичі.
var _expiring := false
var _slow_factor := 1.0
var _slow_left := 0.0
var _frozen_left := 0.0
var _frost_marker: MeshInstance3D
var _ice_block: Node3D
var _windup_left := 0.0
var _windup_total := 0.0
var _windup_slam := false
var _attack_counter := 0
var _telegraph: MeshInstance3D
var _charging_shot: EnemyProjectile

## Стоїть на підлозі (після першого приземлення). Поки так, ворог, що
## йде маршрутом, рухається без фізики — див. _move().
var _grounded := false
var _stranded_left := 0.5
var _path_step := false
## Маршрут у відкритому світі (_chase_open): точки, поточна, чи веде він лише до найближчої досяжної.
var _open_path := PackedVector3Array()
var _open_index := 0
var _open_partial := false
static var _open_search_frame := -1

## ВІДКРИТИЙ СВІТ (WorldSpawner): землі нерівна, карти прохідності немає — ворог біжить до героя
## навпростець по землі (фізика обходить дерева й скелі), без героя повертається на своє місце
## (home) й заліковує рани, а поза мапою данжу не шукає «підлогу».
var open_world := false
var home := Vector3.INF

## Налаштовує ворога за описом із DungeonLevels. Викликати ДО того, як
## ворога додано в сцену: від цих чисел залежать смужка здоров'я й
## дальність, на якій він зупиняється.
func configure(source: Dictionary, hp_scale: float, damage_scale: float) -> void:
	definition = source
	display_name = definition.get("name", "")
	abilities = EnemyAbilities.create_all(self, definition.get("abilities", []))
	match String(definition.get("kind", "melee")):
		"ranged":
			kind = Kind.RANGED
			attack_range = 9.0
			aggro_range = 16.0
		"exploder":
			kind = Kind.EXPLODER
			aggro_range = 13.0
			attack_range = FUSE_DISTANCE
		"charger":
			kind = Kind.CHARGER
			aggro_range = 15.0
		"tank":
			kind = Kind.MELEE
			tank = true
			slam_every = int(definition.get("slam_every", 3))
			attack_range = 2.6
		"boss":
			kind = Kind.BOSS
		"totem":
			kind = Kind.MELEE
			stationary = true
			attack_range = 0.0
			aggro_range = 30.0
		"decoy":
			# Двійник боса: бігає й б'є, як справжній (слабше), але падає з
			# одного удару. Одразу бачить героя — в залі боса ховатись ніде.
			kind = Kind.MELEE
			attack_range = 2.6
			aggro_range = 40.0
		_:
			kind = Kind.MELEE
	max_hp = float(definition.get("hp", max_hp)) * hp_scale
	damage = float(definition.get("damage", damage)) * damage_scale
	move_speed = float(definition.get("speed", move_speed))
	target_height = float(definition.get("height", target_height))
	hover = float(definition.get("hover", 0.0))
	xp_reward = int(definition.get("xp", xp_reward))
	attack_cooldown = float(definition.get("cooldown", attack_cooldown))
	if definition.get("tank", false):
		tank = true
	attack_range = float(definition.get("attack_range", attack_range))
	aggro_range = float(definition.get("aggro", aggro_range))
	phasing = bool(definition.get("phasing", false))
	if definition.has("projectile"):
		var shot: Dictionary = definition.projectile
		projectile_color = shot.get("color", projectile_color)
		projectile_speed = float(shot.get("speed", projectile_speed))
		volley = int(shot.get("volley", 1))

## Зробити ворога елітним (до setup: зріст і здоров'я вже інші).
func make_elite(affix_list: Array) -> void:
	elite = EliteAffixes.new()
	for affix in affix_list:
		elite.affixes.append(int(affix))
	max_hp *= ELITE_HP
	damage *= ELITE_DAMAGE
	target_height *= ELITE_SIZE
	xp_reward *= ELITE_XP
	if elite.has(EliteAffixes.Affix.SWIFT):
		move_speed *= 1.5
		attack_cooldown *= 0.65

## Бос: окремі числа й свій набір прийомів.
func configure_boss(source: Dictionary, hp_scale: float, damage_scale: float) -> void:
	configure(source, hp_scale, damage_scale)
	kind = Kind.BOSS
	boss_style = String(definition.get("style", "demon"))
	# Перші прийоми — невдовзі після того, як бос помітив героя.
	_volley_left = 2.0
	_dragon_charge_left = 3.5
	_summon_left = 3.0
	aggro_range = 18.0
	attack_range = 3.0
	slam_every = 3
	if definition.has("aura"):
		aura = BossAura.new()
		add_child(aura)
		aura.configure(definition.aura, target_height)

## Звуки: сім'я гуків (voice_<сім'я>_aggro/attack/hurt/die) і матеріал тіла.
var _sound_family: StringName = &"beast"
var _sound_material: StringName = &"flesh"

func sound_material() -> StringName:
	return _sound_material

## Гук ворога; боси й еліта — нижчим голосом, боси ще й гучніше.
func _voice(sound: StringName, chance: float = 1.0) -> void:
	if randf() >= chance:
		return
	var boss := kind == Kind.BOSS
	var pitch := 0.82 if boss else (0.9 if elite != null else 1.0)
	AudioManager.play_at(StringName("voice_%s_%s" % [_sound_family, sound]), global_position, 4.0 if boss else 0.0, pitch)

func setup(player: Node3D, model_scene: PackedScene) -> void:
	_player = player
	_model = model_scene.instantiate()
	add_child(_model)
	_sound_family = AudioManager.Map.family(definition)
	_sound_material = AudioManager.Map.material(definition)
	paint_model(_model, definition.get("tint", Color.WHITE), definition.get("glow", Color.BLACK))
	_normalize_size()
	_model_rest_y = _model.position.y
	var players := _model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_animation = players[0]
		_loop(["Idle", "Walk", "Run", "Gallop", "Eating", "Idle_2", "Idle_2_HeadLow", "Flying_Idle", "Fast_Flying", "Turn", "Fly", "Spin", "Unlock", "Charge", "Stunned", "Idle_Rage", "Channel", "Down", "Dormant"])
		# Анімацію крутимо самі (див. _process): так її можна оновлювати
		# рідше або ставити на паузу, коли ворога не видно.
		_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		# Після удару чи чарів — назад у стійку, а не завмерти в останньому
		# кадрі (смерть лишається лежати).
		_animation.animation_finished.connect(func(_name: StringName) -> void:
			if not _dying:
				_play("Idle"))
	_add_health_bar()
	_add_screen_notifier()
	if definition.has("ice_shield"):
		_shield_max = max_hp * float(definition.ice_shield.get("ratio", 0.6))
		_shield_hp = _shield_max
		if _health_bar != null:
			_health_bar.set_color(Color(1.0, 0.82, 0.25))
	if definition.has("face_yaw"):
		_model.rotation.y = float(definition.face_yaw)
	if definition.has("dormant"):
		_make_dormant()
	if definition.has("lifetime"):
		_life_left = float(definition.lifetime)
	# Перешкода, яку не розбити (стіни порожнечі Володаря Рун).
	if bool(definition.get("invulnerable", false)):
		invulnerable = true
		untargetable = true
	if phasing:
		collision_mask = 0
		_grounded = true
	# Тверда перешкода (стіна льоду): героя й ворогів не пропускає.
	if definition.has("blocker"):
		var size: Vector3 = definition.blocker
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		shape.position = Vector3(0, size.y * 0.5, 0)
		body.add_child(shape)
		body.rotation.y = float(definition.get("face_yaw", 0.0))
		add_child(body)
		# Виростає з підлоги.
		_model.scale.y *= 0.05
		var grown := _model.scale * Vector3(1.0, 20.0, 1.0)
		create_tween().tween_property(_model, "scale", grown, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if elite != null:
		add_child(elite)
		elite.attach(self, _player)
	if kind == Kind.BOSS:
		phases = BossPhases.new()
		add_child(phases)
		phases.attach(self, _player)

func is_alive() -> bool:
	return not _dying

## Кого бити: героя чи союзника (битви сюжету).
func retarget(node: Node3D) -> void:
	_player = node

## Перефарбувати модель: tint множить колір, glow — світіння. Так із
## однієї моделі виходять різні істоти (вогняний біс, золотий вартовий).
## Матеріали кешуються: однаково пофарбовані вороги ділять їх.
static func paint_model(model: Node, tint: Color, glow: Color) -> void:
	if tint == Color.WHITE and glow == Color.BLACK:
		return
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		for surface in mesh.get_surface_override_material_count():
			var source := mesh.get_active_material(surface) as StandardMaterial3D
			if source == null:
				continue
			var key := "%d|%s|%s" % [source.get_rid().get_id(), tint.to_html(), glow.to_html()]
			if not _painted.has(key):
				var painted := source.duplicate() as StandardMaterial3D
				painted.albedo_color = source.albedo_color * tint
				if glow != Color.BLACK:
					painted.emission_enabled = true
					painted.emission = glow
					painted.emission_energy_multiplier = 1.0
				_painted[key] = painted
			mesh.set_surface_override_material(surface, _painted[key])

# --- для здібностей (EnemyAbility) ---

func get_player() -> Node3D:
	return _player

func begin_special(special: String, windup: float, color: Color, radius: float) -> void:
	_begin_special(special, windup, color, radius)

func face_player(speed: float) -> void:
	_face_player(speed)

## Одразу стати обличчям у бік yaw (радіани, 0 — уздовж +Z). Крутиться модель, не вузол ворога.
func set_facing(yaw: float) -> void:
	if _model != null:
		_model.rotation.y = yaw

## Для прийомів, що самі ведуть ворога: поворот моделі, темп, чи його тримають (оглушення, крига),
## пауза перед наступним ударом, захист разової анімації й висота землі.
func face_direction(direction: Vector3, speed: float) -> void:
	_face(direction, speed)

func model_node() -> Node3D:
	return _model

func pace() -> float:
	return _pace()

func is_held() -> bool:
	return _frozen_left > 0.0 or _stagger_left > 0.2

func rest_attack(seconds: float) -> void:
	_attack_left = maxf(_attack_left, seconds)

func hold_animation(seconds: float) -> void:
	_anim_hold = maxf(_anim_hold, seconds)

func floor_y(point: Vector3) -> float:
	if ground_at.is_valid():
		return float(ground_at.call(point.x, point.z))
	return DungeonBuilder.FLOOR_TOP

func face_point(point: Vector3) -> void:
	var direction := point - global_position
	direction.y = 0.0
	if direction.length() > 0.05:
		_face(direction, 100.0)

## Темний щит (DarkShieldAbility): зелена сфера поглинає amount шкоди.
func add_absorb(amount: float, seconds: float, color: Color, ice: bool = false) -> void:
	_absorb = amount
	_absorb_left = seconds
	if ice:
		_ice_armor(seconds)
	if _absorb_bubble == null:
		_absorb_bubble = MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.5
		sphere.height = 1.0
		sphere.radial_segments = 16
		sphere.rings = 8
		_absorb_bubble.mesh = sphere
		# Прозора сфера, що світиться лише краями: орка під нею видно.
		var material := ShaderMaterial.new()
		material.shader = _absorb_shader()
		material.set_shader_parameter(&"color", color)
		_absorb_bubble.material_override = material
		_absorb_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_absorb_bubble)
	var size := maxf(target_height * 1.25, 1.4)
	_absorb_bubble.scale = Vector3.ONE * size
	_absorb_bubble.position = Vector3(0, target_height * 0.5, 0)
	_absorb_bubble.visible = true
	CombatVfx.shockwave(get_parent(), global_position, 1.5, color, 0.35)

static var _absorb_shader_cache: Shader

static func _absorb_shader() -> Shader:
	if _absorb_shader_cache == null:
		_absorb_shader_cache = Shader.new()
		_absorb_shader_cache.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;
uniform vec4 color : source_color = vec4(0.4, 1.0, 0.5, 1.0);
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float shimmer = 0.85 + 0.15 * sin(TIME * 5.0 + UV.y * 20.0);
	ALBEDO = color.rgb * (0.05 + rim * 1.1) * shimmer;
}
"""
	return _absorb_shader_cache

## Крижаний панцир (Інейна чаклунка): довкола ворога виростають кристали
## й сиплеться іній, поки діє невразливість.
func _ice_armor(seconds: float) -> void:
	var holder := Node3D.new()
	add_child(holder)
	var material := CombatVfx.get_glow_material(Color(0.45, 0.8, 1.0))
	for i in 6:
		var crystal := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.02
		mesh.bottom_radius = 0.16
		mesh.height = target_height * 0.55
		mesh.radial_segments = 5
		mesh.rings = 1
		crystal.mesh = mesh
		crystal.material_override = material
		crystal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(crystal)
		var angle := TAU * i / 6.0
		crystal.position = Vector3(cos(angle), 0.0, sin(angle)) * body_radius() * 1.3 + Vector3.UP * mesh.height * 0.45
		crystal.rotation = Vector3(-sin(angle) * 0.35, 0.0, cos(angle) * 0.35)
	var frost := CombatVfx.make_trail(Color(0.75, 0.95, 1.0), 0.8)
	frost.local_coords = true
	frost.amount = 16
	frost.emission_sphere_radius = body_radius() * 1.4
	frost.gravity = Vector3(0, -0.6, 0)
	holder.add_child(frost)
	frost.position = Vector3.UP * target_height * 0.6
	holder.scale = Vector3(1.0, 0.05, 1.0)
	var tween := holder.create_tween()
	tween.tween_property(holder, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(maxf(seconds - 0.6, 0.1))
	tween.tween_property(holder, "scale", Vector3(1.0, 0.05, 1.0), 0.3)
	tween.tween_callback(holder.queue_free)

## Оглушений на seconds секунд: стоїть, не б'є, над головою зірочки.
func stun_for(seconds: float) -> void:
	_hold_still(seconds)
	var stars := _make_stun_stars()
	add_child(stars)
	stars.position = Vector3(0, target_height + 0.3, 0)
	stars.scale = Vector3.ONE * clampf(target_height / 1.8, 1.0, 2.5)
	var spin := stars.create_tween().set_loops(int(ceil(seconds / 0.9)))
	spin.tween_property(stars, "rotation:y", TAU, 0.9).from(0.0)
	get_tree().create_timer(seconds, false).timeout.connect(stars.queue_free)

func has_absorb() -> bool:
	return _absorb > 0.0

func _drop_absorb() -> void:
	_absorb = 0.0
	_absorb_left = 0.0
	if _absorb_bubble != null:
		_absorb_bubble.visible = false

func play_once(candidates: Array, from_time: float = 0.0) -> void:
	_play_once(candidates)
	if from_time > 0.0 and _animation != null:
		_animation.seek(from_time, true)

## Зациклена анімація (хода, обертання) — для прийомів, що самі ведуть ворога.
func play_loop(wanted: String) -> void:
	_play(wanted)

## Свічки на плечі боса (Хранитель Склепів у темряві): тепле світло й
## іскри — у темній залі боса видно лише за цим вогником.
func light_candles() -> void:
	if _model == null or _model.has_node("Candles"):
		return
	var holder := Node3D.new()
	holder.name = "Candles"
	_model.add_child(holder)
	var spot: Vector3 = definition.get("candle_spot", Vector3(0.45, 1.65, 0.0))
	holder.position = spot
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.35)
	light.light_energy = 2.2
	light.omni_range = 5.0
	light.shadow_enabled = false
	holder.add_child(light)
	var flames := CombatVfx.make_trail(Color(1.0, 0.65, 0.25), 0.45)
	flames.local_coords = true
	flames.amount = 12
	flames.direction = Vector3.UP
	flames.gravity = Vector3(0, 1.2, 0)
	flames.emission_sphere_radius = 0.12
	holder.add_child(flames)
	var flicker := light.create_tween().set_loops()
	flicker.tween_property(light, "light_energy", 1.7, 0.18)
	flicker.tween_property(light, "light_energy", 2.4, 0.22)

## Кидок свічки (Хранитель у темряві): на місці падіння — вогняна пляма.
func _throw_candle() -> void:
	var candle: Dictionary = definition.candle_throw
	var lob := LobShell.launch(get_parent(), global_position + Vector3.UP * target_height * 0.85,
		_player.global_position, _player, float(candle.get("radius", 1.0)), damage * float(candle.get("damage", 0.4)),
		Color(1.0, 0.55, 0.15), float(candle.get("pool", 3.0)), load("res://assets/models/graveyard/candle_melted.glb"), self)
	lob.arc_height = 1.6

func hold_still(seconds: float) -> void:
	_hold_still(seconds)

## Довгий каст на місці (Крижане поле): для решти коду ворог "замахується"
## — звичайні удари його не збивають і не смикають, а суперздібність збиває
## (_cancel_windup), і тоді channel_broken() стає true.
const CHANNEL_HOLD := 1.0e6

func begin_channel() -> void:
	_windup_left = CHANNEL_HOLD
	_windup_total = CHANNEL_HOLD
	_special = ""
	velocity = Vector3.ZERO

func channel_broken() -> bool:
	return _windup_left <= 0.0

func end_channel() -> void:
	_windup_left = 0.0
	_attack_left = maxf(_attack_left, attack_cooldown)

func sees_player() -> bool:
	return _sees_player()

func teleport_to(point: Vector3) -> void:
	global_position = point + Vector3.UP * 0.1
	velocity = Vector3.ZERO
	_knockback = Vector3.ZERO
	_repath_left = 0.0

## Одразу замахнутись (після мерехтіння за спину героя).
func strike_now(windup: float) -> void:
	_attack_left = 0.0
	_face_player(100.0)
	_begin_windup()
	if _windup_left > 0.0:
		_windup_total = windup
		_windup_left = windup

## Сховатись (під землю, у дим): не видно, не вдарити, приціл не бачить.
## keep_part — частина моделі, що лишається видимою (привид зникає, а
## ланцюг на руці видно): меші, у назві яких є keep_part.
func set_hidden(hidden: bool, keep_part: String = "") -> void:
	_hidden = hidden
	_model.visible = not hidden or keep_part != ""
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).visible = not hidden or (keep_part != "" and keep_part in String(node.name))
	if aura != null:
		aura.visible = not hidden
	collision_layer = 0 if hidden else 4
	if _health_bar != null:
		_health_bar.visible = not hidden and (elite != null or kind == Kind.BOSS or current_hp < max_hp)
	if hidden:
		_cancel_windup()

func is_hidden() -> bool:
	return _hidden

## Провалитись під підлогу (чаклун тікає в могилу): модель опускається за
## seconds, ворог тим часом стоїть. Назад — emerge().
func burrow_down(seconds: float) -> void:
	var tween := create_tween()
	tween.tween_property(_model, "position:y", _model_rest_y - target_height - 0.3, seconds).set_ease(Tween.EASE_IN)
	_hold_still(seconds)

## Посилення тотема: шкода ворога x factor, поки його оновлюють (seconds).
func apply_empower(factor: float, seconds: float) -> void:
	if _dying:
		return
	if _empower_left <= 0.0:
		_base_damage = damage
	damage = _base_damage * factor
	_empower_left = seconds

func is_empowered() -> bool:
	return _empower_left > 0.0

## Захист тотема: поки нитка тримається, проходить лише частка шкоди.
func apply_ward(factor: float, seconds: float) -> void:
	_ward_factor = factor
	_ward_until = Time.get_ticks_msec() + int(seconds * 1000.0)

func is_warded() -> bool:
	return Time.get_ticks_msec() < _ward_until

## Снаряд здібності (павутина, коло снарядів боса). on_hit — що ще
## зробити з героєм, коли влучив (сповільнити).
func spawn_shot(origin: Vector3, direction: Vector3, color: Color, speed: float, shot_damage: float,
		on_hit: Callable = Callable()) -> EnemyProjectile:
	var shot := EnemyProjectile.create(shot_damage, color, speed)
	shot.on_hit = on_hit
	get_parent().add_child(shot)
	shot.global_position = origin
	shot.set_charge(1.0)
	shot.launch(direction, _player, get_parent())
	return shot

## Куди дивиться ворог (кут повороту моделі й напрямок на підлозі).
func facing_angle() -> float:
	return _model.rotation.y

func facing_vector() -> Vector3:
	return _model_forward()

func is_sleeping() -> bool:
	return _sleeping

## Чи помітив ворог героя (бос — чи почався бій).
func is_aggro() -> bool:
	return _aggro and not _dying

## Відновити здоров'я (цілитель-еліта лікує сусідів).
func heal(amount: float) -> void:
	if _dying:
		return
	current_hp = minf(current_hp + amount, max_hp)
	if _health_bar != null:
		_health_bar.set_ratio(current_hp / max_hp)

## Засідка: ворог іде на героя, хоч би як далеко той був у залі, і не
## кидає погоню (leash_range не діє) — інакше у великій залі частина хвилі
## стояла б на місці, і героя змушувало б оббігати залу.
var hunting := false

## Помітити героя одразу, хоч би де він був (засідка).
func alert() -> void:
	if _dormant:
		_wake()
	_aggro = true
	_repath_left = 0.0

## Вилізти з-під підлоги (засідка): модель підіймається з порталу, а
## ворог тим часом стоїть і не б'є. Потім одразу йде на героя.
func emerge(seconds: float) -> void:
	var rest := _model_rest_y
	_model.position.y = rest - target_height - 0.3
	var tween := create_tween()
	tween.tween_property(_model, "position:y", rest, seconds).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_hold_still(seconds)
	if kind == Kind.BOSS:
		AudioManager.play(&"boss_roar")
	else:
		_voice(&"aggro", 0.5)
	alert()

## Чи наводиться сюди приціл: автоприціл героя й самонавідні чари.
## Вибухова бочка — "ворог" лише для ударів, переслідувати її не треба;
## ворога під землею не видно.
func is_aim_target() -> bool:
	return not _dying and not _hidden and not untargetable and Time.get_ticks_msec() >= smoke_until

## Димова завіса (Димар): до цього часу (мс) ворога не обрати ціллю.
var smoke_until := 0

## Смужка висить трохи вище за голову й ширшає разом із розміром ворога.
func _add_health_bar() -> void:
	# У боса смуга внизу екрана (Dungeon._build_boss_bar) — над головою зайва.
	if kind == Kind.BOSS:
		return
	_health_bar = HEALTH_BAR_SCRIPT.new()
	add_child(_health_bar)
	var is_boss := kind == Kind.BOSS
	var color := ELITE_BAR_COLOR if elite != null else ENEMY_BAR_COLOR
	_health_bar.setup(color, target_height + hover + 0.45, is_boss or elite != null, 1.0 if not is_boss else 1.8)

## Масштабує модель так, щоб її висота дорівнювала target_height.
##
## Габарити рахуємо у СВІТОВИХ координатах і переводимо в систему
## моделі: у моделей зі скелетом меш лежить у системі кістки, його
## власний розмір крихітний — і масштаб виходив у сотню разів більшим.
func _normalize_size() -> void:
	var bounds := _get_model_bounds()
	if bounds.size.y <= 0.01:
		return
	var factor := target_height / bounds.size.y
	if factor < 0.01 or factor > 100.0:
		push_warning("Дивний масштаб моделі ворога: %f" % factor)
		return
	_model.scale = Vector3.ONE * factor
	# Модель має стояти на підлозі, а не тонути в ній. Летючі ширяють.
	_model.position.y = -bounds.position.y * factor + hover

func _get_model_bounds() -> AABB:
	var to_local := _model.global_transform.affine_inverse()
	var bounds := AABB()
	var first := true
	for child in _model.find_children("*", "VisualInstance3D", true, false):
		var instance := child as VisualInstance3D
		var child_bounds: AABB = to_local * (instance.global_transform * instance.get_aabb())
		if first:
			bounds = child_bounds
			first = false
		else:
			bounds = bounds.merge(child_bounds)
	return bounds

## Відеокарта й так знає, що потрапляє в кадр; цей вузол просто
## повідомляє нам про це — безкоштовно.
func _add_screen_notifier() -> void:
	var notifier := VisibleOnScreenNotifier3D.new()
	notifier.aabb = AABB(Vector3(-0.8, 0.0, -0.8), Vector3(1.6, target_height + 0.6, 1.6))
	notifier.screen_entered.connect(func() -> void: _on_screen = true)
	notifier.screen_exited.connect(func() -> void: _on_screen = false)
	add_child(notifier)

func _ready() -> void:
	add_to_group(&"enemies")
	current_hp = max_hp
	_agent = NavigationAgent3D.new()
	# Ворог зупиняється трохи раніше цілі, інакше штовхає героя спиною.
	# До наступної точки маршруту переходить лише дійшовши до поточної
	# впритул: інакше він "зрізав" би кути й заходив у стіну.
	_agent.path_desired_distance = 0.25
	# Карта прохідності лежить на пів метра вище за підлогу (так її печуть
	# клітинки висотою 0.25 м), а ноги ворога — на самій підлозі. Без цієї
	# поправки ворог "не дотягувався" до точок маршруту по висоті й стояв.
	_agent.path_height_offset = 0.5
	_agent.target_desired_distance = attack_range * 0.8
	# Взаємне розштовхування агентів (avoidance) вимкнене: воно рахується
	# щокадру для кожного ворога, а результат нам не потрібен.
	_agent.avoidance_enabled = false
	_agent.radius = 0.5
	add_child(_agent)
	# Різний зсув у кожного: вороги не рахують маршрут усі в один кадр.
	_repath_left = randf() * REPATH_INTERVAL
	_sight_left = randf() * SIGHT_INTERVAL

## Сон: далекий ворог не рахує маршрут і не ворушить скелетом.
func set_sleeping(sleeping: bool) -> void:
	if _sleeping == sleeping:
		return
	_sleeping = sleeping
	set_physics_process(not sleeping)
	set_process(not sleeping)
	if _model != null:
		_model.visible = not sleeping

## 1 — анімація щокадру, 2 — через кадр і т.д. Задає данж за відстанню.
func set_animation_step(step: int) -> void:
	_animation_step = maxi(step, 1)

func _process(delta: float) -> void:
	if _animation == null:
		return
	# Сповільнений ворог і рухається повільно, заморожений — застигає.
	_animation_time += delta * _pace()
	_anim_hold = maxf(_anim_hold - delta * _pace(), 0.0)
	# Невидимий ворог анімацію не рахує: час накопичується й "доганяється"
	# одним кроком, щойно він з'явиться в кадрі.
	if not _on_screen:
		return
	_animation_frame += 1
	if _animation_frame % _animation_step != 0:
		return
	_animation.advance(_animation_time)
	_animation_time = 0.0

func _physics_process(delta: float) -> void:
	if _dying or _player == null:
		return
	# Здібності рахують перезарядку щокроку, а зайнята (під землею, у
	# стрибку, у тумані) сама веде ворога.
	for ability in abilities:
		ability.tick(delta)
	for ability in abilities:
		if ability.is_busy():
			return
	if _life_left > 0.0:
		_life_left -= delta
		if _life_left <= 0.0:
			expire()
			return
	if definition.has("bone_shield"):
		_tick_bone_shield(delta)
	if _empower_left > 0.0:
		_empower_left -= delta
		if _empower_left <= 0.0:
			damage = _base_damage
	if stationary:
		_process_stationary(delta)
		return

	var distance := global_position.distance_to(_player.global_position)
	if _dormant:
		velocity = Vector3.ZERO
		if distance <= float(definition.dormant.get("wake", 3.5)):
			_wake()
		return
	if definition.has("frost_aura"):
		_tick_frost_aura(delta, distance)
	_update_aggro(distance)
	_track_kite(distance, delta)
	_attack_left -= delta * _pace()
	_repath_left -= delta
	_sight_left -= delta
	_stagger_left = maxf(_stagger_left - delta, 0.0)
	_react_left -= delta
	_tick_status(delta)
	_check_stranded(delta)
	_charge_cooldown_left -= delta
	if _absorb_left > 0.0:
		_absorb_left -= delta
		if _absorb_left <= 0.0:
			_drop_absorb()
	if definition.has("pack"):
		_pack_left -= delta
		if _pack_left <= 0.0:
			_pack_left = 0.5
			_update_pack()

	# Стоїть без діла на підлозі — рухати нічого, фізику не рахуємо.
	if not _aggro and _grounded and velocity.is_zero_approx() and _knockback.is_zero_approx() and not _needs_home():
		# Звірі в спокої пасуться й тупцяють (прийом сам веде анімацію).
		for ability in abilities:
			if ability.on_calm(delta):
				return
		_play("Idle")
		return

	if not _grounded:
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	if _fuse_left >= 0.0:
		_process_fuse(delta)
	elif _charge_state != 0:
		_process_charge(delta)
	elif _windup_left > 0.0:
		_process_windup(delta * _pace())
	elif _stagger_left > 0.0:
		velocity.x = 0.0
		velocity.z = 0.0
	elif _aggro and _use_abilities(distance):
		pass
	elif _aggro:
		match kind:
			Kind.RANGED:
				_process_ranged(distance, delta)
			Kind.EXPLODER:
				_process_exploder(distance, delta)
			Kind.CHARGER:
				_process_charger(distance, delta)
			Kind.BOSS:
				if not _boss_special(distance, delta):
					_process_melee(distance, delta)
			_:
				_process_melee(distance, delta)
	elif not _walk_home(delta):
		velocity.x = 0.0
		velocity.z = 0.0
		_play("Idle")

	if phasing:
		_move_phasing(delta)
	else:
		_move(delta)

## Відкритий світ: чи далеко ворог від свого місця (тоді йому є куди йти).
func _needs_home() -> bool:
	if not open_world or home == Vector3.INF:
		return false
	var away := Vector2(global_position.x - home.x, global_position.z - home.z).length()
	return away > maxf(1.6, float(definition.get("wander", 0.0)) + 0.6) or current_hp < max_hp

## Повертається на своє місце спокійним кроком і на місці заліковує рани.
## true — ще в дорозі (рухом керує ця функція).
func _walk_home(delta: float) -> bool:
	if not _needs_home():
		return false
	var to := home - global_position
	to.y = 0.0
	if to.length() <= 1.6:
		heal(max_hp * 0.5 * delta + 0.01)
		velocity.x = 0.0
		velocity.z = 0.0
		_play("Idle")
		return false
	var direction := to.normalized()
	_face(direction, 8.0)
	var step := _along_nose(direction, move_speed * 0.8) if definition.has("gait") else direction * move_speed * 0.8
	velocity.x = step.x
	velocity.z = step.z
	_play("Walk")
	return true

## Здібність бере хід, коли ворог вільний, не на перезарядці удару й
## бачить героя (що саме потрібно — вирішує сама здібність).
func _use_abilities(distance: float) -> bool:
	if abilities.is_empty():
		return false
	for ability in abilities:
		if (_attack_left <= 0.0 or ability.instant) and ability.ready_to_use() and ability.try_use(distance):
			AudioManager.play_at(AudioManager.Map.ability_cast(ability.id), global_position)
			return true
	return false

## Тотем стоїть на місці: лише падає на підлогу, якщо з'явився трохи вище.
func _process_stationary(delta: float) -> void:
	if not _grounded:
		velocity.y -= GRAVITY * delta
		_move(delta)
	_play("Idle")

## Рух ворога.
##
## move_and_slide() — найдорожча річ, яку ворог робить щокадру: кілька
## перевірок зіткнень фігурою. Але коли ворог іде МАРШРУТОМ, вона не
## потрібна: маршрут по карті прохідності вже обходить стіни з запасом.
## Тож такий ворог просто зсувається вздовж маршруту. Повна фізика
## лишається там, де без неї не можна: падіння на старті, відкидання від
## удару, відхід стрільця (він іде не маршрутом, а геть від героя).
##
## Відкидання накладається лише на цей крок, а власна швидкість потім
## повертається точно такою, якою була, — інакше залишок накопичувався б.
func _move(delta: float) -> void:
	var has_knockback := not _knockback.is_zero_approx()
	var moving := not Vector2(velocity.x, velocity.z).is_zero_approx()
	# Сповільнення діє на власний крок ворога, відкидання — ні.
	var pace := _pace()
	if _grounded and not has_knockback and _path_step:
		global_position.x += velocity.x * pace * delta
		global_position.z += velocity.z * pace * delta
	elif has_knockback or moving or not _grounded:
		var own_velocity := velocity
		velocity.x = velocity.x * pace + _knockback.x
		velocity.z = velocity.z * pace + _knockback.z
		move_and_slide()
		_grounded = is_on_floor()
		velocity.x = own_velocity.x
		velocity.z = own_velocity.z
	_knockback = _knockback.move_toward(Vector3.ZERO, KNOCKBACK_DECAY * delta)
	if kind == Kind.BOSS and moving and _grounded:
		_boss_footstep(Vector2(velocity.x, velocity.z).length() * pace * delta)
	_path_step = false
	_separate(delta)

## Важкі кроки боса: земля гуде тим частіше, що швидше він іде.
func _boss_footstep(distance: float) -> void:
	_boss_stride += distance
	if _boss_stride >= 1.9:
		_boss_stride = 0.0
		AudioManager.play_at(&"boss_step", global_position)

## Рух крізь стіни (привид): без фізики, просто зсув; висота — підлога.
func _move_phasing(delta: float) -> void:
	var pace := _pace()
	global_position.x += (velocity.x * pace + _knockback.x) * delta
	global_position.z += (velocity.z * pace + _knockback.z) * delta
	global_position.y = DungeonBuilder.FLOOR_TOP
	velocity.y = 0.0
	_knockback = _knockback.move_toward(Vector3.ZERO, KNOCKBACK_DECAY * delta)

## Відкритий світ: до героя навпростець, а якщо між ними мур, будівля чи ліс — маршрутом по карті
## прохідності (WorldNav), як ходить сам герой. Не дійти (герой за парканом) — стає біля перешкоди.
func _chase_open(delta: float) -> void:
	if _repath_left <= 0.0:
		_repath_left = REPATH_INTERVAL
		_open_refresh()
	if _open_path.is_empty():
		_chase_direct(delta)
		return
	while _open_index < _open_path.size():
		var left := _open_path[_open_index] - global_position
		left.y = 0.0
		if left.length() > 0.7:
			break
		_open_index += 1
	if _open_index >= _open_path.size():
		_open_path = PackedVector3Array()
		if _open_partial:
			velocity.x = 0.0
			velocity.z = 0.0
			_play("Idle")
			return
		_chase_direct(delta)
		return
	var step := _open_path[_open_index] - global_position
	step.y = 0.0
	_chase_toward(step.normalized(), delta)

## Перераховує маршрут: порожній, якщо до героя видно напряму.
func _open_refresh() -> void:
	_open_path = PackedVector3Array()
	_open_index = 0
	_open_partial = false
	var nav := WorldNav.shared()
	if not nav.is_loaded():
		return
	var here := Vector2(global_position.x, global_position.z)
	var goal := Vector2(_player.global_position.x, _player.global_position.z)
	if nav.line_clear(here, goal, PackedVector2Array(), 0.8):
		return
	# Один пошук за кадр на всіх ворогів: решта дочекається наступного кадру.
	var frame := Engine.get_process_frames()
	if frame == _open_search_frame:
		_repath_left = 0.03
		return
	_open_search_frame = frame
	_open_path = nav.find_path(global_position, _player.global_position)
	_open_partial = nav.last_partial

## Навпростець до героя (привид летить крізь стіни).
func _chase_direct(delta: float) -> void:
	var direction := _player.global_position - global_position
	direction.y = 0.0
	if direction.length() < 0.05:
		return
	_chase_toward(direction.normalized(), delta)

func _chase_toward(direction: Vector3, delta: float) -> void:
	var speed := move_toward(Vector2(velocity.x, velocity.z).length(), move_speed * _speed_mul(), 12.0 * delta)
	_face(direction, 10.0)
	var step := _along_nose(direction, speed) if definition.has("gait") else direction * speed
	velocity.x = step.x
	velocity.z = step.z
	_play("Walk")

## Звірі не їздять боком: ідуть туди, куди дивиться морда, а на крутому розвороті спершу
## повертаються.
func _along_nose(way: Vector3, speed: float) -> Vector3:
	var nose := _model_forward()
	return nose * speed * clampf(nose.dot(way), 0.0, 1.0)

## Кістяний щит: тікає час щита й перепочинку; щит скінчився — сфера гасне.
func _tick_bone_shield(delta: float) -> void:
	_bone_shield_wait = maxf(_bone_shield_wait - delta, 0.0)
	if _bone_shield_left > 0.0:
		_bone_shield_left -= delta
		if _bone_shield_left <= 0.0:
			_drop_absorb()
			_bone_shield_wait = float(definition.bone_shield.get("cooldown", 3.0))

## Сусіди надто близько — відсуваємось (з фізикою: не в стіну й не в стіл).
## Бос і важкі ("tank") не відсуваються — від них відсуваються інші.
func _separate(delta: float) -> void:
	_separation_left -= delta
	if _separation_left <= 0.0:
		_separation_left = SEPARATION_INTERVAL
		_separation = Vector3.ZERO
		if kind != Kind.BOSS and not tank and not stationary:
			var mine := body_radius()
			for node in get_tree().get_nodes_in_group(&"enemies"):
				var other := node as Enemy3D
				if other == null or other == self or not other.is_alive() or other.is_sleeping():
					continue
				var offset := global_position - other.global_position
				offset.y = 0.0
				var reach := mine + other.body_radius()
				var distance := offset.length()
				if distance >= reach:
					continue
				if distance < 0.01:
					offset = Vector3(randf() - 0.5, 0.0, randf() - 0.5)
					distance = 0.01
				_separation += offset / distance * (reach - distance) / reach
	if _separation.is_zero_approx() or not _grounded:
		return
	move_and_collide(_separation.limit_length(1.0) * SEPARATION_SPEED * delta)

## Прицілювання тарана ("windup" у "charge").
func _charge_windup() -> float:
	return float(definition.get("charge", {}).get("windup", CHARGE_WINDUP))

## Радіус тіла (як у капсули, яку ставить данж).
func body_radius() -> float:
	return clampf(maxf(target_height, 1.0) * 0.28, 0.35, 0.9)

## Куди тікати від героя: прямо геть, а якщо там близько стіна — під кутом.
func _pick_flee_direction() -> Vector3:
	var away := global_position - _player.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.05 else Vector3.FORWARD
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * 0.8
	for degrees in [0.0, 35.0, -35.0, 70.0, -70.0, 105.0, -105.0]:
		var direction := away.rotated(Vector3.UP, deg_to_rad(degrees))
		var query := PhysicsRayQueryParameters3D.create(from, from + direction * FLEE_LOOK, 1)
		query.exclude = [get_rid()]
		if space.intersect_ray(query).is_empty():
			return direction
	return Vector3.ZERO

## Помітив — переслідує; поки не втік далеко, не забуває.
##
## Героя, що сховався (димова завіса асасина), ворог не бачить узагалі:
## губить ціль і кидає замах.
func _update_aggro(distance: float) -> void:
	if shut_out or (_player.has_method("is_targetable") and not _player.is_targetable()):
		if _aggro:
			_aggro = false
			_cancel_windup()
		return
	if not _aggro and (hunting or distance <= aggro_range):
		_aggro = true
		_repath_left = 0.0   # помітив — одразу прокладає маршрут
		_voice(&"aggro", 1.0 if kind == Kind.BOSS else 0.6)
	elif _aggro and distance > leash_range and not hunting:
		_aggro = false

func _process_melee(distance: float, delta: float) -> void:
	# Далеко — або близько, але між нами стіна: іде маршрутом в обхід.
	if distance > attack_range or not _sees_player():
		# "anchored": не ходить (хробак на поверхні) — лише дивиться на героя.
		if definition.get("anchored", false):
			velocity.x = 0.0
			velocity.z = 0.0
			_face_player(8.0)
			_play("Idle")
		elif phasing:
			_chase_direct(delta)
		else:
			_move_along_path(delta)
		return
	velocity.x = 0.0
	velocity.z = 0.0
	_face_player(10.0)
	_try_begin_windup()

## Стрілець тримає дистанцію: не бачить — підходить, задалеко —
## підходить, упритул — відступає. Стріляє лише тоді, коли бачить.
func _process_ranged(distance: float, delta: float) -> void:
	# Втеча ("flee"): герой підійшов близько — розвертається й тікає бігом.
	var flee: Dictionary = definition.get("flee", {})
	if not flee.is_empty() and distance < float(flee.get("distance", 4.5)):
		_flee_left -= delta
		if _flee_left <= 0.0:
			_flee_left = 0.3
			_flee_dir = _pick_flee_direction()
		# Загнали в кут — тікати нікуди, тоді б'ється (кидає далі).
		if not _flee_dir.is_zero_approx():
			var speed := move_speed * float(flee.get("speed", 1.3))
			velocity.x = move_toward(velocity.x, _flee_dir.x * speed, 20.0 * delta)
			velocity.z = move_toward(velocity.z, _flee_dir.z * speed, 20.0 * delta)
			_face(_flee_dir, 14.0)
			_play("Run")
			return
	if not _sees_player() or distance > attack_range:
		_move_along_path(delta)
		return
	if distance < RANGED_MIN_DISTANCE:
		var away := global_position - _player.global_position
		away.y = 0.0
		away = away.normalized()
		velocity.x = move_toward(velocity.x, away.x * move_speed, 12.0 * delta)
		velocity.z = move_toward(velocity.z, away.z * move_speed, 12.0 * delta)
		_play("Walk")
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	_face_player(10.0)
	# "no_shot": звичайних пострілів немає — лише прийоми (палій кидає глечики).
	if not definition.get("no_shot", false):
		_try_begin_windup()

## Іде до героя МАРШРУТОМ по карті прохідності.
func _move_along_path(delta: float) -> void:
	if open_world:
		_chase_open(delta)
		return
	if _repath_left <= 0.0:
		_repath_left = REPATH_INTERVAL
		_agent.target_position = _chase_point()
	if _agent.is_navigation_finished():
		velocity.x = 0.0
		velocity.z = 0.0
		return
	var next_point := _agent.get_next_path_position()
	var direction := (next_point - global_position)
	direction.y = 0.0
	if direction.length() < 0.01:
		return
	direction = direction.normalized()
	# Напрямок — точно на наступну точку маршруту, плавно набирається лише
	# швидкість. Так ворог іде рівно по лінії маршруту, яка вже обходить
	# стіни з запасом, і не зрізає кутів (поворот моделі й так плавний).
	var speed := move_toward(Vector2(velocity.x, velocity.z).length(), move_speed * _speed_mul(), 12.0 * delta)
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	_path_step = true
	_face(direction, 10.0)
	_play("Run" if _sprint_left > 0.0 else "Walk")

## Куди бігти: без розумної поведінки — просто до героя. З нею — туди,
## де герой буде (перехоплення), і кожен заходить зі свого боку (кут за
## номером ворога), а не всі чергою в лоб.
func _chase_point() -> Vector3:
	var target := _player.global_position
	if not smart or kind == Kind.RANGED:
		return target
	var to := target - global_position
	to.y = 0.0
	var gap := to.length()
	if _player is CharacterBody3D:
		var run := (_player as CharacterBody3D).velocity
		run.y = 0.0
		target += run * clampf(gap / maxf(move_speed, 0.5), 0.0, 1.2) * 0.7
	if kind != Kind.BOSS and gap < 7.0:
		var slot := float(get_instance_id() % 6) / 6.0 * TAU
		target += Vector3(cos(slot), 0.0, sin(slot)) * minf(gap * 0.3, 1.4)
	return target

## Проти кайту: герой довго тримається далі за удар і не підпускає —
## ворог наздоганяє ривком (швидше на SPRINT_SPEED, з пилом з-під ніг).
func _track_kite(distance: float, delta: float) -> void:
	_sprint_left -= delta
	if not smart or not _aggro or stationary or kind == Kind.RANGED or kind == Kind.EXPLODER:
		_last_distance = distance
		return
	var far := distance > attack_range + 2.5
	if far and distance >= _last_distance - 0.02:
		_kite_time += delta
	else:
		_kite_time = maxf(_kite_time - delta * 2.0, 0.0)
	_last_distance = distance
	var limit := KITE_TIME * (0.7 if kind == Kind.BOSS else 1.0)
	if _kite_time >= limit and _sprint_left <= 0.0:
		_kite_time = 0.0
		_sprint_left = SPRINT_TIME
		_repath_left = 0.0
		CombatVfx.smoke_puff(get_parent(), global_position + Vector3.UP * 0.3, Color(0.7, 0.66, 0.6, 0.7), 1.0)
		var dust := CombatVfx.make_trail(Color(0.8, 0.75, 0.7), 0.4)
		dust.amount = 8
		add_child(dust)
		dust.position = Vector3.UP * 0.3
		get_tree().create_timer(SPRINT_TIME).timeout.connect(dust.queue_free)

## Поранений кличе підмогу: вороги поруч, що ще не помітили героя,
## збігаються (не частіше, ніж раз на 2 с).
var _help_left := 0.0
func _call_help() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now < _help_left:
		return
	_help_left = now + 2.0
	for node in get_parent().get_children():
		if node == self or not node is Enemy3D:
			continue
		var other := node as Enemy3D
		if other._aggro or not other.is_alive() or other.stationary:
			continue
		if other.global_position.distance_to(global_position) < 9.0:
			other.alert()
			other.hunting = true

func _speed_mul() -> float:
	return SPRINT_SPEED if _sprint_left > 0.0 else 1.0

## Видимість героя з кешем: промінь кілька разів на секунду.
func _sees_player() -> bool:
	if _sight_left <= 0.0:
		_sight_left = SIGHT_INTERVAL
		_can_see = _has_line_of_sight()
	return _can_see

## Промінь від очей ворога до грудей героя. Якщо першим трапляється
## стіна — бачити не можна.
func _has_line_of_sight() -> bool:
	if phasing:
		return true
	var from := global_position + Vector3.UP * eye_height
	var to := _player.global_position + Vector3.UP * 1.0
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	# Маска 1 — світ (стіни, колони).
	query.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

# --- замах і удар ---

## Замахується лише тоді, коли вже повернувся до героя: спершу
## розвернутись, потім бити — а не махати в інший бік.
func _try_begin_windup() -> void:
	var offset := _player.global_position - global_position
	offset.y = 0.0
	if offset.length() > 0.3 and _model_forward().angle_to(offset.normalized()) > deg_to_rad(35.0):
		return
	_begin_windup()

func _begin_windup() -> void:
	if _attack_left > 0.0 or _windup_left > 0.0:
		return
	if not _has_line_of_sight():
		return
	_attack_counter += 1
	_special = ""
	_windup_slam = slam_every > 0 and _attack_counter % slam_every == 0
	match kind:
		Kind.RANGED:
			_windup_total = RANGED_WINDUP
		Kind.BOSS:
			_windup_total = SLAM_WINDUP if _windup_slam else BOSS_WINDUP
		_:
			_windup_total = MELEE_WINDUP
	_windup_left = _windup_total
	velocity.x = 0.0
	velocity.z = 0.0
	_voice(&"attack", 0.8 if kind == Kind.BOSS else 0.25)
	# Свої удари по черзі ("attack_anims": правою, лівою...), інакше — що є.
	var attack_anims: Array = definition.get("attack_anims", [])
	if not attack_anims.is_empty():
		_play_once([attack_anims[_attack_counter % attack_anims.size()]] + ["Punch", "Weapon"])
	else:
		_play_once(["Punch", "Bite_Front", "Headbutt", "Weapon"])

	if kind == Kind.RANGED:
		# Снаряд "набухає" в руці — це і є попередження для гравця.
		_charging_shot = EnemyProjectile.create(damage, projectile_color, projectile_speed)
		_charging_shot.shape = String(definition.get("projectile", {}).get("shape", ""))
		_charging_shot.bounces = int(definition.get("projectile", {}).get("bounces", 0))
		add_child(_charging_shot)
		_charging_shot.position = Vector3(0, target_height * 0.7, 0) + _model_forward() * 0.6
		_charging_shot.rotation.y = atan2(-_model_forward().x, -_model_forward().z)
		return

	if _windup_slam:
		_show_telegraph(SLAM_RADIUS, PI, SLAM_COLOR, true)
	else:
		_show_telegraph(_melee_reach(), deg_to_rad(float(definition.get("attack_arc", 55.0))), TELEGRAPH_COLOR)

func _process_windup(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_windup_left -= delta
	if not _windup_slam:
		_face_player(WINDUP_TURN_SPEED)
	var progress := 1.0 - _windup_left / _windup_total
	if _telegraph != null:
		_telegraph.rotation.y = _model.rotation.y
		CombatVfx.set_param(_telegraph, &"progress", progress)
	if _charging_shot != null and is_instance_valid(_charging_shot):
		_charging_shot.set_charge(progress)
		_charging_shot.position = Vector3(0, target_height * 0.7, 0) + _model_forward() * 0.6
		_charging_shot.rotation.y = atan2(-_model_forward().x, -_model_forward().z)
	if _windup_left <= 0.0:
		_resolve_attack()

func _resolve_attack() -> void:
	_windup_left = 0.0
	_attack_left = attack_cooldown
	_hide_telegraph()
	for ability in abilities:
		if ability.id == _special:
			_special = ""
			ability.resolve()
			AudioManager.play_at(AudioManager.Map.ability_hit(ability.id), global_position)
			return
	if definition.has("candle_throw") and phases != null and phases.phase >= 3 and _player != null:
		_throw_candle()
	if kind == Kind.RANGED:
		_release_shot()
		return
	if _special == "summon":
		_special = ""
		CombatVfx.shockwave(get_parent(), global_position, 3.5, SUMMON_COLOR, 0.5)
		AudioManager.play_at(&"ab_summon", global_position)
		summon_requested.emit(global_position, SUMMON_COUNT)
		return
	if _special == "volley":
		_special = ""
		_fire_volley()
		return
	var offset := _player.global_position - global_position
	offset.y = 0.0
	if _windup_slam:
		CombatVfx.ground_hit(get_parent(), global_position, SLAM_RADIUS * 0.8)
		var rig := get_tree().get_first_node_in_group(&"camera_rig")
		if rig != null:
			rig.shake(0.12)
		strike_landed = false
		if _zone_covers(_player.global_position, true):
			strike_landed = _player.take_damage(damage * 1.5)
		else:
			_check_late_dodge(true)
		if strike_landed:
			AudioManager.play(&"enemy_hit")
		for ability in abilities:
			ability.on_strike()
		return
	# Звичайний удар влучає, лише якщо герой досі в червоній зоні.
	if _zone_covers(_player.global_position, false) and _has_line_of_sight():
		# Холодний дотик ("chill"): влучив — удари героя повільніші.
		strike_landed = _player.take_damage(damage)
		if strike_landed and definition.has("chill") and _player.has_method("chill_attacks"):
			_player.chill_attacks(float(definition.chill.get("factor", 0.7)), float(definition.chill.get("seconds", 3.0)))
	else:
		strike_landed = false
		_check_late_dodge(false)
	AudioManager.play_at(&"enemy_swing", global_position)
	if strike_landed:
		AudioManager.play(&"enemy_hit")
	for ability in abilities:
		ability.on_strike()

## Чи накриває червона зона удару точку на підлозі.
func _zone_covers(point: Vector3, slam: bool) -> bool:
	var offset := point - global_position
	offset.y = 0.0
	if slam:
		return offset.length() <= SLAM_RADIUS + 0.3
	var in_reach := offset.length() <= _melee_reach() + 0.35
	var in_front := offset.length() < 0.5 or _model_forward().angle_to(offset.normalized()) <= deg_to_rad(float(definition.get("attack_arc", 55.0)) + 10.0)
	return in_reach and in_front

## Герой вискочив перекатом із зони в останню мить — ідеальний перекат.
func _check_late_dodge(slam: bool) -> void:
	if not _player.has_method("late_dodge_origin"):
		return
	var origin: Vector3 = _player.late_dodge_origin(LATE_DODGE_WINDOW)
	if origin != Vector3.INF and _zone_covers(origin, slam):
		_player.register_perfect_dodge()

func _release_shot() -> void:
	if _charging_shot == null or not is_instance_valid(_charging_shot):
		return
	var shot := _charging_shot
	_charging_shot = null
	var target := _player.global_position + Vector3.UP * 1.0
	# Мисливець ("lead" у "projectile") цілить туди, де герой БУДЕ.
	var lead := float(definition.get("projectile", {}).get("lead", 0.6 if smart else 0.0))
	if lead > 0.0 and _player is CharacterBody3D:
		var flight := shot.global_position.distance_to(target) / maxf(projectile_speed, 1.0)
		var run := (_player as CharacterBody3D).velocity
		target += Vector3(run.x, 0.0, run.z) * flight * lead
	var direction := target - shot.global_position
	var origin := shot.global_position
	AudioManager.play_at(AudioManager.Map.shot(definition), origin)
	_arm_shot(shot)
	shot.launch(direction, _player, get_parent())
	# Залп: ще кілька снарядів віялом навколо основного.
	for i in range(1, volley):
		var side := 1.0 if i % 2 == 1 else -1.0
		var angle := side * deg_to_rad(11.0) * ceilf(i / 2.0)
		_spawn_shot(origin, direction.rotated(Vector3.UP, angle))

## Дальність ("reach" у "projectile") і промах — для здібностей
## (насіння Квітки-пастки проростає там, де впало).
func _arm_shot(shot: EnemyProjectile) -> void:
	shot.reach = float(definition.get("projectile", {}).get("reach", 0.0))
	shot.on_miss = _on_shot_missed
	shot.on_hit = _on_shot_hit

func _on_shot_hit(target: Node3D) -> void:
	if _dying:
		return
	for ability in abilities:
		ability.on_shot_hit(target)

func _on_shot_missed(position: Vector3) -> void:
	if _dying:
		return
	for ability in abilities:
		ability.on_shot_missed(position)

func _spawn_shot(origin: Vector3, direction: Vector3) -> void:
	var extra := EnemyProjectile.create(damage, projectile_color, projectile_speed)
	extra.shape = String(definition.get("projectile", {}).get("shape", ""))
	extra.bounces = int(definition.get("projectile", {}).get("bounces", 0))
	get_parent().add_child(extra)
	extra.global_position = origin
	extra.set_charge(1.0)
	_arm_shot(extra)
	extra.launch(direction, _player, get_parent())

## Залп Дракона: віяло снарядів із пащі.
func _fire_volley() -> void:
	var origin := global_position + Vector3.UP * (target_height * 0.6 + hover) + _model_forward() * 1.2
	var direction := _player.global_position + Vector3.UP - origin
	var count := maxi(volley, 3)
	AudioManager.play_at(AudioManager.Map.shot(definition), origin, 2.0)
	for i in count:
		var angle := lerpf(-0.5, 0.5, float(i) / float(count - 1))
		_spawn_shot(origin, direction.rotated(Vector3.UP, angle))
	var rig := get_tree().get_first_node_in_group(&"camera_rig")
	if rig != null:
		rig.shake(0.08)

# --- вибуховий ---

func _process_exploder(distance: float, delta: float) -> void:
	if distance <= FUSE_DISTANCE and _sees_player():
		_light_fuse()
		return
	_move_along_path(delta)

func _light_fuse() -> void:
	_fuse_left = FUSE_TIME
	velocity.x = 0.0
	velocity.z = 0.0
	AudioManager.play_at(&"fuse", global_position)
	_show_telegraph(EXPLODE_RADIUS, PI, _blast_color(), true)
	_play_once(["Jump", "Headbutt", "Punch", "Bite_Front"])

## Чим вибухає: токсичний слиз — отрутою, дух горна — вогнем, привид —
## магією ("blast_color" в описі; без нього — вогонь).
func _blast_color() -> Color:
	return definition.get("blast_color", EXPLODE_COLOR)

func _process_fuse(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_fuse_left -= delta
	if _telegraph != null:
		CombatVfx.set_param(_telegraph, &"progress", 1.0 - _fuse_left / FUSE_TIME)
	# Блимає дедалі частіше — видно, що зараз рвоне.
	_flash_left -= delta
	if _flash_left <= 0.0:
		_flash_left = lerpf(0.25, 0.08, 1.0 - _fuse_left / FUSE_TIME)
		CombatVfx.flash_model(_model, _blast_color().lerp(Color.WHITE, 0.2), 0.05)
	if _fuse_left <= 0.0:
		_explode()

func _explode() -> void:
	_fuse_left = -1.0
	_hide_telegraph()
	var parent := get_parent()
	AudioManager.play_at(&"explosion", global_position)
	CombatVfx.shockwave(parent, global_position, EXPLODE_RADIUS, _blast_color(), 0.35)
	var rig := get_tree().get_first_node_in_group(&"camera_rig")
	if rig != null:
		rig.shake(0.18)
	var offset := _player.global_position - global_position
	offset.y = 0.0
	if offset.length() <= EXPLODE_RADIUS + 0.3:
		_player.take_damage(damage)
	# Вибухнув сам — досвіду не дає: винагорода лише за те, щоб убити раніше.
	xp_reward = 0
	current_hp = 0.0
	_die()

# --- таран ---

func _process_charger(distance: float, delta: float) -> void:
	if distance <= attack_range and _sees_player():
		velocity.x = 0.0
		velocity.z = 0.0
		_face_player(10.0)
		_try_begin_windup()
		return
	var ready := _charge_cooldown_left <= 0.0 if definition.has("charge") else _attack_left <= 0.0
	if ready and distance >= CHARGE_MIN_DISTANCE and distance <= CHARGE_MAX_DISTANCE and _sees_player():
		_begin_charge()
		return
	_move_along_path(delta)

func _begin_charge() -> void:
	var direction := _player.global_position - global_position
	direction.y = 0.0
	if direction.length() < 0.1:
		return
	_charge_dir = direction.normalized()
	_charge_state = 1
	_charge_left = _charge_windup()
	_charge_hit = false
	velocity.x = 0.0
	velocity.z = 0.0
	_model.rotation.y = atan2(_charge_dir.x, _charge_dir.z)
	_hide_telegraph()
	var length := CHARGE_SPEED * CHARGE_TIME
	_telegraph = CombatVfx.make_line_telegraph(definition.get("charge", {}).get("color", CHARGE_COLOR), length, 1.8, "chevrons", true)
	add_child(_telegraph)
	_telegraph.position = Vector3(0, 0.05, 0) + _charge_dir * length * 0.5
	_telegraph.rotation.y = atan2(_charge_dir.x, _charge_dir.z)
	var charge: Dictionary = definition.get("charge", {})
	_charge_cooldown_left = float(charge.get("cooldown", 0.0))
	_play_once([String(charge.get("windup_anim", "Jump")), "Jump", "No", "Headbutt", "Punch"])

func _process_charge(delta: float) -> void:
	_charge_left -= delta
	match _charge_state:
		1:
			velocity.x = 0.0
			velocity.z = 0.0
			# Цілиться: довертає таран за героєм, доки не "замкнувся".
			if _charge_left > CHARGE_LOCK:
				var to_player := _player.global_position - global_position
				to_player.y = 0.0
				if to_player.length() > 0.3:
					var current := atan2(_charge_dir.x, _charge_dir.z)
					var wanted := atan2(to_player.x, to_player.z)
					var angle := rotate_toward(current, wanted, CHARGE_AIM_SPEED * delta)
					_charge_dir = Vector3(sin(angle), 0.0, cos(angle))
					_model.rotation.y = angle
					if _telegraph != null:
						var length := CHARGE_SPEED * CHARGE_TIME
						_telegraph.position = Vector3(0, 0.05, 0) + _charge_dir * length * 0.5
						_telegraph.rotation.y = angle
			if _telegraph != null:
				CombatVfx.set_param(_telegraph, &"progress", 1.0 - _charge_left / _charge_windup())
			if _charge_left <= 0.0:
				_hide_telegraph()
				_charge_state = 2
				_charge_left = CHARGE_TIME
		2:
			var charge: Dictionary = definition.get("charge", {})
			velocity.x = _charge_dir.x * CHARGE_SPEED
			velocity.z = _charge_dir.z * CHARGE_SPEED
			_play(String(charge.get("anim", "Walk")))
			var offset := _player.global_position - global_position
			offset.y = 0.0
			if not _charge_hit and offset.length() < 1.4:
				_charge_hit = true
				if _player.take_damage(damage * 1.3):
					var rig := get_tree().get_first_node_in_group(&"camera_rig")
					if rig != null:
						rig.shake(0.15)
					# Збиває з ніг: героя відкидає вздовж тарана.
					if charge.has("knockdown") and _player.has_method("knock_down"):
						_player.knock_down(_charge_dir * float(charge.get("push", 7.0)), float(charge.knockdown))
			if is_on_wall():
				# Врізався в стіну — оглушений довше: вікно для контратаки.
				_charge_state = 3
				_charge_left = float(charge.get("wall_stun", CHARGE_WALL_STUN))
				velocity.x = 0.0
				velocity.z = 0.0
				CombatVfx.shockwave(get_parent(), global_position + _charge_dir * 0.8, 1.6, Color(0.85, 0.8, 0.7, 0.8), 0.3)
				var rig := get_tree().get_first_node_in_group(&"camera_rig")
				if rig != null:
					rig.shake(0.12)
				if charge.has("wall_stun"):
					_set_wall_stunned(true)
			elif _charge_left <= 0.0:
				_charge_state = 3
				_charge_left = CHARGE_RECOVER
		3:
			velocity.x = 0.0
			velocity.z = 0.0
			_play("Stunned" if _wall_stunned else "Idle")
			if _stun_stars != null and _wall_stunned:
				_stun_stars.rotation.y += delta * 7.0
			if _charge_left <= 0.0:
				_charge_state = 0
				_set_wall_stunned(false)
				_attack_left = attack_cooldown

# --- боси ---

## Прийоми, які бос робить сам, поза звичайними ударами. true — прийом
## почався, і цього кадру звичайна поведінка не потрібна.
func _boss_special(distance: float, delta: float) -> bool:
	_summon_left -= delta
	_volley_left -= delta
	_dragon_charge_left -= delta
	if _attack_left > 0.0 or not _sees_player():
		return false
	match boss_style:
		"summoner":
			if _summon_left <= 0.0:
				_summon_left = SUMMON_COOLDOWN
				_begin_special("summon", 1.0, SUMMON_COLOR, 3.5)
				return true
		"dragon":
			# Дракон не лише кусає впритул: чергує подих-залп (з будь-якої
			# відстані) і таран, щойно герой на кілька кроків відійде.
			if distance > 3.2 and _dragon_charge_left <= 0.0 and distance <= CHARGE_MAX_DISTANCE + 2.0:
				_dragon_charge_left = DRAGON_CHARGE_COOLDOWN
				_begin_charge()
				return true
			if _volley_left <= 0.0:
				_volley_left = VOLLEY_COOLDOWN
				_begin_special("volley", 0.8, Color(0.55, 0.9, 1.0, 0.85), 2.0)
				return true
	return false

func _begin_special(special: String, windup: float, color: Color, radius: float) -> void:
	_special = special
	_windup_slam = true   # не довертається за героєм під час прийому
	_windup_total = windup
	_windup_left = windup
	velocity.x = 0.0
	velocity.z = 0.0
	_face_player(20.0)
	# Свій жест для прийому: "special_anims" — окремо для кожного прийому
	# (голем: метеори — Cast, ударна хвиля — Weapon), "special_anim" — для
	# всіх (лицар: Cast); нема — звичайний удар.
	var gesture: Array = definition.get("special_anims", {}).get(special, definition.get("special_anim", []))
	_play_once(gesture + ["Weapon", "Punch", "Headbutt", "Wave"])
	_show_telegraph(radius, PI, color, true)

## Замах збито: сильний удар героя перериває ворога.
func _cancel_windup() -> void:
	_windup_left = 0.0
	_hide_telegraph()
	if _charging_shot != null and is_instance_valid(_charging_shot):
		_charging_shot.queue_free()
	_charging_shot = null
	_attack_left = maxf(_attack_left, attack_cooldown * 0.5)

func _melee_reach() -> float:
	return attack_range * 1.15 + 0.3

## Попередження удару на підлозі (арт гравця, див. CombatVfx.make_telegraph).
## embers — іскри з краю: лише для важких ударів, звичайних в орді багато.
func _show_telegraph(radius: float, half_arc: float, color: Color, embers: bool = false) -> void:
	_hide_telegraph()
	# Свій колір звичайних ударів ("telegraph_color"): у фінального боса й
	# двійників — фіолетові руни замість вогню.
	if definition.has("telegraph_color") and color in [TELEGRAPH_COLOR, SLAM_COLOR, EXPLODE_COLOR]:
		color = definition.telegraph_color
	elif danger_color.a > 0.0 and color in [TELEGRAPH_COLOR, SLAM_COLOR]:
		# Колір звичайних ударів — свій у кожного данжу (тема рівня "danger").
		color = danger_color
	_telegraph = CombatVfx.make_telegraph(color, radius, half_arc, embers)
	add_child(_telegraph)
	_telegraph.position = Vector3(0, 0.05, 0)
	if open_world:
		_telegraph.position.y = DungeonBuilder.floor_at(global_position.x, global_position.z) - global_position.y + 0.05
	_telegraph.rotation.y = _model.rotation.y

func _hide_telegraph() -> void:
	if _telegraph != null and is_instance_valid(_telegraph):
		_telegraph.queue_free()
	_telegraph = null

# --- чари героя: сповільнення, заморозка, оглушення ---

## Сповільнений ворог ходить, замахується й рухається повільніше, під
## ним синіє іней. factor — частка звичайної швидкості (0.6 = на 40%
## повільніше). Бос і голем піддаються вдвічі слабше — інакше їх можна
## було б тримати без кінця.
func apply_slow(factor: float, seconds: float) -> void:
	if _dying:
		return
	if kind == Kind.BOSS or tank:
		factor = lerpf(factor, 1.0, 0.5)
	_slow_factor = factor if _slow_left <= 0.0 else minf(_slow_factor, factor)
	_slow_left = maxf(_slow_left, seconds)
	_show_frost(true)

func is_slowed() -> bool:
	return _slow_left > 0.0

## Чи можна збити поточний каст. Звичайного ворога — так. Боса — лише
## суперздібністю (by_skill) і не прийом переходу фази (uninterruptible).
func _can_interrupt(by_skill: bool) -> bool:
	if kind != Kind.BOSS:
		return true
	if not by_skill:
		return false
	for ability in abilities:
		if ability.id == _special and ability.uninterruptible:
			return false
	return true

## Заморозка: ворог застигає в крижаній брилі — не ходить і не б'є.
## Боса й голема — ненадовго. Замах (каст) зривається, якщо дозволяє
## _can_interrupt; інакше каст на час криги застигає й доходить до кінця.
## by_skill — заморозила суперздібність героя.
func freeze(seconds: float, by_skill: bool = false) -> void:
	if _dying:
		return
	if kind == Kind.BOSS or tank:
		seconds *= 0.35
	_frozen_left = maxf(_frozen_left, seconds)
	if _windup_left <= 0.0 or _can_interrupt(by_skill):
		_hold_still(seconds)
	_show_ice(true)

## Оглушення важким ударом: стоїть і не б'є. Каст — як у freeze().
func stun(seconds: float, by_skill: bool = false) -> void:
	if _dying:
		return
	if _windup_left > 0.0 and not _can_interrupt(by_skill):
		return
	if kind == Kind.BOSS or tank:
		seconds *= 0.4
	_hold_still(seconds)

func _hold_still(seconds: float) -> void:
	_stagger_left = maxf(_stagger_left, seconds)
	_cancel_windup()
	# Таран, що цілиться чи мчить, теж зупиняється.
	if _charge_state != 0:
		_charge_state = 0
		_hide_telegraph()

## Наскільки швидко зараз "живе" ворог: 1 — звичайно, менше — сповільнений,
## 0 — заморожений (стоїть, і анімація застигла).
func _pace() -> float:
	if _frozen_left > 0.0:
		return 0.0
	return (_slow_factor if _slow_left > 0.0 else 1.0) * _pack_factor

## Скільки поруч таких самих ворогів — і чи діє бонус зграї.
func _update_pack() -> void:
	var pack: Dictionary = definition.pack
	var radius := float(pack.get("radius", 7.0))
	var needed := int(pack.get("count", 2))
	var name := String(definition.get("name", ""))
	var near := 0
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var other := node as Enemy3D
		if other == null or other == self or not other.is_alive():
			continue
		if String(other.definition.get("name", "")) != name:
			continue
		if other.global_position.distance_to(global_position) <= radius:
			near += 1
			if near >= needed:
				break
	var active := near >= needed
	_pack_factor = float(pack.get("attack_speed", 1.15)) if active else 1.0
	# Зграя б'є частіше, але без червоного кільця під ногами: кільця при
	# появі гурту гравець не хоче бачити.

func _tick_status(delta: float) -> void:
	if _slow_left > 0.0:
		_slow_left -= delta
		if _slow_left <= 0.0:
			_slow_factor = 1.0
			_show_frost(false)
	if _frozen_left > 0.0:
		_frozen_left -= delta
		if _frozen_left <= 0.0:
			_show_ice(false)

## Іней на підлозі під ворогом (тріщини льоду) — видно, кого сповільнено.
func _show_frost(shown: bool) -> void:
	if shown and _frost_marker == null:
		_frost_marker = IceVfx.make_frost(0.6 + target_height * 0.22)
		add_child(_frost_marker)
	if _frost_marker != null:
		_frost_marker.visible = shown and _ice_block == null

## Заморожений — у кущі крижаних кристалів (IceVfx); розмерз — кристали
## розлітаються уламками.
func _show_ice(shown: bool) -> void:
	if shown and _ice_block == null:
		_ice_block = IceVfx.make_cluster(target_height * 0.95, 0.35 + target_height * 0.12, get_instance_id())
		add_child(_ice_block)
		_ice_block.position = Vector3(0, hover, 0)
	elif not shown and _ice_block != null:
		IceVfx.shatter(get_parent(), global_position + Vector3.UP * hover, target_height)
		_ice_block.queue_free()
		_ice_block = null
	if _frost_marker != null:
		_frost_marker.visible = _slow_left > 0.0 and _ice_block == null

# --- отримання шкоди ---

## Удар героя. knockback — напрямок і сила відкидання, heavy — сильний
## удар, що збиває замах.
func take_damage(amount: float, knockback: Vector3 = Vector3.ZERO, crit: bool = false, heavy: bool = false) -> void:
	if smart and not _dying:
		_call_help()
	if _dying or _hidden or invulnerable:
		return
	if _dormant:
		_wake()
	# Кістяний щит: стоїть — поглинає цей удар і розсипається; нема й
	# перепочинок минув — удар проходить, а щит здіймається.
	if definition.has("bone_shield"):
		if _bone_shield_left > 0.0:
			_bone_shield_left = 0.0
			_bone_shield_wait = float(definition.bone_shield.get("cooldown", 3.0))
			_drop_absorb()
			AudioManager.play_at(&"hit_bone", global_position, 3.0)
			CombatVfx.impact(get_parent(), global_position + Vector3.UP * target_height * 0.6, BONE_SHIELD_COLOR, true)
			CombatVfx.shockwave(get_parent(), global_position, 1.6, BONE_SHIELD_COLOR, 0.3)
			last_hit_source = &""
			return
		if _bone_shield_wait <= 0.0:
			_bone_shield_left = float(definition.bone_shield.get("seconds", 3.0))
			add_absorb(0.0, _bone_shield_left, BONE_SHIELD_COLOR)
	# Вогонь розтоплює крижаний щит одразу, і далі голем вразливіший.
	if _shield_max > 0.0 and String(last_hit_source) in ["fire_ring", "phoenix"] and _damage_taken == 1.0:
		_damage_taken = float(definition.ice_shield.get("melt_vuln", 1.3))
		if _shield_hp > 0.0:
			_break_shield(true)
	amount *= _damage_taken
	# Здібності, що міняють шкоду (ковадло-щит спереду, перегрів голема).
	for ability in abilities:
		amount = ability.filter_damage(amount, heavy)
	if fate_scale != null and is_instance_valid(fate_scale.enemy) and fate_scale.enemy.is_alive():
		amount = fate_scale.call("share", self, amount)
	if amount <= 0.0:
		last_hit_source = &""
		return
	# Протаранив стіну — подвійна шкода ("stun_damage" у "charge").
	if _wall_stunned:
		amount *= float(definition.get("charge", {}).get("stun_damage", 1.0))
	if _shield_hp > 0.0:
		_shield_hp = maxf(_shield_hp - amount, 0.0)
		AudioManager.play_at(&"hit_armor", global_position)
		if _health_bar != null:
			_health_bar.set_ratio(_shield_hp / _shield_max)
			_health_bar.flash()
		CombatVfx.impact(get_parent(), global_position + Vector3.UP * target_height * 0.55, Color(1.0, 0.85, 0.35), false)
		if _shield_hp <= 0.0:
			_break_shield(false)
		return
	# Щит еліти спереду пропускає лише частину шкоди, тотем — ще менше.
	if elite != null:
		amount *= elite.damage_factor(heavy)
	# Під захистом тотема й сам тотем не відкидаються.
	if is_warded():
		amount *= _ward_factor
		knockback = Vector3.ZERO
	if stationary:
		knockback = Vector3.ZERO
	if _absorb > 0.0:
		var soaked := minf(_absorb, amount)
		_absorb -= soaked
		amount -= soaked
		if _absorb <= 0.0:
			_drop_absorb()
			CombatVfx.impact(get_parent(), global_position + Vector3.UP * target_height * 0.5, Color(0.45, 1.0, 0.5), true)
	# Бос із "phase_lock": удар не перескакує фазу — здоров'я зупиняється на
	# порозі наступної фази, решта шкоди згорає.
	# Тепер — у всіх босів (можна вимкнути "phase_lock": false).
	if phases != null and definition.get("phase_lock", true):
		var thresholds: Array = definition.get("phase_thresholds", BossPhases.THRESHOLDS)
		if phases.phase - 1 < thresholds.size():
			var floor_hp := max_hp * float(thresholds[phases.phase - 1])
			amount = clampf(current_hp - floor_hp, 0.0, amount)
	var blocked := _shield_blocks()
	if blocked:
		amount *= float(definition.stone_shield.get("factor", 0.2))
		knockback *= 0.2
		CombatVfx.impact(get_parent(), global_position + Vector3.UP * target_height * 0.55 + _model_forward() * 0.6,
			Color(0.8, 0.8, 0.85), false)
	current_hp -= amount
	if not _aggro:
		_repath_left = 0.0
	_aggro = true   # вдарили — помітив, навіть якщо був далеко
	if _health_bar != null:
		_health_bar.set_ratio(current_hp / max_hp)
		_health_bar.flash()

	var parent := get_parent()
	if not _expiring:
		CombatVfx.damage_number(parent, global_position + Vector3.UP * (target_height + 0.35), amount, crit)
	var quiet := quiet_next or _expiring
	quiet_next = false
	if not quiet and current_hp > 0.0:
		_voice(&"hurt", 0.2)

	# Бос і голем важкі: їх майже не зрушити й лише сильним ударом збити
	# замах. Таран, що мчить, не зупинити нічим.
	var is_boss := kind == Kind.BOSS or tank
	_knockback = knockback * (0.25 if is_boss else 1.0)
	if _charge_state == 2 or _fuse_left >= 0.0:
		_knockback = Vector3.ZERO
	# Замах (каст) збиває суперздібність героя, а від зброї — лише оглушення
	# чи заморозка (stun/freeze), не сам удар; у боса — лише суперздібність
	# (див. _can_interrupt). Поки ворог замахується, удари його не спиняють
	# і не "смикають".
	var by_skill := not String(last_hit_source) in ["", "weapon", "death_mark", "phoenix", "rage", "rune_charge"]
	if by_skill and _windup_left > 0.0 and _can_interrupt(true):
		_cancel_windup()
	# Реакція на удар: лише сильний удар, або звичайний не частіше за
	# REACT_GAP; тіки шкоди за часом — ніколи; бос — лише від сильного.
	var react := not quiet and (heavy or (not is_boss and _react_left <= 0.0))
	if react and _windup_left <= 0.0:
		_stagger_left = maxf(_stagger_left, (0.45 if heavy else 0.15) * (0.5 if is_boss else 1.0))
		if not heavy:
			_react_left = REACT_GAP
	last_hit_source = &""

	if react and _windup_left <= 0.0 and not _wall_stunned:
		# Свої анімації болю ("hit_anims") — по черзі; хода їх одразу не перебиває.
		var hits: Array = definition.get("hit_anims", [])
		if hits.is_empty() or blocked:
			_play_once(["Block", "HitReact"] if blocked else ["HitReact", "HitRecieve"])
		else:
			_hit_counter += 1
			_play_once([hits[_hit_counter % hits.size()]])
			hold_animation(0.35)
	if current_hp <= 0.0:
		# Здібність може не дати впасти (Кістяний Володар розсипається й
		# збирається знову).
		for ability in abilities:
			if ability.on_lethal():
				return
		_die()
		return
	for ability in abilities:
		ability.on_damaged()

## Кам'яний щит ("stone_shield" в описі): удар спереду (герой у секторі
## arc перед ворогом) проходить лише частково. Оглушений об стіну —
## відкритий з усіх боків.
func _shield_blocks() -> bool:
	if not definition.has("stone_shield") or _wall_stunned or _player == null:
		return false
	var to_player := _player.global_position - global_position
	to_player.y = 0.0
	if to_player.length() < 0.05:
		return false
	var arc := deg_to_rad(float(definition.stone_shield.get("arc", 70.0)))
	return _model_forward().angle_to(to_player.normalized()) <= arc

## Оглушений після стіни: над головою кружляють зірочки.
func _set_wall_stunned(stunned: bool) -> void:
	_wall_stunned = stunned
	if stunned and _stun_stars == null:
		_stun_stars = _make_stun_stars()
		add_child(_stun_stars)
		_stun_stars.position = Vector3(0, target_height + 0.25, 0)
	if _stun_stars != null:
		_stun_stars.visible = stunned
	if stunned:
		_cancel_windup()

## Чи вільне місце під ворога: немає стін, колон, меблів, саркофагів
## (шар 1) у колі radius на висоті пояса.
static func is_spot_clear(world: World3D, spot: Vector3, radius: float = 0.65) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = 1.8
	query.shape = capsule
	query.transform = Transform3D(Basis(), Vector3(spot.x, DungeonBuilder.FLOOR_TOP + 0.95, spot.z))
	query.collision_mask = 1
	return world.direct_space_state.intersect_shape(query, 1).is_empty()

## Морозна аура: герой поруч — повільніший; під ворогом інеєве коло.
func _tick_frost_aura(delta: float, distance: float) -> void:
	var aura_cfg: Dictionary = definition.frost_aura
	var radius := float(aura_cfg.get("radius", 3.0))
	if _aura_marker == null:
		_aura_marker = CombatVfx.make_ground_marker(Color(0.6, 0.85, 1.0, 0.3), radius)
		CombatVfx.set_param(_aura_marker, &"progress", 1.0)
		add_child(_aura_marker)
		_aura_marker.position = Vector3(0, 0.05, 0)
	_aura_left -= delta
	if _aura_left > 0.0:
		return
	_aura_left = 0.25
	if distance <= radius and _player.has_method("apply_slow"):
		_player.apply_slow(float(aura_cfg.get("slow", 0.75)), 0.4)

## Ворог опинився НА чомусь (стіл, саркофаг) — зводимо на найближче
## вільне місце на підлозі. Перевірка рідко: раз на пів секунди.
func _check_stranded(delta: float) -> void:
	if open_world:
		return
	_stranded_left -= delta
	if _stranded_left > 0.0:
		return
	_stranded_left = 0.5
	if global_position.y < DungeonBuilder.FLOOR_TOP + 0.5:
		return
	var world := get_world_3d()
	for ring in [1.0, 1.7, 2.5, 3.3]:
		for i in 8:
			var angle := TAU * i / 8.0
			var spot: Vector3 = global_position + Vector3(cos(angle), 0.0, sin(angle)) * ring
			spot.y = DungeonBuilder.FLOOR_TOP
			if is_spot_clear(world, spot):
				teleport_to(spot)
				return

static func make_stun_stars() -> Node3D:
	return _make_stun_stars()

static func _make_stun_stars() -> Node3D:
	var holder := Node3D.new()
	for i in 3:
		var star := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.08
		sphere.height = 0.16
		sphere.radial_segments = 6
		sphere.rings = 3
		star.mesh = sphere
		star.material_override = CombatVfx.get_glow_material(Color(1.0, 0.9, 0.35))
		star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var angle := TAU * i / 3.0
		star.position = Vector3(cos(angle), 0.0, sin(angle)) * 0.35
		holder.add_child(star)
	return holder

## Щит голема розбито (або розтоплено вогнем): смужка стає червоною.
func _break_shield(melted: bool) -> void:
	_shield_hp = 0.0
	if _health_bar != null:
		_health_bar.set_color(ENEMY_BAR_COLOR)
		_health_bar.set_ratio(current_hp / max_hp)
	var color := Color(1.0, 0.55, 0.2) if melted else Color(0.7, 0.9, 1.0)
	AudioManager.play_at(&"sizzle" if melted else &"ice_shatter", global_position, 3.0)
	CombatVfx.impact(get_parent(), global_position + Vector3.UP * target_height * 0.6, color, true)
	CombatVfx.shockwave(get_parent(), global_position, 2.4, color, 0.4)

## Вартовий оживає: руни спалахують, кам'яна шкіра сходить, і він б'є з
## розвороту по колу.
func _wake() -> void:
	if not _dormant:
		return
	_dormant = false
	_aggro = true
	_repath_left = 0.0
	AudioManager.play_at(&"stone_break", global_position)
	_voice(&"aggro")
	for node in _model.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).material_overlay = null
	if _visor != null:
		_visor.queue_free()
		_visor = null
	var color: Color = definition.get("dormant", {}).get("color", Color(0.45, 0.9, 1.0))
	CombatVfx.shockwave(get_parent(), global_position, 3.0, color, 0.4)
	CombatVfx.impact(get_parent(), global_position + Vector3.UP * target_height * 0.8, color, true)
	_play_once(["Wake", "Weapon"])
	_hold_still(0.8)
	var dormant: Dictionary = definition.get("dormant", {})
	get_tree().create_timer(0.35, false).timeout.connect(func() -> void:
		if _dying or _player == null or not is_instance_valid(_player):
			return
		var offset := _player.global_position - global_position
		offset.y = 0.0
		if offset.length() <= float(dormant.get("spin_radius", 2.8)):
			_player.take_damage(damage * float(dormant.get("spin_damage", 1.2))))

## Кам'яна "шкіра" статуї й ледь яскравіший візор — єдина підказка.
func _make_dormant() -> void:
	# Засідка вже покликала його в бій (alert) — статуєю не прикидається.
	if _aggro or hunting:
		return
	_dormant = true
	var dormant_def: Dictionary = definition.dormant
	# Мімік: не кам'яніє й без візора — просто скриня (своя поза "anim").
	if not bool(dormant_def.get("stone", true)):
		if _animation != null and _animation.has_animation(String(dormant_def.get("anim", "Dormant"))):
			_animation.play(String(dormant_def.get("anim", "Dormant")))
		return
	var stone := StandardMaterial3D.new()
	stone.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	stone.albedo_color = Color(0.72, 0.8, 0.88, 0.78)
	stone.roughness = 1.0
	for node in CombatVfx.body_meshes(_model):
		(node as GeometryInstance3D).material_overlay = stone
	var dormant: Dictionary = definition.dormant
	_visor = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.06
	sphere.height = 0.12
	sphere.radial_segments = 8
	sphere.rings = 4
	_visor.mesh = sphere
	_visor.material_override = CombatVfx.get_glow_material(Color(0.35, 0.8, 1.0))
	_visor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_visor)
	_visor.position = Vector3(0, target_height * float(dormant.get("visor_height", 0.88)), 0) + _model_forward() * float(dormant.get("visor_forward", 0.12)) * target_height
	if _animation != null:
		_animation.stop()

func is_dormant() -> bool:
	return _dormant

## Тимчасове (кущ, прут клітки, кристал стіни, двійник) — його час минув:
## зникає тихо — без цифри шкоди, без здобичі, лише клуб пилу.
func expire() -> void:
	if _dying:
		return
	_expiring = true
	invulnerable = false
	set_meta("expired", true)
	current_hp = 0.0
	_die()

func _die() -> void:
	if elite != null:
		elite.on_death()
	for ability in abilities:
		ability.on_death()
	# Убитий до вибуху — не вибухає; таран, убитий на бігу, падає.
	_fuse_left = -1.0
	_charge_state = 0
	_dying = true
	if aura != null:
		aura.collapse()
		aura = null
	velocity = Vector3.ZERO
	_knockback = Vector3.ZERO
	_frozen_left = 0.0
	_slow_left = 0.0
	_show_frost(false)
	_show_ice(false)
	_cancel_windup()
	remove_from_group(&"enemies")
	if _health_bar != null:
		_health_bar.visible = false
	# Мертвий ворог більше не заступає дорогу.
	collision_layer = 0
	var parent := get_parent()
	if not _expiring:
		if kind == Kind.BOSS:
			AudioManager.play(&"boss_death")
		_voice(&"die")
		if kind == Kind.BOSS or elite != null:
			# Важка туша гепається на землю в кінці анімації смерті.
			var fell_at := global_position
			get_tree().create_timer(0.7, false).timeout.connect(func() -> void:
				AudioManager.play_at(&"body_fall", fell_at, 4.0))
	# Смерть — лише клуб пилу (без світних іскор: це не магія).
	Fx.puff(parent, global_position + Vector3.UP * 0.3, Color(0.75, 0.7, 0.62), 2.2 if kind == Kind.BOSS else 1.0)
	died.emit(global_position, xp_reward)
	_play_once(death_anims)
	# Даємо дограти смерть, а тоді тіло провалюється під підлогу. Таймер
	# стоїть на паузі разом із грою; якщо ворог зникне раніше (гравець
	# вийшов з данжу), виклик просто не відбудеться.
	# Фінальний бос падає довго й показово ("death_linger" в описі).
	get_tree().create_timer(float(definition.get("death_linger", DEATH_LINGER)), false).timeout.connect(_sink)

func _sink() -> void:
	var tween := create_tween()
	tween.tween_property(self, "position:y", position.y - 1.6, SINK_TIME).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)

# --- поворот і анімації ---

func model_forward() -> Vector3:
	return _model_forward()

func _model_forward() -> Vector3:
	var angle := _model.rotation.y
	return Vector3(sin(angle), 0.0, cos(angle))

func _face_player(speed: float) -> void:
	var direction := _player.global_position - global_position
	direction.y = 0.0
	if direction.length() > 0.01:
		_face(direction.normalized(), speed)

func _face(direction: Vector3, speed: float) -> void:
	if _model == null:
		return
	var wanted := atan2(direction.x, direction.z)
	# Помітно довертається на місці — для моделей з анімацією "Turn" (див. _play).
	_turning = absf(angle_difference(_model.rotation.y, wanted)) > TURN_ANIM_ANGLE
	# Важкий щитоносець ("turn_factor") обертається повільно — його можна
	# обійти й ударити збоку чи ззаду.
	var turn := speed * float(definition.get("turn_factor", 1.0))
	_model.rotation.y = rotate_toward(_model.rotation.y, wanted, turn * get_physics_process_delta_time())

## Анімації в різних моделей звуться по-різному, тож шукаємо за
## кількома можливими назвами.
func _play(wanted: String) -> void:
	if _animation == null or _anim_hold > 0.0:
		return
	if definition.has("gait") and (wanted == "Walk" or wanted == "Run"):
		_play_gait()
		return
	# Летючі не ходять, а ширяють: шукаємо і їхні назви анімацій.
	var candidates: Array = [wanted]
	# Стоїть, але повертається до героя — переступає на місці, якщо вміє.
	if wanted == "Idle" and _turning:
		candidates = ["Turn", "Idle"]
	# Фінальний бос у фазах 2-3 стоїть у хижій стійці, а в нестямі — біжить.
	elif wanted == "Idle" and phases != null and phases.phase >= 2:
		candidates = ["Idle_Rage", "Idle"]
	if wanted == "Walk" and phases != null and phases.phase >= 3:
		candidates = ["Run", "Walk"]
	if wanted == "Walk":
		candidates.append_array(["Fast_Flying", "Run"])
	if wanted == "Run":
		candidates.append_array(["Fast_Flying", "Gallop", "Walk"])
	candidates.append_array(["Idle", "Flying_Idle"])
	var name := _find_animation(candidates)
	if name != "" and _animation.current_animation != name:
		_animation.play(name)

## Хода звіра ("gait" в описі): повільно — Walk, швидко — біг; лапи крутяться в темп руху,
## а не ковзають по землі.
func _play_gait() -> void:
	var gait: Dictionary = definition.gait
	var speed := Vector2(velocity.x, velocity.z).length()
	var running := speed > float(gait.get("walk_max", 1.8))
	var name := _find_animation([String(gait.get("run", "Gallop")) if running else "Walk"])
	if name == "":
		return
	var rate := clampf(speed / float(gait.get("run_speed" if running else "walk_speed", 1.0)), 0.6, 2.2)
	if _animation.current_animation != name or absf(_animation.get_playing_speed() - rate) > 0.15:
		_animation.play(name, GAIT_BLEND, rate)

func _play_once(candidates: Array) -> void:
	if _animation == null:
		return
	var name := _find_animation(candidates)
	if name != "":
		_animation.play(name)

## Назви шукаються один раз і запам'ятовуються: _play викликається
## щокадру, і перебирати рядки кожного разу — марна робота.
func _find_animation(candidates: Array) -> String:
	var key := ",".join(candidates)
	if _animation_cache.has(key):
		return _animation_cache[key]
	var found := _search_animation(candidates)
	_animation_cache[key] = found
	return found

func _search_animation(candidates: Array) -> String:
	for wanted: String in candidates:
		for name: String in _animation.get_animation_list():
			if name.get_slice("|", name.get_slice_count("|") - 1) == wanted:
				return name
	return ""

func _loop(names: Array) -> void:
	for wanted: String in names:
		var name := _find_animation([wanted])
		if name != "":
			_animation.get_animation(name).loop_mode = Animation.LOOP_LINEAR
