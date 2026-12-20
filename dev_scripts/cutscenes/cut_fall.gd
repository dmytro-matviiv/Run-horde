extends CutBase

## ВІДЕО 5 «Падіння» (~38 с): Вій програв, але не здався: тупіт, тріщини, погляд, Святослав стає каменем, підлога провалюється.

const BEARER := "res://assets/models/monsters/crypt_warlock.glb"
var _viy: ViyBoss
var _actors := {}
var _cracks: Array[Node3D] = []
var _rng := RandomNumberGenerator.new()

func run() -> void:
	AudioManager.set_ambient(&"cave")
	use_zone("hall")
	env.ambient_light_energy = 0.9
	set_fade(Color.BLACK)
	_rng.seed = 917
	var throne: Vector3 = hall.throne
	var center: Vector3 = hall.center
	_viy = place_viy(throne)
	_viy.clip("Idle")
	_viy.face_parts.lift = 1.0
	var hero_at := center + Vector3(0, 0, 3.0)
	_actors.warden = cast("warden", hero_at, throne, "Sword_Idle")
	_actors.sviat = cast("sviat", center + Vector3(-4.0, 0, 2.0), throne, "Idle_Shield")
	_actors.lada = cast("lada", center + Vector3(-2.2, 0, 3.6), throne, "Idle")
	_actors.severyn = cast("severyn", center + Vector3(-2.0, 0, 7.0), throne, "Idle")
	await get_tree().create_timer(0.6).timeout
	music(&"dungeon", 1.5)
	# а) «Досить.»
	shot(center + Vector3(2.5, 1.4, 12.0), throne + Vector3(0, 5.6, 0), center + Vector3(1.5, 2.0, 9.0), throne + Vector3(0, 6.6, 0), 4.6, 48.0, 40.0, 0.0, 0.0, 0.03)
	fade_to(Color(0, 0, 0, 0), 1.0)
	await wait(0.8)
	voice("s_enough", false, 3.0)
	duck(-9.0, 1.0, slot("s_enough"))
	await wait(slot("s_enough") + 0.5)
	# б) перший тупіт
	await _stomp(0, throne, center, Vector3(-4.5, 1.2, 12.5), Vector3(-3.5, 1.4, 11.8))
	# в) другий — і Северин
	await _stomp(1, throne, center, Vector3(-1.5, 1.7, 12.5), Vector3(-1.1, 1.9, 11.8))
	var near: Vector3 = (_actors.severyn as StoryActor).global_position
	(_actors.severyn as StoryActor).act("Idle_Talking")
	shot(near + Vector3(1.3, 1.65, -2.3), near + Vector3(0, 1.45, 0), near + Vector3(0.9, 1.65, -1.9), near + Vector3(0, 1.5, 0), slot("s_floor") + 0.4, 40.0, 34.0)
	voice("s_floor", false, 2.0)
	await wait(slot("s_floor") + 0.3)
	# г) Святослав закриває героя
	await _gaze(hero_at)
	# д) третій тупіт: усе летить у безодню
	await _collapse(throne, center, hero_at)

func _stomp(beat: int, throne: Vector3, center: Vector3, from: Vector3, to: Vector3) -> void:
	var long := 1.7
	_viy.clip("Stomp", 1.1)
	shot(throne + from, throne + Vector3(0, 4.3 + beat * 0.2, 0), throne + to, throne + Vector3(0, 4.7 + beat * 0.2, 0), 1.6, 55.0)
	await wait(long * 0.62)
	shake(0.18 + beat * 0.1, 0.7)
	sfx(&"slam", 4.0 + beat * 2.0, 0.55)
	sfx(&"story_impact", -2.0 + beat * 2.0, 0.9)
	punch(2.0 + beat * 1.5, 0.4)
	CombatVfx.ground_hit(self, throne + Vector3(0, 0, 3.0), 5.0 + beat * 3.0)
	CombatVfx.shockwave(self, throne, 9.0 + beat * 6.0, Color(0.6, 0.95, 0.85, 0.8), 0.6)
	for i in 5 + beat * 2:
		Fx.puff(self, center + Vector3(_rng.randf_range(-9, 9), 0.2, _rng.randf_range(-9, 9)), Color(0.55, 0.55, 0.58), 2.4)
	for i in 4 + beat * 3:
		_cracks.append(PrologueWorld.crack(zones.hall, throne + Vector3(0, 0, 3.0), _rng.randf_range(-1.3, 1.3), _rng.randf_range(7.0, 12.0) + beat * 6.0, _rng))
	await wait(maxf(long * 0.38, 0.6))

func _gaze(hero_at: Vector3) -> void:
	var sviat: StoryActor = _actors.sviat
	_viy.clip("Roar", 0.7)
	shot(hero_at + Vector3(4.2, 2.2, -0.9), hero_at + Vector3(0, 1.3, -0.7), hero_at + Vector3(2.7, 1.7, -0.8), hero_at + Vector3(0, 1.45, -0.65), slot("s_hold") + 1.8, 46.0, 40.0)
	voice("s_hold", false, 2.0)
	duck(-9.0, 1.0, slot("s_hold"))
	sviat.walk_to(hero_at + Vector3(0, 0, -1.3), 6.0)
	await wait(slot("s_hold") * 0.9)
	sviat.place(hero_at + Vector3(0, 0, -1.3), hero_at)
	var raise := sviat.act("Shield_OneShot", 0.9)
	await wait(raise * 0.35)
	var gaze := Fx.make_beam(Color(0.6, 1.0, 0.85))
	add_child(gaze)
	gaze.global_position = _viy.face_parts.gaze_origin()
	var aim := sviat.global_position + Vector3.UP * 1.3
	gaze.look_at(aim, Vector3.UP, true)
	Fx.set_beam(gaze, gaze.global_position.distance_to(aim), 1.6, 1.0)
	sfx(&"ab_dark", 4.0, 0.6)
	fx.flash(Color(1.0, 0.9, 0.6), 0.6, 0.8)
	punch(-5.0, 1.4)
	sfx(&"story_impact", 0.0, 0.8)
	_to_stone(sviat)
	await wait(0.9)
	voice("s_live", false, 2.0)
	var near: Vector3 = (_actors.lada as StoryActor).global_position
	await wait(slot("s_live") + 0.2)
	(_actors.lada as StoryActor).act("Idle_Talking")
	shot(near + Vector3(-1.2, 1.6, -2.0), near + Vector3(0, 1.5, 0), near + Vector3(-0.9, 1.65, -1.5), near + Vector3(0, 1.55, 0), slot("s_no") + 0.5, 34.0, 30.0)
	voice("s_no", false, 2.0)
	await wait(slot("s_no") + 0.3)
	gaze.queue_free()

func _to_stone(actor: StoryActor) -> void:
	if actor.anim != null:
		actor.anim.pause()
	var stone := PrologueWorld.rough(Color(0.55, 0.57, 0.56))
	for part: Node in actor.model.find_children("*", "MeshInstance3D", true, false):
		(part as MeshInstance3D).material_override = stone
	Fx.puff(self, actor.global_position + Vector3.UP, Color(0.75, 0.78, 0.76), 1.8)

func _collapse(throne: Vector3, center: Vector3, hero_at: Vector3) -> void:
	_viy.clip("Stomp", 1.2)
	shot(throne + Vector3(3.0, 2.0, 13.0), throne + Vector3(0, 4.6, 0), throne + Vector3(2.0, 2.2, 12.0), throne + Vector3(0, 4.9, 0), 1.2, 55.0)
	await wait(1.9 * 0.62)
	sfx(&"slam", 8.0, 0.5)
	sfx(&"story_crack", 8.0, 0.5)
	sfx(&"story_impact", 4.0, 0.7)
	sfx(&"story_rumble", 3.0, 0.8)
	fx.lightning(1.4, 0.2)
	shake(0.5, 2.6)
	CombatVfx.ground_hit(self, throne + Vector3(0, 0, 3.0), 14.0)
	CombatVfx.shockwave(self, throne, 21.0, Color(0.6, 0.95, 0.85, 0.8), 0.6)
	var slabs: Array = hall.slabs
	for i in slabs.size():
		var slab := slabs[i] as Node3D
		if slab.global_position.z < throne.z + 4.0:
			continue
		var gap := Vector2(slab.global_position.x - hero_at.x, slab.global_position.z - hero_at.z).length()
		var tween := slab.create_tween()
		tween.tween_interval(clampf((gap - 6.0) * 0.06, 0.0, 1.0))
		tween.tween_property(slab, "position:y", slab.position.y - 30.0, 2.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.parallel().tween_property(slab, "rotation", Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)), 2.4)
	var loose: Array = [hall.seal]
	for entry: Dictionary in hall.pillars:
		loose.append(entry.node)
	loose.append_array(_cracks)
	for i in loose.size():
		var piece := loose[i] as Node3D
		var sink := piece.create_tween()
		sink.tween_interval(0.05 * i)
		sink.tween_property(piece, "position:y", piece.position.y - 30.0, 2.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	shot(hero_at + Vector3(0.5, 9.0, 6.0), hero_at, hero_at + Vector3(0.0, 2.0, 3.0), hero_at + Vector3(0, -22.0, -1.0), 3.2, 60.0)
	var falling: Array = [_actors.warden, _actors.sviat, _actors.lada, _actors.severyn]
	for i in falling.size():
		var body := falling[i] as Node3D
		var tween := body.create_tween()
		tween.tween_interval(0.1 * i)
		tween.tween_property(body, "global_position", body.global_position + Vector3(randf_range(-2, 2), -30.0, randf_range(-2, 2)), 2.6) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	(_actors.lada as StoryActor).act("Death01", 0.6)
	(_actors.severyn as StoryActor).act("Death01", 0.6)
	await wait(1.6)
	fade_to(Color.WHITE, 0.7)
	await wait(0.8)
	AudioManager.stop_music(0.1)
	await wait(1.2)
	fade_to(Color.BLACK, 1.4)
	await wait(1.4)
	music(&"town", 4.0)
	await title("Сорок років потому", "…а пам'ятаєш ти лише темряву", 3.6)
