class_name StoryGetUp
extends Node

## Пробудження героя: лежить горілиць, ворушиться, спирається на лікті й
## руки, присідає та встає (кліп LayToIdle). Сцена сама вирішує, коли й до
## якої миті руху дійти: go(1.0, 2.0).

const CLIP := "LayToIdle"
## Наскільки підняти модель у миті кліпу (с, м), щоб жодна частина тіла не
## йшла під землю. Заміряно по сітках обох героїв.
const LIFT: Array[Vector2] = [Vector2(0.0, 0.112), Vector2(0.1, 0.108), Vector2(0.19, 0.09),
	Vector2(0.29, 0.094), Vector2(0.38, 0.12), Vector2(0.48, 0.08), Vector2(0.67, 0.088),
	Vector2(0.86, 0.09), Vector2(1.05, 0.07), Vector2(1.25, 0.057), Vector2(1.6, 0.055)]

## Мить кліпу, яку зараз видно.
var time := 0.0:
	set(value):
		time = value
		_apply()

var _player: CharacterBody3D
var _anim: AnimationPlayer
var _rest := 0.0
## Видима земля буває вища за тверду (бруківка міста).
var _ground := 0.0
var _hidden: Array[Node3D] = []
var _fists: Array[SkeletonModifier3D] = []
var _tween: Tween
var _done := false

func setup(player: CharacterBody3D, ground: float) -> void:
	_player = player
	_ground = ground
	_rest = player.model.position.y
	_anim = player.model.find_children("*", "AnimationPlayer", true, false)[0]
	player.animation_tree.active = false
	# Зброя й щит у лежачого стирчали б із землі — з'являться після сцени.
	for skeleton: Skeleton3D in player.model.find_children("*", "Skeleton3D", true, false):
		for child in skeleton.get_children():
			if child is BoneAttachment3D and (child as BoneAttachment3D).visible:
				(child as BoneAttachment3D).visible = false
				_hidden.append(child)
			elif child is GripFist and (child as GripFist).active:
				(child as GripFist).active = false
				_fists.append(child)
	_anim.play(CLIP, 0.0, 0.0)
	time = 0.0

## Плавно дійти до миті target за seconds секунд.
func go(target: float, seconds: float) -> void:
	if _done:
		return
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "time", target, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

## Уже на ногах: м'яко перейти в спокійну стійку, поки камера ще дивиться.
func settle() -> void:
	if _done:
		return
	if _tween != null:
		_tween.kill()
	_anim.play(_player._anim("Idle"), 0.45)
	_tween = create_tween()
	_tween.tween_property(_player.model, "position:y", _rest + _ground, 0.45)

## Кінець сцени (і пропуск теж): герой стоїть, зі зброєю, під керуванням.
func finish() -> void:
	if _done:
		return
	_done = true
	if _tween != null:
		_tween.kill()
	_anim.stop()
	_player.model.position.y = _rest
	for item: Node3D in _hidden:
		item.visible = true
	for fist: SkeletonModifier3D in _fists:
		fist.active = true
	_player.animation_tree.active = true
	queue_free()

func _apply() -> void:
	if _anim == null or _done:
		return
	_anim.seek(clampf(time, 0.0, _anim.get_animation(CLIP).length - 0.001), true)
	_player.model.position.y = _rest + _ground + _lift(time) - CharacterBuilder.SOLE

func _lift(at: float) -> float:
	for i in range(1, LIFT.size()):
		if at <= LIFT[i].x:
			return lerpf(LIFT[i - 1].y, LIFT[i].y, inverse_lerp(LIFT[i - 1].x, LIFT[i].x, at))
	return LIFT[LIFT.size() - 1].y
