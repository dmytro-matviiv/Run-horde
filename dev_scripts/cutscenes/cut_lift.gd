extends CutBase

## ВІДЕО 4 «Повіки» (~16 с): Вій велить підняти повіки; ланцюги натягуються; погляд; назва.

const BEARER := "res://assets/models/monsters/crypt_warlock.glb"
var _viy: ViyBoss
var _actors := {}
var _bearers: Array[Node3D] = []

func run() -> void:
	AudioManager.set_ambient(&"cave")
	use_zone("hall")
	env.ambient_light_energy = 0.8
	set_fade(Color.BLACK)
	var throne: Vector3 = hall.throne
	var entry: Vector3 = hall.entry
	_viy = place_viy(throne)
	_viy.clip("Idle")
	var spots: Array = hall.bearers
	for i in 4:
		var at: Vector3 = spots[i]
		var m := monster(BEARER, at, atan2(throne.x - at.x, throne.z - at.z), "Idle", 0.9, 1.0, Color(0.62, 0.68, 0.7))
		_bearers.append(m)
		_viy.face_parts.set_chain(i, m, zones.hall)
		_viy.face_parts.restore_chain(i, m)
	var back := entry + Vector3(0, 0, -5.0)
	_actors.sviat = cast("sviat", back + Vector3(-2.2, 0, 0.6), throne, "Idle_Shield")
	_actors.lada = cast("lada", back + Vector3(2.2, 0, 0.8), throne, "Idle")
	_actors.severyn = cast("severyn", back + Vector3(-3.8, 0, 1.8), throne, "Idle")
	_actors.warden = cast("warden", back, throne, "Sword_Idle")
	await get_tree().create_timer(0.6).timeout
	var face := throne + Vector3(0, 7.84, 1.06)
	# а) повіки важкі — крупно; наприкінці репліки вони піднімаються
	shot(face + Vector3(1.4, -0.6, 6.0), face, face + Vector3(0.5, -0.4, 4.4), face + Vector3(0, 0.1, 0), slot("t_lift") + 3.4, 42.0, 34.0, 0.0, 0.0, 0.02)
	sfx(&"story_riser", -2.0)
	music(&"story_reveal", 0.4)
	fade_to(Color(0, 0, 0, 0), 0.7)
	await wait(0.8)
	voice("t_lift", false, 3.0)
	duck(-9.0, 1.0, slot("t_lift"))
	await wait(slot("t_lift") * 0.8)
	sfx(&"ab_chain", 4.0, 0.6)
	shake(0.2, 1.2)
	_viy.face_parts.create_tween().tween_property(_viy.face_parts, "lift", 0.42, 1.8)
	await wait(slot("t_lift") * 0.2 + 0.4)
	fx.flash(Color(0.8, 1.0, 0.92), 0.7, 0.8)
	sfx(&"story_impact", 2.0)
	punch(6.0, 0.6)
	await wait(1.6)
	# б) рик: ланцюги натягнуті, погляд на залу
	shot(throne + Vector3(0, 5.0, 16.0), throne + Vector3(0, 4.2, 0), throne + Vector3(0, 6.5, 15.0), throne + Vector3(0, 4.8, 0), 3.2, 55.0, 48.0)
	_viy.clip("Roar")
	sfx(&"boss_intro")
	fx.lightning(1.0, 0.25)
	shake(0.35, 1.6)
	await wait(1.0)
	CombatVfx.shockwave(self, throne + Vector3(0, 0.3, 2.0), 16.0, Color(0.5, 1.0, 0.9, 0.9), 1.0)
	await wait(2.2)
	# в) четверо — крихітні перед велетнем
	var p: Vector3 = (_actors.warden as StoryActor).global_position
	shot(p + Vector3(1.0, 0.9, 3.6), throne + Vector3(0, 4.5, 0), p + Vector3(0.6, 1.1, 3.0), throne + Vector3(0, 5.5, 0), 3.0, 46.0, 40.0)
	fx.flash(Color(0.5, 1.0, 0.9), 0.3, 0.6)
	await wait(2.6)
	fade_to(Color.BLACK, 0.5)
	await wait(0.6)
	await title("ВІЙ", "Той, чий погляд кам'янить", 3.2)
