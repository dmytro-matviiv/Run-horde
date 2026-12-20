extends CutBase

## Огляд Двору Варти зі знімками (DEV): вигляд пасток, арени, Вартового й ланцюгів.
const GUARD_MODEL := "res://assets/models/story/guard.glb"

func run() -> void:
	use_zone("court")
	set_fade(Color(0, 0, 0, 0))
	var c := PrologueCourt.COURT
	var hero := make_actor({"gender": "male", "skin": 1, "hair": 1, "hair_color": 2, "beard": false, "eyes": 1},
		gear_for("Sword5", Color.WHITE, true), c + Vector3(0, 0, 21.5), c + Vector3(0, 0, 0))
	var traps := CourtTraps.new()
	zones.court.add_child(traps)
	traps.hero = hero
	traps.add_plates(c + Vector3(0, 0, 11.5), 4, 4, Vector2(2.5, 3.4))
	for i in 3:
		traps.add_pendulum(c + Vector3(0, 0, 3.0 - i * 3.2), PrologueCourt.BRIDGE_W, i * 1.27)
	traps.activate(true)
	var guard := GuardBoss.new()
	guard.prepare(hero, load(GUARD_MODEL) as PackedScene, 16000.0)
	guard.arena_center = c + Vector3(0, 0, -18)
	zones.court.add_child(guard)
	guard.global_position = c + PrologueCourt.DAIS + Vector3(0, 0.3, 0)
	guard.finish_setup()
	guard.untargetable = true
	guard.clip("Idle")
	guard.bind([c + Vector3(-11, 0, -13), c + Vector3(11, 0, -13), c + Vector3(0, 0, -26)])
	await get_tree().create_timer(1.0).timeout
	for anchor: Enemy3D in guard.anchors:
		var model: Node3D = anchor.get("_model")
		print("ANCHOR pos=", anchor.global_position, " vis=", anchor.visible, " mvis=", model.visible, " mpos=", model.global_position, " layers=", anchor.collision_layer, "/", anchor.collision_mask, " proc=", anchor.is_physics_processing())
	for link in guard.get("_chain_nodes"):
		print("LINK ", link.global_position, " scale=", link.scale, " vis=", link.visible)
	for link in guard.get("_chain_nodes"):
		var m: MultiMesh = link.multimesh
		print("LINK vis=", link.visible, " count=", m.visible_instance_count, "/", m.instance_count, " t0=", m.get_instance_transform(0), " gpos=", link.global_position, " mesh=", m.mesh)
	# 1. Вид із входу на міст і арену.
	still(c + Vector3(0, 7.0, 30.5), c + Vector3(0, 2.0, 0), 62.0, 0.0, 0.0)
	await snap("court_1_entry")
	# 2. Плити зблизька, коли розжарюються.
	still(c + Vector3(-6.5, 5.2, 21.0), c + Vector3(0, 0, 11.0), 60.0, 0.0, 0.0)
	await get_tree().create_timer(1.1).timeout
	await snap("court_2_plates_a")
	await get_tree().create_timer(0.9).timeout
	await snap("court_2_plates_b")
	# 3. Маятники.
	still(c + Vector3(0, 3.6, 8.0), c + Vector3(0, 3.2, -2.0), 55.0, 0.0, 0.0)
	await snap("court_3_pend_a")
	await get_tree().create_timer(0.9).timeout
	await snap("court_3_pend_b")
	still(c + Vector3(-9.5, 6.5, 9.0), c + Vector3(0, 3.0, -1.0), 50.0, 0.0, 0.0)
	await snap("court_3_pend_side")
	# 4. Арена із Вартовим.
	still(c + Vector3(0, 8.0, 2.0), c + Vector3(0, 2.2, -17.0), 62.0, 0.0, 0.0)
	await snap("court_4_arena")
	still(c + Vector3(3.2, 2.6, -9.0), c + Vector3(0, 2.6, -17.0), 50.0, 0.0, 0.0)
	await snap("court_4_guard_close")
	# 5. Брама.
	still(c + Vector3(0, 4.0, -12.0), c + Vector3(0, 7.0, -31.0), 62.0, 0.0, 0.0)
	await snap("court_5_gate")
	# 6. Зверху на всю арену.
	still(c + Vector3(0, 22.0, -2.0), c + Vector3(0, 0, -18.0), 60.0, 0.0, 0.0)
	await snap("court_6_top")
	still(c + Vector3(14.0, 5.0, -25.0), c + Vector3(-4, 3.0, -14.0), 62.0, 0.0, 0.0)
	await snap("court_7_corner")
