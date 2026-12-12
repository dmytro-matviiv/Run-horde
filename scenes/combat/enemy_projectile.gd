extends Node3D
class_name EnemyProjectile

## Снаряд стрільця. Раніше постріл був миттєвим променем — від нього
## неможливо було ухилитись, і стрілець просто "знімав" здоров'я. Тепер
## снаряд видно:
##   1. під час замаху він набухає в руці стрільця — попередження;
##   2. летить туди, де герой був у мить пострілу, — тож рух убік чи
##      перекат рятують;
##   3. розбивається об стіни й колони (перевірка променем між кроками,
##      тож крізь тонку стіну він не проскочить навіть на 30 кадрах).

const SPEED := 10.0
const LIFETIME := 3.0
const HIT_RADIUS := 0.55
const COLOR := Color(0.75, 0.35, 1.0)

static var _core_materials: Dictionary = {}
static var _core_mesh: SphereMesh

var damage := 6.0
var color := COLOR
var speed := SPEED
var _velocity := Vector3.ZERO
var _life := LIFETIME
var _launched := false
var _target: Node3D
var _core: MeshInstance3D
## Що ще зробити з героєм, коли влучив (павутина сповільнює).
var on_hit: Callable
## "spear" — крижаний спис: довгий кристал, летить вістрям уперед.
## "blade" — метальний ніж/кунай: звичайна сталь, без магічного ореолу
## й сліду; влучання — іскри, а не вибух.
## "arrow" — справжня стріла лучника (ArrowModels), так само без ореолу.
var shape := ""
## Скільки разів відскакує від стін (Гартувальник: розпечені заклепки
## рикошетять — сховатись за колоною вже не досить).
var bounces := 0
## Своя модель замість кульки (болас, клинок): ховає ядро й ореол.
func set_model(node: Node3D) -> void:
	for child in get_children():
		if child is Node3D:
			(child as Node3D).visible = false
	add_child(node)

## Скільки метрів летить (0 — до стіни). Квітка-пастка: насіння падає
## на підлогу трохи за героєм.
var reach := 0.0
## Промах (упав на підлогу чи вдарився в стіну): on_miss(position).
var on_miss: Callable

## Колір і швидкість — свої в кожного стрільця: отруйні плювки в
## печерах повільні й зелені, крижані стріли в цитаделі швидкі й сині.
static func create(shot_damage: float, shot_color: Color = COLOR, shot_speed: float = SPEED) -> EnemyProjectile:
	var projectile := EnemyProjectile.new()
	projectile.damage = shot_damage
	projectile.color = shot_color
	projectile.speed = shot_speed
	return projectile

func _ready() -> void:
	if shape == "arrow":
		_core = ArrowModels.instance(&"enemy")
		if _core != null:
			_core.position.z = 0.25
			add_child(_core)
			set_charge(0.0)
			return
		shape = "blade"
	_core = MeshInstance3D.new()
	var pointed := shape == "spear" or shape == "blade"
	_core.mesh = _get_spear_mesh() if pointed else _get_core_mesh()
	if pointed:
		# Кристал уздовж Y — кладемо вістрям уперед (-Z вузла).
		_core.rotation.x = -PI * 0.5
	_core.material_override = _get_core_material(color)
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not pointed:
		_core.scale = Vector3.ONE * 0.6
	elif shape == "blade":
		_core.scale = Vector3(0.8, 0.6, 0.8)
	add_child(_core)
	# Ореол і слід за стихією (Fx): видно, звідки летить і що це. Сталь — без.
	if shape != "blade":
		add_child(Fx.make_projectile(color, 1.0 if shape != "spear" else 0.8))
	set_charge(0.0)

static var _spear_mesh: CylinderMesh

static func _get_spear_mesh() -> CylinderMesh:
	if _spear_mesh == null:
		_spear_mesh = CylinderMesh.new()
		_spear_mesh.top_radius = 0.0
		_spear_mesh.bottom_radius = 0.09
		_spear_mesh.height = 0.95
		_spear_mesh.radial_segments = 5
		_spear_mesh.rings = 1
	return _spear_mesh

## Наскільки снаряд "набухнув" під час замаху (0..1).
func set_charge(progress: float) -> void:
	scale = Vector3.ONE * lerpf(0.25, 1.0, clampf(progress, 0.0, 1.0))

## world — куди "відпустити" снаряд. Випущений снаряд більше не дитина
## стрільця: якщо той помре, поки снаряд летить, снаряд (і його іскри)
## не зникнуть посеред польоту.
func launch(direction: Vector3, target: Node3D, world: Node) -> void:
	_target = target
	_velocity = direction.normalized() * speed
	reparent(world, true)
	scale = Vector3.ONE
	_launched = true
	if reach > 0.0:
		_life = reach / maxf(speed, 0.1)
	if (shape == "spear" or shape == "blade" or shape == "arrow") and _velocity.length() > 0.01:
		look_at(global_position + _velocity, Vector3.UP)

func _physics_process(delta: float) -> void:
	if not _launched:
		return
	var from := global_position
	var to := from + _velocity * delta
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 1
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		if bounces > 0:
			_ricochet(hit)
			return
		_missed(hit.position - _velocity.normalized() * 0.4)
		_burst(hit.position)
		return
	global_position = to

	if _target != null and is_instance_valid(_target):
		var chest := _target.global_position + Vector3.UP * 1.0
		# Під час перекату герой невразливий — снаряд пролітає крізь нього.
		if chest.distance_to(global_position) < HIT_RADIUS and _target.take_damage(damage):
			if on_hit.is_valid():
				on_hit.call(_target)
			_burst(global_position)
			return

	_life -= delta
	if _life <= 0.0:
		_missed(global_position)
		queue_free()

func _ricochet(hit: Dictionary) -> void:
	bounces -= 1
	var normal: Vector3 = hit.normal
	normal.y = 0.0
	if normal.length() < 0.1:
		_burst(hit.position)
		return
	normal = normal.normalized()
	_velocity = _velocity.bounce(normal)
	_velocity.y = 0.0
	_velocity = _velocity.normalized() * speed
	global_position = hit.position + normal * 0.08
	_life = maxf(_life, LIFETIME * 0.6)
	CombatVfx.impact(get_parent(), hit.position, color, false)

func _missed(position: Vector3) -> void:
	if on_miss.is_valid():
		on_miss.call(position)
		on_miss = Callable()

func _burst(position: Vector3) -> void:
	AudioManager.play_at(&"shot_hit", position)
	if shape == "blade" or shape == "arrow":
		CombatVfx.impact(get_parent(), position, Color(0.9, 0.9, 0.95), false)
	else:
		Fx.projectile_hit(get_parent(), position, color)
	queue_free()

static func _get_core_mesh() -> SphereMesh:
	if _core_mesh == null:
		_core_mesh = SphereMesh.new()
		_core_mesh.radius = 0.2
		_core_mesh.height = 0.4
		_core_mesh.radial_segments = 12
		_core_mesh.rings = 6
	return _core_mesh

## Світна куля без справжнього джерела світла: вигляд сяйва дає
## сам матеріал, а телефону не треба рахувати ще одну лампу.
static func _get_core_material(tint: Color) -> StandardMaterial3D:
	var key := tint.to_html()
	if _core_materials.has(key):
		return _core_materials[key]
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = tint.lightened(0.35)
	material.emission_enabled = true
	material.emission = tint
	material.emission_energy_multiplier = 3.0
	_core_materials[key] = material
	return material
