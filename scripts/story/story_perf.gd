class_name StoryPerf
extends RefCounted

## Бюджети якості для сюжетних сцен. Раніше їх знали лише данж і місто, тож на
## мінімальній якості пролог був у 5–7 разів важчим за данж: десять джерел
## світла, два десятки скелетів і повна орда ворогів, які анімувались щокадру.

const LAMP_GROUP := &"story_lamps"

## Скільки найближчих до камери ліхтарів світять.
static func lamp_budget() -> int:
	match PerfSettings.quality:
		PerfSettings.Quality.LOW:
			return 3
		PerfSettings.Quality.MEDIUM:
			return 5
	return 99

## Далекі ліхтарі гасимо: телефон рахує кожне увімкнене світло для кожного
## пікселя, а гравець їх однаково не бачить.
static func tune_lamps(tree: SceneTree) -> void:
	var camera := tree.root.get_camera_3d()
	if camera == null:
		return
	var lamps := tree.get_nodes_in_group(LAMP_GROUP)
	if lamps.is_empty():
		return
	var origin := camera.global_position
	lamps.sort_custom(func(a: Node, b: Node) -> bool:
		return origin.distance_squared_to((a as Node3D).global_position) < origin.distance_squared_to((b as Node3D).global_position))
	var allowed := lamp_budget()
	for i in lamps.size():
		(lamps[i] as Node3D).visible = i < allowed

## Ворогів у кадрі анімуємо через кадр на низькій якості (як у данжі).
static func tune_enemies(enemies: Array) -> void:
	var step := 2 if PerfSettings.quality == PerfSettings.Quality.LOW else 1
	for enemy: Variant in enemies:
		if is_instance_valid(enemy):
			(enemy as Enemy3D).set_animation_step(step)

## Хвиля на низькій якості менша: перші сім із десяти.
static func crowd(list: Array) -> Array:
	if PerfSettings.quality != PerfSettings.Quality.LOW or list.size() <= 4:
		return list
	return list.slice(0, ceili(list.size() * 0.7))

## Скільки вартових стає в стрій.
static func soldier_count() -> int:
	return 4 if PerfSettings.quality == PerfSettings.Quality.LOW else 6
