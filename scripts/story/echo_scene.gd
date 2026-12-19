extends "res://scripts/story/memory_scene.gd"

## НІЧ ЗА ЛАДУ (розділ 10): спогад, у якому граєш. Тіні сунуть на її вогонь —
## торкнись тіні, і вона згорить. Три хвилі; пропустиш тричі — спочатку.

const WAVES := [7, 9, 12]
const SPEED := [1.05, 1.3, 1.55]
const HEARTS := 3
const TOUCH := 80.0

var success := false

var _shadows: Array = []
var _hearts := HEARTS
var _wave := 0
var _to_spawn := 0
var _spawn_in := 0.0
var _playing := false
var _camera: Camera3D
var _info: Label
var _lada: Node3D
var _random := RandomNumberGenerator.new()

func _ready() -> void:
	layer = 18
	process_mode = Node.PROCESS_MODE_ALWAYS
	_random.randomize()
	_open_view(Loc.t("Спогад") + " · " + Loc.t("Ніч за Ладу"))
	_environment(Color(0.012, 0.008, 0.03), Color(0.3, 0.24, 0.55), 0.85, Color(0.1, 0.05, 0.22), 0.04)
	_sun(Color(0.6, 0.55, 1.0), 0.5, Vector3(-55, 30, 0))
	_floor("flagstone", 24.0, Color(0.5, 0.45, 0.65))
	_fire_light(Vector3(0, 1.8, 0), Color(1.0, 0.55, 0.2), 3.2, 9.0)
	var stone := StoryDecor.textured("rock", 1.6, Color(0.5, 0.48, 0.6))
	for i in 18:
		var angle := TAU * i / 18.0
		_rock(Vector3(sin(angle) * 11.0, 0.3, cos(angle) * 11.0 - 1.0), _random.randf_range(0.8, 2.2), stone, _random.randf() * TAU)
	_lada = StoryCast.build("lada")
	_lada.rotation.y = PI
	_root.add_child(_lada)
	StoryCast.loop(_lada, "Spell_Simple_Idle")
	_camera = Camera3D.new()
	_camera.fov = 48.0
	_root.add_child(_camera)
	_camera.position = Vector3(0, 9.2, 7.4)
	_camera.look_at(Vector3(0, 0.4, -0.8), Vector3.UP)
	_info = Label.new()
	UiTheme.hud_text(_info, 24, Color(1.0, 0.85, 0.6))
	_info.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_info.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_info.offset_top = 118.0
	add_child(_info)
	_cine = Cinematic.new()
	_cine.sharp = true
	add_child(_cine)
	_cine.setup(_root)
	_cine.female = Story.female()
	_intro()

func _intro() -> void:
	_cine.begin(0.0)
	_cine.set_fade(1.0)
	_cine.shot(Vector3(2.2, 2.2, -3.0), Vector3(0, 1.4, 0), Vector3(1.0, 1.9, -2.2), Vector3(0, 1.45, 0), 8.0, 42.0)
	AudioManager.play(&"ui_open")
	await _cine.fade(0.0, 1.2)
	await _cine.say("e_start1")
	await _cine.say("e_start2")
	_cine.end(_camera)
	_camera.current = true
	start()

func start() -> void:
	_playing = true
	_hearts = HEARTS
	_wave = 0
	for entry: Dictionary in _shadows:
		(entry.node as Node3D).queue_free()
	_shadows.clear()
	_to_spawn = WAVES[0]
	_spawn_in = 0.4
	_show_info()

func _show_info() -> void:
	_info.text = Loc.t("Торкайся тіней! Хвиля %d з %d · сили: %d") % [_wave + 1, WAVES.size(), _hearts]

func _spawn_shadow() -> void:
	var angle := PI + _random.randf_range(-1.9, 1.9)
	var node := Node3D.new()
	_root.add_child(node)
	node.position = Vector3(sin(angle) * 7.6, 0.0, cos(angle) * 6.6)
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	black.albedo_color = Color(0.02, 0.01, 0.05, 0.92)
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.34
	capsule.height = 1.55
	body.mesh = capsule
	body.material_override = black
	body.position.y = 0.8
	node.add_child(body)
	for side: float in [-0.13, 0.13]:
		var eye := Sprite3D.new()
		eye.texture = load("res://assets/textures/story/glow_spot.png")
		eye.modulate = Color(0.45, 1.0, 0.85)
		eye.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		eye.pixel_size = 0.0018
		eye.position = Vector3(side, 1.35, 0.3)
		node.add_child(eye)
	_shadows.append({"node": node, "phase": _random.randf() * TAU})

## Вогонь Лади в тінь.
func burn(node: Node3D) -> void:
	for i in _shadows.size():
		if _shadows[i].node == node:
			_shadows.remove_at(i)
			var at := node.position + Vector3.UP * 0.9
			var to := node.position - _lada.position
			_lada.rotation.y = atan2(to.x, to.z)
			var player := StoryCast.animator(_lada)
			if player != null and player.has_animation("Spell_Simple_Shoot"):
				player.play("Spell_Simple_Shoot", 0.1, 1.8)
				player.queue("Spell_Simple_Idle")
			Fx.puff(_root, at, Color(1.0, 0.55, 0.2), 1.7, 0.9)
			Fx.wave(_root, node.position + Vector3.UP * 0.1, 1.6, Color(1.0, 0.6, 0.25), 0.35)
			AudioManager.play(&"ab_fire", -1.0, -4.0)
			node.queue_free()
			return

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_finish(false)
		return
	if not _playing:
		return
	var at := Vector2.INF
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		at = (event as InputEventScreenTouch).position
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		at = (event as InputEventMouseButton).position
	if at == Vector2.INF:
		return
	var screen := get_viewport().get_visible_rect().size
	var scale_ := Vector2(_view.size) / screen
	var best: Node3D = null
	var best_gap := TOUCH * scale_.x
	for entry: Dictionary in _shadows:
		var node: Node3D = entry.node
		var gap := _camera.unproject_position(node.position + Vector3.UP * 0.9).distance_to(at * scale_)
		if gap < best_gap:
			best_gap = gap
			best = node
	if best != null:
		get_viewport().set_input_as_handled()
		burn(best)

func _process(delta: float) -> void:
	super(delta)
	if not _playing:
		return
	_spawn_in -= delta
	if _to_spawn > 0 and _spawn_in <= 0.0:
		_to_spawn -= 1
		_spawn_in = maxf(1.35 - 0.25 * _wave, 0.7)
		_spawn_shadow()
	for i in range(_shadows.size() - 1, -1, -1):
		var entry: Dictionary = _shadows[i]
		var node: Node3D = entry.node
		var to := -node.position
		to.y = 0.0
		entry.phase = float(entry.phase) + delta * 3.0
		if to.length() < 0.9:
			_shadows.remove_at(i)
			node.queue_free()
			_hearts -= 1
			_cine.shake(0.1, 0.4)
			AudioManager.play(&"ab_dark")
			_show_info()
			if _hearts <= 0:
				_info.text = Loc.t("Темрява накрила вогонь. Ще раз!")
				_playing = false
				get_tree().create_timer(1.8, true).timeout.connect(func() -> void:
					if is_instance_valid(self):
						start())
				return
			continue
		var step: Vector3 = to.normalized() * float(SPEED[_wave]) * delta
		node.position += step
		node.position.y = sin(float(entry.phase)) * 0.06
		node.rotation.y = atan2(to.x, to.z)
	if _to_spawn <= 0 and _shadows.is_empty():
		_wave += 1
		if _wave >= WAVES.size():
			_finish(true)
			return
		_to_spawn = WAVES[_wave]
		_spawn_in = 1.2
		_show_info()

func _finish(won: bool) -> void:
	if success:
		return
	_playing = false
	success = won
	if not won:
		_done()
		return
	_info.visible = false
	_cine.begin(0.0)
	_cine.shot(Vector3(1.4, 2.0, -2.6), Vector3(0, 1.4, 0), Vector3(0.8, 1.8, -2.0), Vector3(0, 1.45, 0), 6.0, 40.0)
	await _cine.say("e_end")
	await _cine.fade(1.0, 0.8, Color(1.0, 0.85, 0.65))
	_done()
