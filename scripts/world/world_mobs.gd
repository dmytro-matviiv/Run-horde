class_name WorldMobs
extends RefCounted

## ХТО ЖИВЕ У РАЙОНАХ ВІДКРИТОГО СВІТУ. Ворога беремо з готових описів данжів
## (DungeonLevels: модель, здібності, анімації) або описуємо тут заново (тварини).
## Сила ворога — з рівня місця: рівень L береться як данж L-1 (його множники
## здоров'я й шкоди), тож гравець зустрічає те саме, що в данжах, але просто неба.
##
## Район має кілька «таборів» (camp): місце + склад групи. Табір оживає, коли герой
## підходить, і засинає, коли той далеко (WorldSpawner).

const ANIMALS := "res://assets/models/animals/"
## Скільки ворогів у світі міцніші за ворогів у данжі: у данжі їх більше й вони щільніші.
const HP_FACTOR := 1.7

## id -> [номер данжу, символ у карті, індекс у списку цього символу].
const FROM_DUNGEON := {
	"slime": [0, "m", 2], "orc": [0, "m", 0], "orc_pyro": [0, "r", 0],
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

## Склад районів: у кожного — скільки таборів і шаблони груп [[id, скільки], ...] з вагою w.
## Скільки з'явиться — «скільки» помножене на group з опису (рій).
const ZONES := {
	"meadow": {"camps": 7, "templates": [
		{"w": 3, "mobs": [["slime", 2]]}, {"w": 3, "mobs": [["mushling", 1], ["shroomer", 1]]},
		{"w": 2, "mobs": [["raven", 1]]}, {"w": 2, "mobs": [["fox", 2]]}, {"w": 1, "mobs": [["wolf", 2]]}]},
	"farm": {"camps": 5, "templates": [
		{"w": 3, "mobs": [["raven", 1]]}, {"w": 2, "mobs": [["boar", 1]]}, {"w": 2, "mobs": [["wolf", 2]]},
		{"w": 2, "mobs": [["fox", 2]]}, {"w": 1, "mobs": [["slime", 2]]}]},
	"manor": {"camps": 4, "templates": [
		{"w": 3, "mobs": [["bandit", 2]]}, {"w": 2, "mobs": [["bandit", 1], ["hunter", 1]]}, {"w": 1, "mobs": [["wolf", 2]]}]},
	"forest": {"camps": 12, "templates": [
		{"w": 4, "mobs": [["wolf", 3]]}, {"w": 2, "mobs": [["boar", 2]]}, {"w": 2, "mobs": [["shroomer", 2], ["mushling", 1]]},
		{"w": 1, "mobs": [["snag", 1]]}, {"w": 2, "mobs": [["spitter", 2]]}, {"w": 2, "mobs": [["fox", 2]]}]},
	"quarry": {"camps": 7, "templates": [
		{"w": 3, "mobs": [["gnome", 2]]}, {"w": 2, "mobs": [["gnome", 1], ["forger", 1]]}, {"w": 2, "mobs": [["spark", 1]]},
		{"w": 1, "mobs": [["iron_golem", 1]]}, {"w": 1, "mobs": [["anvil_bearer", 1], ["gnome", 1]]}]},
	"graveyard": {"camps": 7, "templates": [
		{"w": 4, "mobs": [["skeleton", 3]]}, {"w": 2, "mobs": [["skeleton", 2], ["bone_mage", 1]]}, {"w": 2, "mobs": [["ghost", 2]]},
		{"w": 2, "mobs": [["bone_worm", 2]]}, {"w": 1, "mobs": [["flesh", 1], ["skeleton", 2]]}]},
	"swamp": {"camps": 8, "templates": [
		{"w": 3, "mobs": [["frog", 2]]}, {"w": 2, "mobs": [["leech", 1]]}, {"w": 2, "mobs": [["flower", 1], ["frog", 1]]},
		{"w": 2, "mobs": [["crab", 1]]}, {"w": 1, "mobs": [["snag", 1], ["leech", 1]]}]},
	"bandits": {"camps": 6, "templates": [
		{"w": 3, "mobs": [["bandit", 2], ["hunter", 1]]}, {"w": 2, "mobs": [["bandit", 3]]}, {"w": 1, "mobs": [["smoker", 1], ["bandit", 1]]},
		{"w": 2, "mobs": [["hunter", 2]]}]},
	"pass": {"camps": 8, "templates": [
		{"w": 3, "mobs": [["berserk", 2]]}, {"w": 3, "mobs": [["snow_wolf", 1]]}, {"w": 2, "mobs": [["shaman", 1], ["berserk", 1]]},
		{"w": 1, "mobs": [["giant", 1]]}, {"w": 1, "mobs": [["frost_troll", 1]]}, {"w": 1, "mobs": [["ice_golem", 1], ["frost_witch", 1]]}]},
}

## Сталі табори біля місць квестів «переможи» і «здобудь» (перевірка — camp_supply_probe).
const QUEST_CAMPS := [
	# ring — на якій відстані від точки ставити: x метрів і ще до y.
	{"id": "pen_a", "at": Vector2(-48, 134), "mobs": [["wolf", 2]], "ring": Vector2(15.0, 4.0)},
	{"id": "pen_b", "at": Vector2(-48, 134), "mobs": [["wolf", 2]], "ring": Vector2(15.0, 4.0)},
	{"id": "mill", "at": Vector2(-80, 112), "mobs": [["wolf", 3]]},
	{"id": "ravens_a", "at": Vector2(-102, 96), "mobs": [["raven", 1]]},
	{"id": "ravens_b", "at": Vector2(-102, 96), "mobs": [["raven", 1]]},
	{"id": "boars", "at": Vector2(-102, 96), "mobs": [["boar", 3]]},
	{"id": "boars_b", "at": Vector2(-102, 96), "mobs": [["boar", 2]]},
	{"id": "slimes_a", "at": Vector2(0, 160), "mobs": [["slime", 2]]},
	{"id": "slimes_b", "at": Vector2(0, 160), "mobs": [["slime", 2]]},
	{"id": "slimes_c", "at": Vector2(0, 160), "mobs": [["slime", 2]]},
	{"id": "crypt_mage", "at": Vector2(8, -108), "mobs": [["bone_mage", 1], ["skeleton", 1]]},
	{"id": "snow_a", "at": Vector2(0, -205), "mobs": [["snow_wolf", 1]]},
	{"id": "snow_b", "at": Vector2(0, -205), "mobs": [["snow_wolf", 1]]},
	{"id": "snow_c", "at": Vector2(0, -205), "mobs": [["snow_wolf", 1]]},
]

## Таборі на особливих місцях (майданчики карти): лігво вовків, табір орків, вхід у шахту,
## цвинтар, хатина відьми, табір розбійників (з ватажком), перевал.
const PAD_CAMPS := {
	"den": {"mobs": [["wolf", 3], ["alpha_wolf", 1]]},
	"orc": {"mobs": [["orc", 1], ["orc_pyro", 1]]},
	"minegate": {"mobs": [["gnome", 2], ["forger", 1]]},
	"graveyard": {"mobs": [["skeleton", 4], ["bone_mage", 1]]},
	"witch": {"mobs": [["frog", 2], ["flower", 1]]},
	"bandits": {"mobs": [["bandit", 3], ["hunter", 2]], "boss": "bandit_chief"},
	"pass": {"mobs": [["berserk", 2], ["shaman", 1]]},
}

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

## Шляхи моделей району — щоб підвантажити їх наперед, поки герой іще йде.
static func models_of(zone_id: String) -> Array:
	var paths := {}
	var zone: Dictionary = ZONES.get(zone_id, {})
	for template: Dictionary in zone.get("templates", []):
		for entry: Array in template.mobs:
			var path := String(definition(String(entry[0])).get("model", ""))
			if path != "":
				paths[path] = true
	return paths.keys()
