extends Node

## МИРНІ ТВАРИНИ без вікна: кожне стадо з'являється, стоїть на землі в прохідному місці, малюється
## одним шматком (кольори збережені), гуляє мордою вперед і не розбредається; дичина тікає, домашні
## поступаються дорогою. Запуск: godot_test.sh res://dev_scripts/world/fauna_probe.tscn

var _world
var _player
var _fauna: WorldFauna
var _fails := 0

func _check(ok: bool, text: String) -> void:
	if not ok:
		_fails += 1
		print("FN: ПОМИЛКА %s" % text)

func _teleport(spot: Vector2) -> void:
	_player.global_position = Vector3(spot.x, _world.streamer.height_at(spot.x, spot.y) + 0.5, spot.y)
	_player.velocity = Vector3.ZERO

func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func _ready() -> void:
	_world = (load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate()
	add_child(_world)
	for i in 30:
		await get_tree().process_frame
	_player = _world.player
	_fauna = _world.get_node("Fauna")
	PerfSettings.quality = PerfSettings.Quality.HIGH
	var nav := WorldNav.shared()
	var palettes := {}
	var only := ""   # herd=<id> — лише одне стадо
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("herd="):
			only = arg.get_slice("=", 1)
	for herd: Dictionary in WorldFauna.HERDS:
		if only != "" and herd.id != only:
			continue
		var spot: Vector2 = herd.at + Vector2(0, float(herd.r) + 13.0)
		_teleport(spot)
		await _frames(60)
		var animals: Array = _fauna.animals_of(herd.id)
		var wanted := 0
		for entry: Array in herd.who:
			wanted += int(entry[2])
		_check(animals.size() == wanted, "%s: тварин %d з %d" % [herd.id, animals.size(), wanted])
		var states := {}
		var moved := 0.0
		var far := 0.0
		var sideways := 0
		var walking := 0
		var last := {}
		for animal: Dictionary in animals:
			var node: Node3D = animal.node
			var at := Vector2(node.position.x, node.position.z)
			_check(nav.point_clear(at.x, at.y), "%s: %s стоїть у стіні %s" % [herd.id, node.name, at])
			_check(absf(node.position.y - _world.streamer.height_at(at.x, at.y)) < 0.05, "%s: %s не на землі" % [herd.id, node.name])
			for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
				_check(mesh.mesh.get_surface_count() == 1, "%s: %s шматків %d" % [herd.id, node.name, mesh.mesh.get_surface_count()])
				var colors: PackedColorArray = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] if mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] != null else PackedColorArray()
				var seen := {}
				for color in colors:
					seen[color.to_html(false)] = true
				palettes[String(node.name).get_slice("_", 0)] = seen.keys()
			var anim: AnimationPlayer = animal.anim
			_check(anim != null, "%s: %s без анімацій" % [herd.id, node.name])
			if anim != null:
				for clip: String in ["Idle", "Walk", "Gallop", "Eating", "Idle_2"]:
					if not anim.has_animation(clip):
						palettes["немає кліпу %s у %s" % [clip, String(node.name).get_slice("_", 0)]] = true
			last[node] = at
		for i in 900:
			await get_tree().physics_frame
			for animal: Dictionary in _fauna.animals_of(herd.id):
				var node: Node3D = animal.node
				var at := Vector2(node.position.x, node.position.z)
				var step: Vector2 = at - last.get(node, at)
				last[node] = at
				states[animal.state] = int(states.get(animal.state, 0)) + 1
				moved += step.length()
				far = maxf(far, at.distance_to(herd.at) - float(herd.r))
				if step.length() > 0.008:
					walking += 1
					var nose := Vector2(sin(node.rotation.y), cos(node.rotation.y))
					if absf(nose.angle_to(step)) > deg_to_rad(60):
						sideways += 1
		_check(far < float(herd.r) * 1.3 + 0.5, "%s: відійшли на %.1f м за межі" % [herd.id, far])
		_check(moved > 1.0, "%s: ніхто не ходить" % herd.id)
		_check(walking == 0 or sideways < walking * 0.12, "%s: боком %d з %d кадрів ходи" % [herd.id, sideways, walking])
		print("FN: %-14s тварин %d, пройшли %.0f м, боком %d/%d, стани %s" % [herd.id, animals.size(), moved, sideways, walking, states])
		# герой підходить упритул
		var first: Node3D = _fauna.animals_of(herd.id)[0].node if not _fauna.animals_of(herd.id).is_empty() else null
		if first != null:
			var at := Vector2(first.position.x, first.position.z)
			var near := at + Vector2(0.9 if not herd.get("shy", false) else 5.0, 0.0)
			_teleport(near)
			var before := at.distance_to(near)
			await _frames(90)
			var after := Vector2(first.position.x, first.position.z).distance_to(near)
			var hero := Vector2(_player.global_position.x, _player.global_position.z)
			print("FN:   %s герой поруч: було %.1f м, стало %.1f м (герой зсунувся на %.1f м, стан %s, тварина %s)" % [
				herd.id, before, after, hero.distance_to(near), _fauna.animals_of(herd.id)[0].state, at])
			_check(after > before + 0.3, "%s: не відходять від героя" % herd.id)
	for key in palettes:
		print("FN: кольори/кліпи %s: %s" % [key, palettes[key]])
	PerfSettings.quality = PerfSettings.Quality.LOW
	_teleport(Vector2(5, 80))
	await _frames(240)
	_check(_fauna.alive_count() <= 8, "низька якість: тварин %d (не більше 8)" % _fauna.alive_count())
	print("FN: низька якість, біля площі тварин %d" % _fauna.alive_count())
	print("FN: помилок %d" % _fails)
	get_tree().quit()
