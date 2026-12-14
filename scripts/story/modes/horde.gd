extends "res://scripts/story/modes/story_mode.gd"

## НЕСКІНЧЕННА «ОРДА» (після перемоги над Вієм): хвиля за хвилею біля брами,
## кожна сильніша. Рекорд зберігається.

const MOBS := ["orc", "skeleton", "orc_pyro", "ghost", "bandit", "iron_golem", "berserk", "shaman"]

var wave := 0
var running := false
var _gate := ""
var _foes: Array = []
var _pause := 0.0
var _far := 0.0

func start() -> void:
	var at := free_at(StoryWorld.statue_point() + Vector2(-6.0, -7.0), 10.0, 1.6)
	var base := ground(at)
	var holder := Node3D.new()
	add_child(holder)
	holder.global_position = base
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.25, 0.22, 0.24)
	iron.metallic = 0.7
	iron.roughness = 0.5
	box(Vector3(0.14, 2.6, 0.14), Vector3(0, 1.3, 0), iron, holder)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.55, 0.1, 0.1)
	box(Vector3(0.9, 1.0, 0.05), Vector3(0.52, 2.0, 0), cloth, holder)
	lamp(Vector3(0, 2.8, 0), Color(1.0, 0.4, 0.25), 1.6, 5.0, holder)
	label("Орда", Vector3(0, 3.2, 0), holder, 52)
	spot("horde", "Орда: битися без кінця", base, 2.0)

static func best() -> int:
	return int(Story.flags().get("horde_best", 0))

func interact(node: HavenSpot) -> void:
	if node.id != "mode:horde" or running:
		return
	var options: Array = []
	for id: String in StoryWorld.GATES:
		options.append([id, Loc.t(String(StoryWorld.GATES[id].title)), false])
	options.append(["later", Loc.t("Не зараз"), false])
	get_tree().paused = true
	hud.choose(Loc.t("Орда"), Loc.t("Хвилі не закінчуються. Твій рекорд: %d. Яку браму тримаєш?") % best(), options,
		func(id: String) -> void:
			get_tree().paused = false
			if id != "later":
				begin(id))

func begin(id: String) -> void:
	_gate = id
	wave = 0
	running = true
	_pause = 3.0
	_far = 0.0
	story.toast(Loc.t("Біжи: %s. Орда вже близько!") % Loc.t(String(StoryWorld.GATES[id].title)), Color(1.0, 0.7, 0.5))
	AudioManager.play(&"ab_horn")

func _process(delta: float) -> void:
	if not running:
		return
	var data: Dictionary = StoryWorld.GATES[_gate]
	var centre: Vector2 = data.at
	_foes = _foes.filter(func(foe: Variant) -> bool: return is_instance_valid(foe) and (foe as Enemy3D).is_alive())
	var gap := away(centre)
	if wave == 0 and gap > 20.0:
		hud.status(Loc.t("До брами: %d м") % int(gap), Color(1.0, 0.8, 0.55))
		return
	if gap > 45.0:
		_far += delta
		hud.status(Loc.t("Повертайся до брами!"), Color(1.0, 0.5, 0.4))
		if _far > 10.0:
			end()
		return
	_far = 0.0
	if not _foes.is_empty():
		hud.status(Loc.t("Орда · хвиля %d · ворогів: %d · рекорд: %d") % [wave, _foes.size(), best()], Color(1.0, 0.82, 0.55))
		return
	_pause -= delta
	if _pause > 0.0:
		return
	if wave > 0:
		_reward()
	wave += 1
	_pause = 4.0
	_spawn()

func _spawn() -> void:
	var data: Dictionary = StoryWorld.GATES[_gate]
	var out: Vector2 = data.out
	var side := Vector2(-out.y, out.x)
	var count := mini(4 + wave, 14)
	var kinds := mini(2 + wave / 2, MOBS.size())
	var stronger := 1.0 + 0.12 * maxf(wave - 4.0, 0.0)
	for i in count:
		var at: Vector2 = (data.at as Vector2) + out * randf_range(12.0, 19.0) + side * randf_range(-9.0, 9.0)
		var foe: Enemy3D = story.spawn_foe(String(MOBS[(i + wave) % kinds]), ground(at), mini(8 + wave, 14))
		if foe == null:
			continue
		foe.max_hp *= stronger
		foe.current_hp = foe.max_hp
		foe.hunting = true
		foe.retarget(player)
		_foes.append(foe)
	AudioManager.play(&"ab_horn", -1.0, -4.0)

func _reward() -> void:
	var gold := 40 * wave
	GameState.add_gold(gold)
	if wave % 5 == 0:
		GameState.add_gems(5)
	if wave > best():
		Story.flags()["horde_best"] = wave
	SaveManager.save_game()
	story.toast(Loc.t("Хвилю %d відбито: +%d золота") % [wave, gold], UiTheme.GOLD)

func end() -> void:
	if not running:
		return
	running = false
	hud.hide_status()
	for foe: Variant in _foes:
		if is_instance_valid(foe):
			(foe as Node).queue_free()
	_foes.clear()
	story.toast(Loc.t("Орда: відбито хвиль — %d. Рекорд: %d") % [maxi(wave - 1, 0), best()], Color(1.0, 0.85, 0.6))

func died() -> void:
	end()
