extends Node

## Чи стоять жителі, речі завдань і іменні вороги у вільних місцях: не вкопані в стіну, камінь, дерево чи дім,
## поруч є куди ступити, схил не крутіший за стежку.
##   godot --headless res://dev_scripts/world/quest_place_probe.tscn                 — лише перевірка
##   godot --headless res://dev_scripts/world/quest_place_probe.tscn -- --fix        — ще й знайти вільні місця
##                                                                       та записати scripts/world/quest_spots.gd
##   godot --headless res://dev_scripts/world/quest_place_probe.tscn -- --map=x,z,пів-розміру   — карта зайнятості

const MASK := 1 | 8
const RING := 1.7
const SLOPE_LIMIT := 0.6
const SEARCH_MAX := 16.0
const SPOTS_PATH := "res://scripts/world/quest_spots.gd"

var world: Node
var _space: PhysicsDirectSpaceState3D
var _bad := 0
var _checked := 0
var _fix_mode := false
var _fixes := {}
var _unsolved: Array = []

func _ready() -> void:
	var map_args := ""
	for arg in OS.get_cmdline_user_args():
		if arg == "--fix":
			_fix_mode = true
		elif arg.begins_with("--map="):
			map_args = arg.get_slice("=", 1)
	GameState.quests = {}
	GameState.haven = {}
	GameState.town_return_spot = Vector3.INF
	world = (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(world)
	for i in 30:
		await get_tree().process_frame
	# Бій і живі квести не потрібні: лише колізії.
	world._spawner.set_process(false)
	world._quest_world.set_process(false)
	if map_args != "":
		await _map(map_args)
		get_tree().quit(0)
		return

	var points: Array = []   # {label, key, at: Vector2, y: float (0 — з землі), kind, group}
	var defs := WorldNpcs.all()
	for id: StringName in defs:
		var def: Dictionary = defs[id]
		var p: Vector3 = def.pos
		points.append({"label": "житель " + String(id), "key": "npc:" + String(id), "at": Vector2(p.x, p.z), "y": p.y, "kind": "npc", "id": id, "group": ""})
	for quest: Dictionary in QuestData.QUESTS:
		var id := String(quest.id)
		for i in (quest.objectives as Array).size():
			var objective: Dictionary = quest.objectives[i]
			var kind := String(objective.kind)
			if kind == "gather" or kind == "use":
				var list: Array = QuestData.node_points(id, i, objective)
				for n in list.size():
					points.append({"label": "%s/%d річ %d (%s)" % [id, i, n, objective.get("node", "")], "key": "%s:%d:%d" % [id, i, n],
						"at": list[n], "y": 0.0, "kind": "node", "group": "%s:%d" % [id, i]})
			elif kind == "reach":
				points.append({"label": "%s/%d дійти (%s)" % [id, i, objective.get("target", "")], "key": "", "at": objective.at, "y": 0.0, "kind": "reach", "group": ""})
			elif kind == "escort":
				points.append({"label": "%s/%d супровід з" % [id, i], "key": "", "at": objective.at, "y": 0.0, "kind": "reach", "group": ""})
		for spec: Dictionary in quest.get("spawns", []):
			points.append({"label": "%s іменний %s" % [id, spec.id], "key": "mob:" + String(spec.id), "at": QuestData.spawn_point(spec), "y": 0.0, "kind": "mob", "group": ""})
	for escort_id: String in QuestData.ESCORTS:
		var spec: Dictionary = QuestData.ESCORTS[escort_id]
		if spec.to is Vector2:
			points.append({"label": "супровід %s мета" % escort_id, "key": "", "at": spec.to, "y": 0.0, "kind": "reach", "group": ""})
	print("QP: точок для перевірки ", points.size())

	# За шматками: щоб не телепортувати героя на кожну точку.
	var by_cell := {}
	for point: Dictionary in points:
		var at: Vector2 = point.at
		var cell := WorldStreamer.cell_of(Vector3(at.x, 0, at.y))
		if not by_cell.has(cell):
			by_cell[cell] = []
		(by_cell[cell] as Array).append(point)
	print("QP: шматків ", by_cell.size())
	var placed := {}   # група -> [Vector2]
	for cell: Vector2i in by_cell:
		var group: Array = by_cell[cell]
		var first: Vector2 = group[0].at
		await _load_around(first)
		for point: Dictionary in group:
			await _probe(point, placed)
	print("QP: перевірено ", _checked, ", зауважень ", _bad, ", виправлень ", _fixes.size(), ", без місця ", _unsolved.size())
	for text in _unsolved:
		print("QP: НЕ ЗНАЙДЕНО місце: ", text)
	if _fix_mode:
		_write_spots()
	get_tree().quit(0)

func _load_around(at: Vector2) -> void:
	world.player.global_position = Vector3(at.x, world.streamer.height_at(at.x, at.y) + 2.0, at.y)
	world.player.velocity = Vector3.ZERO
	var frames := 0
	while not world.streamer.is_area_ready(world.player.global_position, 1) and frames < 900:
		await get_tree().physics_frame
		frames += 1
	for i in 6:
		await get_tree().physics_frame
	_space = world.get_world_3d().direct_space_state

func _ground(at: Vector2, y: float) -> float:
	return y if y != 0.0 else world.streamer.height_at(at.x, at.y)

## Усі тверді предмети (земля — теж: на крутому схилі капсула в неї впирається), що перетинають капсулу в точці.
func _hits(at: Vector3, lift: float, radius: float, exclude: Array[RID] = []) -> Array:
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = maxf(1.7, radius * 2.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, lift + capsule.height * 0.5, 0))
	query.collision_mask = MASK
	query.exclude = exclude
	var result: Array = []
	for hit: Dictionary in _space.intersect_shape(query, 16):
		var collider: Object = hit.collider
		if collider == null:
			continue
		var description := "?"
		if collider is Node:
			var node := collider as Node
			description = "%s (у %s)" % [node.name, node.get_parent().name if node.get_parent() != null else "-"]
			if node is StaticBody3D and (node as StaticBody3D).collision_layer == 8:
				description += " [рослинність]"
		result.append(description)
	return result

func _slope(at: Vector2, ground: float) -> float:
	var slope := 0.0
	for offset: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		slope = maxf(slope, absf(world.streamer.height_at(at.x + offset.x, at.y + offset.y) - ground))
	return slope

func _free_sides(here: Vector3, ground: float) -> int:
	var free := 0
	for k in 8:
		var angle := TAU * float(k) / 8.0
		var ring := Vector3(here.x + cos(angle) * RING, 0, here.z + sin(angle) * RING)
		ring.y = world.streamer.height_at(ring.x, ring.z)
		if _hits(ring, 0.05, 0.35).is_empty() and absf(ring.y - ground) < 1.2:
			free += 1
	return free

## Придатне місце: вільно, не стрімко, є куди підійти.
func _suitable(at: Vector2, y: float, radius: float, exclude: Array[RID], need_sides: int) -> Dictionary:
	var ground := _ground(at, y)
	var here := Vector3(at.x, ground, at.y)
	var hits := _hits(here, 0.05, radius, exclude)
	var slope := _slope(at, ground)
	var sides := _free_sides(here, ground)
	return {"hits": hits, "slope": slope, "sides": sides, "ok": hits.is_empty() and slope <= SLOPE_LIMIT and sides >= need_sides}

func _probe(point: Dictionary, placed: Dictionary) -> void:
	_checked += 1
	var at: Vector2 = point.at
	var label := String(point.label)
	var kind := String(point.kind)
	var exclude: Array[RID] = []
	if kind == "npc":
		var npc: Node = world._npcs.get(point.id)
		if npc != null and is_instance_valid(npc):
			for child in npc.get_children():
				if child is StaticBody3D:
					exclude.append((child as StaticBody3D).get_rid())
		elif point.id != &"daughter":
			print("QP: ", label, " — НЕ З'ЯВИВСЯ у світі")
			_bad += 1
		else:
			return
	var radius := 0.9 if kind == "mob" else 0.4
	var need := 3 if kind != "mob" else 2
	var verdict := _suitable(at, float(point.y), radius, exclude, need)
	var group := String(point.group)
	var crowded := false
	if group != "" and placed.has(group):
		for other: Vector2 in placed[group]:
			if other.distance_to(at) < 1.8:
				crowded = true
	if bool(verdict.ok) and not crowded:
		if group != "":
			if not placed.has(group):
				placed[group] = []
			(placed[group] as Array).append(at)
		return
	_bad += 1
	var why := ""
	if not (verdict.hits as Array).is_empty():
		why += " у твердому: " + ", ".join(PackedStringArray((verdict.hits as Array).slice(0, 3)))
	if float(verdict.slope) > SLOPE_LIMIT:
		why += " крутий схил (%.1f)" % float(verdict.slope)
	if int(verdict.sides) < need:
		why += " вільних боків %d з 8" % int(verdict.sides)
	if crowded:
		why += " надто близько до іншої речі"
	print("QP: ", label, " у ", snappedf(at.x, 0.1), ",", snappedf(at.y, 0.1), " —", why)
	if not _fix_mode or String(point.key) == "" or kind == "npc":
		return
	# Шукаємо найближче придатне місце: кільця навколо точки.
	var found := Vector2.INF
	var r := 1.5
	while r <= SEARCH_MAX and found == Vector2.INF:
		var steps := int(ceil(TAU * r / 1.6))
		for s in steps:
			var angle := TAU * float(s) / float(steps) + r
			var candidate := at + Vector2(cos(angle), sin(angle)) * r
			if absf(candidate.x) > 240.0 or absf(candidate.y) > 240.0:
				continue
			# шматок кандидата має бути завантажений: стоїмо поруч
			if WorldStreamer.cell_of(Vector3(candidate.x, 0, candidate.y)) != WorldStreamer.cell_of(Vector3(at.x, 0, at.y)):
				await _load_around(candidate)
			var check := _suitable(candidate, 0.0, radius, [], need)
			if not bool(check.ok):
				continue
			var near := false
			if group != "" and placed.has(group):
				for other: Vector2 in placed[group]:
					if other.distance_to(candidate) < 1.8:
						near = true
			if not near:
				found = candidate
				break
		r += 1.2
	if found == Vector2.INF:
		_unsolved.append(label)
		return
	await _load_around(at)
	_fixes[String(point.key)] = Vector2(snappedf(found.x, 0.1), snappedf(found.y, 0.1))
	if group != "":
		if not placed.has(group):
			placed[group] = []
		(placed[group] as Array).append(found)
	print("QP:    -> ", point.key, " ", _fixes[String(point.key)])

func _write_spots() -> void:
	# Раніше знайдені виправлення лишаються, якщо проба не знайшла для них нового місця.
	for old_key: String in QuestSpots.FIX:
		if not _fixes.has(old_key):
			_fixes[old_key] = QuestSpots.FIX[old_key]
	var keys := _fixes.keys()
	keys.sort()
	var text := "class_name QuestSpots\nextends RefCounted\n\n"
	text += "## ГЕНЕРУЄТЬСЯ dev_scripts/world/quest_place_probe.gd (--fix): куди пересунуто речі й іменних ворогів завдань,\n"
	text += "## щоб вони не стояли в камені, дереві чи на кручі. Ключі: \"завдання:ціль:номер\" або \"mob:id\".\n"
	text += "## Після нового запікання світу — запустити пробу знову.\n"
	text += "const FIX := {\n"
	for key: String in keys:
		var v: Vector2 = _fixes[key]
		text += "\t\"%s\": Vector2(%s, %s),\n" % [key, str(v.x), str(v.y)]
	text += "}\n"
	var file := FileAccess.open(SPOTS_PATH, FileAccess.WRITE)
	if file == null:
		print("QP: не вдалося записати ", SPOTS_PATH)
		return
	file.store_string(text)
	file.close()
	print("QP: записано ", SPOTS_PATH, " (", keys.size(), " місць)")

## Карта зайнятості: # — зайнято (капсула героя впирається), . — вільно, пробіл — стрімко.
func _map(spec: String) -> void:
	var parts := spec.split(",")
	var center := Vector2(float(parts[0]), float(parts[1]))
	var half := int(parts[2]) if parts.size() > 2 else 12
	await _load_around(center)
	print("QP: карта ", center, " півсторона ", half, " (рядки — z зверху вниз, колонки — x зліва направо)")
	for dz in range(-half, half + 1):
		var line := ""
		for dx in range(-half, half + 1):
			var at := center + Vector2(dx, dz)
			var ground: float = world.streamer.height_at(at.x, at.y)
			var hits := _hits(Vector3(at.x, ground, at.y), 0.05, 0.4)
			if not hits.is_empty():
				line += "#"
			elif _slope(at, ground) > SLOPE_LIMIT:
				line += "/"
			else:
				line += "."
		print("QP: ", "%4d " % int(center.y + dz), line)
	print("QP: x від ", int(center.x) - half, " до ", int(center.x) + half)
