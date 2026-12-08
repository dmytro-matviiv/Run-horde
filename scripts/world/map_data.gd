class_name MapData
extends RefCounted

## ДАНІ КАРТИ СВІТУ: де лежить малюнок, як перерахувати метри в картинку, які на ній назви місць
## і які позначки (жителі із завданнями, цілі завдань). Мініатюра (MiniMap) і велика карта (WorldMapView)
## беруть усе звідси, тож показують те саме.

const TEX_PATH := "res://assets/ui/map/world_map.png"
const WORLD_SIZE := 512.0
const HALF := 256.0

## Назви місць (id майданчика -> назва). Позиції беруться з WorldLayoutData.DATA.pads.
const PLACE_NAMES := {
	&"windmill": "Вітряк", &"hunter": "Хата мисливця", &"glade": "Галявина друїдів", &"orc": "Табір орків", &"minegate": "Шахта",
	&"witch": "Хатина відьми", &"den": "Лігво вовків", &"crossroads": "Роздоріжжя", &"outpost": "Застава",
}

static var _texture: Texture2D
## Де зараз справді мета кожного завдання (вовки, невзята річ) — оновлює відкритий світ.
static var live_goals := {}

static func texture() -> Texture2D:
	if _texture == null:
		_texture = load(TEX_PATH) as Texture2D
	return _texture

## Точка світу (x, z у метрах) -> координата в картинці 0..1.
static func to_uv(x: float, z: float) -> Vector2:
	return Vector2((x + HALF) / WORLD_SIZE, (z + HALF) / WORLD_SIZE)

## Великі назви районів: [{"name": "Ліс Шепотіння", "pos": Vector2(x, z), "lv": "3–7"}].
static func zone_labels() -> Array:
	var result := []
	for zone: Dictionary in WorldLayoutData.DATA.zones:
		# Околиці (луки) надто великі: підпис ставимо в їхній центр, а місто — окремо.
		var lv0 := int(zone.lv0)
		var lv1 := int(zone.lv1)
		var level := "" if lv1 <= 0 else ("%d" % lv0 if lv0 == lv1 else "%d–%d" % [lv0, lv1])
		result.append({"name": String(zone.name), "pos": Vector2(float(zone.x), float(zone.z)), "lv": level})
	return result

## Малі назви місць: [{"name": "Вітряк", "pos": Vector2}].
static func place_labels() -> Array:
	var result := []
	var pads: Dictionary = WorldLayoutData.DATA.pads
	for id: StringName in PLACE_NAMES:
		var p: Variant = pads.get(String(id))
		if p is Array:
			result.append({"name": String(PLACE_NAMES[id]), "pos": Vector2(float((p as Array)[0]), float((p as Array)[2]))})
	return result

## Позначки жителів із завданнями: "ready" — можна здати, "new" — є нове, "wait" — взято, ще не готово.
static func npc_markers() -> Array:
	var result := []
	var all: Dictionary = WorldNpcs.all()
	for id: StringName in all:
		if not WorldNpcs.present(id):
			continue
		var kind := ""
		if not QuestBook.ready_for(id).is_empty():
			kind = "ready"
		elif not QuestBook.available_for(id).is_empty():
			kind = "new"
		elif not QuestBook.pending_for(id).is_empty():
			kind = "wait"
		if kind == "":
			continue
		var at: Vector3 = (all[id] as Dictionary).pos
		result.append({"pos": Vector2(at.x, at.z), "kind": kind, "id": id})
	return result

## Куди вести взяті завдання: поточна ціль кожного (де це робити або з ким говорити).
static func goal_markers() -> Array:
	var result := []
	var all: Dictionary = WorldNpcs.all()
	for quest: Dictionary in QuestBook.active_quests():
		if QuestBook.state_of(String(quest.id)) != "active":
			continue
		var index := QuestBook.current_objective(quest)
		if index < 0:
			continue
		var objective: Dictionary = quest.objectives[index]
		if String(objective.kind) == "talk":
			var target := StringName(objective.target)
			if all.has(target):
				var at: Vector3 = (all[target] as Dictionary).pos
				result.append(_goal(quest, Vector2(at.x, at.z), objective))
		elif objective.has("at") and not bool(objective.get("dungeon", false)):
			var area := search_area(quest, index)
			if area.is_empty():
				result.append(_goal(quest, live_goals.get(String(quest.id), objective.at), objective))
			else:
				var mark := _goal(quest, area.pos, objective)
				mark["radius"] = area.radius
				result.append(mark)
	return result

## Де шукати за ціллю «переможи, здобудь, збери, зроби»: {"pos": центр, "radius": м}.
## Порожньо — ціль точна (житель, брама), стрілка веде прямо до неї.
static func search_area(quest: Dictionary, index: int) -> Dictionary:
	var objective: Dictionary = quest.objectives[index]
	var kind := String(objective.kind)
	if not objective.has("at") or bool(objective.get("dungeon", false)) or not (kind in ["kill", "collect", "gather", "use"]):
		return {}
	var center: Vector2 = objective.at
	var radius := clampf(float(objective.get("radius", 24.0)), 16.0, 40.0)
	if kind == "gather" or kind == "use":
		var points: Array[Vector2] = []
		for p: Variant in QuestData.node_points(String(quest.id), index, objective):
			points.append(p if p is Vector2 else Vector2((p as Vector3).x, (p as Vector3).z))
		if not points.is_empty():
			center = Vector2.ZERO
			for p in points:
				center += p
			center /= float(points.size())
			var reach := 0.0
			for p in points:
				reach = maxf(reach, center.distance_to(p))
			radius = clampf(reach + 5.0, 12.0, 45.0)
	return {"pos": center, "radius": radius}

static func _goal(quest: Dictionary, pos: Vector2, objective: Dictionary) -> Dictionary:
	return {"pos": pos, "kind": "goal", "label": String(objective.label),
		"tracked": String(quest.id) == String(GameState.haven.get("tracked_quest", ""))}

static func portal_pos() -> Vector2:
	var p: Array = WorldLayoutData.DATA.portal
	return Vector2(float(p[0]), float(p[2]))
