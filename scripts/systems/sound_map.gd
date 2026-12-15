extends RefCounted

## Хто як звучить: гуки й матеріал ворогів, постріли, прийоми героя та
## здібності ворогів. Самі записи — у AudioManager / sound_bank.gd.

## Модель ворога (ім'я файлу малими літерами) -> сім'я гуків voice_<сім'я>_*.
const FAMILY := {
	"wolf": &"wolf", "hound": &"wolf", "fox": &"fox", "vepr": &"boar", "voron": &"crow",
	"mushnub": &"mushroom", "mushnub evolved": &"mushroom", "mushroom king": &"mushroom",
	"skeleton_warrior": &"skeleton", "skull": &"skeleton", "bone_lord": &"skeleton", "bone_warlock": &"skeleton",
	"bone_totem": &"construct", "bone_worm": &"worm", "leech": &"worm",
	"hywirl": &"imp", "squidle": &"slime", "frog": &"frog", "crab": &"crab",
	"osa": &"insect", "flower": &"plant", "snag": &"plant",
	"ghost": &"ghost", "grave_ghost": &"ghost", "eye": &"imp", "imp": &"imp",
	"orc_cleaver": &"orc", "orc_shield": &"orc", "orc_pyro": &"orc", "dark_knight": &"orc",
	"kovadlonosets": &"orc", "rotting_flesh": &"orc",
	"golem": &"golem", "ice_golem": &"golem", "lava_golem": &"golem", "titan": &"golem",
	"statue": &"construct", "obelisk": &"construct", "cauldron": &"construct", "vagy": &"construct",
	"iskra": &"construct", "mimic": &"mimic",
	"drake": &"dragon", "frost_dragon": &"dragon", "giant": &"giant", "frost_troll": &"giant",
	"demon": &"demon", "executioner": &"demon", "shadow_lord": &"demon",
	"acolyte": &"human", "crypt_keeper": &"human", "crypt_warlock": &"human", "dymar": &"human",
	"gartuvalnyk": &"human", "horn": &"human", "luchnyk": &"human", "lykhvar": &"human",
	"palii": &"human", "priest": &"human", "scribe": &"human", "shaman": &"human", "viking": &"human",
	"gnom": &"gnome", "frost_witch": &"witch",
}

## Боси зі спільною моделлю "boss" — гуки за іменем.
const BOSS_FAMILY := {
	"Ватажок розбійників": &"human", "Золотий Скупар": &"human", "Королева Трясовини": &"witch",
	"Ярл Вічної Зими": &"giant", "Владика Магми": &"golem", "Володар Горна": &"demon",
	"Володар Рун": &"demon", "Безликий Бог": &"demon",
}

## З чого ворог: як звучить удар по ньому.
const MODEL_MATERIAL := {
	"skeleton_warrior": &"bone", "skull": &"bone", "bone_lord": &"bone", "bone_warlock": &"bone", "bone_totem": &"bone",
	"golem": &"stone", "lava_golem": &"stone", "titan": &"stone", "statue": &"stone", "obelisk": &"stone",
	"ice_golem": &"ice", "ice_wall": &"ice",
	"cauldron": &"armor", "vagy": &"armor", "dark_knight": &"armor", "kovadlonosets": &"armor", "orc_shield": &"armor",
	"squidle": &"slime", "leech": &"slime", "bone_worm": &"slime",
	"ghost": &"ghost", "grave_ghost": &"ghost",
	"snag": &"wood", "mimic": &"wood", "flower": &"wood",
}

## Постріл ворога (за моделлю); решта — чарами.
const SHOT := {
	"luchnyk": &"shot_arrow", "orc_pyro": &"shot_fire", "palii": &"shot_fire", "iskra": &"shot_fire",
	"lava_golem": &"shot_fire", "priest": &"shot_fire", "frog": &"shot_spit", "squidle": &"shot_spit",
	"flower": &"shot_spit", "frost_witch": &"ab_ice", "shaman": &"ab_ice",
	"frost_dragon": &"ab_ice", "drake": &"shot_fire",
}

## Прийом героя -> звук ("" — озвучується окремо).
const SKILL := {
	&"arcane_barrage": &"cast_arcane", &"arrow_rain": &"bow_shot", &"arrow_volley": &"bow_shot",
	&"piercing_shot": &"bow_shot", &"battle_cry": &"cry", &"bear_charge": &"form_bear", &"bear_form": &"",
	&"fenrir_form": &"", &"druid_form": &"", &"card_storm": &"cast_cards", &"fire_ring": &"fire_burst",
	&"fortify": &"ab_metal", &"frost_nova": &"cast_frost", &"great_seal": &"cast_rune",
	&"ground_fissure": &"ab_earth", &"hunter_trap": &"spikes", &"leap_slam": &"cry",
	&"moon_howl": &"ab_howl", &"moon_storm": &"ab_holy", &"paw_swipe": &"bear_attack",
	&"pounce": &"wolf_attack", &"rage_dash": &"cry", &"rend": &"wolf_attack", &"rune_nova": &"ab_arcane",
	&"shield_bash": &"ab_metal", &"shield_ram": &"ab_metal", &"smoke_veil": &"ab_smoke",
	&"spirit_pack": &"ab_howl", &"venom_swamp": &"ab_nature", &"whirlwind": &"whirl",
}

## Здібність ворога: [звук замаху/чарів, звук, коли замах спрацював].
const ABILITY := {
	"abyss_chains": [&"ab_chain", &"ab_dark"], "abyss_realm": [&"boss_roar", &"ab_dark"],
	"anvil_guard": [&"ab_metal", &"slam"], "army_of_dead": [&"ab_summon", &""],
	"axe_whirl": [&"ab_whoosh", &"ab_metal"], "beams": [&"ab_arcane", &"lightning_strike"],
	"blink": [&"teleport", &""], "blizzard": [&"ab_ice", &""], "bola": [&"ab_whoosh", &"ab_whoosh"],
	"braziers": [&"ab_dark", &"fire_burst"], "burrow": [&"ab_earth", &"ab_earth"],
	"chain_spin": [&"ab_chain", &"ab_chain"], "checker": [&"ab_fire", &"fire_burst"],
	"cleave_leap": [&"ab_whoosh", &"slam"], "cling": [&"ab_whoosh", &""], "confusion_breath": [&"ab_dark", &""],
	"crack_floor": [&"ab_metal", &"ice_shatter"], "crack_lines": [&"ab_earth", &""],
	"crystal_nova": [&"ab_ice", &"ice_shatter"], "dark_shield": [&"ab_dark", &""], "debt": [&"ab_coins", &"ab_dark"],
	"decoy_chests": [&"ab_coins", &"slam"], "devotion_orbs": [&"ab_holy", &""], "disengage": [&"ab_whoosh", &""],
	"echo": [&"ab_arcane", &"ab_dark"], "eclipse": [&"ab_dark", &"ab_dark"], "eternal_winter": [&"ab_ice", &""],
	"fire_ring": [&"ab_fire", &"fire_burst"], "flame_pillar": [&"ab_fire", &"fire_burst"],
	"flood": [&"ab_water", &"ab_water"], "forge_blades": [&"anvil", &"ab_metal"],
	"freezing_field": [&"ab_ice", &"ice_shatter"], "frost_breath": [&"ab_ice", &""],
	"frost_charge": [&"ab_ice", &"ice_shatter"], "frost_nova": [&"ab_ice", &"ice_shatter"],
	"frost_spears": [&"ab_ice", &"ice_shatter"], "frost_ward": [&"ab_ice", &""], "frostbite": [&"ab_ice", &""],
	"glacier": [&"ab_ice", &"ice_shatter"], "god_hand": [&"ab_holy", &"slam"], "gold_cage": [&"ab_coins", &"ab_metal"],
	"grasp": [&"ab_dark", &"ab_earth"], "grave_escape": [&"ab_dark", &"teleport"], "hook": [&"ab_chain", &""],
	"hurl": [&"ab_whoosh", &"slam"], "ice_armor": [&"ab_ice", &""], "ice_cage": [&"ab_ice", &"ice_shatter"],
	"ice_wall": [&"ab_ice", &""], "lava_slam": [&"ab_fire", &"fire_burst"], "leap": [&"ab_whoosh", &"slam"],
	"lob": [&"ab_whoosh", &""], "lunge": [&"ab_whoosh", &""], "magnet": [&"ab_electric", &""],
	"meteor_storm": [&"ab_fire", &"explosion"], "mirror_split": [&"ab_arcane", &""],
	"molten_channels": [&"ab_fire", &"fire_burst"], "molten_skin": [&"ab_fire", &""], "orbit_flames": [&"ab_fire", &""],
	"pack_howl": [&"ab_howl", &""], "possess": [&"ab_dark", &""], "pylons": [&"ab_arcane", &""],
	"radial_volley": [&"shot_magic", &"shot_magic"], "raise_dead": [&"ab_summon", &""],
	"rewind": [&"ab_arcane", &"teleport"], "ring_slam": [&"ab_earth", &"slam"], "riposte": [&"ab_metal", &""],
	"rolling_coins": [&"ab_coins", &""], "rune_brand": [&"ab_arcane", &"ab_arcane"],
	"rune_sequence": [&"ab_arcane", &"ab_arcane"], "rune_waves": [&"ab_arcane", &"ab_arcane"],
	"sarcophagi": [&"ab_summon", &""], "scythe_sweep": [&"ab_whoosh", &"ab_metal"], "scythe_throw": [&"ab_whoosh", &""],
	"shadow_dash": [&"ab_dark", &""], "shadow_hands": [&"ab_dark", &"ab_earth"], "shadow_scythe": [&"ab_dark", &""],
	"shadow_split": [&"ab_dark", &""], "silence_rune": [&"ab_arcane", &""], "sky_fall": [&"boss_roar", &"ice_shatter"],
	"slide_tackle": [&"ab_whoosh", &""], "smoke_bomb": [&"ab_smoke", &""], "snow_bury": [&"ab_earth", &""],
	"snowball": [&"ab_whoosh", &""], "sticky_tongue": [&"voice_frog_attack", &""], "swallow": [&"voice_demon_aggro", &"ab_water"],
	"swap": [&"teleport", &""], "taboo": [&"ab_dark", &""], "tail_sweep": [&"ab_whoosh", &"slam"],
	"undertow": [&"ab_water", &""], "vanish": [&"ab_smoke", &""], "vine_leash": [&"ab_nature", &""],
	"void_rift": [&"ab_dark", &""], "void_walls": [&"ab_dark", &""], "web": [&"shot_spit", &""],
	"wing_gust": [&"ab_whoosh", &""], "wolf_circle": [&"voice_wolf_aggro", &""], "wolf_pounce": [&"voice_wolf_attack", &""],
	"beast": [&"", &""],
}

## Фон і підлога данжу за оздобленням.
const DECOR_AMBIENT := {"crypt": &"cave", "fungal": &"cave", "citadel": &"snow", "graveyard": &"wind",
	"forge": &"lava", "vault": &"cave", "village": &"wind", "abyss": &"cave", "sunken": &"water"}
const DECOR_FLOOR := {"crypt": &"stone", "fungal": &"dirt", "citadel": &"snow", "graveyard": &"dirt",
	"forge": &"stone", "vault": &"sand", "village": &"dirt", "abyss": &"stone", "sunken": &"wet"}

## Музика підземелля за оздобленням: болота, крига, кузня й безодня мають свої
## теми, решта грає загальну. cold — крижана скарбниця (vault з синьою підлогою).
const DECOR_MUSIC := {"fungal": &"dungeon_swamp", "sunken": &"dungeon_swamp", "citadel": &"dungeon_ice",
	"forge": &"dungeon_forge", "abyss": &"dungeon_abyss"}

static func dungeon_music(decor: String, cold: bool = false) -> StringName:
	if cold:
		return &"dungeon_ice"
	return DECOR_MUSIC.get(decor, &"dungeon")

static func dungeon_ambient(decor: String) -> StringName:
	return DECOR_AMBIENT.get(decor, &"cave")

static func dungeon_floor(decor: String) -> StringName:
	return DECOR_FLOOR.get(decor, &"stone")

static func model_key(definition: Dictionary) -> String:
	return String(definition.get("model", "")).get_file().get_basename().to_lower()

static func family(definition: Dictionary) -> StringName:
	var model := model_key(definition)
	if model == "boss":
		return BOSS_FAMILY.get(String(definition.get("name", "")), &"demon")
	return FAMILY.get(model, &"beast")

static func material(definition: Dictionary) -> StringName:
	return MODEL_MATERIAL.get(model_key(definition), &"flesh")

static func shot(definition: Dictionary) -> StringName:
	var shape := String(definition.get("projectile", {}).get("shape", ""))
	if shape == "spear" or shape == "blade":
		return &"shot_arrow"
	return SHOT.get(model_key(definition), &"shot_magic")

static func ability_cast(id: String) -> StringName:
	return ABILITY.get(id, [&"", &""])[0]

static func ability_hit(id: String) -> StringName:
	return ABILITY.get(id, [&"", &""])[1]

static func skill(id: StringName) -> StringName:
	return SKILL.get(id, &"")

## Замах зброї героя за її стилем.
static func swing(style: String) -> StringName:
	match style:
		"axe", "cleaver":
			return &"swing_heavy"
		"glaive":
			return &"swing_glaive"
		"daggers", "twin_blades":
			return &"swing_dagger"
	return &"swing_sword"

## Звук, коли річ беруть у руки чи вдягають.
static func equip(slot: String, style: String, hero_class: String) -> StringName:
	if slot == "weapon":
		match style:
			"axe", "cleaver":
				return &"equip_axe"
			"daggers", "twin_blades":
				return &"equip_dagger"
			"bow":
				return &"equip_bow"
			"staff":
				return &"equip_staff"
			"pistol", "rifle":
				return &"equip_gun"
		return &"equip_sword"
	if slot.begins_with("ring") or slot == "amulet":
		return &"equip_jewel"
	match hero_class:
		"knight", "tank":
			return &"equip_plate"
		"mage":
			return &"equip_cloth"
	return &"equip_leather"
