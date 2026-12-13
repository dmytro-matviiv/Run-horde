class_name Story
extends RefCounted

## Сюжет «Повіки Вія» (docs/СЮЖЕТ.md): прапорці персонажа та запуск сцен.
## Прапорці лежать у GameState.haven.story і зберігаються разом із героєм.

const PROLOGUE_SCENE := "res://scenes/story/prologue.tscn"
## Спорядження Стража в пролозі: легендарний сет Короля Клинків.
const HERO_GEAR := {"weapon": "blade_storm", "helmet": "knight_legendary_helmet", "chest": "knight_legendary_chest",
	"legs": "knight_legendary_legs", "boots": "knight_legendary_boots"}
const HERO_SKILLS := ["whirlwind", "rage_dash"]
const HERO_LEVEL := 12
## Де герой прокидається — поруч із вартовим Іваном біля брами.
const WAKE_SPOT := Vector3(2.4, 0, 112.0)

## Після прологу місто показує пробудження біля брами (один раз).
static var awakening := false

static func flags() -> Dictionary:
	if not GameState.haven.has("story"):
		GameState.haven["story"] = {}
	return GameState.haven["story"]

static func prologue_done() -> bool:
	return bool(flags().get("prologue", false))

static func play_prologue() -> void:
	SceneLoader.change_scene(PROLOGUE_SCENE, "Пролог")

## Одягти героя на повну силу (лише в пам'яті).
static func equip_hero() -> void:
	var gear := {}
	for slot: String in HERO_GEAR:
		var item := ItemDb.roll(HERO_GEAR[slot], "legendary", HERO_LEVEL)
		item["uid"] = "story_" + slot
		gear[slot] = item
	GameState.story_gear = gear
	GameState.story_skills = HERO_SKILLS.duplicate()

static func unequip_hero() -> void:
	GameState.story_gear = {}
	GameState.story_skills = []

## Пролог пройдено чи пропущено: запам'ятати й прокинутись біля брами.
static func finish_prologue() -> void:
	unequip_hero()
	if not prologue_done():
		flags()["prologue"] = true
		awakening = true
		GameState.town_return_spot = WAKE_SPOT
		SaveManager.save_game()
	SceneLoader.change_scene(GameState.TOWN_SCENE, "Прихисток")

static func female() -> bool:
	return String(GameState.character.get("look", {}).get("gender", "male")) == "female"
