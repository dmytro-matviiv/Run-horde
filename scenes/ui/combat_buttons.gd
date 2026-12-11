extends Control

## Бойові кнопки в правому нижньому куті, під великим пальцем:
##   велика  — удар (утримання б'є серією, поки є ціль);
##   ліворуч — перекат;
##   вище    — здібності ГЕРОЯ, скільки їх у нього є;
##   далі ліворуч — кружечок зілля з комірки (Potions).
##
## Кнопки здібностей будуються з того, кого обрав гравець: у вартової це
## "Вихор" і "Лють", у руновода — "Рунна Нова". Код кнопок про героїв
## нічого не знає — усе бере з player.get_skills().
##
## Права половина екрана й далі крутить камеру — кнопки забирають собі
## лише дотики, що припали точно на них.

const ATTACK_RADIUS := 64.0
const SMALL_RADIUS := 42.0
## Перекат більший за кнопки здібностей і ловить дотик ще ширше
## (hit_scale): у бою по ньому тиснуть наосліп.
const DODGE_RADIUS := 52.0
const DODGE_HIT_SCALE := 1.35
const MARGIN := 34.0
const POTION_RADIUS := 36.0
## Місця для 3 і більше кнопок здібностей відносно кнопки удару (зліва направо). Дуга тут не годиться:
## ліва кнопка з підписом лягала на «Перекат». Перевіряє проба dev_scripts/ui/buttons_probe.
const SKILL_SLOTS := {
	3: [Vector2(-196, -108), Vector2(-100, -146), Vector2(4, -162)],
	4: [Vector2(-272, -26), Vector2(-196, -114), Vector2(-100, -148), Vector2(4, -164)],
	5: [Vector2(-290, -138), Vector2(-272, -26), Vector2(-196, -114), Vector2(-100, -150), Vector2(4, -166)],
}

var _player: Node
var _attack: CombatButton
var _dodge: CombatButton
var _skill_buttons: Array[CombatButton] = []
var _skills: Array = []
var _potion: CombatButton
var _potion_note: Label
var _potion_note_left := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_layout)
	get_viewport().size_changed.connect(_layout)

func setup(player: Node) -> void:
	_player = player
	# Зі стволом у руках кнопка удару стає кнопкою вогню, з посохом —
	# кнопкою чар.
	var ranged: bool = _player.is_ranged()
	var icon := "gun" if ranged else "attack"
	if _player.is_caster():
		icon = {"rune": "book", "cards": "cards"}.get(_player.weapon_def.spell, "staff")
	_attack = _make_button(icon, ATTACK_RADIUS, "", Color(0.98, 0.72, 0.25))
	_dodge = _make_button("dodge", DODGE_RADIUS, "Перекат", Color(0.6, 0.9, 1.0))
	_dodge.hit_scale = DODGE_HIT_SCALE
	_attack.pressed_down.connect(func() -> void: _player.set_attack_held(true))
	_attack.released.connect(func() -> void: _player.set_attack_held(false))
	_dodge.pressed_down.connect(func() -> void: _player.dodge())
	_potion = _make_button("potion", POTION_RADIUS, "Зілля", Color(0.55, 0.95, 0.6))
	_potion.pressed_down.connect(_on_potion_pressed)
	_potion_note = Label.new()
	UiTheme.hud_text(_potion_note, 15, Color(1.0, 0.86, 0.6))
	_potion_note.add_theme_constant_override("outline_size", 6)
	_potion_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_potion_note.size = Vector2(340, 22)
	_potion_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_potion_note.visible = false
	add_child(_potion_note)

	_build_skill_buttons()
	if _player.has_signal("skills_changed"):
		_player.skills_changed.connect(_on_skills_changed)

func _on_potion_pressed() -> void:
	var problem: String = _player.drink_potion()
	if problem != "":
		AudioManager.play(&"ui_error")
	if not problem.is_empty():
		_potion_note.text = problem
		_potion_note.visible = true
		_potion_note_left = 1.8

func _on_skills_changed() -> void:
	for button in _skill_buttons:
		button.queue_free()
	_skill_buttons.clear()
	_build_skill_buttons()

func _build_skill_buttons() -> void:
	_skills = _player.get_skills()
	for index in _skills.size():
		var skill: HeroSkill3D = _skills[index]
		var button := _make_button(skill.icon_kind, SMALL_RADIUS, skill.title, skill.color)
		# Своя іконка здібності важливіша за загальну картинку її виду.
		var own_icon := ArtSlots.skill_icon(skill.id)
		if own_icon != null:
			button.icon_texture = own_icon
		button.pressed_down.connect(func() -> void: _player.use_skill(index))
		_skill_buttons.append(button)
	_layout()
	# Розмір екрана остаточно відомий лише після першого кадру розкладки.
	_layout.call_deferred()

func _make_button(icon_kind: String, radius: float, caption: String, accent: Color) -> CombatButton:
	var button := CombatButton.new()
	button.icon_kind = icon_kind
	# Своя картинка з assets/ui/icons/combat/<вид>.png, якщо її поклали.
	button.icon_texture = ArtSlots.combat_icon(icon_kind)
	button.radius = radius
	button.caption = caption
	button.accent = accent
	add_child(button)
	return button

func _layout() -> void:
	if _attack == null:
		return
	# Кнопки ставимо від правого нижнього кута ЕКРАНА, а не від власного
	# розміру вузла: той на старті ще може бути нульовим.
	var area := get_viewport_rect().size
	var attack_center := area - Vector2(MARGIN + ATTACK_RADIUS, MARGIN + ATTACK_RADIUS + 10.0)
	_place(_attack, attack_center)
	_place(_dodge, attack_center + Vector2(-ATTACK_RADIUS - DODGE_RADIUS - 26.0, 18.0))
	# Зілля — ліворуч від перекату; коли прийомів багато, ще далі, щоб не налазило.
	var potion_at := attack_center + Vector2(-258.0 if _skill_buttons.size() < 4 else -368.0, 30.0)
	_place(_potion, potion_at)
	_potion_note.position = potion_at + Vector2(-170.0, -POTION_RADIUS - 28.0)
	# Одна-дві здібності — дугою над кнопкою удару; три й більше (звір друїда:
	# 2 прийоми + повернення в людину) — на своїх місцях, щоб нічого не налазило.
	var count := _skill_buttons.size()
	for index in count:
		var offset: Vector2
		if count <= 2:
			var angle := deg_to_rad(-118.0 + 46.0 * index)
			offset = Vector2(cos(angle), sin(angle)) * (ATTACK_RADIUS + SMALL_RADIUS + 44.0)
		else:
			var slots: Array = SKILL_SLOTS[mini(count, 5)]
			offset = slots[index] if index < slots.size() else Vector2(-96.0 * (index - 3), -250.0)
		_place(_skill_buttons[index], attack_center + offset)

func _place(button: CombatButton, center: Vector2) -> void:
	button.position = center - button.size * 0.5

func _process(delta: float) -> void:
	if _player == null:
		return
	var slot := Potions.slot()
	var have := Potions.count(slot) if not slot.is_empty() else 0
	_potion.potion_id = slot if have > 0 else ""
	_potion.inner_text = "×%d" % have if have > 0 else ""
	var wait: float = _player.potion_wait()
	_potion.cooldown_seconds = wait
	_potion.cooldown_ratio = wait / Potions.COOLDOWN
	if _potion_note_left > 0.0:
		_potion_note_left -= delta
		_potion_note.visible = _potion_note_left > 0.0
	# Зі стволом кнопка удару показує набої, а під час перезарядки —
	# скільки лишилось.
	if _player.is_ranged():
		var ammo: Vector2i = _player.get_ammo()
		var reload: Vector2 = _player.get_reload()
		if reload.x > 0.0:
			_attack.inner_text = "перезарядка"
			_attack.cooldown_seconds = 0.0
			_attack.cooldown_ratio = reload.x / maxf(reload.y, 0.01)
		else:
			_attack.inner_text = "%d / %d" % [ammo.x, ammo.y]
			_attack.cooldown_ratio = 0.0
		_attack.queue_redraw()

	var dodge: Vector2 = _player.get_dodge_cooldown()
	_dodge.cooldown_seconds = dodge.x
	_dodge.cooldown_ratio = dodge.x / dodge.y if dodge.y > 0.0 else 0.0
	for index in _skill_buttons.size():
		var skill: HeroSkill3D = _skills[index]
		var button := _skill_buttons[index]
		var cooldown: Vector2 = skill.get_cooldown()
		button.cooldown_seconds = cooldown.x
		button.cooldown_ratio = cooldown.x / cooldown.y if cooldown.y > 0.0 else 0.0
		button.charge = skill.get_charge(_player)
