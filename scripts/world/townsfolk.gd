class_name Townsfolk
extends Node3D

## ГОРОДЯНИ ПРИХИСТКУ: ходять вулицями, торгуються біля яток і прилавка Аукціону, гомонять,
## вартові стоять біля брам. Малюються лише ті, хто поруч із героєм (скільки — за якістю графіки),
## а анімація йде лише в тих, кого видно. Крізь них можна пройти — місто не застрягає.

const NPC_DIR := "res://scenes/world/haven/npcs/"
const LOOKS := ["folk_a", "folk_b", "folk_c", "folk_d", "folk_e", "folk_f"]
const SHOW_RADIUS := 30.0
const HIDE_RADIUS := 34.0
const MAX_SHOWN := [5, 11, 18]          # низька / середня / висока якість
const REFRESH := 0.4
const WALK_SPEED := 1.15
const TURN_SPEED := 7.0
const CHAT_RADIUS := 14.0
const CHAT_PAUSE := Vector2(3.0, 6.5)
const BUBBLE_SEC := 3.2

const LINES := {
	"buy": ["Скільки за кошик яблук?", "Дорогувато, поступіться!", "Загорніть оцей горщик.", "Чи свіжі трави?", "А тканина добра?"],
	"talk": ["Чув? Вовки знов біля загону.", "На Аукціоні нині гарні лоти!", "Кажуть, з порталу знову стогін…",
			"Коваль викував диво-меч.", "Староста шукає відважних."],
	"walk": ["Гарного дня!", "Поспішаю на ринок.", "Піду гляну на Аукціон.", "Слава героям Прихистку!", "Ну й погода сьогодні!"],
	"stand": ["Чекаю на друга.", "Гарно в нас біля фонтана.", "Скоро почнуться торги."],
	"guard": ["Брама під охороною.", "За мурами — обережно.", "У місті спокій."],
}

class Citizen:
	var look := ""
	var kind := "spot"                   # "walk" | "spot" | "guard"
	var what := "stand"
	var pos := Vector3.ZERO
	var yaw := 0.0
	var path: PackedVector3Array
	var next := 1
	var step := 1
	var wait := 0.0
	var node: Node3D
	var anim: AnimationPlayer
	var notifier: VisibleOnScreenNotifier3D
	var shown := false

var _player: Node3D
var _people: Array[Citizen] = []
var _scenes := {}
var _refresh := 0.0
var _chat_wait := 2.0
var _bubble: Label3D
var _bubble_time := 0.0
var _speaker: Citizen
var _rng := RandomNumberGenerator.new()

func setup(player: Node3D) -> void:
	_player = player
	_rng.seed = 20261208
	var data: Dictionary = WorldLayoutData.DATA
	var index := 0
	for walk: Array in data.get("folk_walks", []):
		var path := PackedVector3Array()
		for p: Array in walk:
			path.append(Vector3(p[0], p[1], p[2]))
		if path.size() < 2:
			continue
		var c := Citizen.new()
		c.kind = "walk"
		c.what = "walk"
		c.look = LOOKS[index % LOOKS.size()]
		c.path = path
		c.next = 1 + (index % (path.size() - 1))
		c.pos = path[c.next - 1].lerp(path[c.next], _rng.randf())
		_people.append(c)
		index += 1
	for s: Dictionary in data.get("folk_spots", []):
		var c := Citizen.new()
		c.look = LOOKS[(index * 5 + 2) % LOOKS.size()]
		c.what = String(s.what)
		var p: Array = s.pos
		c.pos = Vector3(p[0], p[1], p[2])
		c.yaw = deg_to_rad(float(s.yaw))
		_people.append(c)
		index += 1
	for g: Dictionary in data.get("guard_posts", []):
		var c := Citizen.new()
		c.kind = "guard"
		c.what = "guard"
		c.look = "guard"
		var p: Array = g.pos
		c.pos = Vector3(p[0], p[1], p[2])
		c.yaw = deg_to_rad(float(g.yaw))
		_people.append(c)
	_bubble = Label3D.new()
	_bubble.font_size = 64
	_bubble.pixel_size = 0.0055
	_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bubble.no_depth_test = true
	_bubble.outline_size = 18
	_bubble.modulate = Color(1.0, 0.98, 0.9)
	_bubble.outline_modulate = Color(0.1, 0.06, 0.02, 0.9)
	_bubble.render_priority = 3
	_bubble.outline_render_priority = 2
	_bubble.visible = false
	add_child(_bubble)

## Скільки городян зараз намальовано (для перевірок).
func shown_count() -> int:
	var total := 0
	for c in _people:
		if c.shown:
			total += 1
	return total

func _process(delta: float) -> void:
	if _player == null:
		return
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = REFRESH
		_choose_shown()
	for c in _people:
		if c.shown:
			_live(c, delta)
	_chatter(delta)

## Показати найближчих (не більше межі), решту сховати.
func _choose_shown() -> void:
	var at := _player.global_position
	var near: Array = []
	for c in _people:
		var d := Vector2(c.pos.x - at.x, c.pos.z - at.z).length()
		if d < (HIDE_RADIUS if c.shown else SHOW_RADIUS):
			near.append([d, c])
		elif c.shown:
			_hide(c)
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var limit: int = MAX_SHOWN[clampi(PerfSettings.quality, 0, MAX_SHOWN.size() - 1)]
	for i in near.size():
		var c: Citizen = near[i][1]
		if i < limit:
			_show(c)
		elif c.shown:
			_hide(c)

func _show(c: Citizen) -> void:
	if c.shown:
		return
	if c.node == null:
		var scene: PackedScene = _scenes.get(c.look)
		if scene == null:
			var path := NPC_DIR + c.look + ".scn"
			if not ResourceLoader.exists(path):
				return
			scene = load(path) as PackedScene
			_scenes[c.look] = scene
		c.node = scene.instantiate() as Node3D
		c.anim = c.node.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		c.notifier = VisibleOnScreenNotifier3D.new()
		c.notifier.aabb = AABB(Vector3(-0.6, 0.0, -0.6), Vector3(1.2, 2.1, 1.2))
		c.node.add_child(c.notifier)
		add_child(c.node)
		_apply(c)
		_play(c, _idle_clip(c))
		c.anim.seek(_rng.randf() * 2.0, true)
	c.node.visible = true
	c.node.process_mode = Node.PROCESS_MODE_INHERIT
	c.shown = true

func _hide(c: Citizen) -> void:
	c.shown = false
	if c.node != null:
		c.node.visible = false
		c.node.process_mode = Node.PROCESS_MODE_DISABLED

func _apply(c: Citizen) -> void:
	c.node.global_position = c.pos
	c.node.rotation.y = c.yaw

func _idle_clip(c: Citizen) -> String:
	match c.what:
		"talk":
			return "Idle_Talking"
		"guard":
			return "Idle_FoldArms"
		"buy":
			return "Idle" if int(c.pos.x) % 2 == 0 else "Idle_Talking"
		"stand":
			return "Idle_FoldArms"
	return "Idle"

func _play(c: Citizen, clip: String) -> void:
	if c.anim.has_animation(clip) and c.anim.current_animation != clip:
		c.anim.play(clip, 0.25)

func _live(c: Citizen, delta: float) -> void:
	c.anim.active = c.notifier.is_on_screen()
	PerfSettings.animate_half(c.anim, delta)
	if c.kind != "walk":
		return
	if c.wait > 0.0:
		c.wait -= delta
		if c.wait <= 0.0:
			_play(c, "Walk")
		return
	var target: Vector3 = c.path[c.next]
	var offset := target - c.pos
	var flat := Vector2(offset.x, offset.z)
	# герой на дорозі — зупинитись і почекати
	var to_player := _player.global_position - c.pos
	if Vector2(to_player.x, to_player.z).length() < 0.9 and Vector2(to_player.x, to_player.z).dot(flat) > 0.0:
		_play(c, "Idle")
		return
	var travel := WALK_SPEED * delta
	if flat.length() <= travel:
		c.pos = target
		_advance(c)
	else:
		c.pos += offset * (travel / flat.length())
		_play(c, "Walk")
	c.yaw = lerp_angle(c.yaw, atan2(offset.x, offset.z), minf(delta * TURN_SPEED, 1.0))
	_apply(c)

## Наступна точка прогулянки: замкнене коло крутиться, відрізок — туди й назад із передихом.
func _advance(c: Citizen) -> void:
	var last := c.path.size() - 1
	var loop := c.path[0].distance_to(c.path[last]) < 0.1
	if loop:
		c.next = 1 if c.next >= last else c.next + 1
	else:
		if c.next + c.step > last or c.next + c.step < 0:
			c.step = -c.step
			c.wait = _rng.randf_range(2.0, 6.0)
			_play(c, "Idle")
		c.next += c.step

## Репліки над головами — місто гомонить.
func _chatter(delta: float) -> void:
	if _bubble.visible:
		_bubble_time -= delta
		if _bubble_time <= 0.0 or _speaker == null or not _speaker.shown:
			_bubble.visible = false
		else:
			_bubble.global_position = _speaker.node.global_position + Vector3(0.0, 2.3, 0.0)
		return
	_chat_wait -= delta
	if _chat_wait > 0.0:
		return
	_chat_wait = _rng.randf_range(CHAT_PAUSE.x, CHAT_PAUSE.y)
	var at := _player.global_position
	var around: Array[Citizen] = []
	for c in _people:
		if c.shown and c.pos.distance_to(at) < CHAT_RADIUS:
			around.append(c)
	if around.is_empty():
		return
	_speaker = around[_rng.randi() % around.size()]
	var options: Array = LINES.get(_speaker.what, LINES.walk)
	_bubble.text = options[_rng.randi() % options.size()]
	_bubble.global_position = _speaker.node.global_position + Vector3(0.0, 2.3, 0.0)
	_bubble.visible = true
	_bubble_time = BUBBLE_SEC
