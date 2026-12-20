extends CutBase

## ВІДЕО 2 «Вартовий» (~26 с): двір, кам'яний лицар прикутий до трьох якорів — і оживає.
## Запуск: python tmp/cap/render.py guard none 1280x544 30

const GUARD_MODEL := "res://assets/models/story/guard.glb"
var _guard: GuardBoss
var _gate: Dictionary
var _actors := {}
var _far: Node3D

func run() -> void:
	AudioManager.set_ambient(&"cave")
	use_zone("court")
	env.ambient_light_energy = 1.0
	set_fade(Color.BLACK)
	var c := PrologueCourt.COURT
	_gate = court.gate
	# Пастки живуть собі (героя біля них немає).
	_far = Node3D.new()
	add_child(_far)
	_far.global_position = Vector3(0, -200, 0)
	var traps := CourtTraps.new()
	zones.court.add_child(traps)
	traps.hero = _far
	traps.add_plates(c + Vector3(0, 0, 11.5), 4, 4, Vector2(2.5, 3.4))
	for i in 3:
		traps.add_pendulum(c + Vector3(0, 0, 3.0 - i * 3.2), PrologueCourt.BRIDGE_W, i * 1.27)
	traps.activate(true)
	# Вартовий і якорі.
	_guard = GuardBoss.new()
	_guard.prepare(_far, load(GUARD_MODEL) as PackedScene, 16000.0)
	_guard.arena_center = c + Vector3(0, 0, -18)
	zones.court.add_child(_guard)
	_guard.global_position = c + PrologueCourt.DAIS + Vector3(0, 0.3, 0)
	_guard.finish_setup()
	_guard.untargetable = true
	_guard.bind(court.anchors)
	_guard.sleep_pose()
	# Четверо на краю мосту, спиною до нас.
	var face := c + Vector3(0, 0, -17)
	_actors.sviat = cast("sviat", c + Vector3(-2.4, 0, -2.2), face, "Idle_Shield")
	_actors.lada = cast("lada", c + Vector3(-0.8, 0, -1.4), face, "Idle")
	_actors.warden = cast("warden", c + Vector3(0.8, 0, -1.6), face, "Sword_Idle")
	_actors.severyn = cast("severyn", c + Vector3(2.4, 0, -2.1), face, "Idle")
	await get_tree().create_timer(0.6).timeout
	var rim := OmniLight3D.new()
	rim.light_color = Color(0.45, 0.95, 0.9)
	rim.light_energy = 2.2
	rim.omni_range = 14.0
	rim.shadow_enabled = false
	zones.court.add_child(rim)
	rim.global_position = c + PrologueCourt.DAIS + Vector3(2.0, 5.0, 5.5)
	var warm := OmniLight3D.new()
	warm.light_color = Color(1.0, 0.6, 0.3)
	warm.light_energy = 1.6
	warm.omni_range = 12.0
	warm.shadow_enabled = false
	zones.court.add_child(warm)
	warm.global_position = c + PrologueCourt.DAIS + Vector3(-4.0, 3.0, 3.0)
	await _s1_bridge()
	await _s2_statue()
	await _s3_wake()
	await _s4_hammer()
	await _s5_lada()
	await _s6_roar()

# ---- 1. по мосту до Вартового ----
func _s1_bridge() -> void:
	var c := PrologueCourt.COURT
	shot(c + Vector3(-4.2, 5.4, 31.0), c + Vector3(0, 2.0, -12.0), c + Vector3(-3.0, 5.0, 21.0), c + Vector3(0, 2.6, -14.0), 8.2, 58.0, 46.0, 0.0, 0.0, 0.025)
	fade_to(Color(0, 0, 0, 0), 1.6)
	await wait(0.9)
	voice("g_wake", false, 2.0)
	duck(-8.0, 1.0, slot("g_wake"))
	await wait(slot("g_wake") + 0.2)

# ---- 2. кам'яна постать: якорі, ланцюги, руни ----
func _s2_statue() -> void:
	var c := PrologueCourt.COURT
	shot(c + Vector3(4.6, 0.8, -7.4), c + Vector3(0, 2.3, -17.0), c + Vector3(3.4, 1.1, -9.2), c + Vector3(0, 2.9, -17.0), 3.6, 40.0, 34.0, 0.0, 0.0, 0.03)
	sfx(&"story_riser", -6.0)
	fx.beat(0.4)
	await wait(1.8)
	fx.beat(0.55)
	await wait(1.8)

# ---- 3. очі спалахують ----
func _s3_wake() -> void:
	var c := PrologueCourt.COURT
	shot(c + Vector3(1.9, 3.6, -13.4), c + Vector3(0, 3.7, -17.0), c + Vector3(1.4, 3.8, -14.4), c + Vector3(0, 3.8, -17.0), 3.6, 34.0, 28.0, 0.0, 0.0, 0.02)
	_guard.clip("Wake", 0.8)
	sfx(&"ab_chain", 0.0, 0.7)
	sfx(&"story_rumble", -2.0)
	fx.pulse(Color(0.1, 0.45, 0.4), 0.5, 0.8)
	shake(0.12, 0.6)
	await wait(1.0)
	fx.flash(Color(0.5, 1.0, 0.9), 0.35, 0.5)
	await wait(2.6)

# ---- 4. молот угору — і об підлогу ----
func _s4_hammer() -> void:
	var c := PrologueCourt.COURT
	shot(c + Vector3(-6.4, 1.5, -11.0), c + Vector3(0, 2.8, -17.0), c + Vector3(-5.4, 1.3, -11.6), c + Vector3(0, 2.4, -17.0), 3.0, 42.0, 36.0, 0.0, 0.0, 0.03)
	_guard.clip("Slam", 0.7)
	await wait(1.3)
	var at := _guard.global_position + Vector3(0, 0, 2.2)
	CombatVfx.shockwave(self, at, 8.0, Color(1.0, 0.6, 0.3, 0.95), 0.7)
	ViyHazards.crater(self, at, 4.0)
	Fx.puff(self, at + Vector3.UP * 0.4, Color(0.6, 0.55, 0.5), 6.0, 0.9)
	sfx(&"slam", 2.0, 0.8)
	sfx(&"story_crack", 0.0, 0.7)
	shake(0.35, 0.6)
	punch(-4.0, 0.3)
	fx.flash(Color(1.0, 0.7, 0.4), 0.3, 0.4)
	_set_gate_eye(0.5)
	await wait(1.7)

# ---- 5. Лада ----
func _s5_lada() -> void:
	var lada: StoryActor = _actors.lada
	var p := lada.global_position
	shot(p + Vector3(-1.2, 1.55, -1.9), p + Vector3(0, 1.5, 0), p + Vector3(-0.9, 1.6, -1.5), p + Vector3(0, 1.55, 0), slot("g_guard") + 0.4, 34.0, 30.0, 0.0, 0.0, 0.02)
	lada.act("Idle_Talking")
	voice("g_guard", false, 2.0)
	duck(-8.0, 0.8, slot("g_guard"))
	await wait(slot("g_guard") + 0.3)

# ---- 6. рик ----
func _s6_roar() -> void:
	var c := PrologueCourt.COURT
	shot(c + Vector3(-2.6, 0.7, -9.6), c + Vector3(0, 3.0, -17.0), c + Vector3(-1.8, 1.0, -10.6), c + Vector3(0, 3.3, -17.0), 3.8, 38.0, 30.0, 0.0, 0.0, 0.03)
	_guard.clip("Roar", 0.9)
	sfx(&"boss_roar", 3.0, 0.85)
	await wait(0.7)
	CombatVfx.shockwave(self, _guard.global_position + Vector3(0, 0.3, 0), 14.0, Color(0.4, 1.0, 0.9, 0.9), 0.9)
	fx.flash(Color(0.6, 1.0, 0.9), 0.5, 0.7)
	shake(0.3, 0.9)
	_set_gate_eye(1.0)
	await wait(2.6)
	fade_to(Color.BLACK, 0.5)
	await wait(0.7)

func _set_gate_eye(open: float) -> void:
	var eye: Dictionary = _gate.eye
	var tween := create_tween()
	tween.tween_method(func(v: float) -> void: PrologueWorld.set_eye(eye, v), 0.0, open, 1.2)
