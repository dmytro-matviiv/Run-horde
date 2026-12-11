extends HeroSkill3D

## ПРИМАРНА ЗГРАЯ (Фенрір): два примарні вовки 8 секунд кидаються на
## ворогів поруч і кусають.

const LIFE := 8.0
const BITE_GAP := 0.7
const BITE := 0.6
const SEEK := 8.0

var _wolves: Array = []
var _left := 0.0

func _init() -> void:
	id = &"spirit_pack"
	title = "Примарна зграя"
	description = "Кличеш двох примарних вовків — 8 секунд вони кидаються на ворогів поруч."
	color = Color(0.5, 0.95, 0.9)
	icon_kind = "dash"
	cooldown = 16.0

func _use(player: Node) -> bool:
	_clear()
	var parent: Node = player.get_parent()
	for side: float in [-1.0, 1.0]:
		var wolf: Node3D = player.call("_build_form_model", &"fenrir")
		wolf.scale *= 0.6
		parent.add_child(wolf)
		wolf.global_position = player.global_position + Vector3(side * 1.4, 0, 0)
		Fx.puff(parent, wolf.global_position + Vector3.UP * 0.4, color, 1.0, 0.0)
		var anim: AnimationPlayer = wolf.find_children("*", "AnimationPlayer", true, false).pop_front()
		_wolves.append([wolf, randf() * BITE_GAP, anim, 0.0])
		_animate(_wolves.back(), &"Gallop")
	_left = LIFE
	player.play_form_action(&"Howl", 0.8)
	return true

## Анімація вовка зі зграї: entry = [вовк, до укусу, плеєр, скільки ще кусає].
func _animate(entry: Array, anim_name: StringName) -> void:
	var anim: AnimationPlayer = entry[2]
	if anim != null and anim.has_animation(anim_name) and anim.current_animation != String(anim_name):
		anim.play(anim_name, 0.15)

## Висота землі під вовком (поле бою горбисте).
func _ground(player: Node, spot: Vector3) -> float:
	var from := Vector3(spot.x, player.global_position.y + 2.0, spot.z)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 6.0, 1)
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position.y if not hit.is_empty() else player.global_position.y

func _update(player: Node, delta: float) -> void:
	if _wolves.is_empty():
		return
	_left -= delta
	if _left <= 0.0:
		_clear()
		return
	for entry: Array in _wolves:
		var wolf: Node3D = entry[0]
		if not is_instance_valid(wolf):
			continue
		var target: Enemy3D = null
		var best := SEEK
		for enemy: Enemy3D in player.enemies_near(wolf.global_position, SEEK):
			var d := enemy.global_position.distance_to(wolf.global_position)
			if d < best:
				best = d
				target = enemy
		var goal: Vector3 = target.global_position if target != null else player.global_position + Vector3(1.2, 0, 1.2)
		var to := goal - wolf.global_position
		to.y = 0.0
		var running := to.length() > 1.1
		if running:
			wolf.global_position += to.normalized() * minf(to.length() - 1.0, 11.0 * delta)
		if to.length() > 0.05:
			wolf.rotation.y = atan2(to.x, to.z)
		wolf.global_position.y = _ground(player, wolf.global_position)
		entry[1] = float(entry[1]) - delta
		entry[3] = maxf(float(entry[3]) - delta, 0.0)
		if target != null and best < 1.8 and float(entry[1]) <= 0.0:
			entry[1] = BITE_GAP
			entry[3] = 0.45
			_animate(entry, &"Attack_Bite")
			AudioManager.play_at(&"wolf_attack", wolf.global_position, -4.0)
			player.deal_damage(target, BITE, to.normalized() * 0.8, false, id)
		elif float(entry[3]) <= 0.0:
			_animate(entry, &"Gallop" if running else &"Idle")

func _clear() -> void:
	for entry: Array in _wolves:
		var wolf: Node3D = entry[0]
		if is_instance_valid(wolf):
			Fx.puff(wolf.get_parent(), wolf.global_position + Vector3.UP * 0.4, color, 0.8, 0.0)
			wolf.queue_free()
	_wolves.clear()
