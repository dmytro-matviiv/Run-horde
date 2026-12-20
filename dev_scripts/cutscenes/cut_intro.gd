extends CutBase

## ВІДЕО 1 «Тріщина»: вступ прологу (~80 с). Серце Вія, печаті, Орда, четверо, зіткнення, назва.
## Запуск: див. dev_scripts/cutscenes/render.py intro

const MON := "res://assets/models/monsters/"
var _horde: Array[Node3D] = []
var _heroes := {}
var _viy: ViyBoss

func run() -> void:
	AudioManager.set_ambient(&"storm")
	var only := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("only="):
			only = arg.substr(5)
	# only=s5,s7 — зняти лише ці сцени (швидка перевірка кадрів)
	var parts := {"s1": _s1_heart, "s2": _s2_land, "s3": _s3_seals, "s4": _s4_horde, "s5": _s5_four, "s6": _s6_clash, "s7": _s7_eyelid}
	for key: String in parts:
		if only == "" or only.split(",").has(key):
			await (parts[key] as Callable).call()

func _hall_dark() -> void:
	use_zone("hall")
	env.ambient_light_energy = 0.32
	env.fog_density = 0.012
	env.fog_light_color = Color(0.05, 0.1, 0.13)
	sun.light_energy = 0.08

# ---- 1. серце: темрява, повіка Вія ----
func _s1_heart() -> void:
	_hall_dark()
	var throne: Vector3 = hall.throne
	_viy = place_viy(throne)
	_viy.sleep_pose()
	var spot := SpotLight3D.new()
	spot.light_color = Color(0.4, 0.95, 0.85)
	spot.light_energy = 14.0
	spot.spot_range = 40.0
	spot.spot_angle = 22.0
	spot.position = throne + Vector3(-5, 15, 12)
	add_child(spot)
	spot.look_at(throne + Vector3(0, 7.6, 1.0))
	set_fade(Color.BLACK)
	shot(throne + Vector3(3.2, 0.5, 11.0), throne + Vector3(0, 5.2, 0), throne + Vector3(0.8, 1.6, 7.2), throne + Vector3(0, 7.4, 1.0), 9.5, 36.0, 26.0, 0.0, 0.0, 0.02)
	await wait(0.6)
	fx.beat(0.5)
	fade_to(Color(0, 0, 0, 0), 1.6)
	await wait(1.4)
	voice("in_viy_wait", false, 2.0)
	duck(-8.0, 1.0, slot("in_viy_wait"))
	await wait(2.4)
	fx.beat(0.55)
	await wait(2.2)
	fx.beat(0.7)
	await wait(2.4)
	fx.beat(0.9)
	await wait(1.0)
	fx.flash(Color(0.5, 1.0, 0.9), 0.9, 0.6)
	fx.lightning(1.0, 0.5)

# ---- 2. долина перед бурею ----
func _s2_land() -> void:
	use_zone("field")
	env.ambient_light_energy = 1.0
	var f := PrologueWorld.FIELD
	_viy.queue_free()
	shot(f + Vector3(-2, 15, 36), f + Vector3(0, 3, -22), f + Vector3(1, 6.5, 14), f + Vector3(0, 3.5, -26), 7.2, 52.0, 40.0)
	voice("in_rule", false, 2.0)
	duck(-8.0, 1.0, slot("in_rule"))
	await wait(slot("in_rule"))

# ---- 3. печаті тріскають ----
func _s3_seals() -> void:
	var f := PrologueWorld.FIELD
	var pillars: Array = field.pillars
	voice("in_seals", false, 2.0)
	var pos: Array = []
	for pillar: Dictionary in pillars:
		pos.append((pillar.node as Node3D).global_position)
	# а) нижній план: перша печать
	shot(pos[0] + Vector3(3.0, 0.5, 4.5), pos[0] + Vector3(0, 3.8, 0), pos[0] + Vector3(2.2, 1.0, 3.6), pos[0] + Vector3(0, 4.6, 0), 1.7, 42.0, 34.0)
	await wait(0.9)
	_crack(pillars[0], pos[0], 1.0)
	await wait(0.9)
	# б) друга: збоку, довгий об'єктив
	shot(pos[1] + Vector3(-7.0, 2.2, 3.0), pos[1] + Vector3(0, 3.5, 0), pos[1] + Vector3(-6.0, 2.6, 2.4), pos[1] + Vector3(0, 4.0, 0), 1.4, 28.0)
	await wait(0.5)
	_crack(pillars[1], pos[1], 1.0)
	await wait(0.9)
	# в) третя: зверху
	shot(pos[2] + Vector3(3.0, 8.5, 5.0), pos[2], pos[2] + Vector3(2.2, 7.0, 3.5), pos[2], 1.3, 44.0)
	await wait(0.4)
	_crack(pillars[2], pos[2], 1.0)
	await wait(0.9)
	# г) четверта: колона світла в небо, камера знизу
	shot(pos[3] + Vector3(-4.0, 0.4, 6.0), pos[3] + Vector3(0, 4.0, 0), pos[3] + Vector3(-3.4, 0.5, 5.0), pos[3] + Vector3(0, 9.0, 0), 2.4, 30.0)
	await wait(0.4)
	_crack(pillars[3], pos[3], 1.6)
	fx.flash(Color(0.6, 1.0, 0.9), 0.7, 0.8)
	await wait(2.2)

func _crack(pillar: Dictionary, at: Vector3, power: float) -> void:
	PrologueWorld.crack_pillar(pillar, self)
	fx.seal_burst(self, at, power)
	fx.column(self, at, Color(0.5, 1.0, 0.85), 30.0, 1.6, 1.1)
	sfx(&"story_impact", -2.0)
	sfx(&"story_rumble", -4.0)
	shake(0.35 * power, 0.7)
	punch(-3.0 * power, 0.35)
	fx.pulse(Color(0.1, 0.4, 0.35), 0.3, 0.5)

# ---- 4. земля віддає Орду ----
func _s4_horde() -> void:
	set_fade(Color(0, 0, 0, 0))
	fx.wisps(self, Vector3(0, 0, -8), 34.0, 46.0, 90, Color(0.45, 1.0, 0.8))
	voice("in_horde", false, 2.0)
	duck(-8.0, 1.0, slot("in_horde"))
	var kinds := ["skeleton_warrior", "orc_cleaver", "orc_shield", "orc_pyro"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var rows := 9
	for row in rows:
		var z := 4.0 - row * 3.4
		var per := 9 if row < 6 else 6
		for i in per:
			var x := (i - (per - 1) * 0.5) * 3.1 + rng.randf_range(-0.7, 0.7)
			var kind: String = kinds[(row + i) % kinds.size()]
			var m := monster(MON + kind + ".glb", Vector3(x, 0, z + rng.randf_range(-0.6, 0.6)), PI + rng.randf_range(-0.25, 0.25), "Idle", rng.randf_range(0.8, 1.2), 1.0, Color(0.72, 1.0, 0.9))
			_horde.append(m)
			rise(m, 0.9, 0.25 + row * 0.42 + rng.randf() * 0.35, 2.6)
	shot(Vector3(-1.5, 1.0, 14.0), Vector3(0, 1.8, -14), Vector3(1.0, 1.7, 1.0), Vector3(0, 2.2, -22), 7.4, 50.0, 40.0, 0.0, 0.0, 0.03)
	await wait(0.6)
	for i in 5:
		shake(0.12, 0.5)
		sfx(&"story_rumble", -6.0 - i)
		fx.pulse(Color(0.05, 0.3, 0.25), 0.25, 0.45)
		await wait(1.3)

# ---- 5. «Їх було четверо» ----
func _s5_four() -> void:
	use_zone("field")
	set_fade(Color(0, 0, 0, 0))
	var heroes_z := 12.0
	var face := Vector3(0, 0.0, -30.0)
	var sviat := cast("sviat", Vector3(-3.2, 0, heroes_z), face, "Idle_Shield")
	var lada := cast("lada", Vector3(-1.1, 0, heroes_z + 0.6), face, "Idle")
	var warden := cast("warden", Vector3(1.1, 0, heroes_z + 0.4), face, "Sword_Idle")
	var severyn := cast("severyn", Vector3(3.2, 0, heroes_z), face, "Idle")
	_heroes = {"sviat": sviat, "lada": lada, "warden": warden, "severyn": severyn}
	# темні силуети в спину, відблиск блискавки
	env.ambient_light_energy = 0.55
	shot(Vector3(0.4, 0.7, heroes_z + 6.4), Vector3(0, 2.2, heroes_z - 8), Vector3(0.4, 1.0, heroes_z + 5.2), Vector3(0, 2.5, heroes_z - 10), 4.3, 44.0, 38.0, 0.0, 0.0, 0.03)
	await wait(0.5)
	fx.lightning(1.0, 0.4)
	voice("in_four", false, 2.0)
	duck(-8.0, 0.8, slot("in_four"))
	await wait(1.3)
	fx.lightning(0.7, 0.5)
	await wait(1.6)
	# а) Святослав — щит; камера знизу, за ним небо
	shot(Vector3(-5.2, 0.55, heroes_z - 2.6), Vector3(-3.2, 1.35, heroes_z), Vector3(-4.7, 0.6, heroes_z - 2.2), Vector3(-3.2, 1.4, heroes_z), 3.4, 36.0, 32.0)
	sviat.act("Shield_OneShot", 0.8)
	voice("in_sviat", false, 1.0)
	await wait(0.8)
	fx.flash(Color(0.4, 0.6, 1.0), 0.25, 0.4)
	await wait(2.6)
	# б) Лада — вогонь у посох
	shot(Vector3(0.3, 0.5, heroes_z - 2.1), Vector3(-1.1, 1.4, heroes_z + 0.6), Vector3(-0.1, 0.55, heroes_z - 1.8), Vector3(-1.1, 1.45, heroes_z + 0.6), 2.9, 34.0, 30.0)
	lada.act("Spell_Simple_Shoot", 0.8)
	voice("in_lada", false, 1.0)
	await wait(0.6)
	fx.flash(Color(1.0, 0.55, 0.2), 0.3, 0.4)
	await wait(2.3)
	# в) Северин — лук, знизу в профіль
	shot(Vector3(5.3, 0.55, heroes_z - 2.4), Vector3(3.2, 1.35, heroes_z), Vector3(4.8, 0.6, heroes_z - 2.0), Vector3(3.2, 1.4, heroes_z), 3.6, 36.0, 32.0)
	severyn.act("Pistol_Aim_Neutral", 0.8)
	voice("in_sev", false, 1.0)
	await wait(3.6)
	# г) разом — над плечем Стража, вдалині Орда
	voice("in_night", false, 2.0)
	duck(-8.0, 0.8, slot("in_night"))
	shot(Vector3(1.9, 1.7, heroes_z + 2.6), Vector3(0, 1.9, heroes_z - 10), Vector3(0.9, 1.9, heroes_z + 1.2), Vector3(0, 2.0, heroes_z - 14), slot("in_night") + 0.6, 40.0, 32.0)
	warden.act("Sword_Attack", 0.4)
	await wait(slot("in_night") + 0.6)

# ---- 6. зіткнення ----
func _s6_clash() -> void:
	voice("in_charge", false, 2.0)
	duck(-8.0, 0.8, slot("in_charge"))
	for key: String in _heroes:
		var a: StoryActor = _heroes[key]
		a.play("Sprint", 0.1, 1.0)
		a.walk_to(a.global_position + Vector3(randf_range(-1, 1), 0, -22.0), 9.5, "Sprint")
	for m in _horde:
		play_clip(m, "Run", 1.1, 0.3)
		move_to(m, m.global_position + Vector3(randf_range(-1.5, 1.5), 0, 20.0), 2.6, 0.0, Tween.EASE_IN)
	shot(Vector3(0, 1.4, 17.0), Vector3(0, 1.8, 0), Vector3(0, 2.4, 9.5), Vector3(0, 1.8, -12), 2.4, 46.0, 34.0, 0.0, 0.0, 0.05)
	await wait(1.0)
	shot(Vector3(7.0, 2.0, 2.0), Vector3(0, 1.6, -4), Vector3(4.5, 1.7, 0.0), Vector3(0, 1.6, -6), 1.8, 30.0, 26.0)
	await wait(1.6)
	sfx(&"story_impact", 2.0)
	sfx(&"hit_blade", 0.0)
	fx.flash(Color(1, 1, 1), 1.0, 1.4)
	punch(-6.0, 0.5)
	shake(0.5, 0.6)
	fade_to(Color(1, 1, 1, 1), 0.35)
	await wait(0.6)

# ---- 7. Вій піднімає повіки, назва ----
func _s7_eyelid() -> void:
	_heroes.clear()
	for m in _horde:
		m.queue_free()
	_horde.clear()
	_hall_dark()
	var throne: Vector3 = hall.throne
	_viy = place_viy(throne)
	_viy.clip("Idle")
	set_fade(Color(1, 1, 1, 1))
	await get_tree().process_frame
	await get_tree().process_frame
	_viy._animation.pause()
	await get_tree().process_frame
	await get_tree().process_frame
	var face: ViyFace = _viy.face_parts
	face.lift = 0.0
	# камера — просто перед обличчям, куди воно дивиться; трохи збоку й нижче, щоб було видно важкі повіки
	var eyes := face.to_global(Vector3(0.0, 1.458, 0.15))
	var forward := (face.global_basis * Vector3(0, 0, 1)).normalized()
	var side := forward.cross(Vector3.UP).normalized()
	var far_cam := eyes + forward * 5.6 + side * 0.9 + Vector3(0, -0.5, 0)
	var near_cam := eyes + forward * 3.5 + side * 0.35 + Vector3(0, -0.25, 0)
	shot(far_cam, eyes, near_cam, eyes, 7.0, 24.0, 17.0, 0.0, 0.0, 0.015)
	fade_to(Color(0, 0, 0, 0), 0.9)
	await wait(1.4)
	voice("in_viy_lift", false, 3.0)
	duck(-10.0, 0.8, slot("in_viy_lift"))
	sfx(&"boss_intro", -2.0)
	await wait(0.9)
	create_tween().tween_property(face, "lift", 1.0, 2.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await wait(1.6)
	sfx(&"story_impact", -4.0)
	fx.pulse(Color(0.1, 0.9, 0.8), 0.45, 0.6)
	fx.flash(Color(0.4, 1.0, 0.9), 0.5, 0.8)
	await wait(2.0)
	fade_to(Color.BLACK, 0.8)
	await wait(1.0)
	await title("РУННА ОРДА", "Пролог · Ніч, яку забули", 4.4)
