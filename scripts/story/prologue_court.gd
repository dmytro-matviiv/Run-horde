class_name PrologueCourt
extends RefCounted

## Двір Варти (пролог): кам'яний двір між входом під горою й Головною брамою
## тронної зали. Спершу вузький місток над проваллям — плити з вогнем і
## маятники-леза; далі коло перед Брамою, де стоїть Вартовий, прикутий трьома
## ланцюгами до рунних якорів. Усі стіни й опори мають колізію.

const COURT := Vector3(200, 0, 0)
## Півширина двору, півдовжина, ширина мостка.
const HALF_W := 15.0
const HALF_L := 32.0
const BRIDGE_W := 5.2
## Стежка-міст: від входу (z = +26) до арени (z = -6).
const BRIDGE_FROM := 20.0
const BRIDGE_TO := -4.0
const DAIS := Vector3(0, 0, -17.0)
const GATE_Z := -31.0

static func build(parent: Node3D) -> Dictionary:
	var floor_stone := StoryDecor.textured("flagstone", 6.0, Color(0.9, 0.92, 1.0))
	var wall := StoryDecor.textured("wall", 5.0, Color(0.86, 0.86, 1.0))
	var trim := StoryDecor.textured("wall", 3.0, Color(0.6, 0.58, 0.72))
	var dark := StoryDecor.textured("rock", 4.0, Color(0.42, 0.4, 0.55))
	var fixed := PrologueWorld.still(parent)
	var at := COURT

	# --- підлога: передпокій, міст над проваллям, арена ---
	var bridge_len := BRIDGE_FROM - BRIDGE_TO
	var bridge_mid := (BRIDGE_FROM + BRIDGE_TO) * 0.5
	PrologueWorld.box(fixed, Vector3(BRIDGE_W * 2.0, 1.0, bridge_len), at + Vector3(0, -0.5, bridge_mid), floor_stone)
	PrologueWorld.solid(parent, Vector3(BRIDGE_W * 2.0, 1.0, bridge_len + 0.4), at + Vector3(0, -0.5, bridge_mid))
	PrologueWorld.box(fixed, Vector3(HALF_W * 2.0, 1.0, 12.0), at + Vector3(0, -0.5, 26.0), floor_stone)
	PrologueWorld.solid(parent, Vector3(HALF_W * 2.0, 1.0, 12.0), at + Vector3(0, -0.5, 26.0))
	PrologueWorld.box(fixed, Vector3(HALF_W * 2.0, 1.0, 28.0), at + Vector3(0, -0.5, -18.0), floor_stone)
	PrologueWorld.solid(parent, Vector3(HALF_W * 2.0, 1.0, 28.0), at + Vector3(0, -0.5, -18.0))
	# Провалля: тьмяне сяйво глибоко внизу.
	var abyss := PrologueWorld.glow(Color(0.1, 0.38, 0.34), 0.45)
	for side: float in [-1.0, 1.0]:
		var x := side * (BRIDGE_W + (HALF_W - BRIDGE_W) * 0.5)
		PrologueWorld.box(fixed, Vector3(HALF_W - BRIDGE_W, 0.4, bridge_len), at + Vector3(x, -9.0, bridge_mid), abyss)
		PrologueWorld.box(fixed, Vector3(0.6, 9.0, bridge_len), at + Vector3(side * (BRIDGE_W + 0.3), -4.5, bridge_mid), dark)
		# Парапет мосту: низький на вигляд, але непрохідний.
		PrologueWorld.box(fixed, Vector3(0.7, 1.3, bridge_len), at + Vector3(side * (BRIDGE_W - 0.2), 0.65, bridge_mid), trim)
		PrologueWorld.solid(parent, Vector3(0.9, 4.0, bridge_len + 0.4), at + Vector3(side * (BRIDGE_W - 0.2), 2.0, bridge_mid))
		# Край провалля: низький мур на початку й наприкінці мосту, а над самою безоднею —
		# невидима стіна, щоб ніхто (і напарники) не зійшов зі скелі.
		var gap_w := HALF_W - BRIDGE_W
		var gap_x := side * (BRIDGE_W + gap_w * 0.5)
		for edge: float in [BRIDGE_FROM, BRIDGE_TO]:
			PrologueWorld.box(fixed, Vector3(gap_w, 1.1, 0.8), at + Vector3(gap_x, 0.55, edge), trim)
		PrologueWorld.solid(parent, Vector3(gap_w, 4.0, bridge_len + 1.0), at + Vector3(gap_x, 2.0, bridge_mid))
		# Скелі, що виходять з безодні.
		for k in 4:
			var spike := Vector3(side * (BRIDGE_W + 2.0 + float(k % 2) * 3.0), -3.0, 17.0 - k * 6.0)
			PrologueWorld.cylinder(fixed, 0.3, 1.6 + k * 0.2, 7.0, at + spike, dark, 6)

	# --- зовнішні стіни ---
	for side: float in [-1.0, 1.0]:
		PrologueWorld.box(fixed, Vector3(1.6, 11.0, HALF_L * 2.0), at + Vector3(side * (HALF_W + 0.8), 5.5, 0), wall)
		PrologueWorld.solid(parent, Vector3(1.6, 11.0, HALF_L * 2.0), at + Vector3(side * (HALF_W + 0.8), 5.5, 0))
		for i in 9:
			var z := 27.0 - i * 7.0
			var p := at + Vector3(side * (HALF_W - 0.2), 0, z)
			PrologueWorld.box(fixed, Vector3(0.8, 11.2, 1.2), p + Vector3(0, 5.6, 0), trim)
			PrologueWorld.box(fixed, Vector3(1.2, 0.5, 1.6), p + Vector3(0, 0.25, 0), trim)
			PrologueWorld.box(fixed, Vector3(1.1, 0.5, 1.5), p + Vector3(0, 10.9, 0), trim)
	PrologueWorld.box(fixed, Vector3(HALF_W * 2.0, 11.0, 1.6), at + Vector3(0, 5.5, HALF_L + 0.8), wall)
	PrologueWorld.solid(parent, Vector3(HALF_W * 2.0 + 4.0, 11.0, 1.6), at + Vector3(0, 5.5, HALF_L + 0.8))
	PrologueWorld.solid(parent, Vector3(HALF_W * 2.0 + 4.0, 11.0, 1.6), at + Vector3(0, 5.5, -HALF_L - 0.8))

	# --- арена: коло з рун, колони-ліхтарі ---
	var disc := CylinderMesh.new()
	disc.top_radius = 7.2
	disc.bottom_radius = 7.6
	disc.height = 0.3
	disc.radial_segments = 40
	PrologueWorld.mesh(fixed, disc, at + DAIS + Vector3(0, 0.15, 0), trim)
	for r: float in [4.0, 6.4]:
		var ring := TorusMesh.new()
		ring.inner_radius = r - 0.07
		ring.outer_radius = r + 0.07
		ring.rings = 48
		ring.ring_segments = 5
		PrologueWorld.mesh(fixed, ring, at + DAIS + Vector3(0, 0.33, 0), PrologueWorld.glow(PrologueWorld.RUNE_COLOR, 0.9))
	for i in 8:
		var a := float(i) / 8.0 * TAU
		PrologueWorld.rune_glyph(fixed, at + DAIS + Vector3(cos(a) * 5.2, 0.34, sin(a) * 5.2), a, 0.9, i, PrologueWorld.glow(PrologueWorld.RUNE_COLOR, 0.8))
	# Колони арени: дві пари, за ними можна сховатися від ударів уздовж.
	var pillars: Array[Vector3] = []
	for spot: Vector2 in [Vector2(-9.5, -4.5), Vector2(9.5, -4.5), Vector2(-9.5, -23.0), Vector2(9.5, -23.0)]:
		var p := at + Vector3(spot.x, 0, spot.y)
		PrologueWorld.cylinder(fixed, 0.9, 1.05, 6.4, p + Vector3(0, 3.2, 0), wall, 12)
		PrologueWorld.cylinder(fixed, 1.3, 1.3, 0.4, p + Vector3(0, 6.6, 0), trim, 12)
		PrologueWorld.cylinder(fixed, 1.4, 1.5, 0.4, p + Vector3(0, 0.2, 0), trim, 12)
		PrologueWorld.solid(parent, Vector3(1.9, 6.4, 1.9), p + Vector3(0, 3.2, 0))
		pillars.append(p)

	# --- Головна Брама ---
	var gate := _main_gate(parent, fixed, wall, trim)

	# --- якорі: три, довкола Вартового ---
	var anchors: Array[Vector3] = [at + Vector3(-11.0, 0, -13.0), at + Vector3(11.0, 0, -13.0), at + Vector3(0, 0, -26.0)]

	# --- вхід: брама з поля зачиняється ззаду ---
	PrologueWorld.box(fixed, Vector3(9.0, 7.5, 0.8), at + Vector3(0, 3.75, HALF_L - 0.2), dark)
	PrologueWorld.rune_glyph(fixed, at + Vector3(0, 4.2, HALF_L - 0.7), PI, 2.4, 1, PrologueWorld.glow(PrologueWorld.RUNE_COLOR, 0.8))
	var seal := PrologueWorld.solid(parent, Vector3(9.0, 7.5, 0.8), at + Vector3(0, 3.75, HALF_L - 0.4))

	_dress(parent, fixed, wall, trim, dark)
	PrologueWorld.merge(fixed)
	return {"start": at + Vector3(0, 0, 27.5), "bridge_start": at + Vector3(0, 0, BRIDGE_FROM), "bridge_end": at + Vector3(0, 0, BRIDGE_TO),
		"arena": at + DAIS, "gate": gate, "anchors": anchors, "pillars": pillars, "seal": seal,
		"gate_front": at + Vector3(0, 0, GATE_Z + 3.0)}

## Головна Брама: дві кам'яні стулки під велетенським Оком; ланцюги тримають їх зачиненими.
static func _main_gate(parent: Node3D, fixed: Node3D, wall: Material, trim: Material) -> Dictionary:
	var at := COURT + Vector3(0, 0, GATE_Z)
	var gold := StoryDecor.textured("rock", 1.5, Color(1.6, 1.15, 0.4))
	var shine := PrologueWorld.glow(PrologueWorld.RUNE_COLOR, 1.0)
	for side: float in [-1.0, 1.0]:
		PrologueWorld.cylinder(fixed, 1.5, 1.7, 13.0, at + Vector3(side * 6.4, 6.5, 0.0), wall, 14)
		PrologueWorld.cylinder(fixed, 2.0, 2.0, 0.6, at + Vector3(side * 6.4, 13.2, 0.0), gold, 14)
		PrologueWorld.cylinder(fixed, 1.9, 2.0, 0.6, at + Vector3(side * 6.4, 0.3, 0.0), trim, 14)
		PrologueWorld.solid(parent, Vector3(3.2, 13.0, 3.2), at + Vector3(side * 6.4, 6.5, 0.0))
	PrologueWorld.box(fixed, Vector3(16.6, 2.4, 3.0), at + Vector3(0, 12.6, 0.0), wall)
	PrologueWorld.box(fixed, Vector3(14.0, 0.5, 3.4), at + Vector3(0, 11.2, 0.4), gold)
	# Стулки.
	var doors := []
	var wood := StoryDecor.textured("bark", 2.6, Color(0.5, 0.48, 0.55))
	for side: float in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.position = at + Vector3(side * 3.8, 0, 0.6)
		parent.add_child(hinge)
		PrologueWorld.box(hinge, Vector3(3.8, 9.6, 0.7), Vector3(-side * 1.9, 4.8, 0), wood)
		PrologueWorld._door_art(hinge, side)
		doors.append(hinge)
	var body := PrologueWorld.solid(parent, Vector3(7.8, 10, 1.0), at + Vector3(0, 5.0, 0.6))
	# Велетенське Око над стулками.
	var eye := PrologueWorld.stone_eye(parent, at + Vector3(0, 11.6, 1.6), 0.0)
	(eye.node as Node3D).scale = Vector3(2.1, 2.1, 2.1)
	PrologueWorld.set_eye(eye, 0.0)
	# Засувки й кільця для ланцюгів.
	var rings := []
	for side: float in [-1.0, 1.0]:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.4
		ring.outer_radius = 0.62
		PrologueWorld.mesh(fixed, ring, at + Vector3(side * 3.4, 4.2, 1.2), gold, Vector3(PI * 0.5, 0, 0))
		rings.append(at + Vector3(side * 3.4, 4.2, 1.2))
	rings.append(at + Vector3(0, 8.4, 1.2))
	return {"doors": doors, "door_body": body, "eye": eye, "rings": rings, "at": at}

## Оздоба: стяги з Оком, жаровні, ланцюги, кристали, статуї, уламки.
static func _dress(parent: Node3D, fixed: Node3D, wall: Material, trim: Material, dark: Material) -> void:
	var dread := PrologueWorld.embroidery(Color(0.2, 0.08, 0.3), Color(0.9, 0.72, 0.3), Color(0.35, 0.95, 0.8))
	var at := COURT
	for side: float in [-1.0, 1.0]:
		# Жаровні вздовж мосту й арени.
		for z: float in [22.0, 14.0, 6.0, -2.0]:
			PrologueWorld.brazier(fixed, at + Vector3(side * (BRIDGE_W + 0.9), 0, z), int(z) % 16 == 0)
		for z: float in [-9.0, -17.0, -25.0]:
			PrologueWorld.brazier(fixed, at + Vector3(side * 13.4, 0, z), z == -17.0)
		for i in 7:
			var z := 27.0 - i * 8.5
			if i % 2 == 0:
				PrologueWorld.banner(fixed, at + Vector3(side * (HALF_W - 0.6), 0, z), -side * PI * 0.5, 7.2, dread)
			StoryDecor.chain(parent, at + Vector3(side * (HALF_W - 0.9), 10.3, z + 3.5), at + Vector3(side * (HALF_W - 0.9), 10.3, z - 3.5), 1.4)
		StoryDecor.crystals(fixed, at + Vector3(side * 13.6, 0, 29.0), StoryDecor.TEAL, 1.6)
		StoryDecor.crystals(fixed, at + Vector3(side * 13.2, 0, -29.0), StoryDecor.VIOLET, 1.4)
		StoryDecor.candles(fixed, at + Vector3(side * 12.0, 0, 28.0), 7)
		StoryDecor.candles(fixed, at + Vector3(side * 8.0, 0, -28.5), 7)
	# Статуї тих, хто не пройшов Двір.
	var specs := []
	var poses := [[-13.0, -9.0, "hit"], [13.0, -9.0, "archer"], [-13.0, -19.0, "mage"], [13.0, -19.0, "shield"], [-12.0, 28.0, "strike"], [12.0, 28.0, "plea"]]
	var base := StoryDecor.textured("wall", 2.0, Color(0.7, 0.68, 0.82))
	for pose: Array in poses:
		var spot := at + Vector3(float(pose[0]), 0, float(pose[1]))
		PrologueWorld.box(fixed, Vector3(1.3, 0.35, 1.3), spot + Vector3(0, 0.17, 0), base)
		PrologueWorld.solid(parent, Vector3(1.3, 3, 1.3), spot + Vector3(0, 1.5, 0))
		specs.append({"id": pose[2], "at": spot + Vector3(0, 0.35, 0), "yaw": -signf(float(pose[0])) * PI * 0.5 + 0.2, "size": 1.12})
	StoryDecor.statues(parent, specs, Color(0.9, 0.96, 1.0))
	var stones: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 5101
	for i in 30:
		stones.append(at + Vector3(rng.randf_range(-13.5, 13.5), 0, rng.randf_range(-28.0, -8.0) if i % 2 == 0 else rng.randf_range(20.0, 30.0)))
	StoryDecor.rubble(parent, stones, 0.17, StoryDecor.textured("rock", 1.6, Color(0.88, 0.86, 1.0)), 7)
	StoryDecor.shaft(fixed, at + Vector3(7.0, 0, -15.0), 2.4, 11.0, Color(0.55, 0.8, 1.0, 0.1))
	StoryDecor.motes(parent, at + Vector3(0, 3.5, 0), Vector3(HALF_W - 1.0, 3.0, 30.0), Color(0.5, 1.0, 0.85, 0.7), 110)

## Вартовий упав: Око розплющується, ланцюги звисають, стулки розходяться всередину.
static func open_gate(gate: Dictionary, seconds: float) -> void:
	var eye: Dictionary = gate.eye
	var holder := eye.node as Node3D
	var tween := holder.create_tween()
	tween.tween_method(func(open: float) -> void: PrologueWorld.set_eye(eye, open), 0.0, 1.0, 1.8)
	AudioManager.play(&"ab_chain", -1.0, 4.0, 0.6)
	var doors: Array = gate.doors
	for i in doors.size():
		var hinge := doors[i] as Node3D
		var side := -1.0 if i == 0 else 1.0
		var swing := hinge.create_tween()
		swing.tween_interval(2.0)
		if i == 0:
			swing.tween_callback(func() -> void:
				(gate.door_body as StaticBody3D).collision_layer = 0
				AudioManager.play(&"story_crack", -1.0, 3.0, 0.5))
		swing.tween_property(hinge, "rotation:y", -side * 1.8, seconds - 2.0) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
