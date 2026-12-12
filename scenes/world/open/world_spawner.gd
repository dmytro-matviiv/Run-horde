extends Node3D
class_name WorldSpawner

## ВОРОГИ ВІДКРИТОГО СВІТУ — лише за завданнями. Узяв «переможи» чи «здобудь» — біля місця
## завдання виростають табори (склад і розклад — з даних завдання); кожен перебитий ворог не
## повертається, а виконане завдання прибирає свої табори з пам'яті. Тож дорогою до жителя
## ніхто не стоїть, і двічі тих самих ворогів не б'ють. Іменні вороги й засідки — у QuestWorld.
## Табір створює ворогів, коли герой ближче за ACTIVATE метрів, і прибирає їх без здобичі,
## коли той далеко за RELEASE чи в місті (потім з'являться саме вцілілі). У місті вороги не
## нападають: герой у безпечній зоні — вони кидають погоню (Enemy3D.shut_out).
##
## Вбитий ворог лишає золото, досвід, іноді — речі й кулю здоров'я: так само, як у данжі
## (LootSwarm, LootTable, HealthOrb), але на нерівній землі й без карти прохідності
## (Enemy3D.open_world).

signal enemy_killed(mob_id: String, level: int, at: Vector3, elite: bool)
signal loot_gold(amount: int)
signal hero_gained(xp: int, levels: int)
signal item_found(item: Dictionary)

const ENEMY_SCRIPT := preload("res://scenes/dungeon/enemy_3d.gd")
const ACTIVATE := 52.0
const RELEASE := 86.0
## Пауза перед підмогою, якщо ворогів перебито, а здобич ще не зібрана (не пощастило).
const REINFORCE_AFTER := 15.0
const CHECK_EVERY := 0.5
## Спокійний табір далі за стільки (поза кадром) може поступитись місцем ближчому.
const SPARE_DISTANCE := 34.0
const ELITE_CHANCE := 0.08
const ELITE_GOLD := 3
const GOLD_PER_KILL := 4
const GOLD_PER_BOSS := 60
const HEALTH_ORB_CHANCE := 0.1
const HEALTH_ORB_ELITE_CHANCE := 0.7
## Скільки ворогів одночасно (за якістю): телефон не тягне більше.
const ALIVE_CAP := [8, 11, 14]
## Найменша відстань між таборами й від табору до жителя.
const MIN_CAMP_GAP := 9.0
const NPC_GAP := 14.0

var player: CharacterBody3D
var streamer: WorldStreamer
var loot: LootSwarm
## Табори взятих завдань: {"key" «завдання:ціль», "quest", "pos", "level", "pending" — хто ще
## не переможений, "alive" — вузли ворогів, "ready_at"}.
var camps: Array[Dictionary] = []
## Кого зараз треба перемагати за завданнями: [id ворогів, центр (Vector2), радіус (0 — будь-де)].
var quest_wanted: Array = []

## Які цілі вже мають табори: ключ -> true.
var _planned := {}
var _models := {}
var _pending_models := {}
var _timer := 0.0
var _player_safe := true
var _alive := 0
var _clock := 0.0

func setup(hero: CharacterBody3D, world_streamer: WorldStreamer) -> void:
	player = hero
	streamer = world_streamer
	DungeonBuilder.ground_hook = streamer.height_at
	Enemy3D.smart = false
	Enemy3D.danger_color = Color(1.0, 0.28, 0.2, 0.88)
	CombatVfx.danger = Enemy3D.danger_color
	loot = LootSwarm.new()
	add_child(loot)
	loot.setup(player)
	loot.collected.connect(_on_loot_collected)
	GameState.quests_changed.connect(sync_quests)
	sync_quests()

func _exit_tree() -> void:
	DungeonBuilder.ground_hook = Callable()
	if GameState.quests_changed.is_connected(sync_quests):
		GameState.quests_changed.disconnect(sync_quests)

# --- табори завдань ---

## Привести табори у відповідність із взятими завданнями.
func sync_quests() -> void:
	var wanted := _quest_objectives()
	for i in range(camps.size() - 1, -1, -1):
		var camp: Dictionary = camps[i]
		if wanted.has(camp.key):
			continue
		if QuestBook.state_of(String(camp.quest)) == "":
			# Відмовились від завдання — його вороги зникають.
			for enemy: Variant in camp.alive:
				if is_instance_valid(enemy):
					(enemy as Node).queue_free()
			camps.remove_at(i)
		else:
			# Виконано: хто вже вийшов — лишається, поки герой поруч; нових не буде.
			camp.pending = []
			if (camp.alive as Array).is_empty():
				camps.remove_at(i)
	for key: String in _planned.keys():
		if not wanted.has(key):
			_planned.erase(key)
	for key: String in wanted:
		if not _planned.has(key):
			_plan_objective(key, wanted[key][0], int(wanted[key][1]), 0.0)

## Невиконані цілі «переможи»/«здобудь» взятих завдань: ключ -> [завдання, номер цілі].
func _quest_objectives() -> Dictionary:
	var result := {}
	for quest: Dictionary in QuestBook.active_quests():
		var id := String(quest.id)
		if QuestBook.state_of(id) != "active":
			continue
		for index in (quest.objectives as Array).size():
			var objective: Dictionary = quest.objectives[index]
			var kind := String(objective.kind)
			if (kind != "kill" and kind != "collect") or bool(objective.get("dungeon", false)) \
					or not objective.has("at") or QuestBook.objective_done(quest, index):
				continue
			result["%s:%d" % [id, index]] = [quest, index]
	return result

## Хто має вийти за цією ціллю: список id (по одному на кожного ворога).
static func roster(quest: Dictionary, index: int, have: int) -> Array:
	var objective: Dictionary = quest.objectives[index]
	var kind := String(objective.kind)
	var targets: Array = (objective.get("targets" if kind == "kill" else "from", []) as Array).duplicate()
	for spec: Dictionary in quest.get("spawns", []):
		targets.erase(String(spec.id))   # іменні з'являються самі (QuestWorld)
	var result: Array = []
	var left := maxi(int(objective.count) - have, 0)
	if left == 0 or targets.is_empty():
		return result
	if kind == "collect":
		left = int(ceil(left / maxf(float(objective.get("chance", 0.7)), 0.1))) + 1
	for id: String in targets.duplicate():
		if WorldMobs.BOSSES.has(id):
			# Ватажок із двома охоронцями.
			targets.erase(id)
			result.append(id)
			result.append_array(objective.get("guards", []))
			left = 0
	if bool(objective.get("alpha", false)) and left > 0:
		result.append("alpha_wolf")
		left -= 1
	targets.erase("alpha_wolf")   # вожак зграї лише там, де про нього мова
	for i in left:
		result.append(targets[i % targets.size()])
	result.sort_custom(func(a: String, b: String) -> bool: return targets.find(a) < targets.find(b))
	return result

## Розкласти ворогів цілі по таборах довкола її місця (детерміновано — щоразу там само).
func _plan_objective(key: String, quest: Dictionary, index: int, delay: float) -> void:
	_planned[key] = true
	var objective: Dictionary = quest.objectives[index]
	var pending := roster(quest, index, QuestBook.objective_progress(String(quest.id), index))
	if pending.is_empty():
		return
	var npcs := WorldNpcs.all()
	var data := WorldData.shared()
	var size := int(objective.get("pack", 3 if pending.size() >= 6 else 2))
	var number := 0
	while not pending.is_empty():
		var group: Array = pending.slice(0, size)
		pending = pending.slice(size)
		var at: Vector2 = objective.at
		var pos := _free_spot(at, npcs, data, hash(key) + number, objective.get("ring", Vector2(3.0, 14.0)))
		if pos == Vector3.INF:
			push_warning("WorldSpawner: нема місця для табору %s" % key)
			pos = Vector3(at.x, data.height_at(at.x, at.y), at.y)
		number += 1
		camps.append({"key": key, "quest": String(quest.id), "pos": pos, "level": maxi(WorldZones.level_at(pos), 1),
			"pending": group, "alive": [], "ready_at": _clock + delay})
		for id: String in group:
			_request_model(String(WorldMobs.definition(id).get("model", "")))

## Придатне місце для табору поблизу точки: поза містом, не на кручі, не впритул до жителів і таборів.
func _free_spot(at: Vector2, npcs: Dictionary, data: WorldData, seed_value: int, ring: Vector2) -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var nav := WorldNav.shared()
	for i in 600:
		var angle := rng.randf() * TAU
		var dist := ring.x + rng.randf() * (ring.y + i * 0.05)
		var pos := Vector3(at.x + cos(angle) * dist, 0.0, at.y + sin(angle) * dist)
		if absf(pos.x) > 232.0 or absf(pos.z) > 232.0:
			continue
		if WorldZones.is_safe(pos, 10.0) or data.slope_at(pos.x, pos.z) > 0.42 or not nav.point_clear(pos.x, pos.z):
			continue
		var flat := Vector2(pos.x, pos.z)
		var near := false
		for id: StringName in npcs:
			var npc: Vector3 = npcs[id].pos
			near = near or Vector2(npc.x, npc.z).distance_to(flat) < NPC_GAP
		for camp in camps:
			var other: Vector3 = camp.pos
			near = near or Vector2(other.x, other.z).distance_to(flat) < MIN_CAMP_GAP
		if near:
			continue
		pos.y = data.height_at(pos.x, pos.z)
		return pos
	return Vector3.INF

# --- кадр ---

func _process(delta: float) -> void:
	_clock += delta
	_timer -= delta
	if _timer > 0.0 or player == null:
		return
	_timer = CHECK_EVERY
	_tick_camps()
	_tick_detail()
	_tick_marks()

func _tick_camps() -> void:
	var here := player.global_position
	var cap: int = ALIVE_CAP[PerfSettings.quality]
	_alive = 0
	for i in range(camps.size() - 1, -1, -1):
		var camp: Dictionary = camps[i]
		var alive: Array = camp.alive
		for k in range(alive.size() - 1, -1, -1):
			if not is_instance_valid(alive[k]) or not (alive[k] as Enemy3D).is_alive():
				alive.remove_at(k)
		_alive += alive.size()
		# Усіх перебили — табору більше немає.
		if alive.is_empty() and (camp.pending as Array).is_empty():
			camps.remove_at(i)
	_reinforce()
	var waiting := []    # [відстань, табір] — готові вийти
	var spare := []      # [відстань, табір] — живі, але далекі й спокійні
	for camp in camps:
		var pos: Vector3 = camp.pos
		var distance := Vector2(pos.x - here.x, pos.z - here.z).length()
		if (camp.alive as Array).is_empty():
			if distance < ACTIVATE and not _player_safe and _clock >= float(camp.ready_at) \
					and streamer.is_loaded(WorldStreamer.cell_of(pos)):
				waiting.append([distance, camp])
		elif not _fighting(camp):
			if distance > RELEASE or _player_safe and distance > 30.0:
				_alive -= (camp.alive as Array).size()
				_release_camp(camp)
			elif distance > SPARE_DISTANCE:
				spare.append([distance, camp])
	# Спершу найближчі; коли межу вичерпано, далекий спокійний табір поступається ближчому.
	waiting.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	spare.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	for entry: Array in waiting:
		var next: Dictionary = entry[1]
		if _alive >= cap:
			if spare.is_empty() or float(spare[0][0]) < float(entry[0]) + 12.0:
				break
			var far: Dictionary = spare.pop_front()[1]
			_alive -= (far.alive as Array).size()
			_release_camp(far)
		_spawn_camp(next)
		_alive += (next.alive as Array).size()

## Ціль іще не виконана, а її ворогів уже нема (здобич падає не з кожного) — прийде підмога.
func _reinforce() -> void:
	var wanted := _quest_objectives()
	for key: String in wanted:
		if camps.any(func(c: Dictionary) -> bool: return c.key == key):
			continue
		_plan_objective(key, wanted[key][0], int(wanted[key][1]), REINFORCE_AFTER)

# --- завдання ---

func _is_wanted(mob_id: String, at: Vector3) -> bool:
	for entry: Array in quest_wanted:
		if (entry[0] as Array).has(mob_id) \
				and (float(entry[2]) <= 0.0 or Vector2(at.x, at.z).distance_to(entry[1]) <= float(entry[2])):
			return true
	return false

## Золотий значок над кожним ворогом, якого треба для взятого завдання.
func _tick_marks() -> void:
	for node in get_children():
		var enemy := node as Enemy3D
		if enemy == null:
			continue
		var wanted := enemy.is_alive() and _is_wanted(String(enemy.get_meta(&"mob", "")), enemy.global_position)
		var mark := enemy.get_node_or_null(^"QuestMark")
		if wanted and mark == null:
			var gem := QuestGlow.gem_sprite(0.46)
			gem.name = "QuestMark"
			gem.position = Vector3.UP * (enemy.target_height + 0.8)
			enemy.add_child(gem)
		elif not wanted and mark != null:
			mark.queue_free()

## Куди вести за ворогами завдання: найближчий живий, інакше найближчий табір із такими.
## ids порожній — годиться будь-хто. Повертає {pos, node} або {}.
func hunt(ids: Array, from: Vector3, center: Vector2, radius: float) -> Dictionary:
	var best := {}
	var best_d := INF
	for child in get_children():
		var enemy := child as Enemy3D
		if enemy == null or not enemy.is_alive() or not (ids.is_empty() or ids.has(String(enemy.get_meta(&"mob", "")))):
			continue
		var at := enemy.global_position
		if radius > 0.0 and Vector2(at.x, at.z).distance_to(center) > radius:
			continue
		var d := Vector2(at.x - from.x, at.z - from.z).length()
		if d < best_d:
			best_d = d
			best = {"pos": at, "node": enemy}
	if not best.is_empty():
		return best
	for camp in camps:
		if not (camp.alive as Array).is_empty():
			continue
		var pos: Vector3 = camp.pos
		if radius > 0.0 and Vector2(pos.x, pos.z).distance_to(center) > radius:
			continue
		var has := ids.is_empty()
		for id: String in camp.pending:
			has = has or ids.has(id)
		if not has:
			continue
		var d := Vector2(pos.x - from.x, pos.z - from.z).length() + (0.0 if _clock >= float(camp.ready_at) else 1000.0)
		if d < best_d:
			best_d = d
			best = {"pos": pos, "node": null}
	return best

## Чи б'ється зараз герой із босом (для музики бою).
func boss_fighting() -> bool:
	for camp in camps:
		for enemy: Enemy3D in camp.alive:
			if is_instance_valid(enemy) and enemy.kind == Enemy3D.Kind.BOSS and enemy.is_alive() and enemy.is_aggro():
				return true
	return false

func _fighting(camp: Dictionary) -> bool:
	for enemy: Enemy3D in camp.alive:
		if enemy.is_aggro():
			return true
	return false

## Герой відійшов: вороги зникають, а коли повернеться — вийдуть саме вцілілі.
func _release_camp(camp: Dictionary) -> void:
	for enemy: Enemy3D in camp.alive:
		if is_instance_valid(enemy):
			enemy.queue_free()
	camp.alive = []

## Далекі вороги анімуються рідше (як у данжі): телефону не треба рахувати кістки, яких не видно.
func _tick_detail() -> void:
	var here := player.global_position
	var step_near := 2 if PerfSettings.quality == PerfSettings.Quality.LOW else 1
	var step_far := 2 if PerfSettings.quality != PerfSettings.Quality.HIGH else 1
	for camp in camps:
		for enemy: Enemy3D in camp.alive:
			if is_instance_valid(enemy):
				var distance := enemy.global_position.distance_to(here)
				enemy.set_animation_step(step_near if distance < 16.0 else (step_far if distance < 34.0 else step_far + 1))

func set_player_safe(safe: bool) -> void:
	_player_safe = safe
	for enemy: Node in get_children():
		if enemy is Enemy3D:
			(enemy as Enemy3D).shut_out = safe

func alive_count() -> int:
	return _alive

# --- створення ворогів ---

## Підвантажити наперед моделі ворогів району (фоном), щоб перша зустріч не гальмувала.
func prepare(zone_id: String) -> void:
	for camp in camps:
		if String(WorldZones.zone_at(camp.pos).id) == zone_id:
			for id: String in camp.pending:
				_request_model(String(WorldMobs.definition(id).get("model", "")))

func _request_model(path: String) -> void:
	if path == "" or _models.has(path) or _pending_models.has(path):
		return
	if ResourceLoader.load_threaded_request(path) == OK:
		_pending_models[path] = true

func _model(path: String) -> PackedScene:
	if _models.has(path):
		return _models[path]
	var scene: PackedScene
	if _pending_models.has(path):
		scene = ResourceLoader.load_threaded_get(path) as PackedScene
		_pending_models.erase(path)
	else:
		scene = load(path) as PackedScene
	_models[path] = scene
	return scene

func _spawn_camp(camp: Dictionary) -> void:
	var pos: Vector3 = camp.pos
	var level: int = camp.level
	var made: Array = []
	var index := 0
	for id: String in camp.pending:
		var angle := TAU * index / 5.0 + float(hash(camp.key)) * 0.001
		var ring := 1.4 + 0.9 * (index % 3)
		index += 1
		var is_boss := WorldMobs.BOSSES.has(id)
		var spot := pos if is_boss else pos + Vector3(cos(angle), 0.0, sin(angle)) * ring
		var enemy := spawn_mob(id, spot, level + (1 if is_boss else 0), pos, is_boss)
		if enemy == null:
			continue
		# Переможений не повертається: викреслюємо його з тих, кому ще виходити.
		enemy.died.connect(func(_p: Vector3, _xp: int) -> void: (camp.pending as Array).erase(id))
		made.append(enemy)
	camp.alive = made

## Один ворог (і для таборів, і для подій квестів). boss — це бос із даних данжів.
func spawn_mob(id: String, at: Vector3, level: int, home: Vector3 = Vector3.INF, is_boss: bool = false,
		options: Dictionary = {}) -> Enemy3D:
	# options: definition — свій опис (іменні вороги завдань), as — під яким id рахувати вбивство, elite — завжди елітний.
	var definition: Dictionary = options.get("definition", WorldMobs.definition(id))
	if definition.is_empty():
		return null
	var scale := WorldMobs.scales(level)
	var enemy: Enemy3D = ENEMY_SCRIPT.new()
	enemy.collision_layer = 4
	enemy.collision_mask = 1 | 8
	enemy.open_world = true
	if is_boss or bool(options.get("big_bar", false)):
		enemy.add_to_group(&"big_bar")
	if is_boss:
		enemy.configure_boss(definition, float(scale.hp), float(scale.damage))
	else:
		enemy.configure(definition, float(scale.hp), float(scale.damage))
		var forced := bool(options.get("elite", false))
		if forced or (not bool(definition.get("no_elite", false)) and not bool(options.get("no_elite", false)) and randf() < ELITE_CHANCE):
			var affixes: Array = EliteAffixes.INFO.keys()
			affixes.shuffle()
			enemy.make_elite(affixes.slice(0, 1))
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	var height: float = maxf(enemy.target_height, 1.0)
	capsule.radius = clampf(height * 0.28, 0.35, 0.9)
	capsule.height = maxf(height, capsule.radius * 2.0)
	shape.shape = capsule
	shape.position = Vector3(0, capsule.height * 0.5, 0)
	enemy.add_child(shape)
	enemy.shut_out = _player_safe
	enemy.ground_at = streamer.height_at
	add_child(enemy)
	var ground := streamer.height_at(at.x, at.z)
	enemy.global_position = Vector3(at.x, ground + 0.15, at.z)
	enemy.home = Vector3(home.x, ground, home.z) if home != Vector3.INF else Vector3.INF
	var model := _model(String(definition.model))
	if model == null:
		enemy.queue_free()
		return null
	enemy.setup(player, model)
	enemy.set_meta(&"mob", String(options.get("as", id)))
	# Випадковий погляд — лише моделі: код погляду, конуси ударів і підсвітки рахують від осей світу,
	# тож повернутий вузол ворога бігав би боком і бив спиною.
	if not definition.has("face_yaw"):
		enemy.set_facing(randf() * TAU)
	if options.get("hunting", false):
		enemy.hunting = true
	var no_loot := bool(options.get("no_loot", false)) or definition.has("lifetime") or String(definition.get("kind", "")) == "decoy"
	enemy.died.connect(_on_enemy_died.bind(enemy.kind, enemy.elite != null, no_loot, String(options.get("as", id)), level))
	enemy.spawn_requested.connect(_on_spawn_requested)
	return enemy

## Здібність кличе істоту (мертвих, половинки слизу).
func _on_spawn_requested(position: Vector3, definition: Dictionary, source: Enemy3D) -> void:
	var enemy: Enemy3D = ENEMY_SCRIPT.new()
	enemy.collision_layer = 4
	enemy.collision_mask = 1 | 8
	enemy.open_world = true
	var scale := WorldMobs.scales(WorldZones.level_at(position))
	enemy.configure(definition, float(scale.hp), float(scale.damage))
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	var height: float = maxf(enemy.target_height, 1.0)
	capsule.radius = clampf(height * 0.28, 0.35, 0.9)
	capsule.height = maxf(height, capsule.radius * 2.0)
	shape.shape = capsule
	shape.position = Vector3(0, capsule.height * 0.5, 0)
	enemy.add_child(shape)
	enemy.shut_out = _player_safe
	enemy.ground_at = streamer.height_at
	add_child(enemy)
	enemy.global_position = position + Vector3(0, 0.2, 0)
	var model := _model(String(definition.model))
	if model == null:
		enemy.queue_free()
		return
	enemy.setup(player, model)
	if is_instance_valid(source):
		source.summons_alive += 1
		enemy.died.connect(func(_p: Vector3, _xp: int) -> void:
			if is_instance_valid(source):
				source.summons_alive -= 1)
	enemy.died.connect(_on_enemy_died.bind(enemy.kind, false, true, "summon", 1))

# --- смерть ворога ---

func _on_enemy_died(position: Vector3, xp_reward: int, kind: Enemy3D.Kind, is_elite: bool, no_loot: bool,
		mob_id: String, level: int) -> void:
	if no_loot:
		return
	var is_boss := kind == Enemy3D.Kind.BOSS
	Achievements.count("kills")
	if is_boss:
		Achievements.count("bosses")
	enemy_killed.emit(mob_id, level, position, is_elite)
	var stats: Dictionary = DungeonLevels.get_level(clampi(level - 1, 0, 13)).stats
	# Досвід героя: за кожного переможеного (бос — за кількох).
	var xp := (80 if is_boss else 3) + level - 1
	var levels := GameState.add_hero_xp(xp, false)
	hero_gained.emit(xp, levels)
	player.add_mana(player.MANA_PER_KILL)
	var gold := int(round((GOLD_PER_BOSS if is_boss else GOLD_PER_KILL) * float(stats.gold) * (ELITE_GOLD if is_elite else 1)))
	var pieces := 12 if is_boss else (8 if is_elite else clampi(gold / 3, 1, 4))
	var floor_y := position.y + 0.3
	loot.burst(position, LootSwarm.Kind.GOLD, gold, pieces, floor_y)
	loot.burst(position, LootSwarm.Kind.XP, xp_reward, 6 if is_boss or is_elite else clampi(xp_reward, 1, 3), floor_y)
	_drop_items(position, level, is_boss, is_elite)
	if not is_boss and randf() < (HEALTH_ORB_ELITE_CHANCE if is_elite else HEALTH_ORB_CHANCE):
		var orb := HealthOrb.new()
		orb.setup(player)
		add_child(orb)
		orb.global_position = position + Vector3(0, 0.1, 0)
	if is_boss:
		CombatVfx.hitstop(get_tree(), 0.9, 0.3)
		player.shake_camera(0.35)
	elif is_elite:
		CombatVfx.hitstop(get_tree(), 0.1)
		player.shake_camera(0.12)
	else:
		CombatVfx.hitstop(get_tree(), 0.05)

func _drop_items(position: Vector3, level: int, is_boss: bool, is_elite: bool) -> void:
	if GameState.character.is_empty():
		return
	var drops := LootTable.roll_drop(clampi(level - 1, 0, 13), is_boss, is_elite)
	for i in drops.size():
		var dropped := DroppedItem.create(drops[i], player)
		add_child(dropped)
		var spread := Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * (0.0 if drops.size() == 1 else 1.3)
		dropped.global_position = position + spread + Vector3(0, 0.05, 0)
		dropped.picked.connect(_on_item_picked)

func _on_item_picked(item: Dictionary) -> void:
	QuestBook.report("loot")
	AudioManager.play(&"pickup")
	AudioManager.play(&"equip_leather", -1.0, -6.0)
	item_found.emit(item)

func _on_loot_collected(kind: int, amount: int) -> void:
	if kind == LootSwarm.Kind.GOLD:
		AudioManager.play(&"gold")
		GameState.add_gold(amount)
		loot_gold.emit(amount)
	else:
		AudioManager.play(&"xp")
