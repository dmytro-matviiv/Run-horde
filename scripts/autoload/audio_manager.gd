extends Node

## Звук гри в одному місці. Записи — вільні бібліотеки CC0 (opengameart.org),
## зібрані в assets/audio:
##   sfx/<подія>_<n>.wav — по кілька варіантів на кожну подію (SoundBank.COUNTS);
##   amb/*.ogg — фонові петлі місцевості, music/*.ogg — музика.
##
## Щоб бій не перетворювався на кашу, у кожної події є правила (RULES): не
## частіше за gap секунд, не більше voices копій разом, а важливі звуки
## (рівень, смерть героя, бос) на мить притишують усе інше. Звуки зі світу
## (play_at) тихшають із відстанню від героя.

const SoundBank := preload("res://scripts/systems/sound_bank.gd")
const StoryBank := preload("res://scripts/systems/story_bank.gd")
const Map := preload("res://scripts/systems/sound_map.gd")

const SFX_PATH := "res://assets/audio/sfx/%s_%d.wav"
const AMB_PATH := "res://assets/audio/amb/%s.ogg"
const MUSIC_PATH := "res://assets/audio/music/%s.ogg"

const MUSIC_BUS := &"Music"
const SOUND_BUS := &"Sfx"
## Вибір гравця: увімкнені музика та звуки.
const SETTINGS_PATH := "user://audio.cfg"

const VOICES := 20
## Ближче NEAR — повна гучність, далі FAR — не чути.
const NEAR := 6.0
const FAR := 28.0
const FAR_DB := -20.0
const SILENT_DB := -60.0
## На скільки й наскільки стишується решта під важливий звук.
const DUCK_DB := -9.0
const DUCK_TIME := 1.2

## Старі назви, якими ще користується частина коду.
const ALIASES := {&"click": &"ui_click", &"purchase": &"buy", &"shoot": &"gun_shot",
	&"hit": &"hit_blunt", &"enemy_death": &"body_fall", &"hero_hurt": &"hurt_male",
	&"hero_death": &"death_male"}

## Правила: беруться всі префікси назви, від коротшого до довшого.
const RULES := {
	"": {"db": -9.0, "gap": 0.05, "voices": 3, "pitch": 0.06, "priority": false},
	"ui_": {"db": -14.0, "gap": 0.05, "voices": 2, "pitch": 0.02},
	"ui_error": {"db": -11.0, "gap": 0.35},
	"step_": {"db": -17.0, "gap": 0.14, "voices": 2, "pitch": 0.09},
	"step_armor": {"db": -26.0, "gap": 0.3, "voices": 1},
	"step_bear": {"db": -11.0},
	"swing_": {"db": -12.0, "gap": 0.08},
	"hit_": {"db": -11.0, "gap": 0.07, "pitch": 0.1},
	"hit_crit": {"db": -8.0, "gap": 0.12},
	"magic_hit_": {"db": -12.0, "gap": 0.09},
	"cast_": {"db": -11.0, "gap": 0.09},
	"bow_": {"db": -11.0, "gap": 0.08},
	"gun_": {"db": -11.0, "gap": 0.07},
	"arrow_hit": {"db": -11.0, "gap": 0.07},
	"bullet_hit": {"db": -13.0, "gap": 0.07},
	"claw_hit": {"db": -10.0, "gap": 0.08},
	"roll": {"db": -12.0, "gap": 0.2},
	"perfect_dodge": {"db": -8.0, "pitch": 0.0},
	"cry": {"db": -9.0, "gap": 0.4, "voices": 1},
	"whirl": {"db": -10.0, "gap": 0.3},
	"hurt_": {"db": -8.0, "gap": 0.7, "voices": 1},
	"hurt_body": {"db": -12.0},
	"death_": {"db": -4.0, "voices": 1, "priority": true, "pitch": 0.0},
	"body_fall": {"db": -11.0, "gap": 0.2},
	"level_up": {"db": -5.0, "voices": 1, "priority": true, "pitch": 0.0},
	"potion_": {"db": -8.0, "pitch": 0.03},
	"heal": {"db": -11.0, "gap": 0.6},
	"form_": {"db": -7.0, "gap": 0.5},
	"bear_attack": {"db": -10.0, "gap": 0.3},
	"wolf_attack": {"db": -10.0, "gap": 0.25},
	"ignite": {"db": -12.0, "gap": 1.0},
	"frozen": {"db": -10.0, "gap": 0.8},
	"stunned": {"db": -10.0, "gap": 0.8},
	"gold": {"db": -12.0, "gap": 0.1},
	"xp": {"db": -18.0, "gap": 0.09, "pitch": 0.12},
	"orb": {"db": -13.0, "gap": 0.1},
	"loot_common": {"db": -13.0, "gap": 0.2},
	"loot_rare": {"db": -9.0, "gap": 0.2},
	"loot_legendary": {"db": -5.0, "voices": 1, "priority": true, "pitch": 0.0},
	"pickup": {"db": -13.0, "gap": 0.1},
	"equip_": {"db": -8.0, "gap": 0.15, "pitch": 0.03},
	"unequip": {"db": -10.0, "gap": 0.15},
	"sell": {"db": -8.0},
	"buy": {"db": -8.0},
	"forge": {"db": -8.0, "pitch": 0.03},
	"talent_": {"db": -7.0, "gap": 0.1, "pitch": 0.02},
	"meta_upgrade": {"db": -8.0, "pitch": 0.02},
	"upgrade_pick": {"db": -8.0},
	"quest_": {"db": -8.0, "voices": 1, "pitch": 0.0},
	"quest_complete": {"db": -6.0, "priority": true},
	"dialog": {"db": -12.0, "gap": 0.2},
	"chest_open": {"db": -7.0, "gap": 0.3},
	"gate_": {"db": -7.0, "gap": 0.4},
	"portal": {"db": -8.0, "gap": 0.5},
	"teleport": {"db": -10.0, "gap": 0.3},
	"shrine": {"db": -7.0, "gap": 0.5},
	"spikes": {"db": -10.0, "gap": 0.2},
	"barrel": {"db": -6.0, "gap": 0.2},
	"explosion": {"db": -9.0, "gap": 0.12},
	"slam": {"db": -9.0, "gap": 0.15},
	"fire_burst": {"db": -10.0, "gap": 0.15},
	"ice_shatter": {"db": -10.0, "gap": 0.15},
	"lightning_strike": {"db": -9.0, "gap": 0.2},
	"sizzle": {"db": -13.0, "gap": 0.4, "voices": 2},
	"anvil": {"db": -12.0, "gap": 0.3},
	"voice_": {"db": -12.0, "gap": 0.3, "voices": 2},
	"enemy_swing": {"db": -15.0, "gap": 0.12, "voices": 2},
	"enemy_hit": {"db": -10.0, "gap": 0.15, "voices": 2},
	"shot_": {"db": -13.0, "gap": 0.1},
	"ab_": {"db": -10.0, "gap": 0.25, "voices": 2},
	"fuse": {"db": -10.0, "gap": 0.3},
	"boss_": {"db": -4.0, "gap": 1.5, "voices": 1, "priority": true, "pitch": 0.0},
	"boss_step": {"db": -10.0, "gap": 0.3, "priority": false},
	"birds": {"db": -19.0, "voices": 2, "pitch": 0.1},
	# Звуки прологу: удари, грім, серцебиття, наростання.
	"story_": {"db": -4.0, "gap": 0.1, "voices": 3, "pitch": 0.0},
	"story_crack": {"db": -2.0, "gap": 0.12, "voices": 3, "pitch": 0.06},
	"story_thunder": {"db": -3.0, "gap": 0.5, "voices": 2},
	"story_heart": {"db": -7.0, "gap": 0.2, "voices": 2},
	"story_impact": {"db": -1.0, "gap": 0.15, "voices": 2, "priority": true},
	"story_rumble": {"db": -3.0, "gap": 0.3, "voices": 2},
	"story_riser": {"db": -6.0, "gap": 0.5, "voices": 1},
}

## Музика за місцем: кілька треків — по черзі, один — петлею.
const MUSIC := {
	&"town": ["town_1", "town_2"],
	&"forest": ["forest"],
	&"dungeon": ["dungeon"],
	&"boss": ["boss_1", "boss_2"],
	# Свої теми окремим підземеллям (SoundMap.dungeon_music).
	&"dungeon_swamp": ["swamp"],
	&"dungeon_ice": ["ice"],
	&"dungeon_forge": ["battle_a"],
	&"dungeon_abyss": ["battle_b"],
	# Пролог: титульна тема, брама Ока, вихід Вія, два бойових шари, хор, барабани Орди.
	&"story_title": ["story_title"],
	&"story_gate": ["story_gate"],
	&"story_reveal": ["story_reveal"],
	&"story_battle1": ["story_battle1"],
	&"story_battle2": ["story_battle2"],
	&"story_choir": ["story_choir"],
	&"story_drums": ["story_drums"],
}
const MUSIC_DB := {&"town": -12.0, &"forest": -12.0, &"dungeon": -10.0, &"boss": -9.0,
	&"dungeon_swamp": -10.0, &"dungeon_ice": -10.0, &"dungeon_forge": -11.0, &"dungeon_abyss": -11.0,
	&"story_title": -7.0, &"story_gate": -8.0, &"story_reveal": -7.0, &"story_battle1": -8.0,
	&"story_battle2": -8.0, &"story_choir": -7.0, &"story_drums": -9.0}
## Ці теми звучать один раз і не повторюються (інші грають петлею).
const MUSIC_ONCE := [&"story_title", &"story_gate"]
const MUSIC_FADE := 1.6

## Фон місцевості: петля, її гучність і чи співають птахи.
const AMBIENT := {
	&"town": {"loop": "amb_wind", "db": -24.0, "birds": true},
	&"forest": {"loop": "amb_forest", "db": -15.0, "birds": true},
	&"snow": {"loop": "amb_wind", "db": -12.0},
	&"wind": {"loop": "amb_wind", "db": -15.0},
	&"cave": {"loop": "amb_cave", "db": -14.0},
	&"lava": {"loop": "amb_lava", "db": -14.0},
	&"water": {"loop": "amb_water", "db": -16.0},
	&"swamp": {"loop": "amb_water", "db": -19.0},
	&"storm": {"loop": "amb_storm", "db": -13.0},
}
const AMBIENT_FADE := 2.0

## Хто знає, по чому ступає герой: Callable(позиція) -> &"grass", &"stone"...
var surface_provider := Callable()

var _players: Array[AudioStreamPlayer] = []
var _playing: Array[StringName] = []   # яка подія на кожному голосі
var _priority: Array[bool] = []
var _started: Array[int] = []          # коли голос запущено (мс)
var _streams: Dictionary = {}          # подія -> Array[AudioStream]
var _rules: Dictionary = {}            # подія -> правило
var _last: Dictionary = {}             # подія -> мс останнього запуску
var _last_variant: Dictionary = {}     # подія -> індекс варіанта
var _warm: Array = []                  # що ще не довантажено
var _listener: WeakRef
var _duck_until := 0

var _music: Array[AudioStreamPlayer] = []
var _music_now := 0
var _music_id: StringName = &""
var _music_track: Dictionary = {}      # група -> номер наступного треку
var _music_on := true
var _sound_on := true
## Гучність від 0 до 1 (повзунки в налаштуваннях): окремо музика й решта звуків.
var _music_volume := 1.0
var _sound_volume := 1.0
var _music_tween: Tween
var _music_fade := MUSIC_FADE
## Окремий шар музики (барабани) поверх основної теми.
var _layer: AudioStreamPlayer
var _layer_tween: Tween

var _amb: Array[AudioStreamPlayer] = []
var _amb_now := 0
var _amb_id: StringName = &""
var _amb_tween: Tween
var _bird_left := 4.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # звук грає й на паузі
	_load_settings()
	# Дві окремі шини, щоб музику й звуки можна було вимикати нарізно.
	_make_bus(MUSIC_BUS)
	_make_bus(SOUND_BUS)
	_apply_volumes()
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		player.bus = SOUND_BUS
		add_child(player)
		_players.append(player)
		_playing.append(&"")
		_priority.append(false)
		_started.append(0)
	for i in 2:
		var music := AudioStreamPlayer.new()
		music.volume_db = SILENT_DB
		music.bus = MUSIC_BUS
		add_child(music)
		music.finished.connect(_on_music_finished.bind(music))
		_music.append(music)
		var ambient := AudioStreamPlayer.new()
		ambient.volume_db = SILENT_DB
		ambient.bus = SOUND_BUS
		add_child(ambient)
		_amb.append(ambient)
	_layer = AudioStreamPlayer.new()
	_layer.volume_db = SILENT_DB
	_layer.bus = MUSIC_BUS
	add_child(_layer)
	# Щоб у гущі бою сума звуків не "хрипіла".
	if AudioServer.get_bus_effect_count(0) == 0:
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	_warm = SoundBank.COUNTS.keys()
	play_music(&"town")
	# Будь-яка кнопка, що з'явиться в грі, сама почне клацати.
	get_tree().node_added.connect(_on_node_added)
	_connect_game.call_deferred()

func _connect_game() -> void:
	GameState.hero_leveled.connect(func(_level: int) -> void: play(&"level_up"))
	GameState.quest_message.connect(func(_text: String, completed: bool) -> void:
		play(&"quest_complete" if completed else &"quest_step"))

func _process(delta: float) -> void:
	# Потроху довантажуємо звуки, щоб перший удар у бою не чекав на диск.
	for i in 3:
		if _warm.is_empty():
			break
		_list(_warm.pop_back())
	if AMBIENT.get(_amb_id, {}).get("birds", false):
		_bird_left -= delta
		if _bird_left <= 0.0:
			_bird_left = randf_range(3.0, 9.0)
			play(&"birds", -1.0, randf_range(-6.0, 0.0))

# --- ефекти ---

## Програти подію. jitter < 0 — розкид висоти з правил; gain_db додається
## до гучності з правил, pitch — множник висоти.
func play(event: StringName, jitter: float = -1.0, gain_db: float = 0.0, pitch: float = 1.0) -> void:
	if event == &"":
		return
	event = ALIASES.get(event, event)
	var rule := _rule(event)
	var now := Time.get_ticks_msec()
	if now - int(_last.get(event, -100000)) < int(float(rule.gap) * 1000.0):
		return
	if _count(event) >= int(rule.voices):
		return
	var list := _list(event)
	if list.is_empty():
		return
	_last[event] = now
	var index := randi() % list.size()
	if list.size() > 1 and index == int(_last_variant.get(event, -1)):
		index = (index + 1) % list.size()
	_last_variant[event] = index
	var priority: bool = rule.priority
	if priority:
		_duck(now)
	var voice := _take_voice()
	var player := _players[voice]
	_playing[voice] = event
	_priority[voice] = priority
	_started[voice] = now
	var spread: float = jitter if jitter >= 0.0 else float(rule.pitch)
	player.stream = list[index]
	player.pitch_scale = maxf(pitch * (1.0 + randf_range(-spread, spread)), 0.05)
	player.volume_db = float(rule.db) + gain_db + (DUCK_DB if not priority and now < _duck_until else 0.0)
	player.play()

## Подія в точці світу: далекі тихші, зовсім далекі не грають.
func play_at(event: StringName, position: Vector3, gain_db: float = 0.0, pitch: float = 1.0) -> void:
	var node := _listener.get_ref() as Node3D if _listener != null else null
	if node != null and node.is_inside_tree():
		var distance := Vector2(position.x - node.global_position.x, position.z - node.global_position.z).length()
		if distance >= FAR:
			return
		gain_db += FAR_DB * clampf((distance - NEAR) / (FAR - NEAR), 0.0, 1.0)
	play(event, -1.0, gain_db, pitch)

## Подія за seconds секунд (ковток після пробки, удар після замаху).
func play_later(seconds: float, event: StringName, gain_db: float = 0.0, pitch: float = 1.0) -> void:
	get_tree().create_timer(seconds, true, false, true).timeout.connect(play.bind(event, -1.0, gain_db, pitch))

## Герой — вухо гри для play_at.
func set_listener(node: Node3D) -> void:
	_listener = weakref(node)

## По чому зараз ступає герой.
func surface_at(position: Vector3) -> StringName:
	if surface_provider.is_valid():
		return surface_provider.call(position)
	return &"stone"

func _rule(event: StringName) -> Dictionary:
	var cached: Variant = _rules.get(event)
	if cached != null:
		return cached
	var title := String(event)
	var keys: Array = RULES.keys().filter(func(key: String) -> bool: return not key.is_empty() and title.begins_with(key))
	keys.sort_custom(func(a: String, b: String) -> bool: return a.length() < b.length())
	var rule: Dictionary = (RULES[""] as Dictionary).duplicate()
	for key: String in keys:
		rule.merge(RULES[key], true)
	_rules[event] = rule
	return rule

func _list(event: StringName) -> Array:
	var cached: Variant = _streams.get(event)
	if cached != null:
		return cached
	var list: Array = []
	for i in int(SoundBank.COUNTS.get(event, StoryBank.COUNTS.get(event, 0))):
		var stream := load(SFX_PATH % [event, i + 1]) as AudioStream
		if stream != null:
			list.append(stream)
	_streams[event] = list
	return list

func _count(event: StringName) -> int:
	var count := 0
	for i in VOICES:
		if _playing[i] == event and _players[i].playing:
			count += 1
	return count

## Вільний голос, а якщо всі зайняті — найдавніший звичайний.
func _take_voice() -> int:
	var oldest := -1
	for i in VOICES:
		if not _players[i].playing:
			return i
		if not _priority[i] and (oldest < 0 or _started[i] < _started[oldest]):
			oldest = i
	return maxi(oldest, 0)

## Важливий звук: усе, що вже грає, і музика стихають.
func _duck(now: int) -> void:
	var already := now < _duck_until
	_duck_until = now + int(DUCK_TIME * 1000.0)
	if already:
		return
	for i in VOICES:
		if _players[i].playing and not _priority[i]:
			_players[i].volume_db += DUCK_DB
	var music := _music[_music_now]
	if music.playing and (_music_tween == null or not _music_tween.is_running()):
		var target: float = MUSIC_DB.get(_music_id, -12.0)
		_music_tween = create_tween()
		_music_tween.tween_property(music, "volume_db", target + DUCK_DB, 0.15)
		_music_tween.tween_interval(DUCK_TIME)
		_music_tween.tween_property(music, "volume_db", target, 0.8)

# --- вимикачі ---

func is_music_enabled() -> bool:
	return _music_on

func is_sound_enabled() -> bool:
	return _sound_on

func get_music_volume() -> float:
	return _music_volume

func get_sound_volume() -> float:
	return _sound_volume

## Повзунок музики: 0 — вимкнено зовсім, далі — тихіше/гучніше. Файл не
## пишемо щокадру перетягування — це робить save_settings() у кінці жесту.
func set_music_volume(value: float) -> void:
	_music_volume = clampf(value, 0.0, 1.0)
	_apply_volumes()
	if (_music_volume > 0.001) != _music_on:
		set_music_enabled(_music_volume > 0.001)

func set_sound_volume(value: float) -> void:
	_sound_volume = clampf(value, 0.0, 1.0)
	_sound_on = _sound_volume > 0.001
	_apply_volumes()

func save_settings() -> void:
	_save_settings()

func _apply_volumes() -> void:
	var music_bus := AudioServer.get_bus_index(MUSIC_BUS)
	var sound_bus := AudioServer.get_bus_index(SOUND_BUS)
	AudioServer.set_bus_volume_db(music_bus, linear_to_db(maxf(_music_volume, 0.001)))
	AudioServer.set_bus_volume_db(sound_bus, linear_to_db(maxf(_sound_volume, 0.001)))
	AudioServer.set_bus_mute(sound_bus, not _sound_on)

## Звуки — це все, крім музики: ефекти, голоси, кроки, фон місцевості, меню.
func set_sound_enabled(enabled: bool) -> void:
	_sound_on = enabled
	if enabled and _sound_volume <= 0.001:
		_sound_volume = 1.0
	_apply_volumes()
	_save_settings()

func _make_bus(title: StringName) -> int:
	var index := AudioServer.get_bus_index(title)
	if index < 0:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, title)
		AudioServer.set_bus_send(index, &"Master")
	return index

func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	_music_on = config.get_value("audio", "music", true)
	_sound_on = config.get_value("audio", "sound", true)
	# Старі збереження знали лише «увімкнено/вимкнено»: це 100 % чи 0 %.
	_music_volume = clampf(float(config.get_value("audio", "music_volume", 1.0 if _music_on else 0.0)), 0.0, 1.0)
	_sound_volume = clampf(float(config.get_value("audio", "sound_volume", 1.0 if _sound_on else 0.0)), 0.0, 1.0)
	_music_on = _music_volume > 0.001
	_sound_on = _sound_volume > 0.001

## Окремий файл: settings.cfg переписує PerfSettings.
func _save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("audio", "music", _music_on)
	config.set_value("audio", "sound", _sound_on)
	config.set_value("audio", "music_volume", _music_volume)
	config.set_value("audio", "sound_volume", _sound_volume)
	config.save(SETTINGS_PATH)

# --- музика ---

func set_music_enabled(enabled: bool) -> void:
	_music_on = enabled
	if enabled and _music_volume <= 0.001:
		_music_volume = 1.0
		_apply_volumes()
	_save_settings()
	var player := _music[_music_now]
	if enabled and not player.playing and player.stream != null:
		player.volume_db = MUSIC_DB.get(_music_id, -12.0)
		player.play()
	elif not enabled:
		if _music_tween != null:
			_music_tween.kill()
		for music in _music:
			music.stop()
		_layer.stop()

## Перемикає музику плавним переходом. Та сама група не перезапускається.
func play_music(id: StringName, fade_time: float = MUSIC_FADE) -> void:
	if id == _music_id or not MUSIC.has(id):
		return
	_music_id = id
	_music_fade = fade_time
	_start_track(true)

## Музика стихає й зупиняється (пауза перед ударом, обрив теми).
func stop_music(fade_time: float = 1.0) -> void:
	_music_id = &""
	if _music_tween != null:
		_music_tween.kill()
	_music_tween = create_tween().set_parallel(true)
	for music in _music:
		if music.playing:
			_music_tween.tween_property(music, "volume_db", SILENT_DB, maxf(fade_time, 0.01))
	_music_tween.chain().tween_callback(func() -> void:
		for music in _music:
			if music.volume_db <= SILENT_DB + 0.5:
				music.stop())

## Додатковий шар (барабани) поверх теми: з'являється плавно й так само зникає.
func play_layer(id: StringName, db: float = -10.0, fade_time: float = 2.0) -> void:
	if not _music_on:
		return
	var stream := load(MUSIC_PATH % id) as AudioStreamOggVorbis
	if stream == null:
		return
	stream.loop = true
	if _layer_tween != null:
		_layer_tween.kill()
	if _layer.stream != stream or not _layer.playing:
		_layer.stream = stream
		_layer.volume_db = SILENT_DB
		_layer.play()
	_layer_tween = create_tween()
	_layer_tween.tween_property(_layer, "volume_db", db, maxf(fade_time, 0.01))

func stop_layer(fade_time: float = 1.5) -> void:
	if not _layer.playing:
		return
	if _layer_tween != null:
		_layer_tween.kill()
	_layer_tween = create_tween()
	_layer_tween.tween_property(_layer, "volume_db", SILENT_DB, maxf(fade_time, 0.01))
	_layer_tween.tween_callback(_layer.stop)

func current_music() -> StringName:
	return _music_id

func _start_track(fade: bool) -> void:
	var tracks: Array = MUSIC[_music_id]
	var index := int(_music_track.get(_music_id, randi() % tracks.size()))
	_music_track[_music_id] = (index + 1) % tracks.size()
	var stream := load(MUSIC_PATH % tracks[index % tracks.size()]) as AudioStreamOggVorbis
	if stream == null:
		return
	stream.loop = tracks.size() == 1 and not MUSIC_ONCE.has(_music_id)
	if _music_tween != null:
		_music_tween.kill()
	var old := _music[_music_now]
	_music_now = 1 - _music_now
	var player := _music[_music_now]
	player.stop()
	player.stream = stream
	if not _music_on:
		return
	var target: float = MUSIC_DB.get(_music_id, -12.0)
	player.volume_db = SILENT_DB if fade and old.playing else target
	player.play()
	if not old.playing:
		return
	_music_tween = create_tween().set_parallel(true)
	_music_tween.tween_property(player, "volume_db", target, _music_fade).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_music_tween.tween_property(old, "volume_db", SILENT_DB, _music_fade).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_music_tween.chain().tween_callback(old.stop)

func _on_music_finished(player: AudioStreamPlayer) -> void:
	if player == _music[_music_now] and _music_on and _music_id != &"" and not MUSIC_ONCE.has(_music_id):
		_start_track(false)

# --- фон місцевості ---

## &"" — тиша (меню); інакше ключ AMBIENT.
func set_ambient(id: StringName) -> void:
	if id == _amb_id:
		return
	_amb_id = id
	if _amb_tween != null:
		_amb_tween.kill()
	var old := _amb[_amb_now]
	_amb_now = 1 - _amb_now
	var player := _amb[_amb_now]
	player.stop()
	_amb_tween = create_tween().set_parallel(true)
	_amb_tween.tween_property(old, "volume_db", SILENT_DB, AMBIENT_FADE)
	var info: Dictionary = AMBIENT.get(id, {})
	if info.has("loop"):
		var stream := load(AMB_PATH % info.loop) as AudioStreamOggVorbis
		if stream != null:
			stream.loop = true
			player.stream = stream
			player.volume_db = SILENT_DB
			player.play()
			_amb_tween.tween_property(player, "volume_db", float(info.db), AMBIENT_FADE)
	_amb_tween.chain().tween_callback(old.stop)

# --- кнопки ---

## Звук кнопки: свій у метаданих "sfx" (&"" — тиха), інакше за видом.
func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		if int(node.get_meta(&"sfx_hooked", 0)) != node.get_instance_id():
			node.set_meta(&"sfx_hooked", node.get_instance_id())
			(node as BaseButton).pressed.connect(_on_button_pressed.bind(node))
	elif node is TabBar:
		if not (node as TabBar).tab_clicked.is_connected(_on_tab_clicked):
			(node as TabBar).tab_clicked.connect(_on_tab_clicked)

func _on_tab_clicked(_tab: int) -> void:
	play(&"ui_toggle")

func _on_button_pressed(button: BaseButton) -> void:
	if not is_instance_valid(button):
		return
	if button.has_meta(&"sfx"):
		var custom: StringName = button.get_meta(&"sfx")
		if custom != &"":
			play(custom)
		return
	var text := (button as Button).text.strip_edges() if button is Button else ""
	var title := String(button.name)
	if button.toggle_mode:
		play(&"ui_toggle")
	elif text in ["✕", "×", "X", "x"] or text.begins_with("Закрити") or text.begins_with("Назад") \
			or text.begins_with("←") or title.containsn("close") or title.containsn("back"):
		play(&"ui_close")
	else:
		play(&"ui_click")
