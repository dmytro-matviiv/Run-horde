extends Node3D
class_name PlayerProjectile

## Куля героя.
##
## Летить швидко, але НЕ миттєво: видно трасу, чути ритм пострілів, і
## по ворогові, що біжить, треба трохи вести. Об стіни розбивається —
## стріляти крізь стіни не можна, як і ворогам.
##
## Перевіряємо шлях променем між кадрами, а не лише точкою: на 30 кадрах
## куля долає понад метр за крок, і без променя вона проскакувала б
## крізь ворога.

const LIFETIME := 1.6
const TRACER_LENGTH := 0.9

static var _tracer_mesh: BoxMesh
static var _materials: Dictionary = {}

var damage_multiplier := 1.0
var knockback := 1.0
var color := Color(1.0, 0.9, 0.5)
## Скільки ворогів куля прошиває наскрізь ("Пробивний набій").
var pierce := 0
## Розрив на влучанні ("Розривні кулі"): радіус і частка шкоди сусідам.
var explosion_radius := 0.0
var explosion_damage := 0.0
## Лук стріляє справжньою стрілою (порожньо — звичайна куля-трасер).
var arrow_style: StringName = &""

const ARROW_SCALE := 1.1
## Модель зсунута назад, щоб у мить влучання вістря не проходило крізь ворога.
const ARROW_BACK := 0.25

static var _streak_mesh: CylinderMesh
static var _streak_materials: Dictionary = {}

## Кого вже зачепили — щоб та сама куля не била одного двічі.
var _hit_ids: Array = []

var _velocity := Vector3.ZERO
var _life := LIFETIME
var _player: Node

## Створює кулю. Шкода рахується через героя (deal_damage), тож
## працюють і критичні удари, і пасивні риси на кшталт мітки цілі.
static func create(player: Node, multiplier: float, bullet_color: Color, push: float) -> PlayerProjectile:
	var bullet := PlayerProjectile.new()
	bullet._player = player
	bullet.damage_multiplier = multiplier
	bullet.color = bullet_color
	bullet.knockback = push
	var weapon: Variant = player.get("weapon_def") if player != null else null
	if weapon is WeaponDef:
		bullet.arrow_style = (weapon as WeaponDef).arrow_style
	return bullet

func _ready() -> void:
	var arrow := ArrowModels.instance(arrow_style) if arrow_style != &"" else null
	if arrow != null:
		arrow.scale = Vector3.ONE * ARROW_SCALE
		arrow.position.z = ARROW_BACK
		add_child(arrow)
		add_child(_make_streak())
		return
	var tracer := MeshInstance3D.new()
	tracer.mesh = _get_tracer_mesh()
	tracer.material_override = _get_material(color)
	tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tracer)

func launch(from: Vector3, direction: Vector3, speed: float) -> void:
	global_position = from
	_velocity = direction.normalized() * speed
	look_at(from + _velocity, Vector3.UP)

func _physics_process(delta: float) -> void:
	var from := global_position
	var to := from + _velocity * delta
	var query := PhysicsRayQueryParameters3D.create(from, to)
	# 1 — стіни, 4 — вороги.
	query.collision_mask = 1 | 4
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		_impact(hit.position, hit.get("collider"))
		return
	global_position = to
	_life -= delta
	if _life <= 0.0:
		queue_free()

func _impact(position: Vector3, collider: Variant) -> void:
	var enemy := collider as Enemy3D
	var alive_player: bool = _player != null and is_instance_valid(_player)
	if enemy != null and enemy.is_alive() and alive_player:
		if _hit_ids.has(enemy.get_instance_id()):
			return   # цього вже зачепили — летимо далі
		_hit_ids.append(enemy.get_instance_id())
		var push: Vector3 = _velocity
		push.y = 0.0
		_player.deal_damage(enemy, damage_multiplier, push.normalized() * knockback, false)
		_explode(position)
		Fx.projectile_hit(get_parent(), position, color)
		# "Пробивний набій": куля не зупиняється, поки не витратить
		# пробиття. Вороги позаду отримують те саме влучання.
		if pierce > 0:
			pierce -= 1
			global_position = position + _velocity.normalized() * 0.25
			return
		queue_free()
		return
	# Об стіну — дрібні іскри, щоб було видно, куди пішла куля.
	AudioManager.play_at(&"shot_hit", position, -6.0)
	_explode(position)
	Fx.projectile_hit(get_parent(), position, color)
	queue_free()

## Розривна куля зачіпає всіх поруч із точкою влучання.
func _explode(position: Vector3) -> void:
	if explosion_radius <= 0.0 or _player == null or not is_instance_valid(_player):
		return
	CombatVfx.shockwave(get_parent(), position, explosion_radius, color, 0.25)
	for enemy: Enemy3D in _player.enemies_near(position, explosion_radius):
		if _hit_ids.has(enemy.get_instance_id()):
			continue
		_player.deal_damage(enemy, explosion_damage, Vector3.ZERO, false)

## Тонкий прозорий слід за стрілою: видно, куди вона летить, і колір вміння.
func _make_streak() -> MeshInstance3D:
	if _streak_mesh == null:
		_streak_mesh = CylinderMesh.new()
		_streak_mesh.top_radius = 0.0
		_streak_mesh.bottom_radius = 0.035
		_streak_mesh.height = 0.9
		_streak_mesh.radial_segments = 4
		_streak_mesh.rings = 1
	var key := color.to_html()
	if not _streak_materials.has(key):
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		material.albedo_color = Color(color, 0.32)
		_streak_materials[key] = material
	var streak := MeshInstance3D.new()
	streak.mesh = _streak_mesh
	streak.material_override = _streak_materials[key]
	streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Гострим кінцем назад, одразу за оперенням.
	streak.rotation.x = PI * 0.5
	streak.position.z = ARROW_BACK + 0.5 * ARROW_SCALE + 0.42
	return streak

## Витягнута коробочка — на швидкості читається як трасер.
static func _get_tracer_mesh() -> BoxMesh:
	if _tracer_mesh == null:
		_tracer_mesh = BoxMesh.new()
		_tracer_mesh.size = Vector3(0.05, 0.05, TRACER_LENGTH)
	return _tracer_mesh

static func _get_material(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if _materials.has(key):
		return _materials[key]
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 3.0
	_materials[key] = material
	return material
