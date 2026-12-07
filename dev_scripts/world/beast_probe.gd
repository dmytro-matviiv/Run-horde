extends Node

## ПОВАДКИ ЗВІРІВ без вікна: лисиці, вовки й вожак у відкритому світі. Перевіряє, що вони біжать
## мордою вперед (а не боком), стрибають, кусають, відбігають по колу, виють, а в спокої пасуться.
## Запуск: godot_test.sh res://dev_scripts/world/beast_probe.tscn

const NAMES := ["NONE", "HOWL", "CROUCH", "LEAP", "AFTER_BITE", "CIRCLE"]

var _states := {}
var _clips := {}
var _sideways := 0
var _moving := 0
var _worst_y := 0.0
var _made: Array = []

func _ready() -> void:
	var world := (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(world)
	for i in 30:
		await get_tree().process_frame
	var at := Vector3(0, 0, 150)
	var player = world.player
	player.global_position = Vector3(at.x, world.streamer.height_at(at.x, at.z) + 1.0, at.z)
	player.velocity = Vector3.ZERO
	var frames := 0
	while not world.streamer.is_area_ready(player.global_position, 2) and frames < 600:
		await get_tree().physics_frame
		frames += 1
	var spawner: WorldSpawner = world._spawner
	world._set_safe(false, false)
	player.max_hp = 100000.0
	player.current_hp = 100000.0
	var spots := [["fox", Vector3(6, 0, 3)], ["fox", Vector3(-5, 0, 6)], ["wolf", Vector3(8, 0, -4)],
		["wolf", Vector3(-8, 0, -3)], ["alpha_wolf", Vector3(1, 0, 11)]]
	for spot: Array in spots:
		var where: Vector3 = at + spot[1]
		var enemy := spawner.spawn_mob(spot[0], where, 2, where)
		if enemy != null:
			_made.append(enemy)
	print("BP: з'явилось %d" % _made.size())
	var hp: float = player.current_hp
	for i in 1200:
		await get_tree().physics_frame
		_watch(player)
	print("BP: бій 20 с, шкода по герою %.0f" % (hp - player.current_hp))
	_report("бій")
	# герой далеко: звірі повертаються, лікуються й пасуться
	var away := at + Vector3(0, 0, 45)
	player.global_position = Vector3(away.x, world.streamer.height_at(away.x, away.z) + 1.0, away.z)
	player.velocity = Vector3.ZERO
	for i in 600:
		await get_tree().physics_frame
	_states.clear()
	_clips.clear()
	_sideways = 0
	_moving = 0
	_worst_y = 0.0
	var start := {}
	for enemy: Enemy3D in _made:
		if is_instance_valid(enemy):
			start[enemy] = enemy.global_position
	for i in 1500:
		await get_tree().physics_frame
		_watch(player)
	_report("спокій 25 с")
	for enemy: Enemy3D in _made:
		if is_instance_valid(enemy):
			print("BP:   %s відійшов від свого місця на %.1f м, в погоні %s" % [enemy.definition.name,
				Vector2(enemy.global_position.x - enemy.home.x, enemy.global_position.z - enemy.home.z).length(), enemy.is_aggro()])
	_howl_check()
	get_tree().quit()

func _watch(player: Node3D) -> void:
	for enemy: Enemy3D in _made:
		if not is_instance_valid(enemy) or not enemy.is_alive():
			continue
		for ability in enemy.abilities:
			if ability.id == "beast":
				var name: String = NAMES[ability._state]
				_states[name] = int(_states.get(name, 0)) + 1
		if enemy._animation != null:
			var clip: String = enemy._animation.current_animation
			_clips[clip] = int(_clips.get(clip, 0)) + 1
		var last: Vector3 = enemy.get_meta(&"last", enemy.global_position)
		var step := enemy.global_position - last
		step.y = 0.0
		enemy.set_meta(&"last", enemy.global_position)
		var speed := step.length() * Engine.physics_ticks_per_second
		if speed > 1.0 and speed < 20.0 and enemy._knockback.is_zero_approx():
			_moving += 1
			if enemy.model_forward().angle_to(step.normalized()) > deg_to_rad(60.0):
				_sideways += 1
		if enemy.get_meta(&"leaping", false) == false:
			var ground: float = enemy.floor_y(enemy.global_position)
			var state := 0
			for ability in enemy.abilities:
				if ability.id == "beast":
					state = ability._state
			if state != 3:
				_worst_y = maxf(_worst_y, absf(enemy.global_position.y - ground))

func _report(title: String) -> void:
	print("BP [%s]: стани (кадри) %s" % [title, str(_states)])
	print("BP [%s]: анімації (кадри) %s" % [title, str(_clips)])
	print("BP [%s]: рухались %d кадрів, з них боком/задом %d; найбільше відставання від землі %.2f м" % [title, _moving, _sideways, _worst_y])

func _howl_check() -> void:
	for enemy: Enemy3D in _made:
		if not is_instance_valid(enemy) or not String(enemy.definition.name).begins_with("Вовк"):
			continue
		var skeleton := enemy.model_node().find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var animation := enemy._animation as AnimationPlayer
		var made := load("res://scenes/dungeon/abilities/beast_ability.gd").make_howl(enemy.model_node()) as bool
		var head := skeleton.find_bone("Head")
		var line := "BP: виття створено %s;" % made
		for pair: Array in [["Idle", 0.0], ["Howl", 0.7]]:
			animation.play(pair[0])
			animation.seek(pair[1], true)
			var neck := skeleton.get_bone_global_pose(skeleton.find_bone("Neck1")).origin
			var pos := skeleton.get_bone_global_pose(head).origin
			var nose := skeleton.get_bone_global_pose(head).basis.y.normalized()
			line += " %s: голова над шиєю %.2f, вперед %.2f, набік %.2f, вісь голови (%.2f, %.2f, %.2f);" % [pair[0],
				pos.y - neck.y, pos.z - neck.z, pos.x - neck.x, nose.x, nose.y, nose.z]
		print(line)
		return
