extends Node

## БОЙОВІ КНОПКИ НЕ НАЛАЗЯТЬ: для 1..5 здібностей перевіряє круги й підписи кнопок (удар, перекат,
## здібності) попарно та чи не вилазять за екран.
## Запуск: godot_test.sh res://dev_scripts/ui/buttons_probe.tscn

const ButtonsScript := preload("res://scenes/ui/combat_buttons.gd")
const NAMES := ["Удар лапою", "Розбіг", "Ведмідь", "Фенрір", "Стрімкий удар"]

class FakeSkill:
	extends HeroSkill3D

class FakeHero:
	extends Node
	var skills: Array = []
	func is_ranged() -> bool:
		return false
	func is_caster() -> bool:
		return false
	func get_skills() -> Array:
		return skills
	func get_dodge_cooldown() -> Vector2:
		return Vector2.ZERO
	func potion_wait() -> float:
		return 0.0
	func drink_potion() -> String:
		return ""

var _bad := 0

func _ready() -> void:
	for count in range(1, 6):
		await _check(count)
	print("BP: проблем %d" % _bad)
	get_tree().quit(1 if _bad > 0 else 0)

func _check(count: int) -> void:
	var hero := FakeHero.new()
	for i in count:
		var skill := FakeSkill.new()
		skill.title = NAMES[i]
		hero.skills.append(skill)
	add_child(hero)
	var buttons: Control = ButtonsScript.new()
	add_child(buttons)
	buttons.call("setup", hero)
	await get_tree().process_frame
	await get_tree().process_frame
	var screen: Vector2 = get_viewport().get_visible_rect().size
	var items: Array = []
	for child: Node in buttons.get_children():
		var button := child as CombatButton
		if button == null:
			continue
		var center := button.position + button.size * 0.5
		var caption := Rect2()
		if button.caption != "":
			var font := ThemeDB.fallback_font
			var text := font.get_string_size(button.caption, HORIZONTAL_ALIGNMENT_CENTER, -1, 15)
			caption = Rect2(center.x - text.x * 0.5, center.y + button.radius + 18.0 - 12.0, text.x, 16.0)
		items.append({"name": button.caption if button.caption != "" else "удар", "c": center, "r": button.radius, "cap": caption})
	for i in items.size():
		var a: Dictionary = items[i]
		var c: Vector2 = a.c
		if c.x + a.r > screen.x or c.y + a.r > screen.y or c.x - a.r < screen.x * 0.5 or c.y - a.r < screen.y * 0.4:
			_report(count, "%s за краєм (%.0f, %.0f)" % [a.name, c.x, c.y])
		for j in items.size():
			if i == j:
				continue
			var b: Dictionary = items[j]
			if j > i and c.distance_to(b.c) < a.r + b.r + 4.0:
				_report(count, "%s на %s (відстань %.0f)" % [a.name, b.name, c.distance_to(b.c)])
			if (a.cap as Rect2).has_area():
				var rect: Rect2 = a.cap
				var nearest := Vector2(clampf((b.c as Vector2).x, rect.position.x, rect.end.x), clampf((b.c as Vector2).y, rect.position.y, rect.end.y))
				if nearest.distance_to(b.c) < b.r:
					_report(count, "підпис %s на кнопці %s" % [a.name, b.name])
				if j > i and (b.cap as Rect2).has_area() and rect.intersects(b.cap):
					_report(count, "підписи %s і %s" % [a.name, b.name])
	buttons.queue_free()
	hero.queue_free()

func _report(count: int, text: String) -> void:
	_bad += 1
	print("BP: %d здібн.: %s" % [count, text])
