extends "res://scripts/story/modes/story_mode.gd"

## ВІВТАР РУН: п'ять каменів біля статуї. Торкнутись треба в порядку подій зі
## спогадів: двір казарми, вогонь, безодня, зала, лист.

## [напис, порядковий номер у правильній черзі].
const STONES := [["Зала", 3], ["Двір казарми", 0], ["Лист", 4], ["Безодня", 2], ["Вогонь", 1]]

var _next := 0
var _centre := Vector2.ZERO
var _lights: Array = []

func start() -> void:
	var statue := StoryWorld.statue_point()
	_centre = free_at(statue + Vector2(-8.0, 6.0), 9.0, 3.0)
	var stone := StoryCast.stone_material()
	for i in STONES.size():
		var angle := lerpf(-1.9, 1.9, float(i) / (STONES.size() - 1))
		var at := ground(_centre + Vector2(sin(angle), -cos(angle)) * 3.4 + Vector2(0, 1.4))
		var holder := Node3D.new()
		add_child(holder)
		holder.global_position = at
		box(Vector3(0.62, 1.15, 0.34), Vector3(0, 0.57, 0), stone, holder, -angle)
		box(Vector3(0.8, 0.12, 0.54), Vector3(0, 0.06, 0), stone, holder, -angle)
		label(String(STONES[i][0]), Vector3(0, 1.55, 0), holder, 38)
		var rune := glow(Vector3(0, 0.85, 0), Color(0.4, 1.0, 0.85, 0.0), 0.005, holder)
		var light := lamp(Vector3(0, 1.3, 0), Color(0.35, 1.0, 0.8), 0.0, 4.0, holder)
		_lights.append([rune, light])
		spot("stone:%d" % i, "Торкнутись руни", at, 1.5)
	var mark := QuestGlow.highlight(2.4)
	add_child(mark)
	mark.global_position = ground(_centre)

func goal(text: String) -> Array:
	return [ground(_centre) + Vector3.UP * 3.0, text, null]

func interact(node: HavenSpot) -> void:
	if not node.id.begins_with("mode:stone:") or finished:
		return
	touch(int(node.id.get_slice(":", 2)))

func touch(index: int) -> void:
	var order := int(STONES[index][1])
	if order < _next:
		return
	player.play_work(spots[mini(index, spots.size() - 1)].global_position if index < spots.size() else player.global_position)
	if order != _next:
		_reset()
		AudioManager.play(&"ui_error")
		story.toast(Loc.t("Руни згасли. Згадай, що було раніше — спогади є в журналі."), Color(1.0, 0.7, 0.55))
		return
	_set_lit(index, true)
	_next += 1
	AudioManager.play(&"ab_arcane")
	hud.status(Loc.t("Руни: %d з %d") % [_next, STONES.size()], Color(0.7, 1.0, 0.9), float(_next) / STONES.size())
	if _next >= STONES.size():
		var at := ground(_centre)
		Fx.wave(self, at + Vector3.UP * 0.1, 7.0, Color(0.35, 1.0, 0.8), 1.2)
		Fx.puff(self, at + Vector3.UP, Color(0.35, 1.0, 0.8), 2.4, 1.4)
		clear_spots()
		story.bark("s_seal")
		complete()

func _set_lit(index: int, on: bool) -> void:
	(_lights[index][0] as Sprite3D).modulate.a = 0.95 if on else 0.0
	(_lights[index][1] as OmniLight3D).light_energy = 1.5 if on else 0.0

func _reset() -> void:
	_next = 0
	for i in _lights.size():
		_set_lit(i, false)
	hud.hide_status()

func died() -> void:
	_reset()
