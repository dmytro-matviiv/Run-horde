extends Node

## ФОРМИ ДРУЇДА без вікна: нові ведмідь і Фенрір — анімації, повтор ходи, біг мордою вперед,
## удари, прийоми (удар з дибки, розбіг, наскок, виття, зграя), смерть і воскресіння.
## Запуск: godot_test.sh res://dev_scripts/world/form_probe.tscn

var _player
var _world
var _fails := 0

func _check(ok: bool, text: String) -> void:
	if not ok:
		_fails += 1
	print("FP: %s %s" % ["OK " if ok else "ПОМИЛКА", text])

func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func _clip() -> String:
	var anim: AnimationPlayer = _player._form_anim
	return "" if anim == null else String(anim.current_animation)

func _ready() -> void:
	_world = (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(_world)
	for i in 30:
		await get_tree().process_frame
	var at := Vector3(0, 0, 150)
	_player = _world.player
	_player.global_position = Vector3(at.x, _world.streamer.height_at(at.x, at.z) + 1.0, at.z)
	var waited := 0
	while not _world.streamer.is_area_ready(_player.global_position, 2) and waited < 600:
		await get_tree().physics_frame
		waited += 1
	_world._set_safe(false, false)
	_player.max_hp = 100000.0
	_player.current_hp = 100000.0
	for kind: StringName in [&"bear", &"fenrir"]:
		await _try_form(kind, at)
	await _try_death(at)
	print("FP: помилок %d" % _fails)
	get_tree().quit()

func _try_form(kind: StringName, at: Vector3) -> void:
	_player.global_position = Vector3(at.x, _world.streamer.height_at(at.x, at.z) + 0.2, at.z)
	_player.velocity = Vector3.ZERO
	_player.world_move = Vector3.ZERO
	_player.toggle_form(kind)
	var anim: AnimationPlayer = _player._form_anim
	_check(anim != null, "%s: є анімації" % kind)
	if anim == null:
		return
	var mesh: MeshInstance3D = _player._form_model.find_children("*", "MeshInstance3D", true, false).front()
	print("FP: %s модель %.2f м заввишки, кліпи %s" % [kind, mesh.get_aabb().size.y, anim.get_animation_list()])
	for need: String in ["Idle", "Walk", "Gallop", "Attack_Bite", "Attack_Swipe", "Attack_Swipe2", "Attack_Heavy",
			"Pounce", "Howl", "Death"]:
		_check(anim.has_animation(need), "%s: кліп %s" % [kind, need])
	for loop: String in ["Idle", "Walk", "Gallop"]:
		_check(anim.get_animation(loop).loop_mode == Animation.LOOP_LINEAR, "%s: %s по колу" % [kind, loop])
	# Від людини не лишається нічого, крім смужки здоров'я (плоскі квадрати).
	var stray := 0
	for node: MeshInstance3D in _player.find_children("*", "MeshInstance3D", true, false):
		if node.is_visible_in_tree() and not _player._form_model.is_ancestor_of(node) and not node.mesh is QuadMesh:
			stray += 1
	_check(stray == 0, "%s: зайвих сіток людини не видно (%d)" % [kind, stray])
	await _frames(4)
	_check(_clip() == "Howl", "%s: виття при перетворенні (зараз %s)" % [kind, _clip()])
	await _frames(70)
	_check(_clip() == "Idle", "%s: після виття стоїть (зараз %s)" % [kind, _clip()])
	# біг: у кожен бік морда туди, куди біжить
	var worst := 0.0
	for direction: Vector3 in [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 0, -1)]:
		_player.world_move = direction
		await _frames(30)
		var flat := Vector2(_player.velocity.x, _player.velocity.z)
		var nose := Vector2(sin(_player._facing_angle), cos(_player._facing_angle))
		if flat.length() > 0.5:
			worst = maxf(worst, rad_to_deg(absf(nose.angle_to(flat))))
	_check(_clip() == "Gallop", "%s: на повному ходу галоп (зараз %s, швидкість %.1f, темп %.2f)" % [kind, _clip(),
		Vector2(_player.velocity.x, _player.velocity.z).length(), anim.speed_scale])
	_check(worst < 25.0, "%s: біжить мордою вперед (найбільше відхилення %.0f°)" % [kind, worst])
	_player.world_move = Vector3(0.25, 0, 0)
	await _frames(30)
	_check(_clip() == "Walk", "%s: помалу — крок (зараз %s, темп %.2f)" % [kind, _clip(), anim.speed_scale])
	_player.world_move = Vector3.ZERO
	await _frames(20)
	# бій: вороги поряд, удари по черзі
	var spawner = _world._spawner
	var here: Vector3 = _player.global_position
	var foes: Array = []
	for offset: Vector3 in [Vector3(0, 0, 1.8), Vector3(1.4, 0, 1.4), Vector3(-1.4, 0, 1.4)]:
		var enemy = spawner.spawn_mob("wolf", here + offset, 3, here + offset)
		if enemy != null:
			enemy.max_hp = 100000.0
			enemy.current_hp = 100000.0
			foes.append(enemy)
	_player.face_direction(Vector3(0, 0, 1))
	var seen := {}
	for i in 200:
		if i % 20 == 0:
			_player.attack()
		await get_tree().physics_frame
		seen[_clip()] = int(seen.get(_clip(), 0)) + 1
	print("FP: %s кліпи в бою %s" % [kind, seen])
	_check(seen.has("Attack_Swipe") and seen.has("Attack_Swipe2"), "%s: удари лапами по черзі" % kind)
	if kind == &"fenrir":
		_check(seen.has("Attack_Bite"), "fenrir: укуси")
	var skills: Array = ["paw_swipe", "bear_charge"] if kind == &"bear" else ["rend", "pounce", "moon_howl", "spirit_pack"]
	for skill_id: String in skills:
		await _try_skill(kind, skill_id, foes)
	for enemy in foes:
		if is_instance_valid(enemy):
			enemy.queue_free()
	_player.toggle_form(kind)
	_check(_player.form == &"", "%s: назад у людину" % kind)
	await _frames(30)

func _try_skill(kind: StringName, skill_id: String, foes: Array) -> void:
	await _frames(60)
	var here: Vector3 = _player.global_position
	for i in foes.size():
		var enemy = foes[i]
		if is_instance_valid(enemy):
			var offset: Vector3 = [Vector3(0, 0, 1.8), Vector3(1.4, 0, 1.4), Vector3(-1.4, 0, 1.4)][i]
			if skill_id == "bear_charge" or skill_id == "pounce":
				offset = Vector3(offset.x, 0, offset.z + 4.0)
			enemy.global_position = here + offset
	var skill: HeroSkill3D = Skills3D.create_skill(StringName(skill_id))
	_player._skills.append(skill)
	_player.face_direction(Vector3(0, 0, 1))
	var damage_before: float = _total(foes)
	var used: bool = skill.try_use(_player)
	var seen := {}
	var first_hit := -1
	for i in 90:
		await get_tree().physics_frame
		seen[_clip()] = int(seen.get(_clip(), 0)) + 1
		if first_hit < 0 and _total(foes) < damage_before - 0.5:
			first_hit = i
	var packs := 0
	if skill_id == "spirit_pack":
		packs = skill._wolves.size()
		var heights := []
		for entry in skill._wolves:
			var wolf: Node3D = entry[0]
			heights.append("%.2f (земля %.2f)" % [wolf.global_position.y, _world.streamer.height_at(wolf.global_position.x, wolf.global_position.z)])
			var wolf_anim: AnimationPlayer = entry[2]
			_check(wolf_anim != null and wolf_anim.current_animation != "", "вовк зі зграї анімований (%s)" % (wolf_anim.current_animation if wolf_anim != null else "нема"))
		print("FP: зграя висота %s" % [heights])
	print("FP: %s/%s спрацювало %s, кліпи %s, шкода з кадру %d%s" % [kind, skill_id, used, seen, first_hit,
		"" if packs == 0 else ", вовків %d" % packs])
	_check(used, "%s спрацювало" % skill_id)
	match skill_id:
		"paw_swipe":
			_check(seen.has("Attack_Heavy") and first_hit >= 18 and first_hit <= 32, "удар з дибки б'є в мить приземлення лап")
		"bear_charge":
			_check(seen.has("Gallop") and seen.has("Attack_Swipe"), "розбіг: галоп і удар")
		"pounce":
			_check(seen.has("Pounce") and seen.has("Attack_Swipe"), "наскок: стрибок і серія")
		"rend":
			_check(seen.has("Attack_Bite"), "кровотік: укус")
		"moon_howl", "spirit_pack":
			_check(seen.has("Howl"), "%s: виття" % skill_id)
	if skill_id == "spirit_pack":
		skill._clear()
	_player._skills.erase(skill)

func _total(foes: Array) -> float:
	var sum := 0.0
	for enemy in foes:
		if is_instance_valid(enemy):
			sum += enemy.current_hp
	return sum

func _try_death(at: Vector3) -> void:
	_player.global_position = Vector3(at.x, _world.streamer.height_at(at.x, at.z) + 0.2, at.z)
	_player.toggle_form(&"bear")
	await _frames(70)
	_player._die()
	await _frames(40)
	var anim: AnimationPlayer = _player._form_anim
	_check(anim != null and (anim.current_animation == "Death" or anim.assigned_animation == "Death"), "ведмідь падає, коли гине")
	_player.revive(1.0, 1.0)
	await _frames(20)
	_check(_clip() == "Idle" or _clip() == "Walk" or _clip() == "Gallop", "після воскресіння знову на ногах (%s)" % _clip())
