extends RefCounted

## ПРОЦЕДУРНА ГЕОМЕТРІЯ СВІТУ: мури, сходи, колони, чаші фонтана, стовпи.
## Кладеться в ті самі зони шматків, що й запечені моделі (BakeLib), тож у шматку
## лишається по одному мешу на матеріал. Тут же збираються прості форми зіткнень:
## кожна точно повторює видиму форму (жодних «невидимих стін»).
##
## Матеріали беруть координати текстури зі СВІТУ (як трипланарні): камінь на
## нахиленій грані мура й на вертикальній виглядає однаково, шви не рвуться.

const CHUNK := 32
const HALF := 256
const CELLS := 16
const MAT_DIR := "res://assets/world/mats/"

var bake                                   # BakeLib
var shapes := {}                           # Vector2i -> Array [Shape3D, Transform3D у координатах шматка]
var triangles := 0
var _mats := {}

static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(clampi(floori((p.x + HALF) / CHUNK), 0, CELLS - 1), clampi(floori((p.z + HALF) / CHUNK), 0, CELLS - 1))

static func origin_of(cell: Vector2i) -> Vector3:
	return Vector3(-HALF + cell.x * CHUNK, 0.0, -HALF + cell.y * CHUNK)

func _init(bake_lib) -> void:
	bake = bake_lib
	DirAccess.make_dir_recursive_absolute(MAT_DIR)

# ------------------------------------------------------------------ матеріали

## id — ім'я файлу матеріалу; tile — скільки метрів світу вкриває одне повторення текстури.
func material(id: String, texture: String, tint: Color, tile: Vector2 = Vector2(2.5, 2.0), glow: float = 0.0, fade: bool = false) -> Dictionary:
	if _mats.has(id):
		return _mats[id]
	var m := StandardMaterial3D.new()
	if texture != "":
		m.albedo_texture = load(texture)
	m.albedo_color = tint
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.roughness = 0.95
	m.metallic_specular = 0.2
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = tint
		m.emission_energy_multiplier = glow
	if fade:
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
		m.distance_fade_min_distance = 5.0
		m.distance_fade_max_distance = 8.5
	var path := MAT_DIR + "geo_%s.tres" % id
	ResourceSaver.save(m, path)
	_mats[id] = {"mat": load(path), "tile": tile}
	return _mats[id]

func _bucket(cell: Vector2i, mat: Dictionary) -> Dictionary:
	var m: Material = mat.mat
	var key: String = m.resource_path
	if not bake.zones.has(cell):
		bake.zones[cell] = {}
	if not bake.zones[cell].has(key):
		bake.zones[cell][key] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(),
			"idx": PackedInt32Array(), "material": m}
	return bake.zones[cell][key]

func _uv(p: Vector3, n: Vector3, tile: Vector2) -> Vector2:
	var an := n.abs()
	if an.y >= an.x and an.y >= an.z:
		return Vector2(p.x / tile.x, p.z / tile.y)
	if an.x >= an.z:
		return Vector2(p.z / tile.x, -p.y / tile.y)
	return Vector2(p.x / tile.x, -p.y / tile.y)

# ------------------------------------------------------------------ примітиви

## Чотирикутник; inside — точка всередині тіла (нормаль дивиться від неї, обхід — за годинниковою стрілкою зовні).
func quad(mat: Dictionary, a: Vector3, b: Vector3, c: Vector3, d: Vector3, inside: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-10:
		n = (d - a).cross(c - a)
		if n.length_squared() < 1e-10:
			return
	var center := (a + b + c + d) * 0.25
	if n.dot(center - inside) < 0.0:
		var t := b
		b = d
		d = t
		n = -n
	n = n.normalized()
	var cell := cell_of(center)
	var bucket := _bucket(cell, mat)
	var origin := origin_of(cell)
	var tile: Vector2 = mat.tile
	var base: int = (bucket.v as PackedVector3Array).size()
	for p: Vector3 in [a, b, c, d]:
		bucket.v.append(p - origin)
		bucket.n.append(n)
		bucket.uv.append(_uv(p, n, tile))
	for k in [0, 1, 2, 0, 2, 3]:
		bucket.idx.append(base + k)
	triangles += 2

## Трикутник (з тим самим правилом нормалі).
func tri(mat: Dictionary, a: Vector3, b: Vector3, c: Vector3, inside: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-10:
		return
	var center := (a + b + c) / 3.0
	if n.dot(center - inside) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	n = n.normalized()
	var cell := cell_of(center)
	var bucket := _bucket(cell, mat)
	var origin := origin_of(cell)
	var base: int = (bucket.v as PackedVector3Array).size()
	for p: Vector3 in [a, b, c]:
		bucket.v.append(p - origin)
		bucket.n.append(n)
		bucket.uv.append(_uv(p, n, mat.tile))
	for k in [0, 1, 2]:
		bucket.idx.append(base + k)
	triangles += 1

## Прямокутний брус із поворотом навколо осі Y. center — середина, size — розміри (x, y, z у локальних осях).
func box(mat: Dictionary, center: Vector3, size: Vector3, yaw: float = 0.0, with_bottom: bool = false) -> void:
	box_basis(mat, center, size, Basis(Vector3.UP, yaw), with_bottom)

## Брус із довільним поворотом (базис ортонормований, правий).
func box_basis(mat: Dictionary, center: Vector3, size: Vector3, basis: Basis, with_bottom: bool = false) -> void:
	var h := size * 0.5
	var c: Array = []
	for sy in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			for sx in [-1.0, 1.0]:
				c.append(center + basis * Vector3(sx * h.x, sy * h.y, sz * h.z))
	# індекс = sx(0/1) + 2*sz + 4*sy
	quad(mat, c[4], c[5], c[7], c[6], center)       # верх
	quad(mat, c[0], c[1], c[5], c[4], center)       # -z
	quad(mat, c[2], c[3], c[7], c[6], center)       # +z
	quad(mat, c[0], c[2], c[6], c[4], center)       # -x
	quad(mat, c[1], c[3], c[7], c[5], center)       # +x
	if with_bottom:
		quad(mat, c[0], c[1], c[3], c[2], center)

## Арка з клинів у площині XY (вісь уздовж Z): центр дуги, внутрішній і зовнішній радіуси, глибина.
func arch(mat: Dictionary, center: Vector3, r_in: float, r_out: float, depth: float, count: int = 11) -> void:
	var r_mid := (r_in + r_out) * 0.5
	for k in count:
		var a := PI * (k + 0.5) / float(count)
		var radial := Vector3(cos(a), sin(a), 0.0)
		var tangent := Vector3(-sin(a), cos(a), 0.0)
		var basis := Basis(tangent, radial, Vector3(0, 0, -1))
		var wdt := PI * r_mid / float(count) * 1.04
		var big := 1.18 if k == count / 2 else 1.0
		box_basis(mat, center + radial * r_mid, Vector3(wdt, (r_out - r_in) * big, depth), basis)

## Призма вздовж похилої лінії p0 → p1 (щока сходів): півширина hw, верх на top над лінією, низ на depth під нею.
func ramp_prism(mat: Dictionary, p0: Vector3, p1: Vector3, hw: float, top: float, depth: float) -> Array:
	var along := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z).normalized()
	var lat := Vector3(-along.z, 0.0, along.x)
	var t0m: Vector3 = p0 + lat * -hw + Vector3.UP * top
	var t0p: Vector3 = p0 + lat * hw + Vector3.UP * top
	var t1p: Vector3 = p1 + lat * hw + Vector3.UP * top
	var t1m: Vector3 = p1 + lat * -hw + Vector3.UP * top
	var b0m: Vector3 = p0 + lat * -hw - Vector3.UP * depth
	var b0p: Vector3 = p0 + lat * hw - Vector3.UP * depth
	var b1p: Vector3 = p1 + lat * hw - Vector3.UP * depth
	var b1m: Vector3 = p1 + lat * -hw - Vector3.UP * depth
	var center := (t0m + t0p + t1p + t1m + b0m + b0p + b1p + b1m) * 0.125
	quad(mat, t0m, t0p, t1p, t1m, center)
	quad(mat, t0p, t1p, b1p, b0p, center)
	quad(mat, t0m, t1m, b1m, b0m, center)
	quad(mat, t0m, t0p, b0p, b0m, center)
	quad(mat, t1m, t1p, b1p, b1m, center)
	return [t0m, t0p, t1p, t1m, b0m, b0p, b1p, b1m]

## Зрізаний конус/циліндр на вертикальній осі; низ у center.y. smooth — м'які нормалі по колу.
func cylinder(mat: Dictionary, center: Vector3, r_bottom: float, r_top: float, height: float, sides: int = 12,
		yaw: float = 0.0, caps: bool = true, inward: bool = false) -> void:
	var tile: Vector2 = mat.tile
	var rings: Array = []
	for k in sides + 1:
		var a := yaw + TAU * k / float(sides)
		rings.append(Vector2(sin(a), cos(a)))
	var cell := cell_of(center + Vector3(0, height * 0.5, 0))
	var bucket := _bucket(cell, mat)
	var origin := origin_of(cell)
	var slope := (r_bottom - r_top) / maxf(height, 0.001)
	var circumference := TAU * maxf(r_bottom, r_top)
	var base: int = (bucket.v as PackedVector3Array).size()
	for k in sides + 1:
		var dir: Vector2 = rings[k]
		var normal := Vector3(dir.x, slope, dir.y).normalized()
		if inward:
			normal = -normal
		var u := float(k) / float(sides) * circumference / tile.x
		var pb := center + Vector3(dir.x * r_bottom, 0.0, dir.y * r_bottom)
		var pt := center + Vector3(dir.x * r_top, height, dir.y * r_top)
		bucket.v.append(pb - origin)
		bucket.n.append(normal)
		bucket.uv.append(Vector2(u, height / tile.y))
		bucket.v.append(pt - origin)
		bucket.n.append(normal)
		bucket.uv.append(Vector2(u, 0.0))
	for k in sides:
		var i := base + k * 2
		# (низ k, верх k, низ k+1) і (верх k, верх k+1, низ k+1): за годинниковою стрілкою зовні
		for t in ([0, 2, 1, 1, 2, 3] if inward else [0, 1, 2, 1, 3, 2]):
			bucket.idx.append(i + t)
		triangles += 2
	if caps and r_top > 0.01 and not inward:
		_disc(mat, center + Vector3(0, height, 0), r_top, sides, yaw, true)

func _disc(mat: Dictionary, center: Vector3, radius: float, sides: int, yaw: float, up: bool) -> void:
	var cell := cell_of(center)
	var bucket := _bucket(cell, mat)
	var origin := origin_of(cell)
	var normal := Vector3.UP if up else Vector3.DOWN
	var base: int = (bucket.v as PackedVector3Array).size()
	bucket.v.append(center - origin)
	bucket.n.append(normal)
	bucket.uv.append(_uv(center, normal, mat.tile))
	for k in sides + 1:
		var a := yaw + TAU * k / float(sides)
		var p := center + Vector3(sin(a) * radius, 0.0, cos(a) * radius)
		bucket.v.append(p - origin)
		bucket.n.append(normal)
		bucket.uv.append(_uv(p, normal, mat.tile))
	for k in sides:
		# за годинниковою стрілкою зверху: центр, наступна, поточна (кут росте проти осі: перевірено на нормалі)
		bucket.idx.append(base)
		bucket.idx.append(base + 2 + k if up else base + 1 + k)
		bucket.idx.append(base + 1 + k if up else base + 2 + k)
		triangles += 1

# ------------------------------------------------------------------ зіткнення

func add_shape(shape: Shape3D, world_center: Vector3, yaw: float = 0.0) -> void:
	var cell := cell_of(world_center)
	if not shapes.has(cell):
		shapes[cell] = []
	shapes[cell].append([shape, Transform3D(Basis(Vector3.UP, yaw), world_center - origin_of(cell))])

func add_box_shape(world_center: Vector3, size: Vector3, yaw: float = 0.0) -> void:
	var s := BoxShape3D.new()
	s.size = size
	add_shape(s, world_center, yaw)

func add_cylinder_shape(world_bottom_center: Vector3, radius: float, height: float) -> void:
	var s := CylinderShape3D.new()
	s.radius = radius
	s.height = height
	add_shape(s, world_bottom_center + Vector3(0, height * 0.5, 0))

func add_convex_shape(world_points: Array) -> void:
	var center := Vector3.ZERO
	for p: Vector3 in world_points:
		center += p
	center /= float(world_points.size())
	var local := PackedVector3Array()
	for p: Vector3 in world_points:
		local.append(p - center)
	var s := ConvexPolygonShape3D.new()
	s.points = local
	add_shape(s, center)

## Плоский диск, що дивиться вгору (бруківка, дно чаші).
func disc_up(mat: Dictionary, center: Vector3, radius: float, sides: int = 16, yaw: float = 0.0) -> void:
	_disc(mat, center, radius, sides, yaw, true)

## Плоске кільце (облямівка чаші), що дивиться вгору.
func ring_up(mat: Dictionary, center: Vector3, r_in: float, r_out: float, sides: int = 16, yaw: float = 0.0) -> void:
	for k in sides:
		var a0 := yaw + TAU * k / float(sides)
		var a1 := yaw + TAU * (k + 1) / float(sides)
		var p0 := center + Vector3(sin(a0) * r_in, 0.0, cos(a0) * r_in)
		var p1 := center + Vector3(sin(a1) * r_in, 0.0, cos(a1) * r_in)
		var p2 := center + Vector3(sin(a1) * r_out, 0.0, cos(a1) * r_out)
		var p3 := center + Vector3(sin(a0) * r_out, 0.0, cos(a0) * r_out)
		quad(mat, p0, p1, p2, p3, center - Vector3.UP)
