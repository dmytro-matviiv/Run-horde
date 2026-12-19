class_name MemoryScene
extends CanvasLayer

## Програвач спогадів: маленька декорація в окремому світі (SubViewport),
## друзі з Варти, кілька кадрів і репліки. Гра на цей час стоїть.

signal finished

const RENDER_SCALE := 0.8

var id := ""
var _view: SubViewport
var _root: Node3D
var _cine: Cinematic
var _actors := {}
var _was_paused := false
var _lights: Array[OmniLight3D] = []
var _flicker := 0.0
var _env: Environment

static func play(host: Node, memory_id: String) -> MemoryScene:
	var scene := MemoryScene.new()
	scene.id = memory_id
	host.add_child(scene)
	return scene

func _ready() -> void:
	layer = 18
	process_mode = Node.PROCESS_MODE_ALWAYS
	var data: Dictionary = StoryMemories.LIST.get(id, {})
	if data.is_empty():
		_done()
		return
	_open_view(Loc.t("Спогад") + " · " + Loc.t(String(data.title)))
	_build_set(String(data.set))
	for entry: Array in data.cast:
		var who := String(entry[0])
		var model := StoryCast.build(who)
		model.position = entry[1]
		model.rotation.y = float(entry[2])
		_root.add_child(model)
		var clip := String(entry[3])
		if clip.contains("@"):
			StoryCast.pose(model, clip.get_slice("@", 0), float(clip.get_slice("@", 1)))
		else:
			StoryCast.loop(model, clip, randf() * 1.5)
		_actors[who] = model
	_cine = Cinematic.new()
	_cine.sharp = true
	add_child(_cine)
	_cine.setup(_root)
	_cine.female = Story.female()
	_run(data)

## Власний світ у SubViewport, затемнення й напис угорі; гра на паузі.
func _open_view(title: String) -> void:
	_was_paused = get_tree().paused
	get_tree().paused = true
	var screen := get_viewport().get_visible_rect().size
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.size = Vector2i(screen * RENDER_SCALE)
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	var picture := TextureRect.new()
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_SCALE
	picture.texture = _view.get_texture()
	picture.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(picture)
	var haze := ColorRect.new()
	haze.set_anchors_preset(Control.PRESET_FULL_RECT)
	haze.color = Color(0.35, 0.5, 0.75, 0.1)
	haze.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(haze)
	var caption := Label.new()
	UiTheme.hud_text(caption, 22, Color(0.75, 0.9, 1.0))
	caption.text = title
	caption.position = Vector2(20, 80)
	add_child(caption)
	_root = Node3D.new()
	_view.add_child(_root)

func _run(data: Dictionary) -> void:
	var shots: Array = data.shots
	_cine.begin(0.0)
	_cine.set_fade(1.0)
	_shot(shots[0])
	AudioManager.play(&"ui_open")
	await _cine.fade(0.0, 1.4)
	var last := -1
	for line: Array in data.lines:
		var index := int(line[1])
		if index != last:
			_shot(shots[index])
			last = index
		_event(String(line[2]))
		await _cine.say(String(line[0]))
	await _cine.fade(1.0, 0.8, Color(0.85, 0.92, 1.0))
	_done()

func _shot(s: Array) -> void:
	_cine.shot(s[0], s[1], s[2], s[3], float(s[4]), float(s[5]))

func _event(event: String) -> void:
	if event == "":
		return
	if event == "eyes_low":
		_eyes(1.3, -4.2, 0.45)
		_cine.shake(0.05, 1.2)
	elif event == "eyes":
		_eyes()
		_cine.shake(0.05, 1.2)
	elif event == "shake":
		_cine.shake(0.09, 0.8)
		AudioManager.play(&"stone_break", -1.0, -6.0)
	elif event == "dim":
		if _env != null:
			create_tween().tween_property(_env, "ambient_light_energy", _env.ambient_light_energy * 0.35, 3.0)
	elif event.begins_with("petrify:"):
		var who := event.get_slice(":", 1)
		if _actors.has(who):
			var model: Node3D = _actors[who]
			var player := StoryCast.animator(model)
			if player != null:
				player.pause()
			StoryCast.petrify(model)
			Fx.puff(_root, model.position + Vector3.UP * 1.0, Color(0.65, 0.65, 0.7), 2.2, 0.9)
			AudioManager.play(&"stone_break")
			_cine.shake(0.12, 0.6)

func _done() -> void:
	if _cine != null:
		_cine.queue_free()
		get_tree().paused = _was_paused
	finished.emit()
	queue_free()

func _process(delta: float) -> void:
	_flicker += delta
	for i in _lights.size():
		var light := _lights[i]
		light.light_energy = float(light.get_meta(&"energy")) * (0.86 + 0.09 * sin(_flicker * 11.0 + i * 2.0) + 0.05 * sin(_flicker * 27.0))

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _cine != null:
		get_viewport().set_input_as_handled()
		_cine.skip()

# --- декорації ---

func _environment(sky: Color, ambient: Color, energy: float, fog: Color, density: float) -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = ambient
	_env.ambient_light_energy = energy
	_env.fog_enabled = density > 0.0
	_env.fog_light_color = fog
	_env.fog_density = density
	var holder := WorldEnvironment.new()
	holder.environment = _env
	_root.add_child(holder)

func _sun(color: Color, energy: float, turn: Vector3) -> void:
	var light := DirectionalLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.rotation_degrees = turn
	_root.add_child(light)

func _fire_light(at: Vector3, color: Color, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.position = at
	light.set_meta(&"energy", energy)
	_root.add_child(light)
	_lights.append(light)

func _floor(texture: String, size: float, tint: Color) -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	ground.mesh = plane
	ground.material_override = StoryDecor.textured(texture, 2.4, tint)
	_root.add_child(ground)

func _box(size: Vector3, at: Vector3, material: Material, turn: float = 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.rotation.y = turn
	_root.add_child(node)
	return node

func _prop(path: String, at: Vector3, turn: float = 0.0, scale_: float = 1.0) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var node := (load(path) as PackedScene).instantiate() as Node3D
	node.position = at
	node.rotation.y = turn
	node.scale = Vector3.ONE * scale_
	_root.add_child(node)
	return node

## Загострена колода частоколу.
func _stake(at: Vector3, tall: float, material: Material) -> void:
	var trunk := MeshInstance3D.new()
	var body := CylinderMesh.new()
	body.top_radius = 0.17
	body.bottom_radius = 0.19
	body.height = tall
	body.radial_segments = 7
	trunk.mesh = body
	trunk.material_override = material
	trunk.position = at + Vector3.UP * (tall * 0.5)
	_root.add_child(trunk)
	var tip := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.17
	cone.height = 0.34
	cone.radial_segments = 7
	tip.mesh = cone
	tip.material_override = material
	tip.position = at + Vector3.UP * (tall + 0.17)
	_root.add_child(tip)

func _rock(at: Vector3, size: float, material: Material, turn: float) -> void:
	var node := MeshInstance3D.new()
	node.mesh = StoryDecor.rock_mesh()
	node.material_override = material
	node.position = at
	node.scale = Vector3(size, size * 0.8, size)
	node.rotation = Vector3(turn * 0.3, turn, turn * 0.2)
	_root.add_child(node)

func _build_set(kind: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	var stone := StoryDecor.textured("rock", 1.6, Color(0.55, 0.56, 0.62))
	match kind:
		"camp":
			_environment(Color(0.03, 0.05, 0.12), Color(0.3, 0.38, 0.62), 0.9, Color(0.05, 0.08, 0.18), 0.02)
			_sun(Color(0.55, 0.68, 1.0), 0.6, Vector3(-42, -35, 0))
			_floor("earth", 40.0, Color(0.75, 0.72, 0.68))
			_prop("res://assets/models/village/bonfire.glb", Vector3.ZERO, 0.0, 1.1)
			_fire_light(Vector3(0, 0.9, 0), Color(1.0, 0.58, 0.22), 3.4, 8.0)
			Fx.puff(_root, Vector3(0, 0.6, 0), Color(1.0, 0.55, 0.2), 0.6, 0.6)
			for i in 14:
				var angle := TAU * i / 14.0 + rng.randf() * 0.3
				var away := rng.randf_range(6.0, 11.0)
				var at := Vector3(sin(angle) * away, 0, cos(angle) * away - 1.0)
				if i % 2 == 0:
					_prop("res://assets/models/graveyard/dead_tree.glb", at, rng.randf() * TAU, rng.randf_range(0.8, 1.3))
				else:
					_rock(at, rng.randf_range(0.7, 1.8), stone, rng.randf() * TAU)
			_prop("res://assets/models/village/bags.glb", Vector3(-2.6, 0, 1.4), 0.7)
			_prop("res://assets/models/village/barrel.glb", Vector3(2.8, 0, 1.0))
		"abyss":
			_environment(Color(0.012, 0.008, 0.03), Color(0.28, 0.2, 0.55), 0.85, Color(0.1, 0.05, 0.22), 0.05)
			_sun(Color(0.6, 0.5, 1.0), 0.45, Vector3(-55, 30, 0))
			_floor("flagstone", 9.0, Color(0.5, 0.45, 0.65))
			_fire_light(Vector3(0.35, 1.45, 0.35), Color(1.0, 0.55, 0.2), 2.6, 6.5)
			for i in 26:
				var angle := rng.randf() * TAU
				var away := rng.randf_range(5.0, 14.0)
				_rock(Vector3(sin(angle) * away, rng.randf_range(-3.0, 5.0), cos(angle) * away - 3.0), rng.randf_range(0.4, 2.4),
					stone, rng.randf() * TAU)
		"window":
			_environment(Color(0.05, 0.04, 0.05), Color(0.45, 0.36, 0.34), 0.8, Color.BLACK, 0.0)
			var wood := StoryDecor.textured("door", 2.6, Color(0.7, 0.55, 0.42))
			var planks := StoryDecor.textured("door", 1.8, Color(0.8, 0.66, 0.52))
			_box(Vector3(8, 0.2, 8), Vector3(0, -0.1, 0), planks)
			_box(Vector3(8, 4, 0.3), Vector3(0, 2, -2.4), wood)
			_box(Vector3(0.3, 4, 8), Vector3(-3.0, 2, 0), wood)
			var glass := StandardMaterial3D.new()
			glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			glass.albedo_color = Color(0.45, 0.65, 1.0)
			_box(Vector3(1.5, 1.2, 0.05), Vector3(0.8, 2.0, -2.22), glass)
			for bar: Array in [[Vector3(1.66, 0.09, 0.12), Vector3(0.8, 2.64, -2.2)], [Vector3(1.66, 0.09, 0.12), Vector3(0.8, 1.36, -2.2)],
					[Vector3(0.09, 1.34, 0.12), Vector3(0.0, 2.0, -2.2)], [Vector3(0.09, 1.34, 0.12), Vector3(1.6, 2.0, -2.2)],
					[Vector3(0.05, 1.2, 0.1), Vector3(0.8, 2.0, -2.19)], [Vector3(1.5, 0.05, 0.1), Vector3(0.8, 2.0, -2.19)]]:
				_box(bar[0], bar[1], wood)
			_sun(Color(0.55, 0.7, 1.0), 0.5, Vector3(-25, 165, 0))
			_prop("res://assets/models/haven/props/Table_Large.gltf", Vector3(0.9, 0, -0.9), 0.0, 0.8)
			_prop("res://assets/models/haven/props/CandleStick_Triple.gltf", Vector3(1.0, 0.82, -0.9))
			_prop("res://assets/models/haven/props/Book_Stack_1.gltf", Vector3(0.45, 0.82, -1.05), 0.6)
			_prop("res://assets/models/haven/props/Scroll_1.gltf", Vector3(1.25, 0.82, -0.75), 0.9)
			var paper := StandardMaterial3D.new()
			paper.albedo_color = Color(0.93, 0.88, 0.74)
			paper.roughness = 0.9
			_box(Vector3(0.3, 0.006, 0.4), Vector3(0.82, 0.825, -0.68), paper, 0.18)
			_prop("res://assets/models/haven/props/Bookcase_2.gltf", Vector3(-2.6, 0, -1.4), PI * 0.5)
			_fire_light(Vector3(1.0, 1.35, -0.7), Color(1.0, 0.66, 0.3), 2.4, 5.5)
			for i in 40:
				var flake := _box(Vector3(0.03, 0.03, 0.01), Vector3(rng.randf_range(0.1, 1.5), rng.randf_range(1.45, 2.55), -2.19), glass)
				flake.material_override = null
		"yard":
			_environment(Color(0.55, 0.72, 0.95), Color(0.85, 0.82, 0.75), 0.75, Color(0.7, 0.78, 0.9), 0.008)
			_sun(Color(1.0, 0.93, 0.78), 1.35, Vector3(-48, -28, 0))
			_floor("earth", 40.0, Color(1.05, 0.98, 0.85))
			# Дерев'яний частокіл казарми.
			var timber := StoryDecor.textured("bark", 0.9, Color(0.95, 0.76, 0.55))
			for i in 44:
				var x := -8.6 + i * 0.4
				var tall := 2.1 + 0.18 * sin(i * 1.9)
				_stake(Vector3(x, 0, -5.0), tall, timber)
			_box(Vector3(17.6, 0.14, 0.12), Vector3(0, 1.45, -4.82), timber)
			for side in [-1.0, 1.0]:
				_prop("res://assets/models/haven/props/Banner_1.gltf", Vector3(side * 3.2, 2.6, -4.8))
				_prop("res://assets/models/haven/props/Barrel.gltf", Vector3(side * 4.0, 0, -3.2))
			_prop("res://assets/models/haven/props/WeaponStand.gltf", Vector3(-2.6, 0, -3.4))
			for spot: Array in [[Vector3(1.6, 0, -3.3), -0.2], [Vector3(-0.7, 0, -3.9), 0.35]]:
				_prop("res://assets/models/haven/props/Dummy.gltf", spot[0], spot[1])
			_prop("res://assets/models/village/hay.glb", Vector3(3.0, 0, -2.6), 0.5)
		"hall":
			_environment(Color(0.02, 0.015, 0.035), Color(0.36, 0.34, 0.6), 0.8, Color(0.08, 0.06, 0.16), 0.025)
			_sun(Color(0.75, 0.72, 1.0), 0.55, Vector3(-50, 20, 0))
			_floor("flagstone", 40.0, Color(0.6, 0.58, 0.75))
			var wall := StoryDecor.textured("wall", 2.0, Color(0.6, 0.58, 0.72))
			for side in [-1.0, 1.0]:
				for i in 4:
					_box(Vector3(1.2, 7, 1.2), Vector3(side * 4.2, 3.5, 2.0 - i * 3.6), wall)
					_fire_light(Vector3(side * 3.5, 2.4, 2.0 - i * 3.6), Color(0.3, 1.0, 0.8), 1.1, 4.5)
		"gate":
			# Світанок біля брами: стіна, дві вежі й розчинені стулки.
			_environment(Color(0.62, 0.55, 0.66), Color(0.82, 0.7, 0.66), 0.75, Color(0.85, 0.66, 0.55), 0.012)
			_sun(Color(1.0, 0.76, 0.52), 1.25, Vector3(-16, 48, 0))
			_floor("earth", 40.0, Color(0.95, 0.86, 0.76))
			var masonry := StoryDecor.textured("wall", 2.0, Color(0.8, 0.72, 0.7))
			var door := StoryDecor.textured("door", 1.8, Color(0.75, 0.55, 0.4))
			for side: float in [-1.0, 1.0]:
				_box(Vector3(2.2, 5.2, 2.2), Vector3(side * 3.6, 2.6, -5.0), masonry)
				_box(Vector3(5.0, 3.2, 1.2), Vector3(side * 7.0, 1.6, -5.2), masonry)
				_box(Vector3(2.3, 3.4, 0.18), Vector3(side * 2.4, 1.7, -3.9), door, side * 1.25)
				_prop("res://assets/models/haven/props/Banner_1.gltf", Vector3(side * 3.6, 4.2, -3.85))
			_box(Vector3(5.0, 1.1, 1.4), Vector3(0, 4.7, -5.0), masonry)
			_prop("res://assets/models/village/barrel.glb", Vector3(-3.4, 0, -2.2))
			_prop("res://assets/models/village/bags.glb", Vector3(3.2, 0, -2.0), 1.2)
		"village":
			# Вербичі того вечора: колодязь, дві хати, тепле світло.
			_environment(Color(0.5, 0.36, 0.34), Color(0.7, 0.55, 0.52), 0.7, Color(0.55, 0.36, 0.3), 0.015)
			_sun(Color(1.0, 0.62, 0.35), 1.0, Vector3(-14, -55, 0))
			_floor("earth", 40.0, Color(0.82, 0.72, 0.6))
			var logs := StoryDecor.textured("bark", 0.9, Color(0.85, 0.66, 0.48))
			var thatch := StoryDecor.textured("door", 1.4, Color(0.6, 0.42, 0.28))
			for i in 9:
				var angle := TAU * i / 9.0
				_box(Vector3(0.5, 0.75, 0.22), Vector3(sin(angle) * 0.7, 0.37, -1.3 + cos(angle) * 0.7), stone, angle)
			for side: float in [-0.75, 0.75]:
				_box(Vector3(0.14, 1.8, 0.14), Vector3(side, 0.9, -1.3), logs)
			_box(Vector3(1.9, 0.12, 0.9), Vector3(0, 1.95, -1.3), thatch)
			for hut: Array in [[Vector3(-5.2, 0, -3.6), 0.5], [Vector3(5.0, 0, -4.4), -0.4]]:
				var at: Vector3 = hut[0]
				_box(Vector3(3.0, 1.9, 2.4), at + Vector3.UP * 0.95, logs, hut[1])
				_box(Vector3(3.4, 0.5, 2.8), at + Vector3.UP * 2.1, thatch, hut[1])
				_box(Vector3(2.4, 0.5, 1.8), at + Vector3.UP * 2.55, thatch, hut[1])
				_fire_light(at + Vector3(0, 1.3, 1.9), Color(1.0, 0.66, 0.3), 1.4, 4.5)
		"seal_room":
			# Кругла кімната печаті глибоко внизу.
			_environment(Color(0.012, 0.012, 0.025), Color(0.3, 0.34, 0.55), 0.75, Color(0.05, 0.08, 0.14), 0.05)
			_sun(Color(0.6, 0.66, 1.0), 0.4, Vector3(-60, -20, 0))
			_floor("flagstone", 24.0, Color(0.5, 0.52, 0.68))
			var seal_stone := StoryDecor.textured("wall", 1.6, Color(0.55, 0.55, 0.66))
			for i in 9:
				var angle := PI + lerpf(-2.0, 2.0, i / 8.0)
				_box(Vector3(2.0, 5.5, 0.6), Vector3(sin(angle) * 6.0, 2.75, cos(angle) * 6.0), seal_stone, angle)
			_box(Vector3(1.4, 0.95, 1.1), Vector3(0, 0.47, -0.3), seal_stone)
			var mark := Sprite3D.new()
			mark.texture = load("res://assets/textures/story/glow_spot.png")
			mark.modulate = Color(0.4, 1.0, 0.85, 0.95)
			mark.pixel_size = 0.0075
			mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			mark.position = Vector3(0, 1.2, -0.2)
			_root.add_child(mark)
			_fire_light(Vector3(0, 1.5, 0), Color(0.35, 1.0, 0.8), 2.2, 6.0)
		"swamp":
			_environment(Color(0.03, 0.07, 0.07), Color(0.32, 0.55, 0.5), 0.85, Color(0.1, 0.22, 0.18), 0.075)
			_sun(Color(0.55, 0.85, 0.75), 0.55, Vector3(-38, 40, 0))
			_floor("earth", 40.0, Color(0.4, 0.55, 0.42))
			var water := StandardMaterial3D.new()
			water.albedo_color = Color(0.03, 0.09, 0.07)
			water.metallic = 0.6
			water.roughness = 0.14
			for i in 9:
				var angle := rng.randf() * TAU
				var far := rng.randf_range(2.6, 8.0)
				_box(Vector3(rng.randf_range(1.2, 3.0), 0.04, rng.randf_range(1.0, 2.2)), Vector3(sin(angle) * far, 0.02, cos(angle) * far - 2.0),
					water, rng.randf() * TAU)
			for i in 12:
				var angle := TAU * i / 12.0 + rng.randf() * 0.3
				var far := rng.randf_range(5.0, 11.0)
				_prop("res://assets/models/graveyard/dead_tree.glb", Vector3(sin(angle) * far, 0, cos(angle) * far - 2.0), rng.randf() * TAU,
					rng.randf_range(0.9, 1.5))
			for i in 6:
				_fire_light(Vector3(rng.randf_range(-5.0, 5.0), rng.randf_range(0.3, 1.2), rng.randf_range(-6.0, 0.0)), Color(0.4, 1.0, 0.6), 0.7, 2.6)
		"pass":
			# Сніговий перевал і темна постать Ярла вдалині.
			_environment(Color(0.55, 0.64, 0.78), Color(0.7, 0.78, 0.95), 0.75, Color(0.75, 0.82, 0.95), 0.03)
			_sun(Color(0.85, 0.9, 1.0), 0.85, Vector3(-35, 30, 0))
			_floor("flagstone", 40.0, Color(1.35, 1.4, 1.55))
			var frost := StoryDecor.textured("rock", 1.6, Color(0.78, 0.84, 0.98))
			for side: float in [-1.0, 1.0]:
				for i in 7:
					_rock(Vector3(side * rng.randf_range(4.2, 6.0), 0.6, 2.0 - i * 2.2), rng.randf_range(1.6, 2.9), frost, rng.randf() * TAU)
			var shadow := StandardMaterial3D.new()
			shadow.albedo_color = Color(0.09, 0.12, 0.2)
			_box(Vector3(2.0, 3.6, 0.9), Vector3(0, 2.6, -13.0), shadow)
			_box(Vector3(1.1, 1.1, 0.9), Vector3(0, 5.0, -13.0), shadow)
			for side: float in [-1.0, 1.0]:
				_box(Vector3(0.3, 1.5, 0.3), Vector3(side * 0.75, 6.0, -13.0), shadow, side * 0.3)
				_box(Vector3(0.7, 3.0, 0.7), Vector3(side * 1.4, 2.6, -13.0), shadow)
				_fire_light(Vector3(side * 0.3, 5.1, -12.3), Color(0.4, 0.75, 1.0), 1.6, 3.0)
			for i in 50:
				var flake := _box(Vector3(0.03, 0.03, 0.03), Vector3(rng.randf_range(-6, 6), rng.randf_range(0.3, 4.5), rng.randf_range(-8, 3)), frost)
				flake.material_override = null
		"forge":
			_environment(Color(0.05, 0.02, 0.02), Color(0.55, 0.32, 0.26), 0.8, Color(0.2, 0.07, 0.03), 0.02)
			_sun(Color(1.0, 0.55, 0.3), 0.45, Vector3(-50, -30, 0))
			_floor("flagstone", 30.0, Color(0.62, 0.48, 0.45))
			var brick := StoryDecor.textured("wall", 1.6, Color(0.55, 0.4, 0.38))
			_box(Vector3(14, 5, 0.5), Vector3(0, 2.5, -4.6), brick)
			_box(Vector3(2.4, 1.5, 1.4), Vector3(-2.6, 0.75, -3.6), brick)
			var coals := StandardMaterial3D.new()
			coals.albedo_color = Color(1.0, 0.4, 0.08)
			coals.emission_enabled = true
			coals.emission = Color(1.0, 0.4, 0.08)
			coals.emission_energy_multiplier = 2.2
			_box(Vector3(1.5, 0.6, 0.06), Vector3(-2.6, 0.75, -2.87), coals)
			_fire_light(Vector3(-2.4, 1.2, -2.4), Color(1.0, 0.5, 0.18), 3.2, 7.0)
			var iron := StandardMaterial3D.new()
			iron.albedo_color = Color(0.3, 0.28, 0.3)
			iron.metallic = 0.85
			iron.roughness = 0.4
			_box(Vector3(0.45, 0.7, 0.45), Vector3(0, 0.35, -0.3), iron)
			_box(Vector3(1.0, 0.18, 0.45), Vector3(0, 0.78, -0.3), iron)
			for i in 16:
				var link := MeshInstance3D.new()
				var torus := TorusMesh.new()
				torus.inner_radius = 0.07
				torus.outer_radius = 0.13
				torus.rings = 10
				torus.ring_segments = 6
				link.mesh = torus
				link.material_override = iron
				link.position = Vector3(2.0 + i * 0.16, 0.14 + 0.05 * sin(i * 1.7), -1.4 + 0.5 * sin(i * 0.5))
				link.rotation = Vector3(PI * 0.5 if i % 2 == 0 else 0.0, 0.3, 0.0)
				_root.add_child(link)
			_fire_light(Vector3(2.8, 1.0, -1.0), Color(1.0, 0.6, 0.25), 1.2, 3.5)

func _exit_tree() -> void:
	if _cine != null and get_tree() != null:
		get_tree().paused = _was_paused

## Два велетенські ока в темряві зали (подія "eyes").
func _eyes(height: float = 4.6, depth: float = -13.0, size: float = 1.0) -> void:
	for side in [-1.0, 1.0]:
		var eye := Sprite3D.new()
		eye.texture = load("res://assets/textures/story/glow_spot.png")
		eye.modulate = Color(0.4, 1.0, 0.85)
		eye.pixel_size = 0.012 * size
		eye.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		eye.position = Vector3(side * 1.5 * size, height, depth)
		eye.scale = Vector3(1.0, 0.45, 1.0)
		_root.add_child(eye)
