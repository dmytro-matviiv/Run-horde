extends Node3D

## ПРОЛОГ «Повіки Вія»: вступна сцена, битва стіна на стіну біля брами,
## коридор кам'яних очей, тронна зала з Вієм і падіння в безодню.
## Герой на повній силі (Story.equip_hero), поруч Святослав, Лада й
## Северин. Пролог пропускається з паузи; у збереження нічого не пише,
## крім прапорця «пройдено».

const ENEMY_SCRIPT := preload("res://scenes/dungeon/enemy_3d.gd")
const PAUSE_MENU := preload("res://scenes/ui/pause_menu.tscn")
const JOYSTICK := preload("res://scenes/ui/virtual_joystick.tscn")
const CAMERA_TOUCH := preload("res://scenes/ui/camera_touch.tscn")
const BUTTONS := preload("res://scenes/ui/combat_buttons.gd")

const VIY_MODEL := "res://assets/models/story/viy.glb"
const BEARER_MODEL := "res://assets/models/monsters/crypt_warlock.glb"
const VIY_HP := 22000.0
const BEARER_HP := 420.0

const ORC := {"name": "Орк-рубака", "model": "res://assets/models/monsters/orc_cleaver.glb", "kind": "melee",
	"hp": 90.0, "damage": 6.0, "speed": 3.3, "height": 1.85, "xp": 0, "attack_anims": ["Weapon"], "no_elite": true}
const BONE := {"name": "Кістяк", "model": "res://assets/models/monsters/skeleton_warrior.glb", "kind": "melee",
	"hp": 48.0, "damage": 5.0, "speed": 3.0, "height": 1.6, "xp": 0, "tint": Color(0.9, 0.88, 0.8), "no_elite": true}
const SHIELD_ORC := {"name": "Орк-щитоносець", "model": "res://assets/models/monsters/orc_shield.glb", "kind": "melee",
	"hp": 300.0, "damage": 9.0, "speed": 2.4, "height": 1.95, "xp": 0, "tank": true, "no_elite": true,
	"attack_anims": ["Weapon", "Weapon2"], "stone_shield": {"factor": 0.35, "arc": 70.0}}
const PYRO := {"name": "Орк-палій", "model": "res://assets/models/monsters/orc_pyro.glb", "kind": "ranged",
	"hp": 72.0, "damage": 6.0, "speed": 2.6, "height": 1.8, "xp": 0, "attack_range": 9.0, "no_elite": true,
	"projectile": {"color": Color(1.0, 0.45, 0.1), "speed": 9.0, "volley": 1}}
const GIANT := {"name": "Таранник", "model": "res://assets/models/monsters/ice_golem.glb", "kind": "tank",
	"hp": 2300.0, "damage": 18.0, "speed": 2.0, "height": 4.6, "xp": 0, "no_elite": true,
	"tint": Color(0.55, 0.48, 0.42), "slam_every": 2}

## Мерці Вія: міцніші за орду біля брами — їх підняв сам господар.
const DEAD_WARRIOR := {"name": "Мрець Вія", "model": "res://assets/models/monsters/skeleton_warrior.glb", "kind": "melee",
	"hp": 190.0, "damage": 9.0, "speed": 3.4, "height": 1.75, "xp": 0, "tint": Color(0.55, 0.85, 0.78), "no_elite": true}
const DEAD_GUARD := {"name": "Мертвий щитоносець", "model": "res://assets/models/monsters/orc_shield.glb", "kind": "melee",
	"hp": 520.0, "damage": 13.0, "speed": 2.5, "height": 2.1, "xp": 0, "tank": true, "no_elite": true, "tint": Color(0.55, 0.8, 0.75),
	"attack_anims": ["Weapon", "Weapon2"], "stone_shield": {"factor": 0.35, "arc": 70.0}}
const DEAD_PYRO := {"name": "Мертвий палій", "model": "res://assets/models/monsters/orc_pyro.glb", "kind": "ranged",
	"hp": 170.0, "damage": 8.0, "speed": 2.6, "height": 1.85, "xp": 0, "attack_range": 10.0, "no_elite": true, "tint": Color(0.55, 0.85, 0.78),
	"projectile": {"color": Color(0.4, 1.0, 0.75), "speed": 9.0, "volley": 1}}

@onready var player: CharacterBody3D = $Player
@onready var nav: NavigationRegion3D = $NavigationRegion3D
@onready var enemies_root: Node3D = $Enemies
@onready var hud: CanvasLayer = $HUD
@onready var rig: Node3D = $CameraRig
@onready var world_environment: WorldEnvironment = $WorldEnvironment

var cine: Cinematic
var fx: EpicFx
var _wisps: MultiMeshInstance3D
var _music_t0 := 0
var _heart_left := 0.0
var _danger := 0.0
var _zones := {}
var _field := {}
var _corridor := {}
var _hall := {}
var veil: StoryPillars
var _sviat: StoryFighter
var _lada: StoryFighter
var _severyn: StoryFighter
var _soldiers: Array[StoryFighter] = []
var _enemies: Array[Enemy3D] = []
var _viy: ViyBoss
var _bearers: Array = [null, null, null, null]
var _controls: Control
var _objective: Label
var _frame: UnitFrame
var _boss_panel: Control
var _boss_bar: ProgressBar
var _boss_note: Label
var _next_phase := 0
var _trial_over := false
var _adds: Array[Enemy3D] = []
var _pause_menu: Control
var _pause_button: Button
var _menu_layer: CanvasLayer
var _models := {}
var _retarget_left := 0.0
var _phase := "load"
var _eye_time := 0.0
var _barked := {}
var _female := false
var _done := false
var _half := false
var _kneeling_wait := false
var _boss_view: Node3D
var _tune_left := 0.0
## Прямокутник (x, z), усередині якого лишається камера гри в поточній зоні.
var _zone_box := Rect2()
var _arm_wish := 10.5

func _ready() -> void:
	SceneLoader.hold()
	AudioManager.stop_music(0.2)
	_female = Story.female()
	Enemy3D.smart = false
	Enemy3D.danger_color = Color(0, 0, 0, 0)
	CombatVfx.danger = Color(0, 0, 0, 0)
	Story.equip_hero()
	player.reload_hero()
	player.current_hp = player.max_hp
	player.mana = player.max_mana
	_build_hud()
	fx = EpicFx.new()
	add_child(fx)
	fx.setup($Moon, world_environment.environment)
	_build_world()
	cine = Cinematic.new()
	cine.sharp = true
	add_child(cine)
	cine.setup(self)
	cine.female = _female
	cine.started.connect(func() -> void: _set_controls(false))
	cine.finished.connect(func() -> void: _set_controls(true))
	cine.skipped.connect(fx.reset)
	_build_cast()
	player.died.connect(_on_player_died)
	await get_tree().process_frame
	nav.bake_navigation_mesh(true)
	if nav.is_baking():
		await nav.bake_finished
	await _warm_up()
	SceneLoader.release()
	_run()

func _exit_tree() -> void:
	AudioManager.stop_layer(0.3)
	Story.unequip_hero()

func _run() -> void:
	await _intro()
	await _battle()
	await _corridor_walk()
	await _throne()
	await _boss_fight()
	await _fall()
	_finish()

func _finish() -> void:
	if _done:
		return
	_done = true
	get_tree().paused = false
	Story.finish_prologue()

# --- світ і учасники ---

func _build_world() -> void:
	for id: String in ["field", "corridor", "hall"]:
		var zone := Node3D.new()
		zone.name = id
		nav.add_child(zone)
		_zones[id] = zone
	_field = PrologueWorld.field(_zones.field)
	_wisps = fx.wisps(_zones.field, PrologueWorld.FIELD + Vector3(0, 0, -9.0), 15.0, 20.0, PerfSettings.scaled_count(110))
	_wisps.visible = false
	_corridor = PrologueWorld.corridor(_zones.corridor)
	_hall = PrologueWorld.hall(_zones.hall)

## Світло й туман кожного майданчика; решта сховані.
func _enter_zone(id: String) -> void:
	for key: String in _zones:
		(_zones[key] as Node3D).visible = key == id
	var env := world_environment.environment
	var sun := $Moon as DirectionalLight3D
	match id:
		"field":
			env.background_color = Color(0.07, 0.11, 0.23)
			env.fog_light_color = Color(0.13, 0.21, 0.36)
			env.fog_density = 0.007
			env.ambient_light_color = Color(0.56, 0.66, 0.92)
			env.ambient_light_energy = 1.35
			sun.light_color = Color(0.7, 0.8, 1.0)
			sun.light_energy = 1.35
			AudioManager.set_ambient(&"storm")
		"corridor":
			env.background_color = Color(0.03, 0.025, 0.06)
			env.fog_light_color = Color(0.09, 0.08, 0.18)
			env.fog_density = 0.013
			env.ambient_light_color = Color(0.52, 0.56, 0.82)
			env.ambient_light_energy = 1.35
			sun.light_color = Color(0.72, 0.7, 1.0)
			sun.light_energy = 0.6
			AudioManager.set_ambient(&"cave")
		"hall":
			env.background_color = Color(0.035, 0.022, 0.07)
			env.fog_light_color = Color(0.11, 0.07, 0.2)
			env.fog_density = 0.008
			env.ambient_light_color = Color(0.56, 0.56, 0.84)
			env.ambient_light_energy = 1.35
			sun.light_color = Color(0.8, 0.78, 1.0)
			sun.light_energy = 0.85
			AudioManager.set_ambient(&"cave")
	# Де камері дозволено бути (всередині стін майданчика).
	var center: Vector3 = {"field": PrologueWorld.FIELD, "corridor": PrologueWorld.CORRIDOR, "hall": PrologueWorld.HALL}[id]
	var half: Vector2 = {"field": Vector2(16.8, 30.0), "corridor": Vector2(5.6, 26.0), "hall": Vector2(18.0, 18.0)}[id]
	var mid: Vector2 = {"field": Vector2(0, -3.0), "corridor": Vector2.ZERO, "hall": Vector2.ZERO}[id]
	_zone_box = Rect2(Vector2(center.x, center.z) + mid - half, half * 2.0)
	StoryPerf.tune_lamps(get_tree())

func _model(path: String) -> PackedScene:
	if not _models.has(path):
		_models[path] = load(path)
	return _models[path]

func _build_cast() -> void:
	_sviat = _fighter(StoryActor.character({"gender": "male", "skin": 1, "hair": 1, "hair_color": 4, "beard": true, "eyes": 1},
		_gear("Tank4", Color(0.72, 0.82, 1.15))), StoryFighter.Role.SHIELD, "Святослав")
	_arm(_sviat, "sviat")
	_lada = _fighter(StoryActor.character({"gender": "female", "skin": 0, "hair": 3, "hair_color": 5, "eyes": 2},
		_gear("Mage4", Color(1.15, 0.7, 0.55))), StoryFighter.Role.MAGE, "Лада")
	_arm(_lada, "inferno_staff")
	_severyn = _fighter(StoryActor.character({"gender": "male", "skin": 2, "hair": 2, "hair_color": 0, "eyes": 3},
		_gear("Archer4", Color(0.55, 0.5, 0.72))), StoryFighter.Role.ARCHER, "Северин")
	_arm(_severyn, "storm_bow")
	var guards := StoryPerf.soldier_count()
	for i in guards:
		var soldier := StoryFighter.new()
		soldier.role = StoryFighter.Role.SOLDIER
		soldier.mortal = true
		soldier.damage = 8.0
		soldier.max_hp = 60.0
		soldier.hp = 60.0
		soldier.speed = 3.6
		soldier.attack_every = 1.5
		soldier.special_every = 11.0
		add_child(soldier)
		soldier.setup(StoryActor.townsman("guard_a" if i % 2 == 0 else "guard_b"), 1.85)
		soldier.leader = player
		soldier.post = Vector3(-7.5 + 15.0 * i / float(guards - 1), 0, 1.2 + (i % 2) * 1.6)
		_soldiers.append(soldier)

func _gear(family: String, tint: Color) -> Dictionary:
	var gear := {}
	for slot: Array in [["helmet", "Head"], ["chest", "Body"], ["legs", "Legs"], ["boots", "Feet"]]:
		# Обличчя друзів мають бути видні: шолом лише в щитоносця.
		if slot[0] == "helmet" and family != "Archer4":
			continue
		gear[slot[0]] = {"parts": [family + "_" + slot[1]], "tint": tint, "rarity": "epic"}
	return gear

func _fighter(body: Node3D, role: StoryFighter.Role, title: String) -> StoryFighter:
	var fighter := StoryFighter.new()
	fighter.role = role
	fighter.display_name = title
	fighter.max_hp = 420.0 if role == StoryFighter.Role.SHIELD else 260.0
	fighter.hp = fighter.max_hp
	fighter.damage = {StoryFighter.Role.SHIELD: 12.0, StoryFighter.Role.MAGE: 14.0, StoryFighter.Role.ARCHER: 16.0}.get(role, 8.0)
	fighter.reach = 1.8 if role == StoryFighter.Role.SHIELD else 10.0
	fighter.attack_every = 1.1 if role == StoryFighter.Role.SHIELD else 1.4
	fighter.speed = 4.4
	add_child(fighter)
	fighter.setup(body, 1.85)
	fighter.leader = player
	fighter.post = {StoryFighter.Role.SHIELD: Vector3(-2.2, 0, -1.0), StoryFighter.Role.MAGE: Vector3(2.6, 0, 2.0),
		StoryFighter.Role.ARCHER: Vector3(-3.0, 0, 3.0)}.get(role, Vector3.ZERO)
	return fighter

func _arm(fighter: StoryFighter, base: String) -> void:
	var weapon := StoryCast.weapon_of(base)
	if weapon == null:
		return
	var hero := HeroPool.get_def(weapon.hero_id)
	HeroBuilder.attach_weapon(fighter.model, hero, weapon, &"hand_r", &"hand_l",
		HeroBuilder.character_grip(weapon, false), HeroBuilder.character_left_hand(weapon))
	HeroBuilder.setup_character_hands(fighter.model, weapon, false)

func _friends() -> Array[StoryFighter]:
	var result: Array[StoryFighter] = [_sviat, _lada, _severyn]
	return result

# --- вороги ---

func _spawn(definition: Dictionary, at: Vector3, target: Node3D = null) -> Enemy3D:
	var enemy: Enemy3D = ENEMY_SCRIPT.new()
	enemy.collision_layer = 4
	enemy.collision_mask = 1
	enemy.configure(definition, 1.0, 1.0)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	var tall: float = maxf(enemy.target_height, 1.0)
	capsule.radius = clampf(tall * 0.28, 0.35, 0.9)
	capsule.height = maxf(tall, capsule.radius * 2.0)
	shape.shape = capsule
	shape.position = Vector3(0, capsule.height * 0.5, 0)
	enemy.add_child(shape)
	enemies_root.add_child(enemy)
	enemy.global_position = at
	enemy.setup(target if target != null else player, _model(definition.model))
	enemy.hunting = true
	_enemies.append(enemy)
	return enemy

func _alive() -> int:
	var count := 0
	for enemy: Enemy3D in _enemies:
		if is_instance_valid(enemy) and enemy.is_alive():
			count += 1
	return count

func _clear_enemies() -> void:
	for enemy: Enemy3D in _enemies:
		if is_instance_valid(enemy):
			enemy.queue_free()
	_enemies.clear()

## Хвиля з-під землі: рядами біля брами.
func _wave(wanted: Array, z: float, width: float, rise: bool = true) -> Array[Enemy3D]:
	var spawned: Array[Enemy3D] = []
	var list := StoryPerf.crowd(wanted)
	var count := list.size()
	for i in count:
		var row := i / 7
		var x := -width * 0.5 + width * (float(i % 7) + 0.5 * (row % 2)) / 6.5
		var at := PrologueWorld.FIELD + Vector3(x, 0.1, z - row * 2.2)
		var enemy := _spawn(list[i], at)
		if rise:
			enemy.emerge(randf_range(0.7, 1.3))
			Fx.puff(self, at, Color(0.4, 0.34, 0.26), 1.6, 1.0)
		spawned.append(enemy)
	return spawned

## Хто кого б'є: частина орди лізе на союзників, решта — на героя.
func _assign_targets() -> void:
	var friends: Array = []
	for node: Node in get_tree().get_nodes_in_group(&"story_allies"):
		var ally := node as StoryFighter
		if ally.is_targetable():
			friends.append(ally)
	for i in _enemies.size():
		var enemy := _enemies[i]
		if not is_instance_valid(enemy) or not enemy.is_alive() or enemy.stationary:
			continue
		var target: Node3D = player
		if i % 3 != 0 and not friends.is_empty():
			var best := INF
			for ally: StoryFighter in friends:
				var gap := enemy.global_position.distance_squared_to(ally.global_position)
				if gap < best:
					best = gap
					target = ally
			if best > enemy.global_position.distance_squared_to(player.global_position) * 2.0:
				target = player
		enemy.retarget(target)

func _set_fighting(on: bool) -> void:
	for node: Node in get_tree().get_nodes_in_group(&"story_allies"):
		(node as StoryFighter).active = on
	for enemy: Enemy3D in _enemies:
		if is_instance_valid(enemy):
			enemy.set_physics_process(on)

# --- інтерфейс ---

func _build_hud() -> void:
	_controls = Control.new()
	_controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_controls)
	var joystick: Control = JOYSTICK.instantiate()
	_controls.add_child(joystick)
	joystick.direction_changed.connect(func(direction: Vector2) -> void:
		player.set_move_input(Vector2(direction.x, -direction.y)))
	var camera_touch: Control = CAMERA_TOUCH.instantiate()
	_controls.add_child(camera_touch)
	rig.set_world_collision(false)
	rig.set_pitch_limits(-66.0, -40.0, -50.0)
	camera_touch.rotate_requested.connect(rig.rotate_by)
	camera_touch.pitch_requested.connect(rig.pitch_by)
	camera_touch.attack_held_changed.connect(player.set_attack_held)
	var buttons: Control = BUTTONS.new()
	_controls.add_child(buttons)
	buttons.setup(player)
	_frame = UnitFrame.new()
	_frame.position = Vector2(10, 8)
	_controls.add_child(_frame)
	_frame.set_title(String(GameState.character.get("name", "Мандрівник")))
	_frame.refresh_portrait()
	_frame.set_health(player.current_hp, player.max_hp)
	_frame.set_mana(player.mana, player.max_mana)
	player.health_changed.connect(_frame.set_health)
	player.mana_changed.connect(_frame.set_mana)
	player.stamina_changed.connect(func(current: float, maximum: float) -> void:
		if current >= 0.0:
			_frame.set_stamina(current, maximum))
	_objective = Label.new()
	_objective.anchor_left = 0.5
	_objective.anchor_right = 0.5
	_objective.offset_left = -300.0
	_objective.offset_right = 300.0
	_objective.offset_top = 14.0
	_objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.hud_text(_objective, 19, UiTheme.HEADING)
	_controls.add_child(_objective)
	_boss_panel = VBoxContainer.new()
	_boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_boss_panel.offset_left = -240.0
	_boss_panel.offset_right = 240.0
	_boss_panel.offset_top = -90.0
	_boss_panel.offset_bottom = -10.0
	var boss_name := Label.new()
	boss_name.text = "Вій"
	boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.hud_text(boss_name, 22, Color(0.62, 1.0, 0.88))
	_boss_panel.add_child(boss_name)
	_boss_bar = UiTheme.make_bar(Color(0.2, 0.62, 0.55), Vector2(480, 18))
	_boss_panel.add_child(_boss_bar)
	# Риски порогів: дійшов до риски — Вій починає нову фазу.
	for part: float in ViyBoss.FLOORS:
		var notch := ColorRect.new()
		notch.color = Color(1.0, 0.86, 0.45, 0.9)
		notch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		notch.position = Vector2(480.0 * part - 1.5, -2.0)
		notch.size = Vector2(3.0, 22.0)
		_boss_bar.add_child(notch)
	_boss_note = Label.new()
	_boss_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.hud_text(_boss_note, 15, Color(0.82, 0.86, 0.9))
	_boss_panel.add_child(_boss_note)
	_boss_panel.visible = false
	_controls.add_child(_boss_panel)
	_pause_button = UiTheme.make_icon_button("pause", 56.0, "Пауза")
	_pause_button.pressed.connect(_open_pause)
	# Пауза — над смугами й затемненнями сцен, інакше меню не видно.
	_menu_layer = CanvasLayer.new()
	_menu_layer.layer = 30
	add_child(_menu_layer)
	_pause_button.anchor_left = 0.0
	_pause_button.anchor_right = 0.0
	_pause_button.offset_left = 12.0
	_pause_button.offset_right = 68.0
	_pause_button.offset_top = 132.0
	_pause_button.offset_bottom = 188.0
	_menu_layer.add_child(_pause_button)

## Під час сцени: герой стоїть, кнопки сховані, бій завмирає.
func _set_controls(on: bool) -> void:
	_controls.visible = on
	player.story_freeze(not on)
	rig.set_process(on)
	rig.set_physics_process(on)
	if on:
		rig.snap_to_target()

func _goal(text: String) -> void:
	_objective.text = Loc.t(text)

func _bark(line_id: String) -> void:
	if _barked.has(line_id):
		return
	_barked[line_id] = true
	cine.bark(line_id)

func _open_pause() -> void:
	if _pause_menu != null or SceneLoader.is_busy() or _done:
		return
	get_tree().paused = true
	_pause_menu = PAUSE_MENU.instantiate()
	_pause_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	_menu_layer.add_child(_pause_menu)
	_pause_menu.configure("Пролог — це спогад. Його можна переглянути знову в списку героїв.",
		"Пропустити пролог", "Одразу прокинутись біля брами Прихистку?", "Так, пропустити")
	_pause_menu.resumed.connect(_close_pause)
	_pause_menu.quit_confirmed.connect(func() -> void:
		_close_pause()
		_finish())

func _close_pause() -> void:
	if _pause_menu != null:
		_pause_menu.queue_free()
		_pause_menu = null
	get_tree().paused = false

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not get_tree().paused:
		get_viewport().set_input_as_handled()
		_open_pause()

func _on_player_died() -> void:
	# Спогад не може скінчитись поразкою: руна піднімає героя.
	get_tree().create_timer(2.0, false).timeout.connect(func() -> void:
		player.revive(1.0, 4.0)
		if _phase != "boss" or _half:
			cine.bark("f_guard")
			return
		# Вій теж відновлюється: фаза починається спочатку.
		cine.bark("f_down")
		if not _viy.transition:
			_viy.checkpoint()
			_clear_adds()
			_restore_hall()
		for friend: StoryFighter in _friends():
			friend.hp = friend.max_hp)

# --- щокадрове ---

func _process(delta: float) -> void:
	_tune_left -= delta
	if _tune_left <= 0.0:
		_tune_left = 0.5
		_tune_load()
	if _phase in ["battle", "corridor", "boss"]:
		_retarget_left -= delta
		if _retarget_left <= 0.0:
			_retarget_left = 0.7
			_assign_targets()
	if _phase == "corridor" and not cine.active:
		_tick_eyes(delta)
		_heart_left -= delta
		if _heart_left <= 0.0:
			_heart_left = 1.5 - 0.8 * _danger
			fx.beat(0.15 + 0.3 * _danger)
	if _viy != null and _boss_panel.visible:
		_boss_bar.max_value = _viy.max_hp
		_boss_bar.value = _viy.current_hp
		var chains := _viy.face_parts.intact_chains()
		if _viy.transition:
			_boss_note.text = Loc.t("Фаза %d · Вій невразливий") % _viy.phase
		elif chains > 0:
			_boss_note.text = Loc.t("Фаза %d · кам'яна шкіра: ланцюгів %d") % [_viy.phase, chains]
		else:
			_boss_note.text = Loc.t("Фаза %d · Вій беззахисний!") % _viy.phase
	if _boss_view != null and not cine.active:
		_aim_boss_camera(clampf(delta * 4.0, 0.0, 1.0))
	_keep_camera_inside()

## Камера гри ніколи не виїжджає за стіни майданчика: рейка вкорочується рівно
## настільки, щоб камера лишалась усередині. Раніше (біля бічної стіни поля й у
## коридорі) камера опинялась ЗА стіною чи всередині скелі, і в кадрі був
## лише камінь.
func _keep_camera_inside() -> void:
	if cine == null or cine.active or _zone_box.size == Vector2.ZERO:
		return
	var wish: float = _arm_wish if _boss_view != null else rig.distance
	var arm: Node3D = rig.spring_arm
	var back: Vector3 = arm.global_transform.basis.z
	var origin: Vector3 = rig.global_position
	var reach := wish
	if absf(back.x) > 0.001:
		var edge := _zone_box.end.x if back.x > 0.0 else _zone_box.position.x
		reach = minf(reach, (edge - origin.x) / back.x)
	if absf(back.z) > 0.001:
		var edge_z := _zone_box.end.y if back.z > 0.0 else _zone_box.position.y
		reach = minf(reach, (edge_z - origin.z) / back.z)
	rig.spring_arm.spring_length = clampf(reach, 3.5, wish)

## Бюджет якості: далекі ліхтарі гаснуть, ворогів на слабкому телефоні
## анімуємо через кадр.
func _tune_load() -> void:
	StoryPerf.tune_lamps(get_tree())
	StoryPerf.tune_enemies(_enemies)

# --- камера бою з Вієм ---

## Бос 9 м заввишки: звичайна камера згори не бачить його голови. Тут кут
## огляду ширший, а нахил залежить від відстані до боса — так у кадрі і
## герой, і обличчя Вія (числа підібрані під зріст моделі).
func _aim_boss_camera(weight: float) -> void:
	var hero := player.global_position
	var boss := _viy.global_position
	var gap := Vector2(hero.x - boss.x, hero.z - boss.z).length()
	var near := clampf((gap - 4.0) / 14.0, 0.0, 1.0)
	var up := lerpf(3.0, 1.5, clampf((gap - 11.0) / 7.0, 0.0, 1.0))
	var point := hero.lerp(boss, 0.1)
	point.y = hero.y + up
	_boss_view.global_position = _boss_view.global_position.lerp(point, weight)
	var now: float = rad_to_deg(rig.spring_arm.rotation.x)
	var pitch := lerpf(now, -lerpf(30.0, 18.0, near), weight)
	rig.set_pitch_limits(pitch, pitch, pitch)

func _start_boss_camera() -> void:
	_boss_view = Node3D.new()
	add_child(_boss_view)
	_boss_view.global_position = player.global_position
	_arm_wish = 10.5
	rig.spring_arm.spring_length = 10.5
	rig.camera.fov = 62.0
	_aim_boss_camera(1.0)
	rig.set_focus(_boss_view)
	rig.snap_to_target()

func _end_boss_camera() -> void:
	if _boss_view == null:
		return
	rig.set_focus(null)
	rig.spring_arm.spring_length = rig.distance
	rig.camera.fov = 50.0
	rig.set_pitch_limits(-66.0, -40.0, -50.0)
	_boss_view.queue_free()
	_boss_view = null

## Чекати, доки умова не справдиться (умова перевіряється щокадру).
func _until(condition: Callable) -> void:
	while not condition.call():
		await cine.ticked

func _pause_for(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		var delta: float = await cine.ticked
		left -= delta

# --- 1. вступ ---

func _intro() -> void:
	_phase = "intro"
	var field := PrologueWorld.FIELD
	_enter_zone("hall")
	_spawn_viy()
	_viy.sleep_pose()
	AudioManager.stop_music(0.2)
	cine.begin(0.0)
	cine.set_fade(1.0)
	# Голова опускається разом із позою сну — камера наводиться вже після.
	await _pause_for(0.8)
	var face := _viy.face_parts.gaze_origin()

	# А. СЕРЦЕ. Темрява, повіка у промені, три удари, що наростають.
	cine.cut(face + Vector3(0.9, -0.3, 3.4), face + Vector3(0, -0.2, 0), 40.0)
	cine.shot(face + Vector3(0.9, -0.4, 6.4), face + Vector3(0, 0.05, 0), face + Vector3(0.2, -0.2, 3.7), face + Vector3(0, 0.1, 0), 9.5, 40.0, 33.0)
	await cine.fade(0.0, 1.4)
	for i in 3:
		if not cine.skipping:
			fx.beat(0.3 + 0.2 * i)
			cine.punch(1.4 + i, 0.35)
		_twitch(0.07 + 0.07 * i, true)
		await cine.wait(1.3 - 0.25 * i)
	await cine.say("in_viy_wait")
	# Четвертий удар — блискавка: спалах ховає стик із наступним кадром.
	if not cine.skipping:
		fx.lightning(0.9, 0.35)
		cine.shake(0.35, 0.7)
		cine.punch(5.0, 0.5, 2.0)
	await cine.wait(0.25)
	await cine.fade(1.0, 0.12, Color.WHITE)
	_viy.face_parts.lift = 0.0

	# Б. ПЕЧАТІ. Низький кадр над долиною, під дощем; чотири стовпи рвуться по черзі.
	_enter_zone("field")
	player.global_position = field + Vector3(0, 0.1, 8)
	player.story_face(field + Vector3(0, 0, -20))
	_sviat.place(field + Vector3(-2.4, 0, 6.6), field + Vector3(0, 0, -20))
	_lada.place(field + Vector3(2.6, 0, 8.6), field + Vector3(0, 0, -20))
	_severyn.place(field + Vector3(-3.6, 0, 9.8), field + Vector3(0, 0, -20))
	for soldier: StoryFighter in _soldiers:
		soldier.place(field + soldier.post + Vector3(0, 0, 4.0), field + Vector3(soldier.post.x, 0, -20))
	cine.shot(field + Vector3(-15, 2.0, 24), field + Vector3(0, 3.8, 2), field + Vector3(-9, 3.4, 12), field + Vector3(0, 4.2, -9), 8.0, 60.0, 50.0)
	await cine.fade(0.0, 0.5, Color.WHITE)
	cine.say("in_seals")
	var pillars: Array = _field.pillars
	for i in pillars.size():
		await cine.wait(1.25 if i == 0 else 1.05)
		PrologueWorld.crack_pillar(pillars[i], self)
		if not cine.skipping:
			fx.seal_burst(self, (pillars[i].node as Node3D).global_position, 0.8 + 0.2 * i)
			cine.shake(0.16 + 0.12 * i, 0.8)
			cine.punch(2.5 + i, 0.4, -1.5 if i % 2 == 0 else 1.5)
		if i == 1:
			cine.shot(field + Vector3(13, 1.3, 9), field + Vector3(-9, 4.0, -9), field + Vector3(7, 2.0, 1), field + Vector3(-10, 4.5, -14), 5.5, 52.0)
		if i == 3 and not cine.skipping:
			fx.lightning(1.3, 0.3)
			fx.slowmo(0.3, 0.55)
	await cine.wait(1.4)
	# Пропущена сцена: печаті все одно тріснуті.
	for pillar: Dictionary in pillars:
		if (pillar.top as Node3D).rotation.z < 0.1:
			PrologueWorld.crack_pillar(pillar, self)

	# В. ОРДА. Кран: від тріщини в землі вгору й назад, над головами героїв, на всю долину.
	AudioManager.play_music(&"story_title", 0.6)
	_music_t0 = Time.get_ticks_msec()
	AudioManager.play_layer(&"story_drums", -14.0, 5.0)
	var horde := _wave([ORC, BONE, ORC, BONE, ORC, BONE, ORC, BONE, ORC, ORC], -12.0, 20.0)
	for enemy: Enemy3D in horde:
		enemy.set_physics_process(false)
		enemy.face_point(player.global_position)
	if _wisps != null:
		_wisps.visible = true
	AudioManager.play(&"story_rumble", -1.0, 1.0)
	AudioManager.play(&"story_riser")
	cine.shake(0.3, 3.0)
	cine.shot(field + Vector3(5.0, 0.45, -3.5), field + Vector3(-1.0, 0.6, -12.0), field + Vector3(-1.5, 10.0, 22.0), field + Vector3(0, 3.2, -16.0), 8.5, 64.0, 46.0)
	await cine.say("in_horde")

	# Г. ЧЕТВЕРО. Кожен — своїм ударом і з власного ракурсу.
	await cine.say("in_four")
	await _hero_moment(_sviat, "Святослав", "щит Варти", "Shield_OneShot", horde)
	await _hero_moment(_lada, "Лада", "вогонь у долонях", "Spell_Simple_Shoot", horde)
	await _hero_moment(_severyn, "Северин", "стріла з тіні", "Pistol_Aim_Neutral", horde)
	await _rune_moment()
	cine.say("in_night")
	# Музика зростає: зіткнення має припасти на її гребінь.
	await _wait_music(17.0, 6.0)

	# Д. ДВІ СТІНИ. Низько над дорогою, на рівні грудей, і — в ударі.
	cine.shot(field + Vector3(16, 1.1, 5.0), field + Vector3(0, 1.4, -1.5), field + Vector3(9.0, 1.7, 3.0), field + Vector3(-1.0, 1.6, -5.0), 6.0, 52.0, 38.0)
	AudioManager.play(&"story_riser")
	for soldier: StoryFighter in _soldiers:
		soldier.walk_to(field + Vector3(soldier.post.x, 0, -1.2), 3.6)
	_sviat.walk_to(field + Vector3(-2.0, 0, -0.8), 3.8)
	var last_run: Tween = null
	for enemy: Enemy3D in horde:
		var to := field + Vector3(enemy.global_position.x, 0, -3.6)
		enemy.play_loop("Run")
		last_run = enemy.create_tween()
		last_run.tween_property(enemy, "global_position", to, 3.6)
	cine.say("in_charge")
	await cine.wait(3.0)
	# Е. ЗІТКНЕННЯ. Час тягнеться, кадр стискається — і удар.
	if not cine.skipping:
		fx.slowmo(0.25, 1.5, 0.1, 0.3)
		cine.punch(-6.0, 1.6)
	if last_run != null and last_run.is_valid() and not cine.skipping:
		await last_run.finished
	if not cine.skipping:
		AudioManager.play(&"story_impact", -1.0, 3.0)
		AudioManager.play(&"story_impact", -1.0, 0.0, 0.8)
		CombatVfx.shockwave(self, field + Vector3(0, 0.1, -2.4), 16.0, Color(1.0, 0.92, 0.72, 0.95), 0.9)
		for i in PerfSettings.scaled_count(6):
			Fx.puff(self, field + Vector3(randf_range(-9, 9), 0.3, randf_range(-4.5, -1.5)), Color(0.55, 0.5, 0.45), 3.0, 0.9)
		cine.shake(0.8, 1.2)
	await cine.fade(1.0, 0.08, Color.WHITE)
	AudioManager.stop_layer(0.3)
	AudioManager.stop_music(0.2)
	if _wisps != null:
		_wisps.visible = false

	# Ж. ПОВІКА. Ланцюги рвуться, Вій дивиться — і лише тоді назва.
	_enter_zone("hall")
	_attach_bearers(false)
	var throne: Vector3 = _hall.throne
	cine.shot(throne + Vector3(0, 1.2, 17), throne + Vector3(0, 3.0, 0), throne + Vector3(0, 3.2, 12), throne + Vector3(0, 6.0, 0), 5.0, 55.0)
	AudioManager.play(&"ab_chain", -1.0, 4.0, 0.6)
	await cine.fade(0.0, 0.7, Color.WHITE)
	_viy.clip("Wake", 0.8)
	if not cine.skipping:
		fx.beat(0.6)
	await cine.wait(1.7)
	AudioManager.play(&"ab_chain", -1.0, 4.0, 0.7)
	if not cine.skipping:
		fx.beat(0.7)
		AudioManager.play(&"story_riser")
	await cine.wait(1.1)
	face = _viy.face_parts.gaze_origin()
	cine.shot(face + Vector3(0.3, -0.4, 5.2), face + Vector3(0, 0.1, 0), face + Vector3(0.15, -0.2, 4.0), face + Vector3(0, 0.15, 0), 3.0, 38.0, 30.0)
	_twitch(0.34)
	await cine.say("in_viy_lift", 1.8)
	await cine.fade(1.0, 0.1)
	if not cine.skipping:
		AudioManager.play(&"story_impact", -1.0, 3.0)
		fx.flash(Color.WHITE, 0.7, 0.9)
		fx.lightning(1.0, 0.2)
	await cine.title("РУННА ОРДА", "Пролог · Ніч, яку забули", 3.4, true)
	_viy.face_parts.lift = 0.0
	_drop_bearers()

	# Назад на поле: гра починається посеред бою.
	_enter_zone("field")
	player.global_position = field + Vector3(0, 0.1, 6)
	player.story_face(field + Vector3(0, 0, -20))
	for soldier: StoryFighter in _soldiers:
		soldier.place(field + Vector3(soldier.post.x, 0, 4.0 + (int(soldier.post.x) & 1)), field + Vector3(soldier.post.x, 0, -20))
	_sviat.place(field + Vector3(-2.4, 0, 5.0), field + Vector3(0, 0, -20))
	_lada.place(field + Vector3(2.8, 0, 7.6), field + Vector3(0, 0, -20))
	_severyn.place(field + Vector3(-3.4, 0, 8.6), field + Vector3(0, 0, -20))
	for i in horde.size():
		var enemy := horde[i]
		enemy.global_position = field + Vector3(-9.0 + 2.0 * i, 0.1, -4.0 - (i % 2) * 2.0)
	cine.end(rig.get_node("SpringArm3D/Camera3D"))
	await cine.fade(0.0, 0.6)

func _twitch(amount: float, quiet: bool = false) -> void:
	var tween := _viy.face_parts.create_tween()
	tween.tween_property(_viy.face_parts, "lift", amount, 0.12)
	tween.tween_property(_viy.face_parts, "lift", amount * 0.3, 0.25)
	tween.tween_property(_viy.face_parts, "lift", amount, 0.1)
	tween.tween_property(_viy.face_parts, "lift", 0.0, 0.7)
	if not quiet:
		AudioManager.play(&"stone_break", -1.0, -4.0, 0.45)

## Крупний план одного з четверки з його рухом, ударом-«візиткою» та ім'ям.
func _hero_moment(who: StoryFighter, title: String, sub: String, clip: String, horde: Array = []) -> void:
	if cine.skipping:
		return
	var at := who.global_position
	match who.role:
		StoryFighter.Role.SHIELD:
			# Знизу вгору: щитоносець виростає над кадром.
			cine.shot(at + Vector3(-1.9, 0.3, -2.4), at + Vector3(0, 1.7, 0), at + Vector3(-1.3, 0.6, -1.8), at + Vector3(0, 1.85, 0), 2.6, 36.0, 32.0)
		StoryFighter.Role.MAGE:
			# Камера обходить її з-за плеча й спиняється просто перед полум'ям.
			cine.shot(at + Vector3(2.6, 1.0, 2.2), at + Vector3(0, 1.4, 0), at + Vector3(-0.4, 1.8, -2.4), at + Vector3(0, 1.4, 0), 2.8, 42.0, 34.0)
		_:
			# Збоку, вслід за стрілою.
			cine.shot(at + Vector3(-2.9, 1.5, -0.2), at + Vector3(0.8, 1.55, -2.0), at + Vector3(-2.2, 1.7, -1.2), at + Vector3(0.6, 1.7, -4.5), 2.8, 40.0)
	who.act(clip, 0.8)
	var blow := get_tree().create_timer(0.75)
	match who.role:
		StoryFighter.Role.MAGE:
			var flame := Fx.make_particles("flame_01", Color(1.0, 0.55, 0.2), PerfSettings.scaled_count(14), 0.5, 0.45, true)
			flame.position = Vector3(-0.32, 1.25, 0.45)
			flame.direction = Vector3.UP
			flame.gravity = Vector3.ZERO
			flame.initial_velocity_max = 0.7
			who.model.add_child(flame)
			flame.emitting = true
			get_tree().create_timer(2.4, false).timeout.connect(flame.queue_free)
			blow.timeout.connect(func() -> void:
				if not cine.skipping:
					fx.fire_ring(self, who.global_position, 11.0, 1.0)
					cine.shake(0.25, 0.6)
					cine.punch(3.0, 0.4))
		StoryFighter.Role.SHIELD:
			blow.timeout.connect(func() -> void:
				if not cine.skipping:
					fx.shield_wave(self, who.global_position + Vector3(0, 0, -1.2), 9.0)
					cine.shake(0.3, 0.6)
					cine.punch(3.5, 0.4))
		StoryFighter.Role.ARCHER:
			blow.timeout.connect(func() -> void:
				if cine.skipping:
					return
				var spots: Array = []
				for i in mini(horde.size(), 9):
					spots.append((horde[i] as Enemy3D).global_position + Vector3(0, 1.0, 0))
				fx.arrow_volley(self, who.global_position + Vector3(0, 1.7, 0), spots, 0.9)
				fx.slowmo(0.5, 0.6, 0.1, 0.4))
	await cine.title(title, sub, 1.7)

## Долоня героя з руною, що спалахує.
func _rune_moment() -> void:
	if cine.skipping:
		return
	var at := player.global_position
	var rune := Node3D.new()
	add_child(rune)
	rune.global_position = at + Vector3(-0.42, 1.05, -0.35)
	var shine := PrologueWorld.glow(Color(1.0, 0.82, 0.35))
	PrologueWorld.rune_glyph(rune, Vector3.ZERO, PI, 0.34, 0, shine)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.82, 0.35)
	light.omni_range = 3.5
	light.light_energy = 0.0
	rune.add_child(light)
	light.create_tween().tween_property(light, "light_energy", 3.0, 0.8)
	AudioManager.play(&"story_riser")
	fx.column(self, at, Color(1.0, 0.82, 0.35), 18.0, 2.2, 1.4)
	fx.pulse(Color(0.5, 0.35, 0.05), 0.4, 0.8)
	cine.shot(at + Vector3(-1.4, 1.5, -2.2), at + Vector3(-0.3, 1.15, 0), at + Vector3(-0.9, 1.25, -1.4), at + Vector3(-0.38, 1.05, 0), 2.2, 36.0)
	AudioManager.play(&"ab_holy")
	await cine.title(String(GameState.character.get("name", "Страж")), "Страж руни", 1.7)
	rune.queue_free()

# --- 2. битва біля брами ---

func _battle() -> void:
	_phase = "battle"
	AudioManager.play_music(&"story_battle1", 0.3)
	_goal("Прорви стрій Орди")
	fx.banner("ПРОРИВ", "Прорви стрій Орди", 1.9)
	_set_fighting(true)
	_assign_targets()
	_bark("b_start")
	await _until(func() -> bool: return _alive() <= 6)
	await _episode_volley()
	await _until(func() -> bool: return _alive() <= 3)

	# Друга стіна: щитоносці й палії, музика міцнішає, під нею — барабани.
	_goal("Друга стіна: щитоносці")
	fx.banner("ДРУГА СТІНА", "Щитоносці й палії", 1.9, UiTheme.DANGER)
	AudioManager.play_music(&"story_battle2", 1.0)
	AudioManager.play_layer(&"story_drums", -15.0, 3.0)
	AudioManager.play(&"story_rumble", -1.0, 0.0)
	fx.lightning(0.7, 0.5)
	rig.shake(0.3)
	_wave([SHIELD_ORC, ORC, SHIELD_ORC, ORC, SHIELD_ORC, ORC, PYRO, ORC, PYRO], -22.0, 18.0)
	_set_fighting(true)
	_assign_targets()
	_bark("b_wave2")
	await _until(func() -> bool: return _alive() <= 5)
	await _episode_storm()
	await _until(func() -> bool: return _alive() <= 3)

	# Таранник: земля горбом, хвиля за хвилею, кадр знизу.
	_goal("Повали таранника")
	_bark("b_wave3")
	_wave([ORC, BONE, BONE], -20.0, 14.0)
	fx.banner("ТАРАННИК", "Земля здригається", 2.3, UiTheme.DANGER)
	AudioManager.play_layer(&"story_drums", -11.0, 2.5)
	AudioManager.play(&"story_riser")
	cine.begin(0.25)
	var mouth := PrologueWorld.FIELD
	cine.shot(mouth + Vector3(3.0, 0.9, -13.0), mouth + Vector3(0, 2.5, -27.0), mouth + Vector3(1.2, 1.5, -15.0), mouth + Vector3(0, 5.5, -27.0), 4.6, 55.0, 42.0)
	var giant := _spawn(GIANT, mouth + Vector3(0, 0.1, -27))
	giant.emerge(2.6)
	_set_fighting(false)
	AudioManager.play(&"story_rumble", -1.0, 3.0)
	cine.shake(0.5, 2.8)
	for i in PerfSettings.scaled_count(6):
		Fx.puff(self, mouth + Vector3(randf_range(-4, 4), 0.3, -27.0 + randf_range(-3, 3)), Color(0.5, 0.44, 0.36), 3.0, 1.0)
	await cine.wait(2.2)
	AudioManager.play(&"boss_roar", -1.0, 3.0, 0.7)
	fx.lightning(1.0, 0.25)
	fx.slowmo(0.4, 0.5, 0.1, 0.4)
	cine.punch(6.0, 0.6, 2.0)
	await _real(1.3)
	cine.end(rig.get_node("SpringArm3D/Camera3D"))
	_wave([BONE, ORC, BONE], -18.0, 18.0)
	_set_fighting(true)
	_assign_targets()
	giant.retarget(player)
	_enemies.erase(giant)
	await _pause_for(1.2)
	_bark("b_ram")
	# Слабке посилання: загиблий таранник зникає з пам'яті.
	var ram: WeakRef = weakref(giant)
	await _until(func() -> bool: return ram.get_ref() == null or not ram.get_ref().is_alive())
	_bark("b_ram_dead")
	if ram.get_ref() != null:
		_enemies.append(ram.get_ref())
	await _episode_shield()
	await _until(func() -> bool: return _alive() == 0)
	await _pause_for(1.2)
	_barked.erase("b_count")
	_bark("b_count")
	await _pause_for(2.0)

	# Брама: музика обривається, лишається гул — і Око розплющується, рвуться ланцюги.
	AudioManager.stop_layer(0.6)
	AudioManager.stop_music(0.35)
	AudioManager.play(&"story_riser")
	cine.begin()
	cine.shot(mouth + Vector3(0, 3.4, -11.0), mouth + Vector3(0, 9.6, -34.0), mouth + Vector3(0, 4.6, -15.0),
		mouth + Vector3(0, 9.0, -34.0), 6.0, 58.0, 46.0)
	await cine.wait(1.4)
	PrologueWorld.open_gate(_field, 2.4)
	AudioManager.play_music(&"story_gate", 0.4)
	fx.seal_burst(self, mouth + Vector3(0, 0.1, -33.0), 1.5)
	fx.column(self, mouth + Vector3(0, 0.0, -34.6), Color(0.5, 1.0, 0.85), 24.0, 3.6, 2.4)
	AudioManager.play(&"ab_chain", -1.0, 4.0, 0.6)
	AudioManager.play(&"ab_chain", -1.0, 3.0, 0.8)
	cine.punch(5.0, 0.8, 1.5)
	_bark("b_gate")
	rig.shake(0.35)
	await cine.wait(4.4)
	cine.end(rig.get_node("SpringArm3D/Camera3D"))
	_goal("Увійди в браму під горою")
	var gate: Vector3 = _field.gate
	await _until(func() -> bool: return player.global_position.z < gate.z + 2.5 and absf(player.global_position.x - gate.x) < 4.5)

## Режисерські епізоди бою: усе завмирає, камера — на героєві, удар — і бій триває.
func _episode_begin() -> void:
	_set_fighting(false)
	cine.begin(0.25)

func _episode_end() -> void:
	cine.end(rig.get_node("SpringArm3D/Camera3D"))
	_set_fighting(true)
	_assign_targets()

## Живі вороги, найближчі до героя.
func _nearest_enemies(count: int) -> Array:
	var list: Array = []
	for enemy: Enemy3D in _enemies:
		if is_instance_valid(enemy) and enemy.is_alive():
			list.append(enemy)
	var origin := player.global_position
	list.sort_custom(func(a: Enemy3D, b: Enemy3D) -> bool:
		return origin.distance_squared_to(a.global_position) < origin.distance_squared_to(b.global_position))
	return list.slice(0, count)

## Северин: град стріл по передніх рядах.
func _episode_volley() -> void:
	_episode_begin()
	var at := _severyn.global_position
	cine.shot(at + Vector3(-2.3, 1.3, 3.2), at + Vector3(0.6, 1.5, -3.0), at + Vector3(-1.7, 1.9, 2.4), at + Vector3(1.0, 1.7, -10.0), 4.2, 48.0, 40.0)
	_severyn.act("Pistol_Aim_Neutral", 0.9)
	await cine.wait(0.8)
	var victims := _nearest_enemies(12)
	var spots: Array = []
	for enemy: Enemy3D in victims:
		spots.append(enemy.global_position + Vector3(0, 1.0, 0))
	fx.arrow_volley(self, at + Vector3(0, 1.7, 0), spots, 0.9)
	await cine.wait(1.45)
	for enemy: Enemy3D in victims:
		if is_instance_valid(enemy) and enemy.is_alive():
			enemy.take_damage(170.0, Vector3.ZERO, true)
	fx.slowmo(0.35, 0.5, 0.1, 0.4)
	cine.shake(0.3, 0.5)
	cine.punch(3.0, 0.4)
	await _real(1.3)
	_episode_end()

## Лада: вогняний шторм кільцем від неї.
func _episode_storm() -> void:
	_episode_begin()
	var at := _lada.global_position
	cine.shot(at + Vector3(1.8, 0.7, 2.6), at + Vector3(0, 1.5, -1.0), at + Vector3(0.6, 2.3, 3.4), at + Vector3(0, 1.6, -6.0), 4.0, 44.0, 36.0)
	_lada.act("Spell_Simple_Shoot", 0.7)
	await cine.wait(0.9)
	fx.fire_ring(self, at, 15.0, 1.1)
	cine.shake(0.35, 0.9)
	cine.punch(4.0, 0.5)
	await cine.wait(0.4)
	for enemy: Enemy3D in EpicFx.in_radius(_enemies, at, 15.0):
		enemy.take_damage(150.0, (enemy.global_position - at).normalized() * 4.0, true)
	await cine.wait(1.7)
	_episode_end()

## Святослав: щитова хвиля, що відкидає натовп.
func _episode_shield() -> void:
	_episode_begin()
	var at := _sviat.global_position
	cine.shot(at + Vector3(-2.0, 0.4, -2.8), at + Vector3(0, 1.7, 0), at + Vector3(-1.4, 0.7, -2.0), at + Vector3(0, 1.9, 0), 3.4, 36.0, 32.0)
	_sviat.act("Shield_OneShot", 0.8)
	await cine.wait(0.8)
	fx.shield_wave(self, at + Vector3(0, 0, -1.2), 12.0)
	cine.shake(0.5, 0.8)
	cine.punch(4.0, 0.5)
	for enemy: Enemy3D in EpicFx.in_radius(_enemies, at, 12.0):
		var away := (enemy.global_position - at).normalized()
		enemy.take_damage(120.0, away * 9.0, true, true)
	await cine.wait(1.9)
	_episode_end()

## Справжній час, не залежний від сповільнення.
func _real(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

## Скільки секунд грає титульна тема (щоб припасувати удар до її гребеня).
func _music_elapsed() -> float:
	return (Time.get_ticks_msec() - _music_t0) / 1000.0

func _wait_music(at: float, limit: float = 6.0) -> void:
	var waited := 0.0
	while _music_elapsed() < at and waited < limit and not cine.skipping:
		var delta: float = await cine.ticked
		waited += delta

# --- 3. коридор очей ---

func _corridor_walk() -> void:
	_phase = "walk"
	cine.begin()
	await cine.fade(1.0, 0.6)
	_clear_enemies()
	_set_fighting(false)
	_enter_zone("corridor")
	AudioManager.play_music(&"dungeon", 3.0)
	var start: Vector3 = _corridor.start
	player.global_position = start + Vector3(0, 0.1, 0)
	player.story_face(start + Vector3(0, 0, -10))
	_sviat.place(start + Vector3(-1.6, 0, -1.0), start + Vector3(0, 0, -20))
	_lada.place(start + Vector3(1.6, 0, 1.0), start + Vector3(0, 0, -20))
	_severyn.place(start + Vector3(-0.6, 0, 2.4), start + Vector3(0, 0, -20))
	var index := 0
	for soldier: StoryFighter in _soldiers:
		if is_instance_valid(soldier):
			# Вартові лишаються тримати браму.
			soldier.visible = false
			soldier.remove_from_group(&"story_allies")
			soldier.collision_mask = 0
			soldier.set_physics_process(false)
			index += 1
	cine.shot(start + Vector3(0, 6.0, 3.4), start + Vector3(0, 1.0, -10), start + Vector3(0, 4.6, 2.8), start + Vector3(0, 1.2, -14), 3.5, 55.0)
	await cine.fade(0.0, 0.8)
	await cine.wait(1.6)
	var near := _severyn.global_position
	cine.shot(near + Vector3(1.5, 1.65, -2.2), near + Vector3(0, 1.5, 0), near + Vector3(1.1, 1.65, -1.8), near + Vector3(0, 1.55, 0), 4.0, 40.0)
	_severyn.act("Idle_Talking")
	await cine.say("c_eyes")
	near = _lada.global_position
	cine.shot(near + Vector3(-1.5, 1.65, -2.0), near + Vector3(0, 1.5, 0), near + Vector3(-1.1, 1.65, -1.6), near + Vector3(0, 1.55, 0), 4.0, 40.0)
	_lada.act("Idle_Talking")
	await cine.say("c_joke")
	cine.end(rig.get_node("SpringArm3D/Camera3D"))
	_phase = "corridor"
	_eye_time = 0.0
	_goal("Пройди коридор очей, не ловлячи погляд")
	for node: Node in get_tree().get_nodes_in_group(&"story_allies"):
		(node as StoryFighter).active = true
	var ambush := [1.0, -12.0]
	var end: Vector3 = _corridor.end
	while player.global_position.z > end.z:
		if not ambush.is_empty() and player.global_position.z < float(ambush[0]) + 6.0:
			var z: float = ambush.pop_front()
			for i in 4:
				var bone := _spawn(BONE, PrologueWorld.CORRIDOR + Vector3(-2.4 + 1.6 * i, 0.1, z - 3.0 - (i % 2)))
				bone.emerge(0.8)
			_assign_targets()
		await cine.ticked
	_bark("c_end")
	await _pause_for(1.0)

## Цикл кожного ока: заплющене, попередження, погляд.
func _tick_eyes(delta: float) -> void:
	_eye_time += delta
	var eyes: Array = _corridor.eyes
	var watched := 0.0
	for i in eyes.size():
		var eye: Dictionary = eyes[i]
		var cycle := fmod(_eye_time + i * 1.35, 5.4)
		var open := 0.0
		if cycle > 2.2:
			open = clampf((cycle - 2.2) / 1.1, 0.0, 1.0) * 0.45
		if cycle > 3.3:
			open = 1.0
		if cycle > 5.1:
			open = 1.0 - (cycle - 5.1) / 0.3
		PrologueWorld.set_eye(eye, open)
		var cone: MeshInstance3D = eye.get("cone")
		if cycle > 2.2 and cone == null:
			cone = CombatVfx.make_telegraph(Color(0.35, 0.95, 0.8, 0.8), 12.0, 0.42)
			add_child(cone)
			var at: Vector3 = eye.at
			cone.global_position = Vector3(at.x, 0.09, at.z)
			var dir: Vector3 = eye.dir
			cone.rotation.y = atan2(dir.x, dir.z)
			eye["cone"] = cone
			AudioManager.play_at(&"story_riser", at, -9.0)
			eye["hit"] = false
		elif cycle <= 2.2 and cone != null:
			cone.queue_free()
			eye["cone"] = null
		if cone != null:
			CombatVfx.set_param(cone, &"progress", clampf((cycle - 2.2) / 1.1, 0.0, 1.0))
			if cycle > 2.6 and cycle < 5.1 and _sees(eye, player.global_position):
				watched = 1.0
			if cycle > 3.3 and cycle < 5.1 and not bool(eye.hit) and _sees(eye, player.global_position):
				eye["hit"] = true
				player.take_damage(player.max_hp * 0.1)
				player.stun(1.3)
				CombatVfx.flash_model(player, Color(0.55, 0.6, 0.6), 1.2)
				AudioManager.play(&"ice_shatter", -1.0, 0.0, 0.6)
				AudioManager.play(&"story_impact", -1.0, -4.0)
				fx.pulse(Color(0.1, 0.5, 0.45), 0.7, 0.8)
				_bark("c_caught")
	_danger = lerpf(_danger, watched, clampf(delta * 3.0, 0.0, 1.0))

## Чи бачить око точку: у конусі, не далі 12 м і не за колоною.
func _sees(eye: Dictionary, point: Vector3) -> bool:
	var at: Vector3 = eye.at
	var dir: Vector3 = eye.dir
	var to := Vector2(point.x - at.x, point.z - at.z)
	var distance := to.length()
	if distance > 12.0 or absf(Vector2(dir.x, dir.z).angle_to(to)) > 0.42:
		return false
	for cover: Vector3 in _corridor.cover:
		var spot := Vector2(cover.x - at.x, cover.z - at.z)
		var along := spot.dot(to) / maxf(distance, 0.01)
		if along > 0.0 and along < distance and absf(spot.cross(to)) / maxf(distance, 0.01) < 0.95:
			return false
	return true

# --- 4. тронна зала ---

func _spawn_viy() -> void:
	var throne: Vector3 = _hall.throne
	_viy = ViyBoss.new()
	_viy.prepare(player, _model(VIY_MODEL), VIY_HP)
	_viy.arena_center = _hall.center
	enemies_root.add_child(_viy)
	_viy.global_position = throne
	_viy.finish_setup()
	_viy.untargetable = true
	_viy.pillars = _hall.pillars
	ViyHazards.arena_center = _hall.center
	veil = StoryPillars.new()
	veil.boss = _viy
	veil.hero = player
	veil.extra = func() -> Array:
		var list: Array = _bearers.duplicate()
		list.append_array(_adds)
		return list
	add_child(veil)
	veil.setup(_hall.pillars)
	_viy.pillar_hit.connect(func(node: Node3D) -> void:
		for entry: Dictionary in _viy.pillars:
			if entry.node == node:
				PrologueWorld.damage_pillar(entry, self))

## Де очі Вія, коли він стоїть рівно (9 м заввишки, обличчям до входу).
func _face_standing() -> Vector3:
	return (_hall.throne as Vector3) + Vector3(0, 7.84, 1.06)

## Повіконоші з ланцюгами. alive — вороги, яких можна рубати; інакше декорація.
func _attach_bearers(alive: bool) -> void:
	var spots: Array = _hall.bearers
	for i in 4:
		if _bearers[i] != null and is_instance_valid(_bearers[i]) and (_bearers[i] is Enemy3D) == alive \
				and (not alive or (_bearers[i] as Enemy3D).is_alive()):
			_viy.face_parts.restore_chain(i, _bearers[i])
			continue
		if _bearers[i] != null and is_instance_valid(_bearers[i]):
			(_bearers[i] as Node).queue_free()
		var at: Vector3 = spots[i]
		var bearer := _spawn({"name": "Повіконоша", "model": BEARER_MODEL, "kind": "totem", "hp": BEARER_HP,
			"damage": 0.0, "speed": 0.0, "height": 2.5, "xp": 0, "no_elite": true, "tint": Color(0.62, 0.68, 0.7)}, at)
		_enemies.erase(bearer)
		bearer.face_point(_hall.throne)
		bearer.untargetable = not alive
		bearer.invulnerable = not alive
		bearer.emerge(1.0)
		_bearers[i] = bearer
		_viy.face_parts.set_chain(i, bearer, _zones.hall)
		_viy.face_parts.restore_chain(i, bearer)
		if alive:
			var slot := i
			bearer.died.connect(func(_at: Vector3, _xp: int) -> void: _on_bearer_died(slot))

func _drop_bearers() -> void:
	for i in 4:
		if _bearers[i] != null and is_instance_valid(_bearers[i]):
			_viy.face_parts.break_chain(i)
			(_bearers[i] as Node).queue_free()
		_bearers[i] = null

func _throne() -> void:
	_phase = "throne"
	cine.begin()
	await cine.fade(1.0, 0.7)
	_clear_enemies()
	for eye: Dictionary in _corridor.eyes:
		if eye.get("cone") != null:
			(eye.cone as Node).queue_free()
			eye["cone"] = null
	_enter_zone("hall")
	var entry: Vector3 = _hall.entry
	var throne: Vector3 = _hall.throne
	ViyHazards.warm_up(_zones.hall, entry + Vector3(0, 0.2, -6.0))
	veil.warm()
	player.global_position = entry + Vector3(0, 0.1, 0)
	player.story_face(throne)
	_sviat.place(entry + Vector3(-2.0, 0, 0.4), throne)
	_lada.place(entry + Vector3(2.0, 0, 0.6), throne)
	_severyn.place(entry + Vector3(-3.6, 0, 1.6), throne)
	for friend: StoryFighter in _friends():
		friend.active = false
		friend.hp = friend.max_hp
	player.current_hp = player.max_hp
	player.health_changed.emit(player.current_hp, player.max_hp)
	_attach_bearers(true)
	_viy.sleep_pose()
	AudioManager.play_music(&"dungeon", 2.5)
	# Повільний хід до трону.
	cine.shot(entry + Vector3(0, 5.5, 1.5), throne + Vector3(0, 2.0, 0), entry + Vector3(2.5, 2.2, -2.5), throne + Vector3(0, 4.0, 0), 6.5, 55.0)
	player.story_walk(entry + Vector3(0, 0.1, -5.0), 4.0)
	_sviat.walk_to(entry + Vector3(-2.2, 0, -4.4), 1.4, "Walk")
	_lada.walk_to(entry + Vector3(2.2, 0, -4.0), 1.4, "Walk")
	_severyn.walk_to(entry + Vector3(-3.8, 0, -3.0), 1.4, "Walk")
	await cine.fade(0.0, 1.0)
	await cine.wait(2.6)
	var face := _face_standing()
	_viy.clip("Wake")
	cine.shot(throne + Vector3(5.5, 1.5, 11.5), throne + Vector3(0, 6.2, 0), face + Vector3(1.6, 0.0, 6.4), face, 4.5, 46.0)
	AudioManager.play(&"stone_break", -1.0, 2.0, 0.4)
	AudioManager.play(&"story_rumble", -1.0, 0.0)
	fx.beat(0.7)
	cine.shake(0.3, 1.4)
	await cine.wait(1.4)
	await cine.say("t_small")
	var side := _severyn.global_position
	_severyn.act("Idle_Talking")
	cine.shot(side + Vector3(1.8, 1.7, -2.4), side + Vector3(0, 1.5, 0), side + Vector3(1.2, 1.7, -1.9), side + Vector3(0, 1.5, 0), 4.0, 40.0)
	await cine.say("t_talk")
	var shield := _sviat.global_position
	_sviat.act("Shield_OneShot", 0.8)
	cine.shot(shield + Vector3(-1.8, 1.6, -2.4), shield + Vector3(0, 1.45, 0), shield + Vector3(-1.2, 1.6, -1.9), shield + Vector3(0, 1.45, 0), 3.0, 40.0)
	AudioManager.play(&"ab_metal")
	await cine.say("t_stone")
	face = _viy.face_parts.gaze_origin()
	cine.shot(throne + Vector3(-3.0, 2.0, 14.0), throne + Vector3(0, 6.0, 0), throne + Vector3(-1.2, 3.5, 12.0), throne + Vector3(0, 6.6, 0), 6.0, 50.0)
	_viy.clip("Idle")
	await cine.say("t_dark")
	var hero_at := player.global_position
	cine.shot(hero_at + Vector3(1.6, 1.7, -2.6), hero_at + Vector3(0, 1.4, 0), hero_at + Vector3(0.9, 1.7, -2.0), hero_at + Vector3(0, 1.45, 0), 3.0, 40.0)
	await cine.say("t_answer")
	# «Підніміть мені повіки».
	AudioManager.play_music(&"story_reveal", 0.4)
	AudioManager.play(&"story_riser")
	face = _viy.face_parts.gaze_origin()
	cine.shot(face + Vector3(1.4, -0.6, 6.0), face, face + Vector3(0.4, -0.3, 4.6), face + Vector3(0, 0.1, 0), 4.0, 42.0)
	await cine.say("t_lift")
	cine.shot(throne + Vector3(0, 5.0, 16.0), throne + Vector3(0, 4.2, 0), throne + Vector3(0, 6.5, 15.0), throne + Vector3(0, 4.8, 0), 3.0, 55.0)
	_viy.clip("Roar")
	AudioManager.play(&"boss_intro")
	AudioManager.play(&"ab_chain", -1.0, 4.0, 0.6)
	AudioManager.play(&"story_impact", -1.0, 2.0)
	if not cine.skipping:
		fx.flash(Color(0.8, 1.0, 0.92), 0.8, 0.9)
		fx.lightning(1.0, 0.25)
		fx.slowmo(0.35, 0.7, 0.1, 0.5)
		cine.punch(7.0, 0.7, 3.0)
	cine.shake(0.5, 1.6)
	_viy.face_parts.create_tween().tween_property(_viy.face_parts, "lift", 0.42, 1.4)
	await cine.wait(1.0)
	await cine.title("ВІЙ", "Той, чий погляд кам'янить", 2.4, true)
	# Якщо сцену пропустили — усе на своїх місцях.
	player.global_position = entry + Vector3(0, 0.1, -5.0)
	_sviat.place(entry + Vector3(-2.2, 0, -4.4), throne)
	_lada.place(entry + Vector3(2.2, 0, -4.0), throne)
	_severyn.place(entry + Vector3(-3.8, 0, -3.0), throne)
	_viy.face_parts.lift = 0.42
	_viy.clip("Idle")
	cine.end(rig.get_node("SpringArm3D/Camera3D"))

# --- 5. бій із Вієм ---

func _boss_fight() -> void:
	_phase = "boss"
	AudioManager.play_music(&"story_reveal", 1.0)
	_goal("Здолай Вія")
	_start_boss_camera()
	_boss_panel.visible = true
	_viy.untargetable = false
	_viy.fighting = true
	for friend: StoryFighter in _friends():
		friend.active = true
		friend.post = Vector3(friend.post.x * 1.4, 0, friend.post.z)
	for bearer: Variant in _bearers:
		if bearer != null:
			(bearer as Enemy3D).set_physics_process(true)
	_viy.attack_started.connect(_on_viy_attack)
	_viy.lids_raised.connect(func() -> void:
		_viy.face_parts.create_tween().tween_property(_viy.face_parts, "lift", 1.0, 1.6)
		AudioManager.play(&"ab_chain", -1.0, 4.0, 0.7))
	_viy.knelt.connect(func() -> void:
		_barked.erase("f_shut")
		_bark("f_shut")
		_goal("Бий, поки Вій на коліні!")
		rig.shake(0.35))
	_viy.recovered.connect(func() -> void:
		_restore_hall()
		_viy.face_parts.create_tween().tween_property(_viy.face_parts, "lift", 1.0 if _viy.phase >= 2 else 0.42, 1.4)
		_goal("Здолай Вія"))
	_viy.phase_ended.connect(func(next: int) -> void: _next_phase = next)
	_viy.trial_done.connect(func() -> void: _trial_over = true)
	_viy.half_fallen.connect(func() -> void: _half = true)
	var hint := 9.0
	var dead := 20.0
	var heal := 8.0
	while not _half:
		var delta: float = await cine.ticked
		hint -= delta
		heal -= delta
		if heal <= 0.0 and player.current_hp > 0.0 and player.current_hp < player.max_hp * 0.4:
			heal = 22.0
			_lada_heal()
		if hint <= 0.0:
			_bark("f_bearers")
			if _barked.has("f_bearers"):
				_goal("Рубай Повіконош — кам'яна шкіра спаде")
				hint = 999.0
			else:
				hint = 2.0
		if _viy.current_hp < _viy.max_hp * 0.4:
			_bark("f_weak")
		if _next_phase > 0:
			var next := _next_phase
			_next_phase = 0
			_phase_hit(next)
			if next == 2:
				await _trial_dead()
			else:
				await _trial_gaze()
		# У люті з-під підлоги час від часу лізуть мерці.
		if _viy.phase == 3 and not _viy.transition:
			dead -= delta
			if dead <= 0.0:
				dead = 22.0
				_raise_dead([DEAD_WARRIOR, DEAD_WARRIOR, DEAD_PYRO])

func _on_viy_attack(kind: String) -> void:
	match kind:
		"shove":
			var before := _objective.text
			_goal("Не стій під ним — відкине!")
			get_tree().create_timer(2.2, false).timeout.connect(func() -> void:
				if _objective.text == Loc.t("Не стій під ним — відкине!"):
					_objective.text = before)
		"roots":
			_bark("f_roots")
		"rain":
			_bark("f_rain")
		"wave":
			_bark("f_wave")
			_goal("Хвиля! Перекотися крізь неї")
		"caged":
			_barked.erase("f_cage")
			_bark("f_cage")
			_goal("Розрубай корені, що тебе тримають!")
		"gaze", "gaze2":
			_bark("f_gaze")
			_goal("Сховайся за колоною або перекотися крізь промінь")
		"allgaze":
			_restore_hall_pillars()
		"allgaze_warn":
			_barked.erase("f_hall")
			_bark("f_hall")
			_goal("Ставай у золоте коло за колоною!")

## Зміна фази: новий шар музики, напис, удар грому й спалах.
func _phase_hit(next: int) -> void:
	AudioManager.play(&"story_impact", -1.0, 1.0)
	fx.lightning(0.9, 0.3)
	fx.slowmo(0.45, 0.5, 0.1, 0.4)
	if next == 2:
		AudioManager.play_music(&"story_battle2", 1.2)
		AudioManager.play_layer(&"story_drums", -13.0, 2.0)
		fx.banner("МЕРЦІ ВІЯ", "Вій велить мертвим вставати", 2.0, UiTheme.RUNE)
	else:
		AudioManager.stop_layer(1.0)
		AudioManager.play_music(&"story_choir", 1.2)
		fx.banner("ПОГЛЯД ВІЯ", "Ховайся за колонами", 2.0, UiTheme.DANGER)

## Між першою та другою фазою: мерці, яких треба перебити.
func _trial_dead() -> void:
	_bark("f_dead")
	_goal("Вій кам'яний: перебий його мерців")
	_viy.clip("Roar", 0.8)
	rig.shake(0.4)
	AudioManager.play(&"boss_roar", -1.0, 3.0, 0.65)
	# Дві хвилі: друга встає, коли першої майже не лишилось.
	_raise_dead([DEAD_WARRIOR, DEAD_WARRIOR, DEAD_GUARD, DEAD_WARRIOR, DEAD_PYRO, DEAD_WARRIOR])
	await _until(func() -> bool: return _half or _dead_left() <= 2)
	_bark("f_more")
	_raise_dead([DEAD_GUARD, DEAD_WARRIOR, DEAD_PYRO, DEAD_WARRIOR, DEAD_GUARD, DEAD_PYRO])
	await _until(func() -> bool: return _half or _dead_left() == 0)
	_restore_hall()
	_barked.erase("f_higher")
	_bark("f_higher")
	rig.shake(0.3)
	_viy.clip("Roar")
	_viy.resume(2)
	_goal("Здолай Вія")

## Перед третьою фазою: двічі дивиться на всю залу.
func _trial_gaze() -> void:
	_trial_over = false
	_restore_hall()
	_viy.trial(2)
	while not _trial_over:
		await cine.ticked
	_restore_hall()
	_bark("f_all")
	rig.shake(0.45)
	AudioManager.play(&"boss_roar", -1.0, 4.0, 0.6)
	_viy.clip("Roar")
	_viy.resume(3)
	_goal("Добий Вія")

func _dead_left() -> int:
	var left := 0
	for enemy: Variant in _adds:
		if is_instance_valid(enemy) and enemy.is_alive():
			left += 1
	return left

## Лада лікує героя, коли той ледь тримається.
func _lada_heal() -> void:
	_barked.erase("f_heal")
	_bark("f_heal")
	_lada.act("Spell_Simple_Shoot", 0.7)
	var tint := Color(1.0, 0.82, 0.4)
	CombatVfx.shockwave(self, player.global_position, 2.2, tint, 0.6)
	Fx.puff(self, player.global_position + Vector3.UP, tint, 2.0, 0.0)
	AudioManager.play(&"ab_holy")
	player.current_hp = minf(player.current_hp + player.max_hp * 0.3, player.max_hp)
	player.health_changed.emit(player.current_hp, player.max_hp)

func _raise_dead(list: Array) -> void:
	var center: Vector3 = _hall.center
	for i in list.size():
		var a := lerpf(-1.9, 1.9, float(i) / maxf(list.size() - 1, 1.0))
		var at := center + Vector3(sin(a) * 10.0, 0.1, cos(a) * 7.0 + 1.0)
		var enemy := _spawn(list[i], at)
		enemy.emerge(randf_range(0.8, 1.3))
		Fx.puff(self, at, Color(0.35, 0.6, 0.55), 1.8, 1.0)
		_adds.append(enemy)
	_assign_targets()

func _clear_adds() -> void:
	for enemy: Variant in _adds:
		if is_instance_valid(enemy):
			_enemies.erase(enemy)
			enemy.queue_free()
	_adds.clear()

func _restore_hall_pillars() -> void:
	for entry: Dictionary in _hall.pillars:
		PrologueWorld.restore_pillar(entry, self)

## Колони та Повіконоші знову на місцях.
func _restore_hall() -> void:
	_restore_hall_pillars()
	_attach_bearers(true)
	for bearer: Variant in _bearers:
		if bearer != null:
			(bearer as Enemy3D).set_physics_process(true)

func _on_bearer_died(slot: int) -> void:
	if _viy == null or _half:
		return
	_viy.face_parts.break_chain(slot)
	AudioManager.play(&"ab_chain", -1.0, 4.0, 1.2)
	if _viy.face_parts.intact_chains() == 0:
		_viy.kneel()

# --- 6. падіння ---

func _fall() -> void:
	_phase = "fall"
	_viy.fighting = false
	_viy.stop_attacks()
	_clear_adds()
	_end_boss_camera()
	_boss_panel.visible = false
	for friend: StoryFighter in _friends():
		friend.active = false
		friend.get_up()
	var throne: Vector3 = _hall.throne
	var center: Vector3 = _hall.center
	var hero_at := center + Vector3(0, 0, 3.0)
	cine.begin()
	cine.shot(throne + Vector3(6.0, 2.0, 13.0), throne + Vector3(0, 5.6, 0), throne + Vector3(3.0, 3.5, 11.0), throne + Vector3(0, 6.4, 0), 4.0, 48.0)
	_viy.clip("Idle")
	_viy.face_parts.create_tween().tween_property(_viy.face_parts, "lift", 1.0, 1.0)
	player.global_position = hero_at + Vector3(0, 0.1, 0)
	player.story_face(throne)
	_sviat.place(center + Vector3(-4.0, 0, 2.0), throne)
	_lada.place(center + Vector3(-2.2, 0, 3.6), throne)
	_severyn.place(center + Vector3(-2.0, 0, 7.0), throne)
	AudioManager.stop_layer(1.5)
	AudioManager.play_music(&"dungeon", 2.0)
	await cine.say("s_enough")
	# Два тупоти: підлогою біжать тріщини, але вона ще тримає.
	var rng := RandomNumberGenerator.new()
	rng.seed = 917
	var cracks: Array[Node3D] = []
	for beat in 2:
		var long := _viy.clip("Stomp", 1.1)
		cine.shot(throne + Vector3(-4.5 + beat * 3.0, 1.2 + beat * 0.5, 12.5), throne + Vector3(0, 4.3 + beat * 0.2, 0),
			throne + Vector3(-3.5 + beat * 2.4, 1.4 + beat * 0.5, 11.8), throne + Vector3(0, 4.7 + beat * 0.2, 0), 1.2, 55.0)
		await cine.wait(long * 0.62)
		_stomp(beat, throne, center)
		for i in 4 + beat * 3:
			cracks.append(PrologueWorld.crack(_zones.hall, throne + Vector3(0, 0, 3.0), rng.randf_range(-1.3, 1.3), rng.randf_range(7.0, 12.0) + beat * 6.0, rng))
		await cine.wait(maxf(long * 0.38, 0.5))
		if beat == 1:
			var near := _severyn.global_position
			cine.shot(near + Vector3(1.3, 1.65, -2.3), near + Vector3(0, 1.45, 0), near + Vector3(0.9, 1.65, -1.9), near + Vector3(0, 1.5, 0), 2.0, 40.0)
			await cine.say("s_floor", 1.6)
	# Погляд. Святослав затуляє героя й кам'яніє — поки під ногами ще твердо.
	_viy.clip("Roar", 0.7)
	cine.shot(hero_at + Vector3(4.2, 2.2, -0.9), hero_at + Vector3(0, 1.3, -0.7), hero_at + Vector3(2.7, 1.7, -0.8), hero_at + Vector3(0, 1.45, -0.65), 4.5, 46.0)
	_sviat.walk_to(hero_at + Vector3(0, 0, -1.3), 6.0)
	await cine.say("s_hold")
	_sviat.place(hero_at + Vector3(0, 0, -1.3), hero_at)
	AudioManager.stop_music(1.2)
	# Щит угору — і саме в цій позі камінь його наздоганяє.
	var raise := _sviat.act("Shield_OneShot", 0.9)
	await get_tree().create_timer(raise * 0.35, false).timeout
	var gaze := Fx.make_beam(Color(0.6, 1.0, 0.85))
	add_child(gaze)
	gaze.global_position = _viy.face_parts.gaze_origin()
	var aim := _sviat.global_position + Vector3.UP * 1.3
	gaze.look_at(aim, Vector3.UP, true)
	Fx.set_beam(gaze, gaze.global_position.distance_to(aim), 1.6, 1.0)
	AudioManager.play(&"ab_dark", -1.0, 4.0, 0.6)
	if not cine.skipping:
		fx.flash(Color(1.0, 0.9, 0.6), 0.6, 0.8)
		fx.slowmo(0.3, 1.2, 0.15, 0.6)
		cine.punch(-5.0, 1.4)
		AudioManager.play(&"story_impact", -1.0, 0.0, 0.8)
	_to_stone(_sviat)
	await cine.say("s_live")
	await cine.say("s_no", 1.6)
	gaze.queue_free()
	# Третій тупіт — і все летить у безодню разом, без жодних розмов.
	var long := _viy.clip("Stomp", 1.2)
	cine.shot(throne + Vector3(3.0, 2.0, 13.0), throne + Vector3(0, 4.6, 0), throne + Vector3(2.0, 2.2, 12.0), throne + Vector3(0, 4.9, 0), 1.2, 55.0)
	await cine.wait(long * 0.62)
	_stomp(3, throne, center)
	AudioManager.play(&"stone_break", -1.0, 8.0, 0.5)
	AudioManager.play(&"story_impact", -1.0, 4.0, 0.7)
	AudioManager.play(&"story_rumble", -1.0, 3.0, 0.8)
	if not cine.skipping:
		fx.lightning(1.4, 0.2)
		fx.slowmo(0.3, 1.2, 0.1, 0.7)
	cine.shake(0.8, 2.6)
	_collapse(throne, cracks)
	cine.shot(hero_at + Vector3(0.5, 9.0, 6.0), hero_at, hero_at + Vector3(0.0, 2.0, 3.0), hero_at + Vector3(0, -22.0, -1.0), 3.2, 60.0)
	var falling: Array = [player, _sviat, _lada, _severyn]
	for i in falling.size():
		var body := falling[i] as Node3D
		var tween := body.create_tween()
		tween.tween_interval(0.1 * i)
		tween.tween_property(body, "global_position", body.global_position + Vector3(randf_range(-2, 2), -30.0, randf_range(-2, 2)), 2.6) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	for friend: StoryFighter in [_lada, _severyn]:
		friend.collision_mask = 0
		friend.act("Death01", 0.6)
	_sviat.collision_mask = 0
	player.collision_mask = 0
	await cine.wait(1.6)
	await cine.fade(1.0, 0.7, Color.WHITE)
	AudioManager.stop_music(0.1)
	await cine.wait(1.4)
	await cine.fade(1.0, 1.4, Color.BLACK)
	AudioManager.play_music(&"town", 4.0)
	await cine.title("Сорок років потому", "…а пам'ятаєш ти лише темряву", 3.4)

func _stomp(beat: int, throne: Vector3, center: Vector3) -> void:
	cine.shake(0.25 + beat * 0.14, 0.8)
	AudioManager.play(&"slam", -1.0, 4.0 + beat * 2.0, 0.55)
	AudioManager.play(&"story_impact", -1.0, -2.0 + beat * 2.0, 0.9)
	cine.punch(2.0 + beat * 1.5, 0.4)
	CombatVfx.ground_hit(self, throne + Vector3(0, 0, 3.0), 5.0 + beat * 3.0)
	CombatVfx.shockwave(self, throne, 9.0 + beat * 6.0, Color(0.6, 0.95, 0.85, 0.8), 0.6)
	for i in 5 + beat * 2:
		Fx.puff(self, center + Vector3(randf_range(-9, 9), 0.2, randf_range(-9, 9)), Color(0.55, 0.55, 0.58), 2.4)

## Підлога розсипається: плити під героями — відразу, дальні — услід.
func _collapse(throne: Vector3, cracks: Array[Node3D]) -> void:
	var slabs: Array = _hall.slabs
	for i in slabs.size():
		var slab := slabs[i] as Node3D
		if slab.global_position.z < throne.z + 4.0:
			continue
		var gap := Vector2(slab.global_position.x - player.global_position.x, slab.global_position.z - player.global_position.z).length()
		var tween := slab.create_tween()
		tween.tween_interval(clampf((gap - 6.0) * 0.06, 0.0, 1.0))
		tween.tween_property(slab, "position:y", slab.position.y - 30.0, 2.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.parallel().tween_property(slab, "rotation", Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)), 2.4)
	var loose: Array = [_hall.seal]
	for entry: Dictionary in _hall.pillars:
		loose.append(entry.node)
	loose.append_array(cracks)
	for i in loose.size():
		var piece := loose[i] as Node3D
		var sink := piece.create_tween()
		sink.tween_interval(0.05 * i)
		sink.tween_property(piece, "position:y", piece.position.y - 30.0, 2.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

## Камінь замість шкіри й одягу — Святослав стає статуєю.
func _to_stone(actor: StoryFighter) -> void:
	if actor.anim != null:
		actor.anim.pause()
	var stone := PrologueWorld.rough(Color(0.55, 0.57, 0.56))
	for part: Node in actor.model.find_children("*", "MeshInstance3D", true, false):
		(part as MeshInstance3D).material_override = stone
	Fx.puff(self, actor.global_position + Vector3.UP, Color(0.75, 0.78, 0.76), 1.8)

# --- підготовка ---

## Один кадр на кожен майданчик під екраном завантаження: матеріали й
## шейдери готуються заздалегідь, а не ривками посеред сцени.
func _warm_up() -> void:
	var camera := Camera3D.new()
	add_child(camera)
	camera.current = true
	for entry: Array in [["field", PrologueWorld.FIELD], ["corridor", PrologueWorld.CORRIDOR], ["hall", PrologueWorld.HALL]]:
		_enter_zone(entry[0])
		var at: Vector3 = entry[1]
		camera.global_position = at + Vector3(0, 16, 24)
		camera.look_at(at, Vector3.UP)
		await get_tree().process_frame
		await get_tree().process_frame
	# Кожен вид ворога раз показуємо ще під екраном завантаження: інакше його
	# модель і шейдери готуються посеред бою, і телефон на мить зависає.
	_enter_zone("field")
	camera.global_position = PrologueWorld.FIELD + Vector3(0, 12, 18)
	camera.look_at(PrologueWorld.FIELD + Vector3(0, 0, 4), Vector3.UP)
	var samples: Array[Enemy3D] = []
	var spot := PrologueWorld.FIELD + Vector3(-7.0, 0.1, 4.0)
	for definition: Dictionary in [ORC, BONE, SHIELD_ORC, PYRO, GIANT]:
		var sample := _spawn(definition, spot)
		sample.set_physics_process(false)
		samples.append(sample)
		spot.x += 3.2
	# Ефекти режисури теж показуємо раз заздалегідь: стовп світла, вогняне кільце,
	# хвиля й душі-вогні, щоб їхні шейдери не готувались посеред сцени.
	var warm := PrologueWorld.FIELD + Vector3(0, 0.2, 2.0)
	if _wisps != null:
		_wisps.visible = true
	fx.column(self, warm, Color(0.5, 1.0, 0.85), 8.0, 0.4, 1.0)
	var wall := Fx.make_fire_wall()
	add_child(wall)
	wall.global_position = warm
	Fx.update_fire_wall(wall, 4.0, 2.0, 1.0)
	CombatVfx.shockwave(self, warm, 6.0, Color(1.0, 0.6, 0.2, 0.9), 0.3)
	await get_tree().process_frame
	await get_tree().process_frame
	wall.queue_free()
	if _wisps != null:
		_wisps.visible = false
	for sample: Enemy3D in samples:
		_enemies.erase(sample)
		sample.queue_free()
	camera.queue_free()
	(rig.get_node("SpringArm3D/Camera3D") as Camera3D).current = true
