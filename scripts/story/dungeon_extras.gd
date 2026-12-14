extends Node3D

## СЮЖЕТНІ МОМЕНТИ В ДАНЖАХ (розділи 7–15): у кожного боса своя особливість,
## а не лише більше здоров'я. Вантажиться лише коли триває такий розділ.

const DARK := Color(0.09, 0.05, 0.16, 0.78)

var host: Node3D
var dungeon: Node
var player: CharacterBody3D
var quest_id := ""

var _engaged := false
var _timer := 5.0
var _told := false
var _shade: Node3D
var _shade_back := 0.0
var _lada: StoryFighter
var _closed := false

func setup(story_dungeon: Node3D) -> void:
	host = story_dungeon
	dungeon = story_dungeon.get("dungeon")
	player = story_dungeon.get("player")
	quest_id = story_dungeon.get("quest_id")
	if quest_id == "v09":
		player.connect(&"combo_step", _on_swing)
	elif quest_id == "v10":
		_call_lada()

func _boss() -> Enemy3D:
	var found: Variant = dungeon.get("_boss")
	if found == null or not is_instance_valid(found) or not (found as Enemy3D).is_alive():
		return null
	return found

func _banner(title: String, subtitle: String) -> void:
	dungeon.call("_show_banner", title, subtitle)

func _process(delta: float) -> void:
	if _closed:
		return
	var boss := _boss()
	var fighting := boss != null and boss.is_aggro()
	if fighting and not _engaged:
		_engaged = true
		_on_engaged(boss)
	if quest_id == "v09":
		_tick_shade(delta, boss, fighting)
	elif quest_id == "v10" and _lada != null and boss != null:
		_lada.damage = maxf(boss.max_hp * 0.005, 14.0)
	if not fighting:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	if quest_id == "v07":
		# Скупар б'ється прийомами героя: вихор мечем довкола себе.
		_timer = 8.0
		boss.face_point(player.global_position)
		_strike(boss.global_position, 4.4, 1.15, 0.18, Color(1.0, 0.75, 0.2, 0.9), &"ab_whoosh")
		if not _told:
			_told = true
			_banner("Це ж твій прийом!", "Хтось навчив Скупаря твого вихору — перекотись із кола")
	elif quest_id == "v15":
		# Стріла з темряви: там, де герой стоїть зараз.
		_timer = 6.5
		_strike(player.global_position, 1.8, 0.95, 0.16, Color(0.6, 0.45, 1.0, 0.9), &"bow_shot")
		if not _told:
			_told = true
			_banner("Тятива в темряві", "стріла б'є туди, де ти стоїш — не стій")

## Коло-попередження і удар по тому, хто в ньому лишився.
func _strike(at: Vector3, radius: float, delay: float, part: float, color: Color, sound: StringName) -> void:
	var mark := CombatVfx.make_telegraph(color, radius)
	add_child(mark)
	mark.global_position = Vector3(at.x, DungeonBuilder.FLOOR_TOP + 0.06, at.z)
	var tween := mark.create_tween()
	tween.tween_method(func(value: float) -> void: CombatVfx.set_param(mark, &"progress", value), 0.0, 1.0, delay)
	tween.tween_callback(func() -> void:
		var centre := mark.global_position
		if Vector2(player.global_position.x - centre.x, player.global_position.z - centre.z).length() <= radius:
			player.take_damage(player.max_hp * part)
		Fx.wave(self, centre, radius, color, 0.35)
		AudioManager.play(sound)
		mark.queue_free())

func _on_engaged(boss: Enemy3D) -> void:
	match quest_id:
		"v10":
			_banner("«Тримайся біля мене, юний»", "стара Лада ще вміє")
		"v11":
			_offer_sleep()
		"v12":
			_banner("«Мій правнук мовчить»", "«Добре вчили. Ставай, чужинцю»")
		"v13":
			_banner("Ланцюги в горнилі", "загартує їх лише кров Владики Магми")
		"v14":
			_banner("Він надів твоє обличчя", "«Ти знав моє ім'я»")
			_mirror_face(boss)

# --- розділ 9: тіньовий двійник ---

func _tick_shade(delta: float, boss: Enemy3D, fighting: bool) -> void:
	if not fighting:
		if _shade != null:
			_drop_shade()
		return
	if _shade == null:
		_shade_back -= delta
		if _shade_back <= 0.0:
			_raise_shade(boss)
		return
	var centre := boss.global_position
	var mirror := centre + (centre - player.global_position).limit_length(5.0)
	mirror.y = player.global_position.y
	_shade.global_position = _shade.global_position.lerp(mirror, clampf(delta * 1.6, 0.0, 1.0))
	var to := player.global_position - _shade.global_position
	_shade.rotation.y = atan2(to.x, to.z)
	_timer -= delta
	if _timer <= 0.0:
		_timer = 6.0
		var anim := StoryCast.animator(_shade)
		if anim != null and anim.has_animation("Sword_Regular_A"):
			anim.play("Sword_Regular_A", 0.1)
			anim.queue("Sword_Idle")
		_strike(player.global_position, 2.3, 1.0, 0.13, Color(0.65, 0.3, 1.0, 0.9), &"ab_dark")

func _raise_shade(boss: Enemy3D) -> void:
	_shade = StoryCast.build("warden")
	add_child(_shade)
	var at := boss.global_position + Vector3(2.5, 0.0, 1.5)
	_shade.global_position = Vector3(at.x, player.global_position.y, at.z)
	_paint(_shade, DARK)
	StoryCast.loop(_shade, "Sword_Idle")
	Fx.puff(self, _shade.global_position + Vector3.UP, Color(0.55, 0.3, 0.9), 2.0, 1.0)
	AudioManager.play(&"ab_dark")
	_timer = 3.0
	if not _told:
		_told = true
		_banner("Твій двійник", "повторює тебе — вдар по тіні, і вона розвіється")

func _paint(node: Node3D, color: Color) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = material

func _drop_shade() -> void:
	Fx.puff(self, _shade.global_position + Vector3.UP, Color(0.55, 0.3, 0.9), 2.2, 1.0)
	_shade.queue_free()
	_shade = null
	_shade_back = 9.0

func _on_swing(_index: int, _total: int) -> void:
	if _shade == null:
		return
	var to := _shade.global_position - player.global_position
	to.y = 0.0
	var forward: Vector3 = player.facing_vector()
	if to.length() > 3.2 or forward.dot(to.normalized()) < 0.35:
		return
	AudioManager.play(&"ab_smoke")
	_drop_shade()

# --- розділ 10: стара Лада поруч ---

func _call_lada() -> void:
	_lada = StoryFighter.new()
	_lada.role = StoryFighter.Role.MAGE
	_lada.max_hp = 600.0
	_lada.hp = 600.0
	_lada.damage = 30.0
	_lada.reach = 9.0
	_lada.attack_every = 1.4
	_lada.speed = 4.6
	add_child(_lada)
	_lada.setup(StoryCast.build("old_lada"), 1.8)
	_lada.global_position = player.global_position + Vector3(1.8, 0.0, 0.8)
	_lada.leader = player
	_lada.post = Vector3(2.2, 0.0, 1.6)
	_lada.active = true

# --- розділ 11: спокуса Королеви ---

func _offer_sleep() -> void:
	var window: CanvasLayer = host.call("window")
	get_tree().paused = true
	window.choose(Loc.t("Королева Трясовини"),
		Loc.t("«Навіщо тобі пам'ятати? Там тільки камінь і чужі могили. Забудь — і лишайся. Тут тепло»."),
		[["refuse", Loc.t("«Ні. Я пам'ятаю»"), true], ["stay", Loc.t("«Забути…»"), false]],
		func(id: String) -> void:
			get_tree().paused = false
			if id == "stay":
				_banner("Трясовина тягне вниз", "«Тримайся за мене!» — чийсь голос вириває тебе зі сну")
				player.take_damage(player.max_hp * 0.3)
			else:
				_banner("«Ні. Я пам'ятаю»", "пам'ять гріє дужче за її сон")
				player.current_hp = player.max_hp
				player.health_changed.emit(player.current_hp, player.max_hp))

# --- розділ 14: твоє обличчя ---

func _mirror_face(boss: Enemy3D) -> void:
	var face := StoryCast.build("warden", false)
	add_child(face)
	var at := boss.global_position
	var to := player.global_position - at
	face.global_position = Vector3(at.x, player.global_position.y, at.z) + to.normalized() * 2.2
	face.rotation.y = atan2(to.x, to.z)
	face.scale = Vector3.ONE * 1.6
	_paint(face, Color(0.55, 0.75, 0.9, 0.5))
	StoryCast.loop(face, "Idle")
	get_tree().create_timer(3.5, false).timeout.connect(func() -> void:
		if is_instance_valid(face):
			Fx.puff(self, face.global_position + Vector3.UP, Color(0.55, 0.75, 0.9), 2.4, 1.2)
			face.queue_free())

# --- після боса ---

func on_boss_died(at: Vector3) -> void:
	_closed = true
	if _shade != null:
		_drop_shade()
	if quest_id == "v08":
		get_tree().create_timer(4.2, false).timeout.connect(_judge_chief)
	elif quest_id == "v15":
		_unmask(at)

## Розділ 8: відпустити ватажка чи добити. Не встиг обрати — спитають у місті.
func _judge_chief() -> void:
	var window: CanvasLayer = host.call("window")
	get_tree().paused = true
	window.choose(Loc.t("Ватажок на колінах"),
		Loc.t("«Я тільки брав, що лежало… Вербичі зникли без мене. Відпусти — і я згадаю, хто тобі допоміг»."),
		[["spare", Loc.t("Відпустити"), true], ["kill", Loc.t("Добити"), false]],
		func(id: String) -> void:
			get_tree().paused = false
			Story.flags()["bandit_spared"] = id == "spare"
			QuestBook.report("mercy", 1, &"druid")
			_banner("Відпущений" if id == "spare" else "Добитий",
				"він обіцяв віддячити" if id == "spare" else "ліс мовчить"))

## Розділ 15: каптур спадає — це Северин.
func _unmask(at: Vector3) -> void:
	var friend := StoryActor.new()
	friend.setup(StoryCast.build("severyn", false), 1.85)
	add_child(friend)
	friend.global_position = Vector3(at.x, DungeonBuilder.FLOOR_TOP, at.z - 0.6)
	friend.face(player.global_position, true)
	friend.fall_down()
	get_tree().create_timer(3.6, false).timeout.connect(func() -> void:
		var window: CanvasLayer = host.call("window")
		get_tree().paused = true
		window.choose(Loc.t("Каптур спадає — це Северин"),
			Loc.t("«Тоді, внизу, я пообіцяв йому все, щоб ви вийшли. Ти вийшов. Ціна — я. Сорок років я стріляв у тих, хто йшов до нього… щоб не дійшли й не загинули. Ось остання стріла. Для повік»."),
			[["forgive", Loc.t("«Я пробачаю, Северине»"), true], ["silent", Loc.t("Мовчки взяти стрілу"), false]],
			func(id: String) -> void:
				get_tree().paused = false
				Story.flags()["severyn"] = id
				AudioManager.play(&"quest_step")
				if is_instance_valid(friend):
					Fx.puff(self, friend.global_position + Vector3.UP * 0.6, Color(0.6, 0.5, 1.0), 2.0, 1.6)
					friend.queue_free()
				_banner("Тіньова стріла", "остання стріла Северина — для повік")))
