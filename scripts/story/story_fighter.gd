class_name StoryFighter
extends StoryActor

## Союзник у бою прологу: сам знаходить ворога, підходить і б'є, стріляє
## чи чаклує, має свій особливий прийом, перекочується з-під удару боса й
## тримається біля героя. Вороги можуть бити його так само, як героя
## (take_damage). Троє друзів не гинуть — падають на коліно й підводяться;
## прості вартові — гинуть.

enum Role {SOLDIER, SHIELD, MAGE, ARCHER}

const RETARGET := 0.45
const SIGHT := 24.0
const LEASH := 10.0
const FIRE := Color(1.0, 0.55, 0.2)
const SHADOW := Color(0.62, 0.45, 1.0)
const STEEL := Color(0.85, 0.9, 1.0)

var role := Role.SOLDIER
var active := false
var leader: Node3D
var mortal := false
var max_hp := 100.0
var hp := 100.0
var damage := 14.0
var reach := 1.9
var speed := 4.2
var attack_every := 1.3
var special_every := 8.0
## Куди повертатись без ворогів: зсув від героя.
var post := Vector3.ZERO

var _target: Enemy3D
var _retarget_left := 0.0
var _cooldown := 0.6
var _special_left := 4.0
var _hit_in := 0.0
var _hit_target: Enemy3D
var _swing := 0
var _dodge_left := 0.0
var _dodge_direction := Vector3.ZERO
var _kneel_left := 0.0
var _order := Vector3.INF
var _order_left := 0.0

signal fell(fighter: StoryFighter)

func _ready() -> void:
	add_to_group(&"story_allies")
	collision_mask = 1
	_retarget_left = randf() * RETARGET
	_cooldown = randf_range(0.2, attack_every)
	_special_left = randf_range(3.0, special_every)
	if role == Role.SHIELD or role == Role.SOLDIER:
		idle_clip = "Sword_Idle"
	play(idle_clip)

func is_targetable() -> bool:
	return active and not _down and hp > 0.0

func take_damage(amount: float) -> bool:
	if not is_targetable() or _dodge_left > 0.0:
		return false
	hp -= amount
	CombatVfx.flash_model(model, Color(1.0, 0.5, 0.45), 0.1)
	if hp > 0.0:
		if _one_shot_left <= 0.0 and randf() < 0.25:
			act("Hit_Chest")
		return true
	hp = 0.0
	_target = null
	if mortal:
		fall_down()
		remove_from_group(&"story_allies")
		AudioManager.play_at(&"body_fall", global_position)
		fell.emit(self)
	else:
		# Друзі не гинуть: перепочинок на коліні й назад у стрій.
		_kneel_left = 3.0
		act("Hit_Chest", 0.6)
	return true

## Бігти в точку й стояти там seconds секунд (сховатися за колону).
func hold_at(point: Vector3, seconds: float) -> void:
	_order = point
	_order_left = seconds

## Перекот назустріч небезпеці (крізь кам'яну хвилю) — поки котиться, не б'ють.
func hop(direction: Vector3) -> void:
	if not active or _down or _kneel_left > 0.0 or _dodge_left > 0.0:
		return
	direction.y = 0.0
	_dodge_direction = direction.normalized()
	_dodge_left = 0.62
	_face_yaw = atan2(_dodge_direction.x, _dodge_direction.z)
	model.rotation.y = _face_yaw
	act("Roll", 2.2)

## Бос збирається вдарити по колу: хто в ньому — перекочується геть.
func warn(center: Vector3, radius: float, delay: float) -> void:
	if not active or _down or _kneel_left > 0.0:
		return
	var away := global_position - center
	away.y = 0.0
	if away.length() > radius + 0.4:
		return
	# Не всі миттю: людині треба мить, щоб помітити.
	var react := randf_range(0.12, maxf(delay * 0.45, 0.15))
	get_tree().create_timer(react, false).timeout.connect(func() -> void:
		if not is_instance_valid(self) or _down:
			return
		var direction := away.normalized() if away.length() > 0.2 else Vector3(randf() - 0.5, 0, randf() - 0.5).normalized()
		_dodge_direction = direction
		_dodge_left = 0.62
		_face_yaw = atan2(direction.x, direction.z)
		model.rotation.y = _face_yaw
		act("Roll", 2.2)
		AudioManager.play_at(&"ab_whoosh", global_position, -8.0))

func _physics_process(delta: float) -> void:
	if not active or _down:
		_walk_step(delta)
		return
	if _one_shot_left > 0.0:
		_one_shot_left -= delta
		if _one_shot_left <= 0.0:
			play(idle_clip)
	if _dodge_left > 0.0:
		_dodge_left -= delta
		velocity = _dodge_direction * 7.0
		move_and_slide()
		return
	if _kneel_left > 0.0:
		_kneel_left -= delta
		if _kneel_left <= 0.0:
			hp = max_hp * 0.6
			play(idle_clip)
		return
	hp = minf(hp + max_hp * 0.03 * delta, max_hp)
	if _order_left > 0.0:
		_order_left -= delta
		var left := _order - global_position
		left.y = 0.0
		_move(_order if left.length() > 0.45 else Vector3.INF, delta)
		return
	_cooldown -= delta
	_special_left -= delta
	_retarget_left -= delta
	if _hit_in > 0.0:
		_hit_in -= delta
		if _hit_in <= 0.0:
			_land_hit()
	if _retarget_left <= 0.0:
		_retarget_left = RETARGET
		_pick_target()
	if _target != null and (not is_instance_valid(_target) or not _target.is_alive()):
		_target = null

	var goal := Vector3.INF
	var far_from_leader := leader != null and global_position.distance_to(leader.global_position) > LEASH
	if far_from_leader:
		goal = leader.global_position + post
	elif _target != null:
		var gap := Vector2(_target.global_position.x - global_position.x, _target.global_position.z - global_position.z).length()
		var want := reach + _target.body_radius()
		if gap > want:
			goal = _target.global_position
		else:
			face(_target.global_position)
			_try_attack()
			if role == Role.MAGE or role == Role.ARCHER:
				# Стрілець не лізе впритул: відступає, якщо ворог близько.
				if gap < 4.0:
					goal = global_position + (global_position - _target.global_position).normalized() * 3.0
	elif leader != null:
		var spot := leader.global_position + post
		if global_position.distance_to(spot) > 1.6:
			goal = spot
	_move(goal, delta)

func _move(goal: Vector3, delta: float) -> void:
	var direction := Vector3.ZERO
	if goal != Vector3.INF:
		direction = goal - global_position
		direction.y = 0.0
		if direction.length() > 0.3:
			direction = direction.normalized()
		else:
			direction = Vector3.ZERO
	# Не стояти один в одному.
	var push := Vector3.ZERO
	for other: Node in get_tree().get_nodes_in_group(&"story_allies"):
		if other == self:
			continue
		var away := global_position - (other as Node3D).global_position
		away.y = 0.0
		var gap := away.length()
		if gap > 0.01 and gap < 0.9:
			push += away / gap * (0.9 - gap)
	velocity = direction * speed + push * 3.0
	if velocity.length() > 0.2:
		move_and_slide()
	if direction != Vector3.ZERO:
		_face_yaw = atan2(direction.x, direction.z)
		if _one_shot_left <= 0.0:
			play("Jog_Fwd")
	elif _one_shot_left <= 0.0:
		play(idle_clip)
	model.rotation.y = lerp_angle(model.rotation.y, _face_yaw, clampf(delta * 12.0, 0.0, 1.0))

func _pick_target() -> void:
	var best: Enemy3D = null
	var best_score := SIGHT
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy3D
		if enemy == null or not enemy.is_alive() or enemy.untargetable:
			continue
		var score := global_position.distance_to(enemy.global_position)
		if leader != null:
			score += enemy.global_position.distance_to(leader.global_position) * 0.35
		if enemy == _target:
			score -= 1.5
		if score < best_score:
			best_score = score
			best = enemy
	_target = best

func _try_attack() -> void:
	if _special_left <= 0.0 and _target != null:
		_special_left = special_every * randf_range(0.85, 1.2)
		_special()
		return
	if _cooldown > 0.0 or _hit_in > 0.0:
		return
	_cooldown = attack_every * randf_range(0.85, 1.15)
	_hit_target = _target
	_swing += 1
	match role:
		Role.MAGE:
			act("Spell_Simple_Shoot", 1.0)
			_hit_in = 0.18
		Role.ARCHER:
			act("Pistol_Shoot", 1.0)
			_hit_in = 0.2
		_:
			act("Sword_Regular_A" if _swing % 2 == 0 else "Sword_Regular_B", 1.0)
			_hit_in = 0.24

func _land_hit() -> void:
	var enemy := _hit_target
	if enemy == null or not is_instance_valid(enemy) or not enemy.is_alive():
		return
	match role:
		Role.MAGE:
			_bolt(enemy, FIRE, damage, false)
			AudioManager.play_at(&"cast_arcane", global_position, -6.0)
		Role.ARCHER:
			_bolt(enemy, SHADOW, damage, true)
			AudioManager.play_at(&"bow_shot", global_position, -6.0)
		_:
			var push := (enemy.global_position - global_position).normalized() * 2.5
			push.y = 0.0
			enemy.take_damage(damage, push)
			AudioManager.play_at(&"enemy_hit", enemy.global_position, -8.0)

func _special() -> void:
	match role:
		Role.SHIELD:
			# Удар щитом об землю: хвиля відкидає всіх довкола.
			act("Shield_OneShot", 1.0)
			_hit_in = 0.0
			get_tree().create_timer(0.35, false).timeout.connect(func() -> void:
				if not is_instance_valid(self) or _down:
					return
				CombatVfx.ground_hit(get_parent(), global_position, 3.4)
				AudioManager.play_at(&"slam", global_position)
				_blast(global_position, 3.8, damage * 2.0, 8.0))
		Role.MAGE:
			# Стовп вогню в найгустішому місці.
			act("Spell_Simple_Shoot", 0.7)
			var at := _target.global_position
			CombatVfx.shockwave(get_parent(), at, 2.8, FIRE, 0.5)
			get_tree().create_timer(0.45, false).timeout.connect(func() -> void:
				if not is_instance_valid(self):
					return
				Fx.flipbook(get_parent(), at + Vector3.UP * 1.0, "explosion", 5.0, FIRE, 0.7)
				AudioManager.play_at(&"fire_burst", at)
				_blast(at, 3.2, damage * 2.6, 6.0))
		Role.ARCHER:
			# Три стріли з тіні в трьох ворогів.
			act("Pistol_Shoot", 0.8)
			var targets: Array[Enemy3D] = []
			for node: Node in get_tree().get_nodes_in_group(&"enemies"):
				var enemy := node as Enemy3D
				if enemy != null and enemy.is_alive() and not enemy.untargetable \
						and global_position.distance_to(enemy.global_position) < 16.0:
					targets.append(enemy)
			targets.shuffle()
			for i in mini(targets.size(), 3):
				_bolt(targets[i], SHADOW, damage * 2.0, true)
			AudioManager.play_at(&"bow_shot", global_position)
		_:
			act("Sword_Attack", 1.3)
			_hit_in = 0.45
			_hit_target = _target

func _blast(center: Vector3, radius: float, amount: float, push: float) -> void:
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy3D
		if enemy == null or not enemy.is_alive():
			continue
		var offset := enemy.global_position - center
		offset.y = 0.0
		if offset.length() <= radius + enemy.body_radius():
			enemy.take_damage(amount, offset.normalized() * push, false, true)

## Снаряд союзника: летить у ворога і б'є, коли долетів.
func _bolt(enemy: Enemy3D, color: Color, amount: float, arrow: bool) -> void:
	var from := global_position + Vector3.UP * height * 0.75 + model.global_basis.z * 0.5
	var to := enemy.global_position + Vector3.UP * enemy.target_height * 0.55
	var shot: Node3D
	if arrow:
		shot = ArrowModels.instance(&"storm")
		if shot == null:
			shot = Fx.make_projectile(color, 0.6)
	else:
		shot = Fx.make_projectile(color, 0.9)
	get_parent().add_child(shot)
	shot.global_position = from
	if from.distance_to(to) > 0.1:
		# Стріла дивиться вістрям у -Z, згусток чарів — напрямку не має.
		shot.look_at(to, Vector3.UP)
	var flight := clampf(from.distance_to(to) / 26.0, 0.08, 0.7)
	var tween := shot.create_tween()
	tween.tween_property(shot, "global_position", to, flight)
	tween.tween_callback(func() -> void:
		if is_instance_valid(enemy) and enemy.is_alive():
			enemy.take_damage(amount, (to - from).normalized() * 1.5)
			if not arrow:
				Fx.projectile_hit(shot.get_parent(), to, color)
		shot.queue_free())
