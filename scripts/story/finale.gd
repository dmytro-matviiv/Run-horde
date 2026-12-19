extends "res://scripts/story/prologue.gd"

## ФІНАЛ «Повіки Вія»: та сама тронна зала через сорок років. Герой у своєму
## спорядженні, поруч стара Лада. П'ять випробувань: ланцюги Повіконош,
## Дзеркало проти погляду, кам'яні двійники, щит Святослава, що ожив, і повіки,
## які треба стулити власною руною. Останній ланцюг рве стріла з темряви.

## Здоров'я й шкода — від боса останнього данжу, щоб бій був під силу героєві,
## який туди дійшов.
const HP_SHARE := 1.3
const NAME_WEAKENS := 0.75
const MIRROR_WINDOW := 0.75
const MIRROR_TIME := 1.9
const MIRRORS_NEEDED := 2
const SEAL_TIME := 6.0
const SEAL_REACH := 11.0

const DOUBLE := {"name": "Кам'яний двійник", "model": "res://assets/models/monsters/orc_shield.glb", "kind": "melee",
	"hp": 260.0, "damage": 10.0, "speed": 3.0, "height": 1.95, "xp": 0, "no_elite": true,
	"attack_anims": ["Weapon", "Weapon2"], "tint": Color(0.62, 0.64, 0.7)}

var _scales := {"hp": 1.0, "damage": 1.0}
var _action: Button
var _mirror_left := -1.0
var _mirrored := false
var _holding := false
var _sealing := false
var _seal := 0.0
var _seal_bar: ProgressBar
var _seal_hazard := 2.0
var _ending := ""
var _finale_over := false
var _hud_window: CanvasLayer

func _ready() -> void:
	SceneLoader.hold()
	AudioManager.play_music(&"dungeon")
	_female = Story.female()
	Enemy3D.smart = false
	Enemy3D.danger_color = Color(0, 0, 0, 0)
	CombatVfx.danger = Color(0, 0, 0, 0)
	var last: Dictionary = DungeonLevels.get_level(13)
	_scales = {"hp": float(last.stats.hp), "damage": float(last.stats.damage)}
	player.current_hp = player.max_hp
	player.mana = player.max_mana
	_build_hud()
	_build_action()
	_build_world()
	cine = Cinematic.new()
	cine.sharp = true
	add_child(cine)
	cine.setup(self)
	cine.female = _female
	cine.started.connect(func() -> void: _set_controls(false))
	cine.finished.connect(func() -> void: _set_controls(true))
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
	pass

func _build_world() -> void:
	var zone := Node3D.new()
	zone.name = "hall"
	nav.add_child(zone)
	_zones["hall"] = zone
	_hall = PrologueWorld.hall(zone)

func _warm_up() -> void:
	var camera := Camera3D.new()
	add_child(camera)
	camera.current = true
	_enter_zone("hall")
	var at: Vector3 = PrologueWorld.HALL
	camera.global_position = at + Vector3(0, 16, 24)
	camera.look_at(at, Vector3.UP)
	await get_tree().process_frame
	await get_tree().process_frame
	camera.queue_free()

func _build_cast() -> void:
	_lada = _fighter(StoryCast.build("old_lada"), StoryFighter.Role.MAGE, "Лада")
	_scale_friend(_lada, 14.0)

## Друзі б'ють відчутно, але не вирішують бій самі.
func _scale_friend(friend: StoryFighter, base: float) -> void:
	friend.damage = base * float(_scales.hp) * 0.6
	friend.max_hp *= float(_scales.damage)
	friend.hp = friend.max_hp

func _friends() -> Array[StoryFighter]:
	var result: Array[StoryFighter] = []
	for friend: StoryFighter in [_lada, _sviat]:
		if friend != null:
			result.append(friend)
	return result

func _spawn(definition: Dictionary, at: Vector3, target: Node3D = null) -> Enemy3D:
	var enemy: Enemy3D = ENEMY_SCRIPT.new()
	enemy.collision_layer = 4
	enemy.collision_mask = 1
	enemy.configure(definition, float(_scales.hp), float(_scales.damage))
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

func _run() -> void:
	await _arrive()
	await _final_fight()
	await _seal_eyes()
	await _ending_scene()
	_leave_won()

# --- інтерфейс фіналу ---

func _build_action() -> void:
	_action = Button.new()
	_action.custom_minimum_size = Vector2(300, 74)
	_action.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_action.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_action.offset_top = 96.0
	_action.focus_mode = Control.FOCUS_NONE
	_action.add_theme_font_size_override("font_size", 24)
	UiTheme.art_primary(_action)
	_action.visible = false
	_controls.add_child(_action)
	_action.button_down.connect(_on_action_down)
	_action.button_up.connect(func() -> void: _holding = false)
	_seal_bar = UiTheme.make_bar(Color(0.45, 0.95, 0.8), Vector2(360, 16))
	_seal_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_seal_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_seal_bar.offset_top = 180.0
	_seal_bar.max_value = SEAL_TIME
	_seal_bar.visible = false
	_controls.add_child(_seal_bar)

func _on_action_down() -> void:
	if _sealing:
		_holding = true
	elif _mirror_left > 0.0:
		reflect()

func _open_pause() -> void:
	if _pause_menu != null or SceneLoader.is_busy() or _finale_over:
		return
	get_tree().paused = true
	_pause_menu = PAUSE_MENU.instantiate()
	_pause_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	_menu_layer.add_child(_pause_menu)
	_pause_menu.configure("Бій із Вієм. Якщо вийти, почати доведеться спочатку.",
		"Вийти в місто", "Відступити й повернутись пізніше?", "Так, відступити")
	_pause_menu.resumed.connect(_close_pause)
	_pause_menu.quit_confirmed.connect(func() -> void:
		_close_pause()
		_finale_over = true
		SceneLoader.change_scene(GameState.TOWN_SCENE, "Прихисток"))

func _on_player_died() -> void:
	get_tree().create_timer(2.0, false).timeout.connect(func() -> void:
		player.revive(1.0, 4.0)
		cine.bark("fin_up")
		if _phase == "boss" and not _viy.transition:
			_viy.checkpoint()
			_clear_adds()
			_restore_hall()
		elif _phase == "seal":
			_seal = 0.0
		for friend: StoryFighter in _friends():
			friend.hp = friend.max_hp)

func _process(delta: float) -> void:
	super(delta)
	if _mirror_left > 0.0:
		_mirror_left -= delta
		_action.modulate = Color(1.5, 1.4, 0.9) if _mirror_left <= MIRROR_WINDOW else Color(0.7, 0.7, 0.7)
	if _sealing and not cine.active:
		_tick_seal(delta)

# --- 1. прихід ---

func _arrive() -> void:
	_phase = "intro"
	_enter_zone("hall")
	var entry: Vector3 = _hall.entry
	var throne: Vector3 = _hall.throne
	var health: float = float(DungeonLevels.get_level(13).boss.hp) * float(_scales.hp) * HP_SHARE
	if bool(Story.flags().get("viy_name", false)):
		health *= NAME_WEAKENS
	ViyHazards.warm_up(_zones.hall, entry + Vector3(0, 0.2, -6.0))
	_viy = ViyBoss.new()
	_viy.prepare(player, _model(VIY_MODEL), health)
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
		for entry_: Dictionary in _viy.pillars:
			if entry_.node == node:
				PrologueWorld.damage_pillar(entry_, self))
	veil.warm()
	_viy.sleep_pose()
	_attach_bearers(true)
	player.global_position = entry + Vector3(0, 0.1, 0)
	player.story_face(throne)
	_lada.place(entry + Vector3(2.0, 0, 0.6), throne)
	_lada.active = false
	cine.begin(0.0)
	cine.set_fade(1.0)
	cine.shot(entry + Vector3(0, 5.5, 1.5), throne + Vector3(0, 2.0, 0), entry + Vector3(2.5, 2.2, -2.5), throne + Vector3(0, 4.0, 0), 6.5, 55.0)
	player.story_walk(entry + Vector3(0, 0.1, -5.0), 4.0)
	_lada.walk_to(entry + Vector3(2.2, 0, -4.0), 1.4, "Walk")
	await cine.fade(0.0, 1.2)
	await cine.wait(2.0)
	await cine.say("fin_lada1")
	var face := _face_standing()
	_viy.clip("Wake")
	cine.shot(throne + Vector3(5.5, 1.5, 11.5), throne + Vector3(0, 6.2, 0), face + Vector3(1.6, 0.0, 6.4), face, 4.5, 46.0)
	AudioManager.play(&"stone_break", -1.0, 2.0, 0.4)
	cine.shake(0.2, 1.2)
	await cine.wait(1.4)
	await cine.say("fin_viy1")
	var hero_at := player.global_position
	cine.shot(hero_at + Vector3(1.6, 1.7, -2.6), hero_at + Vector3(0, 1.4, 0), hero_at + Vector3(0.9, 1.7, -2.0), hero_at + Vector3(0, 1.45, 0), 3.0, 40.0)
	await cine.say("fin_hero1")
	face = _viy.face_parts.gaze_origin()
	cine.shot(face + Vector3(1.4, -0.6, 6.0), face, face + Vector3(0.4, -0.3, 4.6), face + Vector3(0, 0.1, 0), 4.0, 42.0)
	await cine.say("fin_viy2")
	_viy.clip("Roar")
	AudioManager.play(&"boss_intro")
	AudioManager.play(&"ab_chain", -1.0, 4.0, 0.6)
	cine.shake(0.35, 1.4)
	_viy.face_parts.create_tween().tween_property(_viy.face_parts, "lift", 0.42, 1.4)
	await cine.wait(1.6)
	await cine.title("ВІЙ", "Сорок років чекав, доки ти забудеш", 1.8)
	player.global_position = entry + Vector3(0, 0.1, -5.0)
	_lada.place(entry + Vector3(2.2, 0, -4.0), throne)
	_viy.face_parts.lift = 0.42
	_viy.clip("Idle")
	cine.end(rig.get_node("SpringArm3D/Camera3D"))

# --- 2–4. бій ---

func _final_fight() -> void:
	_phase = "boss"
	AudioManager.play_music(&"boss")
	_goal("Рубай Повіконош — кам'яна шкіра спаде")
	_start_boss_camera()
	_boss_panel.visible = true
	_viy.untargetable = false
	_viy.fighting = true
	_lada.active = true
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
	var heal := 8.0
	var doubles := false
	while not _half:
		var delta: float = await cine.ticked
		if _finale_over:
			return
		heal -= delta
		if heal <= 0.0 and player.current_hp > 0.0 and player.current_hp < player.max_hp * 0.4:
			heal = 22.0
			_lada_heal()
		if _viy.phase == 2 and not doubles and not _viy.transition and _viy.current_hp < _viy.max_hp * 0.6:
			doubles = true
			_bark("fin_doubles")
			_goal("Кам'яні двійники — розбий їх")
			_raise_dead([DOUBLE, DOUBLE, DOUBLE])
		if _next_phase > 0:
			var next := _next_phase
			_next_phase = 0
			if next == 2:
				await _trial_mirror()
			else:
				await _trial_shield()

## Друге випробування: повернути Вієві його власний погляд.
func _trial_mirror() -> void:
	_barked.erase("fin_mirror")
	_bark("fin_mirror")
	_goal("Коли кнопка засяє — підстав Дзеркало Лади")
	_viy.face_parts.create_tween().tween_property(_viy.face_parts, "lift", 1.0, 1.2)
	_action.text = Loc.t("Дзеркало Лади")
	_action.visible = true
	var done := 0
	await _pause_for(2.2)
	while done < MIRRORS_NEEDED and not _finale_over:
		_mirrored = false
		_mirror_left = MIRROR_TIME
		_viy.clip("Roar", 0.7)
		AudioManager.play(&"ab_dark", -1.0, 4.0, 0.7)
		var mark := CombatVfx.make_telegraph(Color(0.35, 0.95, 0.8, 0.9), 2.0)
		add_child(mark)
		mark.global_position = player.global_position * Vector3(1, 0, 1) + Vector3(0, 0.08, 0)
		var tween := mark.create_tween()
		tween.tween_method(func(value: float) -> void:
			CombatVfx.set_param(mark, &"progress", value)
			mark.global_position = player.global_position * Vector3(1, 0, 1) + Vector3(0, 0.08, 0), 0.0, 1.0, MIRROR_TIME)
		await _until(func() -> bool: return _mirrored or _mirror_left <= 0.0)
		mark.queue_free()
		var beam := Fx.make_beam(Color(0.6, 1.0, 0.85))
		add_child(beam)
		var from := _viy.face_parts.gaze_origin()
		var to := player.global_position + Vector3.UP * 1.2
		beam.global_position = from
		beam.look_at(to, Vector3.UP, true)
		Fx.set_beam(beam, from.distance_to(to), 1.2, 1.0)
		if _mirrored:
			done += 1
			AudioManager.play(&"ab_holy", -1.0, 4.0)
			Fx.puff(self, to, Color(1.0, 0.95, 0.7), 2.4, 1.4)
			Fx.puff(self, from, Color(1.0, 0.95, 0.7), 4.0, 2.0)
			rig.shake(0.4)
			_goal("Відбито! Ще раз")
		else:
			player.take_damage(player.max_hp * 0.28)
			_goal("Підстав Дзеркало саме тоді, коли кнопка засяє")
		await _pause_for(0.7)
		beam.queue_free()
		await _pause_for(1.3)
	_mirror_left = -1.0
	_action.visible = false
	_action.modulate = Color.WHITE
	_bark("fin_reflected")
	_viy.clip("Stomp")
	_viy.resume(2)
	_goal("Здолай Вія")

## Герой натиснув Дзеркало. Зарано — не рахується.
func reflect() -> void:
	if _mirror_left > MIRROR_WINDOW:
		AudioManager.play(&"ui_error")
		_mirror_left = 0.0
		return
	if _mirror_left > 0.0:
		_mirrored = true

## Третє випробування: статуя оживає.
func _trial_shield() -> void:
	_trial_over = false
	_restore_hall()
	_clear_adds()
	cine.begin()
	var centre := player.global_position
	_sviat = _fighter(StoryCast.build("sviat"), StoryFighter.Role.SHIELD, "Святослав")
	_scale_friend(_sviat, 12.0)
	var at := centre + Vector3(-2.0, 0, -1.2)
	_sviat.place(at, _viy.global_position)
	_sviat.active = false
	StoryCast.petrify(_sviat.model)
	cine.shot(at + Vector3(2.0, 1.8, -2.6), at + Vector3.UP * 1.4, at + Vector3(1.2, 1.7, -2.0), at + Vector3.UP * 1.45, 5.0, 40.0)
	await cine.wait(1.0)
	AudioManager.play(&"stone_break", -1.0, 6.0, 0.7)
	cine.shake(0.2, 0.8)
	Fx.puff(self, at + Vector3.UP, Color(0.75, 0.78, 0.76), 3.0, 1.4)
	for mesh: MeshInstance3D in _sviat.model.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = null
	await cine.wait(0.8)
	await cine.say("fin_sviat1")
	_sviat.act("Shield_OneShot", 0.9)
	await cine.say("fin_sviat2")
	cine.end(rig.get_node("SpringArm3D/Camera3D"))
	_sviat.active = true
	_goal("Ставай у золоте коло за колоною!")
	_viy.trial(2)
	while not _trial_over and not _finale_over:
		await cine.ticked
	_restore_hall()
	_bark("f_all")
	rig.shake(0.45)
	AudioManager.play(&"boss_roar", -1.0, 4.0, 0.6)
	_viy.clip("Roar")
	_viy.resume(3)
	_goal("Добий Вія")

# --- 5. повіки ---

func _seal_eyes() -> void:
	if _finale_over:
		return
	_phase = "seal"
	_viy.fighting = false
	_viy.stop_attacks()
	_clear_adds()
	_drop_bearers()
	_viy.clip("Kneel")
	_viy.face_parts.create_tween().tween_property(_viy.face_parts, "lift", 1.0, 0.6)
	rig.shake(0.5)
	AudioManager.play(&"boss_roar", -1.0, 4.0, 0.5)
	_bark("fin_lids")
	_goal("Тримай руну: стуляй йому повіки")
	_boss_panel.visible = false
	_action.text = Loc.t("Тримати руну")
	_action.visible = true
	_seal_bar.visible = true
	_sealing = true
	await _until(func() -> bool: return _seal >= SEAL_TIME or _finale_over)
	_sealing = false
	_holding = false
	_action.visible = false
	_seal_bar.visible = false

func _tick_seal(delta: float) -> void:
	var near := Vector2(player.global_position.x - _viy.global_position.x, player.global_position.z - _viy.global_position.z).length() <= SEAL_REACH
	if _holding and near:
		_seal = minf(_seal + delta, SEAL_TIME)
		_viy.face_parts.lift = lerpf(1.0, 0.35, _seal / SEAL_TIME)
		if randf() < delta * 6.0:
			Fx.puff(self, player.global_position + Vector3.UP * 1.3, Color(0.45, 0.95, 0.8), 0.7, 0.4)
	else:
		_seal = maxf(_seal - delta * 0.35, 0.0)
		if _holding and not near:
			_goal("Підійди ближче до Вія")
	_seal_bar.value = _seal
	_seal_hazard -= delta
	if _seal_hazard > 0.0:
		return
	_seal_hazard = 2.6
	# Вій відбивається: брила туди, де стоїш. Зійдеш — руна ледь ослабне.
	var at := player.global_position * Vector3(1, 0, 1) + Vector3(0, 0.08, 0)
	var mark := CombatVfx.make_telegraph(Color(0.35, 0.95, 0.8, 0.9), 2.1)
	add_child(mark)
	mark.global_position = at
	var tween := mark.create_tween()
	tween.tween_method(func(value: float) -> void: CombatVfx.set_param(mark, &"progress", value), 0.0, 1.0, 1.0)
	tween.tween_callback(func() -> void:
		if Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length() <= 2.1:
			player.take_damage(player.max_hp * 0.14)
			_seal = maxf(_seal - 1.2, 0.0)
		CombatVfx.ground_hit(self, at, 2.1)
		mark.queue_free())

# --- кінцівка ---

func _ending_scene() -> void:
	if _finale_over:
		return
	_phase = "end"
	_end_boss_camera()
	for friend: StoryFighter in _friends():
		friend.active = false
		friend.get_up()
	var throne: Vector3 = _hall.throne
	var center: Vector3 = _hall.center
	var hero_at := center + Vector3(0, 0, 2.0)
	player.global_position = hero_at + Vector3(0, 0.1, 0)
	player.story_face(throne)
	cine.begin()
	cine.shot(throne + Vector3(5.0, 2.0, 12.0), throne + Vector3(0, 5.6, 0), throne + Vector3(2.0, 3.4, 10.0), throne + Vector3(0, 6.2, 0), 4.0, 48.0)
	await cine.say("fin_viy3")
	# Стріла з темряви рве останній ланцюг.
	var from := hero_at + Vector3(9.0, 4.0, 6.0)
	var eyes := _viy.face_parts.gaze_origin()
	var arrow: Node3D = ArrowModels.instance(&"storm")
	if arrow == null:
		arrow = Fx.make_projectile(Color(0.65, 0.45, 1.0), 1.2)
	add_child(arrow)
	arrow.global_position = from
	arrow.look_at(eyes, Vector3.UP)
	arrow.scale = Vector3.ONE * 2.5
	cine.shot(from + Vector3(1.0, 0.6, 2.0), from, eyes + Vector3(3.0, 0.0, 5.0), eyes, 1.3, 50.0)
	AudioManager.play(&"bow_shot", -1.0, 6.0, 0.7)
	var flight := arrow.create_tween()
	flight.tween_property(arrow, "global_position", eyes, 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await cine.wait(1.25)
	arrow.queue_free()
	Fx.puff(self, eyes, Color(0.65, 0.45, 1.0), 4.0, 2.0)
	AudioManager.play(&"ab_chain", -1.0, 8.0, 0.7)
	cine.shake(0.4, 1.0)
	await cine.say("fin_arrow")
	var face := _viy.face_parts.gaze_origin()
	cine.shot(face + Vector3(1.2, -0.4, 5.6), face, face + Vector3(0.3, -0.2, 4.4), face, 5.0, 42.0)
	await cine.say("fin_viy4")
	await _choose()
	match _ending:
		"name":
			await cine.say("fin_name1")
			await cine.say("fin_name2")
		"friends":
			await cine.say("fin_friends")
		_:
			await cine.say("fin_close")
	_viy.face_parts.create_tween().tween_property(_viy.face_parts, "lift", 0.0, 3.0)
	cine.shot(throne + Vector3(0, 3.0, 14.0), throne + Vector3(0, 5.0, 0), throne + Vector3(0, 5.0, 16.0), throne + Vector3(0, 4.0, 0), 5.0, 52.0)
	AudioManager.play(&"stone_break", -1.0, 6.0, 0.4)
	cine.shake(0.3, 2.0)
	_viy.clip("Sleep", 0.6)
	await cine.wait(2.4)
	await cine.fade(1.0, 2.0, Color.WHITE)

func _choose() -> void:
	_hud_window = (load("res://scripts/story/story_hud.gd") as GDScript).new()
	_hud_window.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_hud_window)
	var options: Array = [["friends", Loc.t("«Я прийшов забрати друзів»"), false], ["close", Loc.t("«Я прийшов закрити тобі очі»"), true]]
	if bool(Story.flags().get("viy_name", false)):
		options.append(["name", Loc.t("«Світозіре. Спи»"), true])
	_hud_window.choose(Loc.t("Повіки падають"), Loc.t("Що ти скажеш йому наостанок?"), options,
		func(id: String) -> void: choose_ending(id))
	while _ending == "":
		await cine.ticked

func choose_ending(id: String) -> void:
	_ending = id

func _leave_won() -> void:
	if _finale_over:
		return
	_finale_over = true
	Story.flags()["ending"] = _ending
	Story.flags()["viy_closed"] = true
	Story.flags()["aftermath"] = true
	QuestBook.report("finale", 1, &"finale")
	# Прокинутись біля статуї: там на героя чекають.
	var spot := StoryWorld.statue_point() + Vector2(1.5, 7.0)
	GameState.town_return_spot = Vector3(spot.x, WorldData.shared().height_at(spot.x, spot.y), spot.y)
	SaveManager.save_game()
	SceneLoader.change_scene(GameState.TOWN_SCENE, "Прихисток")
