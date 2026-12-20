class_name CutBase
extends Node3D

## База відеосцен прологу. Сцени знімаються з самої гри: запуск із --write-movie
## дає кадри (PNG) і звук (WAV) строго по таймеру, без залежності від швидкості ПК.
## Потім dev_scripts/cutscenes/encode.py збирає з них OGV для телефона.
##
## Нащадок перевизначає run() і пише сцену звичайним кодом:
##     use_zone("hall")
##     shot(from, look, to, look_to, 4.0, 40.0)
##     await wait(4.0)
## Усі await — ігровий час, тож зйомка завжди рівна, навіть якщо ПК гальмує.

const VIY_MODEL := "res://assets/models/story/viy.glb"

var cam: Camera3D
var env: Environment
var sun: DirectionalLight3D
var world_env: WorldEnvironment
var fx: EpicFx
var zones := {}
var field := {}
var court := {}
var hall := {}
var clock := 0.0
## Мова озвучки цього знімання: uk або en (аргумент після "--": lang=en).
var lang := "uk"
var fps := 30
## Куди писати timeline.json (аргумент out=...), і що вже записано.
var out_dir := ""
var timeline: Array = []
var titles: Array = []
var title_label: Label
var _voice_players: Array[AudioStreamPlayer] = []
var _duck_tween: Tween

var _cam_tween: Tween
var _from := Vector3.ZERO
var _look_from := Vector3.ZERO
var _to := Vector3.ZERO
var _look_to := Vector3.ZERO
var _fov_from := 40.0
var _fov_to := 40.0
var _roll_from := 0.0
var _roll_to := 0.0
var _shake := 0.0
var _shake_left := 0.0
var _shake_total := 0.1
var _hand := 0.0
var _fade: ColorRect
var _fade_tween: Tween
var _noise := FastNoiseLite.new()
var _punch := 0.0
var _punch_left := 0.0
var _punch_total := 0.3

func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("lang="):
			lang = arg.substr(5)
		elif arg.begins_with("fps="):
			fps = int(arg.substr(4))
		elif arg.begins_with("out="):
			out_dir = arg.substr(4)
	_noise.seed = 7
	_noise.frequency = 0.9
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	_make_environment()
	cam = Camera3D.new()
	cam.far = 400.0
	cam.near = 0.05
	cam.fov = 40.0
	add_child(cam)
	cam.current = true
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	fx = EpicFx.new()
	add_child(fx)
	fx.setup(sun, env)
	_build_zones()
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	await run()
	await get_tree().process_frame
	if out_dir != "":
		var file := FileAccess.open(out_dir + "/timeline.json", FileAccess.WRITE)
		file.store_string(JSON.stringify({"fps": fps, "frames": Engine.get_frames_drawn(), "lines": timeline, "titles": titles}, "\t"))
		file.close()
	get_tree().quit()

## Нащадок: сама сцена.
func run() -> void:
	pass

func _process(delta: float) -> void:
	clock += delta
	_apply_camera(delta)

# --- світ ---

func _make_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.09, 0.14)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.5, 0.66)
	env.ambient_light_energy = 1.25
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_light_color = Color(0.1, 0.16, 0.22)
	env.fog_density = 0.011
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.1
	env.glow_hdr_threshold = 1.0
	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	sun = DirectionalLight3D.new()
	sun.transform = Transform3D(Basis(Vector3(0.766, 0, -0.643), Vector3(-0.45, 0.714, -0.536), Vector3(0.459, 0.7, 0.547)), Vector3(0, 20, 0))
	sun.light_color = Color(0.66, 0.76, 1.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = false
	add_child(sun)

func _build_zones() -> void:
	for id: String in ["field", "court", "hall"]:
		var zone := Node3D.new()
		zone.name = id
		add_child(zone)
		zones[id] = zone
	field = PrologueWorld.field(zones.field)
	court = PrologueCourt.build(zones.court)
	hall = PrologueWorld.hall(zones.hall)

## Показати один майданчик із його світлом і туманом.
func use_zone(id: String) -> void:
	for key: String in zones:
		(zones[key] as Node3D).visible = key == id
	match id:
		"field":
			env.background_color = Color(0.07, 0.11, 0.23)
			env.fog_light_color = Color(0.13, 0.21, 0.36)
			env.fog_density = 0.007
			env.ambient_light_color = Color(0.56, 0.66, 0.92)
			env.ambient_light_energy = 1.35
			sun.light_color = Color(0.7, 0.8, 1.0)
			sun.light_energy = 1.35
		"court":
			env.background_color = Color(0.03, 0.025, 0.06)
			env.fog_light_color = Color(0.09, 0.08, 0.18)
			env.fog_density = 0.013
			env.ambient_light_color = Color(0.52, 0.56, 0.82)
			env.ambient_light_energy = 1.35
			sun.light_color = Color(0.72, 0.7, 1.0)
			sun.light_energy = 0.6
		"hall":
			env.background_color = Color(0.035, 0.022, 0.07)
			env.fog_light_color = Color(0.11, 0.07, 0.2)
			env.fog_density = 0.008
			env.ambient_light_color = Color(0.56, 0.56, 0.84)
			env.ambient_light_energy = 1.35
			sun.light_color = Color(0.8, 0.78, 1.0)
			sun.light_energy = 0.85
	StoryPerf.tune_lamps(get_tree())

# --- камера ---

## Плавний проїзд камери. Не чекає: далі пишемо await wait(секунди).
func shot(from: Vector3, look: Vector3, to: Vector3, look_to: Vector3, seconds: float,
		fov: float = 40.0, fov_end: float = -1.0, roll: float = 0.0, roll_end: float = 0.0, hand: float = 0.04) -> void:
	_from = from
	_look_from = look
	_to = to
	_look_to = look_to
	_fov_from = fov
	_fov_to = fov if fov_end < 0.0 else fov_end
	_roll_from = roll
	_roll_to = roll_end
	_hand = hand
	if _cam_tween != null:
		_cam_tween.kill()
	_cam_weight = 0.0
	_cam_tween = create_tween()
	_cam_tween.tween_property(self, "_cam_weight", 1.0, maxf(seconds, 0.01)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_apply_camera(0.0)

## Нерухомий кадр.
func still(from: Vector3, look: Vector3, fov: float = 40.0, roll: float = 0.0, hand: float = 0.03) -> void:
	shot(from, look, from, look, 0.01, fov, -1.0, roll, roll, hand)

## Повільний «дрейф» камери: тільки трохи зсунути й довести.
func drift(from: Vector3, look: Vector3, push: Vector3, seconds: float, fov: float = 40.0, fov_end: float = -1.0, look_push: Vector3 = Vector3.ZERO) -> void:
	shot(from, look, from + push, look + look_push, seconds, fov, fov_end)

var _cam_weight := 0.0

func _apply_camera(delta: float) -> void:
	var w := _cam_weight
	var pos := _from.lerp(_to, w)
	var target := _look_from.lerp(_look_to, w)
	var fov := lerpf(_fov_from, _fov_to, w)
	var roll := lerpf(_roll_from, _roll_to, w)
	# Легке «дихання» камери з рук і удар (shake/punch).
	var offset := Vector3(_noise.get_noise_2d(clock * 1.0, 0.0), _noise.get_noise_2d(clock * 1.0, 50.0), _noise.get_noise_2d(clock * 1.0, 99.0)) * _hand
	if _shake_left > 0.0:
		_shake_left = maxf(_shake_left - delta, 0.0)
		var amount := _shake * (_shake_left / _shake_total)
		offset += Vector3(_noise.get_noise_2d(clock * 25.0, 3.0), _noise.get_noise_2d(clock * 25.0, 8.0), _noise.get_noise_2d(clock * 25.0, 13.0)) * amount
	if _punch_left > 0.0:
		_punch_left = maxf(_punch_left - delta, 0.0)
		fov += _punch * (_punch_left / _punch_total)
	cam.global_position = pos + offset
	var forward := (target - cam.global_position)
	if forward.length() < 0.001:
		return
	cam.look_at(target, Vector3.UP)
	cam.rotate_object_local(Vector3.FORWARD, deg_to_rad(roll))
	cam.fov = fov

func shake(strength: float, seconds: float = 0.6) -> void:
	_shake = strength
	_shake_total = seconds
	_shake_left = seconds

## Різкий поштовх поля зору (позитивний — розширення, негативний — наїзд).
func punch(fov_kick: float, seconds: float = 0.3) -> void:
	_punch = fov_kick
	_punch_total = seconds
	_punch_left = seconds

## Глибина різкості (лише Forward+): що в фокусі й наскільки.
func focus(distance: float, blur: float = 0.1) -> void:
	var attributes := CameraAttributesPractical.new()
	attributes.dof_blur_far_enabled = true
	attributes.dof_blur_far_distance = distance
	attributes.dof_blur_far_transition = distance * 0.8
	attributes.dof_blur_near_enabled = true
	attributes.dof_blur_near_distance = maxf(distance * 0.5, 0.2)
	attributes.dof_blur_near_transition = distance * 0.3
	attributes.dof_blur_amount = blur
	cam.attributes = attributes

func unfocus() -> void:
	cam.attributes = null

# --- час, затемнення ---

func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, false).timeout

func fade_to(color: Color, seconds: float) -> void:
	if _fade_tween != null:
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(_fade, "color", color, maxf(seconds, 0.01))

func set_fade(color: Color) -> void:
	if _fade_tween != null:
		_fade_tween.kill()
	_fade.color = color

# --- актори ---

func make_actor(look: Dictionary, gear: Dictionary, at: Vector3, face: Vector3 = Vector3.INF, weapon: String = "") -> StoryActor:
	var body := StoryActor.character(look, gear)
	var actor := StoryActor.new()
	add_child(actor)
	actor.setup(body, 1.85)
	actor.global_position = at
	if face != Vector3.INF:
		actor.face(face, true)
	if weapon != "":
		var armed := StoryCast.weapon_of(weapon)
		if armed != null:
			var hero := HeroPool.get_def(armed.hero_id)
			HeroBuilder.attach_weapon(actor.model, hero, armed, &"hand_r", &"hand_l",
				HeroBuilder.character_grip(armed, false), HeroBuilder.character_left_hand(armed))
			HeroBuilder.setup_character_hands(actor.model, armed, false)
	return actor

func gear_for(family: String, tint: Color, helmet: bool = false) -> Dictionary:
	var gear := {}
	for slot: Array in [["helmet", "Head"], ["chest", "Body"], ["legs", "Legs"], ["boots", "Feet"]]:
		if slot[0] == "helmet" and not helmet:
			continue
		gear[slot[0]] = {"parts": [family + "_" + slot[1]], "tint": tint, "rarity": "epic"}
	return gear

func place_viy(at: Vector3) -> ViyBoss:
	var dummy := Node3D.new()
	add_child(dummy)
	var viy := ViyBoss.new()
	viy.prepare(dummy, load(VIY_MODEL) as PackedScene, 22000.0)
	add_child(viy)
	viy.global_position = at
	viy.finish_setup()
	viy.set_physics_process(false)
	viy.untargetable = true
	return viy

## Знімок поточного кадру (для перевірки композиції без запису відео).
func snap(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute("D:/RuneHorde_work/tmp/cap/snap")
	get_viewport().get_texture().get_image().save_png("D:/RuneHorde_work/tmp/cap/snap/%s.png" % name)


# --- звук ---

## Репліка озвучки. lang=none — голос не грається, лише записується в timeline.json
## (звук обох мов збирає encode.py, а гра за цим же списком показує субтитри).
func voice(line_id: String, female: bool = false, db: float = 0.0) -> float:
	var at := float(Engine.get_frames_drawn()) / float(fps)
	var length := slot(line_id, 0.0)
	timeline.append({"id": line_id, "t": snappedf(at, 0.01), "len": snappedf(length, 0.01), "db": db})
	if lang == "none":
		return length
	var path := StoryLines.voice_path_for(lang, line_id, female)
	if not ResourceLoader.exists(path):
		push_warning("немає голосу: " + path)
		return 0.0
	var player := AudioStreamPlayer.new()
	player.stream = load(path) as AudioStream
	player.volume_db = db
	player.bus = &"Master"
	add_child(player)
	player.play()
	player.finished.connect(player.queue_free)
	_voice_players.append(player)
	return player.stream.get_length()

## Тривалість репліки в довшій із двох мов (щоб відео вміщало обидві озвучки).
func slot(line_id: String, pad: float = 0.4) -> float:
	var longest := 0.0
	for code: String in ["uk", "en"]:
		var path := StoryLines.voice_path_for(code, line_id, false)
		if ResourceLoader.exists(path):
			longest = maxf(longest, (load(path) as AudioStream).get_length())
	return longest + pad

## Приглушити музику на час репліки й повернути.
func duck(db: float, seconds: float, hold: float = 0.0) -> void:
	var bus := AudioServer.get_bus_index(&"Music")
	if _duck_tween != null:
		_duck_tween.kill()
	_duck_tween = create_tween()
	_duck_tween.tween_method(func(v: float) -> void: AudioServer.set_bus_volume_db(bus, v), AudioServer.get_bus_volume_db(bus), db, 0.25)
	if hold > 0.0:
		_duck_tween.tween_interval(hold)
		_duck_tween.tween_method(func(v: float) -> void: AudioServer.set_bus_volume_db(bus, v), db, 0.0, seconds)

func sfx(event: StringName, db: float = 0.0, pitch: float = 1.0) -> void:
	AudioManager.play(event, -1.0, db, pitch)

func music(id: StringName, fade: float = 1.0) -> void:
	AudioManager.play_music(id, fade)

# --- істоти ---

## Модель чудовиська з готовою анімацією (для знімання все дозволено: натовп анімований повністю).
func monster(path: String, at: Vector3, yaw: float, clip: String = "Idle", speed: float = 1.0, scale_: float = 1.0, tint: Color = Color.WHITE) -> Node3D:
	var node := (load(path) as PackedScene).instantiate() as Node3D
	add_child(node)
	node.global_position = at
	node.rotation.y = yaw
	node.scale = Vector3.ONE * scale_
	if tint != Color.WHITE:
		for part: Node in node.find_children("*", "MeshInstance3D", true, false):
			var mesh := part as MeshInstance3D
			for i in mesh.get_surface_override_material_count():
				var source := mesh.get_active_material(i)
				if source is StandardMaterial3D:
					var copy := (source as StandardMaterial3D).duplicate() as StandardMaterial3D
					copy.albedo_color = copy.albedo_color * tint
					mesh.set_surface_override_material(i, copy)
	var players := node.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		var player := players[0] as AnimationPlayer
		if player.has_animation(clip):
			player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
			player.play(clip, 0.0, speed)
			player.seek(randf() * player.get_animation(clip).length, true)
	return node

func play_clip(node: Node3D, clip: String, speed: float = 1.0, blend: float = 0.2) -> void:
	var players := node.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return
	var player := players[0] as AnimationPlayer
	if player.has_animation(clip):
		player.play(clip, blend, speed)

## Земля розступається, істота виростає з-під землі.
func rise(node: Node3D, seconds: float, delay: float = 0.0, depth: float = 2.4) -> void:
	var top := node.position.y
	node.position.y = top - depth
	node.visible = false
	var tween := create_tween()
	tween.tween_interval(delay)
	tween.tween_callback(func() -> void: node.visible = true)
	tween.tween_property(node, "position:y", top, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func move_to(node: Node3D, to: Vector3, seconds: float, delay: float = 0.0, ease_: Tween.EaseType = Tween.EASE_IN_OUT) -> Tween:
	var tween := create_tween()
	if delay > 0.0:
		tween.tween_interval(delay)
	tween.tween_property(node, "global_position", to, seconds).set_trans(Tween.TRANS_SINE).set_ease(ease_)
	return tween


## Друг із варти (або сам герой) — готовий актор із зброєю: sviat, lada, severyn, warden.
func cast(who: String, at: Vector3, face: Vector3, clip: String = "Idle") -> StoryActor:
	var body := StoryCast.build(who)
	var actor := StoryActor.new()
	add_child(actor)
	actor.setup(body, 1.85)
	actor.global_position = at
	actor.face(face, true)
	actor.play(clip)
	return actor


## Назва фільму поверх чорного (вище за затемнення): з'являється, тримається, гасне.
func title(text: String, sub: String, seconds: float) -> void:
	titles.append({"text": text, "sub": sub, "t": snappedf(float(Engine.get_frames_drawn()) / float(fps), 0.01), "len": seconds})
	# Фінальний рендер (lang=none): напис малює гра (Film), щоб він був мовою гравця.
	if lang == "none":
		await wait(seconds)
		return
	var layer := CanvasLayer.new()
	layer.layer = 95
	add_child(layer)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.modulate.a = 0.0
	layer.add_child(box)
	var big := Label.new()
	big.text = text
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.add_theme_font_override("font", UiTheme.font(900))
	UiTheme.hud_text(big, 74, UiTheme.GOLD)
	box.add_child(big)
	var small := Label.new()
	small.text = sub
	small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.hud_text(small, 24, UiTheme.TEXT)
	box.add_child(small)
	var tween := create_tween()
	tween.tween_property(box, "modulate:a", 1.0, 0.9)
	tween.tween_interval(maxf(seconds - 1.8, 0.1))
	tween.tween_property(box, "modulate:a", 0.0, 0.9)
	await wait(seconds)
	layer.queue_free()
