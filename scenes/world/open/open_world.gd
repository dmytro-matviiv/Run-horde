extends Node3D
class_name OpenWorld

## ВІДКРИТИЙ СВІТ «Долина Прихистку» — замість старого острова-містечка. Це одна
## велика карта 512×512 м: місто на терасах, луки, ферма, маєток, ліс, каменярня,
## цвинтар, болото, табір розбійників, перевал. Місто безпечне; за брамою — бої.
##
## Землю, будівлі, дерева й каміння запечено у 256 шматків по 32 м
## (res://assets/world/chunks, їх робить dev_scripts/world/world_builder.gd);
## WorldStreamer підвантажує квадрат навколо героя частинами й вивантажує віддалені,
## тож телефон ніколи не тримає весь світ. Тут — те, що оживає в грі: жителі, портал,
## вогні, інтерфейс, райони, безпечна зона. Живі речі прив'язано до шматків: шматок
## з'явився — з'явилися й вони, вивантажився — зникли разом із ним.

const JOYSTICK_SCENE := preload("res://scenes/ui/virtual_joystick.tscn")
const CAMERA_TOUCH_SCENE := preload("res://scenes/ui/camera_touch.tscn")
const COMBAT_BUTTONS_SCRIPT := preload("res://scenes/ui/combat_buttons.gd")
const DUNGEON_SELECT_SCRIPT := preload("res://scenes/ui/dungeon_select.gd")
const MAIN_MENU_PATH := "res://scenes/ui/main_menu.tscn"
const PAUSE_MENU_SCENE := preload("res://scenes/ui/pause_menu.tscn")
const DUNGEON_PATH := "res://scenes/dungeon/dungeon.tscn"
const NPC_DIR := "res://scenes/world/haven/npcs/"
const MENU_BUTTON_ART := "res://assets/ui/theme/button_menu.png"
const MENU_BUTTON_WIDTH := 140.0
const INVENTORY_SCENE := "res://scenes/ui/inventory.tscn"
const CHEST_MODEL := "res://assets/models/haven/props/Chest_Wood.gltf"
## Земля: один матеріал на всі шматки, шейдер — за якістю графіки (PerfSettings "terrain").
const TERRAIN_MATERIAL := "res://scenes/world/open/terrain_material.tres"
const TERRAIN_SHADERS := {
	"lite": "res://scenes/world/open/world_terrain_lite.gdshader",
	"mid": "res://scenes/world/open/world_terrain_mid.gdshader",
	"full": "res://scenes/world/open/world_terrain.gdshader",
}
const GROUND_PACK := "res://assets/textures/world/ground_pack.png"

## Куди ведуть дії жителів.
const ACTION_SCENES := {
	"heroes": "res://scenes/ui/heroes.tscn",
	"weapons": "res://scenes/ui/weapons.tscn",
	"talents": "res://scenes/ui/talent_tree_screen.tscn",
	"shop": "res://scenes/ui/shop.tscn",
	"inventory": "res://scenes/ui/inventory.tscn",
	"kits": "res://scenes/ui/starter_kits.tscn",
	"forge": "res://scenes/ui/forge.tscn",
	"auction": "res://scenes/ui/auction.tscn",
	"potions": "res://scenes/ui/potion_shop.tscn",
}

## Шар колізії дерев і каміння: герой і вороги його враховують, камера й снаряди — ні.
const VEG_LAYER := 8
## Камера, як у Death's Door: високо й далеко, під кутом на північ.
const CAMERA_DISTANCE := 11.5
const CAMERA_PITCH := -42.0
## Як часто перераховувати, куди веде підказка (сама стрілка рухається щокадру).
const GUIDE_REFRESH := 0.25
const ZONE_REFRESH := 0.4
const SCREEN_FADE := 0.16
## Світ — квадрат ±256 м; за цю межу героя не пускаємо.
const WORLD_LIMIT := 247.0
const SAVE_POSITION_EVERY := 20.0
## Скільки секунд на старті чекаємо, поки підвантажиться квадрат 5×5 шматків.
const START_WAIT := 8.0

@onready var player: CharacterBody3D = $Player
@onready var camera_rig: Node3D = $CameraRig
@onready var hud: CanvasLayer = $HUD
@onready var streamer: WorldStreamer = $Streamer
@onready var sun: DirectionalLight3D = $Sun
@onready var world_environment: WorldEnvironment = $WorldEnvironment

# --- інтерфейс ---
var _action_button: Button
var _gold_badge: CurrencyBadge
var _gems_badge: CurrencyBadge
var _hint: Label
var _hint_panel: PanelContainer
var _toast: Label
var _dialog: NpcDialog
var _pause_menu: Control
var _select: Control
var _bag: Label
var _gear_button: Button
var _frame: UnitFrame
## Велика смуга боса чи іменного ворога, що напав.
var _boss_bar: BossBar
var _combat_buttons: Control
var _zone_title: Label
var _zone_sub: Label
var _zone_tween: Tween

# --- жителі, місця, світ ---
var _npc_defs: Dictionary = {}
var _cell_items: Dictionary = {}      # Vector2i -> Array[Dictionary]
var _chunk_nodes: Dictionary = {}     # Vector2i -> Node3D (завантажені шматки)
var _npcs := {}                       # StringName -> HavenNpc (лише завантажені)
var _portal: HavenPortal
var _spots: Array[HavenSpot] = []
var _covers: Array[Node3D] = []       # дахи залів, які ховаються, коли герой усередині
## Як часто перевіряти, чи купили щось із виставленого на аукціоні.
const AUCTION_CHECK := 15.0
var _auction_wait := 3.0
## Що поруч (жителі, місця, портал): найближче — на кнопці дії.
var _nearby: Array = []
var _talking: HavenNpc
var _offer_index := 0
var _quest_world: QuestWorld
var _story: StoryWorld
var _journal: QuestJournal
var _journal_button: Button
var _mini_map: MiniMap
var _map_view: WorldMapView
var _click_move: ClickMove

# --- підказка «куди йти» ---
var _guide_marker: Sprite3D
var _guide_goal_cache: Array = []
var _pointer: QuestPointer
var _trail: GuideTrail                 # стрілки на землі, коли вартовий показує дорогу
var _directions := {}                  # {"id", "pos", "left"} — куди веде вартовий
var _equip_hint := false
var _guide_wait := 0.0

# --- бій ---
var _spawner: WorldSpawner
var _ticker_gold := 0
var _ticker_xp := 0
var _ticker_wait := 0.0

# --- райони й безпека ---
var _zone_id := ""
var _safe := true
var _zone_wait := 0.0
var _save_wait := SAVE_POSITION_EVERY
var _held := false

# --- екран жителя поверх світу ---
var _screen_layer: CanvasLayer
var _screen_loadout := ""

func _ready() -> void:
	SceneLoader.hold()
	_setup_sound()
	_npc_defs = WorldNpcs.all()
	_plan_places()
	player.set_torch_enabled(false)
	player.combat_input_enabled = false
	_setup_camera()
	_apply_quality()
	var arrival := _arrival()
	streamer.focus = player
	streamer.chunk_added.connect(_on_chunk_added)
	streamer.chunk_removed.connect(_on_chunk_removed)
	# Шматки під ногами — одразу (інакше герой впаде крізь ще порожню землю).
	streamer.preload_blocking(arrival, 1)
	player.global_position = Vector3(arrival.x, maxf(arrival.y, streamer.height_at(arrival.x, arrival.z)) + 0.1, arrival.z)
	camera_rig.snap_to_target()
	_build_hud()
	# Здоров'я й мана — з якими вийшов з данжу чи з гри.
	player.restore_vitals()
	_build_guide()
	_spawner = WorldSpawner.new()
	_spawner.name = "Enemies"
	add_child(_spawner)
	_spawner.setup(player, streamer)
	_spawner.enemy_killed.connect(_on_enemy_killed)
	_spawner.hero_gained.connect(_on_hero_gained)
	_spawner.loot_gold.connect(_on_gold_collected)
	_spawner.item_found.connect(func(item: Dictionary) -> void: _show_toast(Loc.t("Знайдено: %s") % ItemDb.title_of(item), ItemDb.color_of(item)))
	var fauna := WorldFauna.new()
	fauna.name = "Fauna"
	add_child(fauna)
	fauna.setup(player, streamer)
	var folk := Townsfolk.new()
	folk.name = "Townsfolk"
	add_child(folk)
	folk.setup(player)
	_quest_world = QuestWorld.new()
	_quest_world.name = "Quests"
	add_child(_quest_world)
	_quest_world.setup(player, streamer, _spawner, {"near": _on_near, "left": _on_left, "toast": _show_toast, "npc_position": _npc_position,
		"bark": func(line: String) -> void: _story.clue(line)})
	_story = StoryWorld.new()
	_story.name = "Story"
	add_child(_story)
	_story.setup(self)
	GameState.quest_message.connect(_on_quest_message)
	player.died.connect(_on_player_died)
	GameState.quests_changed.connect(_on_quests_changed)
	# Склеєні написи (торба, мітки підготовки) — перемалювати після зміни мови.
	Lang.changed.connect(_on_quests_changed)
	_on_quests_changed()
	GameState.overlay_host = self
	PerfSettings.quality_changed.connect(_on_quality_changed)
	_update_zone(true)
	# Решту квадрата шматків дочекаємось за екраном завантаження — не дольше за START_WAIT.
	var waited := 0.0
	while not streamer.is_area_ready(player.global_position, streamer.load_radius) and waited < START_WAIT:
		await get_tree().process_frame
		waited += get_process_delta_time()
	await get_tree().process_frame
	SceneLoader.release()
	if Story.awakening:
		_awaken()
	else:
		_show_click_hint()

# --- пробудження після прологу ---

var _awake_cine: Cinematic
## Наскільки бруківка біля брами вища за тверду землю.
const TOWN_PAVING := 0.045

## Герой лежить у багні біля брами, вартовий Ждан гукає — і веде до першого завдання.
func _awaken() -> void:
	Story.awakening = false
	var cine := Cinematic.new()
	add_child(cine)
	cine.setup(self)
	cine.female = Story.female()
	_awake_cine = cine
	var was_input: bool = player.combat_input_enabled
	player.story_freeze(true)
	hud.visible = false
	var at := player.global_position
	var guard_at: Vector3 = _npc_defs[&"guard"].pos
	guard_at.y = at.y
	player.story_face(guard_at)
	var rise := StoryGetUp.new()
	add_child(rise)
	rise.setup(player, TOWN_PAVING)
	# Кадри вставання — відносно героя: ноги до вартового, камера збоку.
	var front := (guard_at - at).normalized()
	var side := front.cross(Vector3.UP).normalized()
	var mid := at.lerp(guard_at, 0.5)
	cine.begin(0.0)
	cine.set_fade(1.0)
	cine.shot(at + Vector3(-0.4, 3.6, 1.6), at + Vector3(0, 0.1, 0), at + Vector3(-1.4, 2.0, 2.6), at + Vector3(0, 0.2, 0), 6.0, 46.0)
	await cine.fade(0.0, 2.4)
	# Ворухнувся — і знову впав.
	rise.go(0.2, 1.1)
	await cine.wait(1.2)
	rise.go(0.04, 0.9)
	await cine.wait(0.8)
	cine.shot(mid + Vector3(-0.6, 1.9, 4.2), guard_at + Vector3(0, 1.2, 0), mid + Vector3(-0.2, 1.7, 3.4), guard_at + Vector3(0, 1.4, 0), 4.0, 44.0)
	rise.go(0.24, 2.5)
	await cine.say("a_alive")
	# Підтягує ноги, спирається на лікті й руки.
	cine.shot(at + side * 2.6 + front * 0.9 + Vector3(0, 1.3, 0), at - front * 0.2 + Vector3(0, 0.35, 0),
		at + side * 2.3 + front * 1.2 + Vector3(0, 1.1, 0), at + Vector3(0, 0.5, 0), 3.5, 42.0)
	rise.go(0.62, 1.8)
	await cine.wait(1.9)
	await cine.say("a_dunno")
	# Присідає, відштовхується й встає на повний зріст.
	cine.shot(at + side * 2.3 + front * 1.4 + Vector3(0, 1.0, 0), at + Vector3(0, 0.6, 0),
		at + side * 1.7 + front * 2.1 + Vector3(0, 1.6, 0), at + Vector3(0, 1.35, 0), 3.0, 42.0)
	rise.go(1.0, 1.1)
	await cine.wait(1.5)
	rise.go(1.53, 1.0)
	await cine.wait(1.05)
	rise.settle()
	await cine.wait(0.9)
	cine.shot(mid + Vector3(-0.4, 1.8, 3.4), guard_at + Vector3(0, 1.4, 0), mid + Vector3(0.2, 1.8, 3.0), mid + Vector3(0, 1.3, 0), 5.0, 44.0)
	await cine.say("a_elder")
	await cine.say("a_hand")
	# Пропущену сцену теж завершуємо стоячи.
	rise.finish()
	cine.end(camera_rig.camera)
	_awake_cine = null
	hud.visible = true
	player.story_freeze(false)
	player.combat_input_enabled = was_input
	get_tree().create_timer(1.0).timeout.connect(cine.queue_free)
	if _npcs.has(&"guard") and not QuestBook.available_all(&"guard").is_empty():
		_talk(_npcs[&"guard"])

# --- звук місцевості ---

## Карта ґрунту світу: R — стежка, G — скеля, B — бруківка, A — сніг.
const SURFACE_MAP := "res://assets/textures/world/control.png"
var _surface_img: Image

func _setup_sound() -> void:
	var texture := load(SURFACE_MAP) as Texture2D
	if texture != null:
		_surface_img = texture.get_image()
		if _surface_img != null and _surface_img.is_compressed() and _surface_img.decompress() != OK:
			_surface_img = null
	AudioManager.surface_provider = _surface_at

## По чому ступає герой.
func _surface_at(at: Vector3) -> StringName:
	var soft := &"grass"
	if _surface_img != null:
		var side := _surface_img.get_width()
		var x := clampi(int((at.x + WorldData.HALF) / WorldData.SIZE * side), 0, side - 1)
		var y := clampi(int((at.z + WorldData.HALF) / WorldData.SIZE * side), 0, side - 1)
		var ground := _surface_img.get_pixel(x, y)
		if ground.a > 0.5:
			return &"snow"
		if ground.b > 0.5:
			return &"cobble"
		if ground.g > 0.5:
			return &"stone"
		if ground.r > 0.5:
			soft = &"gravel" if _zone_id == "quarry" else &"dirt"
	if WorldData.shared().slope_at(at.x, at.z) > 0.8:
		return &"stone"
	if _zone_id == "swamp":
		return &"wet"
	return soft

func _ambient_here() -> StringName:
	if _safe:
		return &"town"
	if _surface_at(player.global_position) == &"snow":
		return &"snow"
	match _zone_id:
		"swamp":
			return &"swamp"
		"quarry", "graveyard", "pass", "forge":
			return &"wind"
	return &"forest"

## Перші запуски: коротка підказка про керування.
func _show_click_hint() -> void:
	var shown := int(GameState.haven.get("click_hint", 0))
	if shown >= 3:
		return
	GameState.haven["click_hint"] = shown + 1
	_show_toast("Торкнись землі — герой піде туди. Торкнись ворога — вдарить.", UiTheme.GOLD)

# --- де з'являється герой ---

func _arrival() -> Vector3:
	if GameState.town_return_spot != Vector3.INF:
		var spot := GameState.town_return_spot
		GameState.town_return_spot = Vector3.INF
		return spot
	var saved: Variant = GameState.haven.get("world_pos")
	if saved is Array and (saved as Array).size() == 3:
		var at := Vector3(float(saved[0]), float(saved[1]), float(saved[2]))
		if absf(at.x) < WORLD_LIMIT and absf(at.z) < WORLD_LIMIT:
			return at
	var spawn: Array = WorldLayoutData.DATA.spawn
	return Vector3(float(spawn[0]), float(spawn[1]), float(spawn[2]))

func _remember_position() -> void:
	var at := player.global_position
	GameState.haven["world_pos"] = [snappedf(at.x, 0.1), snappedf(at.y, 0.1), snappedf(at.z, 0.1)]
	player.store_vitals()

## Місце перед порталом: сюди повертається герой із данжу.
func _portal_front() -> Vector3:
	var p: Array = WorldLayoutData.DATA.portal
	return Vector3(float(p[0]), float(p[1]) + 0.1, float(p[2]) + 5.5)

# --- довкілля й якість ---

func _setup_camera() -> void:
	camera_rig.distance = CAMERA_DISTANCE
	camera_rig.spring_arm.spring_length = CAMERA_DISTANCE
	camera_rig.set("_pitch", deg_to_rad(CAMERA_PITCH))
	camera_rig.spring_arm.rotation_degrees.x = CAMERA_PITCH
	camera_rig.camera.fov = 44.0
	camera_rig.camera.near = 0.3
	camera_rig.camera.far = 150.0
	# Будинки й мури високі: камера пролітає крізь них, а самі вони розчиняються (дизеринг).
	camera_rig.set_world_collision(false)
	player.collision_mask = 1 | VEG_LAYER

## Туман ховає край підвантаженої ділянки: що ближче край — то густіший туман.
func _apply_quality() -> void:
	var quality: int = PerfSettings.quality
	sun.shadow_enabled = bool(PerfSettings.get_value("shadows"))
	var env := world_environment.environment
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.6, 0.77, 0.95)
	env.fog_density = 1.0
	env.fog_sky_affect = 0.0
	var reach: Array = [60.0, 70.0, 80.0]
	var far_end: float = reach[quality]
	env.fog_depth_begin = far_end * 0.5
	env.fog_depth_end = far_end
	env.fog_depth_curve = 1.15
	camera_rig.camera.far = far_end + 40.0
	_apply_terrain()
	streamer.load_radius = int(PerfSettings.get_value("chunk_radius"))
	streamer.unload_radius = streamer.load_radius + 1
	for cell: Vector2i in _chunk_nodes:
		_apply_chunk_detail(_chunk_nodes[cell])

func _apply_terrain() -> void:
	var material := load(TERRAIN_MATERIAL) as ShaderMaterial
	if material == null:
		return
	var path: String = TERRAIN_SHADERS[String(PerfSettings.get_value("terrain"))]
	if material.shader == null or material.shader.resource_path != path:
		material.shader = load(path) as Shader
	material.set_shader_parameter(&"pack_tex", load(GROUND_PACK))

## Дрібноту міста (квіти в ящиках тощо) слабкий телефон не малює.
func _apply_chunk_detail(chunk: Node3D) -> void:
	var detail := chunk.get_node_or_null("TownDetail") as Node3D
	if detail != null:
		detail.visible = bool(PerfSettings.get_value("world_detail"))

func _on_quality_changed(_quality: int) -> void:
	_apply_quality()

# --- шматки світу: те, що оживає разом із ними ---

## Розкласти, до якого шматка належить кожне місце (жителі, портал, місця підготовки).
func _plan_places() -> void:
	for id: StringName in _npc_defs:
		var def: Dictionary = _npc_defs[id]
		_add_item(def.pos, {"kind": "npc", "id": id})
	var portal: Array = WorldLayoutData.DATA.portal
	_add_item(Vector3(float(portal[0]), float(portal[1]), float(portal[2])), {"kind": "portal"})
	var boons := {"meal": "camp_fire", "sharp": "anvil", "potion": "cauldron"}
	for id: String in boons:
		var p: Array = WorldLayoutData.DATA[boons[id]]
		_add_item(Vector3(float(p[0]), float(p[1]), float(p[2])), {"kind": "boon", "id": id})
	var chest: Array = WorldLayoutData.DATA.home_chest
	_add_item(Vector3(float(chest[0]), float(chest[1]), float(chest[2])), {"kind": "stash", "id": "home"})
	for s: Dictionary in WorldLayoutData.DATA.get("stations", []):
		var at: Array = s.pos
		_add_item(Vector3(float(at[0]), float(at[1]), float(at[2])), {"kind": "station", "id": s.id, "label": s.label, "action": s.action})

func _add_item(pos: Vector3, item: Dictionary) -> void:
	item["pos"] = pos
	var cell := WorldStreamer.cell_of(pos)
	if not _cell_items.has(cell):
		_cell_items[cell] = []
	(_cell_items[cell] as Array).append(item)

func _on_chunk_added(cell: Vector2i, chunk: Node3D) -> void:
	_chunk_nodes[cell] = chunk
	_apply_chunk_detail(chunk)
	SeeThrough.apply(chunk)
	_start_fx(chunk)
	for node: Node in chunk.get_children():
		if node.has_meta(&"cover_rect"):
			_covers.append(node as Node3D)
	_update_covers()
	for item: Dictionary in _cell_items.get(cell, []):
		match String(item.kind):
			"npc":
				_spawn_npc(item.id, chunk)
			"portal":
				_spawn_portal(item.pos, chunk)
			"boon":
				_spawn_boon(String(item.id), item.pos, chunk)
			"stash":
				_spawn_stash(item.pos, chunk)
			"station":
				_spawn_station(item, chunk)

func _on_chunk_removed(cell: Vector2i) -> void:
	# Вузли зникають разом із шматком — прибираємо лише посилання на них.
	var chunk: Node3D = _chunk_nodes.get(cell)
	_chunk_nodes.erase(cell)
	for item: Dictionary in _cell_items.get(cell, []):
		match String(item.kind):
			"npc":
				_npcs.erase(item.id)
			"portal":
				_portal = null
	if chunk == null:
		return
	var kept_spots: Array[HavenSpot] = []
	for spot in _spots:
		if is_instance_valid(spot) and not chunk.is_ancestor_of(spot):
			kept_spots.append(spot)
	_spots = kept_spots
	var kept_covers: Array[Node3D] = []
	for cover in _covers:
		if is_instance_valid(cover) and not chunk.is_ancestor_of(cover):
			kept_covers.append(cover)
	_covers = kept_covers
	var kept_near := []
	for thing in _nearby:
		if is_instance_valid(thing) and not chunk.is_ancestor_of(thing):
			kept_near.append(thing)
	_nearby = kept_near

func _spawn_npc(id: StringName, chunk: Node3D) -> void:
	if not WorldNpcs.present(id):
		return
	var def: Dictionary = _npc_defs[id]
	var path := NPC_DIR + String(def.look) + ".scn"
	if not ResourceLoader.exists(path):
		return
	var npc := HavenNpc.create(id, load(path))
	chunk.add_child(npc)
	var at: Vector3 = def.pos
	npc.global_position = Vector3(at.x, at.y if at.y != 0.0 else streamer.height_at(at.x, at.z), at.z)
	npc.rotation.y = float(def.yaw)
	npc.set_player(player)
	npc.player_near.connect(_on_near)
	npc.player_left.connect(_on_left)
	_npcs[id] = npc
	# Тверді: житель не пропускає героя крізь себе.
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0, 0.9, 0)
	body.add_child(shape)
	npc.add_child(body)

func _spawn_portal(at: Vector3, chunk: Node3D) -> void:
	_portal = HavenPortal.new()
	_portal.with_fires = false
	chunk.add_child(_portal)
	_portal.global_position = at
	_portal.set_player(player)
	_portal.player_near.connect(func() -> void:
		AudioManager.play(&"portal")
		_on_near(_portal))
	_portal.player_left.connect(func() -> void: _on_left(_portal))

func _spawn_boon(id: String, at: Vector3, chunk: Node3D) -> void:
	var spot := HavenSpot.new()
	spot.id = id
	spot.kind = "boon"
	spot.radius = 2.8 if id == "meal" else 2.4
	chunk.add_child(spot)
	spot.global_position = at
	_add_spot(spot)
	_refresh_spot(spot)

func _spawn_stash(at: Vector3, chunk: Node3D) -> void:
	var spot := HavenSpot.new()
	spot.id = "home"
	spot.kind = "stash"
	spot.label = "Скриня вдома"
	spot.radius = 2.2
	chunk.add_child(spot)
	spot.global_position = at
	spot.rotation.y = PI * 0.5
	var chest: Node3D = (load(CHEST_MODEL) as PackedScene).instantiate()
	chest.scale = Vector3.ONE * 1.4
	spot.add_child(chest)
	_add_spot(spot)

## Робоче місце в залі (верстак у кузні, коло тренувань у казармі).
func _spawn_station(item: Dictionary, chunk: Node3D) -> void:
	var spot := HavenSpot.new()
	spot.id = String(item.id)
	spot.kind = "station"
	spot.label = String(item.label)
	spot.radius = 1.9
	spot.set_meta(&"action", String(item.action))
	chunk.add_child(spot)
	spot.global_position = item.pos
	_add_spot(spot)

## Дахи залів: поки герой усередині — сховані.
func _update_covers() -> void:
	var at := Vector2(player.global_position.x, player.global_position.z)
	for cover in _covers:
		if is_instance_valid(cover):
			cover.visible = not (cover.get_meta(&"cover_rect") as Rect2).has_point(at)

func _add_spot(spot: HavenSpot) -> void:
	spot.set_player(player)
	spot.player_near.connect(_on_near)
	spot.player_left.connect(_on_left)
	_spots.append(spot)

func _refresh_spot(spot: HavenSpot) -> void:
	if spot.kind != "boon":
		return
	spot.enabled = Boons.is_unlocked(spot.id)
	spot.label = "%s (%s)" % [Loc.t(Boons.BOONS[spot.id].verb), Boons.cost_text(spot.id)]

func _refresh_spots() -> void:
	for spot in _spots:
		if is_instance_valid(spot):
			_refresh_spot(spot)
	_refresh_action()

# --- вогні, бризки, світляки: з міток шматка ---

func _start_fx(chunk: Node3D) -> void:
	var group := chunk.get_node_or_null("Fx")
	if group == null:
		return
	for marker: Node3D in group.get_children():
		match String(marker.get_meta(&"fx", "")):
			"fire":
				marker.add_child(_make_fire(false))
			"fire_big":
				marker.add_child(_make_fire(true))
			"spray":
				marker.add_child(_make_spray())
			"glow_green":
				marker.add_child(_make_glow(Color(0.4, 1.0, 0.55)))

func _make_fire(big: bool) -> CPUParticles3D:
	var fire := Fx.make_particles("flame_05", Color(1.0, 0.52, 0.18), PerfSettings.scaled_count(24 if big else 16),
		0.7 if big else 0.55, 1.2 if big else 0.8, true, true)
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = 0.3 if big else 0.16
	fire.direction = Vector3.UP
	fire.spread = 10.0
	fire.initial_velocity_min = 0.5
	fire.initial_velocity_max = 1.3 if big else 1.1
	fire.gravity = Vector3(0, 1.3, 0)
	return fire

func _make_glow(color: Color) -> Node3D:
	var glow := Fx.make_sprite("circle_05", Color(color, 0.5), false, true)
	glow.scale = Vector3.ONE * 1.1
	return glow

## Бризки фонтана: краплі злітають із маківки й падають у чаші.
func _make_spray() -> CPUParticles3D:
	var drops := CPUParticles3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.05
	mesh.height = 0.1
	mesh.radial_segments = 6
	mesh.rings = 3
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.75, 0.92, 1.0, 0.85)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = material
	drops.mesh = mesh
	drops.amount = PerfSettings.scaled_count(40)
	drops.lifetime = 1.1
	drops.direction = Vector3.UP
	drops.spread = 70.0
	drops.initial_velocity_min = 1.6
	drops.initial_velocity_max = 2.4
	drops.gravity = Vector3(0, -6.0, 0)
	drops.scale_amount_min = 0.6
	drops.scale_amount_max = 1.2
	return drops

# --- інтерфейс ---

func _build_hud() -> void:
	# Керування як в Albion: тап по землі — іти туди, по ворогу — бити, по жителю — говорити (ClickMove).
	# Джойстик лишився в куті екрана для тих, хто звик; камера стоїть нерухомо (північ угорі).
	var joystick: Control = JOYSTICK_SCENE.instantiate()
	joystick.set("zone_only", true)
	hud.add_child(joystick)
	joystick.direction_changed.connect(_on_joystick_moved)
	_click_move = ClickMove.new()
	_click_move.name = "ClickMove"
	add_child(_click_move)
	_click_move.setup(player, camera_rig.camera, joystick, {
		"is_safe": is_safe, "is_blocked": _click_blocked, "near_check": _click_near,
		"interact": interact_with, "blockers": _click_blockers,
	})

	# Рамка героя ліворуч угорі, як в Albion. Квести — лише в журналі (кнопка з сувоєм).
	_boss_bar = BossBar.new()
	hud.add_child(_boss_bar)

	_frame = UnitFrame.new()
	_frame.position = Vector2(10, 8)
	hud.add_child(_frame)
	_frame.set_title(String(GameState.character.get("name", "Мандрівник")))
	_frame.portrait_pressed.connect(func() -> void: open_screen(INVENTORY_SCENE))
	_frame.refresh_portrait()
	_connect_frame()
	var wallet := HBoxContainer.new()
	wallet.position = Vector2(14, 82)
	wallet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wallet.add_theme_constant_override("separation", 10)
	hud.add_child(wallet)
	_gold_badge = CurrencyBadge.new(&"gold", 13, false)
	wallet.add_child(_gold_badge)
	_gems_badge = CurrencyBadge.new(&"gem", 13, false)
	wallet.add_child(_gems_badge)
	# Що взято в похід — дрібно під гаманцем, лише коли є.
	_bag = Label.new()
	UiTheme.hud_text(_bag, 12, Color(0.85, 0.95, 0.8))
	_bag.position = Vector2(14, 106)
	_bag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_bag)
	_gold_badge.set_amount(GameState.gold)
	_gems_badge.set_amount(GameState.gems)

	# Підказка навчання — угорі посередині.
	_hint_panel = PanelContainer.new()
	_hint_panel.add_theme_stylebox_override("panel", UiTheme.hud_box())
	_hint_panel.anchor_left = 0.5
	_hint_panel.anchor_right = 0.5
	_hint_panel.offset_top = 14.0
	_hint_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_hint_panel)
	_hint = Label.new()
	UiTheme.hud_text(_hint, 19, UiTheme.GOLD)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_panel.add_child(_hint)

	# Назва району — великим написом під підказкою, коли герой туди заходить.
	var banner := VBoxContainer.new()
	banner.anchor_left = 0.5
	banner.anchor_right = 0.5
	banner.anchor_top = 0.14
	banner.offset_left = -320.0
	banner.offset_right = 320.0
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(banner)
	_zone_title = Label.new()
	UiTheme.hud_text(_zone_title, 34, UiTheme.GOLD)
	_zone_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zone_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_zone_title.add_theme_constant_override("outline_size", 10)
	_zone_title.modulate.a = 0.0
	banner.add_child(_zone_title)
	_zone_sub = Label.new()
	UiTheme.hud_text(_zone_sub, 19, UiTheme.TEXT)
	_zone_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zone_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_zone_sub.add_theme_constant_override("outline_size", 7)
	_zone_sub.modulate.a = 0.0
	banner.add_child(_zone_sub)

	# Короткі повідомлення: "+1 Дерево", "Завдання виконано".
	_toast = Label.new()
	UiTheme.hud_text(_toast, 24, UiTheme.TEXT)
	_toast.anchor_left = 0.5
	_toast.anchor_right = 0.5
	_toast.anchor_top = 0.3
	_toast.anchor_bottom = 0.3
	_toast.offset_left = -300
	_toast.offset_right = 300
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_toast.add_theme_constant_override("outline_size", 8)
	_toast.modulate.a = 0.0
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_toast)

	var menu := Button.new()
	menu.anchor_left = 1.0
	menu.anchor_right = 1.0
	menu.offset_left = -16.0 - MENU_BUTTON_WIDTH
	menu.offset_right = -16.0
	menu.offset_top = 16.0
	menu.offset_bottom = 64.0
	UiTheme.art_button(menu, MENU_BUTTON_ART, 54, 23, "", 14)
	menu.pressed.connect(_on_menu_pressed)

	# Спорядження — кругла кнопка під меню.
	var gear := Button.new()
	gear.anchor_left = 1.0
	gear.anchor_right = 1.0
	gear.offset_left = -84.0
	gear.offset_right = -16.0
	gear.offset_top = 74.0
	gear.offset_bottom = 142.0
	gear.flat = true
	gear.focus_mode = Control.FOCUS_NONE
	gear.icon = ArtSlots.kit_icon("menu_heroes")
	gear.expand_icon = true
	for state: String in ["normal", "hover", "pressed"]:
		var box := StyleBoxTexture.new()
		box.texture = load(UiTheme.KIT_DIR + "btn_round.png")
		box.content_margin_left = 14
		box.content_margin_right = 14
		box.content_margin_top = 14
		box.content_margin_bottom = 14
		gear.add_theme_stylebox_override(state, box)
	gear.tooltip_text = "Спорядження"
	gear.pressed.connect(func() -> void: open_screen(INVENTORY_SCENE))
	hud.add_child(gear)
	_gear_button = gear
	# Журнал завдань — така ж кругла кнопка нижче.
	var journal := Button.new()
	journal.anchor_left = 1.0
	journal.anchor_right = 1.0
	journal.offset_left = -84.0
	journal.offset_right = -16.0
	journal.offset_top = 150.0
	journal.offset_bottom = 218.0
	journal.flat = true
	journal.focus_mode = Control.FOCUS_NONE
	journal.icon = ArtSlots.kit_icon("menu_quests")
	journal.expand_icon = true
	for state: String in ["normal", "hover", "pressed"]:
		var box := StyleBoxTexture.new()
		box.texture = load(UiTheme.KIT_DIR + "btn_round.png")
		box.content_margin_left = 14
		box.content_margin_right = 14
		box.content_margin_top = 14
		box.content_margin_bottom = 14
		journal.add_theme_stylebox_override(state, box)
	journal.tooltip_text = "Журнал завдань (J)"
	journal.pressed.connect(_open_journal)
	hud.add_child(journal)
	_journal_button = journal
	hud.add_child(menu)
	# Карта — така ж кругла кнопка під журналом.
	var map_button := Button.new()
	map_button.anchor_left = 1.0
	map_button.anchor_right = 1.0
	map_button.offset_left = -84.0
	map_button.offset_right = -16.0
	map_button.offset_top = 226.0
	map_button.offset_bottom = 294.0
	map_button.flat = true
	map_button.focus_mode = Control.FOCUS_NONE
	map_button.icon = ArtSlots.kit_icon("menu_map")
	map_button.expand_icon = true
	for state: String in ["normal", "hover", "pressed"]:
		var box := StyleBoxTexture.new()
		box.texture = load(UiTheme.KIT_DIR + "btn_round.png")
		box.content_margin_left = 14
		box.content_margin_right = 14
		box.content_margin_top = 14
		box.content_margin_bottom = 14
		map_button.add_theme_stylebox_override(state, box)
	map_button.tooltip_text = "Карта світу (M)"
	map_button.pressed.connect(_open_map)
	hud.add_child(map_button)
	# Налаштування — ліворуч від кнопки спорядження, біля мінікарти.
	var settings := SettingsDialog.gear_button(68.0)
	settings.anchor_left = 1.0
	settings.anchor_right = 1.0
	settings.offset_left = -160.0
	settings.offset_right = -92.0
	settings.offset_top = 74.0
	settings.offset_bottom = 142.0
	settings.pressed.connect(func() -> void: SettingsDialog.open(hud))
	hud.add_child(settings)
	# Мінікарта в куті: північ угорі, золоті «!» над жителями із завданнями.
	_mini_map = MiniMap.new()
	_mini_map.anchor_left = 1.0
	_mini_map.anchor_right = 1.0
	_mini_map.offset_left = -344.0
	_mini_map.offset_right = -168.0
	_mini_map.offset_top = 14.0
	_mini_map.offset_bottom = 190.0
	hud.add_child(_mini_map)
	_mini_map.setup(player)
	_mini_map.pressed.connect(_open_map)

	# Бойові кнопки — лише за межами безпечної зони.
	_combat_buttons = COMBAT_BUTTONS_SCRIPT.new()
	hud.add_child(_combat_buttons)
	_combat_buttons.setup(player)
	_combat_buttons.visible = false

	# Кнопка дії (говорити, відкрити, у данж) — унизу посередині.
	_action_button = Button.new()
	_action_button.anchor_left = 0.5
	_action_button.anchor_right = 0.5
	_action_button.anchor_top = 1.0
	_action_button.anchor_bottom = 1.0
	_action_button.offset_left = -150.0
	_action_button.offset_right = 150.0
	_action_button.offset_top = -100.0
	_action_button.offset_bottom = -30.0
	_action_button.add_theme_font_size_override("font_size", 24)
	UiTheme.art_primary(_action_button)
	_action_button.visible = false
	_action_button.pressed.connect(_on_action_pressed)
	hud.add_child(_action_button)

	_dialog = NpcDialog.new()
	_dialog.visible = false
	_dialog.choice_made.connect(_on_dialog_choice)
	hud.add_child(_dialog)

## Здоров'я, мана й витривалість героя — у рамку.
func _connect_frame() -> void:
	player.health_changed.connect(_frame.set_health)
	_frame.set_health(player.current_hp, player.max_hp)
	player.mana_changed.connect(_frame.set_mana)
	_frame.set_mana(player.mana, player.max_mana)
	_frame.set_stamina(player.stamina, player.MAX_STAMINA)
	player.stamina_changed.connect(func(current: float, maximum: float) -> void:
		if current < 0.0:
			_frame.flash_stamina()
			return
		_frame.set_stamina(current, maximum))

func _show_toast(text: String, color: Color = UiTheme.TEXT) -> void:
	_toast.text = text
	_toast.add_theme_color_override("font_color", color)
	var tween := _toast.create_tween()
	_toast.modulate.a = 1.0
	tween.tween_property(_toast, "modulate:a", 0.0, 0.6).set_delay(1.4)

## Назва району: з'являється й повільно тане.
func _show_zone(title: String, sub: String) -> void:
	_zone_title.text = title
	_zone_sub.text = sub
	if _zone_tween != null and _zone_tween.is_valid():
		_zone_tween.kill()
	_zone_title.modulate.a = 0.0
	_zone_sub.modulate.a = 0.0
	_zone_tween = create_tween().set_parallel()
	_zone_tween.tween_property(_zone_title, "modulate:a", 1.0, 0.4)
	_zone_tween.tween_property(_zone_sub, "modulate:a", 1.0, 0.4).set_delay(0.15)
	_zone_tween.tween_property(_zone_title, "modulate:a", 0.0, 0.9).set_delay(3.0)
	_zone_tween.tween_property(_zone_sub, "modulate:a", 0.0, 0.9).set_delay(3.0)

## Взяті завдання: те, за яким стежимо, — першим (стрілка й підказка ведуть до нього).
func _ordered_actives() -> Array:
	var tracked := String(GameState.haven.get("tracked_quest", ""))
	var result: Array = []
	for quest: Dictionary in QuestBook.active_quests():
		if String(quest.id) == tracked:
			result.push_front(quest)
		else:
			result.append(quest)
	return result

## «до Старійшини Боримира» — для написів про те, куди повернутись.
func _role_to(id: StringName) -> String:
	var role: Dictionary = HavenNpc.ROLES.get(id, {})
	return Loc.t(String(role.get("to", "до жителя")))

## Де зараз стоїть житель (для супроводу): точка або INF, якщо його немає поруч.
func _npc_position(id: StringName) -> Vector3:
	var npc: Object = _npcs.get(id)
	if npc != null and is_instance_valid(npc):
		return (npc as Node3D).global_position
	return Vector3.INF

## Хід завдання — коротким написом угорі («Лисяче хутро: 2/5»).
func _open_journal() -> void:
	if _journal != null and is_instance_valid(_journal):
		return
	if has_screen() or (_select != null and is_instance_valid(_select)):
		return
	player.set_move_input(Vector2.ZERO)
	_dialog.visible = false
	_journal = QuestJournal.new()
	_journal.tracked = String(GameState.haven.get("tracked_quest", ""))
	_journal.where_of = _where_text
	hud.add_child(_journal)
	_journal.track_changed.connect(_on_track_changed)
	_journal.closed.connect(_on_journal_closed)
	_journal.refresh()
	_action_button.visible = false

func _on_journal_closed() -> void:
	_journal = null
	_refresh_action()

func _open_map() -> void:
	if (_map_view != null and is_instance_valid(_map_view)) or (_journal != null and is_instance_valid(_journal)):
		return
	if has_screen() or (_select != null and is_instance_valid(_select)):
		return
	player.set_move_input(Vector2.ZERO)
	_dialog.visible = false
	_map_view = WorldMapView.new()
	_map_view.setup(player, String(WorldZones.zone_at(player.global_position).name))
	hud.add_child(_map_view)
	_map_view.closed.connect(_on_map_closed)
	_action_button.visible = false

func _on_map_closed() -> void:
	_map_view = null
	_refresh_action()

func _on_track_changed(id: String) -> void:
	GameState.haven["tracked_quest"] = id
	_guide_wait = 0.0
	if id != "":
		_show_toast(Loc.t("Веду: %s") % Loc.t(QuestBook.get_quest(id).title), UiTheme.GOLD)

func _on_quest_message(text: String, completed: bool) -> void:
	_show_toast(("✔ " if completed else "") + text, Color(0.75, 1.0, 0.7) if completed else Color(1.0, 0.93, 0.7))

## Рамка: рівень, досвід, вільні очки талантів; під гаманцем — що взято в похід.
func _refresh_bag() -> void:
	if _bag == null:
		return
	if not GameState.character.is_empty():
		_frame.set_level(GameState.hero_level)
		_frame.set_experience(GameState.hero_xp, GameState.xp_for(GameState.hero_level))
		_frame.set_badge(TalentTree.points_free())
	var ready := Boons.summary()
	_bag.text = "" if ready == "" else Loc.t("У похід: ") + ready

## Найближчий бос (чи іменний ворог завдання), що б'ється з героєм.
const BOSS_BAR_RANGE := 40.0

func _update_boss_bar() -> void:
	var nearest: Enemy3D = null
	var best := BOSS_BAR_RANGE
	for node in get_tree().get_nodes_in_group(&"big_bar"):
		var enemy := node as Enemy3D
		if enemy == null or not enemy.is_alive() or not enemy.is_aggro():
			continue
		var away := enemy.global_position.distance_to(player.global_position)
		if away < best:
			best = away
			nearest = enemy
	_boss_bar.watch(nearest)

# --- музика ---

## Бос поруч — музика бою, у Прихистку — міська, за межею — лісова.
func _update_music() -> void:
	if _spawner != null and _spawner.boss_fighting():
		AudioManager.play_music(&"boss")
	else:
		AudioManager.play_music(&"town" if _safe else &"forest")
	AudioManager.set_ambient(_ambient_here())

# --- райони, безпека ---

func _update_zone(first: bool = false) -> void:
	var at := player.global_position
	var zone := WorldZones.zone_at(at)
	var safe := WorldZones.is_safe(at)
	if first or safe != _safe:
		_set_safe(safe, not first)
	if String(zone.id) != _zone_id:
		_zone_id = String(zone.id)
		var sub := Loc.t("тут безпечно: бої заборонені") if zone.id == "town" else Loc.t("рівень ворогів %d–%d") % [int(zone.lv0), int(zone.lv1)]
		_show_zone(String(zone.name), sub)
		if not first:
			AudioManager.play(&"ui_open", -1.0, -3.0)
		if _mini_map != null:
			_mini_map.set_zone_name(String(zone.name))
		_prepare_models(at)

## Моделі ворогів району (та сусідніх) — наперед, фоном.
func _prepare_models(at: Vector3) -> void:
	if _spawner == null:
		return
	for zone: Dictionary in WorldLayoutData.DATA.zones:
		var away := Vector2(at.x - float(zone.x), at.z - float(zone.z)).length()
		if away < float(zone.r) + 50.0:
			_spawner.prepare(String(zone.id))

## Підсумок здобичі: золото й досвід за кілька вбивств — одним рядком.
func _flush_ticker() -> void:
	if _ticker_gold <= 0 and _ticker_xp <= 0:
		return
	var parts := PackedStringArray()
	if _ticker_gold > 0:
		parts.append(Loc.t("+%d золота") % _ticker_gold)
	if _ticker_xp > 0:
		parts.append(Loc.t("+%d досвіду") % _ticker_xp)
	_show_toast("  ".join(parts), Color(0.9, 0.95, 0.7))
	_ticker_gold = 0
	_ticker_xp = 0
	_refresh_bag()

func _on_enemy_killed(mob_id: String, _level: int, at: Vector3, _elite: bool) -> void:
	QuestBook.report_kill(mob_id, at)

func _on_gold_collected(amount: int) -> void:
	_ticker_gold += amount
	_ticker_wait = maxf(_ticker_wait, 0.8)
	_gold_badge.set_amount(GameState.gold)

func _on_hero_gained(xp: int, levels: int) -> void:
	_ticker_xp += xp
	_ticker_wait = 1.1
	if levels > 0:
		_level_up_fanfare()

func _set_safe(safe: bool, announce: bool) -> void:
	_safe = safe
	player.combat_input_enabled = not safe
	if _combat_buttons != null:
		_combat_buttons.visible = not safe
	if safe:
		player.set_attack_held(false)
	if _spawner != null:
		_spawner.set_player_safe(safe)
	if announce:
		_show_toast("Прихисток: тут безпечно" if safe else "Ти за межею міста — бережись!", UiTheme.GOLD if safe else Color(1.0, 0.7, 0.55))

func is_safe() -> bool:
	return _safe

func _on_touch_attack(held: bool) -> void:
	if not _safe:
		player.set_attack_held(held)

# --- кадр ---

func _process(delta: float) -> void:
	SeeThrough.update(camera_rig.camera, player)
	_update_covers()
	_update_boss_bar()
	_tick_directions(delta)
	_auction_wait -= delta
	if _auction_wait <= 0.0:
		_auction_wait = AUCTION_CHECK
		var sold := AuctionService.tick()
		if not sold.is_empty():
			_show_toast(Loc.t("Аукціон: купили %s — забери золото в Твердислава") % ", ".join(sold), UiTheme.GOLD)
	_guide_wait -= delta
	if _guide_wait <= 0.0:
		_guide_wait = GUIDE_REFRESH
		_refresh_guide()
		_update_music()
	_update_guide()
	if _ticker_wait > 0.0:
		_ticker_wait -= delta
		if _ticker_wait <= 0.0:
			_flush_ticker()
	_zone_wait -= delta
	if _zone_wait <= 0.0:
		_zone_wait = ZONE_REFRESH
		_update_zone()
		_guard_player()
	_save_wait -= delta
	if _save_wait <= 0.0:
		_save_wait = SAVE_POSITION_EVERY
		_remember_position()

## Герой не вибігає за світ, не випереджає завантаження шматків і не провалюється крізь землю.
func _guard_player() -> void:
	var at := player.global_position
	var clamped := Vector3(clampf(at.x, -WORLD_LIMIT, WORLD_LIMIT), at.y, clampf(at.z, -WORLD_LIMIT, WORLD_LIMIT))
	if clamped != at:
		player.global_position = clamped
		player.velocity.x = 0.0
		player.velocity.z = 0.0
	var ready := streamer.is_ground_ready(player.global_position, 8.0)
	if ready == _held:
		_held = not ready
		player.process_mode = Node.PROCESS_MODE_DISABLED if _held else Node.PROCESS_MODE_INHERIT
	var ground := streamer.height_at(at.x, at.z)
	if ready and at.y < ground - 6.0:
		player.global_position = Vector3(at.x, ground + 1.0, at.z)
		player.velocity = Vector3.ZERO

# --- поруч / кнопка дії ---

func _on_near(thing: Object) -> void:
	if not _nearby.has(thing):
		_nearby.append(thing)
	_refresh_action()

func _on_left(thing: Object) -> void:
	_nearby.erase(thing)
	_refresh_action()

func _closest() -> Object:
	var best: Object = null
	var best_d := INF
	for thing in _nearby:
		if not is_instance_valid(thing):
			continue
		var d := (thing as Node3D).global_position.distance_to(player.global_position)
		if d < best_d:
			best_d = d
			best = thing
	return best

func _refresh_action() -> void:
	var thing := _closest()
	if thing == null or _dialog.visible:
		_action_button.visible = false
		return
	if thing is HavenNpc:
		_action_button.text = "Говорити"
	elif thing is HavenSpot:
		_action_button.text = (thing as HavenSpot).label
	else:
		_action_button.text = "У данж"
	_action_button.visible = true

func _on_action_pressed() -> void:
	interact_with(_closest())

## Скористатися жителем чи місцем: кнопка дії або тап по ньому (рух по кліку).
func interact_with(thing: Object) -> void:
	if thing is HavenNpc:
		_talk(thing as HavenNpc)
	elif thing is HavenSpot:
		_use_spot(thing as HavenSpot)
	elif thing == _portal and _portal != null:
		_open_dungeon_select()

# --- рух по кліку: що знає про світ ---

## Вікна поверх світу (розмова, журнал, карта, вибір данжу) беруть дотики собі.
func _click_blocked() -> bool:
	if _select != null and is_instance_valid(_select):
		return true
	if _journal != null and is_instance_valid(_journal):
		return true
	if _map_view != null and is_instance_valid(_map_view):
		return true
	return (_dialog != null and _dialog.visible) or get_tree().paused

func _click_near(thing: Object) -> bool:
	return _nearby.has(thing)

## Жителі стоять твердо: шлях їх обходить (крім того, до кого йдемо).
func _click_blockers(except: Node) -> PackedVector2Array:
	var points := PackedVector2Array()
	for id: StringName in _npcs:
		var npc: HavenNpc = _npcs[id]
		if is_instance_valid(npc) and npc != except:
			points.append(Vector2(npc.global_position.x, npc.global_position.z))
	if _story != null:
		points.append_array(_story.blockers())
	return points

func _use_spot(spot: HavenSpot) -> void:
	if spot.kind == "quest":
		_quest_world.interact(spot)
		return
	if spot.kind == "story":
		_story.interact(spot)
		return
	if spot.kind == "stash":
		AudioManager.play(&"chest_open", -1.0, -4.0)
		GameState.set_meta(&"inventory_stash", true)
		open_screen(INVENTORY_SCENE)
		return
	if spot.kind == "station":
		var path: String = ACTION_SCENES.get(_resolve_action(String(spot.get_meta(&"action", ""))), "")
		if path != "":
			GameState.open_from_town(path, player.global_position)
		return
	var boon: Dictionary = Boons.BOONS[spot.id]
	var problem := Boons.problem(spot.id)
	if problem != "":
		_show_toast(problem, Color(1.0, 0.7, 0.55))
		AudioManager.play(&"ui_error")
		return
	Boons.craft(spot.id)
	player.play_work(spot.global_position)
	var work := {"meal": &"sizzle", "sharp": &"anvil", "potion": &"potion_open"}
	AudioManager.play(work.get(spot.id, &"pickup"), -1.0, 4.0)
	var color := {"meal": Color(1.0, 0.6, 0.25), "sharp": Color(0.8, 0.9, 1.0), "potion": Color(0.45, 1.0, 0.5)}[spot.id] as Color
	Fx.wave(self, spot.global_position + Vector3.UP * 0.1, 1.8, color, 0.5)
	Fx.puff(self, spot.global_position + Vector3.UP * 0.8, color, 0.7, 0.2)
	_show_toast(String(boon.done), UiTheme.GOLD)
	_refresh_bag()

# --- розмова ---

func _talk(npc: HavenNpc) -> void:
	_talking = npc
	AudioManager.play(&"dialog")
	if _story != null and _story.talk(npc):
		return
	QuestBook.report("talk", 1, npc.id)
	if not _directions.is_empty() and _directions.id == npc.id:
		_stop_directions()
	if bool(npc.info.get("directions", false)):
		_show_directions(npc, String(npc.info.line))
		return
	var choices: Array = []
	var text: String = npc.info.line
	var rewards: Dictionary = {}
	var about: Dictionary = {}   # назва й цілі завдання для вікна розмови
	var ready := QuestBook.ready_for(npc.id)
	var offers := QuestBook.available_all(npc.id)
	var pending := QuestBook.pending_for(npc.id)
	if not ready.is_empty():
		text = String(ready.done_text)
		about = {"title": String(ready.title), "note": StoryChapters.chapter_title(ready) if ready.get("story", false) else "виконано"}
		rewards = QuestBook.reward_entries(ready)
		choices.append(["claim:" + String(ready.id), "Забрати нагороду", true])
	elif not offers.is_empty():
		_offer_index = _offer_index % offers.size()
		var offer: Dictionary = offers[_offer_index]
		text = String(offer.text)
		about = {"title": String(offer.title), "note": Loc.t("рівень %d") % int(offer.get("lv", 1)), "goals": _goals_of(offer, false)}
		if offer.get("story", false):
			about.note = StoryChapters.chapter_title(offer)
		rewards = QuestBook.reward_entries(offer)
		if QuestBook.active_count() < QuestBook.MAX_ACTIVE or offer.get("story", false):
			choices.append(["accept:" + String(offer.id), "Взяти завдання", true])
		else:
			text = Loc.t(text) + "\n\n" + Loc.t("(У журналі забагато завдань — заверши якесь із них.)")
		if offers.size() > 1:
			choices.append(["next", Loc.t("Інше (%d)") % (offers.size() - 1), false])
	elif not pending.is_empty():
		var current: Dictionary = pending[0]
		text = String(current.get("wait", npc.info.line))
		about = {"title": String(current.title), "note": "у процесі", "goals": _goals_of(current, true)}
	var action := _npc_action(npc)
	if action != "":
		choices.append(["open", String(_npc_button(npc)), choices.is_empty()])
	if String(npc.info.get("action2", "")) != "":
		choices.append(["open2", String(npc.info.button2), false])
	if bool(npc.info.get("asks_way", false)):
		choices.append(["where", "Де торгівці?", choices.is_empty()])
	choices.append(["bye", "До побачення", false])
	_dialog.show_line(String(npc.info.name), text, choices, _face_of(npc), about)
	if not rewards.is_empty():
		_dialog.show_rewards(rewards)
	_action_button.visible = false

## Цілі завдання для вікна розмови: [[напис, зроблено (-1 — ще не взяте), треба], ...].
func _goals_of(quest: Dictionary, taken: bool) -> Array:
	var out: Array = []
	var objectives: Array = quest.get("objectives", [])
	for i in objectives.size():
		var have := QuestBook.objective_progress(String(quest.id), i) if taken else -1
		out.append([String(objectives[i].label), have, int(objectives[i].count)])
	return out

func _on_dialog_choice(choice: String) -> void:
	var npc := _talking
	if choice.begins_with("accept:"):
		var id := choice.get_slice(":", 1)
		if QuestBook.accept(id):
			AudioManager.play(&"quest_accept")
			_stop_directions()
			# Стрілка одразу веде до щойно взятого завдання.
			GameState.haven["tracked_quest"] = id
			_guide_wait = 0.0
			_show_toast(Loc.t("Нове завдання: %s — іди за золотою стрілкою") % Loc.t(QuestBook.get_quest(id).title), UiTheme.GOLD)
		# Одразу — решта пропозицій цього ж жителя, якщо є.
		if npc != null and is_instance_valid(npc) and not QuestBook.available_all(npc.id).is_empty():
			_talk(npc)
			return
		_dialog.visible = false
	elif choice == "where" and npc != null and is_instance_valid(npc):
		_show_directions(npc, "Кого шукаєш? Покажу дорогу.")
		return
	elif choice.begins_with("go:"):
		_dialog.visible = false
		_lead_to(choice.get_slice(":", 1))
	elif choice == "next":
		_offer_index += 1
		if npc != null and is_instance_valid(npc):
			_talk(npc)
			return
	elif choice.begins_with("claim:"):
		var id := choice.get_slice(":", 1)
		var quest := QuestBook.get_quest(id)
		if quest.has("choose") and _dialog.picked < 0:
			_show_toast("Обери одну з речей — торкнись її іконки", Color(1.0, 0.85, 0.5))
			return
		var reward := QuestBook.complete(id, _dialog.picked)
		if reward.is_empty():
			return
		AudioManager.play(&"quest_complete")
		AudioManager.play_later(0.5, &"gold")
		_gold_badge.set_amount(GameState.gold)
		_gems_badge.set_amount(GameState.gems)
		var boon := String(reward.get("boon", ""))
		var items: Array = reward.get("items", [])
		if not items.is_empty():
			_pulse_gear_button()
		if int(reward.get("levels", 0)) > 0:
			_level_up_fanfare()
		if boon != "":
			_show_toast(Loc.t("Відкрито: %s — %s") % [Loc.t(Boons.BOONS[boon].title), Loc.t(Boons.BOONS[boon].effect)], UiTheme.GOLD)
		elif not items.is_empty():
			_show_toast(Loc.t("Отримано: %s") % ", ".join(PackedStringArray(items)), UiTheme.GOLD)
		else:
			_show_toast(Loc.t("Завдання виконано! %s") % QuestBook.reward_text(quest), UiTheme.GOLD)
		# Розділ сюжету: спогад (а в кінці акту — і сцена на площі).
		if reward.has("memory") and _story != null:
			_story.after_claim(quest)
			return
		# Одразу — наступне завдання цього ж жителя, якщо є.
		if npc != null and is_instance_valid(npc):
			_talk(npc)
			return
	elif (choice == "open" or choice == "open2") and npc != null and is_instance_valid(npc):
		var wanted := _npc_action(npc) if choice == "open" else _resolve_action(String(npc.info.get("action2", "")))
		var path: String = ACTION_SCENES.get(wanted, "")
		if path != "":
			GameState.open_from_town(path, player.global_position)
			return
	else:
		_dialog.visible = false
	_refresh_action()

## Власний персонаж: Наставниця веде до спорядження, а стара Збройня (зброя старих
## героїв) — прихована, поки не з'явиться нова крамниця зброї.
func _npc_action(npc: HavenNpc) -> String:
	return _resolve_action(String(npc.info.action))

func _resolve_action(action: String) -> String:
	if not GameState.character.is_empty():
		if action == "heroes":
			return "kits"
		if action == "weapons":
			return "forge"
	return action

func _npc_button(npc: HavenNpc) -> String:
	if _npc_action(npc) == "kits":
		return "Спорядження класів"
	if _npc_action(npc) == "forge":
		return "Кузня"
	return String(npc.info.button)

func _on_quests_changed() -> void:
	_guide_wait = 0.0
	_refresh_npc_presence()
	for npc in _npcs.values():
		if is_instance_valid(npc):
			(npc as HavenNpc).refresh_mark()
	_refresh_spots()
	_refresh_bag()
	_gold_badge.set_amount(GameState.gold)
	_gems_badge.set_amount(GameState.gems)

## Хто з жителів має стояти у світі за станом завдань: зайвих прибрати, потрібних поставити.
func _refresh_npc_presence() -> void:
	for id: StringName in _npc_defs:
		var npc: Object = _npcs.get(id)
		var here := npc != null and is_instance_valid(npc)
		var should := WorldNpcs.present(id)
		if here and not should:
			_on_left(npc)
			(npc as Node).queue_free()
			_npcs.erase(id)
		elif should and not here:
			var def: Dictionary = _npc_defs[id]
			var chunk: Node3D = _chunk_nodes.get(WorldStreamer.cell_of(def.pos))
			if chunk != null:
				_spawn_npc(id, chunk)

# --- навчання: куди йти ---

func _build_guide() -> void:
	_guide_marker = QuestGlow.gem_sprite(0.8)
	_guide_marker.visible = false
	add_child(_guide_marker)
	# Вказівник під ногами героя — у бік мети.
	_pointer = QuestPointer.new()
	hud.add_child(_pointer)
	hud.move_child(_pointer, 0)
	_pointer.setup(camera_rig.camera, player)
	_trail = GuideTrail.new()
	_trail.name = "GuideTrail"
	add_child(_trail)
	_trail.setup(player, streamer)

# --- вартові показують дорогу ---

## Куди вартовий може провести: куди, напис на кнопці, що він каже.
const DIRECTIONS := [
	["merchant", "Крамниця", "Крамниця — у Торговки Милави"],
	["smith", "Кузня", "Кузня — у Коваля Ратибора"],
	["alchemist", "Зілля", "Зілля варить Зіллярка Чеслава"],
	["auctioneer", "Аукціон", "Аукціон веде Твердислав"],
	["sage", "Таланти", "Таланти — у Мудреця Велимира"],
	["mentor", "Спорядження", "Спорядження — у Наставниці Горислави"],
	["portal", "Портал", "Портал у підземелля — на півночі міста"],
]
const DIRECTIONS_ARRIVE := 3.8     # підійшов — стрілки більше не потрібні
const DIRECTIONS_TIME := 150.0     # забув і пішов своєї — згасають самі

func _show_directions(npc: HavenNpc, text: String) -> void:
	var choices: Array = []
	for way: Array in DIRECTIONS:
		choices.append(["go:" + String(way[0]), String(way[1]), false])
	choices.append(["bye", "До побачення", false])
	_dialog.show_line(String(npc.info.name), text, choices, _face_of(npc))
	_action_button.visible = false

func _place_of(key: String) -> Vector3:
	if key == "portal":
		var p: Array = WorldLayoutData.DATA.portal
		return Vector3(float(p[0]), float(p[1]), float(p[2]))
	var def: Dictionary = _npc_defs.get(StringName(key), {})
	if def.is_empty():
		return Vector3.INF
	var at: Vector3 = def.pos
	return Vector3(at.x, at.y if at.y != 0.0 else streamer.height_at(at.x, at.z), at.z)

## Почати вести: стрілки на землі вздовж вулиць і самоцвіт над місцем.
func _lead_to(key: String) -> void:
	var at := _place_of(key)
	if at == Vector3.INF:
		return
	for way: Array in DIRECTIONS:
		if String(way[0]) == key:
			_show_toast(Loc.t("%s. Іди за золотими стрілками.") % Loc.t(String(way[2])), UiTheme.GOLD)
	_directions = {"id": StringName(key), "pos": at, "left": DIRECTIONS_TIME}
	_trail.lead_to(at)
	_guide_wait = 0.0

func _stop_directions() -> void:
	if _directions.is_empty():
		return
	_directions = {}
	_trail.lead_to(Vector3.INF)
	_guide_wait = 0.0

func _tick_directions(delta: float) -> void:
	if _directions.is_empty():
		return
	_directions.left = float(_directions.left) - delta
	var at: Vector3 = _directions.pos
	var near := Vector2(at.x - player.global_position.x, at.z - player.global_position.z).length() < DIRECTIONS_ARRIVE
	if near or float(_directions.left) <= 0.0:
		_stop_directions()

## Чиє обличчя показати в розмові: своє, а як його немає — тієї моделі, що стоїть.
func _face_of(npc: HavenNpc) -> StringName:
	if NpcDialog.portrait_of(npc.id) != null:
		return npc.id
	return StringName(_npc_defs.get(npc.id, {}).get("look", npc.id))

## Раз на чверть секунди: куди вести, кого позначити, що показати на картах.
func _refresh_guide() -> void:
	_equip_hint = _needs_equip()
	_guide_goal_cache = _guide_goal()
	if _spawner != null:
		_spawner.quest_wanted = _wanted_mobs()
	var live := {}
	for quest: Dictionary in QuestBook.active_quests():
		var goal := _quest_goal(quest)
		if not goal.is_empty():
			var at: Vector3 = goal[0]
			live[String(quest.id)] = Vector2(at.x, at.z)
	MapData.live_goals = live

## Мета стрілки: [точка у світі, підпис, живий ворог або null] або порожньо. Спершу — завдання,
## за яким стежимо; далі те, що можна здати; далі решта; нема жодного — хто має нове.
func _guide_goal() -> Array:
	# Спитав дорогу у вартового — ведемо туди, доки не дійде.
	if not _directions.is_empty():
		return [(_directions.pos as Vector3) + Vector3.UP * 3.4, "", null]
	var actives := _ordered_actives()
	var tracked := String(GameState.haven.get("tracked_quest", ""))
	if not actives.is_empty() and String(actives[0].id) == tracked:
		var wanted := _quest_goal(actives[0])
		if not wanted.is_empty():
			return wanted
	for quest: Dictionary in actives:
		if QuestBook.state_of(String(quest.id)) == "ready":
			var goal := _quest_goal(quest)
			if not goal.is_empty():
				return goal
	for quest: Dictionary in actives:
		var goal := _quest_goal(quest)
		if not goal.is_empty():
			return goal
	# Наступний розділ сюжету важливіший за будь-яку іншу пропозицію.
	for chapter: Dictionary in StoryChapters.QUESTS:
		if QuestBook.is_available(chapter) and WorldNpcs.present(chapter.giver):
			var role: Dictionary = HavenNpc.ROLES.get(chapter.giver, {})
			return _npc_goal(chapter.giver, Loc.t("Сюжет: поговори %s") % Loc.t(String(role.get("with", "з жителем"))))
	# Нічого не взято — до найближчого, хто має завдання.
	var best: Array = []
	var best_d := INF
	for quest: Dictionary in QuestBook.all_quests():
		if not QuestBook.is_available(quest) or not WorldNpcs.present(quest.giver):
			continue
		var def: Dictionary = _npc_defs.get(quest.giver, {})
		if def.is_empty():
			continue
		var p: Vector3 = def.pos
		var d := Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length()
		if d < best_d:
			best_d = d
			var role: Dictionary = HavenNpc.ROLES.get(quest.giver, {})
			best = _npc_goal(quest.giver, Loc.t("Поговори %s — є завдання") % Loc.t(String(role.get("with", "з жителем"))))
	return best

## Куди йти по одному завданню: за ворогами — туди, де вони справді стоять, за речами —
## до найближчої невзятої, інакше — до місця з опису цілі.
func _quest_goal(quest: Dictionary) -> Array:
	var id := String(quest.id)
	if QuestBook.state_of(id) == "ready":
		var turn := QuestBook.turn_of(quest)
		return _npc_goal(turn, Loc.t("Завдання виконано — повернись %s") % _role_to(turn))
	var index := QuestBook.current_objective(quest)
	if index < 0:
		return []
	var objective: Dictionary = quest.objectives[index]
	var label := String(objective.label)
	var kind := String(objective.kind)
	if quest.get("story", false) and _story != null:
		var wanted := _story.goal(quest, objective)
		if not wanted.is_empty():
			return wanted
	if kind == "escort" and _quest_world != null:
		var goal_at: Vector3 = _quest_world.escort_goal()
		if goal_at != Vector3.INF:
			return [goal_at + Vector3.UP * 3.0, label, null]
	if kind == "talk":
		return _npc_goal(StringName(objective.target), label)
	# переможи, здобудь, збери: ведемо лише в околицю — далі гравець шукає сам (коло на карті)
	var area := MapData.search_area(quest, index)
	if not area.is_empty():
		var c: Vector2 = area.pos
		return [Vector3(c.x, streamer.height_at(c.x, c.y) + 3.0, c.y), label, null, float(area.radius)]
	if objective.has("at") and not bool(objective.get("dungeon", false)):
		var at: Vector2 = objective.at
		return [Vector3(at.x, streamer.height_at(at.x, at.y) + 3.0, at.y), label, null]
	if _portal != null and kind in ["clear", "kill", "potion", "boss", "loot", "find"]:
		return [_portal.global_position + Vector3.UP * 5.5, label, null]
	return []

func _npc_goal(id: StringName, text: String) -> Array:
	var def: Dictionary = _npc_defs.get(id, {})
	if def.is_empty():
		return []
	var at: Vector3 = def.pos
	return [Vector3(at.x, (at.y if at.y != 0.0 else streamer.height_at(at.x, at.z)) + 3.4, at.z), text, null]

## Є що вдягти в порожній слот (новий герой починає голим).
func _needs_equip() -> bool:
	for item: Dictionary in GameState.inventory:
		if ItemDb.can_equip(item) and not GameState.equipment.has(ItemDb.target_slot(item)):
			return true
	return false

## Кого треба перемагати за взятими завданнями — над ними світиться значок.
func _wanted_mobs() -> Array:
	var wanted: Array = []
	for quest: Dictionary in QuestBook.active_quests():
		if QuestBook.state_of(String(quest.id)) != "active":
			continue
		for index in (quest.objectives as Array).size():
			var objective: Dictionary = quest.objectives[index]
			var kind := String(objective.kind)
			if (kind != "kill" and kind != "collect") or bool(objective.get("dungeon", false)) \
					or QuestBook.objective_done(quest, index):
				continue
			var ids: Array = objective.get("targets" if kind == "kill" else "from", [])
			if ids.is_empty():
				continue
			var radius := float(objective.get("radius", 90.0 if kind == "collect" else 0.0))
			wanted.append([ids, objective.get("at", Vector2.ZERO), radius if objective.has("at") else 0.0])
	return wanted

## Рядок для журналу: далеко чи близько і в який бік (північ — угорі карти).
func _where_text(quest: Dictionary) -> String:
	var goal := _quest_goal(quest)
	if goal.is_empty():
		return ""
	var offset: Vector3 = (goal[0] as Vector3) - player.global_position
	var distance := Vector2(offset.x, offset.z).length()
	if distance < 12.0:
		return Loc.t("Куди: зовсім поряд")
	const SIDES := ["на північ", "на північний схід", "на схід", "на південний схід", "на південь",
		"на південний захід", "на захід", "на північний захід"]
	var turn := fposmod(atan2(offset.x, -offset.z), TAU)
	return Loc.t("Куди: %d м %s") % [int(round(distance / 5.0)) * 5, Loc.t(SIDES[int(round(turn / (TAU / 8.0))) % 8])]

func _has_own_mark(at: Vector3) -> bool:
	for node in get_tree().get_nodes_in_group(&"quest_mark"):
		var mark := node as Node3D
		if mark == _guide_marker or not mark.is_visible_in_tree():
			continue
		if Vector2(mark.global_position.x - at.x, mark.global_position.z - at.z).length() < 2.0:
			return true
	return false

func _update_guide() -> void:
	_hint_panel.visible = _equip_hint and not _dialog.visible
	if _hint_panel.visible:
		_hint.text = "Вдягни нові речі —\nкнопка спорядження праворуч"
	var goal := _guide_goal_cache
	if goal.is_empty() or _dialog.visible or has_screen():
		_guide_marker.visible = false
		_pointer.point_to(Vector3.INF)
		return
	var target: Vector3 = goal[0]
	var enemy: Variant = goal[2]
	var live := is_instance_valid(enemy)
	if live:
		target = (enemy as Node3D).global_position + Vector3.UP * 2.6
	# Над метою вже є свій знак («!», «?» чи самоцвіт речі або ворога) — другий не малюємо.
	_guide_marker.visible = not live and not _has_own_mark(target)
	var t := Time.get_ticks_msec() / 1000.0
	_guide_marker.global_position = target + Vector3.UP * (0.25 * sin(t * 3.0))
	var covered := (_journal != null and is_instance_valid(_journal)) or (_map_view != null and is_instance_valid(_map_view))
	if goal.size() > 3:
		# усередині ділянки пошуку стрілка мовчить; значка в порожньому місці немає
		_guide_marker.visible = false
		var inside := Vector2(target.x - player.global_position.x, target.z - player.global_position.z).length() < float(goal[3])
		covered = covered or inside
	_pointer.point_to(Vector3.INF if covered else target)

# --- екрани жителів поверх світу (без завантаження) ---

func has_screen() -> bool:
	return _screen_layer != null and is_instance_valid(_screen_layer)

func _loadout_key() -> String:
	return "%s|%s|%s|%s" % [GameState.selected_hero_id, GameState.get_equipped_weapon_id(GameState.selected_hero_id),
		str(GameState.equipment), str(GameState.character.get("look", {}))]

func open_screen(path: String) -> void:
	if has_screen():
		return
	_screen_loadout = _loadout_key()
	player.set_move_input(Vector2.ZERO)
	_dialog.visible = false
	_screen_layer = CanvasLayer.new()
	_screen_layer.layer = 40
	get_tree().root.add_child(_screen_layer)
	var screen: Control = (load(path) as PackedScene).instantiate()
	_screen_layer.add_child(screen)
	# Плавна поява: екран виїжджає трохи знизу й проявляється.
	screen.modulate.a = 0.0
	screen.position.y = 24.0
	var tween := screen.create_tween().set_parallel()
	tween.tween_property(screen, "modulate:a", 1.0, SCREEN_FADE)
	tween.tween_property(screen, "position:y", 0.0, SCREEN_FADE * 1.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# Світ за екраном не малюється й не рахується.
	tween.chain().tween_callback(func() -> void:
		if has_screen():
			visible = false
			hud.visible = false
			process_mode = Node.PROCESS_MODE_DISABLED)

func close_screen() -> void:
	if not has_screen():
		return
	var layer := _screen_layer
	_screen_layer = null
	visible = true
	hud.visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	if _loadout_key() != _screen_loadout:
		player.reload_hero()
		_frame.refresh_portrait()
	_on_quests_changed()
	_refresh_action()
	var screen := layer.get_child(0) as Control
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tween := screen.create_tween().set_parallel()
	tween.tween_property(screen, "modulate:a", 0.0, SCREEN_FADE)
	tween.tween_property(screen, "position:y", 24.0, SCREEN_FADE)
	tween.chain().tween_callback(layer.queue_free)

func _exit_tree() -> void:
	if GameState.overlay_host == self:
		GameState.overlay_host = null
	if has_screen():
		_screen_layer.queue_free()
	SeeThrough.disable()

## Новий рівень героя: золотий спалах і підказка про таланти.
func _level_up_fanfare() -> void:
	Fx.wave(self, player.global_position + Vector3.UP * 0.1, 2.6, Color(1.0, 0.85, 0.35), 0.6)
	Fx.puff(self, player.global_position + Vector3.UP * 1.0, Color(1.0, 0.85, 0.35), 1.2, 0.1)
	await get_tree().create_timer(1.6).timeout
	if is_inside_tree():
		_show_toast(Loc.t("Рівень %d! Очки талантів чекають у Мудреця") % GameState.hero_level, UiTheme.GOLD)

## Нова річ у торбі — кнопка спорядження "підстрибує".
func _pulse_gear_button() -> void:
	if _gear_button == null:
		return
	_gear_button.pivot_offset = _gear_button.size * 0.5
	var tween := _gear_button.create_tween().set_loops(3)
	tween.tween_property(_gear_button, "scale", Vector2.ONE * 1.25, 0.18)
	tween.tween_property(_gear_button, "scale", Vector2.ONE, 0.18)
	_show_toast("Нові речі в торбі! Відкрий спорядження", UiTheme.GOLD)

# --- данж, смерть, меню ---

func _open_dungeon_select() -> void:
	if _select != null and is_instance_valid(_select):
		return
	_select = DUNGEON_SELECT_SCRIPT.new()
	hud.add_child(_select)
	_select.level_chosen.connect(_on_level_chosen)

func _on_level_chosen(index: int) -> void:
	GameState.select_dungeon_level(index)
	# Із данжу герой повертається до порталу.
	var front := _portal_front()
	GameState.haven["world_pos"] = [front.x, front.y, front.z]
	player.store_vitals()
	SaveManager.save_game()
	SceneLoader.change_scene(DUNGEON_PATH, DungeonLevels.get_level(index).title)

## Герой упав: за мить він прокидається біля брами міста.
func _on_player_died() -> void:
	_show_toast("Ти втратив свідомість…", Color(1.0, 0.6, 0.5))
	if _story != null:
		_story.on_player_died()
	await get_tree().create_timer(2.2).timeout
	if not is_inside_tree():
		return
	var spawn: Array = WorldLayoutData.DATA.spawn
	player.global_position = Vector3(float(spawn[0]), float(spawn[1]) + 0.1, float(spawn[2]))
	player.velocity = Vector3.ZERO
	# Після поразки сил лише половина — решту поверне відпочинок чи зілля.
	player.revive(0.5, 3.0)
	camera_rig.snap_to_target()
	_remember_position()
	_show_toast("Ти опритомнів у Прихистку", UiTheme.GOLD)

func _on_joystick_moved(direction: Vector2) -> void:
	player.set_move_input(Vector2(direction.x, -direction.y))

func _on_menu_pressed() -> void:
	_remember_position()
	SaveManager.save_game()
	get_tree().change_scene_to_file(MAIN_MENU_PATH)

func _unhandled_input(event: InputEvent) -> void:
	if _awake_cine != null:
		# Під час пробудження «назад» пропускає сцену, паузу не відкриває.
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			_awake_cine.skip()
		return
	if has_screen():
		return
	if _select != null and is_instance_valid(_select):
		return
	if _journal != null and is_instance_valid(_journal):
		return
	if _map_view != null and is_instance_valid(_map_view):
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_J:
		_open_journal()
		return
	if key != null and key.pressed and not key.echo and key.keycode == KEY_M:
		_open_map()
		return
	if event.is_action_pressed("ui_accept") and _action_button.visible:
		_on_action_pressed()
	elif event.is_action_pressed("ui_cancel"):
		# Esc і «назад» на телефоні: спершу закрити розмову, без неї — пауза.
		get_viewport().set_input_as_handled()
		if _dialog.visible:
			_dialog.visible = false
			_refresh_action()
		else:
			_open_pause()

## ПАУЗА у світі: сюди ведуть Esc і «назад»; у головне меню — лише кнопка.
func _open_pause() -> void:
	if _pause_menu != null or get_tree().paused or has_screen() or SceneLoader.is_busy():
		return
	player.set_move_input(Vector2.ZERO)
	_remember_position()
	SaveManager.save_game()
	get_tree().paused = true
	_pause_menu = PAUSE_MENU_SCENE.instantiate()
	_pause_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	hud.add_child(_pause_menu)
	_pause_menu.configure("Гру зупинено. Прогрес збережено.", "До головного меню",
		"Вийти в головне меню?", "Так, вийти в меню")
	_pause_menu.resumed.connect(_close_pause)
	_pause_menu.quit_confirmed.connect(func() -> void:
		_close_pause()
		_on_menu_pressed())

func _close_pause() -> void:
	if _pause_menu != null:
		_pause_menu.queue_free()
		_pause_menu = null
	get_tree().paused = false
