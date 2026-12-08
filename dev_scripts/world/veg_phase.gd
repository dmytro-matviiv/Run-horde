extends RefCounted

## ФАЗА РОСЛИННОСТІ. Бере розстановку з veg.json (її пише gen_veg.py), для кожного шматка збирає
## MultiMeshInstance3D на кожен вид і рівень спрощення (відстань видимості — з опису виду) та точні
## колайдери стовбурів і каменів. Меші видів — спільні (res://assets/world/veg/*.res), шматок лише
## посилається на них, тому сцена шматка майже не важить.
##
## Екземпляри кожного виду в шматку перемішано: на слабких телефонах гра показує лише початок списку
## (MultiMesh.visible_instance_count) — див. вузли з метою "density_scaled".

const BakeLib = preload("res://dev_scripts/world/bake_lib.gd")
const VegLib = preload("res://dev_scripts/world/veg_lib.gd")
const BatchScript = preload("res://scripts/world/veg_batch.gd")
const SRC := "D:/RuneHorde_work/world_gen/veg.json"
## Шар колізії рослинності: гравець і вороги його враховують, камера й снаряди — ні (бітова маска 8).
const VEG_LAYER := 8

var host
var town
var lib
var data: Dictionary = {}
var skipped := 0
var shape_count := 0
var node_count := 0
var instance_count := 0
var tris_full := 0

func _init(builder, town_phase) -> void:
	host = builder
	town = town_phase
	lib = VegLib.new(town_phase.bake if town_phase != null else BakeLib.new())

func run() -> void:
	var t0 := Time.get_ticks_msec()
	data = JSON.parse_string(FileAccess.get_file_as_string(SRC))
	var species: Dictionary = data.species
	var entries := {}
	for id: String in data.inst:
		if (data.inst[id] as Array).is_empty():
			continue
		var entry: Dictionary = lib.build(id, species[id])
		entries[id] = entry
		print("VEG вид %-8s трикутників за рівнями %s, радіус %.2f, висота %.1f" % [id, entry.tris, entry.radius, entry.height])
	var per_cell := {}
	for id: String in data.inst:
		var def: Dictionary = species[id]
		var base_margin := _margin(def)
		for row: Array in data.inst[id]:
			var margin := base_margin
			if String(def.kind) == "rock":
				margin = maxf(margin, float(entries[id].radius) * float(row[3]) * 0.6 + 0.3)
			if town != null and town.is_occupied(float(row[0]), float(row[1]), margin):
				skipped += 1
				continue
			var cell: Vector2i = host.cell_of_xz(float(row[0]), float(row[1]))
			if not per_cell.has(cell):
				per_cell[cell] = {}
			if not per_cell[cell].has(id):
				per_cell[cell][id] = []
			per_cell[cell][id].append(row)
	for cell: Vector2i in per_cell:
		_build_cell(cell, per_cell[cell], species, entries)
	print("VEG: екземплярів %d (відкинуто містом %d), вузлів %d, колайдерів %d, за %d мс" % [instance_count, skipped, node_count, shape_count, Time.get_ticks_msec() - t0])

func _margin(def: Dictionary) -> float:
	match String(def.kind):
		"tree":
			return 1.4
		"rock":
			return 1.1
		"bush":
			return 0.9
		"crop":
			return 0.3
	return 0.5

func _slope(x: float, z: float) -> float:
	var dx: float = host.surface_y(x + 1.0, z) - host.surface_y(x - 1.0, z)
	var dz: float = host.surface_y(x, z + 1.0) - host.surface_y(x, z - 1.0)
	return Vector2(dx, dz).length() * 0.5

func _build_cell(cell: Vector2i, groups: Dictionary, species: Dictionary, entries: Dictionary) -> void:
	var origin := Vector3(-256 + cell.x * 32, 0.0, -256 + cell.y * 32)
	var body := StaticBody3D.new()
	body.name = "VegBodies"
	body.collision_layer = VEG_LAYER
	body.collision_mask = 0
	var shape_cache := {}
	var ids: Array = groups.keys()
	ids.sort()
	for id: String in ids:
		var def: Dictionary = species[id]
		var entry: Dictionary = entries[id]
		var rows: Array = groups[id]
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%s|%s" % [cell, id])
		for i in range(rows.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp: Array = rows[i]
			rows[i] = rows[j]
			rows[j] = tmp
		var xforms: Array = []
		for row: Array in rows:
			var x := float(row[0])
			var z := float(row[1])
			var s := float(row[3])
			var y: float = host.surface_y(x, z)
			var slope := _slope(x, z)
			var sink := float(def.sink) * s
			match String(def.kind):
				"rock":
					sink += slope * 0.9 * s
				"tree":
					sink += slope * 0.3 * float(entry.radius) * s
			var basis := Basis(Vector3.UP, float(row[2])) * Basis(Vector3.RIGHT, deg_to_rad(float(row[4]))) * Basis(Vector3.BACK, deg_to_rad(float(row[5])))
			basis = basis * s
			var xf := Transform3D(basis, Vector3(x - origin.x, y - sink, z - origin.z))
			xforms.append(xf)
			_collider(body, shape_cache, def, entry, xf, s)
		# Без відеодрайвера MultiMesh не тримає даних — зберігаємо «сирий» буфер (12 чисел на екземпляр) у VegBatch.
		var buffer := PackedFloat32Array()
		buffer.resize(xforms.size() * 12)
		for k in xforms.size():
			var t: Transform3D = xforms[k]
			var o := k * 12
			buffer[o] = t.basis.x.x
			buffer[o + 1] = t.basis.y.x
			buffer[o + 2] = t.basis.z.x
			buffer[o + 3] = t.origin.x
			buffer[o + 4] = t.basis.x.y
			buffer[o + 5] = t.basis.y.y
			buffer[o + 6] = t.basis.z.y
			buffer[o + 7] = t.origin.y
			buffer[o + 8] = t.basis.x.z
			buffer[o + 9] = t.basis.y.z
			buffer[o + 10] = t.basis.z.z
			buffer[o + 11] = t.origin.z
		for lod_index in (def.lods as Array).size():
			var lod: Dictionary = def.lods[lod_index]
			var node := MultiMeshInstance3D.new()
			node.set_script(BatchScript)
			node.set("mesh", entry.lods[lod_index])
			node.set("transforms", buffer)
			node.name = "V_%s_%d" % [id, lod_index]
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(def.shadow) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_begin = float((def.lods[lod_index - 1] as Dictionary).end) if lod_index > 0 else 0.0
			node.visibility_range_end = float(lod.end)
			node.visibility_range_begin_margin = 3.0 if lod_index > 0 else 0.0
			node.visibility_range_end_margin = 4.0
			node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			if bool(def.get("density_scaled", false)):
				node.set("scaled_by_quality", true)
			node.set_meta(&"veg", id)
			host.add_extra(cell, node)
			node_count += 1
		instance_count += xforms.size()
		tris_full += int((entry.tris as Array)[0]) * xforms.size()
	if body.get_child_count() > 0:
		host.add_extra(cell, body)
	else:
		body.free()

func _collider(body: StaticBody3D, cache: Dictionary, def: Dictionary, entry: Dictionary, xf: Transform3D, s: float) -> void:
	var collide: Dictionary = def.collide
	var kind := String(collide.type)
	if kind == "cyl":
		var radius := snappedf(maxf(float(entry.radius) * float(collide.k) * s, 0.22), 0.05)
		var height := snappedf(minf(float(entry.height) * s, 4.0), 0.5)
		var key := "%.2f|%.1f" % [radius, height]
		if not cache.has(key):
			var shape := CylinderShape3D.new()
			shape.radius = radius
			shape.height = height
			cache[key] = shape
		var cs := CollisionShape3D.new()
		cs.shape = cache[key]
		cs.position = xf.origin + Vector3(0.0, height * 0.5, 0.0)
		cs.name = "T%d" % body.get_child_count()
		body.add_child(cs)
		shape_count += 1
	elif kind == "hull":
		var hull: PackedVector3Array = entry.hull
		if hull.size() < 4:
			return
		var shape := ConvexPolygonShape3D.new()
		shape.points = xf * hull
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.name = "R%d" % body.get_child_count()
		body.add_child(cs)
		shape_count += 1
