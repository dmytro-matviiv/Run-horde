extends "res://scripts/story/modes/story_mode.gd"

## ПЕРЕВАЛ СОТНИКА: трьох захисників треба поставити не туди, де кожен гине
## уві сні, а тоді разом відбити дві хвилі.

## [id, ім'я, модель, роль бійця, місце, де гине уві сні].
const MEN := [["archer", "Лучник Остромир", "guard_a", StoryFighter.Role.ARCHER, "rock"],
	["shield", "Щитоносець Витомир", "guard_b", StoryFighter.Role.SHIELD, "edge"],
	["spear", "Списоносець Добрило", "folk_c", StoryFighter.Role.SOLDIER, "gorge"]]
const POSTS := {"rock": ["Скеля", Vector2(-6.0, -1.0)], "gorge": ["Вузина", Vector2(0.0, -6.0)], "edge": ["Край", Vector2(6.0, -0.5)]}
const WAVES := [["berserk", "snow_wolf", "snow_wolf", "berserk"], ["berserk", "berserk", "shaman", "snow_wolf", "snow_wolf", "shaman"]]
const LEVEL := 14

var placed := {}
var _centre := Vector2.ZERO
var _actors := {}
var _fighters: Array = []
var _foes: Array = []
var _fighting := false
var _wave := -1
var _pause := 0.0
var _fallen := 0

func start() -> void:
	_centre = free_at(npc_at(&"captain") + Vector2(0.0, -13.0), 14.0, 4.0)
	var captain := npc_at(&"captain")
	for i in MEN.size():
		var actor := StoryActor.new()
		actor.setup(StoryActor.townsman(String(MEN[i][2])), 1.85)
		add_child(actor)
		actor.global_position = ground(free_at(captain + Vector2(-2.4 + i * 2.4, -2.6), 5.0, 0.6))
		actor.face(ground(captain), true)
		label(String(MEN[i][1]), Vector3(0, 2.25, 0), actor, 34)
		_actors[MEN[i][0]] = actor
	var rock := StoryDecor.textured("rock", 1.4, Color(0.62, 0.66, 0.74))
	for id: String in POSTS:
		var at := _post_at(id)
		for side: float in ([-1.0, 1.0] if id == "gorge" else [-1.0 if id == "rock" else 1.0]):
			var stone := MeshInstance3D.new()
			stone.mesh = StoryDecor.rock_mesh()
			stone.material_override = rock
			stone.scale = Vector3(1.3, 1.8 if id != "edge" else 0.7, 1.3)
			add_child(stone)
			stone.global_position = at + Vector3(side * 2.0, 0.5, 0.0)
		label(String(POSTS[id][0]), at + Vector3.UP * 2.6, null)
		glow(Vector3.ZERO, Color(1.0, 0.8, 0.35, 0.7), 0.008).global_position = at + Vector3.UP * 0.3
		spot("post:" + id, "Поставити воїна", at, 2.2)

func _post_at(id: String) -> Vector3:
	return ground(free_at(_centre + (POSTS[id][1] as Vector2), 4.0, 0.7))

func goal(text: String) -> Array:
	return [ground(_centre) + Vector3.UP * 3.0, text, null]

func interact(node: HavenSpot) -> void:
	if not node.id.begins_with("mode:post:") or _fighting:
		return
	var post := node.id.get_slice(":", 2)
	var options: Array = []
	for man: Array in MEN:
		if not placed.values().has(man[0]):
			options.append([man[0], Loc.t(String(man[1])), false])
	options.append(["later", Loc.t("Не зараз"), false])
	get_tree().paused = true
	hud.choose(Loc.t(String(POSTS[post][0])), Loc.t("Кого поставити тут? Згадай, хто де гине уві сні."), options,
		func(id: String) -> void:
			get_tree().paused = false
			if id != "later":
				place(post, id))

func place(post: String, man: String) -> void:
	if placed.has(post) or placed.values().has(man):
		return
	placed[post] = man
	var actor: StoryActor = _actors[man]
	actor.walk_to(_post_at(post), 4.0, "Jog_Fwd")
	for node: HavenSpot in spots.duplicate():
		if node.id == "mode:post:" + post:
			remove_spot(node)
	AudioManager.play(&"ab_metal", -1.0, -4.0)
	if placed.size() >= MEN.size():
		story.bark("p_ready")
		_pause = 4.0
		_fighting = true

## Сон справджується для того, кого поставили саме туди.
func doomed(post: String) -> bool:
	for man: Array in MEN:
		if man[0] == placed.get(post):
			return man[4] == post
	return false

func _deploy() -> void:
	for post: String in placed:
		for man: Array in MEN:
			if man[0] != placed[post]:
				continue
			var actor: StoryActor = _actors[man[0]]
			var fighter := StoryFighter.new()
			fighter.role = man[3]
			fighter.mortal = doomed(post)
			fighter.max_hp = 90.0 if fighter.mortal else 260.0
			fighter.hp = fighter.max_hp
			fighter.damage = 28.0
			fighter.setup(StoryActor.townsman(String(man[2])), 1.85)
			add_child(fighter)
			fighter.global_position = _post_at(post)
			fighter.active = true
			fighter.fell.connect(func(_who: StoryFighter) -> void:
				_fallen += 1
				story.bark("p_fell"))
			_fighters.append(fighter)
			actor.queue_free()
	_actors.clear()

func _process(delta: float) -> void:
	if finished:
		return
	for actor: StoryActor in _actors.values():
		if is_instance_valid(actor):
			actor.global_position.y = story.streamer.height_at(actor.global_position.x, actor.global_position.z)
	for fighter: StoryFighter in _fighters:
		if is_instance_valid(fighter):
			fighter.global_position.y = story.streamer.height_at(fighter.global_position.x, fighter.global_position.z)
	if not _fighting:
		if away(_centre) < 30.0:
			hud.status(Loc.t("Захисників поставлено: %d з 3") % placed.size(), Color(0.85, 0.92, 1.0), placed.size() / 3.0)
		return
	_foes = _foes.filter(func(foe: Variant) -> bool: return is_instance_valid(foe) and (foe as Enemy3D).is_alive())
	if not _foes.is_empty():
		hud.status(Loc.t("Тримай перевал · хвиля %d з %d · ворогів: %d") % [_wave + 1, WAVES.size(), _foes.size()],
			Color(1.0, 0.82, 0.55), float(_wave) / WAVES.size())
		return
	_pause -= delta
	if _pause > 0.0:
		return
	if _fighters.is_empty():
		_deploy()
	_wave += 1
	if _wave >= WAVES.size():
		_win()
		return
	_pause = 4.0
	story.bark("p_wave")
	AudioManager.play(&"ab_horn")
	var wave: Array = WAVES[_wave]
	for i in wave.size():
		var at := ground(_centre + Vector2(randf_range(-7.0, 7.0), randf_range(-16.0, -12.0)))
		var foe: Enemy3D = story.spawn_foe(String(wave[i]), at, LEVEL)
		if foe != null:
			_foes.append(foe)
			if i % 2 == 0 and not _fighters.is_empty():
				var target: StoryFighter = _fighters[i % _fighters.size()]
				if is_instance_valid(target) and target.is_targetable():
					foe.retarget(target)

func _win() -> void:
	_fighting = false
	Story.flags()["pass_saved"] = MEN.size() - _fallen
	for fighter: StoryFighter in _fighters:
		if is_instance_valid(fighter):
			fighter.active = false
	story.bark("p_all" if _fallen == 0 else "p_some")
	complete()

## Герой упав — розставляємо все заново.
func died() -> void:
	for foe: Variant in _foes:
		if is_instance_valid(foe):
			(foe as Node).queue_free()
	_foes.clear()
	for fighter: Variant in _fighters:
		if is_instance_valid(fighter):
			(fighter as Node).queue_free()
	_fighters.clear()
	for actor: Variant in _actors.values():
		if is_instance_valid(actor):
			(actor as Node).queue_free()
	_actors.clear()
	clear_spots()
	for child: Node in get_children():
		child.queue_free()
	placed.clear()
	_fighting = false
	_wave = -1
	_fallen = 0
	start()

func _exit_tree() -> void:
	super()
	for foe: Variant in _foes:
		if is_instance_valid(foe):
			(foe as Node).queue_free()
