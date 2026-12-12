extends RefCounted
## ДРІБНІ РЕЧІ ЖИТЕЛІВ (капелюхи, вінок, хустка, фартух, щит, алебарда…) —
## геометрія кодом. Кожна річ — масиви з UV у палітру (4×4 кольорові
## плитки) та назвою кістки, за яку вона тримається. Збирач (npc_builder)
## зшиває їх у той самий меш і атлас, тож зайвих викликів малювання немає.

## Номери плиток палітри.
const STRAW := 0
const RED := 1
const WOOD := 2
const STEEL := 3
const LEATHER := 4
const TAN := 5
const GOLD := 6
const WHITE := 7
const BLACK := 8
const LEAF := 9
const FUR := 10
const BLUE := 11
const YELLOW := 12
const SKY := 13
const GLOW := 14
const PURPLE := 15

const BASE := [Color(0.86, 0.68, 0.34), Color(0.72, 0.13, 0.1), Color(0.45, 0.27, 0.13), Color(0.62, 0.66, 0.72),
	Color(0.3, 0.17, 0.09), Color(0.55, 0.37, 0.2), Color(0.95, 0.72, 0.25), Color(0.92, 0.9, 0.84),
	Color(0.19, 0.16, 0.21), Color(0.24, 0.45, 0.16), Color(0.24, 0.17, 0.12), Color(0.16, 0.3, 0.62),
	Color(0.98, 0.82, 0.18), Color(0.3, 0.55, 0.9), Color(1.0, 0.85, 0.45), Color(0.36, 0.16, 0.45)]

## Картинка палітри 256×256: кожна плитка зі своєю фактурою.
static func palette() -> Image:
	var image := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.12
	for index in 16:
		var origin := Vector2i((index % 4) * 64, (index / 4) * 64)
		var base: Color = BASE[index]
		for y in 64:
			for x in 64:
				var shade := 1.0 + noise.get_noise_2d(x + index * 70.0, y) * 0.12
				match index:
					STRAW:
						shade *= 1.0 + (0.16 if (x / 3 + y / 3) % 2 == 0 else -0.12)
					WOOD:
						shade *= 1.0 + noise.get_noise_2d(x * 4.0, y * 0.3) * 0.45
					STEEL, GOLD:
						# Блик посередині: метал без карти блиску не сяє сам.
						shade *= 1.15 - absf(float(x) - 22.0) / 70.0
					FUR:
						shade *= 1.0 + noise.get_noise_2d(x * 5.0, y * 5.0) * 0.7
					LEATHER, TAN:
						shade *= 1.0 + noise.get_noise_2d(x * 3.0, y * 3.0) * 0.18
					RED, WHITE, PURPLE, BLUE, BLACK:
						shade *= 1.0 + sin(x * 0.45) * 0.05 + noise.get_noise_2d(x * 0.5, y * 0.5) * 0.1
				var c := Color(clampf(base.r * shade, 0.0, 1.0), clampf(base.g * shade, 0.0, 1.0),
					clampf(base.b * shade, 0.0, 1.0), 1.0)
				image.set_pixel(origin.x + x, origin.y + y, c)
	return image

# --- заготовка ---

static func _part(bone: String) -> Dictionary:
	return {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "i": PackedInt32Array(), "bone": bone}

## u, v у межах плитки swatch (0..1) -> координати палітри.
static func _uv(swatch: int, u: float, v: float) -> Vector2:
	return Vector2(((swatch % 4) + 0.06 + 0.88 * clampf(u, 0.0, 1.0)) * 0.25,
		((swatch / 4) + 0.06 + 0.88 * clampf(v, 0.0, 1.0)) * 0.25)

static func _add(part: Dictionary, vertex: Vector3, normal: Vector3, uv: Vector2) -> int:
	part.v.append(vertex)
	part.n.append(normal.normalized() if normal.length() > 0.0001 else Vector3.UP)
	part.uv.append(uv)
	return part.v.size() - 1

## Обхід трикутників узгоджується з нормалями (у Godot лицевий бік — за
## годинниковою), інакше в Blender і на освітленні річ темна.
static func orient(part: Dictionary) -> Dictionary:
	var v: PackedVector3Array = part.v
	var n: PackedVector3Array = part.n
	var idx: PackedInt32Array = part.i
	for t in range(0, idx.size(), 3):
		var a := idx[t]
		var b := idx[t + 1]
		var c := idx[t + 2]
		if (v[b] - v[a]).cross(v[c] - v[a]).dot(n[a] + n[b] + n[c]) > 0.0:
			idx[t + 1] = c
			idx[t + 2] = b
	part.i = idx
	return part

static func _quad(part: Dictionary, a: int, b: int, c: int, d: int) -> void:
	part.i.append_array(PackedInt32Array([a, b, c, a, c, d]))

## Тіло обертання: profile — точки (радіус, висота) знизу вгору; еліпс sx×sz.
## sweep < TAU — незамкнене. flip — нормалі всередину (криси капелюхів).
static func lathe(part: Dictionary, centre: Vector3, profile: Array, sx: float, sz: float, swatch: int,
		segments: int = 20, basis: Basis = Basis.IDENTITY, flip: bool = false) -> void:
	var rows := profile.size()
	var first: int = part.v.size()
	for s in segments + 1:
		var angle := TAU * s / segments
		var dir := Vector2(sin(angle), cos(angle))
		for r in rows:
			var p: Vector2 = profile[r]
			var prev: Vector2 = profile[maxi(r - 1, 0)]
			var next: Vector2 = profile[mini(r + 1, rows - 1)]
			var t := next - prev
			var out := Vector2(t.y, -t.x).normalized()
			if flip:
				out = -out
			var local := Vector3(dir.x * p.x * sx, p.y, dir.y * p.x * sz)
			var normal := Vector3(dir.x * out.x / sx, out.y, dir.y * out.x / sz)
			_add(part, centre + basis * local, basis * normal, _uv(swatch, float(s * 3 % (segments + 1)) / segments, float(r) / maxf(rows - 1, 1.0)))
	for s in segments:
		for r in rows - 1:
			var a := first + s * rows + r
			var b := first + (s + 1) * rows + r
			_quad(part, a, b, b + 1, a + 1)

## Труба вздовж ламаної; radii — радіус у кожній точці (чи один на всі).
static func tube(part: Dictionary, path: Array, radii: Array, swatch: int, sides: int = 7) -> void:
	var first: int = part.v.size()
	var count := path.size()
	var side := Vector3.ZERO
	for k in count:
		var p: Vector3 = path[k]
		var dir: Vector3 = ((path[mini(k + 1, count - 1)] as Vector3) - (path[maxi(k - 1, 0)] as Vector3)).normalized()
		if side == Vector3.ZERO:
			side = dir.cross(Vector3.FORWARD if absf(dir.z) < 0.9 else Vector3.RIGHT).normalized()
		else:
			side = (side - dir * side.dot(dir)).normalized()
		var other := dir.cross(side).normalized()
		var radius := float(radii[mini(k, radii.size() - 1)])
		for s in sides + 1:
			var angle := TAU * s / sides
			var normal := side * cos(angle) + other * sin(angle)
			_add(part, p + normal * radius, normal, _uv(swatch, float(s) / sides, float(k) / maxf(count - 1, 1.0)))
	for k in count - 1:
		for s in sides:
			var a := first + k * (sides + 1) + s
			var b := a + sides + 1
			_quad(part, a, a + 1, b + 1, b)
	# Заглушки на кінцях.
	for end: int in [0, count - 1]:
		var centre: int = _add(part, path[end], ((path[end] as Vector3) - (path[1 if end == 0 else count - 2] as Vector3)), _uv(swatch, 0.5, 0.5))
		var ring := first + int(end) * (sides + 1)
		for s in sides:
			part.i.append_array(PackedInt32Array([centre, ring + s, ring + s + 1]))

## Пласка фігура з товщиною: outline у площині XY, товщина по Z, далі xf.
static func slab(part: Dictionary, outline: PackedVector2Array, depth: float, xf: Transform3D, swatch: int, side_swatch: int = -1) -> void:
	if side_swatch < 0:
		side_swatch = swatch
	var box := Rect2(outline[0], Vector2.ZERO)
	for p in outline:
		box = box.expand(p)
	var tris := Geometry2D.triangulate_polygon(outline)
	for face: float in [1.0, -1.0]:
		var first: int = part.v.size()
		for p in outline:
			_add(part, xf * Vector3(p.x, p.y, depth * 0.5 * face), xf.basis * Vector3(0, 0, face),
				_uv(swatch, (p.x - box.position.x) / maxf(box.size.x, 0.001), 1.0 - (p.y - box.position.y) / maxf(box.size.y, 0.001)))
		for t in range(0, tris.size(), 3):
			part.i.append_array(PackedInt32Array([first + tris[t], first + tris[t + 1], first + tris[t + 2]]))
	for k in outline.size():
		var a := outline[k]
		var b := outline[(k + 1) % outline.size()]
		var normal := Vector3(b.y - a.y, a.x - b.x, 0.0)
		var v0 := _add(part, xf * Vector3(a.x, a.y, depth * 0.5), xf.basis * normal, _uv(side_swatch, 0.0, 0.0))
		var v1 := _add(part, xf * Vector3(b.x, b.y, depth * 0.5), xf.basis * normal, _uv(side_swatch, 1.0, 0.0))
		var v2 := _add(part, xf * Vector3(b.x, b.y, -depth * 0.5), xf.basis * normal, _uv(side_swatch, 1.0, 1.0))
		var v3 := _add(part, xf * Vector3(a.x, a.y, -depth * 0.5), xf.basis * normal, _uv(side_swatch, 0.0, 1.0))
		_quad(part, v0, v1, v2, v3)

static func ball(part: Dictionary, centre: Vector3, radii: Vector3, swatch: int, rings: int = 6, segments: int = 8,
		basis: Basis = Basis.IDENTITY) -> void:
	var first: int = part.v.size()
	for r in rings + 1:
		var phi := PI * r / rings
		for s in segments + 1:
			var theta := TAU * s / segments
			var n := Vector3(sin(phi) * sin(theta), cos(phi), sin(phi) * cos(theta))
			_add(part, centre + basis * (n * radii), basis * (n / radii), _uv(swatch, float(s) / segments, float(r) / rings))
	for r in rings:
		for s in segments:
			var a := first + r * (segments + 1) + s
			var b := a + segments + 1
			_quad(part, a, a + 1, b + 1, b)

## Обідок: радіус радіальний rx×rz, товщина thick, у площині basis (XZ).
static func ring(part: Dictionary, centre: Vector3, rx: float, rz: float, thick: float, swatch: int,
		basis: Basis = Basis.IDENTITY, segments: int = 22, sides: int = 6) -> void:
	var path: Array = []
	for s in segments + 1:
		var a := TAU * s / segments
		path.append(centre + basis * Vector3(sin(a) * rx, 0.0, cos(a) * rz))
	tube(part, path, [thick], swatch, sides)

# --- головні убори. head: {"c": центр голови, "rx", "rz", "eye_y", "top", "front"} ---

static func straw_hat(head: Dictionary, band: int = RED) -> Dictionary:
	var part := _part("Head")
	var r: float = head.rx * 1.08
	var sz: float = head.rz / head.rx
	var y: float = head.eye_y + 0.05
	var c := Vector3(head.c.x, 0.0, head.c.z - 0.004)
	var tilt := Basis(Vector3.RIGHT, -0.07)
	var at := c + Vector3(0, y, 0)
	lathe(part, at, [Vector2(r, 0.0), Vector2(r * 0.97, 0.05), Vector2(r * 0.86, 0.092), Vector2(r * 0.55, 0.114), Vector2(0.0, 0.118)], 1.0, sz, STRAW, 22, tilt)
	lathe(part, at, [Vector2(r * 1.95, -0.012), Vector2(r * 1.5, 0.002), Vector2(r * 0.98, 0.006)], 1.0, sz, STRAW, 26, tilt)
	lathe(part, at, [Vector2(r * 1.03, 0.006), Vector2(r * 1.01, 0.034)], 1.0, sz, band, 22, tilt)
	return part

static func flat_cap(head: Dictionary, swatch: int = LEATHER) -> Dictionary:
	var part := _part("Head")
	var r: float = head.rx * 1.08
	var sz: float = head.rz / head.rx
	var at := Vector3(head.c.x, head.eye_y + 0.052, head.c.z)
	var tilt := Basis(Vector3.RIGHT, 0.12)
	lathe(part, at, [Vector2(r, 0.0), Vector2(r * 1.14, 0.028), Vector2(r * 0.98, 0.058), Vector2(r * 0.5, 0.072), Vector2(0.0, 0.074)], 1.0, sz * 1.06, swatch, 22, tilt)
	var visor := PackedVector2Array()
	for k in 9:
		var a := -1.1 + 2.2 * k / 8.0
		visor.append(Vector2(sin(a) * r * 1.02, cos(a) * r * sz * 1.02 + 0.042))
	visor.append(Vector2(r * 0.6, r * sz * 0.6))
	visor.append(Vector2(-r * 0.6, r * sz * 0.6))
	slab(part, visor, 0.008, Transform3D(tilt * Basis(Vector3.RIGHT, PI * 0.5), at + Vector3(0, 0.004, 0)), swatch)
	return part

static func miller_cap(head: Dictionary) -> Dictionary:
	var part := _part("Head")
	var r: float = head.rx * 1.06
	var sz: float = head.rz / head.rx
	var at := Vector3(head.c.x, head.eye_y + 0.055, head.c.z - 0.006)
	var tilt := Basis(Vector3.RIGHT, -0.16) * Basis(Vector3.FORWARD, 0.14)
	lathe(part, at, [Vector2(r * 1.02, 0.0), Vector2(r * 1.02, 0.024)], 1.0, sz, TAN, 22, tilt)
	lathe(part, at, [Vector2(r * 1.0, 0.022), Vector2(r * 1.28, 0.055), Vector2(r * 1.22, 0.095), Vector2(r * 0.75, 0.128), Vector2(0.0, 0.134)], 1.0, sz, WHITE, 24, tilt)
	return part

## Папаха: хутряний околиш і сукняний верх; feather — перо спереду.
static func fur_hat(head: Dictionary, top: int = RED, feather: int = -1) -> Dictionary:
	var part := _part("Head")
	var r: float = head.rx * 1.1
	var sz: float = head.rz / head.rx
	var at := Vector3(head.c.x, head.eye_y + 0.048, head.c.z - 0.004)
	var tilt := Basis(Vector3.RIGHT, -0.08)
	lathe(part, at, [Vector2(r * 0.99, -0.004), Vector2(r * 1.12, 0.022), Vector2(r * 1.15, 0.07), Vector2(r * 1.07, 0.098)], 1.0, sz, FUR, 24, tilt)
	lathe(part, at, [Vector2(r * 1.06, 0.094), Vector2(r * 0.86, 0.126), Vector2(r * 0.45, 0.14), Vector2(0.0, 0.143)], 1.0, sz, top, 20, tilt)
	if feather >= 0:
		var base := at + tilt * Vector3(r * 0.45, 0.045, r * sz * 1.08)
		ball(part, base, Vector3(0.016, 0.016, 0.01), GOLD)
		_feather(part, base, Vector3(0.18, 1.0, -0.14).normalized(), 0.17, feather)
	return part

static func _feather(part: Dictionary, base: Vector3, dir: Vector3, length: float, swatch: int) -> void:
	var side := dir.cross(Vector3.FORWARD).normalized()
	var face := side.cross(dir).normalized()
	var outline := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.014, length * 0.3), Vector2(0.026, length * 0.62),
		Vector2(0.018, length * 0.9), Vector2(-0.004, length), Vector2(-0.018, length * 0.72), Vector2(-0.012, length * 0.34)])
	slab(part, outline, 0.004, Transform3D(Basis(side, dir, face), base), swatch)

## Козацька шапка зі шликом, що звисає набік.
static func cossack_hat(head: Dictionary) -> Dictionary:
	var part := _part("Head")
	var r: float = head.rx * 1.1
	var sz: float = head.rz / head.rx
	var at := Vector3(head.c.x, head.eye_y + 0.05, head.c.z - 0.004)
	lathe(part, at, [Vector2(r * 0.99, -0.004), Vector2(r * 1.12, 0.018), Vector2(r * 1.13, 0.055), Vector2(r * 1.03, 0.072)], 1.0, sz, FUR, 24)
	lathe(part, at, [Vector2(r * 1.02, 0.068), Vector2(r * 0.9, 0.118), Vector2(r * 0.4, 0.138), Vector2(0.0, 0.14)], 1.0, sz, RED, 20)
	var tail: Array = [at + Vector3(0, 0.125, -0.01), at + Vector3(-r * 0.75, 0.15, -0.03), at + Vector3(-r * 1.38, 0.09, -0.04),
		at + Vector3(-r * 1.55, -0.02, -0.04), at + Vector3(-r * 1.58, -0.1, -0.035)]
	tube(part, tail, [0.042, 0.038, 0.029, 0.018, 0.008], RED, 8)
	ball(part, tail[4] - Vector3(0, 0.018, 0), Vector3(0.016, 0.022, 0.016), GOLD)
	lathe(part, at, [Vector2(r * 1.155, 0.03), Vector2(r * 1.155, 0.045)], 1.0, sz, GOLD, 24)
	return part

static func witch_hat(head: Dictionary) -> Dictionary:
	var part := _part("Head")
	var r: float = head.rx * 1.1
	var sz: float = head.rz / head.rx
	var at := Vector3(head.c.x, head.eye_y + 0.055, head.c.z - 0.012)
	var tilt := Basis(Vector3.RIGHT, -0.14) * Basis(Vector3.FORWARD, -0.08)
	lathe(part, at, [Vector2(r * 2.2, -0.028), Vector2(r * 1.7, 0.0), Vector2(r * 0.98, 0.008)], 1.0, sz, BLACK, 28, tilt)
	var cone: Array = []
	var radii: Array = []
	for point: Array in [[Vector3(0, 0.0, 0), r * 1.02], [Vector3(0, 0.07, -0.004), r * 0.82], [Vector3(0, 0.16, -0.014), r * 0.55],
			[Vector3(0.008, 0.25, -0.038), r * 0.32], [Vector3(0.03, 0.31, -0.085), r * 0.17], [Vector3(0.055, 0.31, -0.14), r * 0.05]]:
		cone.append(at + tilt * (point[0] as Vector3))
		radii.append(point[1])
	tube(part, cone, radii, BLACK, 14)
	lathe(part, at, [Vector2(r * 1.05, 0.008), Vector2(r * 0.93, 0.05)], 1.0, sz, PURPLE, 22, tilt)
	slab(part, PackedVector2Array([Vector2(-0.022, -0.018), Vector2(0.022, -0.018), Vector2(0.022, 0.018), Vector2(-0.022, 0.018)]),
		0.008, Transform3D(tilt, at + tilt * Vector3(0, 0.029, r * sz * 1.0)), GOLD)
	return part

## Хустка, зав'язана ззаду: край відсунутий з чола (видно чубчик), тканина
## зібрана у складки біля вузла, на спину лягає кутик.
static func headscarf(head: Dictionary, swatch: int = RED, dots: int = WHITE) -> Dictionary:
	var part := _part("Head")
	var centre := Vector3(head.c.x, head.eye_y + 0.012, head.c.z - 0.008)
	var radii := Vector3(head.rx * 1.11, head.top - head.eye_y + 0.012, head.rz * 1.13)
	var rings := 14
	var segments := 36
	var knot_axis := Vector3(0.0, -0.45, -0.89).normalized()
	var e1 := Vector3.RIGHT
	var e2 := knot_axis.cross(e1).normalized()
	var grid: Array = []
	for r in rings + 1:
		var row := PackedVector3Array()
		var phi := 2.3 * r / rings
		for s in segments + 1:
			var theta := TAU * s / segments
			var n := Vector3(sin(phi) * sin(theta), cos(phi), sin(phi) * cos(theta))
			# Спереду край над чубчиком (хвилею), з боків і ззаду спадає на вуха.
			var front := clampf((n.z - 0.05) / 0.62, 0.0, 1.0)
			var lowest := lerpf(-0.7, 0.7 - absf(n.x) * 0.14 + 0.03 * sin(theta * 3.0 + 0.6), front)
			if n.y < lowest:
				n = Vector3(n.x, lowest, n.z).normalized()
			# Складки сходяться до вузла; чим далі, тим слабші.
			var away := n.angle_to(knot_axis)
			var around := atan2(n.dot(e2), n.dot(e1))
			var fold := sin(around * 13.0) * 0.06 * exp(-pow((away - 0.55) / 0.75, 2.0)) + sin(around * 5.0 + away * 4.0) * 0.012
			var flare := 1.0 + maxf(-n.y, 0.0) * 0.12 + fold
			row.append(centre + n * radii * Vector3(flare, 1.0 + fold * 0.6, flare))
		grid.append(row)
	# Нормалі — за самою поверхнею, інакше складок не видно.
	var first: int = part.v.size()
	var hem: Array = []
	for r in rings + 1:
		for s in segments + 1:
			var p: Vector3 = grid[r][s]
			var up: Vector3 = grid[maxi(r - 1, 0)][s]
			var down: Vector3 = grid[mini(r + 1, rings)][s]
			var left: Vector3 = grid[r][(s - 1 + segments) % segments]
			var right: Vector3 = grid[r][(s + 1) % segments]
			var n := (right - left).cross(up - down).normalized()
			var out := ((p - centre) / (radii * radii)).normalized()
			if r == 0 or n.length_squared() < 0.5:
				n = out
			elif n.dot(out) < 0.0:
				n = -n
			_add(part, p, n.slerp(out, 0.25), _uv(swatch, float(s) / segments, float(r) / rings))
			if r == rings:
				hem.append(centre + (p - centre) * 1.008)
	for r in rings:
		for s in segments:
			var a := first + r * (segments + 1) + s
			var b := a + segments + 1
			_quad(part, a, a + 1, b + 1, b)
	tube(part, hem, [0.0042], swatch, 4)
	# Кутик на спину: трикутник зі складками від вузла донизу.
	var knot := centre + Vector3(0, -radii.y * 0.48, -radii.z * 1.02)
	var rows := 7
	var columns := 8
	var start: int = part.v.size()
	for r in rows + 1:
		var t := float(r) / rows
		var width := radii.x * 0.98 * (1.0 - t) + 0.004
		var y := knot.y + 0.02 - 0.2 * t
		var z := knot.z - 0.006 - 0.036 * sin(t * PI * 0.8)
		for c in columns + 1:
			var u := float(c) / columns * 2.0 - 1.0
			var wave := sin(u * 8.0) * 0.009 * (1.0 - t * 0.6)
			var p := Vector3(centre.x + u * width, y - 0.012 * u * u, z + 0.03 * u * u + wave)
			_add(part, p, Vector3(u * 0.4 - cos(u * 8.0) * 0.5 * (1.0 - t), 0.15, -1.0).normalized(), _uv(swatch, float(c) / columns, t))
	for r in rows:
		for c in columns:
			var a := start + r * (columns + 1) + c
			var b := a + columns + 1
			_quad(part, a, a + 1, b + 1, b)
	ball(part, knot, Vector3(0.032, 0.025, 0.024), swatch)
	for side: float in [-1.0, 1.0]:
		slab(part, PackedVector2Array([Vector2(-0.012, 0.0), Vector2(0.012, 0.0), Vector2(0.03 * side + 0.01, -0.09), Vector2(0.024 * side - 0.014, -0.075)]),
			0.007, Transform3D(Basis(Vector3.RIGHT, 0.3), knot + Vector3(0.012 * side, -0.004, -0.02)), swatch)
	# Горошок — пласкі кружальця по тканині.
	for row in 3:
		for k in 6 + row * 4:
			var theta := TAU * k / (6 + row * 4) + 0.35 * row
			var phi := 0.34 + 0.44 * row
			var n := Vector3(sin(phi) * sin(theta), cos(phi), sin(phi) * cos(theta))
			if n.z > 0.1 and n.y < 0.8:
				continue
			var away := n.angle_to(knot_axis)
			var around := atan2(n.dot(e2), n.dot(e1))
			var fold := sin(around * 13.0) * 0.06 * exp(-pow((away - 0.55) / 0.75, 2.0)) + sin(around * 5.0 + away * 4.0) * 0.012
			var flare := 1.0 + maxf(-n.y, 0.0) * 0.12 + fold
			var at := centre + n * radii * Vector3(flare, 1.0 + fold * 0.6, flare)
			var out := (n / radii).normalized()
			var side := out.cross(Vector3.UP if absf(out.y) < 0.95 else Vector3.RIGHT).normalized()
			ball(part, at + out * 0.0008, Vector3(0.0055, 0.0055, 0.0014), dots, 3, 7,
				Basis(side, out.cross(side).normalized(), out))
	return part

## Вінок: лоза, квіти колом і стрічки ззаду.
static func wreath(head: Dictionary) -> Dictionary:
	var part := _part("Head")
	var y: float = head.eye_y + 0.062
	var c := Vector3(head.c.x, y, head.c.z - 0.008)
	var rx: float = head.rx * 1.14
	var rz: float = head.rz * 1.12
	var tilt := Basis(Vector3.RIGHT, -0.16)
	ring(part, c, rx, rz, 0.011, LEAF, tilt, 28, 5)
	var colors := [RED, WHITE, SKY, YELLOW, RED, PURPLE]
	for k in 12:
		var a := TAU * k / 12.0
		var at := c + tilt * Vector3(sin(a) * rx, 0.008 + 0.004 * (k % 2), cos(a) * rz)
		var out := (tilt * Vector3(sin(a), 0.55, cos(a))).normalized()
		var side := out.cross(Vector3.UP).normalized()
		var up := side.cross(out).normalized()
		var color: int = colors[k % colors.size()]
		var size := 1.0 if k % 3 != 1 else 0.75
		for p in 5:
			var pa := TAU * p / 5.0
			ball(part, at + (side * cos(pa) + up * sin(pa)) * 0.018 * size, Vector3(0.015, 0.015, 0.007) * size, color, 3, 5,
				Basis(side, up, out))
		ball(part, at + out * 0.008, Vector3.ONE * 0.008 * size, YELLOW if color != YELLOW else LEATHER, 3, 6)
	var strips := [RED, YELLOW, SKY, WHITE]
	for k in strips.size():
		var x := -0.045 + 0.03 * k
		var top := c + Vector3(x, -0.01, -rz * 0.98)
		slab(part, PackedVector2Array([Vector2(-0.011, 0.0), Vector2(0.011, 0.0), Vector2(0.015, -0.24 - 0.02 * (k % 2)), Vector2(-0.007, -0.22)]),
			0.003, Transform3D(Basis(Vector3.RIGHT, 0.16) * Basis(Vector3.BACK, (k - 1.5) * 0.08), top), strips[k])
	return part

## Обруч друїдки з оленячими рогами й листям.
static func antlers(head: Dictionary) -> Dictionary:
	var part := _part("Head")
	var y: float = head.eye_y + 0.058
	var c := Vector3(head.c.x, y, head.c.z - 0.006)
	var rx: float = head.rx * 1.12
	var rz: float = head.rz * 1.1
	ring(part, c, rx, rz, 0.009, WOOD)
	for side: float in [-1.0, 1.0]:
		var base := c + Vector3(rx * 0.72 * side, 0.008, rz * 0.3)
		var a := base + Vector3(0.035 * side, 0.075, -0.012)
		var b := a + Vector3(0.05 * side, 0.065, -0.035)
		var tip := b + Vector3(0.012 * side, 0.07, -0.012)
		tube(part, [base, a, b, tip], [0.014, 0.012, 0.009, 0.003], TAN, 6)
		tube(part, [a, a + Vector3(-0.012 * side, 0.052, 0.022)], [0.008, 0.002], TAN, 5)
		tube(part, [b, b + Vector3(0.05 * side, 0.028, 0.0)], [0.007, 0.002], TAN, 5)
	var leaf := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.018, 0.022), Vector2(0.012, 0.045), Vector2(0.0, 0.058),
		Vector2(-0.012, 0.045), Vector2(-0.018, 0.022)])
	for k in 12:
		var a := TAU * k / 12.0 + 0.26
		var at := c + Vector3(sin(a) * rx * 1.04, 0.0, cos(a) * rz * 1.04)
		var out := Vector3(sin(a), 0.0, cos(a))
		var along := (out.cross(Vector3.UP) * (0.7 if k % 2 == 0 else -0.7) + Vector3.UP * 0.7).normalized()
		var side := along.cross(out).normalized()
		slab(part, leaf, 0.003, Transform3D(Basis(side, along, side.cross(along).normalized()), at), LEAF)
	ball(part, c + Vector3(0, 0.012, rz * 1.04), Vector3(0.015, 0.02, 0.01), SKY)
	return part

## Шахтарська шапка з лампою.
static func miner_cap(head: Dictionary) -> Dictionary:
	var part := _part("Head")
	var r: float = head.rx * 1.09
	var sz: float = head.rz / head.rx
	var at := Vector3(head.c.x, head.eye_y + 0.05, head.c.z - 0.004)
	lathe(part, at, [Vector2(r * 1.0, 0.012), Vector2(r * 1.02, 0.05), Vector2(r * 0.82, 0.088), Vector2(r * 0.45, 0.104), Vector2(0.0, 0.108)], 1.0, sz, LEATHER, 22)
	lathe(part, at, [Vector2(r * 1.2, -0.008), Vector2(r * 1.03, 0.014)], 1.0, sz, STEEL, 24)
	var front := at + Vector3(0, 0.045, r * sz * 1.0)
	tube(part, [front, front + Vector3(0, 0.004, 0.035)], [0.026, 0.03], GOLD, 10)
	ball(part, front + Vector3(0, 0.004, 0.036), Vector3(0.022, 0.022, 0.01), GLOW)
	return part

## Берет із пером, зсунутий набік.
static func beret(head: Dictionary, swatch: int = PURPLE, feather: int = YELLOW) -> Dictionary:
	var part := _part("Head")
	var r: float = head.rx * 1.05
	var sz: float = head.rz / head.rx
	var at := Vector3(head.c.x + 0.008, head.eye_y + 0.058, head.c.z - 0.006)
	var tilt := Basis(Vector3.FORWARD, 0.22) * Basis(Vector3.RIGHT, -0.06)
	lathe(part, at, [Vector2(r * 1.0, 0.0), Vector2(r * 1.02, 0.018)], 1.0, sz, BLACK, 22, tilt)
	lathe(part, at, [Vector2(r * 1.0, 0.016), Vector2(r * 1.36, 0.034), Vector2(r * 1.14, 0.07), Vector2(r * 0.55, 0.086), Vector2(0.0, 0.088)], 1.0, sz, swatch, 24, tilt)
	var base := at + tilt * Vector3(-r * 0.95, 0.035, r * sz * 0.45)
	ball(part, base, Vector3(0.015, 0.015, 0.012), GOLD)
	_feather(part, base, Vector3(-0.42, 0.85, -0.3).normalized(), 0.18, feather)
	return part

## Окуляри в круглій оправі. eyes: центри очей (лівого, правого), front — передня площина.
static func spectacles(head: Dictionary) -> Dictionary:
	var part := _part("Head")
	var z: float = head.front + 0.012
	var centres: Array = []
	for eye: Vector3 in [head.eye_l, head.eye_r]:
		centres.append(Vector3(eye.x * 1.05, eye.y - 0.002, z))
	for c: Vector3 in centres:
		ring(part, c, 0.0235, 0.0235, 0.0024, GOLD, Basis(Vector3.RIGHT, PI * 0.5), 18, 5)
	tube(part, [centres[0] + Vector3(-0.022, 0.006, 0.0), (centres[0] + centres[1]) * 0.5 + Vector3(0, 0.014, 0.004),
		centres[1] + Vector3(0.022, 0.006, 0.0)], [0.0022], GOLD, 5)
	for k in 2:
		var side := 1.0 if (centres[k] as Vector3).x > 0.0 else -1.0
		var hinge: Vector3 = centres[k] + Vector3(0.023 * side, 0.004, 0.0)
		tube(part, [hinge, Vector3(head.c.x + head.rx * 1.02 * side, hinge.y + 0.006, head.c.z + head.rz * 0.25),
			Vector3(head.c.x + head.rx * 1.04 * side, hinge.y - 0.004, head.c.z - head.rz * 0.15)], [0.002], GOLD, 4)
	return part

# --- одяг і спорядження ---

## Фартух: поверх одягу. front — {y: передня межа тіла} з фігури жителя.
static func apron(body: Dictionary, swatch: int = LEATHER) -> Array:
	var upper := _part("spine_02")
	var lower := _part("pelvis")
	var levels := [[1.36, 0.09], [1.27, 0.1], [1.16, 0.115], [1.04, 0.145], [0.95, 0.17], [0.84, 0.18], [0.72, 0.175], [0.58, 0.17]]
	var columns := 6
	for half in 2:
		var part: Dictionary = upper if half == 0 else lower
		var from := 0 if half == 0 else 4
		var to := 4 if half == 0 else levels.size() - 1
		var first: int = part.v.size()
		for row in range(from, to + 1):
			var y: float = levels[row][0] * body.scale
			var width: float = levels[row][1]
			for c in columns + 1:
				var t := float(c) / columns * 2.0 - 1.0
				var x := t * width
				var z: float = _front_at(body, y, x) + 0.016 - 0.02 * t * t
				_add(part, Vector3(x, y, z), Vector3(t * 0.5, 0.0, 1.0), _uv(swatch, float(c) / columns, float(row) / levels.size()))
		for row in range(to - from):
			for c in columns:
				var a := first + row * (columns + 1) + c
				var b := a + columns + 1
				_quad(part, a, b, b + 1, a + 1)
	var top: float = levels[0][0] * body.scale
	for side: float in [-1.0, 1.0]:
		var x := 0.085 * side
		tube(upper, [Vector3(x, top, _front_at(body, top, x) + 0.016), Vector3(x * 0.95, top + 0.1, _front_at(body, top + 0.1, x) + 0.01),
			Vector3(x * 0.8, top + 0.165, 0.02), Vector3(x * 0.6, top + 0.13, -0.09)], [0.011], swatch, 5)
	var belt: float = levels[4][0] * body.scale
	tube(upper, [Vector3(-0.17, belt, _front_at(body, belt, -0.17)), Vector3(0, belt, _front_at(body, belt, 0.0) + 0.022),
		Vector3(0.17, belt, _front_at(body, belt, 0.17))], [0.012], TAN, 5)
	# Кишеня.
	var pocket_y: float = 0.86 * body.scale
	slab(lower, PackedVector2Array([Vector2(-0.07, -0.05), Vector2(0.07, -0.05), Vector2(0.07, 0.045), Vector2(-0.07, 0.045)]),
		0.006, Transform3D(Basis.IDENTITY, Vector3(0.0, pocket_y, _front_at(body, pocket_y, 0.0) + 0.021)), TAN)
	return [upper, lower]

## Найдальша вперед точка тіла на висоті y біля x (за зрізами фігури).
static func _front_at(body: Dictionary, y: float, x: float) -> float:
	var best := -1.0
	for p: Vector3 in body.points:
		if absf(p.y - y) < 0.04 and absf(p.x - x) < 0.05:
			best = maxf(best, p.z)
	return best if best > -1.0 else 0.1

static func _back_at(body: Dictionary, y: float) -> float:
	var best := 1.0
	for p: Vector3 in body.points:
		if absf(p.y - y) < 0.05 and absf(p.x) < 0.1:
			best = minf(best, p.z)
	return best if best < 1.0 else -0.12

## Хутряний комір на плечах.
static func fur_collar(body: Dictionary, swatch: int = FUR) -> Dictionary:
	var part := _part("spine_03")
	var y: float = body.neck_y - 0.045
	var tilt := Basis(Vector3.RIGHT, 0.2)
	var front := _front_at(body, y - 0.03, 0.0)
	var back := _back_at(body, y)
	var path: Array = []
	for s in 25:
		var a := TAU * s / 24.0
		var p := Vector3(sin(a) * 0.14, 0.0, cos(a) * (front - back) * 0.52)
		path.append(Vector3(0, y, (front + back) * 0.5) + tilt * p)
	var radii: Array = []
	for s in 25:
		radii.append(0.04 + 0.008 * sin(s * 2.6))
	tube(part, path, radii, swatch, 8)
	ball(part, path[0] + Vector3(0, -0.022, 0.035), Vector3(0.022, 0.022, 0.012), GOLD)
	return part

## Сагайдак зі стрілами за спиною.
static func quiver(body: Dictionary) -> Dictionary:
	var part := _part("spine_02")
	var back: float = _back_at(body, 1.25 * body.scale) - 0.055
	var low := Vector3(-0.15, 0.95 * body.scale, back)
	var high := Vector3(0.12, 1.42 * body.scale, back - 0.01)
	var dir := (high - low).normalized()
	tube(part, [low, low.lerp(high, 0.5), high], [0.05, 0.062, 0.068], LEATHER, 10)
	for t: float in [0.12, 0.88]:
		var at := low.lerp(high, t)
		var path: Array = []
		var side := dir.cross(Vector3.BACK).normalized()
		var other := dir.cross(side).normalized()
		for s in 13:
			var a := TAU * s / 12.0
			path.append(at + (side * cos(a) + other * sin(a)) * (0.052 + 0.018 * t))
		tube(part, path, [0.007], TAN, 5)
	var side := dir.cross(Vector3.BACK).normalized()
	var fletch := [RED, WHITE, RED, WHITE, RED]
	for k in 5:
		var offset := side * (-0.04 + 0.02 * k) + Vector3(0, 0, 0.012 * (k % 2) - 0.006)
		var base := high + offset
		var tip := base + dir * (0.17 + 0.015 * (k % 3))
		tube(part, [base, tip], [0.006], WOOD, 4)
		for turn: float in [0.0, PI * 0.5]:
			var across := side.rotated(dir, turn)
			slab(part, PackedVector2Array([Vector2(0.0, -0.09), Vector2(0.02, -0.065), Vector2(0.02, -0.01), Vector2(0.0, 0.0),
				Vector2(-0.02, -0.01), Vector2(-0.02, -0.065)]), 0.0025, Transform3D(Basis(across, dir, across.cross(dir)), tip), fletch[k])
	tube(part, [high, Vector3(0.02, body.neck_y - 0.06, _back_at(body, body.neck_y - 0.08) + 0.06),
		Vector3(-0.02, body.neck_y - 0.12, _front_at(body, body.neck_y - 0.12, -0.02) + 0.008),
		Vector3(-0.13, 1.08 * body.scale, _front_at(body, 1.08 * body.scale, -0.12) + 0.006)], [0.013], LEATHER, 5)
	return part

## Алебарда: держак від землі, сокира, гак і вістря. grip — точка в долоні (поза).
static func halberd(grip: Vector3) -> Dictionary:
	var part := _part("hand_r")
	var x := grip.x
	var z := grip.z
	var top := 2.14
	tube(part, [Vector3(x, 0.06, z), Vector3(x, 1.1, z), Vector3(x, top, z)], [0.019, 0.019, 0.017], WOOD, 8)
	tube(part, [Vector3(x, 0.0, z), Vector3(x, 0.09, z)], [0.012, 0.024], STEEL, 8)
	for y: float in [1.86, 2.0, grip.y - 0.11, grip.y + 0.11]:
		tube(part, [Vector3(x, y - 0.012, z), Vector3(x, y + 0.012, z)], [0.025], GOLD if y > 1.5 else TAN, 8)
	# Лезо дивиться назовні (праворуч від вартового) і пласким боком уперед,
	# щоб було видно, що це алебарда, а не спис.
	var plane := Basis(Vector3(-0.96, 0, 0.28).normalized(), Vector3.UP, Vector3(-0.28, 0, -0.96).normalized())
	var at := Vector3(x, 2.02, z)
	slab(part, PackedVector2Array([Vector2(0.014, -0.085), Vector2(0.075, -0.11), Vector2(0.15, -0.17), Vector2(0.19, -0.07),
		Vector2(0.2, 0.02), Vector2(0.175, 0.11), Vector2(0.12, 0.165), Vector2(0.085, 0.09), Vector2(0.014, 0.07)]),
		0.012, Transform3D(plane, at), STEEL)
	slab(part, PackedVector2Array([Vector2(-0.014, -0.02), Vector2(-0.07, -0.028), Vector2(-0.14, -0.075), Vector2(-0.105, 0.0),
		Vector2(-0.075, 0.03), Vector2(-0.014, 0.035)]), 0.012, Transform3D(plane, at), STEEL)
	slab(part, PackedVector2Array([Vector2(-0.02, 0.1), Vector2(0.02, 0.1), Vector2(0.036, 0.17), Vector2(0.012, 0.26),
		Vector2(0.0, 0.36), Vector2(-0.012, 0.26), Vector2(-0.036, 0.17)]), 0.012, Transform3D(plane, at), STEEL)
	tube(part, [Vector3(x, top - 0.02, z), Vector3(x, top + 0.035, z)], [0.024, 0.018], STEEL, 8)
	# Червона китиця під лезом.
	for k in 8:
		var a := TAU * k / 8.0
		tube(part, [Vector3(x, 1.85, z), Vector3(x + sin(a) * 0.038, 1.79, z + cos(a) * 0.038), Vector3(x + sin(a) * 0.045, 1.72, z + cos(a) * 0.045)],
			[0.011, 0.009, 0.003], RED, 4)
	return part

## Пастуша гирлиґа з загнутим верхом.
static func crook(grip: Vector3) -> Dictionary:
	var part := _part("hand_r")
	var x := grip.x
	var z := grip.z
	var path: Array = [Vector3(x, 0.02, z), Vector3(x, 0.9, z), Vector3(x, 1.58, z)]
	for k in range(1, 8):
		var a := PI * 1.45 * k / 7.0
		path.append(Vector3(x, 1.58 + sin(a) * 0.085, z + (1.0 - cos(a)) * 0.075))
	tube(part, path, [0.019, 0.018, 0.017, 0.017, 0.016, 0.015, 0.014, 0.013, 0.012, 0.01], WOOD, 7)
	return part

## Щит із гербом-руною. xf: +Z — лицем назовні, +Y — угору.
static func shield(xf: Transform3D) -> Dictionary:
	var part := _part("lowerarm_l")
	var outline := PackedVector2Array([Vector2(-0.19, 0.24), Vector2(0.0, 0.265), Vector2(0.19, 0.24), Vector2(0.185, 0.06),
		Vector2(0.15, -0.1), Vector2(0.085, -0.22), Vector2(0.0, -0.3), Vector2(-0.085, -0.22), Vector2(-0.15, -0.1), Vector2(-0.185, 0.06)])
	slab(part, outline, 0.026, xf, BLUE, WOOD)
	# Золота облямівка.
	var rim: Array = []
	for k in outline.size() + 1:
		var p := outline[k % outline.size()]
		rim.append(xf * Vector3(p.x, p.y, 0.014))
	tube(part, rim, [0.013], GOLD, 6)
	# Руна захисту: стовбур і дві гілки вгору.
	for line: Array in [[Vector2(0.0, -0.17), Vector2(0.0, 0.17)], [Vector2(0.0, 0.01), Vector2(-0.095, 0.14)], [Vector2(0.0, 0.01), Vector2(0.095, 0.14)]]:
		tube(part, [xf * Vector3(line[0].x, line[0].y, 0.022), xf * Vector3(line[1].x, line[1].y, 0.022)], [0.014], GOLD, 6)
	ball(part, xf * Vector3(0.0, -0.06, 0.02), Vector3(0.035, 0.035, 0.022), STEEL, 6, 10, xf.basis)
	for p: Vector2 in [Vector2(-0.14, 0.19), Vector2(0.14, 0.19), Vector2(-0.09, -0.16), Vector2(0.09, -0.16)]:
		ball(part, xf * Vector3(p.x, p.y, 0.016), Vector3.ONE * 0.012, STEEL, 4, 6)
	return part
