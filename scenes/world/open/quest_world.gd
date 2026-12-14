extends Node3D
class_name QuestWorld

## ЖИВІ ЧАСТИНИ ЗАВДАНЬ У ВІДКРИТОМУ СВІТІ. Що в даних завдання (QuestData) стосується місця:
##   gather / use — речі у світі, що світяться, поки завдання взяте: підійшов — кнопка дії;
##   reach        — дійти до місця (перевіряється кожні кілька десятих секунди);
##   spawns       — іменні вороги (Іржавий Кабан…), що з'являються, коли герой поруч;
##   escort       — хтось іде за героєм до мети, а по дорозі нападають.
## Цілі виконуються по черзі: речі й вороги наступної цілі з'являються, коли попередню виконано.
## Усе «живе» лише поруч із героєм (SPAWN_R) — далеко нічого не рахується й не малюється.

const NPC_DIR := "res://scenes/world/haven/npcs/"
const SPAWN_R := 75.0
const DESPAWN_R := 105.0
const MOB_R := 85.0
const MOB_RELEASE := 130.0
const TICK := 0.3
const JOIN_R := 4.5
const FOLLOW_GAP := 3.2
const FOLLOW_LOST := 55.0
const TRAIL_STEP := 1.2
const RUN_SPEED := 7.0
const ARRIVE_R := 7.5
const LINE_EVERY := 16.0
## Переможений іменний ворог (Іржавий Кабан…) повертається на своє місце через стільки секунд (7 хв).
const NAMED_RESPAWN := 420.0

## Вид речі -> як вона виглядає. mesh — сітка рослинності (assets/world/veg), scene — модель;
## size — найбільший розмір у метрах (моделі підганяються самі, бо їхні одиниці різні); glow — колір сяйва.
const NODE_KINDS := {
	"herb": {"mesh": "res://assets/world/veg/flower3_l0.res", "size": 0.8, "glow": Color(0.55, 0.85, 1.0)},
	"lily": {"mesh": "res://assets/world/veg/flower4_l0.res", "size": 0.8, "glow": Color(0.5, 0.75, 1.0)},
	"flower": {"mesh": "res://assets/world/veg/flower3_l0.res", "size": 0.7, "glow": Color(1.0, 0.8, 0.9)},
	"mushroom": {"mesh": "res://assets/world/veg/mush_l0.res", "size": 0.7, "glow": Color(0.6, 1.0, 0.7)},
	"ore": {"mesh": "res://assets/world/veg/rock2_l0.res", "size": 0.8, "glow": Color(1.0, 0.8, 0.4)},
	"rune_stone": {"mesh": "res://assets/world/veg/rock3_l0.res", "size": 1.7, "glow": Color(0.4, 0.9, 1.0)},
	"carrot": {"scene": "res://assets/models/haven/props/Carrot.gltf", "size": 0.55, "glow": Color(1.0, 0.7, 0.3)},
	"hay": {"scene": "res://assets/models/village/hay.glb", "size": 1.1, "glow": Color(1.0, 0.9, 0.4)},
	"trough": {"scene": "res://assets/models/haven/props/Bucket_Wooden_1.gltf", "size": 0.8, "glow": Color(0.9, 0.9, 0.5)},
	"trap": {"scene": "res://assets/models/haven/props/Chain_Coil.gltf", "size": 0.8, "glow": Color(1.0, 0.7, 0.4)},
	"chest": {"scene": "res://assets/models/haven/props/Chest_Wood.gltf", "size": 1.0, "glow": Color(1.0, 0.85, 0.4)},
	"horn": {"scene": "res://assets/models/village/bell.glb", "size": 1.3, "glow": Color(1.0, 0.9, 0.5)},
	"totem": {"scene": "res://assets/models/graveyard/post_skull.glb", "size": 2.2, "glow": Color(1.0, 0.35, 0.25)},
	"grave": {"scene": "res://assets/models/graveyard/gravestone.glb", "size": 1.2, "glow": Color(0.8, 0.9, 1.0)},
	"clue_lantern": {"size": 0.7, "glow": Color(1.0, 0.75, 0.35)},
	"clue_tracks": {"size": 1.6, "glow": Color(0.8, 0.85, 1.0)},
	"clue_shovel": {"size": 1.2, "glow": Color(1.0, 0.85, 0.5)},
	"candle": {"scene": "res://assets/models/graveyard/candles.glb", "size": 0.7, "glow": Color(1.0, 0.8, 0.4)},
	"crate": {"scene": "res://assets/models/haven/props/Crate_Wooden.gltf", "size": 1.0, "glow": Color(1.0, 0.55, 0.3)},
	"beacon": {"scene": "res://assets/models/village/bonfire.glb", "size": 1.4, "glow": Color(1.0, 0.6, 0.25)},
	"crypt": {"scene": "res://assets/models/graveyard/coffin.glb", "size": 1.8, "glow": Color(0.7, 0.6, 1.0)},
}

## Місце речі, яку можна взяти/використати: підклас HavenSpot із даними про завдання.
class QuestNode extends HavenSpot:
	var key := ""
	var node_kind := ""
	var quest_id := ""
	var objective_kind := ""
	var target := ""
	## Репліка героя, коли оглянув (сліди сюжету).
	var line := ""

var player: CharacterBody3D
var streamer: WorldStreamer
var spawner: WorldSpawner
## Зв'язок зі сценою: near/left (спот з'явився поруч), toast (напис), npc_position (де стоїть житель).
var hooks: Dictionary = {}

var _nodes := {}          # ключ -> QuestNode
var _taken := {}          # ключ -> true (вже взято в цій грі)
var _mobs := {}           # ключ -> Enemy3D (іменні вороги)
var _shapes := {}         # шлях -> Mesh / PackedScene (кеш)
var _timer := 0.0
var _defs := {}
var _escort: Dictionary = {}

func setup(hero: CharacterBody3D, world_streamer: WorldStreamer, world_spawner: WorldSpawner, scene_hooks: Dictionary) -> void:
	player = hero
	streamer = world_streamer
	spawner = world_spawner
	hooks = scene_hooks
	_defs = WorldNpcs.all()

func _process(delta: float) -> void:
	if player == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = TICK
		_tick_nodes()
		_tick_reach()
		_tick_spawns()
		_tick_escort_state()
	if not _escort.is_empty():
		_update_escort(delta)

# --- допоміжне ---

func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _dist_to(point: Vector2) -> float:
	return Vector2(player.global_position.x - point.x, player.global_position.z - point.y).length()

func _ground(point: Vector2) -> Vector3:
	return Vector3(point.x, streamer.height_at(point.x, point.y), point.y)

func _toast(text: String, color: Color = Color(1.0, 0.93, 0.7)) -> void:
	if hooks.has("toast"):
		(hooks.toast as Callable).call(text, color)

# --- речі у світі: зібрати й використати ---

## Найближча ще не взята річ цієї цілі (для стрілки) або Vector3.INF.
func nearest_node(quest_id: String, index: int, objective: Dictionary) -> Vector3:
	var points: Array = QuestData.node_points(quest_id, index, objective)
	var best := Vector3.INF
	var best_d := INF
	for n in points.size():
		if _taken.has("%s:%d:%d" % [quest_id, index, n]):
			continue
		var d := _dist_to(points[n])
		if d < best_d:
			best_d = d
			best = _ground(points[n])
	return best

func _tick_nodes() -> void:
	var wanted := {}
	for quest: Dictionary in QuestBook.active_quests():
		if QuestBook.state_of(String(quest.id)) != "active":
			continue
		var current := QuestBook.current_objective(quest)
		if current < 0:
			continue
		var objective: Dictionary = quest.objectives[current]
		var kind := String(objective.kind)
		if kind != "gather" and kind != "use":
			continue
		var points: Array = QuestData.node_points(String(quest.id), current, objective)
		for n in points.size():
			var key := "%s:%d:%d" % [quest.id, current, n]
			if _taken.has(key):
				continue
			var point: Vector2 = points[n]
			if _dist_to(point) <= SPAWN_R:
				wanted[key] = {"quest": quest, "objective": objective, "point": point}
	for key: String in _nodes.keys():
		var node: Object = _nodes[key]
		var keep := wanted.has(key) and is_instance_valid(node)
		if keep and _dist_to(Vector2((node as Node3D).global_position.x, (node as Node3D).global_position.z)) > DESPAWN_R:
			keep = false
		if not keep:
			_remove_node(key)
	for key: String in wanted:
		if not _nodes.has(key):
			var entry: Dictionary = wanted[key]
			_make_node(key, entry.quest, entry.objective, entry.point)

func _make_node(key: String, quest: Dictionary, objective: Dictionary, point: Vector2) -> void:
	var node := QuestNode.new()
	node.key = key
	node.id = key
	node.kind = "quest"
	node.quest_id = String(quest.id)
	node.objective_kind = String(objective.kind)
	node.node_kind = String(objective.get("node", objective.get("target", "")))
	node.target = String(objective.get("target", node.node_kind))
	node.label = String(objective.get("verb", "Взяти"))
	node.line = String(objective.get("line", ""))
	node.radius = 2.4
	add_child(node)
	node.global_position = _ground(point)
	node.rotation.y = float(hash(key) % 628) * 0.01
	node.add_child(_visual(node.node_kind))
	# Сліди ведуть від ліхтаря до місця, де копали.
	if node.node_kind == "clue_tracks":
		node.rotation.y = atan2(-5.0, -10.0)
	node.set_player(player)
	if hooks.has("near"):
		node.player_near.connect(hooks.near)
	if hooks.has("left"):
		node.player_left.connect(hooks.left)
	_nodes[key] = node

func _remove_node(key: String) -> void:
	var node: Object = _nodes.get(key)
	_nodes.erase(key)
	if node != null and is_instance_valid(node):
		if hooks.has("left"):
			(hooks.left as Callable).call(node)
		(node as Node).queue_free()

## Звук роботи з річчю завдання: камінь, трава, вогонь, ріг...
func _work_sound(kind: String) -> void:
	var event := &"pickup"
	var gain := 3.0
	match kind:
		"ore", "rune_stone":
			event = &"hit_stone"
		"herb", "lily", "flower", "mushroom", "hay", "carrot":
			event = &"step_grass"
			gain = 8.0
		"chest":
			event = &"chest_open"
		"totem", "crate", "beacon", "candle":
			event = &"fire_burst"
		"horn":
			event = &"ab_horn"
		"grave", "crypt":
			event = &"stone_break"
		"trap":
			event = &"spikes"
		"trough":
			event = &"ab_water"
	AudioManager.play(event, -1.0, gain)

## Гравець натиснув кнопку дії біля речі завдання.
func interact(spot: HavenSpot) -> void:
	var node := spot as QuestNode
	if node == null:
		return
	_taken[node.key] = true
	player.play_work(node.global_position)
	_work_sound(node.node_kind)
	var spec: Dictionary = NODE_KINDS.get(node.node_kind, {})
	var color: Color = spec.get("glow", Color.WHITE)
	var at := node.global_position
	Fx.wave(self, at + Vector3.UP * 0.1, 1.6, color, 0.45)
	Fx.puff(self, at + Vector3.UP * 0.7, color, 0.8, 0.2)
	if node.node_kind in ["totem", "crate", "beacon"]:
		Fx.puff(self, at + Vector3.UP * 1.2, Color(1.0, 0.5, 0.2), 1.6, 0.1)
	var kind := node.objective_kind
	var target := StringName(node.target)
	if node.line != "" and hooks.has("bark"):
		(hooks.bark as Callable).call(node.line)
	_nodes.erase(node.key)
	if hooks.has("left"):
		(hooks.left as Callable).call(node)
	node.queue_free()
	QuestBook.report(kind, 1, target)

## Модель речі: сітка рослинності або модель-реквізит, підігнана за розміром, і золота позначка.
func _visual(kind: String) -> Node3D:
	var holder := Node3D.new()
	var spec: Dictionary = NODE_KINDS.get(kind, {})
	var clue := QuestTrace.clue(kind)
	if clue != null:
		holder.add_child(clue)
		holder.add_child(QuestGlow.highlight(float(spec.get("size", 0.8)) + 0.75))
		return holder
	var model: Node3D = null
	if spec.has("mesh"):
		var mesh: Mesh = _shape(String(spec.mesh)) as Mesh
		if mesh != null:
			var instance := MeshInstance3D.new()
			instance.mesh = mesh
			model = instance
	elif spec.has("scene"):
		var scene: PackedScene = _shape(String(spec.scene)) as PackedScene
		if scene != null:
			model = scene.instantiate() as Node3D
	if model == null:
		# Немає моделі — проста заглушка, щоб річ усе одно можна було знайти.
		var fallback := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.5, 0.5, 0.5)
		fallback.mesh = box
		model = fallback
	holder.add_child(model)
	_fit(model, float(spec.get("size", 0.8)))
	holder.add_child(QuestGlow.highlight(float(spec.get("size", 0.8)) + 0.75))
	return holder

func _shape(path: String) -> Resource:
	if not _shapes.has(path):
		_shapes[path] = load(path) if ResourceLoader.exists(path) else null
	return _shapes[path]

## Підігнати модель до розміру size (найбільший вимір) і поставити основою на землю по центру.
func _fit(model: Node3D, size: float) -> void:
	var boxes: Array = []
	_collect_bounds(model, Transform3D.IDENTITY, boxes, true)
	if boxes.is_empty():
		return
	var box: AABB = boxes[0]
	for i in range(1, boxes.size()):
		box = box.merge(boxes[i])
	var biggest := maxf(box.size.x, maxf(box.size.y, box.size.z))
	if biggest <= 0.0001:
		return
	var k := size / biggest
	model.scale = Vector3.ONE * k
	model.position = Vector3(-(box.position.x + box.size.x * 0.5) * k, -box.position.y * k, -(box.position.z + box.size.z * 0.5) * k)

func _collect_bounds(node: Node, parent_xf: Transform3D, out: Array, is_root: bool = false) -> void:
	var xf := parent_xf
	if node is Node3D:
		xf = parent_xf * (Transform3D.IDENTITY if is_root else (node as Node3D).transform)
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append(xf * (node as MeshInstance3D).get_aabb())
	for child in node.get_children():
		_collect_bounds(child, xf, out)

# --- дійти до місця ---

func _tick_reach() -> void:
	for quest: Dictionary in QuestBook.active_quests():
		if QuestBook.state_of(String(quest.id)) != "active":
			continue
		var current := QuestBook.current_objective(quest)
		if current < 0:
			continue
		var objective: Dictionary = quest.objectives[current]
		if String(objective.kind) != "reach":
			continue
		if _dist_to(objective.at) <= float(objective.get("radius", 8.0)):
			QuestBook.report("reach", 1, StringName(String(objective.get("target", ""))))

# --- іменні вороги ---

## Кому з іменних зараз місце у світі: тим, на кого чекає взяте завдання, і тим, кого вже колись
## перемагали (вони повертаються через 7 хвилин і живуть далі самі, з завданням чи без).
func _named_here() -> Dictionary:
	var needed := {}
	var fallen: Dictionary = GameState.haven.get("named_dead", {})
	var now := Time.get_unix_time_from_system()
	for quest: Dictionary in QuestData.QUESTS:
		for spec: Dictionary in quest.get("spawns", []):
			var id := String(spec.id)
			if fallen.has(id) and now - float(fallen[id]) < NAMED_RESPAWN:
				continue
			var quest_id := String(quest.id)
			if fallen.has(id) or QuestBook.is_done(quest_id) or QuestBook.state_of(quest_id) == "ready" \
					or _awaited(quest, id):
				needed["%s:%s" % [quest_id, id]] = spec
	return needed

## Чи чекає взяте завдання на цього іменного саме зараз.
func _awaited(quest: Dictionary, spec_id: String) -> bool:
	if QuestBook.state_of(String(quest.id)) != "active":
		return false
	var current := QuestBook.current_objective(quest)
	for i in quest.objectives.size():
		var objective: Dictionary = quest.objectives[i]
		if String(objective.kind) == "kill" and (objective.get("targets", []) as Array).has(spec_id) \
				and not QuestBook.objective_done(quest, i) and i <= maxi(current, 0):
			return true
	return false

func _tick_spawns() -> void:
	if spawner == null:
		return
	var needed := _named_here()
	for key: String in needed:
		var spec: Dictionary = needed[key]
		var existing: Object = _mobs.get(key)
		var alive := existing != null and is_instance_valid(existing)
		var distance := _dist_to(spec.at)
		if not alive and distance <= MOB_R:
			_spawn_named(key, spec)
		elif alive and distance > MOB_RELEASE:
			(existing as Node).queue_free()
			_mobs.erase(key)
	for key: String in _mobs.keys():
		if not needed.has(key):
			var mob: Object = _mobs[key]
			if mob != null and is_instance_valid(mob):
				(mob as Node).queue_free()
			_mobs.erase(key)

func _spawn_named(key: String, spec: Dictionary) -> void:
	var definition := WorldMobs.definition(String(spec.mob))
	if definition.is_empty():
		return
	definition["name"] = String(spec.name)
	definition["hp"] = float(definition.get("hp", 30.0)) * float(spec.hp)
	definition["damage"] = float(definition.get("damage", 10.0)) * float(spec.get("dmg", 1.0))
	definition["height"] = float(definition.get("height", 1.2)) * float(spec.scale)
	if spec.tint != Color.WHITE:
		definition["tint"] = spec.tint
	definition["no_elite"] = true
	var at := _ground(QuestData.spawn_point(spec))
	var enemy := spawner.spawn_mob(String(spec.mob), at, int(spec.level), at, false,
		{"definition": definition, "as": String(spec.id), "elite": true, "big_bar": true})
	if enemy != null:
		_mobs[key] = enemy
		enemy.died.connect(_on_named_died.bind(key, String(spec.id)))

## Запам'ятати, коли переможено (і після данжу чи перезапуску гри відлік іде далі).
func _on_named_died(_at: Vector3, _xp: int, key: String, spec_id: String) -> void:
	_mobs.erase(key)   # тіло долежить і зникне само
	var fallen: Dictionary = GameState.haven.get("named_dead", {})
	fallen[spec_id] = Time.get_unix_time_from_system()
	GameState.haven["named_dead"] = fallen
	SaveManager.save_game()

# --- супровід ---

## Що зараз супроводжуємо (за взятим завданням) і чи вже створено супутника.
func _tick_escort_state() -> void:
	var wanted := {}
	for quest: Dictionary in QuestBook.active_quests():
		if QuestBook.state_of(String(quest.id)) != "active":
			continue
		var current := QuestBook.current_objective(quest)
		if current < 0:
			continue
		var objective: Dictionary = quest.objectives[current]
		if String(objective.kind) == "escort":
			wanted = {"quest": quest, "index": current, "objective": objective}
			break
	if wanted.is_empty():
		if not _escort.is_empty():
			_end_escort()
		return
	var key := "%s:%d" % [wanted.quest.id, wanted.index]
	if not _escort.is_empty() and _escort.key != key:
		_end_escort()
	if _escort.is_empty():
		var at: Vector2 = wanted.objective.at
		if _dist_to(at) <= SPAWN_R:
			_begin_escort(key, wanted.quest, wanted.index, wanted.objective)

func _begin_escort(key: String, quest: Dictionary, index: int, objective: Dictionary) -> void:
	var escort_name := String(objective.target)
	var spec: Dictionary = QuestData.ESCORTS.get(escort_name, {})
	if spec.is_empty():
		return
	var start := _ground(objective.at)
	# Житель, що стояв на місці (Звенислава в лігві), переходить у супровід із того ж місця.
	if spec.has("look"):
		var known := Vector3.INF
		if hooks.has("npc_position"):
			known = (hooks.npc_position as Callable).call(spec.look)
		if known == Vector3.INF and _defs.has(spec.look):
			var spot: Vector3 = _defs[spec.look].pos
			known = Vector3(spot.x, streamer.height_at(spot.x, spot.z), spot.z)
		if known != Vector3.INF:
			start = known
	var body: Node3D = null
	var human: HavenNpc = null
	if spec.has("look"):
		var look := WorldNpcs.look_of(spec.look, spec.look)
		var scene := load(NPC_DIR + String(look) + ".scn") as PackedScene
		if scene == null:
			return
		human = HavenNpc.create(spec.look, scene)
		human.controlled = true
		body = human
	else:
		var animal := _shape(String(spec.animal)) as PackedScene
		if animal == null:
			return
		body = animal.instantiate() as Node3D
		var holder := Node3D.new()
		holder.add_child(body)
		body = holder
		_fit_height(body.get_child(0) as Node3D, float(spec.get("height", 1.0)))
	add_child(body)
	body.global_position = start
	if human != null:
		human.set_player(player)
	var goal := Vector3.ZERO
	var to: Variant = spec.to
	if to is Vector2:
		goal = _ground(to)
	else:
		var def: Dictionary = _defs.get(StringName(to), {})
		var p: Vector3 = def.get("pos", start)
		goal = Vector3(p.x, streamer.height_at(p.x, p.z), p.z)
	var animation: AnimationPlayer = null
	var found := body.find_children("*", "AnimationPlayer", true, false)
	if not found.is_empty():
		animation = found[0] as AnimationPlayer
	_escort = {"key": key, "quest": String(quest.id), "name": escort_name, "spec": spec, "body": body, "human": human,
		"anim": animation, "joined": false, "trail": [], "last": Vector3.INF, "goal": goal,
		"total": maxf(_flat(start, goal), 10.0), "waves": {}, "arrived": false, "line_wait": LINE_EVERY,
		"playing": "", "scared": bool(spec.get("scared", false))}
	_escort_clip("Idle" if not bool(_escort.scared) else "Crouch_Idle")

## Куди вести супутника (коли він уже йде за героєм): точка на землі або INF.
func escort_goal() -> Vector3:
	if _escort.is_empty() or not bool(_escort.joined) or bool(_escort.arrived):
		return Vector3.INF
	return _escort.goal

func _end_escort() -> void:
	if _escort.is_empty():
		return
	var body: Object = _escort.get("body")
	if body != null and is_instance_valid(body):
		(body as Node).queue_free()
	_escort = {}

func _fit_height(model: Node3D, height: float) -> void:
	var boxes: Array = []
	_collect_bounds(model, Transform3D.IDENTITY, boxes, true)
	if boxes.is_empty():
		return
	var box: AABB = boxes[0]
	for i in range(1, boxes.size()):
		box = box.merge(boxes[i])
	if box.size.y <= 0.0001:
		return
	var k := height / box.size.y
	model.scale = Vector3.ONE * k
	model.position = Vector3(0, -box.position.y * k, 0)

## Крок супроводу: стоїть, поки герой не підійде; далі йде слідом по його стежці; по дорозі — хвилі ворогів.
func _update_escort(delta: float) -> void:
	var body := _escort.get("body") as Node3D
	if body == null or not is_instance_valid(body):
		_escort = {}
		return
	var hero := player.global_position
	var here := body.global_position
	if not bool(_escort.joined):
		if _flat(hero, here) <= JOIN_R:
			_escort.joined = true
			_escort_clip("Idle")
			_toast(Loc.t("%s іде за тобою") % Loc.t(String(_escort.spec.name)), Color(0.7, 1.0, 0.7))
		return
	if bool(_escort.arrived):
		return
	# Хлібні крихти: слід героя, яким іде супутник (так він не лізе крізь стіни й дерева).
	var trail: Array = _escort.trail
	if _escort.last == Vector3.INF or _flat(hero, _escort.last) >= TRAIL_STEP:
		trail.append(hero)
		_escort.last = hero
		if trail.size() > 80:
			trail.pop_front()
	var path := 0.0
	var from_point := here
	for point: Vector3 in trail:
		path += _flat(from_point, point)
		from_point = point
	path += _flat(from_point, hero)
	var moving := false
	var step_speed := 0.0
	if path > FOLLOW_GAP + 0.5 and path < FOLLOW_LOST:
		var target: Vector3 = trail[0] if not trail.is_empty() else hero
		step_speed = clampf((path - FOLLOW_GAP) * 2.4, 1.6, RUN_SPEED)
		var to := Vector2(target.x - here.x, target.z - here.z)
		var step := step_speed * delta
		if to.length() <= step:
			here.x = target.x
			here.z = target.z
			if not trail.is_empty():
				trail.pop_front()
		else:
			var direction := to.normalized()
			here.x += direction.x * step
			here.z += direction.y * step
			body.rotation.y = lerp_angle(body.rotation.y, atan2(direction.x, direction.y), minf(delta * 8.0, 1.0))
		moving = true
	here.y = streamer.height_at(here.x, here.z)
	body.global_position = here
	_escort_clip(("Jog_Fwd" if step_speed > 4.2 else "Walk") if moving else "Idle")
	# Прибули.
	if _flat(here, _escort.goal) <= ARRIVE_R and _flat(hero, here) <= ARRIVE_R + 4.0:
		_escort.arrived = true
		_escort_clip("Idle")
		_toast(Loc.t("%s у безпеці") % Loc.t(String(_escort.spec.name)), Color(0.7, 1.0, 0.7))
		QuestBook.report("escort", 1, StringName(String(_escort.name)))
		return
	_escort_waves(here)
	_escort.line_wait = float(_escort.line_wait) - delta
	var lines: Array = _escort.spec.get("lines", [])
	if _escort.line_wait <= 0.0 and not lines.is_empty() and moving:
		_escort.line_wait = LINE_EVERY
		_toast("%s: «%s»" % [Loc.t(String(_escort.spec.name)), Loc.t(String(lines[randi() % lines.size()]))], Color(0.85, 0.95, 1.0))

func _escort_clip(clip: String) -> void:
	if _escort.is_empty() or _escort.playing == clip:
		return
	_escort.playing = clip
	var human: HavenNpc = _escort.get("human")
	if human != null and is_instance_valid(human):
		human.play_clip(clip)
		return
	var animation: AnimationPlayer = _escort.get("anim")
	if animation != null and is_instance_valid(animation):
		var wanted := "Gallop" if clip == "Jog_Fwd" else clip
		if animation.has_animation(wanted):
			animation.play(wanted, 0.2)

## Хвилі ворогів по дорозі: коли пройдено задану частку шляху — з'являються поруч із героєм.
func _escort_waves(here: Vector3) -> void:
	if spawner == null:
		return
	var left := _flat(here, _escort.goal)
	var fraction := clampf(1.0 - left / float(_escort.total), 0.0, 1.0)
	var waves: Array = _escort.spec.get("waves", [])
	for i in waves.size():
		if _escort.waves.has(i) or fraction < float(waves[i][0]):
			continue
		_escort.waves[i] = true
		var hero := player.global_position
		var ahead := Vector2(_escort.goal.x - hero.x, _escort.goal.z - hero.z)
		var direction := ahead.normalized() if ahead.length() > 1.0 else Vector2(0, 1)
		var spots := 0
		for entry: Array in waves[i][1]:
			for n in int(entry[1]):
				var angle := TAU * float(spots) / 5.0
				var offset := direction * 13.0 + Vector2(cos(angle), sin(angle)) * 5.0
				var at := Vector3(hero.x + offset.x, 0.0, hero.z + offset.y)
				at.y = streamer.height_at(at.x, at.z)
				spots += 1
				if WorldZones.is_safe(at, 4.0):
					continue
				var level := clampi(int(WorldZones.level_at(at)), 1, 14)
				spawner.spawn_mob(String(entry[0]), at, level, Vector3.INF, false, {"hunting": true, "no_elite": true})
		_toast(Loc.t("Хтось наближається — захисти %s!") % Loc.t(String(_escort.spec.name)), Color(1.0, 0.7, 0.55))
