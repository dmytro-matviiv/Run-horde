extends RefCounted

## ПАЛІТРИ БУДИНКІВ: одна модель стіни чи даху — багато кольорів (Albion: яскраві охристі, рожеві, сині стіни, червоні, сині, зелені дахи).
## overrides(pal) повертає словник для BakeLib.overrides: ім'я матеріалу -> {"tex", "color"}.

const KIT := "res://assets/textures/world/kit/"
const ROOFS := ["terracotta", "red", "orange", "brown", "blue", "green", "slate", "purple"]

## Множники до кремової штукатурки (0.68, 0.62, 0.50).
const WALLS := {
	"cream": Color(1.1, 1.08, 1.0),
	"ochre": Color(1.2, 1.0, 0.55),
	"peach": Color(1.25, 0.95, 0.8),
	"white": Color(1.15, 1.2, 1.35),
	"sage": Color(0.85, 1.15, 0.95),
	"blue": Color(0.8, 0.98, 1.35),
	"pink": Color(1.25, 0.85, 0.9),
	"sand": Color(1.15, 1.0, 0.8),
}
## Множники до сірого каменю (0.53, 0.47, 0.40).
const STONES := {
	"grey": Color(1.0, 1.0, 1.0),
	"warm": Color(1.25, 1.05, 0.8),
	"cool": Color(0.9, 1.0, 1.15),
	"rose": Color(1.2, 0.95, 0.9),
}
const WOODS := {
	"brown": Color(1.0, 1.0, 1.0),
	"dark": Color(0.72, 0.62, 0.55),
	"light": Color(1.2, 1.1, 0.95),
	"red": Color(1.25, 0.7, 0.6),
}

static func overrides(pal: Dictionary) -> Dictionary:
	var roof := String(pal.get("roof", "terracotta"))
	var wall := String(pal.get("wall", "cream"))
	var stone := String(pal.get("stone", "grey"))
	var wood := String(pal.get("wood", "brown"))
	var result := {}
	result["MI_RoundTiles"] = {"tex": KIT + "roof_%s.png" % roof}
	result["MI_Plaster"] = {"color": WALLS.get(wall, Color.WHITE)}
	var stone_color: Color = STONES.get(stone, Color.WHITE)
	result["MI_UnevenBrick"] = {"color": stone_color}
	result["MI_Brick"] = {"color": stone_color}
	result["MI_RockTrim"] = {"color": stone_color}
	result["MI_WoodTrim"] = {"color": WOODS.get(wood, Color.WHITE)}
	result["MI_WoodTrim_Wear"] = {"color": WOODS.get(wood, Color.WHITE)}
	return result

## Випадкова, але приємна палітра: дах і стіни не зливаються; дерево темніше за стіну.
static func random_palette(rng: RandomNumberGenerator) -> Dictionary:
	var roof_pool := ["terracotta", "terracotta", "red", "red", "orange", "brown", "blue", "blue", "green", "slate"]
	var wall_pool := ["cream", "cream", "ochre", "ochre", "peach", "white", "white", "sage", "blue", "pink", "sand"]
	var stone_pool := ["grey", "grey", "warm", "warm", "cool", "rose"]
	var wood_pool := ["brown", "brown", "dark", "dark", "light", "red"]
	return {
		"roof": roof_pool[rng.randi() % roof_pool.size()],
		"wall": wall_pool[rng.randi() % wall_pool.size()],
		"stone": stone_pool[rng.randi() % stone_pool.size()],
		"wood": wood_pool[rng.randi() % wood_pool.size()],
	}
