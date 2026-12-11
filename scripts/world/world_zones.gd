class_name WorldZones
extends RefCounted

## РАЙОНИ ВІДКРИТОГО СВІТУ. Усе, що світ знає про себе без завантаження шматків:
## де безпечне місто (там не б'ються), у якому районі стоїть герой і яких
## рівнів там вороги. Дані — з WorldLayoutData (їх пише gen_world.py).

## Дикі землі: усе, що не належить жодному району. Рівень росте з відстанню від міста.
const WILDS := {"id": "wilds", "name": "Дикі землі", "lv0": 2, "lv1": 8}
const TOWN_CENTER := Vector2(0.0, 62.0)

## Прямокутник безпеки: (x0, z0, x1, z1), метри. У ньому ніхто не нападає, і герой не б'ється.
static func safe_rects() -> Array:
	return WorldLayoutData.DATA.safe_rects

static func is_safe(pos: Vector3, margin: float = 0.0) -> bool:
	for rect: Array in safe_rects():
		if pos.x > float(rect[0]) - margin and pos.x < float(rect[2]) + margin \
				and pos.z > float(rect[1]) - margin and pos.z < float(rect[3]) + margin:
			return true
	return false

## Район, у якому стоїть точка: найближчий за часткою радіуса; поза всіма — дикі землі.
static func zone_at(pos: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_t := INF
	for zone: Dictionary in WorldLayoutData.DATA.zones:
		var t := Vector2(pos.x - float(zone.x), pos.z - float(zone.z)).length() / float(zone.r)
		if t < 1.0 and t < best_t:
			best_t = t
			best = zone
	if is_safe(pos):
		for zone: Dictionary in WorldLayoutData.DATA.zones:
			if zone.id == "town":
				return zone
	if best.is_empty():
		var wilds := WILDS.duplicate()
		var away := Vector2(pos.x, pos.z).distance_to(TOWN_CENTER)
		wilds["lv0"] = clampi(int(away / 45.0), 1, 12)
		wilds["lv1"] = clampi(int(away / 45.0) + 2, 2, 14)
		return wilds
	return best

## Рівень ворогів у точці: від lv0 (край району) до lv1 (його серце).
static func level_at(pos: Vector3) -> int:
	var zone := zone_at(pos)
	if zone.id == "town":
		return 1
	var lo := int(zone.lv0)
	var hi := int(zone.lv1)
	if not zone.has("x"):
		return lo + (hi - lo) / 2
	var t := 1.0 - clampf(Vector2(pos.x - float(zone.x), pos.z - float(zone.z)).length() / float(zone.r), 0.0, 1.0)
	return clampi(lo + int(round((hi - lo) * t)), lo, hi)

## Підпис району для банера: «Ліс Шепотіння · рівень 3–7».
static func title_of(zone: Dictionary) -> String:
	if zone.id == "town":
		return String(zone.name)
	return Loc.t("%s · рівень %d–%d") % [Loc.t(zone.name), int(zone.lv0), int(zone.lv1)]
