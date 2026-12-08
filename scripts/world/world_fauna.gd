class_name WorldFauna
extends Node3D

## МИРНІ ТВАРИНИ ВІДКРИТОГО СВІТУ: пси в місті, коні в маєтку, корови на фермі, альпаки в загоні пастуха,
## олені на луках і в лісі. Нікого не чіпають і не мають колізії (щоб не було невидимих стін): стоять, пасуться,
## бродять біля свого місця лише по прохідних клітинках (WorldNav), а коли герой поруч — відходять убік
## (домашні) чи тікають (дичина). Оживають, коли герой близько, і зникають, коли далеко, а далі кількадесят
## метрів завмирають — щоб телефон не платив за невидиме. Кожна тварина — один виклик відмалювання
## (шматки набору зливаються в один із кольорами у вершинах).

const DIR := "res://assets/models/animals/"
const SPAWN_AT := 46.0      ## ближче цієї відстані до краю місця тварини з'являються
const DROP_AT := 60.0       ## далі — зникають
const ANIMATE_AT := 34.0    ## далі від героя тварина стоїть без анімації
## Скільки тварин водночас — за якістю графіки (низька, середня, висока).
const MAX_ALIVE := [5, 10, 14]
const STEP_ASIDE_AT := 1.6  ## домашні поступаються дорогою
const FLEE_AT := 9.0        ## дичина лякається
const FLEE_RUN := 10.0      ## як далеко відбігає за раз
const WALK_SPEED := 1.1
const RUN_SPEED := 5.4
const CHECK_EVERY := 0.4

## id, центр (x, z), радіус вигулу (м), склад [[модель, зріст, скільки]], shy — дичина.
## rect — для загону: бродити лише всередині прямокутника.
const HERDS := [
	{"id": "gate_dog", "at": Vector2(-4.0, 101.0), "r": 2.0, "who": [["Husky", 0.8, 1]]},
	{"id": "square_dogs", "at": Vector2(7.0, 75.0), "r": 6.0, "who": [["ShibaInu", 0.7, 1], ["Husky", 0.8, 1]]},
	{"id": "market_donkey", "at": Vector2(22.0, 69.0), "r": 2.5, "who": [["Donkey", 1.4, 1]]},
	{"id": "farm_cows", "at": Vector2(-96.0, 88.0), "r": 6.5, "who": [["Cow", 1.5, 2], ["Bull", 1.6, 1]]},
	{"id": "farm_donkey", "at": Vector2(-93.0, 119.0), "r": 3.0, "who": [["Donkey", 1.4, 1]]},
	{"id": "pen_flock", "at": Vector2(-47.0, 134.0), "r": 6.0, "rect": Rect2(-54.8, 129.2, 13.4, 9.0), "who": [["Alpaca", 1.35, 4]]},
	{"id": "manor_horses", "at": Vector2(110.0, 45.5), "r": 4.0, "who": [["Horse", 1.8, 1], ["Horse_White", 1.8, 1]]},
	{"id": "manor_dog", "at": Vector2(116.0, 59.0), "r": 3.0, "who": [["ShibaInu", 0.7, 1]]},
	{"id": "hunter_dog", "at": Vector2(-62.0, 5.0), "r": 3.0, "who": [["Husky", 0.85, 1]]},
	{"id": "glade_stag", "at": Vector2(-111.0, -72.0), "r": 5.0, "who": [["Stag", 2.0, 1]]},
	{"id": "meadow_deer", "at": Vector2(34.0, 158.0), "r": 10.0, "shy": true, "who": [["Deer", 1.45, 3], ["Stag", 2.0, 1]]},
	{"id": "west_deer", "at": Vector2(-30.0, 170.0), "r": 9.0, "shy": true, "who": [["Deer", 1.45, 3]]},
	{"id": "forest_deer", "at": Vector2(-70.0, -34.0), "r": 8.0, "shy": true, "who": [["Deer", 1.45, 2]]},
	{"id": "outpost_horse", "at": Vector2(8.0, 199.0), "r": 3.5, "who": [["Horse", 1.8, 1]]},
]

var player: Node3D
var streamer: WorldStreamer

var _nav: WorldNav
var _scenes: Dictionary = {}      # модель -> PackedScene
var _alive: Dictionary = {}       # id місця -> Array[Dictionary] (тварини)
var _blockers := PackedVector2Array()
var _merged: Dictionary = {}      # Mesh набору -> той самий Mesh одним шматком
var _skin_material: StandardMaterial3D
var _check := 0.0
var _random := RandomNumberGenerator.new()

func setup(p_player: Node3D, p_streamer: WorldStreamer) -> void:
	player = p_player
	streamer = p_streamer
	_nav = WorldNav.shared()
	_random.seed = 20261207
	for entry: Dictionary in WorldNpcs.all().values():
		var at: Vector3 = entry.pos
		_blockers.append(Vector2(at.x, at.z))

func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	step(delta)

## Один крок життя тварин (окремо від _process — щоб проби могли крутити час самі).
func step(delta: float) -> void:
	var hero := Vector2(player.global_position.x, player.global_position.z)
	_check -= delta
	if _check <= 0.0:
		_check = CHECK_EVERY
		_refresh(hero)
	for id: String in _alive:
		var herd := _herd(id)
		for animal: Dictionary in _alive[id]:
			_tick(animal, herd, hero, delta)

func alive_count() -> int:
	var total := 0
	for id: String in _alive:
		total += (_alive[id] as Array).size()
	return total

## Тварини місця (для проб).
func animals_of(id: String) -> Array:
	return _alive.get(id, [])

func _herd(id: String) -> Dictionary:
	for herd: Dictionary in HERDS:
		if herd.id == id:
			return herd
	return {}

# --- поява й зникнення ---

func _refresh(hero: Vector2) -> void:
	for id: String in _alive.keys():
		var herd := _herd(id)
		if hero.distance_to(herd.at) - float(herd.r) > DROP_AT:
			_drop(id)
	var near: Array = []
	for herd: Dictionary in HERDS:
		if not _alive.has(herd.id) and hero.distance_to(herd.at) - float(herd.r) < SPAWN_AT:
			near.append(herd)
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return hero.distance_squared_to(a.at) < hero.distance_squared_to(b.at))
	for herd: Dictionary in near:
		if alive_count() + _size_of(herd) > MAX_ALIVE[PerfSettings.quality]:
			continue
		_spawn(herd)

func _size_of(herd: Dictionary) -> int:
	var count := 0
	for entry: Array in herd.who:
		count += int(entry[2])
	return count

func _spawn(herd: Dictionary) -> void:
	var made: Array = []
	for entry: Array in herd.who:
		var scene := _scene(String(entry[0]))
		if scene == null:
			continue
		for i in int(entry[2]):
			var at := _free_point(herd, made)
			if at == Vector2.INF:
				continue
			var body := scene.instantiate() as Node3D
			_merge_surfaces(body)
			var holder := Node3D.new()
			holder.name = "%s_%s_%d" % [entry[0], herd.id, made.size()]
			holder.add_child(body)
			add_child(holder)
			_fit_height(body, float(entry[1]))
			holder.position = _on_ground(at)
			holder.rotation.y = _random.randf() * TAU
			var animation: AnimationPlayer = null
			var found := body.find_children("*", "AnimationPlayer", true, false)
			if not found.is_empty():
				animation = found[0] as AnimationPlayer
			var animal := {"node": holder, "anim": animation, "state": "idle", "timer": 0.0, "goal": at, "clip": "",
				"speed": 0.0, "animating": true}
			_rest(animal, herd)
			made.append(animal)
	_alive[herd.id] = made

func _drop(id: String) -> void:
	for animal: Dictionary in _alive[id]:
		(animal.node as Node3D).queue_free()
	_alive.erase(id)

func _scene(kind: String) -> PackedScene:
	if not _scenes.has(kind):
		_scenes[kind] = load(DIR + kind + ".gltf") as PackedScene
	return _scenes[kind]

## Модель набору — у власних одиницях: підганяємо зріст і ставимо лапами на землю.
func _fit_height(model: Node3D, height: float) -> void:
	var box := AABB()
	var first := true
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var part := _to_model(mesh, model) * mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	if first or box.size.y <= 0.0001:
		return
	var k := height / box.size.y
	model.scale = Vector3.ONE * k
	model.position = Vector3(0.0, -box.position.y * k, 0.0)

func _to_model(node: Node3D, model: Node3D) -> Transform3D:
	var result := Transform3D.IDENTITY
	var current := node
	while current != null and current != model:
		result = current.transform * result
		current = current.get_parent() as Node3D
	return result

## Моделі набору — 4–8 одноколірних шматків (кожен — окремий виклик відмалювання). Зливаємо їх в
## один із кольорами у вершинах: за стадо телефон платить по одному виклику на тварину.
func _merge_surfaces(body: Node3D) -> void:
	for node: Node in body.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		var source := instance.mesh as ArrayMesh
		if source == null or source.get_surface_count() < 2:
			continue
		if not _merged.has(source):
			_merged[source] = _merge(source)
		instance.mesh = _merged[source]

func _merge(source: ArrayMesh) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var material := source.surface_get_material(surface) as StandardMaterial3D
		var part: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var base := vertices.size()
		vertices.append_array(part)
		normals.append_array(arrays[Mesh.ARRAY_NORMAL])
		var albedo := material.albedo_color if material != null else Color.WHITE
		var painted: PackedColorArray = PackedColorArray()
		if material != null and material.vertex_color_use_as_albedo and arrays[Mesh.ARRAY_COLOR] != null:
			painted = arrays[Mesh.ARRAY_COLOR]
		for i in part.size():
			if painted.is_empty():
				colors.append(albedo)
			else:
				colors.append((albedo.srgb_to_linear() * painted[i]).linear_to_srgb())
		if arrays[Mesh.ARRAY_BONES] != null:
			bones.append_array(arrays[Mesh.ARRAY_BONES])
			weights.append_array(arrays[Mesh.ARRAY_WEIGHTS])
		var own: Variant = arrays[Mesh.ARRAY_INDEX]
		if own == null:
			for i in part.size():
				indices.append(base + i)
		else:
			for index: int in own:
				indices.append(base + index)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = vertices
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_COLOR] = colors
	if not bones.is_empty():
		out[Mesh.ARRAY_BONES] = bones
		out[Mesh.ARRAY_WEIGHTS] = weights
	out[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	var flags := source.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], {}, flags)
	if _skin_material == null:
		_skin_material = StandardMaterial3D.new()
		_skin_material.vertex_color_use_as_albedo = true
		_skin_material.vertex_color_is_srgb = true
		_skin_material.roughness = 0.5
		_skin_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	result.surface_set_material(0, _skin_material)
	return result

# --- куди йти ---

func _inside(herd: Dictionary, point: Vector2) -> bool:
	if herd.has("rect"):
		return (herd.rect as Rect2).has_point(point)
	return point.distance_to(herd.at) <= float(herd.r)

func _random_point(herd: Dictionary) -> Vector2:
	if herd.has("rect"):
		var rect: Rect2 = herd.rect
		return rect.position + Vector2(_random.randf() * rect.size.x, _random.randf() * rect.size.y)
	var angle := _random.randf() * TAU
	return herd.at + Vector2(cos(angle), sin(angle)) * sqrt(_random.randf()) * float(herd.r)

## Вільне місце появи: прохідна клітинка, не впритул до жителів і сусідів.
func _free_point(herd: Dictionary, others: Array) -> Vector2:
	for attempt in 40:
		var point := _random_point(herd)
		if not _standable(point):
			continue
		var crowded := false
		for other: Dictionary in others:
			var at: Vector3 = (other.node as Node3D).position
			if point.distance_to(Vector2(at.x, at.z)) < 1.3:
				crowded = true
				break
		if not crowded:
			return point
	return Vector2.INF

func _standable(point: Vector2) -> bool:
	if _nav.is_loaded() and not _nav.point_clear(point.x, point.y):
		return false
	for blocker in _blockers:
		if blocker.distance_to(point) < 1.4:
			return false
	return true

func _reachable(from: Vector2, to: Vector2) -> bool:
	if not _standable(to):
		return false
	return not _nav.is_loaded() or _nav.line_clear(from, to, _blockers, 0.3)

# --- поведінка ---

func _tick(animal: Dictionary, herd: Dictionary, hero: Vector2, delta: float) -> void:
	var node: Node3D = animal.node
	var here := Vector2(node.position.x, node.position.z)
	var near := here.distance_to(hero)
	var animate := near < ANIMATE_AT
	if animate != bool(animal.animating):
		animal.animating = animate
		if animal.anim != null:
			(animal.anim as AnimationPlayer).active = animate
	if not animate:
		return
	if animal.anim != null:
		PerfSettings.animate_half(animal.anim as AnimationPlayer, delta)
	var shy := bool(herd.get("shy", false))
	if shy and near < FLEE_AT and animal.state != "flee":
		_flee(animal, herd, here, hero)
	elif not shy and near < STEP_ASIDE_AT and animal.state == "idle":
		_step_aside(animal, here, hero)
	if animal.state == "idle":
		animal.timer = float(animal.timer) - delta
		if float(animal.timer) <= 0.0:
			_wander(animal, herd, here)
		return
	var goal: Vector2 = animal.goal
	var to := goal - here
	var length: float = float(animal.speed) * delta
	if to.length() <= maxf(length, 0.05):
		node.position = _on_ground(goal)
		_rest(animal, herd)
		return
	var direction := to.normalized()
	here += direction * length
	node.position = _on_ground(here)
	node.rotation.y = lerp_angle(node.rotation.y, atan2(direction.x, direction.y), minf(delta * 6.0, 1.0))

func _wander(animal: Dictionary, herd: Dictionary, here: Vector2) -> void:
	for attempt in 8:
		var goal := _random_point(herd)
		if goal.distance_to(here) < 1.0 or not _reachable(here, goal):
			continue
		_go(animal, goal, "walk", WALK_SPEED, "Walk")
		return
	_rest(animal, herd)

## Тікає від героя: пробуємо напрямок «геть», а як там стіна — убік.
func _flee(animal: Dictionary, herd: Dictionary, here: Vector2, hero: Vector2) -> void:
	var away := (here - hero).normalized() if here.distance_to(hero) > 0.01 else Vector2.RIGHT
	var leash := float(herd.r) * 2.2
	for turn: float in [0.0, 0.5, -0.5, 1.1, -1.1, 1.8, -1.8]:
		var goal: Vector2 = here + away.rotated(turn) * FLEE_RUN
		# Далі за «повідець» від свого місця не відбігає (інакше розбредуться по всьому світу).
		if goal.distance_to(herd.at) > leash:
			goal = herd.at + (goal - herd.at).normalized() * leash
		if goal.distance_to(here) < 2.0 or goal.distance_to(hero) < here.distance_to(hero) or not _reachable(here, goal):
			continue
		_go(animal, goal, "flee", RUN_SPEED, "Gallop")
		return

func _step_aside(animal: Dictionary, here: Vector2, hero: Vector2) -> void:
	var away := (here - hero).normalized() if here.distance_to(hero) > 0.01 else Vector2.RIGHT
	for turn: float in [0.0, 0.9, -0.9, 1.6, -1.6]:
		var goal: Vector2 = here + away.rotated(turn) * 1.8
		if _reachable(here, goal):
			_go(animal, goal, "walk", WALK_SPEED * 1.6, "Walk")
			return

func _go(animal: Dictionary, goal: Vector2, state: String, speed: float, clip: String) -> void:
	animal.goal = goal
	animal.state = state
	animal.speed = speed
	_play(animal, clip)

func _rest(animal: Dictionary, _herd_data: Dictionary) -> void:
	animal.state = "idle"
	animal.speed = 0.0
	animal.timer = _random.randf_range(2.5, 7.0)
	var roll := _random.randf()
	_play(animal, "Eating" if roll < 0.4 else ("Idle_2" if roll < 0.6 else "Idle"))

func _play(animal: Dictionary, clip: String) -> void:
	if animal.clip == clip:
		return
	animal.clip = clip
	var animation: AnimationPlayer = animal.anim
	if animation == null or not animation.has_animation(clip):
		return
	animation.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	animation.play(clip, 0.25)
	if clip == "Idle" or clip == "Eating" or clip == "Idle_2":
		animation.seek(_random.randf() * animation.current_animation_length)

func _on_ground(point: Vector2) -> Vector3:
	var height := streamer.height_at(point.x, point.y) if streamer != null else WorldData.shared().height_at(point.x, point.y)
	return Vector3(point.x, height, point.y)
