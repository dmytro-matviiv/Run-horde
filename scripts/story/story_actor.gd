class_name StoryActor
extends CharacterBody3D

## Актор сюжетної сцени: модель (персонаж, житель чи чудовисько) з
## анімаціями, ходить у точку, повертається, б'є, падає. Союзники в бою —
## спадкоємець StoryFighter.

const CLIP_DIR := "res://assets/animations/character/"
const LOOPED := ["Idle", "Idle_Shield", "Idle_Talking", "Idle_FoldArms", "Idle_Lantern", "Sword_Idle",
	"Spell_Simple_Idle", "Pistol_Aim_Neutral", "Walk", "Jog_Fwd", "Sprint", "Dance"]

var model: Node3D
var anim: AnimationPlayer
var display_name := ""
## Висота (для написів і прицілу камери).
var height := 1.85
var idle_clip := "Idle"

var _goal := Vector3.INF
var _goal_speed := 3.0
var _goal_clip := "Jog_Fwd"
var _face_yaw := 0.0
var _one_shot_left := 0.0
var _down := false
## Анімацію крутимо самі: поза кадром її не рахуємо, а на слабкому телефоні
## решту оновлюємо через кадр (кожне оновлення скелета — це перерахунок усіх
## вершин броні, а героїв, вартових і ворогів у бою десятки).
var _on_screen := true
var _anim_time := 0.0
var _anim_frame := 0

signal arrived

## Персонаж зі створених частин (як герой гравця).
static func character(look: Dictionary, gear: Dictionary = {}) -> Node3D:
	var built := CharacterBuilder.build(look, gear)
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	built.add_child(player)
	player.root_node = NodePath("..")
	var library := AnimationLibrary.new()
	var dir := DirAccess.open(CLIP_DIR)
	if dir != null:
		for file in dir.get_files():
			var clip_file := file.trim_suffix(".remap")
			if clip_file.ends_with(".res"):
				library.add_animation(clip_file.get_basename(), load(CLIP_DIR + clip_file))
	player.add_animation_library(&"", library)
	return built

## Житель Прихистку (одна сітка — дешево для натовпу) з бойовими рухами.
static func townsman(id: String) -> Node3D:
	var path := "res://scenes/world/haven/npcs/%s.scn" % id
	var built := (load(path) as PackedScene).instantiate() as Node3D
	var player := built.get_node("AnimationPlayer") as AnimationPlayer
	player.autoplay = ""
	var library := AnimationLibrary.new()
	for clip: String in ["Sword_Attack", "Sword_Regular_A", "Sword_Regular_B", "Death01", "Hit_Chest", "Roll",
			"Shield_OneShot", "Sword_Block", "Jog_Fwd", "Idle", "Sword_Idle", "Walk"]:
		library.add_animation(clip, load(CLIP_DIR + clip + ".res"))
	player.add_animation_library(&"war", library)
	return built

func setup(body: Node3D, body_height: float = 1.85) -> void:
	height = body_height
	collision_layer = 0
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = maxf(height * 0.9, 0.7)
	shape.shape = capsule
	shape.position = Vector3(0, capsule.height * 0.5, 0)
	add_child(shape)
	model = body
	add_child(model)
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		anim = players[0]
		anim.animation_finished.connect(_on_clip_finished)
		anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_add_screen_notifier()
	for clip in LOOPED:
		var name := _clip(clip)
		if name != "":
			anim.get_animation(name).loop_mode = Animation.LOOP_LINEAR
	play(idle_clip)

## Відеокарта й так знає, що потрапляє в кадр; цей вузол просто повідомляє нам.
func _add_screen_notifier() -> void:
	var notifier := VisibleOnScreenNotifier3D.new()
	notifier.aabb = AABB(Vector3(-1.0, 0.0, -1.0), Vector3(2.0, height + 0.6, 2.0))
	notifier.screen_entered.connect(func() -> void: _on_screen = true)
	notifier.screen_exited.connect(func() -> void: _on_screen = false)
	add_child(notifier)

func _process(delta: float) -> void:
	if anim == null:
		return
	# Невидимого не анімуємо: час накопичується й "доганяється" одним кроком.
	_anim_time += delta
	if not _on_screen:
		return
	if PerfSettings.quality == PerfSettings.Quality.LOW:
		_anim_frame += 1
		if _anim_frame % 2 != 0:
			return
	anim.advance(_anim_time)
	_anim_time = 0.0

## Назва кліпу з урахуванням бібліотеки жителя ("war/...").
func _clip(clip: String) -> String:
	if anim == null:
		return ""
	if anim.has_animation("war/" + clip):
		return "war/" + clip
	if anim.has_animation(clip):
		return clip
	return ""

func play(clip: String, blend: float = 0.2, speed: float = 1.0) -> float:
	var name := _clip(clip)
	if name == "":
		return 0.0
	if anim.current_animation != name or anim.get_animation(name).loop_mode == Animation.LOOP_NONE:
		anim.play(name, blend, speed)
	return anim.get_animation(name).length / maxf(speed, 0.01)

## Разовий рух (удар, перекат, смерть): поки триває, хода й стійка не перебивають.
func act(clip: String, speed: float = 1.0, blend: float = 0.12) -> float:
	var name := _clip(clip)
	if name == "":
		return 0.0
	anim.stop()
	anim.play(name, blend, speed)
	_one_shot_left = anim.get_animation(name).length / maxf(speed, 0.01)
	return _one_shot_left

func is_acting() -> bool:
	return _one_shot_left > 0.0

func _on_clip_finished(_name: StringName) -> void:
	if not _down:
		_one_shot_left = 0.0
		play(idle_clip)

# --- рух для сцен ---

## Дійти в точку (для сцен і перегрупувань).
func walk_to(point: Vector3, speed: float = 3.2, clip: String = "Jog_Fwd") -> void:
	_goal = point
	_goal_speed = speed
	_goal_clip = clip

func stop() -> void:
	_goal = Vector3.INF
	velocity = Vector3.ZERO

func is_walking() -> bool:
	return _goal != Vector3.INF

func place(point: Vector3, look: Vector3 = Vector3.INF) -> void:
	stop()
	global_position = point
	if look != Vector3.INF:
		face(look, true)

## Дивитись на точку (instant — без повороту).
func face(point: Vector3, instant: bool = false) -> void:
	var to := point - global_position
	to.y = 0.0
	if to.length() < 0.05:
		return
	_face_yaw = atan2(to.x, to.z)
	if instant and model != null:
		model.rotation.y = _face_yaw

func fall_down() -> void:
	_down = true
	stop()
	act("Death01", 1.0)

func get_up() -> void:
	_down = false
	_one_shot_left = 0.0
	play(idle_clip, 0.35)

func is_down() -> bool:
	return _down

func _physics_process(delta: float) -> void:
	_walk_step(delta)

## Крок до заданої точки, поворот і вибір стійки. true — ще йде.
func _walk_step(delta: float) -> bool:
	if _one_shot_left > 0.0 and not _down:
		_one_shot_left -= delta
		if _one_shot_left <= 0.0:
			play(idle_clip)
	var moving := false
	if _goal != Vector3.INF and not _down:
		var to := _goal - global_position
		to.y = 0.0
		if to.length() < 0.15:
			_goal = Vector3.INF
			velocity = Vector3.ZERO
			play(idle_clip)
			arrived.emit()
		else:
			var direction := to.normalized()
			velocity = direction * _goal_speed
			_face_yaw = atan2(direction.x, direction.z)
			if _one_shot_left <= 0.0:
				play(_goal_clip)
			moving = true
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	if model != null and not _down:
		model.rotation.y = lerp_angle(model.rotation.y, _face_yaw, clampf(delta * 10.0, 0.0, 1.0))
	if moving:
		move_and_slide()
	return moving
