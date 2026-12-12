extends Node

## Велика смуга боса у відкритому світі: з'являється, коли бос (або іменний ворог
## завдання) напав, показує ім'я й здоров'я і зникає після перемоги.

var _fails := 0

func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("BB: ПОМИЛКА — %s" % what)

func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func _ready() -> void:
	var world := (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(world)
	for i in 30:
		await get_tree().process_frame
	var at := Vector3(0, 0, 150)
	world.player.global_position = Vector3(at.x, world.streamer.height_at(at.x, at.z) + 1.5, at.z)
	var waited := 0
	while not world.streamer.is_area_ready(world.player.global_position, 2) and waited < 600:
		await get_tree().physics_frame
		waited += 1
	world._set_safe(false, false)
	world.player._invulnerable_left = 600.0
	var spawner: WorldSpawner = world._spawner
	var bar: BossBar = world._boss_bar
	_check(not bar.visible, "смуга видна без боса")
	var boss := spawner.spawn_mob("bone_lord", at + Vector3(3, 0, 3), 4, at, true)
	_check(boss != null, "бос не з'явився")
	await _frames(240)
	_check(boss.is_aggro(), "бос не напав")
	_check(bar.visible, "смуга боса не показалась")
	_check(bar._name.text == Loc.t(boss.display_name) and bar._name.text != "", "у смузі не те ім'я: «%s»" % bar._name.text)
	boss.take_damage(boss.max_hp * 0.4)
	await _frames(20)
	_check(bar._bar.value < 0.9, "смуга не зменшилась (%.2f)" % bar._bar.value)
	print("BB: бос «%s», смуга %.2f" % [bar._name.text, bar._bar.value])
	for i in 8:
		if is_instance_valid(boss) and boss.is_alive():
			boss.take_damage(999999.0)
			await _frames(90)
	print("BB: позначок фаз %d" % bar._ticks.get_child_count())
	print("BB: після удару: живий %s, hp %.1f, у групі %d, смуга %s «%s»" % [boss.is_alive() if is_instance_valid(boss) else false,
		boss.current_hp if is_instance_valid(boss) else -1.0, get_tree().get_nodes_in_group(&"big_bar").size(), bar.visible, bar._name.text])
	_check(not bar.visible, "смуга лишилась після смерті боса")
	# Іменний ворог завдання — теж із великою смугою.
	var named: Dictionary = WorldMobs.definition("wolf")
	named["name"] = "Сірий Ватаг"
	var enemy := spawner.spawn_mob("wolf", at + Vector3(-3, 0, 2), 2, at, false,
		{"definition": named, "elite": true, "big_bar": true})
	await _frames(240)
	_check(enemy.is_aggro() and bar.visible, "іменний ворог без великої смуги")
	enemy.take_damage(999999.0)
	await _frames(30)
	var plain := spawner.spawn_mob("wolf", at + Vector3(3, 0, -2), 2, at)
	await _frames(240)
	_check(plain.is_aggro() and not bar.visible, "звичайний ворог не повинен мати великої смуги")
	print("BB: помилок %d" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)
