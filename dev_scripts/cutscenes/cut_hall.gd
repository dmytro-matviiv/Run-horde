extends CutBase

## Огляд Тронної зали зі знімками (DEV): перевірка положень камер для відео «Тронна зала».

const BEARER := "res://assets/models/monsters/crypt_warlock.glb"

func run() -> void:
	use_zone("hall")
	set_fade(Color(0, 0, 0, 0))
	var h := PrologueWorld.HALL
	var throne: Vector3 = hall.throne
	var viy := place_viy(throne)
	viy.sleep_pose()
	var entry: Vector3 = hall.entry
	cast("warden", h + Vector3(0, 0, 8.5), throne, "Sword_Idle")
	cast("sviat", h + Vector3(-2.2, 0, 9.1), throne, "Idle_Shield")
	cast("lada", h + Vector3(2.2, 0, 9.3), throne, "Idle")
	cast("severyn", h + Vector3(-3.8, 0, 10.1), throne, "Idle")
	await get_tree().create_timer(0.8).timeout
	for entry_shot: Array in SHOTS:
		still(h + entry_shot[1], h + entry_shot[2], entry_shot[3], 0.0, 0.0)
		await snap(entry_shot[0])

const SHOTS := [
	["hall_a_s1a_end", Vector3(0.3, 1.8, -0.2), Vector3(0, 1.5, 10.5), 34.0],
	["hall_b_s1b_start", Vector3(7.0, 2.4, 15.0), Vector3(-1, 3.0, -4), 58.0],
	["hall_c_s1b_end", Vector3(6.0, 2.7, 12.6), Vector3(-1, 3.4, -4), 52.0],
	["hall_d_s3", Vector3(-3.0, 1.7, 6.7), Vector3(-3.8, 1.5, 10.1), 40.0],
	["hall_e_s3_end", Vector3(-3.4, 1.7, 7.3), Vector3(-3.8, 1.5, 10.1), 34.0],
	["hall_f_s4", Vector3(1.8, 1.6, 6.1), Vector3(-2.2, 1.45, 9.1), 40.0],
	["hall_g_s4_end", Vector3(1.0, 1.6, 6.4), Vector3(-2.2, 1.45, 9.1), 34.0],
	["hall_h_s5", Vector3(-3.0, 2.0, 2.0), Vector3(0, 6.0, -12), 50.0],
]
