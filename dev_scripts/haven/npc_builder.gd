extends Node
## ЗБИРАЧ ЖИТЕЛІВ ПРИХИСТКУ. Житель складається, як і герой (CharacterBuilder:
## тіло + одяг частинами), а тоді отримує власне обличчя (npc_faces: деформація
## голови й малюнок на шкірі), волосся, бороду й дрібні речі (npc_props:
## капелюхи, вінок, фартух, щит, алебарда).
##
## ДЛЯ ТЕЛЕФОНА. Кожну окрему частину анімованої моделі відеочип рахує
## окремим проходом (кістки -> вершини), тож житель із 6-7 частин коштував
## як шість жителів. Тому:
##   - усі частини зливаються в ОДИН меш з ОДНІЄЮ текстурою-атласом
##     (одяг, шкіра, волосся, очі, палітра речей — плитками на одній картинці);
##   - фігуру спрощено (KEEP_RATIO трикутників) — з ~11 м більшого не видно;
##   - на вершину — 4 кістки замість 8;
##   - матеріал без карт нерівностей/блиску, освітлення у вершинах;
##   - з анімацій прибрано доріжки пальців, масштабу й зайвих зсувів
##     (пальці стоять у позі з першого кадру своєї анімації).
##
## Запуск (test_env; двома заходами, бо атласи мають пройти імпорт):
##   1) godot --headless res://dev_scripts/haven/npc_builder.tscn -- --atlas
##      (пише assets/models/haven/people/atlas_<id>.png) і godot --import;
##   2) godot --headless res://dev_scripts/haven/npc_builder.tscn -- [--export=ПАПКА]
## Результат — res://scenes/world/haven/npcs/<id>.scn (+ кліпи в
## res://assets/animations/npc/). --export пише позу кожного жителя для
## портретів (dev_scripts/haven/npc_portraits.py).

const Faces := preload("res://dev_scripts/haven/npc_faces.gd")
const Props := preload("res://dev_scripts/haven/npc_props.gd")
const PEOPLE := "res://assets/models/haven/people/"
const UAL := "res://incoming/anims/UAL2_Standard.glb"   # лише в test_env; сирці — D:\RuneHorde_work\packs
const UAL1 := "res://incoming/anims/UAL1_Standard.glb"
const OUT_DIR := "res://scenes/world/haven/npcs/"
const ANIM_DIR := "res://assets/animations/npc/"

const PEASANT := ["Peasant_Body", "Peasant_Legs", "Peasant_Feet", "Peasant_Arms"]
const RANGER := ["Ranger_Body", "Ranger_Legs", "Ranger_Feet_Boots", "Ranger_Arms"]
const HATS := ["straw_hat", "flat_cap", "miller_cap", "fur_hat", "cossack_hat", "witch_hat", "miner_cap", "beret", "headscarf"]

## Кольори волосся.
const WHITE_HAIR := Color(0.94, 0.94, 0.97)
const GRAY := Color(0.62, 0.62, 0.65)
const PEPPER := Color(0.4, 0.38, 0.38)
const BLACK_HAIR := Color(0.12, 0.09, 0.08)
const DARK := Color(0.26, 0.16, 0.09)
const BROWN := Color(0.46, 0.28, 0.14)
const AUBURN := Color(0.55, 0.2, 0.08)
const COPPER := Color(0.78, 0.3, 0.09)
const GINGER := Color(0.85, 0.46, 0.14)
const BLOND := Color(0.95, 0.76, 0.42)
const GOLDEN := Color(1.0, 0.8, 0.36)

## Хто як виглядає. wear — частини одягу; dye — кольори тканини; face — форма
## обличчя; paint — малюнок на шкірі; props — дрібні речі; pose — "guard"
## (щит і алебарда) чи "staff" (гирлиґа в руці).
const LOOKS := {
	&"elder": {"gender": "male", "wear": PEASANT, "dye": {"main": Color(0.46, 0.13, 0.11), "light": Color(0.93, 0.86, 0.72)},
		"skin": Color(0.95, 0.83, 0.74), "iris": Color(0.3, 0.5, 0.75), "hair": "Hair_Long", "beard": "long", "hair_color": WHITE_HAIR,
		"face": {"nose": 1.14, "brow": 0.007, "cheek": -0.006, "long": 1.04}, "paint": {"age": 1.0, "rosy": 0.3},
		"props": ["fur_collar"], "anim": "Idle_FoldArms"},
	&"mentor": {"gender": "female", "wear": ["Sword1_Body", "Sword1_Legs", "Sword1_Feet"],
		"skin": Color(0.78, 0.62, 0.5), "iris": Color(0.34, 0.22, 0.12), "hair": "Hair_BuzzedFemale", "hair_color": BLACK_HAIR,
		"face": {"jaw": 1.07, "chin": [0.004, 0.006], "brow": 0.005, "cheek": -0.005}, "paint": {"scar": 1.0, "lips": Color(0.6, 0.3, 0.27)},
		"anim": "Idle_FoldArms"},
	&"smith": {"gender": "male", "wear": PEASANT, "dye": {"main": Color(0.17, 0.17, 0.2), "light": Color(0.66, 0.5, 0.36)},
		"skin": Color(0.9, 0.66, 0.52), "iris": Color(0.3, 0.2, 0.1), "hair": "", "beard": "full", "hair_color": BLACK_HAIR,
		"face": {"broad": 1.13, "width": 1.07, "jaw": 1.13, "nose": 1.14, "brow": 0.006, "head": 1.03},
		"paint": {"soot": 0.8, "red_nose": 0.4, "stubble": 0.7}, "props": ["apron"], "anim": "TreeChopping"},
	&"sage": {"gender": "male", "wear": ["Mage1_Body", "Mage1_Legs", "Mage1_Feet"],
		"skin": Color(0.93, 0.86, 0.8), "iris": Color(0.45, 0.3, 0.65), "hair": "", "beard": "long", "hair_color": GRAY,
		"face": {"long": 1.07, "width": 0.96, "nose": 1.06, "cheek": -0.006, "brow": 0.005}, "paint": {"age": 0.8},
		"props": ["spectacles"], "anim": "Idle_Lantern"},
	&"merchant": {"gender": "female", "wear": PEASANT, "dye": {"main": Color(0.8, 0.28, 0.1), "light": Color(0.98, 0.94, 0.84)},
		"skin": Color(0.99, 0.9, 0.82), "iris": Color(0.22, 0.45, 0.2), "hair": "Hair_Buns", "hair_color": BROWN,
		"face": {"cheek": 0.008, "eye": 1.06, "nose": 0.9, "jaw": 0.96}, "paint": {"rosy": 1.0, "lips": Color(0.76, 0.2, 0.2)},
		"props": ["headscarf"], "anim": "Idle_Rail"},
	&"auctioneer": {"gender": "male", "wear": RANGER, "dye": {"main": Color(0.1, 0.45, 0.48)},
		"skin": Color(0.99, 0.88, 0.8), "iris": Color(0.3, 0.55, 0.45), "hair": "Hair_SimpleParted", "beard": "twirl", "hair_color": AUBURN,
		"face": {"nose": 1.12, "width": 1.07, "cheek": 0.009, "long": 0.97, "chin": [-0.002, 0.0]}, "paint": {"rosy": 0.9},
		"props": ["beret"], "anim": "Idle_Rail"},
	&"alchemist": {"gender": "female", "wear": PEASANT, "dye": {"main": Color(0.1, 0.38, 0.22), "light": Color(0.72, 0.92, 0.82)},
		"skin": Color(0.98, 0.9, 0.84), "iris": Color(0.2, 0.55, 0.38), "hair": "Hair_Long", "hair_color": AUBURN,
		"face": {"eye": 1.07, "nose": 0.9, "chin": [0.0, -0.003]}, "paint": {"freckles": 46, "lips": Color(0.68, 0.3, 0.28)},
		"props": ["spectacles", "apron_tan"], "anim": "Idle_Rail"},
	# Вартові: Ждан — іменний (без шолома, видно обличчя), двоє безіменних — біля брам.
	&"guard": {"gender": "male", "wear": ["Tank1_Body", "Tank1_Legs", "Tank1_Feet"],
		"skin": Color(0.88, 0.72, 0.6), "iris": Color(0.3, 0.4, 0.6), "hair": "Hair_Buzzed", "beard": "cossack", "hair_color": GRAY,
		"face": {"jaw": 1.1, "nose": 1.09, "brow": 0.007, "width": 1.03}, "paint": {"age": 0.6, "scar": -1.0, "stubble": 0.6},
		"pose": "guard", "anim": "Idle"},
	&"guard_a": {"gender": "male", "wear": ["Tank1_Body", "Tank1_Legs", "Tank1_Feet", "Tank1_Head"],
		"skin": Color(0.95, 0.82, 0.71), "iris": Color(0.34, 0.24, 0.14), "hair": "", "beard": "full", "hair_color": BROWN,
		"face": {"jaw": 1.05, "nose": 1.05}, "paint": {"rosy": 0.5}, "helmet_lift": 0.022, "pose": "guard", "anim": "Idle"},
	&"guard_b": {"gender": "male", "wear": ["Tank1_Body", "Tank1_Legs", "Tank1_Feet", "Tank1_Head"],
		"skin": Color(0.74, 0.56, 0.43), "iris": Color(0.2, 0.3, 0.2), "hair": "", "hair_color": BLACK_HAIR,
		"face": {"long": 1.05, "nose": 0.93, "width": 0.96, "chin": [0.003, 0.004]}, "paint": {"stubble": 1.0, "freckles": 22},
		"helmet_lift": 0.022, "pose": "guard", "anim": "Idle"},
	# Городяни: ходять і стоять по місту (townsfolk.gd).
	&"folk_a": {"gender": "male", "wear": PEASANT, "dye": {"main": Color(0.14, 0.24, 0.55), "light": Color(0.9, 0.84, 0.68)},
		"skin": Color(0.96, 0.84, 0.74), "iris": Color(0.3, 0.5, 0.75), "hair": "Hair_SimpleParted", "hair_color": BROWN,
		"face": {"nose": 1.06, "long": 1.03}, "paint": {"stubble": 0.8}, "props": ["flat_cap_black"], "anim": "Idle"},
	&"folk_b": {"gender": "female", "wear": PEASANT, "dye": {"main": Color(0.55, 0.1, 0.18), "light": Color(0.96, 0.9, 0.78)},
		"skin": Color(0.9, 0.76, 0.64), "iris": Color(0.34, 0.2, 0.1), "hair": "Hair_Long", "hair_color": BLACK_HAIR,
		"face": {"jaw": 0.95, "nose": 0.95}, "paint": {"rosy": 0.6, "lips": Color(0.7, 0.26, 0.26)}, "props": ["headscarf_blue"], "anim": "Idle"},
	&"folk_c": {"gender": "male", "wear": PEASANT, "dye": {"main": Color(0.55, 0.4, 0.1), "light": Color(0.85, 0.82, 0.7)},
		"skin": Color(0.82, 0.64, 0.5), "iris": Color(0.3, 0.2, 0.1), "hair": "Hair_Buzzed", "beard": "full", "hair_color": DARK,
		"face": {"width": 1.07, "cheek": 0.007, "nose": 1.12}, "paint": {"rosy": 0.6}, "props": ["straw_hat_blue"], "anim": "Idle"},
	&"folk_d": {"gender": "female", "wear": PEASANT, "dye": {"main": Color(0.08, 0.42, 0.34), "light": Color(0.98, 0.94, 0.86)},
		"skin": Color(0.99, 0.91, 0.84), "iris": Color(0.25, 0.5, 0.8), "hair": "Hair_Buns", "hair_color": BLOND,
		"face": {"cheek": 0.006, "eye": 1.05, "long": 0.97}, "paint": {"rosy": 0.9, "lips": Color(0.74, 0.3, 0.3)}, "anim": "Idle"},
	&"folk_e": {"gender": "male", "wear": RANGER, "dye": {"main": Color(0.66, 0.46, 0.06)},
		"skin": Color(0.9, 0.72, 0.58), "iris": Color(0.3, 0.45, 0.3), "hair": "Hair_Long", "beard": "mustache", "hair_color": BLACK_HAIR,
		"face": {"long": 1.05, "width": 0.95, "nose": 1.08}, "paint": {"stubble": 0.5}, "anim": "Idle"},
	&"folk_f": {"gender": "female", "wear": RANGER, "dye": {"main": Color(0.38, 0.16, 0.55)},
		"skin": Color(0.62, 0.46, 0.36), "iris": Color(0.3, 0.18, 0.08), "hair": "Hair_BuzzedFemale", "hair_color": BLACK_HAIR,
		"face": {"nose": 1.05, "jaw": 0.97, "chin": [0.0, 0.004]}, "paint": {"lips": Color(0.5, 0.18, 0.2)}, "anim": "Idle"},
	# Жителі відкритого світу.
	&"shepherd": {"gender": "male", "wear": PEASANT, "dye": {"main": Color(0.48, 0.36, 0.2), "light": Color(0.96, 0.91, 0.76)},
		"skin": Color(0.83, 0.63, 0.47), "iris": Color(0.3, 0.45, 0.25), "hair": "Hair_SimpleParted", "hair_color": BROWN,
		"face": {"long": 1.06, "nose": 1.06, "width": 0.96, "cheek": -0.004}, "paint": {"stubble": 0.9, "freckles": 20},
		"props": ["straw_hat", "crook"], "pose": "staff", "anim": "Idle"},
	&"farmer": {"gender": "male", "wear": PEASANT, "dye": {"main": Color(0.22, 0.4, 0.1), "light": Color(0.86, 0.7, 0.46)},
		"skin": Color(0.95, 0.74, 0.6), "iris": Color(0.3, 0.5, 0.3), "hair": "Hair_Buzzed", "beard": "full", "hair_color": GINGER,
		"face": {"width": 1.06, "cheek": 0.008, "nose": 1.12, "broad": 1.06}, "paint": {"rosy": 0.9, "freckles": 40},
		"props": ["flat_cap"], "anim": "TreeChopping"},
	&"miller": {"gender": "male", "wear": PEASANT, "dye": {"main": Color(0.84, 0.8, 0.7), "light": Color(0.99, 0.97, 0.93)},
		"skin": Color(0.99, 0.86, 0.78), "iris": Color(0.35, 0.55, 0.75), "hair": "Hair_SimpleParted", "beard": "mustache", "hair_color": PEPPER,
		"face": {"head": 1.03, "width": 1.11, "cheek": 0.014, "nose": 1.18, "long": 0.95, "broad": 1.08},
		"paint": {"flour": 1.0, "rosy": 0.8}, "props": ["miller_cap"], "anim": "Idle_Rail"},
	&"lord": {"gender": "male", "wear": RANGER, "dye": {"main": Color(0.55, 0.03, 0.09)},
		"skin": Color(0.98, 0.9, 0.84), "iris": Color(0.35, 0.45, 0.6), "hair": "Hair_SimpleParted", "beard": "goatee", "hair_color": PEPPER,
		"face": {"long": 1.09, "nose": 1.12, "hook": 0.008, "width": 0.92, "cheek": -0.01, "brow": 0.006, "chin": [0.008, 0.01]},
		"paint": {"dark_eyes": 0.6, "age": 0.75},
		"props": ["fur_hat", "fur_collar_dark"], "anim": "Idle_FoldArms"},
	&"daughter": {"gender": "female", "wear": PEASANT, "dye": {"main": Color(0.3, 0.52, 0.88), "light": Color(0.99, 0.97, 0.95)},
		"skin": Color(1.0, 0.93, 0.87), "iris": Color(0.25, 0.55, 0.9), "hair": "Hair_Long", "hair_color": GOLDEN,
		"face": {"eye": 1.13, "nose": 0.82, "jaw": 0.92, "chin": [-0.004, -0.004], "head": 0.96},
		"paint": {"rosy": 0.8, "lips": Color(0.8, 0.34, 0.34)}, "props": ["wreath"], "anim": "Crouch_Idle"},
	&"hunter": {"gender": "male", "wear": ["Ranger_Body", "Ranger_Legs", "Ranger_Feet_Boots", "Ranger_Arms", "Ranger_Head_Hood", "Ranger_Acc_Pauldron"],
		"dye": {"main": Color(0.2, 0.34, 0.1)}, "skin": Color(0.8, 0.6, 0.46), "iris": Color(0.4, 0.45, 0.15), "hair": "", "beard": "short",
		"hair_color": DARK, "face": {"brow": 0.008, "nose": 1.05, "cheek": -0.006, "jaw": 1.04}, "paint": {"stubble": 1.0, "scar": 1.0},
		"props": ["quiver"], "anim": "Idle_FoldArms"},
	&"druid": {"gender": "female", "wear": ["Druid1_Body", "Druid1_Legs", "Druid1_Feet"],
		"skin": Color(0.93, 0.8, 0.68), "iris": Color(0.15, 0.75, 0.35), "hair": "Hair_Long", "hair_color": COPPER,
		"face": {"eye": 1.05, "chin": [0.004, 0.003], "cheek": -0.004}, "paint": {"warpaint": Color(0.12, 0.5, 0.2), "freckles": 30},
		"props": ["antlers"], "anim": "Idle_Lantern"},
	&"foreman": {"gender": "male", "wear": PEASANT, "dye": {"main": Color(0.34, 0.27, 0.2), "light": Color(0.62, 0.56, 0.46)},
		"skin": Color(0.86, 0.68, 0.55), "iris": Color(0.25, 0.3, 0.35), "hair": "", "beard": "cossack", "hair_color": GRAY,
		"face": {"width": 1.06, "jaw": 1.18, "nose": 1.14, "brow": 0.009, "chin": [0.005, 0.009], "broad": 1.08},
		"paint": {"soot": 0.7, "stubble": 0.8, "age": 0.5}, "props": ["miner_cap"], "anim": "TreeChopping"},
	&"gravedigger": {"gender": "male", "wear": ["Ranger_Body", "Ranger_Legs", "Ranger_Feet_Boots", "Ranger_Arms", "Ranger_Head_Hood"],
		"dye": {"main": Color(0.12, 0.11, 0.16)}, "skin": Color(0.84, 0.8, 0.79), "iris": Color(0.5, 0.55, 0.6), "hair": "",
		"hair_color": PEPPER, "face": {"cheek": -0.016, "nose": 1.1, "long": 1.1, "width": 0.93, "brow": 0.009},
		"paint": {"dark_eyes": 1.0, "age": 0.7, "stubble": 0.6}, "anim": "TreeChopping"},
	&"mykola": {"gender": "male", "wear": PEASANT, "dye": {"main": Color(0.3, 0.22, 0.16), "light": Color(0.7, 0.66, 0.56)},
		"skin": Color(0.9, 0.74, 0.62), "iris": Color(0.32, 0.22, 0.1), "hair": "Hair_SimpleParted", "hair_color": AUBURN,
		"face": {"long": 0.97, "nose": 0.95, "cheek": -0.008, "eye": 1.05}, "paint": {"stubble": 0.5, "freckles": 30, "dark_eyes": 0.5},
		"props": ["flat_cap"], "anim": "Idle"},
	&"boy": {"gender": "male", "wear": PEASANT, "dye": {"main": Color(0.12, 0.3, 0.55), "light": Color(0.97, 0.93, 0.82)},
		"skin": Color(1.0, 0.89, 0.8), "iris": Color(0.25, 0.5, 0.75), "hair": "Hair_SimpleParted", "hair_color": GINGER,
		"face": {"width": 1.06, "long": 0.92, "nose": 0.82, "eye": 1.18, "cheek": 0.012, "jaw": 0.92}, "paint": {"rosy": 1.0, "freckles": 45},
		"anim": "Idle_Talking"},
	&"witch": {"gender": "female", "wear": PEASANT, "dye": {"main": Color(0.2, 0.06, 0.3), "light": Color(0.32, 0.26, 0.4)},
		"skin": Color(0.74, 0.86, 0.66), "iris": Color(0.95, 0.7, 0.05), "hair": "Hair_Long", "hair_color": Color(0.74, 0.84, 0.78),
		"face": {"nose": 1.34, "hook": 0.014, "chin": [0.003, 0.016], "cheek": -0.01},
		"paint": {"age": 1.0, "warts": 3, "lips": Color(0.4, 0.12, 0.3), "dark_eyes": 0.8}, "props": ["witch_hat"], "anim": "Idle_Lantern"},
	&"captain": {"gender": "male", "wear": ["Tank3_Body", "Tank3_Legs", "Tank3_Feet"],
		"skin": Color(0.86, 0.68, 0.54), "iris": Color(0.28, 0.4, 0.65), "hair": "", "beard": "cossack", "hair_color": DARK,
		"face": {"jaw": 1.09, "nose": 1.11, "brow": 0.008, "broad": 1.05}, "paint": {"scar": 1.0, "age": 0.4, "stubble": 0.7},
		"props": ["cossack_hat"], "anim": "Idle_FoldArms"},
}
## Рухи, що їх можуть грати жителі (кліпи зберігаються окремо).
const CLIPS := ["Idle_FoldArms", "TreeChopping", "Idle_Lantern", "Idle_Rail", "Yes", "Idle_No"]
## Рухи з Universal Animation Library 1 (для тих, хто йде за героєм або стоїть, зіщулившись).
const CLIPS1 := ["Walk", "Jog_Fwd", "Idle", "Crouch_Idle", "Idle_Talking"]
## Яку частку трикутників тіла лишити (з відстані камери більшого не видно),
## але не більше BODY_TRIS: важкі комплекти броні інакше вдвічі дорожчі.
## Очі й брови не спрощуються: це дрібні латки, спрощення їх з'їдає.
const KEEP_RATIO := 0.3
const BODY_TRIS := 3400
const HEAD_RATIO := 0.45
const HEAD_TRIS := 3600
## Очі — дві кульки: їх можна спрощувати сильно.
const EYE_TRIS := 560
## Кістки, яких анімація жителів не рухає: пальці й кінцеві "листки".
const STILL_BONES := ["index_", "middle_", "pinky_", "ring_", "thumb_", "_leaf"]

const ATLAS_SIZE := 1024
## Наскільки темнішає повністю металева ділянка в малюнку атласу.
const METAL_SHADE := 0.5

## Пози пальців із першого кадру кожної анімації: назва кліпу -> {кістка: поворот}.
var _finger_poses := {}
var _export_dir := ""

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(ANIM_DIR)
	var atlas_only := "--atlas" in OS.get_cmdline_user_args()
	var only := PackedStringArray()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",", false)
		elif arg.begins_with("--export="):
			_export_dir = arg.trim_prefix("--export=")
	if not atlas_only:
		_save_clips()
	var failed := 0
	for id: StringName in LOOKS:
		if not only.is_empty() and not only.has(String(id)):
			continue
		var npc := _assemble(id, LOOKS[id], atlas_only)
		if npc == null:
			if not atlas_only:
				failed += 1
			continue
		var packed := PackedScene.new()
		_own(npc, npc)
		packed.pack(npc)
		var err := ResourceSaver.save(packed, OUT_DIR + String(id) + ".scn")
		print("NPC ", id, " err=", err)
		npc.free()
	print("NPC готово, помилок ", failed)
	get_tree().quit(0 if failed == 0 else 1)

# --- анімації ---

func _save_clips() -> void:
	_save_clips_from(UAL, CLIPS)
	_save_clips_from(UAL1, CLIPS1)

func _save_clips_from(source_path: String, names: Array) -> void:
	var lib_scene: Node = load(source_path).instantiate()
	var player: AnimationPlayer = lib_scene.find_children("*", "AnimationPlayer", true, false)[0]
	for clip: String in names:
		var anim: Animation = player.get_animation(clip).duplicate(true)
		# Імпорт сам зробив зацикленими ті, що мали суфікс _Loop; "Так" — разовий.
		if clip == "Yes":
			anim.loop_mode = Animation.LOOP_NONE
		var poses := {}
		for track in range(anim.get_track_count() - 1, -1, -1):
			var bone := String(anim.track_get_path(track).get_concatenated_subnames())
			var kind := anim.track_get_type(track)
			var still := false
			for marker: String in STILL_BONES:
				if bone.contains(marker):
					still = true
			if still and kind == Animation.TYPE_ROTATION_3D and anim.track_get_key_count(track) > 0:
				poses[bone] = anim.track_get_key_value(track, 0)
			# Масштаб кісток не міняється; зсув потрібен лише тазу.
			var extra := kind == Animation.TYPE_SCALE_3D or (kind == Animation.TYPE_POSITION_3D and bone != "pelvis" and bone != "root")
			if still or extra:
				anim.remove_track(track)
		_finger_poses[clip] = poses
		ResourceSaver.save(anim, ANIM_DIR + clip + ".res")
	lib_scene.free()

## Позиції кісток у кадрі 0 кліпу (простір скелета), з підмінами поворотів.
func _pose(skeleton: Skeleton3D, anim: Animation, overrides: Dictionary) -> Array[Transform3D]:
	var rotations := {}
	var positions := {}
	for track in anim.get_track_count():
		var bone := String(anim.track_get_path(track).get_concatenated_subnames())
		if anim.track_get_key_count(track) == 0:
			continue
		if anim.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			rotations[bone] = anim.track_get_key_value(track, 0)
		elif anim.track_get_type(track) == Animation.TYPE_POSITION_3D:
			positions[bone] = anim.track_get_key_value(track, 0)
	var globals: Array[Transform3D] = []
	globals.resize(skeleton.get_bone_count())
	var done := PackedByteArray()
	done.resize(skeleton.get_bone_count())
	for i in skeleton.get_bone_count():
		_bone_global(skeleton, i, rotations, positions, overrides, globals, done)
	return globals

func _bone_global(skeleton: Skeleton3D, i: int, rotations: Dictionary, positions: Dictionary, overrides: Dictionary,
		globals: Array[Transform3D], done: PackedByteArray) -> Transform3D:
	if done[i] != 0:
		return globals[i]
	var bone_name := skeleton.get_bone_name(i)
	var local := skeleton.get_bone_rest(i)
	if positions.has(bone_name):
		local.origin = positions[bone_name]
	var rot: Quaternion = overrides.get(bone_name, rotations.get(bone_name, local.basis.get_rotation_quaternion()))
	local.basis = Basis(rot).scaled(local.basis.get_scale())
	var parent := skeleton.get_bone_parent(i)
	globals[i] = local if parent < 0 else _bone_global(skeleton, parent, rotations, positions, overrides, globals, done) * local
	done[i] = 1
	return globals[i]

## Повороти кісток руки, щоб лікоть і кисть опинились у заданих точках.
func _reach(skeleton: Skeleton3D, anim: Animation, side: String, elbow_at: Vector3, hand_at: Vector3, overrides: Dictionary) -> void:
	for step: Array in [["upperarm_", "lowerarm_", elbow_at], ["lowerarm_", "hand_", hand_at]]:
		var globals := _pose(skeleton, anim, overrides)
		var bone := skeleton.find_bone(String(step[0]) + side)
		var child := skeleton.find_bone(String(step[1]) + side)
		var from := (globals[child].origin - globals[bone].origin).normalized()
		var to := ((step[2] as Vector3) - globals[bone].origin).normalized()
		var turned := Basis(Quaternion(from, to)) * globals[bone].basis.orthonormalized()
		var parent := globals[skeleton.get_bone_parent(bone)].basis.orthonormalized()
		overrides[String(step[0]) + side] = (parent.inverse() * turned).get_rotation_quaternion()

## Постава вартового чи пастуха: повороти рук.
func _pose_overrides(skeleton: Skeleton3D, anim: Animation, pose: String) -> Dictionary:
	var overrides := {}
	var globals := _pose(skeleton, anim, overrides)
	var right := globals[skeleton.find_bone("upperarm_r")].origin
	var sr := signf(right.x)
	var elbow := right + Vector3(sr * 0.085, -0.255, 0.02)
	_reach(skeleton, anim, "r", elbow, elbow + Vector3(sr * 0.03, 0.04, 0.245), overrides)
	if pose == "guard":
		var left := globals[skeleton.find_bone("upperarm_l")].origin
		var sl := signf(left.x)
		var low := left + Vector3(sl * 0.11, -0.27, 0.0)
		_reach(skeleton, anim, "l", low, low + Vector3(sl * -0.02, -0.1, 0.23), overrides)
	return overrides

## Клон кліпу з нерухомими руками (повороти з overrides).
func _posed_clip(clip: String, overrides: Dictionary, pose: String) -> Animation:
	var anim: Animation = (load(ANIM_DIR + clip + ".res") as Animation).duplicate(true)
	var sample := String(anim.track_get_path(0)).get_slice(":", 0)
	for bone: String in overrides:
		for track in range(anim.get_track_count() - 1, -1, -1):
			if anim.track_get_type(track) == Animation.TYPE_ROTATION_3D \
					and String(anim.track_get_path(track).get_concatenated_subnames()) == bone:
				anim.remove_track(track)
		var added := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(added, NodePath(sample + ":" + bone))
		anim.rotation_track_insert_key(added, 0.0, overrides[bone])
	var path := ANIM_DIR + clip + "_" + pose + ".res"
	ResourceSaver.save(anim, path)
	return load(path)

# --- збирання ---

## Збирає жителя. atlas_only — лише записати атлас (PNG) і вийти.
func _assemble(id: StringName, look: Dictionary, atlas_only: bool) -> Node3D:
	var gender: String = look.gender
	var gear := {}
	var closed := false
	for part: String in look.wear:
		var slot := "helmet" if part.contains("Head") else "body_%d" % gear.size()
		gear[slot] = {"parts": [part], "tint": Color.WHITE}
		if part.contains("Head") and CharacterBuilder._is_closed_helmet(part):
			closed = true
	var model := CharacterBuilder.build({"gender": gender, "skin": 1, "hair": 0, "hair_color": 1, "beard": false, "eyes": 0}, gear)
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var body_skin: Skin = null
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if String(mesh.name).to_lower().begins_with("superhero"):
			body_skin = mesh.skin
	if body_skin == null:
		push_error("NPC %s: немає тіла" % id)
		model.free()
		return null
	var pieces: Array = []
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or mesh.skin == null:
			continue
		_add_pieces(pieces, mesh, look, body_skin)
	# Шолом насунутий на очі — трохи підіймаємо (helmet_lift).
	var lift: float = look.get("helmet_lift", 0.0)
	if lift > 0.0:
		for piece: Dictionary in pieces:
			var texture: Texture2D = piece.texture
			if texture != null and texture.resource_path.contains("_Head"):
				var v: PackedVector3Array = piece.v
				for k in v.size():
					v[k] += Vector3(0.0, lift, -lift * 0.25)
				piece.v = v
				print("NPC ", id, " шолом піднято: ", v.size())

	var neck_y := skeleton.get_bone_global_rest(skeleton.find_bone("neck_01")).origin.y
	var skin_points := PackedVector3Array()
	var eye_points := PackedVector3Array()
	for piece: Dictionary in pieces:
		if piece.kind == "skin":
			for p: Vector3 in piece.v:
				if p.y > neck_y:
					skin_points.append(p)
		elif piece.kind == "eyes":
			eye_points.append_array(piece.v)
	var lm: Dictionary = Faces.landmarks(skin_points, eye_points, neck_y)
	print("NPC ", id, " обличчя: шия %.3f очі %.3f ніс %.3f/%.3f рот %.3f підборіддя %.3f маківка %.3f ширина %.3f" % [
		neck_y, lm.eye_y, (lm.nose as Vector3).y, (lm.nose as Vector3).z, lm.mouth_y, lm.chin_y, lm.top, lm.rx])
	# Малюнок на шкірі робиться за точками ДО деформації — тож деформація несе його з собою.
	var paint_uvs := PackedVector2Array()
	var paint_points := PackedVector3Array()
	for piece: Dictionary in pieces:
		if piece.kind != "skin":
			continue
		var idx: PackedInt32Array = piece.i
		for t in range(0, idx.size(), 3):
			if maxf(piece.v[idx[t]].y, maxf(piece.v[idx[t + 1]].y, piece.v[idx[t + 2]].y)) < neck_y:
				continue
			for k in 3:
				paint_uvs.append(piece.uv[idx[t + k]])
				paint_points.append(piece.v[idx[t + k]])

	var props: Array = look.get("props", [])
	var hat := false
	var scarf := false
	for prop: String in props:
		for hat_name: String in HATS:
			if prop.begins_with(hat_name):
				hat = true
		if prop.begins_with("headscarf"):
			scarf = true
	var hair_color: Color = look.get("hair_color", BROWN)
	var hair_name: String = look.get("hair", "")
	if hair_name != "" and not closed:
		_add_hair(pieces, hair_name, hair_color, body_skin, lm, "", hat, scarf)
	var beard: String = look.get("beard", "")
	if beard != "":
		_add_hair(pieces, "Hair_Beard", hair_color, body_skin, lm, beard, false, false)

	# Деформація обличчя (і плечей) — однакова для всіх частин.
	var face: Dictionary = look.get("face", {})
	var morphed_lm := lm.duplicate()
	morphed_lm.eye_l = Faces.morph(lm.eye_l, face, lm)
	morphed_lm.eye_r = Faces.morph(lm.eye_r, face, lm)
	for piece: Dictionary in pieces:
		var v: PackedVector3Array = piece.v
		for k in v.size():
			v[k] = Faces.morph(v[k], face, lm)
		piece.v = v

	var head := _head_box(pieces, morphed_lm, neck_y)
	var figure := {"points": PackedVector3Array(), "neck_y": neck_y, "scale": neck_y / 1.545}
	for piece: Dictionary in pieces:
		if piece.kind == "cloth" or piece.kind == "skin" or piece.kind == "flat" or piece.kind == "hand":
			figure.points.append_array(piece.v)

	var pose: String = look.get("pose", "")
	var overrides := {}
	var globals: Array[Transform3D] = []
	if not atlas_only:
		var idle_clip: Animation = load(ANIM_DIR + "Idle.res")
		if pose != "":
			overrides = _pose_overrides(skeleton, idle_clip, pose)
		globals = _pose(skeleton, idle_clip, overrides)
	var parts := _make_props(props, head, figure, skeleton, body_skin, globals, pose, atlas_only)

	# Атлас: по плитці на кожну текстуру (з відтінком) і палітра речей.
	var atlas_path := PEOPLE + "atlas_%s.png" % id
	var tiles := _atlas_tiles(pieces)
	if atlas_only:
		_write_atlas(tiles, atlas_path, look, lm, paint_uvs, paint_points, String(id).hash())
		model.free()
		return null
	if not ResourceLoader.exists(atlas_path):
		push_error("Немає атласу %s — спершу запусти з -- --atlas і зроби імпорт" % atlas_path)
		model.free()
		return null

	var merged := _merge(pieces, tiles)
	var material := _atlas_material(load(atlas_path), String(id))
	var keep := PackedByteArray()
	for piece: Dictionary in pieces:
		var mark := 1 if piece.kind == "eyes" else (2 if piece.kind == "brow" else 0)
		for k in (piece.v as PackedVector3Array).size():
			keep.append(mark)
	var mesh := _slim(merged, keep, parts, tiles, body_skin, material, neck_y - 0.03)
	print("NPC ", id, ": частин ", pieces.size(), "+", parts.size(), ", трикутників ",
		(merged[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, " -> ", _triangles(mesh))

	var root := Node3D.new()
	root.name = String(id).capitalize()
	var armature := Node3D.new()
	armature.name = "Armature"
	armature.transform = (skeleton.get_parent() as Node3D).transform
	root.add_child(armature)
	var bones := skeleton.duplicate(0) as Skeleton3D
	for child in bones.get_children():
		bones.remove_child(child)
		child.free()
	bones.name = "Skeleton3D"
	armature.add_child(bones)
	model.free()
	var visual := MeshInstance3D.new()
	visual.name = "Body"
	visual.mesh = mesh
	visual.skin = body_skin
	visual.skeleton = NodePath("..")
	bones.add_child(visual)
	var anim_name: String = look.anim
	# Пальці — у позі з першого кадру своєї анімації (доріжок пальців немає);
	# рука з алебардою чи гирлиґою стиснута, як у дроворуба.
	var finger: Dictionary = _finger_poses.get(anim_name, {})
	var grip: Dictionary = _finger_poses.get("TreeChopping", {})
	for bone_name: String in finger:
		var value: Quaternion = finger[bone_name]
		if pose != "" and grip.has(bone_name) and (bone_name.ends_with("_r") or pose == "guard"):
			value = grip[bone_name]
		var index := bones.find_bone(bone_name)
		if index >= 0:
			bones.set_bone_pose_rotation(index, value)
	var animation_player := AnimationPlayer.new()
	animation_player.name = "AnimationPlayer"
	root.add_child(animation_player)
	var library := AnimationLibrary.new()
	for clip: String in CLIPS + CLIPS1:
		var animation: Animation = load(ANIM_DIR + clip + ".res")
		if pose != "" and (clip == "Idle" or clip == "Yes"):
			animation = _posed_clip(clip, overrides, pose)
		library.add_animation(clip, animation)
	animation_player.add_animation_library(&"", library)
	animation_player.autoplay = anim_name
	root.set_meta(&"idle_anim", anim_name)
	if _export_dir != "":
		_export(id, mesh, bones, body_skin, globals, atlas_path)
	return root

## Поверхні меша як частини у просторі скелета (4 ваги, прив'язка тіла).
func _add_pieces(pieces: Array, visual: MeshInstance3D, look: Dictionary, target: Skin) -> void:
	for surface in visual.mesh.get_surface_count():
		var arrays := visual.mesh.surface_get_arrays(surface)
		if arrays[Mesh.ARRAY_INDEX] == null or (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
			continue
		var base := visual.mesh.surface_get_material(surface) as BaseMaterial3D
		var active := visual.get_surface_override_material(surface) as BaseMaterial3D
		if active == null:
			active = base
		var title := base.resource_name.to_lower() if base != null else ""
		var kind := "cloth"
		if title.contains("superhero"):
			kind = "skin"
		elif title.contains("regular"):
			kind = "hand"
		elif title.contains("eye"):
			kind = "eyes"
		elif title.contains("hair"):
			kind = "brow"
		var texture: Texture2D = active.albedo_texture if active != null else null
		var color: Color = active.albedo_color if active != null else Color(0.4, 0.35, 0.3)
		var skin_tone: Color = look.get("skin", Color.WHITE)
		if (kind == "skin" or kind == "hand") and base != null:
			color = base.albedo_color * skin_tone
		elif kind == "eyes" and base != null:
			color = base.albedo_color
		elif kind == "brow" and base != null:
			color = base.albedo_color * (look.get("hair_color", BROWN) as Color)
		if texture == null:
			kind = "flat"
		var format: int = visual.mesh.call("surface_get_format", surface)
		var piece := _to_target(arrays, visual.skin, target, visual.transform, (format & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS) != 0)
		piece["kind"] = kind
		piece["texture"] = texture
		piece["color"] = color
		piece["material"] = active
		pieces.append(piece)

## Масиви частини -> простір і прив'язка тіла, по 4 кістки на вершину.
func _to_target(arrays: Array, skin: Skin, target: Skin, xf: Transform3D, eight: bool) -> Dictionary:
	var bind_index := {}
	for i in target.get_bind_count():
		bind_index[String(target.get_bind_name(i))] = i
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs := PackedVector2Array()
	if arrays[Mesh.ARRAY_TEX_UV] != null:
		uvs = arrays[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var per := 8 if eight else 4
	var rebind: Array[Transform3D] = []
	var remap_bone := PackedInt32Array()
	var differs := false
	for i in skin.get_bind_count():
		var index: int = bind_index[String(skin.get_bind_name(i))]
		remap_bone.append(index)
		var change := target.get_bind_pose(index).affine_inverse() * skin.get_bind_pose(i)
		rebind.append(change)
		if not change.is_equal_approx(Transform3D.IDENTITY):
			differs = true
	var out_v := PackedVector3Array()
	var out_n := PackedVector3Array()
	var out_uv := PackedVector2Array()
	var out_b := PackedInt32Array()
	var out_w := PackedFloat32Array()
	var out_i := PackedInt32Array()
	var remap := {}
	for index in indices:
		if not remap.has(index):
			remap[index] = out_v.size()
			var pairs := []
			for k in per:
				pairs.append([weights[index * per + k], bones[index * per + k]])
			pairs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
			var sum := 0.0
			for k in 4:
				sum += float(pairs[k][0])
			var vertex := xf * vertices[index]
			var normal := (xf.basis * normals[index]).normalized()
			var moved := Vector3.ZERO
			var turned := Vector3.ZERO
			for k in 4:
				var weight := float(pairs[k][0]) / sum if sum > 0.0 else (1.0 if k == 0 else 0.0)
				var bone := int(pairs[k][1])
				out_b.append(remap_bone[bone])
				out_w.append(weight)
				if differs and weight > 0.0:
					moved += (rebind[bone] * vertex) * weight
					turned += (rebind[bone].basis * normal) * weight
			out_v.append(moved if differs else vertex)
			out_n.append(turned.normalized() if differs else normal)
			var uv := uvs[index] if not uvs.is_empty() else Vector2.ZERO
			if uv.x < 0.0 or uv.x > 1.0:
				uv.x = fposmod(uv.x, 1.0)
			if uv.y < 0.0 or uv.y > 1.0:
				uv.y = fposmod(uv.y, 1.0)
			out_uv.append(uv)
		out_i.append(remap[index])
	return {"v": out_v, "n": out_n, "uv": out_uv, "b": out_b, "w": out_w, "i": out_i}

## Волосся чи борода з набору. style — вид бороди; hat — прибрати те, що під капелюхом.
func _add_hair(pieces: Array, file: String, color: Color, target: Skin, lm: Dictionary, style: String, hat: bool, scarf: bool) -> void:
	var scene: Node3D = load(PEOPLE + file + ".gltf").instantiate()
	for visual: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for surface in visual.mesh.get_surface_count():
			var arrays := visual.mesh.surface_get_arrays(surface)
			var material := visual.mesh.surface_get_material(surface) as BaseMaterial3D
			var format: int = visual.mesh.call("surface_get_format", surface)
			var piece := _to_target(arrays, visual.skin, target, visual.transform, (format & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS) != 0)
			piece["kind"] = "hair"
			piece["texture"] = material.albedo_texture
			piece["color"] = material.albedo_color * color
			piece["material"] = material
			if style != "":
				_shape_beard(piece, style, lm)
			if hat:
				_trim_hair(piece, lm, scarf)
			if not (piece.i as PackedInt32Array).is_empty():
				pieces.append(piece)
	scene.free()

## Бороди з однієї моделі: вуса, козацькі вуса, еспаньйолка, довга, коротка.
func _shape_beard(piece: Dictionary, style: String, lm: Dictionary) -> void:
	var v: PackedVector3Array = piece.v
	var idx: PackedInt32Array = piece.i
	var mouth: float = lm.mouth_y
	var nose: Vector3 = lm.nose
	if style == "mustache" or style == "cossack" or style == "goatee" or style == "twirl":
		var kept := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			var c := (v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0
			var upper := c.y > mouth - 0.004 and c.y < nose.y + 0.002 and c.z > float(lm.front) - 0.035 and absf(c.x) < 0.048
			var chin := style == "goatee" and c.y <= mouth - 0.004 and absf(c.x) < 0.027 and c.z > float(lm.front) - 0.05
			if upper or chin:
				kept.append_array(PackedInt32Array([idx[t], idx[t + 1], idx[t + 2]]))
		piece.i = kept
	for k in v.size():
		var p := v[k]
		if style == "cossack":
			var out := maxf(absf(p.x) - 0.012, 0.0)
			# Густі вуса: товщі спереду, кінці звисають і розходяться.
			p.y = mouth + 0.004 + (p.y - mouth - 0.004) * 1.45 - out * 1.7
			p.x *= 1.16
			p.z += 0.006 - out * 0.06
		elif style == "twirl":
			# Підкручені вгору кінчики.
			var out := maxf(absf(p.x) - 0.016, 0.0)
			p.y += out * out * 42.0
			p.x *= 1.24
			p.z += 0.004 - out * 0.05
		elif style == "long" and p.y < mouth - 0.022:
			var drop := mouth - 0.022 - p.y
			p.y -= drop * 1.5
			p.z += drop * 0.55
			p.x *= maxf(1.0 - drop * 3.0, 0.55)
		elif style == "short":
			p = Vector3(0.0, mouth - 0.008, nose.z - 0.065).lerp(p, 0.93)
		v[k] = p
	piece.v = v

## Волосся над лінією капелюха прибирається (щоб не стирчало крізь нього).
func _trim_hair(piece: Dictionary, lm: Dictionary, scarf: bool) -> void:
	var v: PackedVector3Array = piece.v
	var idx: PackedInt32Array = piece.i
	var kept := PackedInt32Array()
	var eye_y: float = lm.eye_y
	for t in range(0, idx.size(), 3):
		var low := minf(v[idx[t]].y, minf(v[idx[t + 1]].y, v[idx[t + 2]].y))
		var z := (v[idx[t]].z + v[idx[t + 1]].z + v[idx[t + 2]].z) / 3.0
		var limit := eye_y + 0.055
		if scarf:
			limit = eye_y + (0.09 if z > float(lm.cz) + 0.02 else -0.03)
		if low > limit:
			continue
		kept.append_array(PackedInt32Array([idx[t], idx[t + 1], idx[t + 2]]))
	piece.i = kept

## Розміри голови для капелюхів (шкіра над бровами й волосся під крисами).
func _head_box(pieces: Array, lm: Dictionary, neck_y: float) -> Dictionary:
	var eye_y: float = lm.eye_y
	var rx := 0.06
	var zmin := 1.0
	var zmax := -1.0
	var top := eye_y + 0.1
	var front := -1.0
	for piece: Dictionary in pieces:
		if piece.kind == "eyes":
			for p: Vector3 in piece.v:
				front = maxf(front, p.z)
		if piece.kind != "skin" and piece.kind != "hair":
			continue
		var hair: bool = piece.kind == "hair"
		for index: int in piece.i:
			var p: Vector3 = piece.v[index]
			if p.y < neck_y:
				continue
			if not hair:
				top = maxf(top, p.y)
			if p.y > eye_y + 0.03 and (not hair or p.y < eye_y + 0.075):
				rx = maxf(rx, absf(p.x))
				zmin = minf(zmin, p.z)
				zmax = maxf(zmax, p.z)
	return {"c": Vector3(0.0, eye_y, (zmin + zmax) * 0.5), "rx": rx, "rz": (zmax - zmin) * 0.5, "eye_y": eye_y,
		"top": top, "front": front, "eye_l": lm.eye_l, "eye_r": lm.eye_r}

## Дрібні речі: масиви з UV у палітру, вага на одну кістку. Щит, алебарда й
## гирлиґа будуються там, де руки стоять у поставі, і переносяться в позу спокою.
func _make_props(names: Array, head: Dictionary, figure: Dictionary, skeleton: Skeleton3D, skin: Skin,
		globals: Array[Transform3D], pose: String, atlas_only: bool) -> Array:
	var wanted := names.duplicate()
	if pose == "guard":
		wanted.append_array(["halberd", "shield"])
	var parts: Array = []
	for prop: String in wanted:
		var posed := prop == "halberd" or prop == "shield" or prop == "crook"
		if posed and atlas_only:
			continue
		var made: Array = []
		match prop:
			"straw_hat":
				made = [Props.straw_hat(head)]
			"straw_hat_blue":
				made = [Props.straw_hat(head, Props.BLUE)]
			"flat_cap":
				made = [Props.flat_cap(head)]
			"flat_cap_black":
				made = [Props.flat_cap(head, Props.BLACK)]
			"miller_cap":
				made = [Props.miller_cap(head)]
			"fur_hat":
				made = [Props.fur_hat(head, Props.RED, Props.WHITE)]
			"cossack_hat":
				made = [Props.cossack_hat(head)]
			"witch_hat":
				made = [Props.witch_hat(head)]
			"miner_cap":
				made = [Props.miner_cap(head)]
			"beret":
				made = [Props.beret(head)]
			"headscarf":
				made = [Props.headscarf(head)]
			"headscarf_blue":
				made = [Props.headscarf(head, Props.SKY, Props.YELLOW)]
			"wreath":
				made = [Props.wreath(head)]
			"antlers":
				made = [Props.antlers(head)]
			"spectacles":
				made = [Props.spectacles(head)]
			"apron":
				made = Props.apron(figure)
			"apron_tan":
				made = Props.apron(figure, Props.TAN)
			"fur_collar":
				made = [Props.fur_collar(figure, Props.WHITE)]
			"fur_collar_dark":
				made = [Props.fur_collar(figure)]
			"quiver":
				made = [Props.quiver(figure)]
			"halberd", "crook":
				var hand := globals[skeleton.find_bone("hand_r")].origin
				var knuckle := globals[skeleton.find_bone("middle_01_r")].origin
				var grip := hand.lerp(knuckle, 0.8)
				made = [_unpose(Props.halberd(grip) if prop == "halberd" else Props.crook(grip), skeleton, skin, globals)]
			"shield":
				var elbow := globals[skeleton.find_bone("lowerarm_l")].origin
				var wrist := globals[skeleton.find_bone("hand_l")].origin
				var side := signf(elbow.x)
				var normal := Vector3(side * 0.58, 0.0, 0.81).normalized()
				var xf := Transform3D(Basis(Vector3.UP.cross(normal), Vector3.UP, normal), elbow.lerp(wrist, 0.6) + normal * 0.075)
				made = [_unpose(Props.shield(xf), skeleton, skin, globals)]
			_:
				push_error("Невідома річ: " + prop)
		for part: Dictionary in made:
			parts.append(Props.orient(part))
	return parts

## Вершини, задані в поставі, -> у позу спокою (щоб кістка повернула їх на місце).
func _unpose(part: Dictionary, skeleton: Skeleton3D, skin: Skin, globals: Array[Transform3D]) -> Dictionary:
	var bone := skeleton.find_bone(part.bone)
	var bind := Transform3D.IDENTITY
	for i in skin.get_bind_count():
		if String(skin.get_bind_name(i)) == part.bone:
			bind = skin.get_bind_pose(i)
	var back := (globals[bone] * bind).affine_inverse()
	var v: PackedVector3Array = part.v
	var n: PackedVector3Array = part.n
	for k in v.size():
		v[k] = back * v[k]
		n[k] = (back.basis * n[k]).normalized()
	part.v = v
	part.n = n
	return part

# --- атлас ---

## Плитки: шкіра 512; тканини 512 (до двох) чи 256; решта менші; палітра 256.
func _atlas_tiles(pieces: Array) -> Dictionary:
	var tiles := {}
	var cloth := 0
	for piece: Dictionary in pieces:
		var key := _tile_key(piece)
		if tiles.has(key):
			continue
		if piece.kind == "cloth":
			cloth += 1
		var material := piece.material as BaseMaterial3D
		var tile := {"kind": piece.kind, "texture": piece.texture, "color": piece.color, "metal": null,
			"metal_channel": 0, "metallic": 0.0, "size": 256}
		if material != null and piece.kind == "cloth":
			tile.metal = material.metallic_texture
			tile.metal_channel = material.metallic_texture_channel
			tile.metallic = material.metallic
		tiles[key] = tile
	for key: String in tiles:
		match String(tiles[key].kind):
			"skin":
				tiles[key].size = 512
			"cloth":
				tiles[key].size = 512 if cloth <= 2 else 256
			"eyes", "brow":
				tiles[key].size = 128
			"flat":
				tiles[key].size = 64
	tiles["palette"] = {"kind": "palette", "size": 256}
	_pack(tiles)
	return tiles

func _tile_key(piece: Dictionary) -> String:
	if piece.kind == "flat":
		return "flat|" + (piece.color as Color).to_html()
	return "%s|%s|%s" % [piece.kind, (piece.texture as Texture2D).resource_path, (piece.color as Color).to_html()]

## Розкладка плиток по атласу: більші першими, кожна — кратно своєму розміру.
func _pack(tiles: Dictionary) -> void:
	var order: Array = tiles.keys()
	order.sort_custom(func(a: String, b: String) -> bool:
		return int(tiles[a].size) > int(tiles[b].size) if int(tiles[a].size) != int(tiles[b].size) else a < b)
	var used := {}
	for key: String in order:
		var size: int = tiles[key].size
		var placed := false
		while not placed and size >= 64:
			var cells := size / 64
			for gy in range(0, ATLAS_SIZE / 64, cells):
				for gx in range(0, ATLAS_SIZE / 64, cells):
					if placed:
						continue
					var free := true
					for y in cells:
						for x in cells:
							if used.has(Vector2i(gx + x, gy + y)):
								free = false
					if free:
						for y in cells:
							for x in cells:
								used[Vector2i(gx + x, gy + y)] = true
						tiles[key]["rect"] = Rect2i(gx * 64, gy * 64, size, size)
						placed = true
			if not placed:
				size /= 2
		if not placed:
			push_error("Атлас переповнений: " + key)
			tiles[key]["rect"] = Rect2i(0, 0, 64, 64)

func _write_atlas(tiles: Dictionary, path: String, look: Dictionary, lm: Dictionary, uvs: PackedVector2Array,
		points: PackedVector3Array, seed_value: int) -> void:
	var atlas := Image.create(ATLAS_SIZE, ATLAS_SIZE, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0.5, 0.45, 0.4))
	for key: String in tiles:
		var tile: Dictionary = tiles[key]
		var rect: Rect2i = tile.rect
		if tile.kind == "palette":
			var palette := Props.palette()
			palette.resize(rect.size.x, rect.size.y, Image.INTERPOLATE_NEAREST)
			atlas.blit_rect(palette, Rect2i(Vector2i.ZERO, rect.size), rect.position)
			continue
		if tile.kind == "flat":
			var plain := Image.create(rect.size.x, rect.size.y, false, Image.FORMAT_RGBA8)
			plain.fill(Color((tile.color as Color).r, (tile.color as Color).g, (tile.color as Color).b, 1.0))
			atlas.blit_rect(plain, Rect2i(Vector2i.ZERO, rect.size), rect.position)
			continue
		var image := Image.load_from_file(ProjectSettings.globalize_path((tile.texture as Texture2D).resource_path))
		image.convert(Image.FORMAT_RGBA8)
		image.resize(rect.size.x, rect.size.y, Image.INTERPOLATE_LANCZOS)
		var dye: Dictionary = look.get("dye", {})
		var source := (tile.texture as Texture2D).resource_path.get_file()
		if tile.kind == "cloth" and not dye.is_empty() and (source.contains("Peasant") or source.contains("Ranger")):
			Faces.dye_cloth(image, dye, source.contains("Ranger"))
		if tile.kind == "eyes":
			Faces.recolor_iris(image, look.get("iris", Color(0.35, 0.22, 0.12)))
		var color: Color = tile.color
		# Метал (пряжки, наплічники) без карти блиску виглядав би світлою
		# плямою — притемнюємо його просто в малюнку.
		var metal: Image = null
		if tile.metal != null and float(tile.metallic) > 0.0:
			metal = Image.load_from_file(ProjectSettings.globalize_path((tile.metal as Texture2D).resource_path))
			metal.convert(Image.FORMAT_RGBA8)
			metal.resize(rect.size.x, rect.size.y, Image.INTERPOLATE_BILINEAR)
		if metal != null or not color.is_equal_approx(Color.WHITE):
			var channel: int = tile.metal_channel
			for y in rect.size.y:
				for x in rect.size.x:
					var pixel := image.get_pixel(x, y)
					var shade := 1.0
					if metal != null:
						shade = lerpf(1.0, METAL_SHADE, metal.get_pixel(x, y)[channel] * float(tile.metallic))
					image.set_pixel(x, y, Color(pixel.r * color.r * shade, pixel.g * color.g * shade, pixel.b * color.b * shade, 1.0))
		if tile.kind == "skin":
			Faces.paint(image, uvs, points, look.get("paint", {}), lm, seed_value)
		atlas.blit_rect(image, Rect2i(Vector2i.ZERO, rect.size), rect.position)
	atlas.convert(Image.FORMAT_RGB8)
	atlas.save_png(ProjectSettings.globalize_path(path))
	# Параметри імпорту: стискати для відеопам'яті, з рівнями зменшення.
	var import_path := ProjectSettings.globalize_path(path) + ".import"
	if not FileAccess.file_exists(import_path):
		var file := FileAccess.open(import_path, FileAccess.WRITE)
		file.store_string("[remap]\n\nimporter=\"texture\"\ntype=\"CompressedTexture2D\"\n\n[deps]\n\nsource_file=\"%s\"\n\n[params]\n\ncompress/mode=2\nmipmaps/generate=true\n" % path)
	print("NPC atlas ", path, " tiles=", tiles.size())

func _atlas_material(texture: Texture2D, id: String) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.resource_name = "Npc_" + id
	material.albedo_texture = texture
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	material.roughness = 0.9
	material.metallic = 0.0
	material.metallic_specular = 0.3
	# Пасма волосся — пласкі картки, видно з обох боків.
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material

# --- один меш ---

static func _atlas_uv(rect: Rect2i, uv: Vector2) -> Vector2:
	return Vector2((rect.position.x + 1.0 + uv.x * (rect.size.x - 2.0)) / ATLAS_SIZE,
		(rect.position.y + 1.0 + uv.y * (rect.size.y - 2.0)) / ATLAS_SIZE)

## Зливає частини фігури в одні масиви з UV в атлас.
func _merge(pieces: Array, tiles: Dictionary) -> Array:
	var out_v := PackedVector3Array()
	var out_n := PackedVector3Array()
	var out_uv := PackedVector2Array()
	var out_b := PackedInt32Array()
	var out_w := PackedFloat32Array()
	var out_i := PackedInt32Array()
	for piece: Dictionary in pieces:
		var rect: Rect2i = tiles[_tile_key(piece)].rect
		var first := out_v.size()
		out_v.append_array(piece.v)
		out_n.append_array(piece.n)
		out_b.append_array(piece.b)
		out_w.append_array(piece.w)
		for uv: Vector2 in piece.uv:
			out_uv.append(_atlas_uv(rect, Vector2(0.5, 0.5) if piece.kind == "flat" else uv))
		for index: int in piece.i:
			out_i.append(first + index)
	var arrays_out := []
	arrays_out.resize(Mesh.ARRAY_MAX)
	arrays_out[Mesh.ARRAY_VERTEX] = out_v
	arrays_out[Mesh.ARRAY_NORMAL] = out_n
	arrays_out[Mesh.ARRAY_TEX_UV] = out_uv
	arrays_out[Mesh.ARRAY_BONES] = out_b
	arrays_out[Mesh.ARRAY_WEIGHTS] = out_w
	arrays_out[Mesh.ARRAY_INDEX] = out_i
	return arrays_out

## Тіло й голову спрощуємо окремо (очі, брови й речі лишаються цілими: вони
## дрібні, а тонке від спрощення рветься).
func _slim(arrays: Array, keep: PackedByteArray, parts: Array, tiles: Dictionary, skin: Skin, material: Material, head_y: float) -> ArrayMesh:
	var all_v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var all_i: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var head_i := PackedInt32Array()
	var body_i := PackedInt32Array()
	var eye_i := PackedInt32Array()
	var brow_i := PackedInt32Array()
	for t in range(0, all_i.size(), 3):
		var triple := PackedInt32Array([all_i[t], all_i[t + 1], all_i[t + 2]])
		if keep[all_i[t]] == 1:
			eye_i.append_array(triple)
		elif keep[all_i[t]] == 2:
			brow_i.append_array(triple)
		elif minf(all_v[all_i[t]].y, minf(all_v[all_i[t + 1]].y, all_v[all_i[t + 2]].y)) > head_y:
			head_i.append_array(triple)
		else:
			body_i.append_array(triple)
	var picked := PackedInt32Array()
	var pools: Array = [[body_i, KEEP_RATIO, BODY_TRIS], [head_i, HEAD_RATIO, HEAD_TRIS], [eye_i, 1.0, EYE_TRIS]]
	var sizes := []
	var simple: Array = []
	for pool: Array in pools:
		var lod := _lod(arrays, pool[0], int(minf((pool[0] as PackedInt32Array).size() / 3 * float(pool[1]), float(pool[2]))))
		simple.append(lod)
		sizes.append((lod[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3)
	print("NPC тіло ", body_i.size() / 3, " -> ", sizes[0], ", голова ", head_i.size() / 3, " -> ", sizes[1],
		", очі ", eye_i.size() / 3, " -> ", sizes[2], ", брови ", brow_i.size() / 3)
	var full := arrays.duplicate()
	full[Mesh.ARRAY_INDEX] = brow_i
	simple.append(full)
	var out_v := PackedVector3Array()
	var out_n := PackedVector3Array()
	var out_uv := PackedVector2Array()
	var out_b := PackedInt32Array()
	var out_w := PackedFloat32Array()
	var out_i := PackedInt32Array()
	for source: Array in simple:
		var vertices: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = source[Mesh.ARRAY_NORMAL]
		var uvs: PackedVector2Array = source[Mesh.ARRAY_TEX_UV]
		var bones: PackedInt32Array = source[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = source[Mesh.ARRAY_WEIGHTS]
		var remap := {}
		for index: int in source[Mesh.ARRAY_INDEX]:
			if not remap.has(index):
				remap[index] = out_v.size()
				out_v.append(vertices[index])
				out_n.append(normals[index])
				out_uv.append(uvs[index])
				for k in 4:
					out_b.append(bones[index * 4 + k])
					out_w.append(weights[index * 4 + k])
			out_i.append(remap[index])
	var palette: Rect2i = tiles["palette"].rect
	for part: Dictionary in parts:
		if (part.i as PackedInt32Array).is_empty():
			continue
		var bind := -1
		for i in skin.get_bind_count():
			if String(skin.get_bind_name(i)) == part.bone:
				bind = i
		if bind < 0:
			push_error("Немає кістки " + String(part.bone))
			continue
		var first := out_v.size()
		out_v.append_array(part.v)
		out_n.append_array(part.n)
		for uv: Vector2 in part.uv:
			out_uv.append(_atlas_uv(palette, uv))
			out_b.append_array(PackedInt32Array([bind, bind, bind, bind]))
			out_w.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
		for index: int in part.i:
			out_i.append(first + index)
	var slim := []
	slim.resize(Mesh.ARRAY_MAX)
	slim[Mesh.ARRAY_VERTEX] = out_v
	slim[Mesh.ARRAY_NORMAL] = out_n
	slim[Mesh.ARRAY_TEX_UV] = out_uv
	slim[Mesh.ARRAY_BONES] = out_b
	slim[Mesh.ARRAY_WEIGHTS] = out_w
	slim[Mesh.ARRAY_INDEX] = out_i
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, slim, [], {}, material)
	importer.generate_lods(60.0, 25.0, [])
	return importer.get_mesh()

## Рівень деталізації частини, найближчий до target трикутників.
static func _lod(arrays: Array, indices: PackedInt32Array, target: int) -> Array:
	var copy := arrays.duplicate()
	copy[Mesh.ARRAY_INDEX] = indices
	var probe := ImporterMesh.new()
	probe.add_surface(Mesh.PRIMITIVE_TRIANGLES, copy)
	probe.generate_lods(60.0, 25.0, [])
	var source := probe.get_surface_arrays(0)
	var best: PackedInt32Array = source[Mesh.ARRAY_INDEX]
	var best_gap := absi(best.size() - target * 3)
	for lod in probe.get_surface_lod_count(0):
		var lod_indices := probe.get_surface_lod_indices(0, lod)
		if absi(lod_indices.size() - target * 3) < best_gap:
			best_gap = absi(lod_indices.size() - target * 3)
			best = lod_indices
	source[Mesh.ARRAY_INDEX] = best
	return source

## Фігура в поставі (кадр 0 «Idle») — для портрета в Blender.
func _export(id: StringName, mesh: ArrayMesh, skeleton: Skeleton3D, skin: Skin, globals: Array[Transform3D], atlas: String) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var matrices: Array[Transform3D] = []
	for i in skin.get_bind_count():
		matrices.append(globals[skeleton.find_bone(skin.get_bind_name(i))] * skin.get_bind_pose(i))
	var out_v := []
	var out_n := []
	var out_uv := []
	for k in v.size():
		var p := Vector3.ZERO
		var q := Vector3.ZERO
		for j in 4:
			var w := weights[k * 4 + j]
			if w > 0.0:
				var m := matrices[bones[k * 4 + j]]
				p += m * v[k] * w
				q += m.basis * n[k] * w
		q = q.normalized()
		out_v.append([snappedf(p.x, 0.00001), snappedf(p.y, 0.00001), snappedf(p.z, 0.00001)])
		out_n.append([snappedf(q.x, 0.001), snappedf(q.y, 0.001), snappedf(q.z, 0.001)])
		out_uv.append([snappedf(uv[k].x, 0.00001), snappedf(uv[k].y, 0.00001)])
	var head := globals[skeleton.find_bone("Head")].origin
	DirAccess.make_dir_recursive_absolute(_export_dir)
	var file := FileAccess.open(_export_dir.path_join(String(id) + ".json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"v": out_v, "n": out_n, "uv": out_uv, "i": Array(arrays[Mesh.ARRAY_INDEX]),
		"atlas": ProjectSettings.globalize_path(atlas), "head": [head.x, head.y, head.z]}))

static func _triangles(mesh: Mesh) -> int:
	var total := 0
	for surface in mesh.get_surface_count():
		total += (mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return total

func _own(node: Node, owner: Node) -> void:
	for child in node.get_children():
		child.owner = owner
		_own(child, owner)
