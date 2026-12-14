extends "res://scripts/story/modes/story_mode.gd"

## ТВІЙ МЕЧ НА ТОРГАХ: викупити за золото чи забрати вночі, не потрапивши на
## очі варті. Конус під ногами вартового — те, що він бачить.

const PRICE := 900
const SIGHT := 5.6
const HALF_ANGLE := 0.62
const GUARD_SPEED := 1.3

var _night := false
var _rack := Vector2.ZERO
var _start := Vector2.ZERO
var _guards: Array = []

func goal(text: String) -> Array:
	if _night:
		return [ground(_rack) + Vector3.UP * 3.0, Loc.t("Забери меч і не трапляйся на очі"), null]
	return world.call("_npc_goal", &"auctioneer", text)

func talk(npc: HavenNpc) -> bool:
	if npc.id != &"auctioneer" or _night:
		return false
	get_tree().paused = true
	hud.choose(Loc.t("Твій меч на торгах"),
		Loc.t("Твердислав знизує плечима: «Здавач хоче %d золота. Чи ти маєш інший план — уночі, коли склад стереже сонна варта?»") % PRICE,
		[["buy", Loc.t("Викупити за %d золота") % PRICE, true], ["night", Loc.t("Забрати вночі"), false], ["later", Loc.t("Не зараз"), false]],
		func(id: String) -> void:
			get_tree().paused = false
			if id == "buy":
				buy()
			elif id == "night":
				start_night())
	return true

func buy() -> void:
	if GameState.gold < PRICE:
		AudioManager.play(&"ui_error")
		story.toast(Loc.t("Золота замало: треба %d. Лишається ніч.") % PRICE, Color(1.0, 0.7, 0.55))
		return
	GameState.gold -= PRICE
	SaveManager.save_game()
	AudioManager.play(&"buy")
	Story.flags()["sword_bought"] = true
	story.bark("h_bought")
	complete()

func start_night() -> void:
	_night = true
	var base := npc_at(&"auctioneer")
	_rack = free_at(base + Vector2(0.0, 11.0), 10.0, 1.6)
	_start = free_at(_rack + Vector2(9.0, 7.0), 8.0, 1.0)
	_build_rack()
	for i in 3:
		var centre := _rack + Vector2.from_angle(TAU * i / 3.0 + 0.5) * 3.6
		var a := free_at(centre + Vector2.from_angle(TAU * i / 3.0 + 2.1) * 3.0, 4.0, 0.7)
		var b := free_at(centre + Vector2.from_angle(TAU * i / 3.0 - 1.0) * 3.0, 4.0, 0.7)
		var guard := StoryActor.new()
		guard.setup(StoryActor.townsman("guard_a" if i % 2 == 0 else "guard_b"), 1.85)
		add_child(guard)
		guard.global_position = ground(a)
		guard.model.add_child(_cone())
		_guards.append({"actor": guard, "ends": [a, b], "to": 1, "wait": 0.6 * i})
	story.night(true)
	story.bark("h_night")

func _build_rack() -> void:
	var at := ground(_rack)
	var wood := StoryDecor.textured("door", 2.0, Color(0.65, 0.5, 0.36))
	var holder := Node3D.new()
	add_child(holder)
	holder.global_position = at
	for x in [-0.55, 0.55]:
		box(Vector3(0.12, 1.1, 0.12), Vector3(x, 0.55, 0), wood, holder)
	box(Vector3(1.3, 0.1, 0.14), Vector3(0, 1.05, 0), wood, holder)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.75, 0.82, 0.95)
	steel.metallic = 0.85
	steel.roughness = 0.3
	steel.emission_enabled = true
	steel.emission = Color(0.25, 0.45, 0.8)
	var blade := box(Vector3(1.0, 0.14, 0.03), Vector3(0.1, 1.17, 0), steel, holder)
	blade.rotation.z = 0.04
	box(Vector3(0.06, 0.34, 0.07), Vector3(-0.42, 1.16, 0), steel, holder)
	box(Vector3(0.24, 0.07, 0.06), Vector3(-0.57, 1.15, 0), wood, holder)
	glow(Vector3(0, 1.35, 0), Color(0.4, 0.75, 1.0, 0.8), 0.006, holder)
	lamp(Vector3(0, 1.6, 0), Color(0.45, 0.7, 1.0), 1.6, 5.0, holder)
	spot("sword", "Забрати меч", at, 2.0)

## Віяло на землі: куди дивиться вартовий.
func _cone() -> MeshInstance3D:
	var points := PackedVector3Array([Vector3.ZERO])
	var indices := PackedInt32Array()
	var steps := 12
	for i in steps + 1:
		var angle := lerpf(-HALF_ANGLE, HALF_ANGLE, float(i) / steps)
		points.append(Vector3(sin(angle), 0.0, cos(angle)) * SIGHT)
		if i > 0:
			indices.append_array([0, i + 1, i])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.45, 0.25, 0.22)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position.y = 0.08
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

func interact(node: HavenSpot) -> void:
	if node.id == "mode:sword":
		player.play_work(node.global_position)
		story.night(false)
		Story.flags()["sword_bought"] = false
		story.bark("h_taken")
		complete()

func _process(delta: float) -> void:
	if not _night or finished:
		return
	for entry: Dictionary in _guards:
		var guard: StoryActor = entry.actor
		guard.global_position.y = story.streamer.height_at(guard.global_position.x, guard.global_position.z)
		if not guard.is_walking():
			entry.wait = float(entry.wait) - delta
			if float(entry.wait) <= 0.0:
				entry.to = 1 - int(entry.to)
				guard.walk_to(ground(entry.ends[entry.to]), GUARD_SPEED, "Walk")
				entry.wait = 1.6
		if seen_by(guard):
			caught()
			return
	hud.status(Loc.t("Ніч. Червоне віяло — очі варти. Меч — за спиною в них."), Color(0.75, 0.85, 1.0))

func seen_by(guard: StoryActor) -> bool:
	var to := player.global_position - guard.global_position
	to.y = 0.0
	if to.length() < 1.3:
		return true
	if to.length() > SIGHT:
		return false
	var forward := guard.model.global_transform.basis.z
	forward.y = 0.0
	return forward.normalized().angle_to(to.normalized()) < HALF_ANGLE

func caught() -> void:
	AudioManager.play(&"ui_error")
	story.bark("h_caught")
	player.global_position = ground(_start) + Vector3.UP * 0.1
	player.velocity = Vector3.ZERO

func died() -> void:
	if _night:
		caught()

func _exit_tree() -> void:
	super()
	if _night and is_instance_valid(story):
		story.night(false)
