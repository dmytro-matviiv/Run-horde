extends Node

## ПЕРЕБИТІ ЗА ЗАВДАННЯМ НЕ ПОВЕРТАЮТЬСЯ: взяти «Вовки біля загону», перебити всіх, хто вийшов,
## і ще пів хвилини стежити, що нових нема, а табори завдання прибрано.
## Запуск: godot_test.sh res://dev_scripts/world/respawn_probe.tscn

const QUEST := "sh_wolves"

var fails := 0

func _ready() -> void:
	SaveManager.create_character("Пробник", {})
	var world := (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(world)
	for i in 30:
		await get_tree().process_frame
	var spawner: WorldSpawner = world._spawner
	_check(spawner.camps.is_empty(), "без завдань ворогів у світі немає (%d таборів)" % spawner.camps.size())
	QuestBook.accept(QUEST)
	await get_tree().process_frame
	_check(not spawner.camps.is_empty(), "після взяття завдання з'явились табори: %d" % spawner.camps.size())
	var player = world.player
	player.max_hp = 100000.0
	player.current_hp = 100000.0
	var killed := 0
	var rounds := 0
	while rounds < 6 and not spawner.camps.is_empty() and QuestBook.state_of(QUEST) == "active":
		rounds += 1
		var camp: Dictionary = spawner.camps[0]
		var pos: Vector3 = camp.pos
		var beside := pos + Vector3(14, 0, 0)
		player.global_position = Vector3(beside.x, world.streamer.height_at(beside.x, beside.z) + 1.0, beside.z)
		var frames := 0
		while not world.streamer.is_area_ready(player.global_position, 2) and frames < 900:
			await get_tree().physics_frame
			frames += 1
		world._set_safe(false, false)
		for i in 180:
			await get_tree().physics_frame
			if not (camp.alive as Array).is_empty():
				break
		for node in spawner.get_children():
			var enemy := node as Enemy3D
			if enemy != null and enemy.is_alive():
				enemy.take_damage(99999.0)
				killed += 1
		for i in 60:
			await get_tree().physics_frame
	_check(QuestBook.state_of(QUEST) == "ready", "переможено %d — ціль виконано (%s)" % [killed, QuestBook.state_of(QUEST)])
	spawner._clock += WorldSpawner.REINFORCE_AFTER * 4.0
	var reborn := 0
	for i in 1800:
		await get_tree().physics_frame
		var now := 0
		for node in spawner.get_children():
			var enemy := node as Enemy3D
			if enemy != null and enemy.is_alive():
				now += 1
		reborn = maxi(reborn, now)
	_check(reborn == 0 and spawner.camps.is_empty(), "за пів хвилини нікого нового (%d), таборів %d" % [reborn, spawner.camps.size()])
	print("RP: помилок %d" % fails)
	get_tree().quit()

func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
	print("RP %s: %s" % ["ok" if ok else "ПОМИЛКА", what])
