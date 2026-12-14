class_name StoryDungeon
extends Node3D

## СЮЖЕТ У ДАНЖІ: зламана печать у перших склепах, ілюзії друзів у бою з
## Грибним Королем, репліки біля боса й уламок печаті після нього.

const SEAL_CELL := Vector2i(16, 22)
const ILLUSION_EVERY := 15.0
const ILLUSION_LIFE := 9.0
## Репліки після боса за номером розділу: [заголовок, підпис].
const AFTER_BOSS := {
	"v01": ["Уламок печаті", "Зламана зсередини. Спогад повернеться в місті"],
	"v02": ["Уламок печаті", "Грибниця всихає — місто прокидається"],
	"v03": ["Крижаний архів", "«Не шукай мене молодою. Л.»"],
	"v04": ["Щит Кістяного Володаря", "Точнісінько як у статуї на площі"],
	"v05": ["Провісник падає", "«Скажи щитоносцю — хай тримає…»"],
	"v06": ["Вогонь Кузні", "Жарина горить і без повітря — коваль чекає"],
	"v07": ["Сховок Скупаря", "Тут лежить твоя стара пряжка. Хтось приносив йому твої речі"],
	"v08": ["Ватажок упав", "Вербичі він не палив — вони зникли самі"],
	"v09": ["Двійник розтанув", "Він знав усе, що пам'ятаєш ти"],
	"v10": ["Крижане дзеркало", "Лада забирає його з-під льоду — і віддає тобі"],
	"v11": ["Королева замовкла", "Болото більше не співає"],
	"v12": ["Ярл заснув", "Уві сні сотникових хлопців стало тихо"],
	"v13": ["Ланцюги загартовані", "Метал гуде, коли ти поруч"],
	"v14": ["Обличчя повернулось", "Він боїться, що ти згадаєш його ім'я"],
	"v15": ["Тіньовий Володар упав", "Каптур сповзає з його голови"],
}
## Розділи з власною поведінкою боса (scripts/story/dungeon_extras.gd).
const EXTRAS := ["v07", "v08", "v09", "v10", "v11", "v12", "v13", "v14", "v15"]
const EXTRAS_SCRIPT := "res://scripts/story/dungeon_extras.gd"

var dungeon: Node
var player: CharacterBody3D
var level := 0
var quest_id := ""

## Ніша в залі боса, де ховається гробар Третяк.
const MYKOLA_CELL := Vector2i(13, 3)
## Модель напряму: посилання на міські класи з данжу вішають фонове завантаження.
const MYKOLA_MODEL := "res://scenes/world/haven/npcs/mykola.scn"
const LETTER := "Якщо читаєш це — ти повернувся.\nЯ знала, що руна тебе не відпустить.\n\nНе вір тому, хто скаже, що печаті зламала Орда.\nНе шукай мене молодою.\n\n— Л."

var _seal: Node3D
var _mykola: Node3D
var _mykola_up := false
var _ui: CanvasLayer
var _extras: Node3D
var _lada_said := false
var _illusions: Array = []
var _illusion_in := 6.0
var _warned := false

func setup(host: Node, level_index: int) -> void:
	dungeon = host
	level = level_index
	player = host.get("player")
	var pending := ""
	for quest: Dictionary in StoryChapters.QUESTS:
		if QuestBook.state_of(String(quest.id)) != "active":
			continue
		var index := QuestBook.current_objective(quest)
		if index < 0:
			continue
		for i in (quest.objectives as Array).size():
			var objective: Dictionary = quest.objectives[i]
			if String(objective.kind) == "boss" and String(objective.get("target", "")) == "lv%d" % level:
				# Бос зараховується лише по черзі: спершу — те, що треба зробити в Прихистку.
				if i == index:
					quest_id = String(quest.id)
				elif i > index:
					pending = String(quest.objectives[index].label)
	if pending != "":
		get_tree().create_timer(2.5, false).timeout.connect(func() -> void:
			dungeon.call("_show_banner", "Сюжет чекає в Прихистку", pending))
	if quest_id == "v01":
		_build_seal()
	if quest_id == "v02":
		player.connect(&"combo_step", _on_swing)
	if EXTRAS.has(quest_id):
		_extras = (load(EXTRAS_SCRIPT) as GDScript).new()
		add_child(_extras)
		_extras.call("setup", self)

func _build_seal() -> void:
	_seal = Node3D.new()
	add_child(_seal)
	_seal.global_position = DungeonBuilder.cell_center(SEAL_CELL) + Vector3(0, DungeonBuilder.FLOOR_TOP + 0.02, 0)
	var disc := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.6, 2.6)
	disc.mesh = plane
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/story/seal.png")
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.emission_enabled = true
	material.emission_texture = material.albedo_texture
	material.emission = Color(0.3, 0.9, 0.75)
	material.emission_energy_multiplier = 0.7
	disc.material_override = material
	_seal.add_child(disc)
	# Каміння, вивернуте назовні.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var stone := StoryDecor.textured("rock", 1.0, Color(0.55, 0.55, 0.62))
	for i in 9:
		var shard := MeshInstance3D.new()
		shard.mesh = StoryDecor.rock_mesh()
		shard.material_override = stone
		var angle := TAU * i / 9.0 + rng.randf() * 0.4
		var away := rng.randf_range(1.0, 1.7)
		shard.position = Vector3(cos(angle) * away, 0.08, sin(angle) * away)
		shard.scale = Vector3.ONE * rng.randf_range(0.14, 0.34)
		shard.rotation = Vector3(rng.randf(), rng.randf() * TAU, rng.randf())
		_seal.add_child(shard)
	var light := OmniLight3D.new()
	light.light_color = Color(0.35, 1.0, 0.8)
	light.light_energy = 1.3
	light.omni_range = 4.0
	light.position.y = 0.8
	_seal.add_child(light)

func _process(delta: float) -> void:
	if _seal != null and not _seal.has_meta(&"seen") and player.global_position.distance_to(_seal.global_position) < 2.8:
		_seal.set_meta(&"seen", true)
		dungeon.call("_show_banner", "Зламана печать", "її проламали зсередини")
		AudioManager.play(&"stone_break", -1.0, -6.0, 0.8)
	if quest_id == "v02":
		_tick_illusions(delta)
	if _mykola != null and not _mykola_up and player.global_position.distance_to(_mykola.global_position) < 4.0:
		_wake_mykola()

# --- ілюзії друзів ---

func _tick_illusions(delta: float) -> void:
	var boss: Variant = dungeon.get("_boss")
	var fighting: bool = boss != null and is_instance_valid(boss) and (boss as Enemy3D).is_alive() and (boss as Enemy3D).is_aggro()
	for i in range(_illusions.size() - 1, -1, -1):
		var entry: Array = _illusions[i]
		entry[1] = float(entry[1]) - delta
		if float(entry[1]) <= 0.0 or not fighting:
			_fade(entry[0])
			_illusions.remove_at(i)
	if not fighting:
		return
	_illusion_in -= delta
	if _illusion_in > 0.0 or not _illusions.is_empty():
		return
	_illusion_in = ILLUSION_EVERY
	var friends := ["sviat", "lada", "severyn"]
	friends.shuffle()
	var around := (boss as Enemy3D).global_position.lerp(player.global_position, 0.6)
	for i in 2:
		var model := StoryCast.build(String(friends[i]))
		add_child(model)
		var angle := randf() * TAU
		model.global_position = Vector3(around.x + cos(angle) * 2.8, player.global_position.y, around.z + sin(angle) * 2.8)
		var to := player.global_position - model.global_position
		model.rotation.y = atan2(to.x, to.z)
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			mesh.transparency = 0.3
		StoryCast.loop(model, "Idle_Talking", randf())
		Fx.puff(self, model.global_position + Vector3.UP, Color(0.7, 0.45, 0.95), 1.6, 0.8)
		_illusions.append([model, ILLUSION_LIFE])
	AudioManager.play(&"ab_dark")
	if not _lada_said:
		_lada_said = true
		dungeon.call("_show_banner", "«Стражу… лишайся. Тут тепло, і нікому не боляче»", "голос Лади")
		return
	if not _warned:
		_warned = true
		dungeon.call("_show_banner", "Це сон, а не друзі", "не бий ілюзії — вони вибухають спорами")

func _fade(model: Node3D) -> void:
	if not is_instance_valid(model):
		return
	Fx.puff(self, model.global_position + Vector3.UP, Color(0.7, 0.45, 0.95), 1.4, 0.6)
	model.queue_free()

## Гробар Третяк сидить у ніші, поки герой не підійде.
func _hide_mykola() -> void:
	_mykola = (load(MYKOLA_MODEL) as PackedScene).instantiate() as Node3D
	add_child(_mykola)
	_mykola.global_position = DungeonBuilder.cell_center(MYKOLA_CELL) + Vector3(0, DungeonBuilder.FLOOR_TOP, 0)
	var to := player.global_position - _mykola.global_position
	_mykola.rotation.y = atan2(to.x, to.z)
	_mykola.add_child(QuestGlow.highlight(2.6))
	_mykola_clip("Crouch_Idle")

func _mykola_clip(clip: String) -> void:
	var players := _mykola.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return
	var anim := players[0] as AnimationPlayer
	for name: String in anim.get_animation_list():
		if name.ends_with(clip):
			anim.get_animation(name).loop_mode = Animation.LOOP_LINEAR
			anim.play(name, 0.4)
			return

func _wake_mykola() -> void:
	_mykola_up = true
	_mykola_clip("Idle_Talking")
	QuestBook.report("find", 1, &"mykola")
	dungeon.call("_show_banner", "Третяк живий!", "«Воно дихає там, унизу. Я відкопав — і мене затягнуло»")
	get_tree().create_timer(4.0, false).timeout.connect(func() -> void:
		if is_instance_valid(self):
			dungeon.call("_show_banner", "«Печать не ламали ззовні»", "«Її відчинили зсередини»"))

## Лист із крижаної брили: лід відтанув — тепер можна читати.
func _show_letter() -> void:
	window()
	AudioManager.play(&"ui_open")
	get_tree().paused = true
	_ui.choose(Loc.t("Лист із крижаної брили"), Loc.t(LETTER), [["ok", Loc.t("Сховати лист"), true]],
		func(_id: String) -> void: get_tree().paused = false)

## Сюжетні вікна в данжі (створюються, коли вперше потрібні).
func window() -> CanvasLayer:
	if _ui == null:
		_ui = (load("res://scripts/story/story_hud.gd") as GDScript).new()
		_ui.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_ui)
	return _ui

## Замах героя поруч з ілюзією — вона лопається спорами.
func _on_swing(_index: int, _total: int) -> void:
	var forward: Vector3 = player.facing_vector()
	for i in range(_illusions.size() - 1, -1, -1):
		var model: Node3D = _illusions[i][0]
		if not is_instance_valid(model):
			continue
		var to := model.global_position - player.global_position
		to.y = 0.0
		if to.length() > 3.0 or forward.dot(to.normalized()) < 0.35:
			continue
		Fx.puff(self, model.global_position + Vector3.UP, Color(0.55, 0.85, 0.35), 3.2, 1.2)
		Fx.wave(self, model.global_position + Vector3.UP * 0.1, 3.0, Color(0.55, 0.85, 0.35), 0.5)
		AudioManager.play(&"ab_nature")
		player.take_damage(player.max_hp * 0.08)
		model.queue_free()
		_illusions.remove_at(i)

# --- після боса ---

func on_boss_died(at: Vector3) -> void:
	for entry: Array in _illusions:
		_fade(entry[0])
	_illusions.clear()
	if _extras != null:
		_extras.call("on_boss_died", at)
	if quest_id == "":
		return
	var words: Array = AFTER_BOSS.get(quest_id, [])
	if words.is_empty():
		return
	if quest_id == "v01":
		_hide_mykola()
	if quest_id == "v03":
		get_tree().create_timer(4.0, false).timeout.connect(_show_letter)
	# Уламок печаті (чи те, що лишив по собі бос) — сяє там, де він упав.
	var shard := Node3D.new()
	add_child(shard)
	shard.global_position = Vector3(at.x, DungeonBuilder.FLOOR_TOP + 1.1, at.z + 1.2)
	var shine := Color(0.45, 0.95, 0.85)
	if quest_id == "v04":
		# Той самий щит, що на статуї: синій, із золотою руною.
		shine = Color(0.95, 0.75, 0.35)
		var shield := (load(StoryCast.SVIAT_SHIELD) as PackedScene).instantiate() as Node3D
		shield.scale = Vector3.ONE * 1.15
		shield.rotation.x = -0.25
		shard.add_child(shield)
	else:
		var gem := SphereMesh.new()
		gem.radius = 0.22
		gem.height = 0.62
		gem.radial_segments = 6
		gem.rings = 2
		var mesh := MeshInstance3D.new()
		mesh.mesh = gem
		var material := StandardMaterial3D.new()
		material.albedo_color = shine
		material.metallic = 0.6
		material.emission_enabled = true
		material.emission = shine
		material.emission_energy_multiplier = 0.9
		mesh.material_override = material
		shard.add_child(mesh)
	var light := OmniLight3D.new()
	light.light_color = shine
	light.light_energy = 1.6
	light.omni_range = 5.0
	shard.add_child(light)
	var tween := shard.create_tween().set_loops()
	tween.tween_property(shard, "rotation:y", TAU, 4.0).from(0.0)
	get_tree().create_timer(2.6, false).timeout.connect(func() -> void:
		if is_instance_valid(self):
			AudioManager.play(&"quest_step")
			dungeon.call("_show_banner", String(words[0]), String(words[1])))
