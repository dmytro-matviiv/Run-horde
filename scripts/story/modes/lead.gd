extends "res://scripts/story/modes/story_mode.gd"

## ПРОВЕСТИ ЗВЕНИСЛАВУ: вона йде, поки тримаєш за руку, а голос Вія то й діло
## тягне її в трясовину. Дійти треба до Каменя Тиші.

const CALL_MIN := 8.0
const CALL_MAX := 12.0
const HOLD := 3.4

var _walker: StoryActor
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _pools: Array[Vector2] = []
var _foes: Array = []
var _state := "wait"
var _call_in := 9.0
var _pool := 0
var _check := Vector3.ZERO
var _waves := 0
var _length := 1.0

func start() -> void:
	_from = free_at(npc_at(&"lord") + Vector2(2.5, 2.0), 8.0, 0.8)
	_to = free_at(Vector2(78.0, 98.0), 18.0, 2.0)
	_length = maxf(_from.distance_to(_to), 1.0)
	story.hide_npc(&"daughter", true)
	_walker = StoryActor.new()
	_walker.setup(StoryActor.townsman("daughter"), 1.7)
	add_child(_walker)
	_walker.global_position = ground(_from)
	_check = _walker.global_position
	var along := (_to - _from).normalized()
	var side := Vector2(-along.y, along.x)
	for i in 4:
		var at := _from + along * _length * (0.2 + 0.2 * i) + side * (5.0 if i % 2 == 0 else -5.0)
		_pools.append(free_at(at, 6.0, 0.8))
		_build_pool(_pools[i])
	_build_stone()

func _build_pool(at: Vector2) -> void:
	var water := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.5
	disc.bottom_radius = 1.5
	disc.height = 0.04
	disc.radial_segments = 24
	water.mesh = disc
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.03, 0.09, 0.07)
	material.metallic = 0.6
	material.roughness = 0.12
	water.material_override = material
	add_child(water)
	water.global_position = ground(at) + Vector3.UP * 0.05
	glow(Vector3.ZERO, Color(0.35, 0.9, 0.55, 0.5), 0.014).global_position = ground(at) + Vector3.UP * 0.3
	lamp(Vector3.ZERO, Color(0.3, 0.9, 0.55), 0.9, 4.0).global_position = ground(at) + Vector3.UP * 0.8

func _build_stone() -> void:
	var at := ground(_to)
	var stone := StoryCast.stone_material()
	var holder := Node3D.new()
	add_child(holder)
	holder.global_position = at
	box(Vector3(0.9, 2.2, 0.5), Vector3(0, 1.1, -0.9), stone, holder, 0.1)
	box(Vector3(1.3, 0.2, 0.9), Vector3(0, 0.1, -0.9), stone, holder)
	glow(Vector3(0, 1.5, -0.6), Color(0.9, 0.95, 1.0, 0.9), 0.008, holder)
	lamp(Vector3(0, 1.8, 0), Color(0.85, 0.9, 1.0), 1.8, 6.0, holder)
	label("Камінь Тиші", Vector3(0, 2.65, -0.9), holder)

func goal(_text: String) -> Array:
	if _state == "wait":
		return [_walker.global_position + Vector3.UP * 3.0, Loc.t("Візьми Звениславу за руку"), null]
	if _state == "pulled":
		return [_walker.global_position + Vector3.UP * 3.0, Loc.t("Перехопи її!"), null]
	return [ground(_to) + Vector3.UP * 3.0, Loc.t("Камінь Тиші"), null]

func _progress() -> float:
	return clampf(1.0 - Vector2(_walker.global_position.x, _walker.global_position.z).distance_to(_to) / _length, 0.0, 1.0)

func _gap() -> float:
	return Vector2(_walker.global_position.x - player.global_position.x, _walker.global_position.z - player.global_position.z).length()

func _process(delta: float) -> void:
	if finished or _walker == null:
		return
	_walker.global_position.y = story.streamer.height_at(_walker.global_position.x, _walker.global_position.z)
	_foes = _foes.filter(func(foe: Variant) -> bool: return is_instance_valid(foe) and (foe as Enemy3D).is_alive())
	var gap := _gap()
	match _state:
		"wait":
			if gap < 2.6:
				_state = "held"
				_call_in = randf_range(CALL_MIN, CALL_MAX)
				story.bark("l_hold" if _progress() < 0.05 else "l_back")
			elif away(_from) < 40.0:
				hud.status(Loc.t("Підійди й візьми Звениславу за руку"), Color(0.8, 0.9, 1.0), _progress())
		"held":
			_follow(delta, gap)
		"pulled":
			_pulled(gap)

func _follow(delta: float, gap: float) -> void:
	if gap > HOLD * 2.2:
		_walker.stop()
		hud.status(Loc.t("Ти відпустив її. Повернись!"), Color(1.0, 0.7, 0.45), _progress())
		return
	if gap > 1.3:
		var back := _walker.global_position - player.global_position
		back.y = 0.0
		_walker.walk_to(player.global_position + back.normalized() * 1.0, 3.9, "Jog_Fwd" if gap > 2.2 else "Walk")
	else:
		_walker.stop()
	hud.status(Loc.t("Тримаєш за руку"), Color(0.65, 1.0, 0.65), _progress())
	var at := Vector2(_walker.global_position.x, _walker.global_position.z)
	if at.distance_to(_to) < 3.2:
		_arrive()
		return
	var passed := _progress()
	if passed > 0.3 * (_waves + 1) and _waves < 2:
		_waves += 1
		_check = _walker.global_position
		_ambush()
	_call_in -= delta
	if _call_in <= 0.0 and _foes.is_empty():
		_call()

## Голос кличе: вона повертає до найближчої трясовини.
func _call() -> void:
	var at := Vector2(_walker.global_position.x, _walker.global_position.z)
	var best := INF
	for i in _pools.size():
		var far := at.distance_to(_pools[i])
		if far < best:
			best = far
			_pool = i
	_state = "pulled"
	story.bark("l_call")
	AudioManager.play(&"ab_dark")
	Fx.puff(self, _walker.global_position + Vector3.UP * 1.6, Color(0.6, 0.35, 0.95), 1.4, 0.8)
	# Спершу крок-другий убік від героя, щоб рука розтулилась.
	_walker.walk_to(ground(_pools[_pool]), 2.1, "Walk")

func _pulled(gap: float) -> void:
	hud.status(Loc.t("Голос кличе! Перехопи її"), Color(0.8, 0.6, 1.0), _progress())
	if not _walker.is_walking():
		_walker.walk_to(ground(_pools[_pool]), 2.1, "Walk")
	var at := Vector2(_walker.global_position.x, _walker.global_position.z)
	if at.distance_to(_pools[_pool]) < 1.2:
		_sink()
		return
	# Перехопити можна не миттю, а щойно вона зробила кілька кроків.
	_call_in -= get_process_delta_time()
	if gap < 1.5 and _call_in < -0.6:
		grab()

func grab() -> void:
	_walker.stop()
	_state = "held"
	_call_in = randf_range(CALL_MIN, CALL_MAX)
	AudioManager.play(&"pickup", -1.0, -4.0)
	story.bark("l_back")

func _sink() -> void:
	AudioManager.play(&"ab_water")
	Fx.puff(self, _walker.global_position + Vector3.UP, Color(0.3, 0.8, 0.55), 2.2, 1.0)
	story.bark("l_sink")
	_walker.stop()
	_walker.global_position = _check
	_state = "wait"

func _ambush() -> void:
	_walker.stop()
	for i in 3:
		var at := _walker.global_position + Vector3(cos(TAU * i / 3.0), 0.0, sin(TAU * i / 3.0)) * 8.0
		var foe: Enemy3D = story.spawn_foe("frog" if i < 2 else "leech", at, 12)
		if foe != null:
			_foes.append(foe)
	story.bark("l_ambush")

func _arrive() -> void:
	_state = "done"
	_walker.stop()
	hud.hide_status()
	story.bark("l_sleep")
	_walker.fall_down()
	Fx.wave(self, _walker.global_position + Vector3.UP * 0.1, 5.0, Color(0.85, 0.9, 1.0), 1.2)
	complete()

func died() -> void:
	_walker.stop()
	_walker.global_position = _check
	_state = "wait"

func _exit_tree() -> void:
	super()
	for foe: Variant in _foes:
		if is_instance_valid(foe):
			(foe as Node).queue_free()
	if is_instance_valid(story):
		story.hide_npc(&"daughter", false)
