class_name WorldNpcs
extends RefCounted

## ХТО ДЕ СТОЇТЬ У ВІДКРИТОМУ СВІТІ. Жителі міста — з WorldLayoutData (їх розставляє
## gen_world.py разом із будинками); жителі решти світу — нижче (висоту землі в точці
## дає WorldStreamer.height_at, тож перебудовувати шматки не треба).
##
## pos — (x, z) у метрах, yaw — куди дивиться. look — яку модель брати (scenes/world/haven/npcs/<look>.scn),
## якщо вона не збігається з id.

const EXTRA := {}

## Усі жителі: id -> {"pos": Vector3 (y — 0, якщо невідома), "yaw": float, "look": StringName}.
static func all() -> Dictionary:
	var result := {}
	var town: Dictionary = WorldLayoutData.DATA.npcs
	for id: String in town:
		var entry: Dictionary = town[id]
		var p: Array = entry.pos
		result[StringName(id)] = {"pos": Vector3(float(p[0]), float(p[1]), float(p[2])), "yaw": float(entry.yaw), "look": StringName(id)}
	for id: StringName in EXTRA:
		var extra: Dictionary = EXTRA[id]
		result[id] = {"pos": extra.pos, "yaw": float(extra.get("yaw", 0.0)), "look": StringName(extra.get("look", id))}
	return result
