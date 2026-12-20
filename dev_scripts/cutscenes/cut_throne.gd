extends CutBase

## ВІДЕО 3 «Тронна зала» (~38 с): четверо входять, Вій прокидається, розмова до слів «Ви прийшли забрати в мене темряву…».
## Далі гра: відповідь героя (його власний голос) і відео «Повіки» (cut_lift).

const BEARER := "res://assets/models/monsters/crypt_warlock.glb"
var _viy: ViyBoss
var _actors := {}
var _bearers: Array[Node3D] = []

func run() -> void:
	AudioManager.set_ambient(&"cave")
	use_zone("hall")
	env.ambient_light_energy = 0.9
	set_fade(Color.BLACK)
	var throne: Vector3 = hall.throne
	var entry: Vector3 = hall.entry
	_viy = place_viy(throne)
	_viy.sleep_pose()
	var spots: Array = hall.bearers
	for i in 4:
		var at: Vector3 = spots[i]
		var m := monster(BEARER, at, atan2(throne.x - at.x, throne.z - at.z), "Idle", 0.9, 1.0, Color(0.62, 0.68, 0.7))
		_bearers.append(m)
		_viy.face_parts.set_chain(i, m, zones.hall)
		_viy.face_parts.restore_chain(i, m)
	var face := throne
	# Усі кроки — всередині кола стін (радіус ~17): камера ніколи не заходить за стіну.
	_actors.sviat = cast("sviat", entry + Vector3(-2.0, 0, -0.4), throne, "Idle_Shield")
	_actors.lada = cast("lada", entry + Vector3(2.0, 0, -0.2), throne, "Idle")
	_actors.severyn = cast("severyn", entry + Vector3(-3.4, 0, 0.5), throne, "Idle")
	_actors.warden = cast("warden", entry + Vector3(0, 0, -1.0), throne, "Sword_Idle")
	await get_tree().create_timer(0.6).timeout
	await _s1_walk(entry, throne)
	await _s2_wake(throne)
	await _s3_severyn()
	await _s4_sviat()
	await _s5_dark(throne)

func _s1_walk(entry: Vector3, throne: Vector3) -> void:
	var h: Vector3 = PrologueWorld.HALL
	music(&"dungeon", 1.5)
	fade_to(Color(0, 0, 0, 0), 1.6)
	var stops := {"warden": Vector3(0, 0, -5.5), "sviat": Vector3(-2.2, 0, -4.9), "lada": Vector3(2.2, 0, -4.7), "severyn": Vector3(-3.8, 0, -3.9)}
	for who: String in stops:
		(_actors[who] as StoryActor).walk_to(entry + stops[who], 1.2, "Walk")
	# а) спереду, між колонами: четверо йдуть на камеру
	shot(h + Vector3(0, 1.6, 1.4), h + Vector3(0, 1.5, 11.5), h + Vector3(0.3, 1.8, -0.2), h + Vector3(0, 1.5, 10.5), 4.2, 38.0, 34.0, 0.0, 0.0, 0.02)
	await wait(4.2)
	# б) широко з-за правого боку: зала, колони, Вій у глибині
	shot(h + Vector3(7.0, 2.4, 15.0), h + Vector3(-1.0, 3.0, -4.0), h + Vector3(6.0, 2.7, 12.6), h + Vector3(-1.0, 3.4, -4.0), 4.2, 58.0, 52.0, 0.0, 0.0, 0.02)
	await wait(4.2)

func _s2_wake(throne: Vector3) -> void:
	var face := throne + Vector3(0, 7.84, 1.06)
	shot(throne + Vector3(5.5, 1.5, 11.5), throne + Vector3(0, 6.2, 0), face + Vector3(1.6, 0.0, 6.4), face, 5.4, 46.0, 38.0, 0.0, 0.0, 0.03)
	_viy.clip("Wake")
	sfx(&"story_crack", 2.0, 0.4)
	sfx(&"story_rumble", 0.0)
	fx.beat(0.7)
	shake(0.18, 1.4)
	await wait(1.4)
	voice("t_small", false, 3.0)
	duck(-9.0, 1.0, slot("t_small"))
	await wait(slot("t_small") + 0.3)

func _s3_severyn() -> void:
	var side: Vector3 = (_actors.severyn as StoryActor).global_position
	(_actors.severyn as StoryActor).act("Idle_Talking")
	shot(side + Vector3(0.8, 1.7, -3.4), side + Vector3(0, 1.5, 0), side + Vector3(0.4, 1.7, -2.8), side + Vector3(0, 1.5, 0), slot("t_talk") + 0.5, 40.0, 34.0)
	voice("t_talk", false, 1.5)
	await wait(slot("t_talk") + 0.4)

func _s4_sviat() -> void:
	var shield: Vector3 = (_actors.sviat as StoryActor).global_position
	(_actors.sviat as StoryActor).act("Shield_OneShot", 0.8)
	shot(shield + Vector3(4.0, 1.6, -3.0), shield + Vector3(0, 1.45, 0), shield + Vector3(3.2, 1.6, -2.7), shield + Vector3(0, 1.45, 0), slot("t_stone") + 0.5, 40.0, 34.0)
	sfx(&"ab_metal")
	voice("t_stone", false, 1.5)
	await wait(slot("t_stone") + 0.4)

func _s5_dark(throne: Vector3) -> void:
	_viy.clip("Idle")
	shot(throne + Vector3(-3.0, 2.0, 14.0), throne + Vector3(0, 6.0, 0), throne + Vector3(-1.2, 3.5, 12.0), throne + Vector3(0, 6.6, 0), slot("t_dark") + 0.8, 50.0, 44.0)
	voice("t_dark", false, 3.0)
	duck(-9.0, 1.0, slot("t_dark"))
	await wait(slot("t_dark") + 0.5)
	fade_to(Color.BLACK, 0.6)
	await wait(0.8)
