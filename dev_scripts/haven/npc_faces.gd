extends RefCounted
## ОБЛИЧЧЯ ЖИТЕЛІВ. Голова в усіх одна (чоловіча чи жіноча), тож різними їх
## роблять дві речі:
##   morph() — зсуває точки голови (ніс, підборіддя, щелепа, щоки, брови…);
##             та сама деформація йде й на очі, волосся, бороду, капюшон;
##   paint() — малює на шкірі в атласі: вік, щетину, рум'янець, шрам тощо.

## Опорні точки обличчя за очима й шкірою голови (поза спокою, +Z — уперед).
static func landmarks(skin: PackedVector3Array, eyes: PackedVector3Array, neck_y: float) -> Dictionary:
	var left := Vector3.ZERO
	var right := Vector3.ZERO
	var nl := 0
	var nr := 0
	var front := -1.0
	for p in eyes:
		front = maxf(front, p.z)
		if p.x > 0.0:
			left += p
			nl += 1
		else:
			right += p
			nr += 1
	left /= maxf(nl, 1.0)
	right /= maxf(nr, 1.0)
	var eye_y := (left.y + right.y) * 0.5
	var nose := Vector3(0, eye_y - 0.04, -1.0)
	var top := eye_y
	for p in skin:
		top = maxf(top, p.y)
		if absf(p.x) < 0.012 and p.y > eye_y - 0.065 and p.y < eye_y - 0.015 and p.z > nose.z:
			nose = p
	var mouth_y := nose.y - 0.03
	var chin := mouth_y - 0.03
	var zmin := 1.0
	var zmax := -1.0
	var rx := 0.05
	for p in skin:
		if absf(p.x) < 0.015 and p.z > nose.z - 0.045 and p.y < mouth_y and p.y > neck_y - 0.01:
			chin = minf(chin, p.y)
		if p.y > eye_y + 0.02:
			zmin = minf(zmin, p.z)
			zmax = maxf(zmax, p.z)
		if p.y > eye_y + 0.035:
			rx = maxf(rx, absf(p.x))
	return {"eye_l": left, "eye_r": right, "eye_y": eye_y, "front": front, "nose": nose, "mouth_y": mouth_y,
		"chin_y": chin, "top": top, "neck_y": neck_y, "cz": (zmin + zmax) * 0.5, "rx": rx, "rz": (zmax - zmin) * 0.5}

static func _w(p: Vector3, centre: Vector3, radius: float) -> float:
	var d := p.distance_squared_to(centre) / (radius * radius)
	return 0.0 if d >= 1.0 else (1.0 - d) * (1.0 - d)

## Деформація однієї точки. f — параметри (чого немає — без змін).
static func morph(p: Vector3, f: Dictionary, lm: Dictionary) -> Vector3:
	var neck_y: float = lm.neck_y
	var eye_y: float = lm.eye_y
	var nose: Vector3 = lm.nose
	var mask := smoothstep(neck_y, neck_y + 0.045, p.y)
	# Широкі плечі (коваль): росте впоперек лише тулуб.
	var broad: float = f.get("broad", 1.0)
	if broad != 1.0:
		var torso := smoothstep(0.95, 1.2, p.y) * (1.0 - smoothstep(neck_y - 0.02, neck_y + 0.05, p.y))
		p.x *= lerpf(1.0, broad, torso)
		p.z *= lerpf(1.0, lerpf(1.0, broad, 0.5), torso)
	if mask <= 0.0:
		return p
	var eye_size: float = f.get("eye", 1.0)
	if eye_size != 1.0:
		for centre: Vector3 in [lm.eye_l, lm.eye_r]:
			var w := _w(p, centre, 0.03)
			p = centre + (p - centre) * (1.0 + (eye_size - 1.0) * w)
	var nose_size: float = f.get("nose", 1.0)
	if nose_size != 1.0:
		var w := _w(p, nose + Vector3(0, 0.006, -0.008), 0.034)
		var root := Vector3(0, nose.y + 0.022, nose.z - 0.03)
		p = root + (p - root) * (1.0 + (nose_size - 1.0) * w)
	var hook: float = f.get("hook", 0.0)
	if hook != 0.0:
		var w := _w(p, nose, 0.024)
		p += Vector3(0.0, -hook * w, hook * 0.4 * w)
	var chin: Array = f.get("chin", [0.0, 0.0])
	if chin[0] != 0.0 or chin[1] != 0.0:
		var w := _w(p, Vector3(0, float(lm.chin_y) + 0.008, nose.z - 0.022), 0.048)
		p += Vector3(0.0, -float(chin[0]) * w, float(chin[1]) * w)
	var cheek: float = f.get("cheek", 0.0)
	if cheek != 0.0:
		for side: float in [-1.0, 1.0]:
			var centre := Vector3(0.042 * side, eye_y - 0.043, float(lm.front) - 0.012)
			var w := _w(p, centre, 0.042)
			p += (p - Vector3(0.0, p.y, lm.cz)).normalized() * cheek * w
	var brow: float = f.get("brow", 0.0)
	if brow != 0.0 and p.z > float(lm.front) - 0.025 and absf(p.x) < 0.065:
		var wy := maxf(1.0 - absf(p.y - (eye_y + 0.026)) / 0.022, 0.0)
		p.z += brow * wy * wy
	var jaw: float = f.get("jaw", 1.0)
	if jaw != 1.0:
		var w := 1.0 - smoothstep(float(lm.mouth_y), eye_y - 0.012, p.y)
		p.x *= lerpf(1.0, jaw, w * mask)
	var long: float = f.get("long", 1.0)
	if long != 1.0 and p.y < eye_y:
		p.y = eye_y + (p.y - eye_y) * lerpf(1.0, long, mask)
	var width: float = f.get("width", 1.0)
	if width != 1.0:
		p.x *= lerpf(1.0, width, mask)
	var head: float = f.get("head", 1.0)
	if head != 1.0:
		var pivot := Vector3(0.0, neck_y, float(lm.cz) - 0.01)
		p = pivot + (p - pivot) * lerpf(1.0, head, mask)
	return p

# --- малювання на шкірі ---

static func _seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
	return p.distance_to(a + ab * t)

static func _line(p: Vector2, points: Array, width: float) -> float:
	var best := 1.0
	for k in points.size() - 1:
		best = minf(best, _seg(p, points[k], points[k + 1]))
	return clampf(1.0 - best / width, 0.0, 1.0)

static func _spot(p: Vector3, centre: Vector3, radius: float) -> float:
	var d := Vector2(p.x - centre.x, p.y - centre.y).length() / radius
	return 0.0 if d >= 1.0 else (1.0 - d * d)

## image — плитка шкіри (квадрат). uvs/points — трикутники голови по три.
static func paint(image: Image, uvs: PackedVector2Array, points: PackedVector3Array, spec: Dictionary, lm: Dictionary, seed_value: int) -> void:
	if spec.is_empty():
		return
	var size := image.get_width()
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 90.0
	var blotch := FastNoiseLite.new()
	blotch.seed = seed_value + 11
	blotch.frequency = 26.0
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var eye_y: float = lm.eye_y
	var nose: Vector3 = lm.nose
	var mouth_y: float = lm.mouth_y
	var chin_y: float = lm.chin_y
	var el: Vector3 = lm.eye_l
	var er: Vector3 = lm.eye_r
	var freckles: Array = []
	for k in int(spec.get("freckles", 0)):
		var side := -1.0 if k % 2 == 0 else 1.0
		freckles.append(Vector3(side * rng.randf_range(0.004, 0.052), eye_y - rng.randf_range(0.018, 0.05), 0.0))
	var warts: Array = []
	if spec.has("warts"):
		warts = [Vector3(nose.x + 0.008, nose.y + 0.006, 0), Vector3(-0.03, mouth_y - 0.012, 0), Vector3(0.038, eye_y - 0.03, 0)]
		warts = warts.slice(0, int(spec.warts))
	var done := PackedByteArray()
	done.resize(size * size)
	for t in range(0, uvs.size(), 3):
		var a := uvs[t] * (size - 2.0) + Vector2.ONE
		var b := uvs[t + 1] * (size - 2.0) + Vector2.ONE
		var c := uvs[t + 2] * (size - 2.0) + Vector2.ONE
		var area := (b - a).cross(c - a)
		if absf(area) < 0.0001:
			continue
		var x0 := maxi(int(floor(minf(a.x, minf(b.x, c.x)))) - 1, 0)
		var x1 := mini(int(ceil(maxf(a.x, maxf(b.x, c.x)))) + 1, size - 1)
		var y0 := maxi(int(floor(minf(a.y, minf(b.y, c.y)))) - 1, 0)
		var y1 := mini(int(ceil(maxf(a.y, maxf(b.y, c.y)))) + 1, size - 1)
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				if done[y * size + x] != 0:
					continue
				var q := Vector2(x + 0.5, y + 0.5)
				var w1 := (q - a).cross(c - a) / area
				var w2 := (b - a).cross(q - a) / area
				var w0 := 1.0 - w1 - w2
				if w0 < -0.06 or w1 < -0.06 or w2 < -0.06:
					continue
				var p := points[t] * w0 + points[t + 1] * w1 + points[t + 2] * w2
				if p.z < float(lm.cz) or p.y < chin_y - 0.03 or absf(p.x) > 0.1:
					continue
				done[y * size + x] = 1
				var pixel := image.get_pixel(x, y)
				var before := pixel
				var p2 := Vector2(p.x, p.y)
				var n := noise.get_noise_3d(p.x * 6.0, p.y * 6.0, p.z * 6.0)
				var face := p.z > nose.z - 0.075
				var lips := pow((p.x) / 0.027, 2.0) + pow((p.y - (mouth_y - 0.001)) / 0.0095, 2.0)
				if spec.has("stubble") and face:
					var zone := smoothstep(chin_y - 0.02, chin_y - 0.004, p.y) * (1.0 - smoothstep(nose.y - 0.016, nose.y - 0.006, p.y))
					zone *= 1.0 - smoothstep(0.055, 0.075, absf(p.x))
					if lips > 1.0 and zone > 0.0:
						pixel = pixel.lerp(Color(0.24, 0.2, 0.2), clampf(zone * float(spec.stubble) * (0.42 + n * 0.5), 0.0, 0.75))
				if spec.has("age") and face:
					var wr := 0.0
					for k in 3:
						var yy := eye_y + 0.043 + 0.012 * k
						wr = maxf(wr, _line(p2, [Vector2(-0.036 + 0.004 * k, yy - 0.002), Vector2(-0.012, yy + 0.002), Vector2(0.012, yy), Vector2(0.036 - 0.004 * k, yy - 0.003)], 0.0021))
					for side: float in [-1.0, 1.0]:
						wr = maxf(wr, _line(p2, [Vector2(0.017 * side, nose.y + 0.002), Vector2(0.028 * side, nose.y - 0.018), Vector2(0.033 * side, mouth_y - 0.008)], 0.0028))
						var eye: Vector3 = el if side > 0.0 else er
						var corner := Vector2(eye.x + 0.019 * side, eye_y)
						for k in 3:
							wr = maxf(wr, _line(p2, [corner, corner + Vector2(0.014 * side, 0.008 - 0.008 * k)], 0.0016) * 0.8)
						wr = maxf(wr, _line(p2, [Vector2(eye.x - 0.014, eye_y - 0.017), Vector2(eye.x, eye_y - 0.021), Vector2(eye.x + 0.014, eye_y - 0.017)], 0.0026) * 0.8)
					pixel = pixel.lerp(pixel * Color(0.6, 0.46, 0.42), clampf(wr * float(spec.age), 0.0, 1.0))
				if spec.has("rosy"):
					var r := maxf(_spot(p, Vector3(0.042, eye_y - 0.038, 0), 0.027), _spot(p, Vector3(-0.042, eye_y - 0.038, 0), 0.027))
					if face:
						pixel = pixel.lerp(Color(0.86, 0.34, 0.33), r * float(spec.rosy) * 0.42)
				if spec.has("red_nose") and face:
					pixel = pixel.lerp(Color(0.8, 0.28, 0.24), _spot(p, nose + Vector3(0, 0.003, 0), 0.02) * float(spec.red_nose) * 0.6)
				if spec.has("dark_eyes") and face:
					var d := maxf(_spot(p, el + Vector3(0, -0.012, 0), 0.026), _spot(p, er + Vector3(0, -0.012, 0), 0.026))
					pixel = pixel.lerp(Color(0.32, 0.2, 0.3), d * float(spec.dark_eyes) * 0.55)
				if spec.has("freckles") and face:
					for dot: Vector3 in freckles:
						if absf(p.x - dot.x) < 0.0024 and absf(p.y - dot.y) < 0.0024:
							pixel = pixel.lerp(Color(0.52, 0.27, 0.13), 0.6)
				if spec.has("scar") and face:
					var s: float = spec.scar
					var line := [Vector2(0.018 * s, eye_y + 0.048), Vector2(0.034 * s, eye_y + 0.02), Vector2(0.036 * s, eye_y - 0.02), Vector2(0.05 * s, eye_y - 0.052)]
					var outer := _line(p2, line, 0.0042)
					var inner := _line(p2, line, 0.0019)
					pixel = pixel.lerp(Color(0.56, 0.25, 0.22), outer * 0.55)
					pixel = pixel.lerp(Color(0.95, 0.72, 0.66), inner * 0.85)
				if spec.has("lips") and face and lips < 1.3:
					pixel = pixel.lerp(spec.lips, clampf((1.3 - lips) * 2.0, 0.0, 0.8))
				if spec.has("soot") and face:
					# Кілька мазків сажі, а не цятки по всій голові.
					var smear := maxf(_line(p2, [Vector2(0.052, eye_y - 0.03), Vector2(0.026, eye_y - 0.047)], 0.016),
						_line(p2, [Vector2(-0.03, eye_y + 0.052), Vector2(-0.006, eye_y + 0.06)], 0.013))
					smear = maxf(smear, _spot(p, Vector3(-0.046, eye_y - 0.052, 0), 0.02))
					var grain := 0.75 + blotch.get_noise_3d(p.x * 3.0, p.y * 3.0, p.z * 3.0) * 0.6
					pixel = pixel.lerp(Color(0.14, 0.11, 0.1), clampf(smear * grain, 0.0, 0.7) * float(spec.soot))
				if spec.has("flour") and face:
					# М'які білі мазки на щоці, носі й лобі — борошно, а не висип.
					var dust := maxf(_spot(p, Vector3(0.048, eye_y - 0.045, 0), 0.028), _spot(p, nose + Vector3(-0.002, 0.012, 0), 0.016))
					dust = maxf(dust, _line(p2, [Vector2(-0.04, eye_y + 0.05), Vector2(0.004, eye_y + 0.058)], 0.018))
					var soft := 0.8 + blotch.get_noise_3d(p.x * 2.0, p.y * 2.0, p.z * 2.0) * 0.5
					pixel = pixel.lerp(Color(0.99, 0.97, 0.93), clampf(dust * soft, 0.0, 0.62) * float(spec.flour))
				if spec.has("warpaint") and face:
					var stripe := 0.0
					for side: float in [-1.0, 1.0]:
						stripe = maxf(stripe, _line(p2, [Vector2(0.016 * side, eye_y - 0.022), Vector2(0.04 * side, eye_y - 0.028), Vector2(0.06 * side, eye_y - 0.02)], 0.0046))
						stripe = maxf(stripe, _line(p2, [Vector2(0.022 * side, eye_y - 0.036), Vector2(0.046 * side, eye_y - 0.044)], 0.0036))
					stripe = maxf(stripe, _line(p2, [Vector2(0.0, eye_y + 0.03), Vector2(0.0, eye_y + 0.066)], 0.0045))
					pixel = pixel.lerp(spec.warpaint, clampf(stripe * 2.2, 0.0, 0.92))
				for wart: Vector3 in warts:
					var d := Vector2(p.x - wart.x, p.y - wart.y).length()
					if face and d < 0.0046:
						pixel = pixel.lerp(Color(0.34, 0.2, 0.14) if d > 0.0022 else Color(0.62, 0.45, 0.32), 0.85)
				if pixel != before:
					image.set_pixel(x, y, Color(pixel.r, pixel.g, pixel.b, 1.0))

## Колір райдужки: коричневі пікселі ока стають потрібним кольором.
static func recolor_iris(image: Image, color: Color) -> void:
	for y in image.get_height():
		for x in image.get_width():
			var p := image.get_pixel(x, y)
			var high := maxf(p.r, maxf(p.g, p.b))
			if high < 0.62 and high > 0.1 and p.r > p.g * 1.2 and p.g > p.b * 1.2:
				var lum := clampf((p.r * 0.5 + p.g * 0.4 + p.b * 0.1) / 0.3, 0.2, 1.5)
				image.set_pixel(x, y, Color(color.r * lum, color.g * lum, color.b * lum, 1.0))

## Фарбування тканини: dye.main — темні частини селянського одягу або зелені
## мисливського; dye.light — світла сорочка. Шкіряне лишається своїм.
static func dye_cloth(image: Image, dye: Dictionary, ranger: bool) -> void:
	var main: Color = dye.get("main", Color(0, 0, 0, 0))
	var light: Color = dye.get("light", Color(0, 0, 0, 0))
	for y in image.get_height():
		for x in image.get_width():
			var p := image.get_pixel(x, y)
			var lum := p.r * 0.3 + p.g * 0.59 + p.b * 0.11
			if ranger:
				if main.a > 0.0 and p.g > p.r * 1.08 and p.g > p.b * 0.98:
					var k := clampf(lum / 0.3, 0.25, 1.9)
					image.set_pixel(x, y, Color(main.r * k, main.g * k, main.b * k, 1.0))
			elif lum > 0.4 and light.a > 0.0:
				var k := clampf(lum / 0.56, 0.5, 1.4)
				image.set_pixel(x, y, Color(light.r * k, light.g * k, light.b * k, 1.0))
			elif lum <= 0.4 and main.a > 0.0:
				var k := clampf(lum / 0.22, 0.2, 1.8)
				var dyed := Color(main.r * k, main.g * k, main.b * k, 1.0)
				image.set_pixel(x, y, p.lerp(dyed, 0.8))
