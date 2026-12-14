extends RefCounted
class_name CharacterBuilder

## ЗБИРАЧ ПЕРСОНАЖА: одне тіло (Universal Base Characters) + зовнішність
## (зачіска, борода, кольори) + броня частинами (Modular Character
## Outfits — Fantasy). Усі частини мають той самий скелет, тож броня сідає
## на будь-якого створеного персонажа однаково.
##
## Під надітою річчю ділянка тіла ХОВАЄТЬСЯ (трикутники, чиї вершини
## тримають кістки цієї ділянки, викидаються з меша тіла) — інакше
## м'язисте тіло проступало б крізь одяг.
##
## look — зовнішність (див. DEFAULT_LOOK), gear — слот -> вигляд речі:
##   {"parts": ["Ranger_Body", ...], "tint": Color, "rarity": "rare"}
## Назви частин без статі ("Ranger_Body") — стать додається сама.

const PEOPLE := "res://assets/models/haven/people/"
const OUTFITS := "res://assets/models/character/outfits/"

## Наскільки підошви в стійці нижчі за початок моделі (заміряно по сітці):
## на стільки героя піднімають, щоб ступні не тонули в підлозі.
const SOLE := 0.055
const BODIES := {"male": "Superhero_Male_FullBody", "female": "Superhero_Female_FullBody"}
## Зачіски (файли UBC). "" — без волосся.
const HAIRS := ["", "Hair_Buzzed", "Hair_SimpleParted", "Hair_Long", "Hair_Buns", "Hair_BuzzedFemale"]
const HAIR_TITLES := ["Лиса", "Їжачок", "Проділ", "Довге", "Гульки", "Коротке"]
const SKIN_TONES := [Color(1.0, 0.92, 0.86), Color(0.96, 0.8, 0.68), Color(0.82, 0.62, 0.48), Color(0.6, 0.42, 0.3), Color(0.42, 0.28, 0.2)]
const HAIR_COLORS := [Color(0.12, 0.1, 0.09), Color(0.35, 0.22, 0.13), Color(0.62, 0.4, 0.2), Color(0.85, 0.7, 0.42),
	Color(0.85, 0.85, 0.85), Color(0.55, 0.12, 0.08), Color(0.25, 0.45, 0.8)]
const EYE_COLORS := [Color(0.45, 0.28, 0.15), Color(0.25, 0.5, 0.85), Color(0.3, 0.6, 0.3), Color(0.5, 0.5, 0.5), Color(0.7, 0.45, 0.1)]

const DEFAULT_LOOK := {"gender": "male", "skin": 1, "hair": 1, "hair_color": 1, "beard": false, "eyes": 0}

## Кольори рідкості: на що "фарбується" річ (множення кольору).
const RARITY_TINTS := {
	"common": Color(0.82, 0.8, 0.78),
	"uncommon": Color(0.72, 0.95, 0.68),
	"rare": Color(0.66, 0.8, 1.05),
	"epic": Color(0.88, 0.66, 1.05),
	"legendary": Color(1.08, 0.96, 0.72),
}

## Колір тканини сетів: ним фарбується "гола шкіра", вшита в рукави й
## штани Quaternius (смужка біля пахви), — у сеті там тканина.
const SKIN_CLOTH := {"Sword1": Color(0.36, 0.25, 0.16), "Archer1": Color(0.2, 0.36, 0.15), "Mage1": Color(0.33, 0.15, 0.48),
	"Tank1": Color(0.18, 0.23, 0.35), "Druid1": Color(0.34, 0.24, 0.15)}

## Тіло з прихованими ділянками: (стать|ділянки) -> ArrayMesh.
static var _masked := {}
## Готові маски шкіри під кожною річчю (tools/bake_skin_masks.tscn):
## "стать/Річ" -> {"size": трикутників речі, "flags": [позначки на поверхню тіла]}.
const MASKS_PATH := "res://assets/models/character/skin_masks.res"
static var _part_cover := {}
static var _masks_loaded := false
## Останні вжиті моделі й текстури героя лишаються в пам'яті, щоб повторне
## одягання не читало їх із диска; найдавніші витісняються.
const CACHE_SIZE := 40
static var _cache := {}

static func _cached(path: String) -> Resource:
	var resource: Resource = _cache.get(path)
	if resource == null:
		resource = load(path)
	else:
		_cache.erase(path)
	_cache[path] = resource
	if _cache.size() > CACHE_SIZE:
		_cache.erase(_cache.keys()[0])
	return resource

## Зібрати персонажа. Повертає корінь із Skeleton3D всередині.
static func build(look: Dictionary, gear: Dictionary = {}) -> Node3D:
	var gender: String = look.get("gender", "male")
	var root: Node3D = (_cached(PEOPLE + BODIES.get(gender, BODIES.male) + ".gltf") as PackedScene).instantiate()
	root.name = "Character"
	var skeleton: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]

	var hidden_hair := false
	for slot: String in gear:
		for part: String in (gear[slot] as Dictionary).get("parts", []):
			if (part.contains("Head") or slot == "helmet") and _is_closed_helmet(part):
				hidden_hair = true

	var body: MeshInstance3D = null
	for node in skeleton.get_children():
		var mesh := node as MeshInstance3D
		if mesh == null:
			continue
		if mesh.name.begins_with("Super"):
			body = mesh
			_paint_skin(mesh, SKIN_TONES[clampi(int(look.get("skin", 1)), 0, SKIN_TONES.size() - 1)])
		elif mesh.name == "Eyes":
			_tint(mesh, EYE_COLORS[clampi(int(look.get("eyes", 0)), 0, EYE_COLORS.size() - 1)])

	var hair_color: Color = HAIR_COLORS[clampi(int(look.get("hair_color", 1)), 0, HAIR_COLORS.size() - 1)]
	var hair: String = HAIRS[clampi(int(look.get("hair", 1)), 0, HAIRS.size() - 1)]
	var hair_meshes: Array[MeshInstance3D] = []
	if hair != "" and not hidden_hair:
		hair_meshes = _attach(PEOPLE + hair + ".gltf", skeleton, hair_color)
	if look.get("beard", false) and gender == "male":
		_attach(PEOPLE + "Hair_Beard.gltf", skeleton, hair_color)
	for mesh in skeleton.get_children():
		if mesh is MeshInstance3D and mesh.name == "Eyebrows":
			_tint(mesh as MeshInstance3D, hair_color)

	var prefix := "Female_" if gender == "female" else "Male_"
	var parts: Array = []  # [[назва, [меші]], ...]
	var families := PackedStringArray()  # моделі нагрудника й поножів
	var headwear: Array[MeshInstance3D] = []  # каптури, капелюхи, вінці
	for slot: String in gear:
		var item: Dictionary = gear[slot]
		var tint: Color = item.get("tint", RARITY_TINTS.get(item.get("rarity", "common"), Color.WHITE))
		for part: String in item.get("parts", []):
			var path := OUTFITS + prefix + _gender_part(part, gender) + ".gltf"
			if ResourceLoader.exists(path):
				parts.append([part, _attach(path, skeleton, tint, item.get("rarity", "common"), String(item.get("skin", "")))])
				if part.contains("Head") or slot == "helmet":
					headwear.append_array(parts[-1][1])
	for part: Array in parts:
		var name := String(part[0])
		if name.ends_with("_Body") or name.ends_with("_Legs"):
			families.append(name.get_slice("_", 0))
	root.set_meta(&"families", families)
	# Шкіра під одягом ховається (інакше м'язисте тіло проступає крізь нього).
	# Рахуємо ДО підрізання: прибраний під мантією верх штанів усе одно
	# ховає стегно, тож у бігу там тканина, а не гола нога.
	if body != null and not parts.is_empty():
		body.mesh = _masked_body(gender, parts, body, skeleton)
		_colour_undersuit(body, gear)
	_trim_legs_under_robe(parts, skeleton, gender)
	_tuck_legs_under_chest(parts, skeleton, gender)
	if not hair_meshes.is_empty() and not headwear.is_empty():
		_tuck_hair(hair_meshes, headwear, skeleton, gender)
	return root

## Лицарські й танкові шоломи закривають голову цілком — зачіска зникає.
## Каптури, капелюхи й вінці магів, друїдів і лучників її лишають.
static func _is_closed_helmet(part: String) -> bool:
	return part.begins_with("Sword") or part.begins_with("Tank")

## Волосся, що проткнуло б каптур, притискається під тканину: від центру
## черепа крізь кожну вершину пускаємо промінь і не даємо їй вийти далі за
## внутрішній бік убору. Те, що з-під нього виглядає, лишається як було.
const HAIR_GAP := 0.007
static var _hooded_hair := {}

static func _tuck_hair(hair: Array[MeshInstance3D], headwear: Array[MeshInstance3D], skeleton: Skeleton3D, gender: String) -> void:
	var covers := gender
	for mi in headwear:
		covers += "|%d" % mi.mesh.get_rid().get_id()
	var center := skeleton.get_bone_global_rest(skeleton.find_bone("Head")).origin + Vector3(0.0, 0.09, 0.005)
	var shell: TriangleMesh = null
	for mi in hair:
		var source := mi.mesh as ArrayMesh
		if source == null:
			continue
		var key := "%s|%d" % [covers, source.get_rid().get_id()]
		if not _hooded_hair.has(key):
			if shell == null:
				shell = _shell_of(headwear, skeleton)
			_hooded_hair[key] = _press_in(source, mi.skin, skeleton, shell, center)
		mi.mesh = _hooded_hair[key]

## Усі трикутники убору в позі спокою — для швидкого пошуку перетинів.
static func _shell_of(meshes: Array[MeshInstance3D], skeleton: Skeleton3D) -> TriangleMesh:
	var faces := PackedVector3Array()
	for mi in meshes:
		for surface in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(surface)
			var points := _rest_points(arrays, mi.skin, skeleton)
			for index: int in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
				faces.append(points[index])
	var shell := TriangleMesh.new()
	shell.create_from_faces(faces)
	return shell

static func _press_in(source: ArrayMesh, skin: Skin, skeleton: Skeleton3D, shell: TriangleMesh, center: Vector3) -> ArrayMesh:
	var result := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var points := _rest_points(arrays, skin, skeleton)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var moved := vertices.duplicate()
		for v in points.size():
			var out := points[v] - center
			var radius := out.length()
			if radius < 0.001:
				continue
			var dir := out / radius
			var hit: Dictionary = shell.intersect_ray(center, dir)
			if hit.is_empty():
				continue
			var most := center.distance_to(hit.position) - HAIR_GAP
			if radius <= most:
				continue
			var basis := _rest_basis(arrays, skin, skeleton, v, points.size())
			moved[v] = vertices[v] + basis.inverse() * (dir * (most - radius))
		arrays[Mesh.ARRAY_VERTEX] = moved
		for channel in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
			arrays[channel] = null
		var flags: int = source.call("surface_get_format", surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		result.surface_set_material(result.get_surface_count() - 1, source.surface_get_material(surface))
	return result

## Підкладка під одягом — у колір тканини сету: у щілині під полами чи біля
## пояса видно ту саму тканину, а не бурі латки.
static func _colour_undersuit(body: MeshInstance3D, gear: Dictionary) -> void:
	var mesh := body.mesh as ArrayMesh
	if mesh == null:
		return
	for surface in mesh.get_surface_count():
		var name := mesh.surface_get_name(surface)
		if not name.begins_with("under"):
			continue
		var slot := "chest" if name.begins_with("under_up") else "legs"
		var skin := String((gear.get(slot, {}) as Dictionary).get("skin", ""))
		if not SKIN_CLOTH.has(skin):
			continue
		var key := skin + "_under"
		if not _under_tinted.has(key):
			var material := _under_cloth().duplicate() as StandardMaterial3D
			material.albedo_color = (SKIN_CLOTH[skin] as Color).darkened(0.25)
			_under_tinted[key] = material
		body.set_surface_override_material(surface, _under_tinted[key])

## Нагрудник із полами (мантія, куртка лучника, сети друїда).
static func _is_skirted_body(part: String) -> bool:
	return part.ends_with("_Body") and (part.begins_with("Mage") or part.begins_with("Archer") or part.begins_with("Druid")) \
			and not part.get_slice("_", 0).ends_with("1")

## Поли закривають верх штанів: чужі штани з об'ємними пластинами інакше
## пробивали б їх. Трикутники штанів, що цілком вище подолу полів, ховаємо.
static var _trimmed := {}

## Свої штани сету лишаємо цілими: інакше в бігу з-під поли визирає голе стегно.
static func _trim_legs_under_robe(parts: Array, skeleton: Skeleton3D, gender: String) -> void:
	var hem := INF
	var robe := ""
	for part: Array in parts:
		if _is_skirted_body(part[0]):
			robe = String(part[0]).get_slice("_", 0)
			for mi: MeshInstance3D in part[1]:
				hem = minf(hem, _lowest_point(mi, skeleton))
	if hem == INF:
		return
	var limit := hem + 0.04
	for part: Array in parts:
		if not String(part[0]).ends_with("_Legs") or String(part[0]).get_slice("_", 0) == robe:
			continue
		for mi: MeshInstance3D in part[1]:
			var source := mi.mesh as ArrayMesh
			if source == null:
				continue
			var key := "%s|%s|%d|%d" % [gender, part[0], roundi(limit * 100.0), source.get_rid().get_id()]
			if not _trimmed.has(key):
				_trimmed[key] = _cut_above(source, mi.skin, skeleton, limit)
			mi.mesh = _trimmed[key]

## Нагрудник і поножі з РІЗНИХ сетів не підігнані одне під одне й пробивають
## одне одного рваними клаптями. Правило шарів: нагрудник лежить поверх
## поножів, а м'яку куртку поверх твердих поножів заправляємо під їхній пояс
## (полу нижче пояса прибираємо). Свій комплект не чіпаємо.
const TUCK_GAP := 0.009
const TUCK_MOST := 0.014
const TUCK_CLOTH := 0.028
const TUCK_HEM := 0.035
static var _tucked := {}

static func _tuck_legs_under_chest(parts: Array, skeleton: Skeleton3D, gender: String) -> void:
	var chests: Array = parts.filter(func(p: Array) -> bool: return String(p[0]).ends_with("_Body"))
	if chests.is_empty():
		return
	var chest: Array = chests[0]
	for part: Array in parts:
		var name := String(part[0])
		if not name.ends_with("_Legs") or name.get_slice("_", 0) == String(chest[0]).get_slice("_", 0):
			continue
		var cloth_over_armor := _is_cloth(String(chest[0])) and not _is_cloth(name)
		var under: Array = chest if cloth_over_armor else part
		var over: Array = part if cloth_over_armor else chest
		var hem := -INF
		if cloth_over_armor:
			var pelvis := skeleton.get_bone_global_rest(skeleton.find_bone("pelvis")).origin
			var top := -INF
			for mi: MeshInstance3D in part[1]:
				top = maxf(top, _highest_point(mi, skeleton))
			hem = minf(top, pelvis.y + 0.12) - TUCK_HEM
		for mi: MeshInstance3D in under[1]:
			var source := mi.mesh as ArrayMesh
			if source == null:
				continue
			var key := "%s|%s|%s|%d" % [gender, under[0], over[0], source.get_rid().get_id()]
			if not _tucked.has(key):
				if cloth_over_armor:
					var cut := _cut_below(source, mi.skin, skeleton, hem)
					_tucked[key] = _push_under(cut, mi.skin, skeleton, over[1], TUCK_CLOTH)
				else:
					_tucked[key] = _push_under(source, mi.skin, skeleton, over[1], TUCK_MOST)
			mi.mesh = _tucked[key]

static func _is_cloth(part: String) -> bool:
	return part.begins_with("Ranger_") or part.begins_with("Peasant_")

static func _highest_point(mi: MeshInstance3D, skeleton: Skeleton3D) -> float:
	var high := -INF
	var mesh := mi.mesh
	for surface in mesh.get_surface_count():
		for p: Vector3 in _rest_points(mesh.surface_get_arrays(surface), mi.skin, skeleton):
			high = maxf(high, p.y)
	return high

## Сітка без трикутників, що цілком нижче limit.
static func _cut_below(source: ArrayMesh, skin: Skin, skeleton: Skeleton3D, limit: float) -> ArrayMesh:
	var result := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var points := _rest_points(arrays, skin, skeleton)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for t in range(0, indices.size(), 3):
			if points[indices[t]].y < limit and points[indices[t + 1]].y < limit and points[indices[t + 2]].y < limit:
				continue
			kept.append(indices[t])
			kept.append(indices[t + 1])
			kept.append(indices[t + 2])
		# Поверхню не викидаємо: перефарбовані матеріали прив'язані за номером.
		if kept.is_empty():
			kept = PackedInt32Array([indices[0], indices[0], indices[0]])
		arrays[Mesh.ARRAY_INDEX] = kept
		for channel in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
			arrays[channel] = null
		var flags: int = source.call("surface_get_format", surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		result.surface_set_material(result.get_surface_count() - 1, source.surface_get_material(surface))
	return result

static func _push_under(source: ArrayMesh, skin: Skin, skeleton: Skeleton3D, over: Array, most: float) -> ArrayMesh:
	var pelvis := skeleton.get_bone_global_rest(skeleton.find_bone("pelvis")).origin
	var low := pelvis.y - 0.1
	# Трикутники нагрудника в зоні пояса.
	var tris := PackedVector3Array()
	var top := -99.0
	for garment: MeshInstance3D in over:
		for surface in garment.mesh.get_surface_count():
			var arrays := garment.mesh.surface_get_arrays(surface)
			var points := _rest_points(arrays, garment.skin, skeleton)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for t in range(0, indices.size(), 3):
				var a := points[indices[t]]
				var b := points[indices[t + 1]]
				var c := points[indices[t + 2]]
				if maxf(a.y, maxf(b.y, c.y)) < low or minf(a.y, minf(b.y, c.y)) > pelvis.y + 0.3:
					continue
				top = maxf(top, maxf(a.y, maxf(b.y, c.y)))
				tris.append(a)
				tris.append(b)
				tris.append(c)
	if tris.is_empty():
		return source
	var result := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var points := _rest_points(arrays, skin, skeleton)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var moved := vertices.duplicate()
		for v in points.size():
			var p := points[v]
			if p.y < low or p.y > top:
				continue
			# Промінь від осі тулуба назовні крізь цю точку: де проходить нагрудник?
			var axis := Vector3(0.0, p.y, pelvis.z)
			var out := p - axis
			var radius := out.length()
			if radius < 0.03:
				continue
			var dir := out / radius
			var cover := -1.0
			for t in range(0, tris.size(), 3):
				if minf(tris[t].y, minf(tris[t + 1].y, tris[t + 2].y)) > p.y or maxf(tris[t].y, maxf(tris[t + 1].y, tris[t + 2].y)) < p.y:
					continue
				var hit: Variant = Geometry3D.ray_intersects_triangle(axis, dir, tris[t], tris[t + 1], tris[t + 2])
				if hit != null:
					cover = maxf(cover, axis.distance_to(hit))
			if cover < 0.0 or radius < cover - TUCK_GAP or radius > cover + most:
				continue
			var shift := dir * (cover - TUCK_GAP - radius)
			# Зсув із пози спокою назад у координати сітки.
			var basis := _rest_basis(arrays, skin, skeleton, v, points.size())
			moved[v] = vertices[v] + basis.inverse() * shift
		arrays[Mesh.ARRAY_VERTEX] = moved
		for channel in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
			arrays[channel] = null
		var flags: int = source.call("surface_get_format", surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		result.surface_set_material(result.get_surface_count() - 1, source.surface_get_material(surface))
	return result

## Поворот і масштаб, якими поза спокою переносить вершину v.
static func _rest_basis(arrays: Array, skin: Skin, skeleton: Skeleton3D, v: int, count: int) -> Basis:
	if skin == null or arrays[Mesh.ARRAY_BONES] == null:
		return Basis.IDENTITY
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / maxi(count, 1)
	var sum := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	var total := 0.0
	for k in per:
		var w := weights[v * per + k]
		if w <= 0.0:
			continue
		var bind := bones[v * per + k]
		var bone := skin.get_bind_bone(bind)
		if bone < 0:
			bone = skeleton.find_bone(skin.get_bind_name(bind))
		var b := (skeleton.get_bone_global_rest(maxi(bone, 0)) * skin.get_bind_pose(bind)).basis
		sum = Basis(sum.x + b.x * w, sum.y + b.y * w, sum.z + b.z * w)
		total += w
	if total <= 0.0 or absf(sum.determinant()) < 1e-12:
		return Basis.IDENTITY
	return Basis(sum.x / total, sum.y / total, sum.z / total)

static func _lowest_point(mi: MeshInstance3D, skeleton: Skeleton3D) -> float:
	var low := INF
	var mesh := mi.mesh
	for surface in mesh.get_surface_count():
		for p: Vector3 in _rest_points(mesh.surface_get_arrays(surface), mi.skin, skeleton):
			low = minf(low, p.y)
	return low

static func _cut_above(source: ArrayMesh, skin: Skin, skeleton: Skeleton3D, limit: float) -> ArrayMesh:
	var result := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var points := _rest_points(arrays, skin, skeleton)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for t in range(0, indices.size(), 3):
			if points[indices[t]].y > limit and points[indices[t + 1]].y > limit and points[indices[t + 2]].y > limit:
				continue
			kept.append(indices[t])
			kept.append(indices[t + 1])
			kept.append(indices[t + 2])
		arrays[Mesh.ARRAY_INDEX] = kept
		for channel in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
			arrays[channel] = null
		var flags: int = source.call("surface_get_format", surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		result.surface_set_material(result.get_surface_count() - 1, source.surface_get_material(surface))
	return result

## Деякі частини в чоловічому й жіночому варіанті звуться трохи інакше.
static func _gender_part(part: String, gender: String) -> String:
	if gender == "female":
		return part.replace("Feet_Boots", "Feet").replace("Acc_Pauldron", "Acc_Pauldrons")
	return part

static func _attach(path: String, skeleton: Skeleton3D, tint: Color, rarity: String = "", skin: String = "") -> Array[MeshInstance3D]:
	var scene: Node3D = (_cached(path) as PackedScene).instantiate()
	var added: Array[MeshInstance3D] = []
	for mesh: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		mesh.owner = null
		mesh.get_parent().remove_child(mesh)
		skeleton.add_child(mesh)
		mesh.skeleton = NodePath("..")
		if SKIN_CLOTH.has(skin):
			_cloth_over_skin(mesh, skeleton, SKIN_CLOTH[skin])
		_tint(mesh, tint, rarity, skin)
		added.append(mesh)
	scene.free()
	return added

## "Гола шкіра", вшита в одяг Quaternius: кисті лишаються шкірою, а решта
## (смужка біля пахви, шия) у сеті — тканина: трикутники, де головна
## кістка не кисть і не пальці, переносимо в окрему поверхню кольору тканини.
static func _cloth_over_skin(mesh: MeshInstance3D, skeleton: Skeleton3D, cloth_color: Color) -> void:
	var source := mesh.mesh
	var cache_key := StringName("cloth_" + cloth_color.to_html(false))
	if source.has_meta(cache_key):
		mesh.mesh = source.get_meta(cache_key)
		return
	var result := ArrayMesh.new()
	var cloth_mat := StandardMaterial3D.new()
	cloth_mat.albedo_color = cloth_color
	cloth_mat.roughness = 0.9
	cloth_mat.resource_name = "SetCloth"
	var hand_bones := {}
	for b in skeleton.get_bone_count():
		var n := skeleton.get_bone_name(b)
		if n.begins_with("hand") or n.begins_with("index") or n.begins_with("middle") or n.begins_with("ring") 				or n.begins_with("pinky") or n.begins_with("thumb"):
			hand_bones[b] = true
	var changed := false
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var material := source.surface_get_material(surface)
		var name := material.resource_name.to_lower() if material != null else ""
		var flags: int = source.call("surface_get_format", surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		if not (name.contains("regular") or name.contains("skin")) or arrays[Mesh.ARRAY_BONES] == null:
			result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
			result.surface_set_material(result.get_surface_count() - 1, material)
			continue
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := 8 if flags != 0 else 4
		var bind_bones := mesh.skin
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var skin_idx := PackedInt32Array()
		var cloth_idx := PackedInt32Array()
		for t in range(0, indices.size(), 3):
			var on_hand := 0
			for k in 3:
				var v := indices[t + k]
				var best := 0
				for j in per:
					if weights[v * per + j] > weights[v * per + best]:
						best = j
				var bone := bones[v * per + best]
				if bind_bones != null and bone < bind_bones.get_bind_count():
					var bname := bind_bones.get_bind_name(bone)
					bone = skeleton.find_bone(bname) if bname != &"" else bind_bones.get_bind_bone(bone)
				if hand_bones.has(bone):
					on_hand += 1
			var target := skin_idx if on_hand >= 2 else cloth_idx
			target.append(indices[t])
			target.append(indices[t + 1])
			target.append(indices[t + 2])
		for pair in [[skin_idx, material], [cloth_idx, cloth_mat]]:
			if (pair[0] as PackedInt32Array).is_empty():
				continue
			var part := arrays.duplicate()
			part[Mesh.ARRAY_INDEX] = pair[0]
			result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part, [], {}, flags)
			result.surface_set_material(result.get_surface_count() - 1, pair[1])
		changed = true
	if changed:
		mesh.mesh = result
		source.set_meta(cache_key, result)

## Перефарбувати всі матеріали меша (копії — оригінал спільний).
## skin — свій атлас сету (T_<skin>_Ranger / T_<skin>_Peasant): той самий
## одяг, але в кольорах сету, зі збереженими складками й швами.
static func _tint(mesh: MeshInstance3D, tint: Color, rarity: String = "", skin: String = "") -> void:
	for surface in mesh.mesh.get_surface_count():
		var source := mesh.mesh.surface_get_material(surface) as BaseMaterial3D
		if source == null:
			continue
		var name := source.resource_name.to_lower()
		# Шкіру на одязі (руки, ноги в шортах) фарбує колір шкіри, не рідкості.
		if name.contains("regular") or name.contains("skin") or name.contains("superhero"):
			mesh.set_surface_override_material(surface, _variant(source, "plain"))
			continue
		var key := "%s|%s|%s" % [tint.to_html(), rarity, skin]
		var material := _variant(source, key)
		if skin != "":
			var family := "Peasant" if name.contains("peasant") else ("Ranger" if name.contains("ranger") else "")
			var atlas := OUTFITS + "T_%s_%s.png" % [skin, family]
			if family != "" and ResourceLoader.exists(atlas):
				material.albedo_texture = _cached(atlas) as Texture2D
		material.albedo_color = source.albedo_color * tint
		if rarity == "legendary":
			material.emission_enabled = true
			material.emission = Color(1.0, 0.75, 0.3)
			material.emission_energy_multiplier = 0.05
		elif rarity == "epic":
			material.rim_enabled = true
			material.rim = 0.6
			material.rim_tint = 0.8
		mesh.set_surface_override_material(surface, material)

static func _paint_skin(mesh: MeshInstance3D, tone: Color) -> void:
	for surface in mesh.mesh.get_surface_count():
		var source := mesh.mesh.surface_get_material(surface) as BaseMaterial3D
		if source == null:
			continue
		var material := _variant(source, "skin|" + tone.to_html())
		material.albedo_color = source.albedo_color * tone
		mesh.set_surface_override_material(surface, material)

## Копія матеріалу під перефарбування — одна на (оригінал, ключ). Живе разом з
## оригіналом: не створюється й не звільняється щоразу, як героя переодягають
## (звільнення на спільній сітці дає помилку "material is null").
static func _variant(source: BaseMaterial3D, key: String) -> BaseMaterial3D:
	var variants: Dictionary = source.get_meta(&"variants", {})
	if variants.has(key):
		return variants[key]
	var material: BaseMaterial3D = source.duplicate()
	if material.has_meta(&"variants"):
		material.remove_meta(&"variants")  # duplicate() копіює й мету
	variants[key] = material
	source.set_meta(&"variants", variants)
	return material

## Наскільки близько до одягу має бути шкіра, щоб сховатись (метри).
## Шкіра ховається, лише коли вона ПРЯМО під/над одягом (проєкція на
## трикутник падає всередину нього): так м'яз, що вилазить крізь одяг,
## зникає, а шкіра одразу ЗА краєм одягу лишається — без прозорої щілини
## між штанами й голим торсом. Біля самого краю — лише впритул (EDGE).
const COVER_RADIUS := 0.045
## Наскільки далеко над шкірою (уздовж нормалі) річ ще вважається накриттям.
const COVER_RAY := 0.12
const EDGE_RADIUS := 0.008
## Шкіра між краями ДВОХ різних речей (пройма між безрукавкою й рукавом)
## ховається, якщо обидва краї ближче за це.
const GAP_RADIUS := 0.07
const HASH_CELL := 0.06

## Тіло без шкіри, закритої одягом (кешується за набором частин).
## Геометрично: вершина тіла ховається, якщо поруч (у позі спокою) є
## трикутник одягу. Так короткі штани не "з'їдають" гомілку, а довгий
## рукав ховає всю руку.
static func _armpit_vertices(arrays: Array, skin: Skin, skeleton: Skeleton3D) -> PackedByteArray:
	var result := PackedByteArray()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	result.resize(points.size())
	if arrays[Mesh.ARRAY_BONES] == null or skin == null:
		return result
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / maxi(points.size(), 1)
	var shoulder := 0.21
	var shoulder_y := 1.45
	var sb := skeleton.find_bone("upperarm_l")
	if sb >= 0:
		shoulder = absf(skeleton.get_bone_global_rest(sb).origin.x)
		shoulder_y = skeleton.get_bone_global_rest(sb).origin.y
	var kind := {}
	for i in skin.get_bind_count():
		var n := String(skin.get_bind_name(i))
		if n == "":
			n = skeleton.get_bone_name(skin.get_bind_bone(i))
		if n.begins_with("Head") or n.begins_with("neck"):
			kind[i] = 3
		else:
			kind[i] = 1 if n.begins_with("upperarm") else (2 if n.begins_with("spine") or n.begins_with("clavicle") else 0)
	for v in points.size():
		var arm := 0.0
		var torso := 0.0
		var head := 0.0
		for j in per:
			var k: int = kind.get(bones[v * per + j], 0)
			if k == 1:
				arm += weights[v * per + j]
			elif k == 2:
				torso += weights[v * per + j]
			elif k == 3:
				head += weights[v * per + j]
		# 2 — голова й шия: не ховаємо ніколи (обличчя під шоломом, шия
		# під каптуром лишаються).
		if head > 0.5:
			result[v] = 2
		elif arm > 0.03 and torso > 0.03:
			result[v] = 1
		# Плече біля суглоба: верх рукава у T-позі його не накриває, а з
		# опущеною рукою воно видно крізь пройму.
		elif arm > 0.35 and absf(points[v].x) < shoulder + (0.19 if points[v].z < -0.05 else 0.14):
			result[v] = 3
		# Бік торса під пахвою (широкий м'яз) — так само.
		elif torso > 0.5 and absf(points[v].x) > shoulder * 0.55 and points[v].y > shoulder_y - 0.2:
			result[v] = 3
	return result

static func _edge_key(a: Vector3, b: Vector3) -> String:
	var ka := "%.4f,%.4f,%.4f" % [a.x, a.y, a.z]
	var kb := "%.4f,%.4f,%.4f" % [b.x, b.y, b.z]
	return ka + "|" + kb if ka < kb else kb + "|" + ka

## Точка лежить на ребрі-краю (біти borders) трикутника.
static func _on_border(q: Vector3, a: Vector3, b: Vector3, c: Vector3, bits: int) -> bool:
	var corners := [a, b, c]
	for e in 3:
		if (bits & (1 << e)) == 0:
			continue
		var p0: Vector3 = corners[e]
		var p1: Vector3 = corners[(e + 1) % 3]
		var seg := p1 - p0
		var t := clampf((q - p0).dot(seg) / maxf(seg.length_squared(), 1e-12), 0.0, 1.0)
		if (p0 + seg * t).distance_squared_to(q) < 1e-8:
			return true
	return false

## Проєкція точки на площину трикутника падає всередину трикутника.
static func _over_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> bool:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return false
	var q := p - n * ((p - a).dot(n) / n.length_squared())
	return (b - a).cross(q - a).dot(n) >= 0.0 and (c - b).cross(q - b).dot(n) >= 0.0 and (a - c).cross(q - c).dot(n) >= 0.0

static func _masked_body(gender: String, parts: Array, mesh: MeshInstance3D, skeleton: Skeleton3D) -> Mesh:
	var names := PackedStringArray()
	for part: Array in parts:
		names.append(part[0])
	names.sort()
	var key := gender + "|" + ",".join(names)
	if _masked.has(key):
		return _masked[key]
	var covers: Array = []
	for part: Array in parts:
		covers.append(_cover_for(gender, part[0], part[1], mesh, skeleton))
	# Стандартний одяг (жилет, сорочка, штани) шитий впритул: під ним
	# підкладку тулуба (вище пояса) чи стегон (нижче) втискаємо глибше.
	var deep := [false, false]
	for part: String in names:
		if part in ["Ranger_Body", "Peasant_Body"]:
			deep[0] = true
		elif part in ["Ranger_Legs", "Peasant_Legs"]:
			deep[1] = true
	var result := _apply_cover(mesh.mesh, covers, skeleton, mesh.skin, deep)
	_masked[key] = result
	return result

## Яку шкіру ховає одна річ: з готового файлу, а якщо її там немає (чи
## модель змінили) — рахуємо тут (повільно: тоді перезапусти
## tools/bake_skin_masks.tscn).
static func _cover_for(gender: String, part: String, meshes: Array[MeshInstance3D], body: MeshInstance3D, skeleton: Skeleton3D) -> Array:
	if not _masks_loaded:
		_masks_loaded = true
		if ResourceLoader.exists(MASKS_PATH):
			_part_cover = (load(MASKS_PATH) as Resource).get_meta(&"masks", {}).duplicate()
	var key := gender + "/" + part
	var size := _triangle_count(meshes)
	var entry: Dictionary = _part_cover.get(key, {})
	if int(entry.get("size", -1)) == size and int(entry.get("ver", 1)) == MASK_VERSION:
		return entry.flags
	var boots := part.contains("Feet") or part.contains("Boots")
	# Мантії мага й куртки лучника з полами ноги не ховають: під полами їх
	# видно, коли поножів немає.
	var skirted := _is_skirted_body(part)
	# Стартовий жилет і рукави: біля них уся шкіра торса йде під «білизну».
	var snug := 0.1 if part.contains("Ranger_Arms") else (0.08 if part == "Ranger_Body" or part == "Peasant_Body" else 0.0)
	var flags := _compute_cover(body, skeleton, meshes, boots, skirted, snug)
	_part_cover[key] = {"size": size, "ver": MASK_VERSION, "flags": flags}
	return flags

static func _triangle_count(meshes: Array[MeshInstance3D]) -> int:
	var count := 0
	for garment in meshes:
		var mesh := garment.mesh as ArrayMesh
		for surface in mesh.get_surface_count():
			count += mesh.surface_get_array_index_len(surface)
	return count

## Байт маски: молодші 2 біти — позначка, решта — на скільки міліметрів
## річ пройшла ПІД шкіру в цій точці (глибше за неї ховається підкладка).
const MASK_VERSION := 2
const SUNK_LIMIT := 0.04
## Тулуб і стегна м'язисті: тонка безрукавка чи штани можуть лежати значно
## глибше за шкіру, і та стирчить клаптями.
const SUNK_TORSO := 0.062
const SUNK_CALF := 0.05

## Позначки по вершинах тіла (0 — видно, 1 — накрита, 2 — пахва) для
## кожної поверхні тіла. Чоботи ховають усю стопу (інакше пальці визирають
## крізь носок).
static func _compute_cover(mesh: MeshInstance3D, skeleton: Skeleton3D, garments: Array[MeshInstance3D], boots: bool,
		keep_legs: bool = false, snug: float = 0.0) -> Array:
	# Трикутники одягу в позі спокою, розкладені по клітинках простору.
	var grid := {}
	var tris := PackedVector3Array()
	# Які ребра трикутників — зовнішній край одягу (ребро лише одного
	# трикутника): біт 1/2/4 для ребер ab/bc/ca.
	var borders := PackedByteArray()
	var owners := PackedInt32Array()
	# Верх кожної речі (у позі спокою): вище за нього вона шкіру не ховає.
	var tops := PackedFloat32Array()
	for garment_index in garments.size():
		var garment := garments[garment_index]
		for surface in garment.mesh.get_surface_count():
			var arrays := garment.mesh.surface_get_arrays(surface)
			var points := _rest_points(arrays, garment.skin, skeleton)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var uses := {}
			if tops.size() <= garment_index:
				tops.resize(garment_index + 1)
				tops[garment_index] = -99.0
			for pt in points:
				tops[garment_index] = maxf(tops[garment_index], pt.y)
			for t in range(0, indices.size(), 3):
				for e in 3:
					var edge := _edge_key(points[indices[t + e]], points[indices[t + (e + 1) % 3]])
					uses[edge] = int(uses.get(edge, 0)) + 1
			for t in range(0, indices.size(), 3):
				var bits := 0
				for e in 3:
					if int(uses[_edge_key(points[indices[t + e]], points[indices[t + (e + 1) % 3]])]) == 1:
						bits |= 1 << e
				borders.append(bits)
				owners.append(garment_index)
			for t in range(0, indices.size(), 3):
				var a := points[indices[t]]
				var b := points[indices[t + 1]]
				var c := points[indices[t + 2]]
				var id := tris.size() / 3
				tris.append(a)
				tris.append(b)
				tris.append(c)
				var lo := (a.min(b).min(c) - Vector3.ONE * GAP_RADIUS * 1.6) / HASH_CELL
				var hi := (a.max(b).max(c) + Vector3.ONE * GAP_RADIUS * 1.6) / HASH_CELL
				for x in range(floori(lo.x), floori(hi.x) + 1):
					for y in range(floori(lo.y), floori(hi.y) + 1):
						for z in range(floori(lo.z), floori(hi.z) + 1):
							var cell := Vector3i(x, y, z)
							if not grid.has(cell):
								grid[cell] = PackedInt32Array()
							var list: PackedInt32Array = grid[cell]
							list.append(id)
							grid[cell] = list
	var result: Array = []
	var source := mesh.mesh
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var points := _rest_points(arrays, mesh.skin, skeleton)
		var covered := PackedByteArray()
		covered.resize(points.size())
		# Пахва: вага ділиться між плечем і торсом. У T-позі маски вона
		# далеко від одягу, а з опущеними руками випирає крізь нього.
		var armpit := _armpit_vertices(arrays, mesh.skin, skeleton)
		for v in points.size():
			var p := points[v]
			var cell := Vector3i(floori(p.x / HASH_CELL), floori(p.y / HASH_CELL), floori(p.z / HASH_CELL))
			if not grid.has(cell):
				continue
			var edge_of := -1
			if armpit[v] == 2:
				continue
			var gap := GAP_RADIUS * (1.6 if armpit[v] == 1 else 1.0)
			for id: int in grid[cell]:
				var a := tris[id * 3]
				var b := tris[id * 3 + 1]
				var c := tris[id * 3 + 2]
				var closest := _closest_on_triangle(p, a, b, c)
				var dist := p.distance_squared_to(closest)
				if dist >= gap * gap or p.y > tops[owners[id]] + 0.006:
					continue
				if armpit[v] == 1:
					covered[v] = 2
					break
				if armpit[v] == 3 and dist < 0.065 * 0.065:
					covered[v] = 2
					break
				var border := _on_border(closest, a, b, c, borders[id])
				if dist < EDGE_RADIUS * EDGE_RADIUS or (dist < COVER_RADIUS * COVER_RADIUS and (not border or _over_triangle(p, a, b, c))):
					covered[v] = 1
					break
				# Дві РІЗНІ речі поруч (пройма між безрукавкою й рукавом,
				# пояс між сорочкою й штанами) — щілина між ними, ховаємо.
				if edge_of >= 0 and edge_of != owners[id]:
					covered[v] = 1
					break
				edge_of = owners[id]
		# Ховаємо лише те, що справді НАКРИТО: над точкою шкіри (уздовж її
		# нормалі) має бути річ ближче за COVER_RAY. Інакше — лишаємо шкіру:
		# краще видно плече, ніж дірку наскрізь (безрукавка, край чобота).
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var rest_normals := _rest_normals(normals, arrays, mesh.skin, skeleton)
		var torso := _bone_vertices(arrays, mesh.skin, skeleton, ["spine", "clavicle", "pelvis", "thigh"])
		var calves := _bone_vertices(arrays, mesh.skin, skeleton, ["calf"])
		# Спершу — де річ ПІД шкірою і наскільки глибоко.
		var sunk := PackedInt32Array()
		sunk.resize(points.size())
		for v in points.size():
			var p := points[v]
			var cell := Vector3i(floori(p.x / HASH_CELL), floori(p.y / HASH_CELL), floori(p.z / HASH_CELL))
			var dir := rest_normals[v]
			var limit := SUNK_TORSO if torso[v] else (SUNK_CALF if calves[v] else SUNK_LIMIT)
			var deepest := 0.0
			for id: int in grid.get(cell, PackedInt32Array()):
				var hit: Variant = Geometry3D.ray_intersects_triangle(p + dir * 0.002, -dir, tris[id * 3], tris[id * 3 + 1], tris[id * 3 + 2])
				if hit != null:
					var below := (p - (hit as Vector3)).dot(dir)
					if below < limit:
						deepest = maxf(deepest, below)
			if deepest > 0.0:
				sunk[v] = ceili(deepest * 1000.0)
				# Клапоть тулуба чи ноги прорізав річ наскрізь — ховаємо.
				if (torso[v] or calves[v]) and armpit[v] != 2:
					covered[v] = maxi(covered[v], 1)
		for v in points.size():
			if covered[v] == 0 or ((torso[v] or calves[v]) and sunk[v] > 0):
				continue
			var p := points[v]
			var cell := Vector3i(floori(p.x / HASH_CELL), floori(p.y / HASH_CELL), floori(p.z / HASH_CELL))
			var dir := rest_normals[v]
			var hit_any := false
			for id: int in grid.get(cell, PackedInt32Array()):
				var hit: Variant = Geometry3D.ray_intersects_triangle(p - dir * 0.004, dir, tris[id * 3], tris[id * 3 + 1], tris[id * 3 + 2])
				if hit != null and (hit as Vector3).distance_to(p) < COVER_RAY:
					hit_any = true
					break
				# Шкіра трохи прорізала річ (річ ПІД нею) — теж ховаємо.
				var back: Variant = Geometry3D.ray_intersects_triangle(p + dir * 0.004, -dir, tris[id * 3], tris[id * 3 + 1], tris[id * 3 + 2])
				if back != null and (back as Vector3).distance_to(p) < 0.035:
					hit_any = true
					break
			if not hit_any:
				covered[v] = 0
		if keep_legs:
			var legs := _bone_vertices(arrays, mesh.skin, skeleton, ["thigh", "calf"])
			for v in points.size():
				if legs[v]:
					covered[v] = 0
		if boots:
			var feet := _bone_vertices(arrays, mesh.skin, skeleton, ["foot", "ball"])
			for v in points.size():
				if feet[v]:
					covered[v] = 1
		# Стартовий одяг шитий під худіше тіло: біля пахв і боків шкіра
		# йде під «білизну», інакше стирчать клапті між жилетом і рукавом.
		if snug > 0.0:
			var chest := _bone_vertices(arrays, mesh.skin, skeleton, ["spine", "clavicle"])
			var bone := skeleton.find_bone("upperarm_l")
			var below := (skeleton.get_bone_global_rest(bone).origin.y if bone >= 0 else 1.45) - 0.02
			# Лікті: на згині шкіра вилазить крізь рукав.
			var joint := skeleton.find_bone("lowerarm_l")
			var elbow := absf(skeleton.get_bone_global_rest(joint).origin.x) if joint >= 0 else 0.43
			var arm := _bone_vertices(arrays, mesh.skin, skeleton, ["upperarm", "lowerarm"])
			for v in points.size():
				var p := points[v]
				if covered[v] == 2 or armpit[v] == 2:
					continue
				var bend := snug >= 0.1 and arm[v] == 1 and absf(absf(p.x) - elbow) < 0.1
				if not bend and (p.y > below or p.y < 0.95 or (armpit[v] == 0 and chest[v] == 0)):
					continue
				var cell := Vector3i(floori(p.x / HASH_CELL), floori(p.y / HASH_CELL), floori(p.z / HASH_CELL))
				for id: int in grid.get(cell, PackedInt32Array()):
					if p.distance_squared_to(_closest_on_triangle(p, tris[id * 3], tris[id * 3 + 1], tris[id * 3 + 2])) < snug * snug:
						covered[v] = 2
						break
		for v in points.size():
			if sunk[v] > 0:
				covered[v] = covered[v] | (mini(sunk[v], 63) << 2)
		result.append(covered)
	return result

## Підкладка: на стільки метрів сховане тіло втиснуте всередину.
const UNDER_DEPTH := 0.014
## Під стандартним одягом тулуб і стегна втискаємо ще глибше: в русі одяг і
## м'язисте тіло гнуться по-різному, і мілка підкладка проступала крізь тканину.
const UNDER_TORSO := 0.012
static var _under_material: StandardMaterial3D
static var _under_tinted := {}

## Темна «білизна» під речами: крізь щілину між речами (пахва, пояс, пах)
## видно тінь під одягом, а не наскрізь.
static func _under_cloth() -> StandardMaterial3D:
	if _under_material == null:
		_under_material = StandardMaterial3D.new()
		_under_material.resource_name = "Undersuit"
		_under_material.albedo_color = Color(0.17, 0.115, 0.075)
		_under_material.roughness = 1.0
		_under_material.metallic_specular = 0.1
		# двобічна: крізь шпарину на краю шкіри видно темну стінку, а не тло
		_under_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _under_material

## Схована частина поверхні тіла окремою поверхнею, втиснутою всередину.
## Повертає [масиви, морф-цілі, прапорці] або порожньо.
static func _undersuit(arrays: Array, shapes: Array, removed: PackedInt32Array, skip: PackedByteArray, sunk: PackedByteArray,
		torso: PackedByteArray, flags: int) -> Array:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var remap := PackedInt32Array()
	remap.resize(vertices.size())
	remap.fill(-1)
	var used := PackedInt32Array()
	var indices := PackedInt32Array()
	for t in range(0, removed.size(), 3):
		# Стопи в чоботах не потрібні: тонкі пальці вивернулись би назовні.
		if skip[removed[t]] or skip[removed[t + 1]] or skip[removed[t + 2]]:
			continue
		for k in 3:
			var v := removed[t + k]
			if remap[v] < 0:
				remap[v] = used.size()
				used.append(v)
			indices.append(remap[v])
	if indices.is_empty():
		return []
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	# Сусідні точки теж трохи глибше, щоб трикутник між ними не випирав.
	var spread := sunk.duplicate()
	for t in range(0, removed.size(), 3):
		var most := maxi(sunk[removed[t]], maxi(sunk[removed[t + 1]], sunk[removed[t + 2]]))
		for k in 3:
			spread[removed[t + k]] = maxi(spread[removed[t + k]], most - 8)
	var insets := PackedFloat32Array()
	insets.resize(used.size())
	for i in used.size():
		var mm := spread[used[i]]
		insets[i] = maxf(UNDER_DEPTH, mm * 0.001 + 0.007) if mm > 0 else UNDER_DEPTH
		if torso[used[i]]:
			insets[i] += UNDER_TORSO
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for channel in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
		var data: Variant = arrays[channel]
		if data == null or data.size() == 0:
			continue
		var per: int = data.size() / vertices.size()
		var picked: Variant = data.duplicate()
		picked.resize(used.size() * per)
		for i in used.size():
			for k in per:
				picked[i * per + k] = data[used[i] * per + k]
		out[channel] = picked
	var points: PackedVector3Array = out[Mesh.ARRAY_VERTEX]
	for i in used.size():
		points[i] -= normals[used[i]].normalized() * insets[i]
	out[Mesh.ARRAY_VERTEX] = points
	out[Mesh.ARRAY_INDEX] = indices
	var out_shapes := []
	for shape: Array in shapes:
		var morph := []
		morph.resize(shape.size())
		for channel in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT]:
			var data: Variant = shape[channel]
			if data == null or data.size() == 0:
				continue
			var per: int = data.size() / vertices.size()
			var picked: Variant = data.duplicate()
			picked.resize(used.size() * per)
			for i in used.size():
				for k in per:
					picked[i * per + k] = data[used[i] * per + k]
			morph[channel] = picked
		var moved: PackedVector3Array = morph[Mesh.ARRAY_VERTEX]
		for i in used.size():
			moved[i] -= normals[used[i]].normalized() * insets[i]
		morph[Mesh.ARRAY_VERTEX] = moved
		out_shapes.append(morph)
	return [out, out_shapes, flags]

## Тіло без схованих трикутників: позначки всіх речей разом.
static func _apply_cover(source: Mesh, covers: Array, skeleton: Skeleton3D, skin: Skin, deep: Array = [false, false]) -> ArrayMesh:
	var result := ArrayMesh.new()
	var under := []
	# Морф-цілі обличчя (у жіночого тіла) мусять бути й у новій сітці.
	result.blend_shape_mode = (source as ArrayMesh).blend_shape_mode if source is ArrayMesh else Mesh.BLEND_SHAPE_MODE_NORMALIZED
	for shape in source.get_blend_shape_count():
		result.add_blend_shape(source.get_blend_shape_name(shape))
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var count := (covers[0][surface] as PackedByteArray).size()
		var covered := PackedByteArray()
		var sunk := PackedByteArray()
		covered.resize(count)
		sunk.resize(count)
		for cover: Array in covers:
			var other: PackedByteArray = cover[surface]
			for v in count:
				covered[v] = maxi(covered[v], other[v] & 3)
				sunk[v] = maxi(sunk[v], other[v] >> 2)
		var kept := PackedInt32Array()
		var removed := PackedInt32Array()
		for t in range(0, indices.size(), 3):
			var hide := covered[indices[t]] > 0 and covered[indices[t + 1]] > 0 and covered[indices[t + 2]] > 0
			# Пахва: досить однієї схованої вершини.
			if covered[indices[t]] == 2 or covered[indices[t + 1]] == 2 or covered[indices[t + 2]] == 2:
				hide = true
			if hide:
				removed.append(indices[t])
				removed.append(indices[t + 1])
				removed.append(indices[t + 2])
			else:
				kept.append(indices[t])
				kept.append(indices[t + 1])
				kept.append(indices[t + 2])
		# Стопи й пальці тонкі: підкладка в них вивернулась би назовні.
		var thin := _bone_vertices(arrays, skin, skeleton, ["foot", "ball", "hand", "thumb", "index", "middle", "ring", "pinky"])
		arrays[Mesh.ARRAY_INDEX] = kept
		# Додаткові канали (custom) тілу не потрібні, а без їхнього формату
		# сітка не створюється.
		for channel in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
			arrays[channel] = null
		var flags: int = source.call("surface_get_format", surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		var shapes: Array = source.surface_get_blend_shape_arrays(surface) if source is ArrayMesh else []
		for shape: Array in shapes:
			shape[Mesh.ARRAY_INDEX] = null
		if not removed.is_empty():
			var torso := _bone_vertices(arrays, skin, skeleton, ["spine", "clavicle", "pelvis", "thigh"])
			var heights := _rest_points(arrays, skin, skeleton)
			var pelvis := skeleton.get_bone_global_rest(skeleton.find_bone("pelvis")).origin.y
			# Низ паху й внутрішній бік стегон глибше не втискаємо — інакше щілина.
			var facing := _rest_normals(arrays[Mesh.ARRAY_NORMAL], arrays, skin, skeleton)
			for v in heights.size():
				if absf(heights[v].x) < 0.09 and heights[v].y < pelvis + 0.03 						and (facing[v].y < -0.35 or absf(facing[v].x) > 0.55):
					torso[v] = 0
			# Двома поверхнями — вище й нижче пояса: кожна фарбується під свою річ.
			var waist := pelvis + 0.07
			var halves := [PackedInt32Array(), PackedInt32Array()]
			for t in range(0, removed.size(), 3):
				var half := 0 if heights[removed[t]].y > waist else 1
				var list: PackedInt32Array = halves[half]
				list.append_array(removed.slice(t, t + 3))
				halves[half] = list
			for half in 2:
				var none := PackedByteArray()
				none.resize(torso.size())
				var suit := _undersuit(arrays, shapes, halves[half], thin, sunk, torso if deep[half] else none, flags)
				if not suit.is_empty():
					suit.append("under_up%d" % surface if half == 0 else "under_low%d" % surface)
					under.append(suit)
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes, {}, flags)
		result.surface_set_material(surface, source.surface_get_material(surface))
	# Підкладка — після всіх поверхонь тіла, щоб їхні номери не зсунулись.
	for suit: Array in under:
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, suit[0], suit[1], {}, suit[2])
		result.surface_set_material(result.get_surface_count() - 1, _under_cloth())
		result.surface_set_name(result.get_surface_count() - 1, suit[3])
	return result

## Вершини меша в позі спокою скелета (як їх і малює гра без анімації).
## Вершини, у яких вага кісток із цими назвами — понад половину.
static func _bone_vertices(arrays: Array, skin: Skin, skeleton: Skeleton3D, prefixes: Array) -> PackedByteArray:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var result := PackedByteArray()
	result.resize(points.size())
	if arrays[Mesh.ARRAY_BONES] == null or skin == null:
		return result
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / maxi(points.size(), 1)
	var foot := {}
	for i in skin.get_bind_count():
		var n := String(skin.get_bind_name(i))
		if n == "":
			n = skeleton.get_bone_name(skin.get_bind_bone(i))
		foot[i] = prefixes.any(func(prefix: String) -> bool: return n.begins_with(prefix))
	for v in points.size():
		var w := 0.0
		for j in per:
			if foot.get(bones[v * per + j], false):
				w += weights[v * per + j]
		result[v] = 1 if w > 0.5 else 0
	return result

## Нормалі тіла в позі спокою (як _rest_points, лише поворот).
static func _rest_normals(normals: PackedVector3Array, arrays: Array, skin: Skin, skeleton: Skeleton3D) -> PackedVector3Array:
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	if skin == null or bones.is_empty() or normals.is_empty():
		return normals
	var out := PackedVector3Array()
	out.resize(normals.size())
	var per := bones.size() / maxi(normals.size(), 1)
	var bases: Array[Basis] = []
	for bind in skin.get_bind_count():
		var bone := skin.get_bind_bone(bind)
		if bone < 0:
			bone = skeleton.find_bone(skin.get_bind_name(bind))
		bases.append((skeleton.get_bone_global_rest(maxi(bone, 0)) * skin.get_bind_pose(bind)).basis)
	for v in normals.size():
		var n := Vector3.ZERO
		for k in per:
			var w := weights[v * per + k]
			if w > 0.0:
				n += (bases[bones[v * per + k]] * normals[v]) * w
		out[v] = n.normalized() if n.length() > 0.0001 else normals[v]
	return out

static func _rest_points(arrays: Array, skin: Skin, skeleton: Skeleton3D) -> PackedVector3Array:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	if skin == null or bones.is_empty():
		return vertices
	var out := PackedVector3Array()
	out.resize(vertices.size())
	var per := bones.size() / maxi(vertices.size(), 1)
	var matrices: Array[Transform3D] = []
	for bind in skin.get_bind_count():
		var bone := skin.get_bind_bone(bind)
		if bone < 0:
			bone = skeleton.find_bone(skin.get_bind_name(bind))
		matrices.append(skeleton.get_bone_global_rest(maxi(bone, 0)) * skin.get_bind_pose(bind))
	for v in vertices.size():
		var p := Vector3.ZERO
		var total := 0.0
		for k in per:
			var w := weights[v * per + k]
			if w <= 0.0:
				continue
			p += (matrices[bones[v * per + k]] * vertices[v]) * w
			total += w
		out[v] = p / total if total > 0.0 else vertices[v]
	return out

static func _closest_on_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return a
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return a + ab * (d1 / (d1 - d3))
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var denom := 1.0 / (va + vb + vc)
	return a + ab * (vb * denom) + ac * (vc * denom)
