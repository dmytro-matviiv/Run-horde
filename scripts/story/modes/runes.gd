extends "res://scripts/story/modes/story_mode.gd"

## ВІСІМ РУН ЗАБУТОГО ІМЕНІ (за бажанням): лежать по всьому світу. Зібрав усі —
## Вій боїться: у фіналі слабший на чверть і є прихована кінцівка.

const NAME := "СВІТОЗІР"
## [біля кого, зсув].
const PLACES := [["shepherd", Vector2(7, 5)], ["farmer", Vector2(-8, -5)], ["miller", Vector2(-6, 8)], ["lord", Vector2(9, -7)],
	["hunter", Vector2(-7, -8)], ["druid", Vector2(-10, -12)], ["foreman", Vector2(8, 8)], ["witch", Vector2(-9, 7)]]

var _stones := {}

static func found() -> Array:
	return Story.flags().get("runes", [])

func start() -> void:
	for i in PLACES.size():
		if _has(i):
			continue
		var near := npc_at(StringName(PLACES[i][0])) + (PLACES[i][1] as Vector2)
		var at := ground(free_at(near, 10.0, 0.8))
		var holder := Node3D.new()
		add_child(holder)
		holder.global_position = at
		var stone := box(Vector3(0.36, 0.5, 0.12), Vector3(0, 0.9, 0), StoryCast.stone_material(), holder)
		glow(Vector3(0, 0.9, 0.1), Color(1.0, 0.85, 0.35, 0.9), 0.0055, holder)
		label(NAME.substr(i, 1), Vector3(0, 0.9, 0.14), holder, 56)
		lamp(Vector3(0, 1.4, 0), Color(1.0, 0.8, 0.35), 1.2, 4.0, holder)
		var turn := stone.create_tween().set_loops()
		turn.tween_property(stone, "rotation:y", TAU, 5.0).from(0.0)
		_stones[i] = {"node": holder, "spot": spot("rune:%d" % i, "Підняти руну імені", at, 1.8)}

## Номери зі збереження приходять дробовими.
func _has(index: int) -> bool:
	for value: Variant in found():
		if int(value) == index:
			return true
	return false

func interact(node: HavenSpot) -> void:
	if node.id.begins_with("mode:rune:"):
		take(int(node.id.get_slice(":", 2)))

func take(index: int) -> void:
	if _has(index) or not _stones.has(index):
		return
	var list: Array = found().duplicate()
	list.append(index)
	Story.flags()["runes"] = list
	var entry: Dictionary = _stones[index]
	var at: Vector3 = (entry.node as Node3D).global_position
	Fx.puff(self, at + Vector3.UP, Color(1.0, 0.85, 0.35), 1.6, 1.0)
	AudioManager.play(&"ab_holy")
	remove_spot(entry.spot)
	(entry.node as Node3D).queue_free()
	_stones.erase(index)
	if list.size() >= NAME.length():
		Story.flags()["viy_name"] = true
		story.toast(Loc.t("Ім'я складено: СВІТОЗІР. Тепер Вій тебе боятиметься."), UiTheme.GOLD)
		story.bark("n_name")
	else:
		story.toast(Loc.t("Руна імені: %s · зібрано %d з %d") % [NAME.substr(index, 1), list.size(), NAME.length()], Color(1.0, 0.9, 0.6))
	SaveManager.save_game()
