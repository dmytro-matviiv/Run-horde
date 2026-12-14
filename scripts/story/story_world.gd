class_name StoryWorld
extends Node3D

## МЕХАНІКИ СЮЖЕТУ У ВІДКРИТОМУ СВІТІ (Прихисток і околиці): стеження за
## сновидою, торги за лист, нічна варта зі свічками, облога брами, статуя
## Святослава й спогади. Самі завдання — в StoryChapters і QuestBook, а тут
## лише те, чого не вміє звичайний ланцюг «убий — збери — поговори».

## Жителі, яких зараз сховала сцена (замість них діє актор).
static var hidden := {}

const STALK_TO := Vector2(-84.0, 30.0)
const STALK_SPEED := 1.75
const VIGIL_AT := Vector2(2.0, -102.0)
const VIGIL_TIME := 75.0
const VIGIL_LEVEL := 6
const SIEGE_LEVEL := 7
const GATES := {
	"south": {"title": "Південна брама", "at": Vector2(0.0, 130.0), "out": Vector2(0.0, 1.0)},
	"north": {"title": "Північна брама", "at": Vector2(0.0, -36.0), "out": Vector2(0.0, -1.0)},
	"east": {"title": "Східна брама", "at": Vector2(70.0, 62.0), "out": Vector2(1.0, 0.0)},
	"west": {"title": "Західна брама", "at": Vector2(-70.0, 62.0), "out": Vector2(-1.0, 0.0)},
}
const SIEGE_WAVES := [
	["orc", "orc", "orc", "skeleton", "skeleton"],
	["orc", "orc", "orc_pyro", "skeleton", "skeleton", "bandit"],
	["orc", "orc", "orc_pyro", "orc_pyro", "iron_golem", "bandit", "bandit"],
]
## Механіки Актів II і III: вид цілі -> скрипт. Вантажаться лише коли потрібні.
const MODES := {"judge": "choice", "youth": "choice", "mercy": "choice", "forge": "forge", "heist": "heist",
	"village": "village", "altar": "altar", "echo": "echo", "lead": "lead", "pass": "pass", "cart": "cart", "finale": "portal"}
const MODE_DIR := "res://scripts/story/modes/"
## Виконана механіка ще трохи лишається у світі (щоб сцена не щезала миттю).
const LINGER := 6.0
## Кому герой колись допоміг — той приходить на мур: [завдання, модель жителя, ім'я].
const SIEGE_FRIENDS := [
	["sm_tusks", "smith", "Коваль Ратибор"],
	["f_boars", "farmer", "Фермер Горазд"],
	["s5_boar", "mentor", "Наставниця Горислава"],
	["h_king", "hunter", "Мисливець Лютобор"],
]
const STATUE_SPOT := Vector2(9.0, 33.0)
## Імена на могилах варти: голос читає — мертвий встає саме звідти.
const NAMES := ["Гостомисл Сивий", "Предслава Ткаля", "Судислав Вовк", "Рогніда Зоря", "Жирослав Мельник"]
## Що бурмоче сновида дорогою: [частка шляху, репліка].
const SLEEP_TALK := [[0.2, "c2_talk1"], [0.5, "c2_talk2"], [0.78, "c2_talk3"]]
## Хто що каже, приходячи на мур.
const JOIN_LINES := {"smith": "c5_join_smith", "farmer": "c5_join_farmer", "mentor": "c5_join_mentor", "hunter": "c5_join_hunter"}

var world: Node3D
var player: CharacterBody3D
var streamer: WorldStreamer
var spawner: WorldSpawner
var hud: StoryHud
var cine: Cinematic
var statue: Node3D

var _mode := ""
var _state := {}
var _foes: Array[Enemy3D] = []
var _allies: Array[StoryFighter] = []
var _spots: Array[HavenSpot] = []
var _props: Array[Node3D] = []
var _walker: StoryActor
var _stranger: StoryActor
var _ice: Node3D
var _sleepers: Array[StoryActor] = []
var _barricade: StoryBarricade
var _clock := 0.0
var _scene_running := false
var _task: Node3D
var _task_key := ""
var _runes: Node3D
var _horde: Node3D
var _after: Node3D
var _grave: Node3D
var _living: StoryActor
var _tint: ColorRect

static func statue_point() -> Vector2:
	var nav := WorldNav.shared()
	if nav.is_loaded():
		for ring in [0.0, 2.0, 4.0, 6.0]:
			for i in 12:
				var at: Vector2 = STATUE_SPOT + Vector2.from_angle(TAU * i / 12.0) * ring
				var clear := true
				for offset: Vector2 in [Vector2.ZERO, Vector2(1.4, 0), Vector2(-1.4, 0), Vector2(0, 1.4), Vector2(0, -1.4)]:
					if not nav.is_free_point(at.x + offset.x, at.y + offset.y):
						clear = false
				if clear:
					return at
	return STATUE_SPOT

func setup(open_world: Node3D) -> void:
	world = open_world
	player = open_world.player
	streamer = open_world.streamer
	spawner = open_world.get("_spawner")
	hud = StoryHud.new()
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(hud)
	_build_statue()
	var shade := CanvasLayer.new()
	shade.layer = 0
	add_child(shade)
	_tint = ColorRect.new()
	_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tint.color = Color(0, 0, 0, 0)
	shade.add_child(_tint)
	GameState.quests_changed.connect(on_quests_changed)
	on_quests_changed()

func _exit_tree() -> void:
	hidden.clear()
	if GameState.quests_changed.is_connected(on_quests_changed):
		GameState.quests_changed.disconnect(on_quests_changed)

func _ground(point: Vector2) -> Vector3:
	return Vector3(point.x, streamer.height_at(point.x, point.y), point.y)

# --- статуя ---

func _build_statue() -> void:
	var at := statue_point()
	statue = StoryCast.statue()
	statue.add_child(StoryProps.inscription())
	add_child(statue)
	statue.global_position = _ground(at)
	statue.rotation.y = 0.0
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 2.4, 1.9)
	shape.shape = box
	shape.position.y = 1.2
	body.add_child(shape)
	statue.add_child(body)
	# Після перемоги: постамент порожній, Святослав — живий, поряд могила.
	if bool(Story.flags().get("viy_closed", false)):
		_build_grave()
		if not bool(Story.flags().get("aftermath", false)):
			_free_sviat()

## Святослав стоїть коло свого постаменту.
func _free_sviat() -> void:
	var stone := statue.get_node_or_null(^"Body") as Node3D
	if stone != null:
		stone.visible = false
	if _living != null:
		return
	_living = StoryActor.new()
	_living.setup(StoryCast.build("sviat"), 1.9)
	add_child(_living)
	_living.global_position = _ground(statue_point() + Vector2(2.2, 1.8))
	_living.rotation.y = 0.0
	var label := Label3D.new()
	label.text = Loc.t("Святослав")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 40
	label.outline_size = 12
	label.pixel_size = 0.005
	label.modulate = StoryLines.SPEAKERS.sviat[1]
	label.position.y = 2.35
	_living.add_child(label)

func rebuild_statue() -> void:
	_free_sviat()

func grave_point() -> Vector3:
	return _ground(statue_point() + Vector2(-3.4, 1.4))

## Могила Северина: камінь і тіньова стріла в землі.
func _build_grave() -> void:
	if _grave != null:
		return
	_grave = Node3D.new()
	add_child(_grave)
	_grave.global_position = grave_point()
	var stone := StoryCast.stone_material()
	for part: Array in [[Vector3(0.62, 0.9, 0.18), Vector3(0, 0.45, -0.5)], [Vector3(0.8, 0.14, 1.3), Vector3(0, 0.07, 0.15)]]:
		var node := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = part[0]
		node.mesh = mesh
		node.material_override = stone
		node.position = part[1]
		_grave.add_child(node)
	var arrow: Node3D = ArrowModels.instance(&"storm")
	if arrow != null:
		# Вістрям донизу: модель дивиться в -Z.
		arrow.rotation.x = -PI * 0.5
		arrow.position = Vector3(0.15, 0.55, 0.35)
		arrow.scale = Vector3.ONE * 1.4
		_grave.add_child(arrow)
	var light := OmniLight3D.new()
	light.light_color = Color(0.6, 0.45, 1.0)
	light.light_energy = 1.1
	light.omni_range = 3.0
	light.position = Vector3(0.1, 0.8, 0.4)
	_grave.add_child(light)
	var name_ := Label3D.new()
	name_.text = Loc.t("Северин")
	name_.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_.font_size = 36
	name_.outline_size = 10
	name_.pixel_size = 0.005
	name_.position = Vector3(0, 1.3, -0.5)
	_grave.add_child(name_)

## Точки, які обходить рух по кліку.
func blockers() -> PackedVector2Array:
	var points := PackedVector2Array()
	if statue != null:
		points.append(Vector2(statue.global_position.x, statue.global_position.z))
	return points

# --- стан механік за завданнями ---

func on_quests_changed() -> void:
	if _scene_running:
		return
	if StoryChapters.waiting_for("v02", "stalk"):
		if _mode != "stalk":
			_stop_mode()
			_start_stalk()
	elif _mode == "stalk" and not _state.get("done", false):
		_stop_mode()
	if StoryChapters.waiting_for("v04", "vigil"):
		if _mode != "vigil":
			_stop_mode()
			_prepare_vigil()
	elif _mode == "vigil" and not _state.get("done", false):
		_stop_mode()
	if _mode == "siege" and not StoryChapters.waiting_for("v05", "siege") and not _state.get("done", false):
		_stop_mode()
	_refresh_stranger()
	_sync_task()
	_sync_extras()

# --- механіки актів II і III ---

func _sync_task() -> void:
	var chapter := StoryChapters.current()
	var key := ""
	var kind := ""
	var index := -1
	if not chapter.is_empty() and QuestBook.state_of(String(chapter.id)) == "active":
		index = QuestBook.current_objective(chapter)
		if index >= 0:
			kind = String(chapter.objectives[index].kind)
			if MODES.has(kind):
				key = "%s:%d" % [chapter.id, index]
	if key == _task_key:
		return
	if _task != null and is_instance_valid(_task):
		if _task.busy():
			return
		_retire(_task)
	_task = null
	_task_key = key
	if key == "":
		return
	_task = _new_mode(String(MODES[kind]))
	_task.setup(self, chapter, chapter.objectives[index])

func _new_mode(file: String) -> Node3D:
	var node: Node3D = (load(MODE_DIR + file + ".gd") as GDScript).new()
	add_child(node)
	return node

func _retire(node: Node3D) -> void:
	hud.hide_status()
	node.clear_spots()
	if not node.finished:
		node.queue_free()
		return
	get_tree().create_timer(LINGER, false).timeout.connect(func() -> void:
		if is_instance_valid(node):
			node.queue_free())

## Те, що живе не за поточною ціллю: руни імені та «Орда» після перемоги.
func _sync_extras() -> void:
	var closed := bool(Story.flags().get("viy_closed", false))
	var hunting := QuestBook.state_of("v14") != "" and not closed
	if hunting and _runes == null:
		_runes = _new_mode("runes")
		_runes.setup(self, {}, {})
	elif not hunting and _runes != null:
		_runes.clear_spots()
		_runes.queue_free()
		_runes = null
	if closed and _horde == null:
		_horde = _new_mode("horde")
		_horde.setup(self, {}, {})
	if bool(Story.flags().get("aftermath", false)) and _after == null:
		_after = _new_mode("aftermath")
		_after.setup(self, {}, {})

## Для механік: земля, вільне місце, вороги, жителі, відтінок екрана.
func ground(point: Vector2) -> Vector3:
	return _ground(point)

func free_at(near: Vector2, reach: float = 9.0, room: float = 1.2) -> Vector2:
	var nav := WorldNav.shared()
	if not nav.is_loaded():
		return near
	for ring in int(reach) + 1:
		for i in 16:
			var at := near + Vector2.from_angle(TAU * i / 16.0) * ring
			var clear := nav.is_free_point(at.x, at.y)
			if clear and room > 0.7:
				for turn in 8:
					var edge := at + Vector2.from_angle(TAU * turn / 8.0) * room
					if not nav.is_free_point(edge.x, edge.y):
						clear = false
						break
			if clear:
				return at
	return near

func spawn_foe(id: String, at: Vector3, level: int) -> Enemy3D:
	return spawner.spawn_mob(id, at, level, Vector3.INF, false, {"no_elite": true, "hunting": true})

func hide_npc(id: StringName, hide: bool) -> void:
	if hide:
		hidden[id] = true
	else:
		hidden.erase(id)
	world.call("_refresh_npc_presence")

func tint(color: Color) -> void:
	_tint.color = color

func night(on: bool) -> void:
	tint(Color(0.02, 0.04, 0.18, 0.46) if on else Color(0, 0, 0, 0))

## Незнайомець у каптурі біля Твердислава, поки лот ще на торгах.
func _refresh_stranger() -> void:
	var wanted := StoryChapters.waiting_for("v03", "bid")
	if wanted and _stranger == null:
		var def: Dictionary = world.get("_npc_defs").get(&"auctioneer", {})
		if def.is_empty():
			return
		var at: Vector3 = def.pos
		_stranger = StoryActor.new()
		_stranger.setup(StoryCast.build("severyn", false), 1.85)
		add_child(_stranger)
		_stranger.global_position = _ground(Vector2(at.x + 1.7, at.z + 0.9))
		_stranger.face(_ground(Vector2(at.x, at.z + 3.0)), true)
		var yaw := float(def.get("yaw", 0.0))
		var front := Vector2(sin(yaw), cos(yaw))
		_ice = StoryProps.ice_block()
		add_child(_ice)
		_ice.global_position = _ground(Vector2(at.x, at.z) + front * 1.25 + Vector2(-front.y, front.x) * 0.8)
		_ice.rotation.y = yaw
	elif not wanted and _stranger != null:
		Fx.puff(self, _stranger.global_position + Vector3.UP, Color(0.35, 0.3, 0.5), 1.4, 0.6)
		_stranger.queue_free()
		_stranger = null
		if _ice != null:
			_ice.queue_free()
			_ice = null

func _stop_mode() -> void:
	hud.hide_status()
	for foe: Variant in _foes:
		if is_instance_valid(foe):
			(foe as Node).queue_free()
	_foes.clear()
	for ally: Variant in _allies:
		if is_instance_valid(ally):
			(ally as Node).queue_free()
	_allies.clear()
	for spot: HavenSpot in _spots:
		if is_instance_valid(spot):
			world.call("_on_left", spot)
			spot.queue_free()
	_spots.clear()
	for prop: Node3D in _props:
		if is_instance_valid(prop):
			prop.queue_free()
	_props.clear()
	if _walker != null and is_instance_valid(_walker):
		_walker.queue_free()
	_walker = null
	for sleeper: StoryActor in _sleepers:
		if is_instance_valid(sleeper):
			sleeper.queue_free()
	_sleepers.clear()
	if _barricade != null and is_instance_valid(_barricade):
		_barricade.queue_free()
	_barricade = null
	if not hidden.is_empty():
		hidden.clear()
		world.call("_refresh_npc_presence")
	_mode = ""
	_state = {}

func _spot(id: String, label: String, at: Vector3, radius: float = 2.4) -> HavenSpot:
	var spot := HavenSpot.new()
	spot.id = id
	spot.kind = "story"
	spot.label = label
	spot.radius = radius
	add_child(spot)
	spot.global_position = at
	spot.set_player(player)
	spot.player_near.connect(Callable(world, "_on_near"))
	spot.player_left.connect(Callable(world, "_on_left"))
	_spots.append(spot)
	return spot

func interact(spot: HavenSpot) -> void:
	if spot.id.begins_with("mode:"):
		spot.get_parent().call("interact", spot)
	elif spot.id == "vigil_start":
		_begin_vigil()
	elif spot.id.begins_with("candle:"):
		_relight(int(spot.id.get_slice(":", 1)))

# --- короткі сцени посеред світу ---

func _moment_begin() -> void:
	_ensure_cine()
	_scene_running = true
	var interface: CanvasLayer = world.get("hud")
	if interface != null:
		interface.visible = false
	hud.hide_status()
	_state["was_input"] = player.combat_input_enabled
	player.story_freeze(true)
	cine.begin()

func _moment_end() -> void:
	cine.end(world.get("camera_rig").camera)
	cine.set_fade(0.0)
	player.story_freeze(false)
	player.combat_input_enabled = bool(_state.get("was_input", false))
	var interface: CanvasLayer = world.get("hud")
	if interface != null:
		interface.visible = true
	_scene_running = false

# --- розмови ---

## Особлива розмова замість звичайної. true — уже показано, далі не треба.
func talk(npc: HavenNpc) -> bool:
	if _task != null and is_instance_valid(_task) and not _task.finished and _task.talk(npc):
		return true
	for quest: Dictionary in StoryChapters.QUESTS:
		if QuestBook.state_of(String(quest.id)) != "active":
			continue
		var index := QuestBook.current_objective(quest)
		if index < 0:
			continue
		var objective: Dictionary = quest.objectives[index]
		var kind := String(objective.kind)
		if kind == "talk" and StringName(objective.target) == npc.id and npc.id == &"boy":
			_boy_moment(npc)
			return true
		if kind == "talk" and StringName(objective.target) == npc.id and objective.has("say"):
			_give(objective.get("gift", {}))
			QuestBook.report("talk", 1, npc.id)
			_say(npc, String(objective.say))
			return true
		if kind == "bid" and npc.id == &"auctioneer":
			_offer_bid()
			return true
		if kind == "siege" and npc.id == &"guard" and _mode != "siege":
			_offer_gate()
			return true
	return false

## Дарунки в дорогу (розділ 15).
func _give(gift: Dictionary) -> void:
	if gift.is_empty():
		return
	GameState.add_gold(int(gift.get("gold", 0)))
	if int(gift.get("gems", 0)) > 0:
		GameState.add_gems(int(gift.gems))
	var brews: Dictionary = gift.get("potions", {})
	for potion: String in brews:
		Potions.add(potion, int(brews[potion]))
	AudioManager.play(&"gold")
	toast(Loc.t("Дарунок прийнято"), UiTheme.GOLD)

func _say(npc: HavenNpc, text: String) -> void:
	var dialog: NpcDialog = world.get("_dialog")
	var role: Dictionary = HavenNpc.ROLES.get(npc.id, {})
	world.set("_talking", npc)
	dialog.show_line(String(role.get("name", "")), text, [["close", "Зрозуміло", true]], npc.id, {})
	world.call("_refresh_action")

## Мирко читає напис під статуєю: камера йде за його пальцем.
func _boy_moment(npc: HavenNpc) -> void:
	_moment_begin()
	var boy := npc.global_position
	var base := statue.global_position
	var front := base + Vector3(0, 0.4, 1.0)
	player.story_face(boy)
	cine.shot(boy + Vector3(2.4, 1.7, 2.6), boy + Vector3(0, 0.9, 0), boy + Vector3(1.6, 1.4, 2.0), boy + Vector3(0, 0.9, 0), 5.0, 40.0)
	await cine.say("c4_boy1")
	cine.shot(base + Vector3(0.9, 0.9, 3.6), front, base + Vector3(0.1, 0.7, 2.6), front, 6.0, 36.0)
	await cine.say("c4_boy2")
	cine.shot(base + Vector3(-1.4, 1.2, 4.4), base + Vector3(0, 1.6, 0), base + Vector3(-0.8, 3.0, 3.6), base + Vector3(0, 3.0, 0), 5.0, 40.0)
	await cine.say("c4_boy3")
	_moment_end()
	QuestBook.report("talk", 1, npc.id)
	on_quests_changed()

# --- куди вести стрілку ---

func goal(quest: Dictionary, objective: Dictionary) -> Array:
	var label := String(objective.label)
	if _task != null and is_instance_valid(_task) and not _task.finished and _task_key.begins_with(String(quest.id) + ":"):
		var found: Array = _task.goal(Loc.t(label))
		if not found.is_empty():
			return found
	match String(objective.kind):
		"stalk":
			if _walker != null and is_instance_valid(_walker):
				return [_walker.global_position + Vector3.UP * 3.0, label, null]
		"vigil":
			return [_ground(VIGIL_AT) + Vector3.UP * 3.0, label, null]
		"bid":
			return world.call("_npc_goal", &"auctioneer", label)
		"siege":
			if _mode != "siege":
				return world.call("_npc_goal", &"guard", "Обери браму в вартового Ждана")
			var gate: Dictionary = GATES[_state.gate]
			return [_ground(gate.at) + Vector3.UP * 3.0, Loc.t("Тримай: %s") % Loc.t(String(gate.title)), null]
	return []

# --- торги ---

func _offer_bid() -> void:
	hud.choose(Loc.t("Торги: лист у брилі льоду"),
		Loc.t("Незнайомець у каптурі вже кладе гаманець на прилавок. Лід під брилою тече. Торгуватимешся?"),
		[["bid", Loc.t("Торгуватися за лист"), true], ["later", Loc.t("Не зараз"), false]],
		func(id: String) -> void:
			if id == "bid":
				_run_bid()
			else:
				get_tree().paused = false)
	get_tree().paused = true

func _run_bid() -> void:
	# Навіть із порожнім гаманцем торгуватись можна: бракуюче дописують у борг.
	var wallet := maxi(GameState.gold, 200)
	get_tree().paused = true
	bark("c3_bid_start")
	hud.auction(wallet, func(won: bool, price: int) -> void:
		get_tree().paused = false
		if won:
			GameState.gold -= mini(price, GameState.gold)
			SaveManager.save_game()
			AudioManager.play(&"buy")
			_stranger_moment()
		else:
			toast(Loc.t("Незнайомець забрав лот… але лід тримає. Твердислав виставить його ще раз."), Color(1.0, 0.75, 0.6)))

## Незнайомець програв: прощальні слова — і розсипається чорним димом.
func _stranger_moment() -> void:
	if _stranger == null:
		bark("c3_bid_win")
		QuestBook.report("bid", 1, &"letter")
		return
	_moment_begin()
	var at := _stranger.global_position
	_stranger.face(player.global_position)
	player.story_face(at)
	var side := (player.global_position - at).normalized().cross(Vector3.UP)
	cine.shot(at + side * 2.6 + Vector3(0, 1.9, 1.4), at + Vector3(0, 1.3, 0), at + side * 1.6 + Vector3(0, 1.7, 0.9), at + Vector3(0, 1.5, 0), 4.0, 38.0)
	await cine.say("c3_stranger2")
	AudioManager.play(&"ab_dark")
	for i in 3:
		Fx.puff(self, at + Vector3.UP * (0.4 + i * 0.6), Color(0.2, 0.14, 0.3), 2.0, 0.8)
	_stranger.visible = false
	await cine.wait(0.9)
	cine.shot(_ice.global_position + Vector3(1.6, 1.9, 1.8), _ice.global_position + Vector3(0, 1.0, 0),
		_ice.global_position + Vector3(0.9, 1.6, 1.0), _ice.global_position + Vector3(0, 1.0, 0), 3.0, 34.0)
	await cine.say("c3_bid_win")
	_moment_end()
	QuestBook.report("bid", 1, &"letter")

# --- стеження за сновидою ---

func _start_stalk() -> void:
	var def: Dictionary = world.get("_npc_defs").get(&"merchant", {})
	if def.is_empty():
		return
	var from: Vector3 = def.pos
	var start := _ground(Vector2(from.x, from.z))
	var path := WorldNav.shared().find_path(start, _ground(STALK_TO))
	if path.size() < 2:
		path = PackedVector3Array([start, _ground(STALK_TO)])
	var length := 0.0
	for i in range(1, path.size()):
		length += Vector2(path[i].x - path[i - 1].x, path[i].z - path[i - 1].z).length()
	hidden[&"merchant"] = true
	world.call("_refresh_npc_presence")
	_walker = StoryActor.new()
	_walker.setup(StoryActor.townsman("merchant"), 1.75)
	add_child(_walker)
	_walker.global_position = start
	_mode = "stalk"
	_state = {"path": path, "index": 1, "from": start, "going": false, "far": 0.0, "waiting": false,
		"length": maxf(length, 1.0), "screaming": false, "stuck": 0.0, "last": start, "done": false, "talk": 0}
	_build_sleep_ring()

## Куди сходяться сновиди: грибне коло й ті, хто прийшов туди раніше.
func _build_sleep_ring() -> void:
	var ring := StoryProps.sleep_ring(3.4)
	add_child(ring)
	ring.global_position = _ground(STALK_TO)
	_props.append(ring)
	var looks := ["folk_a", "folk_c", "folk_e"]
	for i in 3:
		var sleeper := StoryActor.new()
		sleeper.setup(StoryActor.townsman(String(looks[i])), 1.75)
		add_child(sleeper)
		var angle := TAU * (i + 0.5) / 3.0
		var at := STALK_TO + Vector2(cos(angle), sin(angle)) * 2.3
		sleeper.global_position = _ground(at)
		sleeper.face(_ground(STALK_TO), true)
		# Сплять стоячи: ледь нахилені вперед і ледь погойдуються.
		sleeper.model.rotation.x = 0.1
		var sway := sleeper.create_tween().set_loops()
		sway.tween_property(sleeper.model, "rotation:z", 0.05, 1.6 + 0.2 * i).set_trans(Tween.TRANS_SINE)
		sway.tween_property(sleeper.model, "rotation:z", -0.05, 1.6 + 0.2 * i).set_trans(Tween.TRANS_SINE)
		_sleepers.append(sleeper)

func _tick_stalk(delta: float) -> void:
	if _walker == null or not is_instance_valid(_walker):
		return
	var at := _walker.global_position
	_walker.global_position.y = streamer.height_at(at.x, at.z)
	if _state.done:
		return
	var distance := Vector2(at.x - player.global_position.x, at.z - player.global_position.z).length()
	if not _state.going:
		if distance < 17.0 and distance > 5.0:
			_state.going = true
			bark("c2_start")
			_next_step()
		elif distance < 40.0:
			hud.status(Loc.t("Милава вирушає, щойно підійдеш"), Color(0.8, 0.9, 1.0))
		else:
			hud.hide_status()
		return
	if _state.screaming:
		_foes = _foes.filter(func(foe: Variant) -> bool: return is_instance_valid(foe) and (foe as Enemy3D).is_alive())
		if _foes.is_empty():
			_state.screaming = false
			_next_step()
		else:
			hud.status(Loc.t("Милава застигла. Прожени тих, хто прийшов на крик!"), Color(1.0, 0.6, 0.45))
		return
	if _state.waiting:
		if distance > 7.5:
			_state.waiting = false
			_next_step()
		else:
			hud.status(Loc.t("Вона здригнулась — відійди!"), Color(1.0, 0.6, 0.45))
		return
	if distance < 4.6:
		_walker.stop()
		_walker.play("Idle")
		if world.call("is_safe"):
			_state.waiting = true
			AudioManager.play_at(&"voice_human_hurt", at, -4.0, 1.25)
		else:
			_scream()
		return
	if distance > 24.0:
		_state.far += delta
		if _state.far > 6.0:
			bark("c2_lost")
			_walker.stop()
			_walker.global_position = _state.from
			_walker.play("Idle")
			_state.index = 1
			_state.going = false
			_state.far = 0.0
			return
	else:
		_state.far = 0.0
	# Застрягла на розі — переставляємо на наступну точку.
	_state.stuck += delta
	if _state.stuck > 2.5:
		if at.distance_to(_state.last) < 0.6 and _walker.is_walking():
			var path: PackedVector3Array = _state.path
			var skip: Vector3 = path[mini(_state.index, path.size() - 1)]
			_walker.global_position = _ground(Vector2(skip.x, skip.z))
		_state.stuck = 0.0
		_state.last = at
	if not _walker.is_walking():
		_state.index += 1
		_next_step()
	var walked := 0.0
	var path_now: PackedVector3Array = _state.path
	for i in range(1, mini(int(_state.index), path_now.size())):
		walked += Vector2(path_now[i].x - path_now[i - 1].x, path_now[i].z - path_now[i - 1].z).length()
	var progress := walked / float(_state.length)
	if int(_state.talk) < SLEEP_TALK.size() and progress >= float(SLEEP_TALK[_state.talk][0]):
		bark(String(SLEEP_TALK[_state.talk][1]))
		_state.talk += 1
	if distance < 7.0:
		hud.status(Loc.t("Занадто близько!"), Color(1.0, 0.55, 0.4), progress)
	elif distance > 18.0:
		hud.status(Loc.t("Вона губиться в тумані — ближче!"), Color(1.0, 0.8, 0.4), progress)
	else:
		hud.status(Loc.t("Тримаєш відстань"), Color(0.65, 1.0, 0.65), progress)

func _next_step() -> void:
	var path: PackedVector3Array = _state.path
	if int(_state.index) >= path.size():
		_finish_stalk()
		return
	var point: Vector3 = path[_state.index]
	_walker.walk_to(point, STALK_SPEED, "Walk")

func _scream() -> void:
	_state.screaming = true
	bark("c2_scream")
	AudioManager.play_at(&"voice_human_die", _walker.global_position, 2.0, 1.3)
	Fx.wave(self, _walker.global_position + Vector3.UP * 0.1, 7.0, Color(0.6, 0.35, 0.9), 0.7)
	_foes.clear()
	for i in 3:
		var angle := TAU * i / 3.0 + randf()
		var at := _walker.global_position + Vector3(cos(angle), 0.0, sin(angle)) * 7.0
		_foe("mushling" if i == 0 else "shroomer", at, 4)

## Дійшла: грибне коло, сновиди, пробудження.
func _finish_stalk() -> void:
	_state.done = true
	_walker.stop()
	_walker.global_position = _ground(STALK_TO)
	hud.hide_status()
	_moment_begin()
	var centre := _ground(STALK_TO)
	player.global_position = _ground(STALK_TO + Vector2(7.5, 3.0)) + Vector3.UP * 0.1
	player.story_face(centre)
	_walker.face(centre + Vector3(2.0, 0, 3.0))
	cine.shot(centre + Vector3(7.5, 4.6, 7.0), centre + Vector3(0, 0.8, 0), centre + Vector3(4.6, 2.8, 4.4), centre + Vector3(0, 1.0, 0), 7.0, 46.0)
	await cine.say("c2_ring")
	cine.shot(centre + Vector3(1.6, 1.9, 2.4), centre + Vector3(0, 1.45, 0), centre + Vector3(1.0, 1.8, 1.7), centre + Vector3(0, 1.5, 0), 5.0, 36.0)
	await cine.say("c2_end")
	AudioManager.play(&"ab_nature")
	Fx.wave(self, centre + Vector3.UP * 0.1, 5.0, Color(0.6, 0.35, 0.9), 0.8)
	_walker.fall_down()
	await cine.wait(2.2)
	cine.shot(centre + Vector3(2.2, 1.3, 1.6), centre + Vector3(0, 0.5, 0), centre + Vector3(1.7, 1.5, 1.2), centre + Vector3(0, 1.2, 0), 4.0, 40.0)
	_walker.get_up()
	await cine.wait(0.8)
	await cine.say("c2_wake")
	for sleeper: StoryActor in _sleepers:
		sleeper.model.rotation.x = 0.0
		Fx.puff(self, sleeper.global_position + Vector3.UP * 1.5, Color(0.75, 1.0, 0.6), 0.8, 0.6)
	await cine.wait(1.2)
	_moment_end()
	QuestBook.report("stalk", 1, &"olesia")
	get_tree().create_timer(6.0, false).timeout.connect(func() -> void:
		if _mode == "stalk" and _state.get("done", false):
			_stop_mode())

# --- нічна варта ---

func _prepare_vigil() -> void:
	_mode = "vigil"
	_state = {"running": false, "time": 0.0, "out_in": 9.0, "wave_in": 6.0, "wave": 0, "lit": [true, true, true, true, true],
		"lights": [], "near": [0.0, 0.0, 0.0, 0.0, 0.0], "done": false, "warned": false}
	var scene: PackedScene = load("res://assets/models/graveyard/candles.glb")
	for i in 5:
		var angle := TAU * i / 5.0 - PI * 0.5
		var at := _ground(VIGIL_AT + Vector2(cos(angle), sin(angle)) * 6.0)
		var holder := Node3D.new()
		add_child(holder)
		holder.global_position = at
		var candle := scene.instantiate() as Node3D
		candle.scale = Vector3.ONE * 0.75
		holder.add_child(candle)
		var flame := Node3D.new()
		holder.add_child(flame)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.68, 0.3)
		light.light_energy = 1.8
		light.omni_range = 4.5
		light.position.y = 1.0
		flame.add_child(light)
		var glow := Sprite3D.new()
		glow.texture = load("res://assets/textures/story/glow_spot.png")
		glow.modulate = Color(1.0, 0.66, 0.25, 0.9)
		glow.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		glow.pixel_size = 0.006
		glow.position.y = 0.85
		flame.add_child(glow)
		var name_tag := Label3D.new()
		name_tag.text = NAMES[i]
		name_tag.font_size = 44
		name_tag.pixel_size = 0.0045
		name_tag.outline_size = 10
		name_tag.modulate = Color(0.95, 0.85, 0.6)
		name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		name_tag.position.y = 1.45
		name_tag.visibility_range_end = 26.0
		holder.add_child(name_tag)
		_props.append(holder)
		(_state.lights as Array).append(flame)
	_spot("vigil_start", "Почати нічну варту", _ground(VIGIL_AT), 3.2)
	_props.append(QuestGlow.highlight(2.2))
	add_child(_props[-1])
	_props[-1].global_position = _ground(VIGIL_AT)

func _begin_vigil() -> void:
	for spot: HavenSpot in _spots:
		world.call("_on_left", spot)
		spot.queue_free()
	_spots.clear()
	if _props.size() > 5:
		(_props.pop_back() as Node3D).queue_free()
	_state.running = true
	_state.time = 0.0
	for i in 5:
		var at: Vector3 = _props[i].global_position
		var spot := _spot("candle:%d" % i, "Запалити свічку", at, 2.2)
		spot.enabled = false
	bark("c4_vigil")
	AudioManager.play(&"ignite")

func _set_candle(index: int, lit: bool) -> void:
	_state.lit[index] = lit
	(_state.lights[index] as Node3D).visible = lit
	if index < _spots.size():
		_spots[index].enabled = not lit

func _relight(index: int) -> void:
	if _mode != "vigil" or not _state.running or _state.lit[index]:
		return
	_set_candle(index, true)
	_state.near[index] = 0.0
	player.play_work(_props[index].global_position)
	AudioManager.play(&"ignite")
	Fx.puff(self, _props[index].global_position + Vector3.UP * 0.8, Color(1.0, 0.65, 0.25), 0.8, 0.3)

func _blow_out(index: int) -> void:
	if not _state.lit[index]:
		return
	_set_candle(index, false)
	AudioManager.play_at(&"ab_dark", _props[index].global_position, -4.0)
	Fx.puff(self, _props[index].global_position + Vector3.UP * 0.9, Color(0.4, 0.4, 0.5), 0.9, 0.7)
	if not _state.warned:
		_state.warned = true
		bark("c4_out")

func _tick_vigil(delta: float) -> void:
	if not _state.running:
		return
	_state.time += delta
	_state.out_in -= delta
	_state.wave_in -= delta
	_foes = _foes.filter(func(foe: Variant) -> bool: return is_instance_valid(foe) and (foe as Enemy3D).is_alive())
	var lit := 0
	var lit_list: Array = []
	for i in 5:
		if _state.lit[i]:
			# Мертвий поруч задмухує свічку — не підпускай.
			var close := false
			for foe: Enemy3D in _foes:
				if foe.global_position.distance_to(_props[i].global_position) < 1.8:
					close = true
					break
			_state.near[i] = float(_state.near[i]) + delta if close else 0.0
			if float(_state.near[i]) > 2.2:
				_blow_out(i)
		if _state.lit[i]:
			lit += 1
			lit_list.append(i)
	if _state.out_in <= 0.0 and not lit_list.is_empty():
		_state.out_in = randf_range(7.0, 10.0)
		_blow_out(lit_list.pick_random())
		lit -= 1
	if _state.wave_in <= 0.0 and _foes.size() < 6 and float(_state.time) < VIGIL_TIME - 8.0 and not _state.has("rising"):
		_state.wave_in = 15.0
		_state.wave += 1
		# Голос читає ім'я — за мить із цієї могили встають.
		var grave: int = lit_list.pick_random() if not lit_list.is_empty() else randi() % 5
		_state["rising"] = [grave, 1.9]
		bark("c4_name%d" % (grave + 1))
		AudioManager.play_at(&"ab_earth", _props[grave].global_position, 2.0)
		Fx.wave(self, _props[grave].global_position + Vector3.UP * 0.1, 3.4, Color(0.45, 0.95, 0.75), 1.2)
	if _state.has("rising"):
		var rising: Array = _state.rising
		rising[1] = float(rising[1]) - delta
		if float(rising[1]) <= 0.0:
			_state.erase("rising")
			var holder: Node3D = _props[int(rising[0])]
			var outward := holder.global_position - _ground(VIGIL_AT)
			outward.y = 0.0
			outward = outward.normalized()
			var count := 2 if int(_state.wave) < 3 else 3
			for i in count:
				var spread := outward.rotated(Vector3.UP, (i - (count - 1) * 0.5) * 0.7)
				var at := holder.global_position + spread * 3.6
				var foe := _foe("ghost" if i == 2 else "skeleton", at, VIGIL_LEVEL)
				if foe != null:
					Fx.puff(self, at + Vector3.UP * 0.4, Color(0.4, 0.7, 0.6), 1.6, 1.0)
	if lit <= 0:
		bark("c4_fail")
		_stop_mode()
		_prepare_vigil()
		return
	hud.status(Loc.t("Нічна варта: %d с · свічок горить %d з 5") % [ceili(VIGIL_TIME - float(_state.time)), lit],
		Color(1.0, 0.85, 0.55) if lit > 2 else Color(1.0, 0.55, 0.4), float(_state.time) / VIGIL_TIME)
	if float(_state.time) >= VIGIL_TIME:
		_state.done = true
		_state.running = false
		for i in 5:
			_set_candle(i, true)
			_spots[i].enabled = false
		for foe: Enemy3D in _foes:
			Fx.puff(self, foe.global_position + Vector3.UP, Color(0.6, 0.85, 0.75), 1.8, 1.2)
			foe.queue_free()
		_foes.clear()
		hud.hide_status()
		bark("c4_done")
		AudioManager.play(&"quest_step")
		QuestBook.report("vigil", 1, &"vigil")

# --- облога ---

func _offer_gate() -> void:
	var options: Array = []
	for id: String in GATES:
		options.append([id, Loc.t(String(GATES[id].title)), false])
	options.append(["later", Loc.t("Не зараз"), false])
	var helpers := _helpers()
	var text := Loc.t("Яку браму тримаєш сам?")
	if not helpers.is_empty():
		var names := PackedStringArray()
		for helper: Array in helpers:
			names.append(Loc.t(String(helper[2])))
		text += "\n" + Loc.t("Прийдуть на поміч: %s.") % ", ".join(names)
	hud.choose(Loc.t("Облога Прихистку"), text, options, func(id: String) -> void:
		get_tree().paused = false
		if id != "later":
			_choose_gate(id))
	get_tree().paused = true

func _helpers() -> Array:
	var result: Array = []
	for friend: Array in SIEGE_FRIENDS:
		if QuestBook.state_of(String(friend[0])) == "done":
			result.append(friend)
	return result.slice(0, 3)

func _choose_gate(id: String) -> void:
	_stop_mode()
	_mode = "siege"
	_state = {"gate": id, "wave": -1, "pause": 0.0, "far": 0.0, "assign": 0.0, "done": false, "started": false}
	toast(Loc.t("Біжи: %s. Орда вже близько!") % Loc.t(String(GATES[id].title)), Color(1.0, 0.7, 0.5))
	AudioManager.play(&"ab_horn")
	world.set("_guide_wait", 0.0)

func _start_siege() -> void:
	_state.started = true
	bark("c5_hold")
	AudioManager.play(&"ab_horn")
	var gate: Dictionary = GATES[_state.gate]
	var out: Vector2 = gate.out
	var side := Vector2(-out.y, out.x)
	_barricade = StoryBarricade.new()
	add_child(_barricade)
	_barricade.setup(1.0, out)
	_barricade.global_position = _ground(gate.at + out * 1.2)
	_barricade.broken.connect(func() -> void:
		if _mode == "siege" and not _state.get("done", false):
			bark("c5_broken")
			_state.done = true
			get_tree().create_timer(2.5, false).timeout.connect(func() -> void:
				if _mode == "siege":
					_fail_siege(false)))
	var crew: Array = [["guard_a", ""], ["guard_b", ""]]
	for helper: Array in _helpers():
		crew.append([helper[1], helper[2]])
	var delay := 3.0
	for helper: Array in _helpers():
		var line := String(JOIN_LINES.get(helper[1], ""))
		get_tree().create_timer(delay, false).timeout.connect(func() -> void:
			if _mode == "siege" and line != "":
				bark(line))
		delay += 3.2
	for i in crew.size():
		var fighter := StoryFighter.new()
		fighter.role = StoryFighter.Role.SOLDIER
		fighter.mortal = false
		fighter.max_hp = 160.0
		fighter.hp = 160.0
		fighter.damage = 9.0
		fighter.setup(StoryActor.townsman(String(crew[i][0])), 1.85)
		add_child(fighter)
		var offset := side * (float(i) - (crew.size() - 1) * 0.5) * 2.2 - out * (0.6 + (i % 2) * 1.4)
		var at: Vector2 = gate.at + offset
		fighter.global_position = _ground(at)
		fighter.leader = player
		fighter.post = Vector3(offset.x, 0.0, offset.y)
		fighter.active = true
		_allies.append(fighter)
	_state.pause = 2.5

func _tick_siege(delta: float) -> void:
	if _state.done:
		return
	var gate: Dictionary = GATES[_state.gate]
	var centre := _ground(gate.at)
	var distance := Vector2(player.global_position.x - centre.x, player.global_position.z - centre.z).length()
	for ally: StoryFighter in _allies:
		ally.global_position.y = streamer.height_at(ally.global_position.x, ally.global_position.z)
	if not _state.started:
		if distance < 16.0:
			_start_siege()
		else:
			hud.status(Loc.t("До брами: %d м") % int(distance), Color(1.0, 0.8, 0.55))
		return
	if distance > 40.0:
		_state.far += delta
		hud.status(Loc.t("Повертайся до брами!"), Color(1.0, 0.5, 0.4))
		if _state.far > 10.0:
			_fail_siege()
		return
	_state.far = 0.0
	_foes = _foes.filter(func(foe: Variant) -> bool: return is_instance_valid(foe) and (foe as Enemy3D).is_alive())
	_state.assign -= delta
	if _state.assign <= 0.0:
		_state.assign = 0.8
		_assign_targets()
	if _foes.is_empty():
		_state.pause -= delta
		if _state.pause <= 0.0:
			_state.wave += 1
			if int(_state.wave) >= SIEGE_WAVES.size():
				_win_siege()
				return
			_state.pause = 5.0
			if int(_state.wave) > 0:
				bark("c5_wave")
			else:
				bark("c5_barricade")
			_spawn_wave(int(_state.wave))
	var wall := _barricade.ratio() if _barricade != null else 0.0
	hud.status(Loc.t("Барикада %d%% · хвиля %d з %d · ворогів: %d") % [ceili(wall * 100.0), mini(int(_state.wave) + 1, 3), 3, _foes.size()],
		Color(1.0, 0.82, 0.55) if wall > 0.4 else Color(1.0, 0.55, 0.4), wall)

func _spawn_wave(index: int) -> void:
	var gate: Dictionary = GATES[_state.gate]
	var out: Vector2 = gate.out
	var side := Vector2(-out.y, out.x)
	var wave: Array = SIEGE_WAVES[index]
	for i in wave.size():
		var at: Vector2 = gate.at + out * randf_range(13.0, 19.0) + side * randf_range(-8.0, 8.0)
		var foe := _foe(String(wave[i]), _ground(at), SIEGE_LEVEL)
		if foe != null:
			foe.hunting = true
			# Міцність барикади — від сили орди: приблизно шістдесят ударів.
			if _barricade != null and _barricade.max_hp <= 1.0:
				_barricade.max_hp = foe.damage * 60.0
				_barricade.hp = _barricade.max_hp

## Частина орди лізе на захисників, решта — на героя.
func _assign_targets() -> void:
	var friends: Array = _allies.filter(func(ally: StoryFighter) -> bool: return ally.is_targetable())
	for i in _foes.size():
		var foe := _foes[i]
		var target: Node3D = player
		# Кожен третій ламає барикаду, решта лізе на людей.
		if i % 3 == 0 and _barricade != null and _barricade.is_targetable():
			foe.retarget(_barricade)
			continue
		if i % 2 != 0 and not friends.is_empty():
			var best := INF
			for ally: StoryFighter in friends:
				var gap := foe.global_position.distance_squared_to(ally.global_position)
				if gap < best:
					best = gap
					target = ally
		foe.retarget(target)

func _win_siege() -> void:
	_state.done = true
	hud.hide_status()
	bark("c5_done")
	AudioManager.play(&"quest_complete")
	for ally: StoryFighter in _allies:
		ally.active = false
		ally.act("Sword_Regular_B")
	QuestBook.report("siege", 1, &"siege")
	get_tree().create_timer(7.0, false).timeout.connect(func() -> void:
		if _mode == "siege" and _state.get("done", false):
			_stop_mode())

func _fail_siege(say_fail: bool = true) -> void:
	if say_fail:
		bark("c5_fail")
	_stop_mode()
	world.set("_guide_wait", 0.0)

func _foe(id: String, at: Vector3, level: int) -> Enemy3D:
	var foe := spawner.spawn_mob(id, at, level, Vector3.INF, false, {"no_elite": true, "hunting": true})
	if foe != null:
		_foes.append(foe)
	return foe

## Герой загинув — механіка починається спочатку.
func on_player_died() -> void:
	if _task != null and is_instance_valid(_task):
		_task.died()
	if _horde != null and is_instance_valid(_horde):
		_horde.died()
	match _mode:
		"vigil":
			if _state.get("running", false):
				_stop_mode()
				_prepare_vigil()
		"siege":
			_fail_siege()
		"stalk":
			_stop_mode()
			on_quests_changed()

# --- репліки й написи ---

## Репліка біля сліду; після лопати з-під землі озивається стукіт.
func clue(line: String) -> void:
	bark(line)
	if line != "c1_shovel":
		return
	var at := player.global_position
	get_tree().create_timer(4.0, false).timeout.connect(func() -> void:
		for i in 3:
			AudioManager.play(&"stone_break", -1.0, -10.0, 0.55)
			Fx.puff(self, at + Vector3(randf_range(-1.2, 1.2), 0.1, randf_range(-1.2, 1.2)), Color(0.35, 0.27, 0.18), 1.3, 0.3)
			player.shake_camera(0.12)
			await get_tree().create_timer(0.55, false).timeout
		bark("c1_knock"))

func bark(line: String) -> void:
	_ensure_cine()
	if not cine.active:
		cine.bark(line)

func toast(text: String, color: Color = Color(1, 0.92, 0.7)) -> void:
	world.call("_show_toast", text, color)

func _ensure_cine() -> void:
	if cine == null:
		cine = Cinematic.new()
		add_child(cine)
		cine.setup(self)
		cine.female = Story.female()

func _process(delta: float) -> void:
	_clock += delta
	if _scene_running or player == null:
		return
	match _mode:
		"stalk":
			_tick_stalk(delta)
		"vigil":
			_tick_vigil(delta)
		"siege":
			_tick_siege(delta)

# --- після здачі розділу ---

## Спогад (а після п'ятого — спершу статуя).
func after_claim(quest: Dictionary) -> void:
	var memory := String(quest.get("memory", ""))
	if memory == "":
		return
	var dialog: NpcDialog = world.get("_dialog")
	dialog.visible = false
	_scene_running = true
	if String(quest.id) == "v05":
		await _statue_scene()
	var scene := MemoryScene.play(world, memory)
	await scene.finished
	if String(quest.id) == "v05":
		_ensure_cine()
		cine.title("Акт I завершено", "Ім'я на камені чекає", 2.6)
		toast(Loc.t("Спогади можна переглянути знову — в журналі завдань"))
	_scene_running = false
	on_quests_changed()

func _statue_scene() -> void:
	_ensure_cine()
	var at := statue.global_position
	var interface: CanvasLayer = world.get("hud")
	if interface != null:
		interface.visible = false
	var was_input: bool = player.combat_input_enabled
	player.story_freeze(true)
	cine.begin()
	cine.shot(at + Vector3(4.5, 2.6, 6.0), at + Vector3(0, 1.6, 0), at + Vector3(2.0, 2.4, 3.6), at + Vector3(0, 2.2, 0), 5.0, 44.0)
	await cine.wait(2.4)
	for i in 3:
		cine.shake(0.06 + 0.04 * i, 0.6)
		AudioManager.play(&"stone_break", -1.0, -6.0 + 3.0 * i, 0.8)
		Fx.puff(self, at + Vector3(randf_range(-0.4, 0.4), 2.2 + 0.3 * i, 0.4), Color(0.65, 0.64, 0.68), 1.6, 1.4)
		await cine.wait(0.9)
	for side in [-1.0, 1.0]:
		var eye := Sprite3D.new()
		eye.texture = load("res://assets/textures/story/glow_spot.png")
		eye.modulate = Color(0.45, 1.0, 0.85)
		eye.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		eye.pixel_size = 0.0022
		eye.no_depth_test = true
		statue.add_child(eye)
		eye.position = Vector3(side * 0.08, 0.86 + 1.68 * 1.25, 0.28)
		get_tree().create_timer(6.0, false).timeout.connect(eye.queue_free)
	cine.shot(at + Vector3(1.0, 2.9, 2.4), at + Vector3(0, 2.9, 0), at + Vector3(0.6, 2.9, 1.8), at + Vector3(0, 2.95, 0), 4.0, 36.0)
	await cine.say("c5_statue")
	await cine.fade(1.0, 0.7, Color(0.9, 0.95, 1.0))
	cine.end(world.get("camera_rig").camera)
	cine.set_fade(0.0)
	player.story_freeze(false)
	player.combat_input_enabled = was_input
	if interface != null:
		interface.visible = true
