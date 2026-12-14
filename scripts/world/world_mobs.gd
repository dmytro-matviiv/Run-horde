class_name WorldMobs
extends RefCounted

## ВОРОГИ ВІДКРИТОГО СВІТУ: описи й сила. Ворога беремо з готових описів данжів
## (DungeonLevels: модель, здібності, анімації) або описуємо тут заново (тварини).
## Сила ворога — з рівня місця: рівень L береться як данж L-1 (його множники
## здоров'я й шкоди), тож гравець зустрічає те саме, що в данжах, але просто неба.
## Де й коли вони з'являються, вирішують завдання (WorldSpawner).

const ANIMALS := "res://assets/models/animals/"
## Скільки ворогів у світі міцніші за ворогів у данжі: у данжі їх більше й вони щільніші.
const HP_FACTOR := 1.7

## id -> [номер данжу, символ у карті, індекс у списку цього символу].
const FROM_DUNGEON := {
	"orc": [0, "m", 0], "orc_pyro": [0, "r", 0],
	"shroomer": [1, "m", 0], "mushling": [1, "w", 0], "blob": [1, "x", 0], "spitter": [1, "r", 0],
	"frost_troll": [2, "c", 0], "ice_golem": [2, "t", 0], "frost_witch": [2, "r", 0],
	"ghost": [3, "m", 0], "bone_mage": [3, "r", 0], "bone_worm": [3, "w", 0], "flesh": [3, "x", 0],
	"gnome": [5, "m", 0], "forger": [5, "r", 0], "spark": [5, "w", 0], "iron_golem": [5, "c", 0], "anvil_bearer": [5, "x", 0],
	"bandit": [7, "m", 0], "hunter": [7, "r", 0], "raven": [7, "w", 0], "boar": [7, "c", 0], "smoker": [7, "x", 0],
	"frog": [10, "m", 0], "leech": [10, "w", 0], "flower": [10, "r", 0], "snag": [10, "c", 0], "crab": [10, "x", 0],
	"berserk": [11, "m", 0], "snow_wolf": [11, "w", 0], "shaman": [11, "r", 0], "giant": [11, "c", 0],
}

## Боси даних данжів: id -> номер данжу.
const BOSSES := {"bandit_chief": 7, "swamp_queen": 10, "bone_lord": 3, "frost_dragon": 2, "forge_lord": 5}

## Хода звірів: з якою швидкістю (м/с) лапи справді відштовхуються (animal_anim_probe).
const FOX_GAIT := {"run": "Gallop", "run_speed": 2.4, "walk_speed": 0.7, "walk_max": 1.6}
const WOLF_GAIT := {"run": "Gallop", "run_speed": 3.1, "walk_speed": 1.0, "walk_max": 2.0}
const ALPHA_GAIT := {"run": "Gallop", "run_speed": 4.2, "walk_speed": 1.4, "walk_max": 2.4}

## Спільне для звірів: хода, реакція на удар, блукання біля місця й повадки в бою.
static func _beast(info: Dictionary, gait: Dictionary, habits: Dictionary) -> Dictionary:
	info["gait"] = gait
	info["hit_anims"] = ["Idle_HitReact1", "Idle_HitReact2"]
	info["wander"] = 2.5
	habits["id"] = "beast"
	habits["first"] = 0.2
	info["abilities"] = [habits]
	return info

## Власні описи: тварини з набору (assets/models/animals) і ворог, що в данжах був константою.
static func custom(id: String) -> Dictionary:
	match id:
		"wolf":
			return _beast({"name": "Вовк", "model": ANIMALS + "Wolf.gltf", "kind": "melee", "hp": 24.0, "damage": 6.0, "speed": 4.1,
				"height": 1.05, "xp": 3, "attack_anims": ["Attack"], "attack_range": 1.7, "aggro": 13.0,
				"pack": {"radius": 8.0, "count": 2, "attack_speed": 1.15}}, WOLF_GAIT,
				{"cooldown": 5.0, "pounce_min": 2.8, "pounce_max": 6.5, "damage": 1.3, "circle_chance": 0.5, "circle_radius": 3.0, "howl": true})
		"alpha_wolf":
			return _beast({"name": "Вожак зграї", "model": ANIMALS + "Wolf.gltf", "kind": "melee", "hp": 70.0, "damage": 9.0, "speed": 4.3,
				"height": 1.5, "xp": 10, "attack_anims": ["Attack"], "attack_range": 2.0, "aggro": 15.0, "tint": Color(0.62, 0.6, 0.64),
				"no_elite": true}, ALPHA_GAIT,
				{"cooldown": 4.5, "pounce_min": 3.0, "pounce_max": 7.0, "damage": 1.4, "bite_radius": 1.7, "height": 0.9, "circle_chance": 0.3,
				"circle_radius": 3.4, "howl": true})
		"fox":
			return _beast({"name": "Руда лисиця", "model": ANIMALS + "Fox.gltf", "kind": "melee", "hp": 14.0, "damage": 4.0, "speed": 4.4,
				"height": 0.7, "xp": 2, "attack_anims": ["Attack"], "attack_range": 1.4, "aggro": 9.0}, FOX_GAIT,
				{"cooldown": 3.5, "pounce_min": 2.2, "pounce_max": 5.5, "damage": 1.2, "bite_radius": 1.1, "height": 0.8, "circle_chance": 0.75,
				"circle_radius": 2.3, "circle_time": [0.7, 1.4]})
		"skeleton":
			return DungeonLevels.BONE_SKELETON.duplicate(true)
		# Лугова ворона: та сама, що в Селі, але без клювання в очі.
		"crow":
			return {"name": "Лугова ворона", "model": "res://assets/models/monsters/village/voron.glb", "kind": "melee",
				"hp": 16.0, "damage": 4.0, "speed": 4.4, "height": 0.8, "hover": 0.9, "xp": 2, "attack_range": 1.3,
				"cooldown": 0.9}
	return {}

## Опис ворога за id (копія; можна міняти).
static func definition(id: String) -> Dictionary:
	var own := custom(id)
	if not own.is_empty():
		return own
	if FROM_DUNGEON.has(id):
		var source: Array = FROM_DUNGEON[id]
		var enemies: Dictionary = DungeonLevels.get_level(int(source[0])).enemies
		return (enemies[source[1]][source[2]] as Dictionary).duplicate(true)
	if BOSSES.has(id):
		return (DungeonLevels.get_level(int(BOSSES[id])).boss as Dictionary).duplicate(true)
	push_warning("WorldMobs: невідомий ворог " + id)
	return {}

## Множники здоров'я й шкоди для рівня місця (1..14).
static func scales(level: int) -> Dictionary:
	var stats: Dictionary = DungeonLevels.get_level(clampi(level - 1, 0, 13)).stats
	return {"hp": float(stats.hp) * HP_FACTOR, "damage": float(stats.damage)}
