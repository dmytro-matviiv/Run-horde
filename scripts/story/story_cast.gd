class_name StoryCast
extends RefCounted

## ДРУЗІ З ВАРТИ: однакові в спогадах, на статуї, у данжах і фіналі.

const SVIAT_LOOK := {"gender": "male", "skin": 1, "hair": 1, "hair_color": 4, "beard": true, "eyes": 1}
const LADA_LOOK := {"gender": "female", "skin": 0, "hair": 3, "hair_color": 5, "eyes": 2}
const SEVERYN_LOOK := {"gender": "male", "skin": 2, "hair": 2, "hair_color": 0, "eyes": 3}
## Лада через сорок років: сиве волосся.
const OLD_LADA_LOOK := {"gender": "female", "skin": 0, "hair": 3, "hair_color": 3, "eyes": 2}

## Великий щит Святослава: синя емаль і золота руна захисту.
const SVIAT_SHIELD := "res://assets/models/story/sviat_shield.glb"

static var _stone: StandardMaterial3D
static var _sviat_weapon: WeaponDef

static func gear(family: String, tint: Color, helmet: bool = false) -> Dictionary:
	var result := {}
	for slot: Array in [["helmet", "Head"], ["chest", "Body"], ["legs", "Legs"], ["boots", "Feet"]]:
		if slot[0] == "helmet" and not helmet:
			continue
		result[slot[0]] = {"parts": [family + "_" + slot[1]], "tint": tint, "rarity": "epic"}
	return result

## Вкласти зброю в руки (як у пролозі) — щойно модель стане у сцену:
## хват рахується від світових положень кісток.
static func arm(model: Node3D, base: String) -> void:
	if model.is_inside_tree():
		_attach(model, base)
	else:
		model.ready.connect(_attach.bind(model, base), CONNECT_ONE_SHOT)

## Зброя друзів: "sviat" — меч і його власний щит, решта — звичайні предмети.
static func weapon_of(base: String) -> WeaponDef:
	if base != "sviat":
		return ItemDb.weapon_def({"base": base})
	if _sviat_weapon == null:
		_sviat_weapon = ItemDb.weapon_def({"base": "knight_aegis"}).duplicate() as WeaponDef
		_sviat_weapon.offhand_model = load(SVIAT_SHIELD)
	return _sviat_weapon

static func _attach(model: Node3D, base: String) -> void:
	var weapon := weapon_of(base)
	if weapon == null:
		return
	var hero := HeroPool.get_def(weapon.hero_id)
	HeroBuilder.attach_weapon(model, hero, weapon, &"hand_r", &"hand_l",
		HeroBuilder.character_grip(weapon, false), HeroBuilder.character_left_hand(weapon))
	HeroBuilder.setup_character_hands(model, weapon, false)

## who: "sviat", "lada", "old_lada", "severyn", "man" (селянин), "warden" (власний вигляд героя
## в спорядженні з прологу).
static func build(who: String, armed: bool = true) -> Node3D:
	var model: Node3D
	match who:
		"sviat":
			model = StoryActor.character(SVIAT_LOOK, gear("Tank4", Color(0.72, 0.82, 1.15)))
			if armed:
				arm(model, "sviat")
		"lada":
			model = StoryActor.character(LADA_LOOK, gear("Mage4", Color(1.15, 0.7, 0.55)))
			if armed:
				arm(model, "inferno_staff")
		"old_lada":
			model = StoryActor.character(OLD_LADA_LOOK, gear("Mage2", Color(0.6, 0.55, 0.75)))
		"man":
			model = StoryActor.townsman("folk_b")
		"severyn":
			model = StoryActor.character(SEVERYN_LOOK, gear("Archer4", Color(0.55, 0.5, 0.72), true))
			if armed:
				arm(model, "storm_bow")
		_:
			var look: Dictionary = GameState.character.get("look", CharacterBuilder.DEFAULT_LOOK)
			model = StoryActor.character(look, gear("Sword4", Color.WHITE))
			if armed:
				arm(model, "blade_storm")
	return model

static func animator(model: Node3D) -> AnimationPlayer:
	var found := model.find_children("*", "AnimationPlayer", true, false)
	return found[0] as AnimationPlayer if not found.is_empty() else null

## Поставити модель у мить кліпу й лишити так (для статуї та нерухомих кадрів).
static func pose(model: Node3D, clip: String, at: float) -> void:
	var player := animator(model)
	if player == null or not player.has_animation(clip):
		return
	player.play(clip, 0.0, 0.0)
	player.seek(player.get_animation(clip).length * at, true)
	player.pause()

static func loop(model: Node3D, clip: String, offset: float = 0.0) -> void:
	var player := animator(model)
	if player == null or not player.has_animation(clip):
		return
	player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	player.play(clip, 0.2)
	player.seek(offset, true)

static func stone_material() -> StandardMaterial3D:
	if _stone == null:
		# Тесаний світлий камінь: без мохових плям, лише зернистість.
		_stone = StandardMaterial3D.new()
		_stone.normal_enabled = true
		_stone.normal_texture = load("res://assets/textures/story/rock_n.png")
		_stone.normal_scale = 0.45
		_stone.albedo_color = Color(0.64, 0.66, 0.71)
		_stone.uv1_triplanar = true
		_stone.uv1_scale = Vector3.ONE * 1.4
		_stone.roughness = 0.9
	return _stone

## Увесь вузол — із каменю.
static func petrify(node: Node3D) -> void:
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = stone_material()

## Святослав, що скам'янів зі щитом перед обличчям, на постаменті.
static func statue() -> Node3D:
	var root := Node3D.new()
	root.name = "SviatStatue"
	var masonry := StoryDecor.textured("wall", 1.5, Color(0.72, 0.74, 0.8))
	_block(root, Vector3(2.5, 0.18, 2.5), 0.09, masonry)
	_block(root, Vector3(1.9, 0.62, 1.9), 0.49, masonry)
	_block(root, Vector3(2.05, 0.1, 2.05), 0.85, stone_material())
	_block(root, Vector3(1.4, 0.12, 1.4), 0.96, stone_material())
	var body := build("sviat")
	body.name = "Body"
	body.position.y = 1.02 + CharacterBuilder.SOLE
	body.scale = Vector3.ONE * 1.25
	root.add_child(body)
	body.ready.connect(func() -> void:
		pose(body, "Shield_OneShot", 0.35)
		petrify(body))
	# Квіти й свічки, які носять діти.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var blooms: Array[Mesh] = [load("res://assets/world/veg/flower3_l0.res"), load("res://assets/world/veg/flower4_l0.res")]
	for i in 18:
		var bloom := MeshInstance3D.new()
		bloom.mesh = blooms[i % 2]
		var side := rng.randf_range(-1.1, 1.1)
		bloom.position = Vector3(side, 0.18 if absf(side) < 1.2 else 0.0, rng.randf_range(1.0, 1.2))
		var box := bloom.mesh.get_aabb()
		bloom.scale = Vector3.ONE * (rng.randf_range(0.28, 0.42) / maxf(box.size.y, 0.01))
		bloom.rotation = Vector3(rng.randf_range(-0.25, 0.25), rng.randf() * TAU, rng.randf_range(-0.25, 0.25))
		root.add_child(bloom)
	for x in [-0.75, 0.55, 0.8]:
		var candle := (load("res://assets/models/haven/props/CandleStick.gltf") as PackedScene).instantiate() as Node3D
		candle.position = Vector3(x, 0.18, 1.14)
		root.add_child(candle)
	return root

static func _block(root: Node3D, size: Vector3, height: float, material: Material) -> void:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = material
	node.position.y = height
	root.add_child(node)
