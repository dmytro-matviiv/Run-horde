class_name StoryMemories
extends RefCounted

## СПОГАДИ: короткі кадри з минулого Варти, по одному після кожного розділу.
## set — декорація (MemoryScene), cast — [хто, місце, поворот (рад), кліп],
## shots — [звідки, дивимось_на, куди, дивимось_на, секунд, кут],
## cast — [хто, місце, поворот, кліп]; «кліп@0.35» — завмерти в цій миті кліпу.
## lines — [репліка, номер кадру, подія]. Події: "petrify:sviat", "shake",
## "dim", "eyes".

## Скільки спогадів у всій історії.
const TOTAL := 15
const LIST := {
	"m01": {"title": "Вогонь перед спуском", "set": "camp",
		"cast": [["sviat", Vector3(-1.7, 0, -0.3), 1.4, "Idle_Shield"], ["lada", Vector3(-0.4, 0, -1.7), 0.25, "Spell_Simple_Idle"],
			["severyn", Vector3(1.7, 0, -0.5), -1.3, "Idle"], ["warden", Vector3(0.7, 0, 1.6), -2.7, "Idle_Talking"]],
		"shots": [[Vector3(4.2, 3.0, 5.2), Vector3(0, 0.7, 0), Vector3(2.8, 2.1, 3.9), Vector3(0, 0.9, -0.2), 7.0, 46.0],
			[Vector3(0.9, 1.6, 0.9), Vector3(-0.4, 1.45, -1.7), Vector3(0.6, 1.6, 0.4), Vector3(-0.4, 1.5, -1.7), 6.0, 40.0],
			[Vector3(0.4, 1.7, 1.0), Vector3(-1.7, 1.45, -0.3), Vector3(0.1, 1.65, 0.7), Vector3(-1.7, 1.5, -0.3), 6.0, 40.0],
			[Vector3(-1.0, 1.6, 0.8), Vector3(1.7, 1.45, -0.5), Vector3(-0.6, 1.6, 0.5), Vector3(1.7, 1.5, -0.5), 6.0, 40.0],
			[Vector3(-1.6, 1.9, -1.0), Vector3(0.7, 1.4, 1.6), Vector3(-2.6, 2.6, -2.0), Vector3(0.2, 1.0, 0.4), 6.0, 44.0]],
		"lines": [["m1_note", 0, ""], ["m1_lada", 1, ""], ["m1_sviat", 2, ""], ["m1_severyn", 3, ""], ["m1_hero", 4, ""]]},
	"m02": {"title": "Жарт, який не закінчили", "set": "abyss",
		"cast": [["lada", Vector3(0, 0, 0), 0.0, "Spell_Simple_Idle"], ["sviat", Vector3(-1.9, 0, 0.8), 0.9, "Idle_Shield"],
			["severyn", Vector3(1.8, 0, -1.0), -0.6, "Pistol_Aim_Neutral"], ["warden", Vector3(1.0, 0, 1.9), -2.6, "Sword_Idle"]],
		"shots": [[Vector3(0.4, 2.6, 6.5), Vector3(0, 1.0, 0), Vector3(0.2, 1.9, 4.6), Vector3(0, 1.2, 0), 7.0, 44.0],
			[Vector3(0.7, 1.6, 2.0), Vector3(0, 1.45, 0), Vector3(0.3, 1.6, 1.5), Vector3(0, 1.55, 0), 6.0, 38.0],
			[Vector3(0.2, 1.7, 2.4), Vector3(-1.9, 1.5, 0.8), Vector3(-0.2, 1.7, 2.0), Vector3(-1.9, 1.55, 0.8), 6.0, 38.0],
			[Vector3(-0.8, 1.7, 1.4), Vector3(1.8, 1.45, -1.0), Vector3(-0.4, 1.7, 1.0), Vector3(1.8, 1.5, -1.0), 6.0, 38.0]],
		"lines": [["m2_note", 0, ""], ["m2_lada", 1, ""], ["m2_sviat", 2, ""], ["m2_lada2", 1, ""], ["m2_severyn", 3, "shake"]]},
	"m03": {"title": "Лист біля вікна", "set": "window",
		"cast": [["old_lada", Vector3(0.2, 0, -0.2), 0.5, "Idle"]],
		"shots": [[Vector3(2.6, 2.2, 3.6), Vector3(-0.2, 1.1, -0.4), Vector3(2.0, 1.9, 2.8), Vector3(-0.1, 1.2, -0.3), 8.0, 44.0],
			[Vector3(1.5, 1.7, 1.4), Vector3(0.2, 1.45, -0.2), Vector3(1.2, 1.65, 1.0), Vector3(0.2, 1.55, -0.2), 8.0, 36.0],
			[Vector3(-1.4, 1.8, 1.9), Vector3(0.6, 1.2, -0.9), Vector3(-1.9, 2.2, 2.4), Vector3(0.4, 1.4, -1.2), 9.0, 42.0]],
		"lines": [["m3_note", 0, ""], ["m3_lada1", 1, ""], ["m3_lada2", 1, ""], ["m3_lada3", 2, "dim"]]},
	"m04": {"title": "Я тримаю — ти б'єш", "set": "yard",
		"cast": [["sviat", Vector3(-0.9, 0, 0), 1.57, "Idle_Shield"], ["warden", Vector3(1.0, 0, 0), -1.57, "Sword_Idle"]],
		"shots": [[Vector3(0.2, 2.2, 5.2), Vector3(0, 1.0, 0), Vector3(0.2, 1.7, 3.8), Vector3(0, 1.2, 0), 7.0, 42.0],
			[Vector3(0.9, 1.7, 1.6), Vector3(-0.9, 1.5, 0), Vector3(0.6, 1.65, 1.2), Vector3(-0.9, 1.55, 0), 6.0, 38.0],
			[Vector3(-1.0, 1.7, 1.6), Vector3(1.0, 1.45, 0), Vector3(-0.7, 1.65, 1.2), Vector3(1.0, 1.5, 0), 6.0, 38.0]],
		"lines": [["m4_note", 0, ""], ["m4_sviat1", 1, ""], ["m4_hero", 2, ""], ["m4_sviat2", 1, ""]]},
	"m05": {"title": "Щит над головою", "set": "hall",
		"cast": [["sviat", Vector3(0, 0, -0.6), 3.14159, "Shield_OneShot@0.35"], ["warden", Vector3(0.3, 0, 1.0), 3.14159, "Idle"]],
		"shots": [[Vector3(3.4, 2.0, 3.4), Vector3(0, 1.1, -0.6), Vector3(2.4, 1.7, 2.6), Vector3(0, 1.3, -0.8), 7.0, 46.0],
			[Vector3(0.9, 1.6, -3.0), Vector3(0, 1.5, -0.6), Vector3(0.6, 1.6, -2.4), Vector3(0, 1.55, -0.6), 6.0, 40.0],
			[Vector3(-1.6, 1.7, 2.4), Vector3(0, 1.4, -0.6), Vector3(-1.2, 1.6, 2.0), Vector3(0, 1.5, -0.6), 6.0, 40.0]],
		"lines": [["m5_note", 0, "eyes"], ["m5_sviat1", 1, "shake"], ["m5_sviat2", 1, ""], ["m5_hero", 2, "petrify:sviat"],
			["m5_sviat3", 1, "shake"]]},
}

static func title(id: String) -> String:
	return String(LIST.get(id, {}).get("title", ""))

static func unlocked() -> Array:
	return Story.flags().get("memories", [])

static func unlock(id: String) -> void:
	var list: Array = unlocked()
	if id != "" and not list.has(id):
		list.append(id)
		Story.flags()["memories"] = list
		SaveManager.save_game()
