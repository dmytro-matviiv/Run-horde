extends Node3D

## Основа особливої цілі сюжету у відкритому світі: вузол живе, доки ця ціль —
## поточна. Механіки (Акти II і III) успадковують його; StoryWorld вантажить їх
## лише тоді, коли вони потрібні.

var story: Node3D
var quest: Dictionary
var objective: Dictionary
var spots: Array[HavenSpot] = []
var finished := false

var world: Node3D:
	get:
		return story.world
var player: CharacterBody3D:
	get:
		return story.player
var hud: StoryHud:
	get:
		return story.hud

func setup(story_world: Node3D, chapter: Dictionary, step: Dictionary) -> void:
	story = story_world
	quest = chapter
	objective = step
	start()

func start() -> void:
	pass

## true — розмову з жителем перехоплено.
func talk(_npc: HavenNpc) -> bool:
	return false

func interact(_spot: HavenSpot) -> void:
	pass

func goal(_label: String) -> Array:
	return []

func died() -> void:
	pass

## true — не прибирати, навіть якщо ціль уже змінилась (ще триває сцена).
func busy() -> bool:
	return false

func complete() -> void:
	if finished:
		return
	finished = true
	hud.hide_status()
	AudioManager.play(&"quest_step")
	QuestBook.report(String(objective.kind), 1, StringName(objective.target))

func ground(point: Vector2) -> Vector3:
	return story.ground(point)

## Вільне місце біля точки (щоб реквізит не опинився в стіні).
func free_at(near: Vector2, reach: float = 9.0, room: float = 1.2) -> Vector2:
	return story.free_at(near, reach, room)

func npc_at(id: StringName) -> Vector2:
	var def: Dictionary = world.get("_npc_defs").get(id, {})
	if def.is_empty():
		return Vector2.ZERO
	var at: Vector3 = def.pos
	return Vector2(at.x, at.z)

func away(point: Vector2) -> float:
	return Vector2(player.global_position.x, player.global_position.z).distance_to(point)

func spot(id: String, label: String, at: Vector3, radius: float = 2.4) -> HavenSpot:
	var node := HavenSpot.new()
	node.id = "mode:" + id
	node.kind = "story"
	node.label = label
	node.radius = radius
	add_child(node)
	node.global_position = at
	node.set_player(player)
	node.player_near.connect(Callable(world, "_on_near"))
	node.player_left.connect(Callable(world, "_on_left"))
	spots.append(node)
	return node

func remove_spot(node: HavenSpot) -> void:
	if node != null and is_instance_valid(node):
		world.call("_on_left", node)
		spots.erase(node)
		node.queue_free()

func clear_spots() -> void:
	for node: HavenSpot in spots.duplicate():
		remove_spot(node)

func _exit_tree() -> void:
	if story == null or not is_instance_valid(world) or not world.is_inside_tree():
		return
	for node: HavenSpot in spots:
		if is_instance_valid(node):
			world.call("_on_left", node)

## Світна кулька-позначка (руни, вогники, іскри).
func glow(at: Vector3, color: Color, size: float = 0.006, parent: Node3D = null) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.texture = load("res://assets/textures/story/glow_spot.png")
	sprite.modulate = color
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.pixel_size = size
	(parent if parent != null else self).add_child(sprite)
	sprite.position = at
	return sprite

func lamp(at: Vector3, color: Color, energy: float, reach: float, parent: Node3D = null) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	(parent if parent != null else self).add_child(light)
	light.position = at
	return light

func box(size: Vector3, at: Vector3, material: Material, parent: Node3D = null, turn: float = 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = material
	(parent if parent != null else self).add_child(node)
	node.position = at
	node.rotation.y = turn
	return node

## Невидима стіна (шар світу): її можна вмикати й вимикати.
func wall(size: Vector3, at: Vector3, turn: float = 0.0) -> CollisionShape3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var form := BoxShape3D.new()
	form.size = size
	shape.shape = form
	body.add_child(shape)
	add_child(body)
	body.global_position = at
	body.rotation.y = turn
	return shape

func label(text: String, at: Vector3, parent: Node3D = null, size: int = 44) -> Label3D:
	var tag := Label3D.new()
	tag.text = Loc.t(text)
	tag.font_size = size
	tag.pixel_size = 0.0045
	tag.outline_size = 10
	tag.modulate = Color(0.95, 0.85, 0.6)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.visibility_range_end = 30.0
	(parent if parent != null else self).add_child(tag)
	tag.position = at
	return tag
