extends Node

## Фізична перевірка стін: герой штовхається в усі боки з багатьох точок,
## і ми дивимось, чи виходить за межі та чи застряє всередині предметів.
const ZONES := {
	"field": {"center": Vector3(0, 0, 0), "x": 18.2, "z_min": -33.4, "z_max": 26.4},
	"court": {"center": Vector3(200, 0, 0), "x": 15.0, "z_min": -32.0, "z_max": 32.0},
	"hall": {"center": Vector3(400, 0, 0), "x": 19.5, "z_min": -19.5, "z_max": 19.5},
}
var _bad := 0

func _ready() -> void:
	var only := OS.get_cmdline_user_args()
	for id: String in ZONES:
		if not only.is_empty() and id not in only:
			continue
		var zone := Node3D.new()
		add_child(zone)
		match id:
			"field": PrologueWorld.field(zone)
			"court": PrologueCourt.build(zone)
			"hall": PrologueWorld.hall(zone)
		await get_tree().physics_frame
		await _probe(id, zone)
		zone.queue_free()
		await get_tree().physics_frame
	print("WALL ПІДСУМОК: порушень ", _bad)
	get_tree().quit(1 if _bad > 0 else 0)

func _probe(id: String, _zone: Node3D) -> void:
	var data: Dictionary = ZONES[id]
	var center: Vector3 = data.center
	var body := CharacterBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	body.add_child(shape)
	add_child(body)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var worst := 0.0
	var stuck := 0
	var runs := 0
	for k in 36:
		var start := center + Vector3(rng.randf_range(-data.x * 0.8, data.x * 0.8), 0.3, rng.randf_range(data.z_min * 0.8, data.z_max * 0.8))
		# У дворі між мостом і стінами — провалля: туди не ставимо.
		while id == "court" and absf(start.x - center.x) > 5.0 and start.z - center.z > -4.5 and start.z - center.z < 20.5:
			start = center + Vector3(rng.randf_range(-data.x * 0.8, data.x * 0.8), 0.3, rng.randf_range(data.z_min * 0.8, data.z_max * 0.8))
		var angle := TAU * k / 36.0
		var dir := Vector3(sin(angle), 0, cos(angle))
		body.global_position = start
		body.velocity = Vector3.ZERO
		for step in 80:
			body.velocity = dir * 13.0 + Vector3(0, -9.0, 0)
			body.move_and_slide()
			await get_tree().physics_frame
		runs += 1
		var p := body.global_position - center
		var over := maxf(maxf(absf(p.x) - data.x, p.z - data.z_max), data.z_min - p.z)
		worst = maxf(worst, over)
		if p.y < -1.0:
			over = maxf(over, 0.01)
			print("  ПРОВАЛИВСЯ під підлогу: ", id, " старт=", start - center, " кінець=", p)
		if over > 0.0:
			stuck += 1
			print("  ВИЙШОВ за межу: ", id, " старт=", start - center, " кінець=", p, " за межею на ", snappedf(over, 0.01))
	print("WALL ", id, " прогонів=", runs, " вийшли за межі=", stuck, " найгірше=", snappedf(worst, 0.01))
	_bad += stuck
	body.queue_free()
