class_name WorldNpcs
extends RefCounted

## ХТО ДЕ СТОЇТЬ У ВІДКРИТОМУ СВІТІ. Жителі міста — з WorldLayoutData (їх розставляє
## gen_world.py разом із будинками); жителі решти світу — нижче (висоту землі в точці
## дає WorldStreamer.height_at, тож перебудовувати шматки не треба).
##
## pos — (x, y, z) у метрах (y = 0 — взяти висоту землі), yaw — куди дивиться. look — яку модель
## брати (scenes/world/haven/npcs/<look>.scn); якщо такої ще немає — береться запасна з FALLBACK.

const NPC_DIR := "res://scenes/world/haven/npcs/"

const EXTRA := {
	# Зіллярка стоїть за ярмарковою яткою з пляшечками біля фонтана.
	&"alchemist": {"pos": Vector3(-9.05, 0, 82.5), "yaw": 2.3},
	&"guard": {"pos": Vector3(4.2, 0, 111.6), "yaw": 4.9},
	&"shepherd": {"pos": Vector3(-48, 0, 134), "yaw": 0.6},
	&"farmer": {"pos": Vector3(-99, 0, 99), "yaw": 2.5},
	&"miller": {"pos": Vector3(-77, 0, 115), "yaw": 1.2},
	&"lord": {"pos": Vector3(117, 0, 55.5), "yaw": 4.4},
	&"daughter": {"pos": Vector3(-155, 0, -105), "yaw": 0.5},
	&"hunter": {"pos": Vector3(-63, 0, 1), "yaw": 1.0},
	&"druid": {"pos": Vector3(-121, 0, -76), "yaw": 2.2},
	&"foreman": {"pos": Vector3(141, 0, -119), "yaw": 3.0},
	&"gravedigger": {"pos": Vector3(11, 0, -105), "yaw": 1.2},
	&"mykola": {"pos": Vector3(8.5, 0, -93), "yaw": 0.4},
	&"boy": {"pos": Vector3(11.2, 0, 34.8), "yaw": 4.2},
	&"witch": {"pos": Vector3(121.5, 0, 150.5), "yaw": 2.6},
	&"captain": {"pos": Vector3(3, 0, -187), "yaw": 0.0},
}

## Поки власної моделі жителя немає — стоїть як хтось із міських.
const FALLBACK := {
	&"guard": &"smith", &"shepherd": &"smith", &"farmer": &"smith", &"miller": &"elder", &"lord": &"sage",
	&"daughter": &"merchant", &"hunter": &"sage", &"druid": &"mentor", &"foreman": &"smith",
	&"gravedigger": &"smith", &"witch": &"merchant", &"captain": &"sage", &"alchemist": &"merchant",
	&"mykola": &"gravedigger", &"boy": &"shepherd",
}

## Вартові на брамах: id gate_0, gate_1… на місцях із розстановки міста (guard_posts,
## кут у градусах). Два вигляди — по черзі.
const GATE_PREFIX := "gate_"
const GATE_LOOKS: Array[StringName] = [&"guard_a", &"guard_b"]

static func is_gate(id: StringName) -> bool:
	return String(id).begins_with(GATE_PREFIX)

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
		result[id] = {"pos": extra.pos, "yaw": float(extra.get("yaw", 0.0)), "look": look_of(id, StringName(extra.get("look", id)))}
	# Хлопчик стоїть біля статуї, а її місце залежить від вільної землі.
	var statue := StoryWorld.statue_point()
	result[&"boy"].pos = Vector3(statue.x + 2.2, 0, statue.y + 1.6)
	var posts: Array = WorldLayoutData.DATA.get("guard_posts", [])
	for i in posts.size():
		var post: Dictionary = posts[i]
		var at: Array = post.pos
		var id := StringName(GATE_PREFIX + str(i))
		result[id] = {"pos": Vector3(float(at[0]), float(at[1]), float(at[2])), "yaw": deg_to_rad(float(post.yaw)),
			"look": look_of(id, GATE_LOOKS[i % GATE_LOOKS.size()])}
	return result

## Яка модель стоятиме: власна, а як її ще немає — запасна.
static func look_of(id: StringName, wanted: StringName) -> StringName:
	if ResourceLoader.exists(NPC_DIR + String(wanted) + ".scn"):
		return wanted
	return FALLBACK.get(id, &"smith")

## Чи стоїть житель у світі зараз (залежить від завдань).
static func present(id: StringName) -> bool:
	if StoryWorld.hidden.has(id):
		return false
	# Третяка видно, щойно його знайдено в склепах.
	if id == &"mykola":
		return QuestBook.state_of("v01") == "done" or QuestBook.state_of("v01") == "ready"
	# Хлопчик читає імена біля статуї, доки триває четвертий розділ.
	if id == &"boy":
		return QuestBook.state_of("v04") == "active" or QuestBook.state_of("v04") == "ready"
	if id == &"daughter":
		# Звенислава з'являється в лігві, коли її почали шукати, і зникає, коли герой повів її додому.
		return QuestBook.state_of("ok_2") != "" and QuestBook.state_of("ok_3") == ""
	return true
