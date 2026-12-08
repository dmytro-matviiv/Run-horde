extends Node

## ЧАС ПРОЦЕСОРА (без вікна): скільки коштують скрипти й фізика за кадр, та що важить найбільше.
## Рівно один крок фізики на кадр (стеля кадрів = частоті фізики). -- [quality=0] [spot=x,z] [walk]

class Probe extends Node:
	var first := true
	var mark := 0
	var sum := 0.0
	var count := 0
	var worst := 0.0
	var partner: Probe
	func tick() -> void:
		if first:
			mark = Time.get_ticks_usec()
		else:
			var ms := (Time.get_ticks_usec() - partner.mark) / 1000.0
			sum += ms
			count += 1
			worst = maxf(worst, ms)
	func avg() -> float:
		return sum / maxi(count, 1)
	func clear() -> void:
		sum = 0.0
		count = 0
		worst = 0.0

class PhysProbe extends Probe:
	func _physics_process(_d: float) -> void:
		tick()

class IdleProbe extends Probe:
	func _process(_d: float) -> void:
		tick()

var quality := 0
var spot := Vector2(0, 80)
var walk := false
var _heads: Array = []
var _tails: Array = []
var _after_physics := 0.0
var _after_count := 0
var _last_physics_tail := 0

func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("quality="):
			quality = a.get_slice("=", 1).to_int()
		elif a.begins_with("spot="):
			var s := a.get_slice("=", 1)
			spot = Vector2(s.get_slice(",", 0).to_float(), s.get_slice(",", 1).to_float())
		elif a == "walk":
			walk = true
	PerfSettings.persist_settings = false
	PerfSettings.auto_quality = false
	PerfSettings.apply_quality(quality, false)
	var phys_head := PhysProbe.new()
	phys_head.process_physics_priority = -100000
	var phys_tail := PhysProbe.new()
	phys_tail.process_physics_priority = 100000
	phys_tail.first = false
	phys_tail.partner = phys_head
	var idle_head := IdleProbe.new()
	idle_head.process_priority = -100000
	var idle_tail := IdleProbe.new()
	idle_tail.process_priority = 100000
	idle_tail.first = false
	idle_tail.partner = idle_head
	for n: Node in [phys_head, phys_tail, idle_head, idle_tail]:
		add_child(n)
	GameState.town_return_spot = Vector3(spot.x, 20.0, spot.y)
	GameState.town_return_spot = Vector3(spot.x, WorldData.shared().height_at(spot.x, spot.y), spot.y)
	var world: Node = (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(world)
	Engine.max_fps = 60
	Engine.physics_ticks_per_second = 60
	for i in 240:
		await get_tree().physics_frame
	phys_tail.clear()
	idle_tail.clear()
	var mon_process := 0.0
	var samples := 0
	var start := Time.get_ticks_msec()
	var player: CharacterBody3D = world.player
	var origin := player.global_position
	var frames := 360
	for i in frames:
		if walk:
			# іде колом по місту, як гравець: ~4 м/с
			var angle := TAU * i / float(frames)
			var to := Vector3(sin(angle) * 22.0, 0.0, cos(angle) * 22.0)
			var at := Vector3(origin.x + to.x, 0.0, origin.z + to.z - 22.0)
			at.y = WorldData.shared().height_at(at.x, at.z) + 0.1
			player.global_position = at
		await get_tree().process_frame
		mon_process += Performance.get_monitor(Performance.TIME_PROCESS)
		samples += 1
	var wall := (Time.get_ticks_msec() - start) / 1000.0
	print("CPU: якість %d, місце %s%s: %d кадрів за %.2f с" % [quality, spot, " (іде)" if walk else "", frames, wall])
	print("CPU:   скрипти кадру (_process, анімації): середнє %.2f мс, найгірше %.1f мс" % [idle_tail.avg(), idle_tail.worst])
	print("CPU:   скрипти фізики (_physics_process):   середнє %.2f мс, найгірше %.1f мс" % [phys_tail.avg(), phys_tail.worst])
	print("CPU:   найгірші кадри за лічильником: %.1f мс" % [mon_process / samples * 1000.0])
	_count(world)
	print("CPU:   повний кадр процесора (з відкладеними справами, без обмеження кадрів): %.2f мс" % await _free_frame())
	# що саме коштує: вимикаємо групи по черзі й дивимося, на скільки полегшає
	var groups := {
		"жителі з завданнями": _of_class(world, "HavenNpc"),
		"городяни": [world.get_node_or_null("Townsfolk")],
		"тварини": [world.get_node_or_null("Fauna")],
		"вороги (табори)": [world.get_node_or_null("Enemies")],
		"мінікарта й HUD": [world.get_node_or_null("HUD")],
		"квести": [world.get_node_or_null("Quests")],
		"гравець": [player],
		"підвантаження": [world.streamer],
		"анімації всі": _of_class(world, "AnimationPlayer") + _of_class(world, "AnimationTree"),
		"частинки всі": _of_class(world, "CPUParticles3D") + _of_class(world, "GPUParticles3D"),
		"сама сцена": [world],
	}
	for title: String in groups:
		var nodes: Array = groups[title].filter(func(n: Variant) -> bool: return n != null)
		var keep: Array = []
		for n: Node in nodes:
			keep.append(n.process_mode)
			n.process_mode = Node.PROCESS_MODE_DISABLED
		for i in 10:
			await get_tree().process_frame
		phys_tail.clear()
		var whole: float = await _free_frame()
		print("CPU:   без «%s» (%d): повний кадр %.2f мс, фізика %.2f мс" % [title, nodes.size(), whole, phys_tail.avg()])
		for i in nodes.size():
			(nodes[i] as Node).process_mode = keep[i]
		for i in 10:
			await get_tree().process_frame
	get_tree().quit()

## Середній час кадру, коли гра крутиться без стелі (малювання в тесті порожнє — це чистий процесор).
func _free_frame() -> float:
	OS.low_processor_usage_mode = false
	OS.low_processor_usage_mode_sleep_usec = 0
	Engine.max_fps = 0
	for i in 20:
		await get_tree().process_frame
	var start := Time.get_ticks_usec()
	for i in 900:
		await get_tree().process_frame
	var ms := (Time.get_ticks_usec() - start) / 900000.0
	Engine.max_fps = 60
	return ms

func _of_class(root: Node, name_: String) -> Array:
	var out: Array = []
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children(true))
		var script: Script = node.get_script()
		if node.is_class(name_) or (script != null and script.get_global_name() == StringName(name_)):
			out.append(node)
	return out

func _count(world: Node) -> void:
	var tally := {}
	var stack: Array = [world]
	var total := 0
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children(true))
		total += 1
		for kind: String in ["CharacterBody3D", "StaticBody3D", "Area3D", "CollisionShape3D", "AnimationPlayer",
				"Skeleton3D", "Label3D", "Sprite3D", "CPUParticles3D", "GPUParticles3D", "MeshInstance3D", "MultiMeshInstance3D",
				"VisibleOnScreenNotifier3D", "Control", "NavigationAgent3D", "AudioStreamPlayer3D"]:
			if node.is_class(kind):
				tally[kind] = int(tally.get(kind, 0)) + 1
	print("CPU:   вузлів усього %d: %s" % [total, tally])
