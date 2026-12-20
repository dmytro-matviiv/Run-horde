class_name GuardBoss
extends "res://scenes/dungeon/enemy_3d.gd"

## Вартовий Брами (пролог): кам'яний лицар із молотом перед Головною Брамою.
## Три ланцюги з рунних якорів тримають його «кам'яну шкіру»: поки живий хоч один —
## шкоди він приймає втричі менше. Розбий якорі (вони стоять навколо арени) —
## кожен розбитий кличе з-за Брами мерців, а третій валить Вартового на коліно.
## Тоді він розлютується: швидше, з хвилями від ударів. Колони арени — не лише
## укриття: розігнаний Вартовий, що врізався в колону, на кілька секунд оглушений.
##
## Удари: «slam» — молотом об землю (коло), «swing» — змах дугою, «charge» —
## розгін по прямій (спершу видно смугу), «quake» (лють) — три хвилі від удару.

signal chain_broken(left: int)
signal unbound
signal stunned
signal recovered
signal fallen
signal attack_started(kind: String)

const ENEMY_SCRIPT := preload("res://scenes/dungeon/enemy_3d.gd")
const ANCHOR_HP := 1500.0
const ANCHOR_HEIGHT := 4.4
const GUARD_PER_CHAIN := 0.27
const STUN_BREAK := 7.0
const STUN_WALL := 3.8
const STUN_DAMAGE := 1.7
const FLOOR := 0.02
const LINK_STEP := 0.4
const LINK_MAX := 56
const HIT := {"slam": 0.26, "swing": 0.22, "charge": 0.3, "quake": 0.17}
const SLAM_REACH := 6.6
const SWING_RADIUS := 7.4
const SWING_ARC := 1.1
const CHARGE_HALF := 1.9
const CHARGE_WARN := 1.3
const RUN_SPEED := 19.0
const WARNING := Color(1.0, 0.45, 0.2, 0.85)
const ROTATION := {
	false: ["slam", "swing", "charge", "swing", "slam", "charge"],
	true: ["charge", "quake", "swing", "slam", "charge", "quake", "swing"],
}

var hero: Node3D
var fighting := false
var rage := false
var arena_center := Vector3.ZERO
## Півширина й півдовжина арени (куди Вартовий не вийде).
var arena_half := Vector2(13.4, 13.0)
var pillars: Array[Vector3] = []
var anchors: Array[Enemy3D] = []

var _pending_scene: PackedScene
var _wait := 2.5
var _busy := 0.0
var _kind := ""
var _impact_in := -1.0
var _stun_left := 0.0
var _fallen := false
var _chains_left := 0
var _markers: Array = []
var _chain_nodes: Array = []
var _run_dir := Vector3.FORWARD
var _run_left := 0.0
var _charge_len := 0.0
var _run_hit := {}
var _step := 0
var _era := 0
var _clock := 0.0
var _chain_material: StandardMaterial3D

func prepare(player: Node3D, scene: PackedScene, health: float) -> void:
	configure({"name": "Вартовий Брами", "kind": "totem", "hp": health, "damage": 0.0, "speed": 0.0,
		"height": 4.6, "xp": 0, "no_elite": true}, 1.0, 1.0)
	tank = true
	hero = player
	collision_layer = 4
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 1.05
	capsule.height = 3.6
	shape.shape = capsule
	shape.position = Vector3(0, 1.9, 0)
	add_child(shape)
	_player = player
	_pending_scene = scene

func finish_setup() -> void:
	setup(_player, _pending_scene)
	if _health_bar != null:
		_health_bar.visible = false
		_health_bar = null
	if _animation != null:
		for clip_name: String in ["Sleep", "Idle", "Walk", "Run", "Charge", "Stunned"]:
			var found := _find_animation([clip_name])
			if found != "":
				_animation.get_animation(found).loop_mode = Animation.LOOP_LINEAR

func body_radius() -> float:
	return 1.05

func clip(wanted: String, speed: float = 1.0) -> float:
	if _animation == null:
		return 0.0
	var found := _find_animation([wanted])
	if found == "":
		return 0.0
	_animation.play(found, 0.2, speed)
	return _animation.get_animation(found).length / speed

func sleep_pose() -> void:
	clip("Sleep")

## Прикувати Вартового до якорів: створює три рунних якоря й ланцюги.
func bind(spots: Array) -> void:
	_chains_left = spots.size()
	_chain_material = StandardMaterial3D.new()
	_chain_material.albedo_color = Color(0.14, 0.12, 0.13)
	_chain_material.metallic = 0.6
	_chain_material.roughness = 0.45
	_chain_material.emission_enabled = true
	_chain_material.emission = Color(1.0, 0.42, 0.1)
	_chain_material.emission_energy_multiplier = 1.5
	var ring := TorusMesh.new()
	ring.inner_radius = 0.07
	ring.outer_radius = 0.17
	ring.rings = 10
	ring.ring_segments = 6
	for i in spots.size():
		var anchor: Enemy3D = ENEMY_SCRIPT.new()
		anchor.collision_layer = 4
		anchor.collision_mask = 1
		anchor.configure({"name": "Рунний якір", "kind": "totem", "hp": ANCHOR_HP, "damage": 0.0, "speed": 0.0,
			"height": ANCHOR_HEIGHT, "xp": 0, "no_elite": true}, 1.0, 1.0)
		var anchor_shape := CollisionShape3D.new()
		var anchor_capsule := CapsuleShape3D.new()
		anchor_capsule.radius = 0.85
		anchor_capsule.height = ANCHOR_HEIGHT
		anchor_shape.shape = anchor_capsule
		anchor_shape.position = Vector3(0, ANCHOR_HEIGHT * 0.5, 0)
		anchor.add_child(anchor_shape)
		get_parent().add_child(anchor)
		anchor.global_position = (spots[i] as Vector3) + Vector3(0, 0.05, 0)
		anchor.setup(hero, GuardBoss.anchor_scene())
		anchor.invulnerable = true
		anchor.untargetable = true
		anchors.append(anchor)
		anchor.died.connect(_on_anchor_died.bind(i))
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = ring
		multi.instance_count = LINK_MAX
		multi.visible_instance_count = 0
		var link := MultiMeshInstance3D.new()
		link.multimesh = multi
		link.material_override = _chain_material
		link.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		get_parent().add_child(link)
		# Ланки задані у світових координатах від початку сцени: рамка навколо арени.
		link.custom_aabb = AABB(global_position - Vector3(30, 8, 30), Vector3(60, 24, 60))
		_chain_nodes.append(link)

## Рунний якір: кам'яний стовп із палаючими смугами й кулею нагорі.
static func anchor_scene() -> PackedScene:
	var top := Node3D.new()
	var stone := PrologueWorld.rough(Color(0.3, 0.3, 0.4))
	var fire := PrologueWorld.glow(Color(1.0, 0.5, 0.18), 1.3)
	var rune := PrologueWorld.glow(Color(0.35, 0.95, 0.8), 1.0)
	var base := CylinderMesh.new()
	base.top_radius = 1.0
	base.bottom_radius = 1.2
	base.height = 0.5
	base.radial_segments = 10
	var column := CylinderMesh.new()
	column.top_radius = 0.5
	column.bottom_radius = 0.7
	column.height = 3.4
	column.radial_segments = 10
	var band := TorusMesh.new()
	band.inner_radius = 0.56
	band.outer_radius = 0.7
	band.rings = 18
	band.ring_segments = 6
	var orb := SphereMesh.new()
	orb.radius = 0.5
	orb.height = 1.0
	orb.radial_segments = 14
	orb.rings = 7
	for entry: Array in [[base, Vector3(0, 0.25, 0), stone], [column, Vector3(0, 2.2, 0), stone],
			[band, Vector3(0, 1.4, 0), fire], [band, Vector3(0, 2.4, 0), rune], [band, Vector3(0, 3.1, 0), fire],
			[orb, Vector3(0, 4.15, 0), fire]]:
		var node := MeshInstance3D.new()
		node.mesh = entry[0]
		node.position = entry[1]
		node.material_override = entry[2]
		top.add_child(node)
		node.owner = top
	var packed := PackedScene.new()
	packed.pack(top)
	top.free()
	return packed

## Бій починається: якорі можна рубати, Вартовий оживає.
func engage() -> void:
	fighting = true
	untargetable = false
	for anchor: Enemy3D in anchors:
		if is_instance_valid(anchor):
			anchor.invulnerable = false
			anchor.untargetable = false

func _on_anchor_died(_at: Vector3, _xp: int, index: int) -> void:
	_chains_left = maxi(_chains_left - 1, 0)
	if index < _chain_nodes.size() and is_instance_valid(_chain_nodes[index]):
		(_chain_nodes[index] as Node).queue_free()
	var spot := (anchors[index] as Node3D).global_position
	CombatVfx.shockwave(get_parent(), spot + Vector3.UP * 0.2, 7.0, Color(1.0, 0.6, 0.3, 0.95), 0.6)
	Fx.puff(get_parent(), spot + Vector3.UP, Color(0.6, 0.55, 0.5), 3.5, 0.9)
	AudioManager.play_at(&"story_crack", spot, 5.0, 0.6)
	AudioManager.play_at(&"ab_chain", global_position, 3.0, 0.7)
	chain_broken.emit(_chains_left)
	if _chains_left > 0:
		_flinch(1.7)
	else:
		_unbind()

func _flinch(seconds: float) -> void:
	stop_attacks()
	_busy = maxf(clip("HitReact", 0.7), seconds)
	_wait = maxf(_wait, seconds + 0.6)

func _unbind() -> void:
	stop_attacks()
	rage = true
	_stun_left = STUN_BREAK
	_busy = 0.0
	clip("Stunned")
	AudioManager.play_at(&"boss_roar", global_position, 3.0, 0.8)
	_shake_camera(0.45)
	unbound.emit()

func take_damage(amount: float, _knockback_dir: Vector3 = Vector3.ZERO, crit: bool = false, heavy: bool = false) -> void:
	if not fighting or _fallen or invulnerable:
		return
	if _stun_left > 0.0:
		amount *= STUN_DAMAGE
	else:
		amount *= 1.0 - GUARD_PER_CHAIN * float(_chains_left)
	var floor_hp := max_hp * FLOOR
	var last := current_hp - amount <= floor_hp
	if last:
		amount = current_hp - floor_hp
	var playing := ""
	var at := 0.0
	if _animation != null and (_busy > 0.0 or _stun_left > 0.0):
		playing = _animation.current_animation
		at = _animation.current_animation_position
	super.take_damage(maxf(amount, 0.0), Vector3.ZERO, crit, heavy)
	if playing != "" and _animation.current_animation != playing:
		_animation.play(playing)
		_animation.seek(at, true)
	if last:
		_fall()

func _fall() -> void:
	_fallen = true
	invulnerable = true
	stop_attacks()
	_stun_left = 0.0
	for anchor: Enemy3D in anchors:
		if is_instance_valid(anchor) and anchor.is_alive():
			anchor.queue_free()
	for node in _chain_nodes:
		if is_instance_valid(node):
			(node as Node).queue_free()
	_chain_nodes.clear()
	clip("Death", 0.8)
	# Після кінця кліпу база Enemy3D повертає «Idle» — Вартовий підвівся б. Тримаємо його лежачим.
	hold_animation(1.0e9)
	fallen.emit()

## Перервати поточний удар (оглушення, падіння).
func stop_attacks() -> void:
	_era += 1
	_kind = ""
	_impact_in = -1.0
	_run_left = 0.0
	_clear_markers()

func _physics_process(delta: float) -> void:
	if _model == null:
		return
	_clock += delta
	_update_chains()
	if not fighting or _fallen:
		velocity = Vector3.ZERO
		return
	if _stun_left > 0.0:
		_stun_left -= delta
		velocity = Vector3.ZERO
		if _stun_left <= 0.0:
			clip("Roar" if rage and _step == 0 else "Idle")
			_wait = 1.6
			if rage and _step == 0:
				CombatVfx.flash_model(_model, Color(1.0, 0.45, 0.2, 0.7), 0.9)
				AudioManager.play_at(&"boss_roar", global_position, 3.0, 0.9)
			recovered.emit()
		return
	if _run_left > 0.0:
		_tick_charge(delta)
		return
	velocity = Vector3.ZERO
	if _impact_in >= 0.0:
		if hero != null and _kind != "swing":
			_turn_to(hero.global_position, delta * 1.5)
		_impact_in -= delta
		_update_markers()
		if _impact_in < 0.0:
			_resolve()
	if _busy > 0.0:
		_busy -= delta
		if _busy <= 0.0:
			_kind = ""
			clip("Idle")
		return
	if hero == null:
		return
	_turn_to(hero.global_position, delta * 1.8)
	var gap := Vector2(hero.global_position.x - global_position.x, hero.global_position.z - global_position.z).length()
	_wait -= delta
	if _wait <= 0.0:
		_next_attack(gap)
	elif gap > 8.5 and _wait > 0.6:
		# Далеко — підходить повільним кроком.
		var toward := (hero.global_position - global_position)
		toward.y = 0.0
		velocity = toward.normalized() * (3.2 if not rage else 4.4)
		if _animation != null and _animation.current_animation != _find_animation(["Walk"]):
			clip("Walk", 1.0 if not rage else 1.3)
		move_and_slide()
		_clamp_to_arena()
	elif _animation != null and _animation.current_animation == _find_animation(["Walk"]):
		clip("Idle")

func _clamp_to_arena() -> void:
	global_position.x = clampf(global_position.x, arena_center.x - arena_half.x, arena_center.x + arena_half.x)
	global_position.z = clampf(global_position.z, arena_center.z - arena_half.y, arena_center.z + arena_half.y)

func _turn_to(point: Vector3, step: float) -> void:
	var to := point - global_position
	to.y = 0.0
	if to.length() < 0.1:
		return
	_model.rotation.y = lerp_angle(_model.rotation.y, atan2(to.x, to.z), clampf(step, 0.0, 1.0))

func _facing() -> Vector3:
	return Vector3(sin(_model.rotation.y), 0.0, cos(_model.rotation.y))

func _next_attack(gap: float) -> void:
	var cycle: Array = ROTATION[rage]
	var kind: String = cycle[_step % cycle.size()]
	_step += 1
	if gap > SWING_RADIUS + 1.5 and (kind == "slam" or kind == "swing"):
		kind = "charge"
	_wait = 1.25 if rage else 2.0
	attack_started.emit(kind)
	match kind:
		"slam":
			_kind = "slam"
			_busy = clip("Slam", 1.0)
			_impact_in = 0.66
			_ring(global_position, SLAM_REACH, _impact_in)
			_warn_allies(global_position, SLAM_REACH, _impact_in)
			AudioManager.play_at(&"ab_earth", global_position, 2.0, 0.8)
		"quake":
			_kind = "quake"
			_busy = clip("Slam", 0.9)
			_impact_in = 0.74
			_ring(global_position, SLAM_REACH + 1.0, _impact_in)
			_warn_allies(global_position, SLAM_REACH + 1.0, _impact_in)
			AudioManager.play_at(&"ab_earth", global_position, 2.0, 0.7)
		"swing":
			_kind = "swing"
			_busy = clip("Weapon", 0.95)
			_impact_in = 0.57
			var marker := CombatVfx.make_telegraph(WARNING, SWING_RADIUS, SWING_ARC)
			get_parent().add_child(marker)
			marker.global_position = global_position + Vector3.UP * 0.06
			marker.rotation.y = _model.rotation.y
			_markers.append({"node": marker, "total": _impact_in})
			_warn_allies(global_position, SWING_RADIUS, _impact_in)
			AudioManager.play_at(&"ab_whoosh", global_position, 2.0, 0.8)
		"charge":
			_start_run()

func _ring(at: Vector3, radius: float, total: float) -> void:
	var marker := CombatVfx.make_telegraph(WARNING, radius)
	get_parent().add_child(marker)
	marker.global_position = Vector3(at.x, 0.07, at.z)
	_markers.append({"node": marker, "total": total})

func _update_markers() -> void:
	for entry: Dictionary in _markers:
		CombatVfx.set_param(entry.node, &"progress", 1.0 - maxf(_impact_in, 0.0) / float(entry.total))

func _clear_markers() -> void:
	for entry: Dictionary in _markers:
		if is_instance_valid(entry.node):
			(entry.node as Node).queue_free()
	_markers.clear()

func _warn_allies(center: Vector3, radius: float, delay: float) -> void:
	for node: Node in get_tree().get_nodes_in_group(&"story_allies"):
		(node as StoryFighter).warn(center, radius, delay)

func _victims() -> Array:
	var result: Array = [hero]
	result.append_array(get_tree().get_nodes_in_group(&"story_allies"))
	return result

func _hit(victim: Node3D, part: float) -> bool:
	if victim == hero:
		var armor: float = hero.get("_armor")
		var health: float = hero.get("max_hp")
		return hero.call("take_damage", health * part * (100.0 + maxf(armor, 0.0)) / 100.0)
	var ally := victim as StoryFighter
	return ally != null and ally.take_damage(ally.max_hp * part * 0.6)

func _shake_camera(strength: float) -> void:
	var rig := get_tree().get_first_node_in_group(&"camera_rig")
	if rig != null:
		rig.shake(strength)

func _resolve() -> void:
	_clear_markers()
	match _kind:
		"slam", "quake":
			ViyHazards.crater(get_parent(), global_position, 4.6)
			ViyHazards.burst(get_parent(), global_position, SLAM_REACH)
			Fx.puff(get_parent(), global_position + Vector3.UP * 0.4, Color(0.6, 0.55, 0.5), 6.0, 1.0)
			AudioManager.play_at(&"slam", global_position, 6.0, 0.75)
			_shake_camera(0.3)
			for victim: Node3D in _victims():
				var offset := victim.global_position - global_position
				offset.y = 0.0
				if offset.length() <= SLAM_REACH + (1.0 if _kind == "quake" else 0.0):
					if _hit(victim, HIT[_kind]) and victim.has_method("knock_down"):
						victim.call("knock_down", offset.normalized() * 6.0, 0.5)
			if _kind == "quake":
				for i in 3:
					_later(0.45 + i * 0.85, func() -> void:
						_shake_camera(0.2)
						ViyHazards.wave(get_parent(), global_position, 2.5, _victims, _on_wave))
		"swing":
			var forward := _facing()
			var yaw := _model.rotation.y
			AudioManager.play_at(&"slam", global_position + forward * 4.0, 4.0, 0.9)
			ViyHazards.arc(get_parent(), global_position, yaw, SWING_ARC, SWING_RADIUS)
			_shake_camera(0.18)
			for victim: Node3D in _victims():
				var offset := victim.global_position - global_position
				offset.y = 0.0
				if offset.length() <= SWING_RADIUS and (offset.length() < 2.0 or forward.angle_to(offset.normalized()) <= SWING_ARC):
					if _hit(victim, HIT.swing) and victim.has_method("knock_down"):
						victim.call("knock_down", offset.normalized() * 9.0, 0.6)
	_kind = ""

func _on_wave(victim: Node3D) -> void:
	if _hit(victim, HIT.quake) and victim.has_method("knock_down"):
		var away := victim.global_position - global_position
		away.y = 0.0
		victim.call("knock_down", away.normalized() * 6.0, 0.45)

func _later(seconds: float, action: Callable) -> void:
	var era := _era
	get_tree().create_timer(seconds, false).timeout.connect(func() -> void:
		if is_instance_valid(self) and era == _era and fighting and not _fallen:
			action.call())

# --- розгін ---

func _start_run() -> void:
	_kind = "charge"
	var to := hero.global_position - global_position
	to.y = 0.0
	_run_dir = to.normalized()
	_turn_to(hero.global_position, 1.0)
	_charge_len = clampf(to.length() + 5.0, 10.0, 24.0)
	clip("Idle")
	var marker := CombatVfx.make_line_telegraph(WARNING, _charge_len, CHARGE_HALF * 2.0, "chevrons")
	get_parent().add_child(marker)
	marker.global_position = Vector3(global_position.x, 0.09, global_position.z) + _run_dir * _charge_len * 0.5
	marker.rotation.y = atan2(_run_dir.x, _run_dir.z)
	marker.scale.z = _charge_len
	_markers.append({"node": marker, "total": CHARGE_WARN})
	_impact_in = CHARGE_WARN
	_busy = CHARGE_WARN + 0.05
	AudioManager.play_at(&"boss_roar", global_position, 1.0, 0.9)
	_warn_allies(global_position + _run_dir * _charge_len * 0.5, CHARGE_HALF + 2.0, CHARGE_WARN)
	var era := _era
	get_tree().create_timer(CHARGE_WARN, false).timeout.connect(func() -> void:
		if is_instance_valid(self) and era == _era and _kind == "charge" and not _fallen:
			_run_charge())

func _run_charge() -> void:
	_clear_markers()
	_impact_in = -1.0
	_busy = 0.0
	_run_left = _charge_len
	_run_hit.clear()
	_model.rotation.y = atan2(_run_dir.x, _run_dir.z)
	clip("Charge", 1.2)
	AudioManager.play_at(&"boss_step", global_position, 3.0, 0.8)

func _tick_charge(delta: float) -> void:
	var step := minf(RUN_SPEED * delta, _run_left)
	var before := global_position
	velocity = _run_dir * RUN_SPEED
	move_and_slide()
	var moved := global_position.distance_to(before)
	_run_left -= maxf(moved, 0.0)
	_clamp_to_arena()
	for victim: Node3D in _victims():
		if _run_hit.has(victim):
			continue
		var offset := victim.global_position - global_position
		offset.y = 0.0
		if offset.length() <= CHARGE_HALF + 0.7:
			_run_hit[victim] = true
			if _hit(victim, HIT.charge) and victim.has_method("knock_down"):
				var side := _run_dir.cross(Vector3.UP) * signf(offset.dot(_run_dir.cross(Vector3.UP)))
				victim.call("knock_down", (side + _run_dir * 0.6).normalized() * 11.0, 0.7)
	_shake_camera(0.06)
	# Упёрся: стіна або колона зупинили раніше, ніж відбіг заплановане.
	if moved < step * 0.35:
		_run_left = 0.0
		_crash()
		return
	if _run_left <= 0.05:
		_run_left = 0.0
		_kind = ""
		velocity = Vector3.ZERO
		clip("Idle")
		_wait = 1.2

func _crash() -> void:
	_kind = ""
	velocity = Vector3.ZERO
	_stun_left = STUN_WALL
	clip("Stunned")
	AudioManager.play_at(&"story_crack", global_position, 6.0, 0.7)
	AudioManager.play_at(&"slam", global_position, 6.0, 0.9)
	Fx.puff(get_parent(), global_position + _run_dir * 1.2 + Vector3.UP, Color(0.6, 0.55, 0.5), 5.0, 1.0)
	_shake_camera(0.4)
	stunned.emit()

# --- ланцюги ---

func _update_chains() -> void:
	var chest := global_position + Vector3(0, 2.6, 0)
	for i in anchors.size():
		if i >= _chain_nodes.size() or not is_instance_valid(_chain_nodes[i]):
			continue
		var anchor := anchors[i]
		if not is_instance_valid(anchor) or not anchor.is_alive():
			continue
		var link := _chain_nodes[i] as MultiMeshInstance3D
		var multi := link.multimesh
		var from := anchor.global_position + Vector3(0, 4.15, 0)
		var span := chest - from
		var length := span.length()
		var count := mini(int(length / LINK_STEP), LINK_MAX)
		var dir := span / maxf(length, 0.01)
		var base := Basis.looking_at(dir, Vector3.UP)
		var sag := 0.15 if _stun_left <= 0.0 else 1.2
		var inverse := link.global_transform.affine_inverse()
		multi.visible_instance_count = count
		for k in count:
			var t := (float(k) + 0.5) / float(count)
			var at := from + span * t + Vector3(0, -sag * 4.0 * t * (1.0 - t), 0)
			var turn := base * Basis(Vector3.FORWARD, PI * 0.5 * float(k % 2))
			turn = turn.scaled_local(Vector3(1.0, 1.0, 1.55))
			multi.set_instance_transform(k, inverse * Transform3D(turn, at))
	if _chain_material != null:
		_chain_material.emission_energy_multiplier = 1.5 + 0.8 * sin(_clock * 6.0)

func chains_left() -> int:
	return _chains_left

func is_stunned() -> bool:
	return _stun_left > 0.0
