extends Node3D
class_name HavenNpc

## Житель Прихистку: модель (зібрана npc_builder), ім'я над головою,
## позначка квесту ("!" — є завдання, "?" — можна здати), зона розмови.
## Коли герой поруч — обертається до нього й киває; відійшов — повертається
## до своєї справи (своя анімація: кує, тримає ліхтар, спирається на ятку).

signal player_near(npc: HavenNpc)
signal player_left(npc: HavenNpc)

## Ролі: ім'я, що робить, напис дії, перші слова (вони ж — пояснення для
## новачка, що тут можна зробити).
const ROLES := {
	&"elder": {"name": "Старійшина Боримир", "with": "зі Старійшиною Боримиром", "to": "до Старійшини Боримира",
		"action": "", "button": "",
		"line": "Прихисток завжди радий мандрівникам. Тут ти відпочинеш, підготуєшся — і знову рушиш у підземелля."},
	&"mentor": {"name": "Наставниця Горислава", "with": "з Наставницею Гориславою", "to": "до Наставниці Горислави",
		"action": "heroes", "button": "Обрати героя", "action2": "talents", "button2": "Таланти",
		"line": "Ласкаво прошу в казарму! Тут стоїть спорядження мечника, танка, мага, лучника й друїда, а в колі можна тренувати таланти. Ким ти є — вирішує зброя в руках."},
	&"smith": {"name": "Коваль Ратибор", "with": "з Ковалем Ратибором", "to": "до Коваля Ратибора",
		"action": "weapons", "button": "Зброя",
		"line": "Заходь, горн гарячий! Добра зброя — половина перемоги: кую, гартую й даю обрати, з чим іти в бій."},
	&"sage": {"name": "Мудрець Велимир", "with": "з Мудрецем Велимиром", "to": "до Мудреця Велимира",
		"action": "talents", "button": "Таланти",
		"line": "Золото, здобуте в підземеллях, я перетворюю на силу. Тут прокачуються таланти твого героя."},
	&"auctioneer": {"name": "Аукціоніст Твердислав", "with": "з Аукціоністом Твердиславом", "to": "до Аукціоніста Твердислава",
		"action": "auction", "button": "Аукціон",
		"line": "Аукціон Прихистку відчинено! Купуй речі від інших, виставляй свої — торгуємо чесно."},
	&"alchemist": {"name": "Зіллярка Чеслава", "with": "із Зілляркою Чеславою", "to": "до Зіллярки Чеслави",
		"action": "potions", "button": "Зілля",
		"line": "Зілля свіжі, щойно з казана! Зцілення, мана, прудкість, сила й кам'яна шкіра — кращі для досвідченіших."},
	&"merchant": {"name": "Торговка Милава", "with": "з Торговкою Милавою", "to": "до Торговки Милави",
		"action": "shop", "button": "Крамниця",
		"line": "Геми, скрині, набори — у мене є все, що допоможе в дорозі. Заходь частіше!"},
	# Вартові на брамах (gate_0, gate_1…): показують дорогу до торгівців.
	&"gate": {"name": "Вартовий брами", "with": "з вартовим", "to": "до вартового", "action": "", "button": "",
		"line": "Стій, друже! Шукаєш когось із торгівців? Скажи — і я покажу дорогу.", "directions": true},
	# Жителі відкритого світу: стоять поза містом, у кожного свої завдання.
	&"guard": {"name": "Вартовий Ждан", "with": "з Вартовим Жданом", "to": "до Вартового Ждана", "action": "", "button": "",
		"line": "Брама Прихистку відчинена для чесних людей. Тримайся доріг — за мурами неспокійно.", "asks_way": true},
	&"shepherd": {"name": "Пастух Яромир", "with": "з Пастухом Яромиром", "to": "до Пастуха Яромира", "action": "", "button": "",
		"line": "Мої альпаки — найлагідніші на всю долину. Тільки вовків вони чомусь не люблять."},
	&"farmer": {"name": "Фермер Горазд", "with": "з Фермером Гораздом", "to": "до Фермера Горазда", "action": "", "button": "",
		"line": "Земля тут добра, якби не круки та кабани. Заходь, коли матимеш час."},
	&"miller": {"name": "Мірошник Будимир", "with": "з Мірошником Будимиром", "to": "до Мірошника Будимира", "action": "", "button": "",
		"line": "Вітряк крутиться — значить, світ живий. Поки вітер дме, борошно буде."},
	&"lord": {"name": "Пан Всеволод", "with": "з Паном Всеволодом", "to": "до Пана Всеволода", "action": "", "button": "",
		"line": "Мій маєток бачив кращі часи. Дорога небезпечна, а дочка — моя єдина радість."},
	&"daughter": {"name": "Звенислава", "with": "з Звениславою", "to": "до Звенислави", "action": "", "button": "",
		"line": "Я нікуди без тебе не піду. Тільки не залишай мене, будь ласка."},
	&"hunter": {"name": "Мисливець Лютобор", "with": "з Мисливцем Лютобором", "to": "до Мисливця Лютобора", "action": "", "button": "",
		"line": "Ліс повен звіра й клопоту. Хто слухає ліс, той повертається додому."},
	&"druid": {"name": "Друїдка Велеслава", "with": "з Друїдкою Велеславою", "to": "до Друїдки Велеслави", "action": "", "button": "",
		"line": "Кожне дерево тут пам'ятає мене. Іди тихо, друже, і ліс тебе не скривдить."},
	&"foreman": {"name": "Десятник Ратмир", "with": "з Десятником Ратмиром", "to": "до Десятника Ратмира", "action": "", "button": "",
		"line": "Камінь не любить поспіху. Але й понад план стояти не можна."},
	&"gravedigger": {"name": "Гробар Некрас", "with": "з Гробарем Некрасом", "to": "до Гробаря Некраса", "action": "", "button": "",
		"line": "Тридцять років я доглядаю це місце. Тут тихо — чи, радше, було тихо."},
	&"mykola": {"name": "Гробар Третяк", "with": "з Третяком", "to": "до Третяка", "action": "", "button": "",
		"line": "Досі чую той стукіт, як заплющу очі. Але вже не копаю, де не просять."},
	&"boy": {"name": "Хлопчик Мирко", "with": "з Мирком", "to": "до Мирка", "action": "", "button": "",
		"line": "Я щодня читаю імена. Щоб вони не забулись.", "scale": 0.68},
	&"witch": {"name": "Відьма Мара", "with": "з Відьмою Марою", "to": "до Відьми Мари", "action": "", "button": "",
		"line": "Не лякайся, любий, я не кусаюсь. Хіба що ти зірвеш мою траву без питання."},
	&"captain": {"name": "Сотник Ростислав", "with": "з Сотником Ростиславом", "to": "до Сотника Ростислава", "action": "", "button": "",
		"line": "Тут кордон. За цією лінією — лише ті, хто вміє стояти насмерть."},
}

const TALK_RADIUS := 3.4
const TURN_SPEED := 5.0
## Позначка завдання над головою (як в Albion): золотий «!» — є нове, золоте «?» — можна здати, сріблясте «?» — взято, ще не готово.
const MARK_GOLD := Color(1.0, 0.8, 0.12)
const MARK_SILVER := Color(0.78, 0.82, 0.9)
## Значок висить НАД іменем жителя (ім'я на 2.25), не поверх нього.
const MARK_Y := 3.35

static var _glow_tex: Texture2D

var id: StringName
var info: Dictionary
var _model: Node3D
var _player_anim: AnimationPlayer
var _idle_anim := ""
var _home_yaw := 0.0
var _mark: Label3D
var _glow: Sprite3D
var _player: Node3D
var _near := false
## Супровід: житель іде за героєм, тож сам не повертається до свого місця й не вітається.
var controlled := false
## Чи жителя видно на екрані: поза кадром анімація стоїть (телефону не
## треба рахувати кістки тих, кого гравець не бачить).
var _on_screen: VisibleOnScreenNotifier3D

static func create(npc_id: StringName, scene: PackedScene) -> HavenNpc:
	var npc := HavenNpc.new()
	npc.id = npc_id
	var role: StringName = &"gate" if WorldNpcs.is_gate(npc_id) else npc_id
	npc.info = ROLES.get(role, {"name": String(npc_id), "action": "", "button": "", "line": ""})
	npc._model = scene.instantiate()
	# Дитина — та сама будова, лише менша.
	npc._model.scale *= float(npc.info.get("scale", 1.0))
	npc.add_child(npc._model)
	return npc

func _ready() -> void:
	add_to_group(&"clickable")
	name = "Npc_%s" % id
	_home_yaw = rotation.y
	_player_anim = _model.find_children("*", "AnimationPlayer", true, false)[0]
	_idle_anim = String(_model.get_meta(&"idle_anim", ""))
	if _idle_anim != "":
		_player_anim.play(_idle_anim)
		# Щоб сусіди не рухались в унісон.
		_player_anim.seek(randf() * 2.0, true)
	_player_anim.animation_finished.connect(_on_animation_finished)
	var label := Label3D.new()
	label.text = info.name
	label.font_size = 96
	label.pixel_size = 0.005
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.modulate = Color(1, 0.93, 0.7)
	label.outline_size = 22
	label.outline_modulate = Color(0, 0, 0, 0.8)
	label.position = Vector3(0, 2.25, 0)
	label.visibility_range_end = 18.0
	add_child(label)
	_mark = Label3D.new()
	_mark.add_to_group(&"quest_mark")
	_mark.font_size = 210
	_mark.pixel_size = 0.0065
	_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark.no_depth_test = true
	_mark.shaded = false
	_mark.modulate = MARK_GOLD
	_mark.outline_size = 40
	_mark.outline_modulate = Color(0.22, 0.1, 0.0, 1.0)
	_mark.render_priority = 2
	_mark.outline_render_priority = 1
	_mark.position = Vector3(0, MARK_Y, 0)
	add_child(_mark)
	# м'яке сяйво позаду значка
	_glow = Sprite3D.new()
	_glow.texture = _glow_texture()
	_glow.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_glow.no_depth_test = true
	_glow.shaded = false
	_glow.pixel_size = 0.01
	_glow.render_priority = 0
	_glow.position = Vector3(0, 0.05, 0)
	_mark.add_child(_glow)
	var bob := _mark.create_tween().set_loops()
	bob.tween_property(_mark, "position:y", MARK_Y + 0.16, 0.6).set_trans(Tween.TRANS_SINE)
	bob.tween_property(_mark, "position:y", MARK_Y, 0.6).set_trans(Tween.TRANS_SINE)
	refresh_mark()
	_on_screen = VisibleOnScreenNotifier3D.new()
	_on_screen.aabb = AABB(Vector3(-0.9, 0.0, -0.9), Vector3(1.8, 2.3, 1.8))
	add_child(_on_screen)

func set_player(player: Node3D) -> void:
	_player = player

## Радіальна пляма для сяйва (одна на всіх жителів).
static func _glow_texture() -> Texture2D:
	if _glow_tex == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, 0.85))
		gradient.set_color(1, Color(1, 1, 1, 0.0))
		var tex := GradientTexture2D.new()
		tex.gradient = gradient
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 96
		tex.height = 96
		_glow_tex = tex
	return _glow_tex

## «!» — у цього жителя є нове завдання, «?» — є що здати (золоте) або ще не виконано (сріблясте).
func refresh_mark() -> void:
	var kind := ""
	if not QuestBook.ready_for(id).is_empty():
		kind = "ready"
	elif not QuestBook.available_for(id).is_empty():
		kind = "new"
	elif not QuestBook.pending_for(id).is_empty():
		kind = "wait"
	_mark.visible = kind != ""
	match kind:
		"ready":
			_mark.text = "?"
			_mark.modulate = MARK_GOLD
			_glow.modulate = Color(1.0, 0.75, 0.1, 0.6)
		"new":
			_mark.text = "!"
			_mark.modulate = MARK_GOLD
			_glow.modulate = Color(1.0, 0.75, 0.1, 0.6)
		"wait":
			_mark.text = "?"
			_mark.modulate = MARK_SILVER
			_glow.modulate = Color(0.8, 0.85, 1.0, 0.3)

func _process(delta: float) -> void:
	var visible_now := _on_screen.is_on_screen()
	if _player_anim.active != visible_now:
		_player_anim.active = visible_now
	PerfSettings.animate_half(_player_anim, delta)
	if _player == null or controlled:
		return
	var offset := _player.global_position - global_position
	offset.y = 0.0
	var near := offset.length() < TALK_RADIUS
	if near != _near:
		_near = near
		if near:
			player_near.emit(self)
			_greet()
		else:
			player_left.emit(self)
	# Поруч — дивиться на героя; ні — на своє місце.
	var target := atan2(offset.x, offset.z) if near else _home_yaw
	rotation.y = lerp_angle(rotation.y, target, minf(delta * TURN_SPEED, 1.0))

## Увімкнути рух із набору (йде, стоїть): якщо такого кліпу в моделі немає — лишається як було.
func play_clip(clip: String, blend: float = 0.25) -> void:
	if _player_anim != null and _player_anim.has_animation(clip) and _player_anim.current_animation != clip:
		_player_anim.play(clip, blend)

## Кивнути при зустрічі й повернутись до своєї справи.
func _greet() -> void:
	if _player_anim.has_animation("Yes"):
		_player_anim.play("Yes", 0.2)

func _on_animation_finished(anim_name: StringName) -> void:
	if anim_name == &"Yes" and _idle_anim != "":
		_player_anim.play(_idle_anim, 0.3)
