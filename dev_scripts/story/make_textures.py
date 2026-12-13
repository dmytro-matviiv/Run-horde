"""Текстури залів прологу (assets/textures/story/): плити, кладка, земля,
кора, рунна печать з оком, світляні плями. Усе безшовне й власне.

Запуск: python -I -X utf8 dev_scripts/story/make_textures.py
"""
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "textures", "story")
SIZE = 512


def noise(size, scale, seed, height=None):
	"""Безшовний шум 0..1: білий шум, пропущений через низькочастотний фільтр."""
	height = height or size
	rng = np.random.default_rng(seed)
	white = rng.standard_normal((height, size))
	fy = np.fft.fftfreq(height)[:, None] * height
	fx = np.fft.fftfreq(size)[None, :] * size
	radius = np.sqrt(fx * fx + fy * fy)
	response = np.exp(-(radius / scale) ** 2)
	out = np.real(np.fft.ifft2(np.fft.fft2(white) * response))
	out -= out.min()
	return out / max(out.max(), 1e-6)


def fbm(size, seed, base=4, octaves=5, height=None):
	total = 0
	weight = 0
	for i in range(octaves):
		amp = 0.55 ** i
		total = total + noise(size, base * 2 ** i, seed + i * 17, height) * amp
		weight += amp
	out = total / weight
	out -= out.min()
	return out / max(out.max(), 1e-6)


def smooth(edge0, edge1, x):
	t = np.clip((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3 - 2 * t)


def mix(a, b, t):
	return a * (1 - t[..., None]) + np.asarray(b, dtype=float) * t[..., None]


def normal_map(height, strength):
	dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
	dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
	n = np.dstack([-dx, dy, np.ones_like(height)])
	n /= np.linalg.norm(n, axis=2, keepdims=True)
	return ((n * 0.5 + 0.5) * 255).astype(np.uint8)


def cracks(size, count, seed, width=1.6):
	rng = random.Random(seed)
	img = Image.new("L", (size * 3, size * 3), 0)
	draw = ImageDraw.Draw(img)
	for _ in range(count):
		x, y = rng.uniform(0, size), rng.uniform(0, size)
		angle = rng.uniform(0, math.tau)
		points = [(x, y)]
		for _step in range(rng.randint(5, 14)):
			angle += rng.uniform(-0.7, 0.7)
			x += math.cos(angle) * rng.uniform(6, 13)
			y += math.sin(angle) * rng.uniform(6, 13)
			points.append((x, y))
		for ox in (0, 1, 2):
			for oy in (0, 1, 2):
				draw.line([(px + ox * size, py + oy * size) for px, py in points], fill=255, width=int(round(width)))
	img = img.crop((size, size, size * 2, size * 2)).filter(ImageFilter.GaussianBlur(0.6))
	return np.asarray(img, dtype=float) / 255.0


def save(name, array, normal=False, alpha=False):
	path = os.path.join(OUT, name + ".png")
	mode = "RGBA" if alpha else "RGB"
	Image.fromarray(np.clip(array, 0, 255).astype(np.uint8), mode).save(path, optimize=True)
	with open(path + ".import", "w", newline="\n") as f:
		f.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\n'
			"compress/mode=2\ncompress/normal_map=%d\nmipmaps/generate=true\ndetect_3d/compress_to=0\n" % (1 if normal else 2))


def flagstones():
	"""Неправильні плити різних відтінків, шви, мох у щілинах, тріщини."""
	rng = random.Random(31)
	cells = 5
	points = []
	for gy in range(cells):
		for gx in range(cells):
			points.append(((gx + rng.uniform(0.12, 0.88)) / cells * SIZE, (gy + rng.uniform(0.12, 0.88)) / cells * SIZE))
	yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(float)
	warp = 14
	xx = xx + (fbm(SIZE, 5, 6, 3) - 0.5) * warp
	yy = yy + (fbm(SIZE, 9, 6, 3) - 0.5) * warp
	best = np.full((SIZE, SIZE), 1e9)
	second = np.full((SIZE, SIZE), 1e9)
	owner = np.zeros((SIZE, SIZE), dtype=int)
	for i, (px, py) in enumerate(points):
		dx = (xx - px + SIZE / 2) % SIZE - SIZE / 2
		dy = (yy - py + SIZE / 2) % SIZE - SIZE / 2
		d = np.sqrt(dx * dx + dy * dy)
		closer = d < best
		second = np.where(closer, best, np.minimum(second, d))
		owner = np.where(closer, i, owner)
		best = np.where(closer, d, best)
	edge = second - best
	palette = [(104, 112, 134), (126, 112, 100), (88, 106, 112), (134, 122, 98), (100, 94, 122), (116, 118, 122)]
	colors = np.array([np.array(rng.choice(palette)) * rng.uniform(0.86, 1.14) for _ in points])
	base = colors[owner]
	grain = fbm(SIZE, 41, 8, 5)
	blot = fbm(SIZE, 77, 3, 4)
	base = base * (0.78 + grain * 0.44)[..., None] * (0.9 + blot * 0.2)[..., None]
	bevel = smooth(3.0, 17.0, edge)
	base = base * (0.72 + 0.28 * bevel)[..., None]
	# Світла кромка з боку «місяця».
	lit = np.clip(np.roll(bevel, (3, 3), (0, 1)) - bevel, 0, 1)
	shade = np.clip(np.roll(bevel, (-3, -3), (0, 1)) - bevel, 0, 1)
	base = base + lit[..., None] * -30 + shade[..., None] * 55
	mortar = 1.0 - smooth(2.0, 6.5, edge)
	base = mix(base, (34, 32, 38), mortar)
	moss = smooth(0.56, 0.74, fbm(SIZE, 123, 4, 5)) * (1.0 - smooth(4.0, 30.0, edge))
	moss_color = np.array((74, 128, 72)) * (0.7 + fbm(SIZE, 201, 24, 3) * 0.6)[..., None]
	base = base * (1 - moss[..., None] * 0.9) + moss_color * moss[..., None] * 0.9
	crack = cracks(SIZE, 14, 8) * (1.0 - mortar)
	base = mix(base, (30, 28, 34), crack * 0.8)
	height = bevel * 1.0 + grain * 0.35 - crack * 0.4 - mortar * 0.2 + moss * 0.15
	save("flagstone", base)
	save("flagstone_n", normal_map(height, 3.2), normal=True)


def wall_blocks():
	"""Кладка великими брилами з патьоками моху."""
	rng = random.Random(57)
	rows = 4
	row_h = SIZE // rows
	palette = [(92, 96, 122), (108, 98, 108), (84, 100, 108), (112, 104, 94)]
	base = np.zeros((SIZE, SIZE, 3))
	edge = np.zeros((SIZE, SIZE))
	yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(float)
	wx = (fbm(SIZE, 3, 7, 3) - 0.5) * 9
	wy = (fbm(SIZE, 4, 7, 3) - 0.5) * 9
	for row in range(rows):
		cuts = []
		x = rng.randint(0, 100)
		start = x
		while x < start + SIZE - 90:
			cuts.append(x)
			x += rng.randint(100, 190)
		for i, left in enumerate(cuts):
			right = cuts[(i + 1) % len(cuts)] + (SIZE if i == len(cuts) - 1 else 0)
			color = np.array(rng.choice(palette)) * rng.uniform(0.85, 1.18)
			px = (xx + wx - left) % SIZE
			py = yy + wy - row * row_h
			inside = (px < right - left) & (py >= 0) & (py < row_h)
			d = np.minimum(np.minimum(px, right - left - px), np.minimum(py, row_h - py))
			base[inside] = color
			edge[inside] = d[inside]
	grain = fbm(SIZE, 61, 9, 5)
	blot = fbm(SIZE, 88, 3, 4)
	base = base * (0.74 + grain * 0.5)[..., None] * (0.88 + blot * 0.24)[..., None]
	bevel = smooth(2.0, 16.0, edge)
	base = base * (0.66 + 0.34 * bevel)[..., None]
	top_light = np.clip(bevel - np.roll(bevel, 4, 0), 0, 1)
	base += top_light[..., None] * 60
	mortar = 1.0 - smooth(1.0, 5.0, edge)
	base = mix(base, (30, 28, 36), mortar)
	streak = noise(SIZE, 40, 5, SIZE // 8)
	streak = np.asarray(Image.fromarray((streak * 255).astype(np.uint8)).resize((SIZE, SIZE), Image.BILINEAR), dtype=float) / 255
	moss = smooth(0.62, 0.82, streak) * smooth(0.45, 0.7, fbm(SIZE, 99, 3, 4))
	base = mix(base, (66, 118, 80), moss * 0.6)
	crack = cracks(SIZE, 10, 23) * (1.0 - mortar)
	base = mix(base, (28, 26, 32), crack * 0.75)
	height = bevel + grain * 0.4 - crack * 0.4
	save("wall", base)
	save("wall_n", normal_map(height, 3.0), normal=True)


def earth():
	"""Витоптана земля з камінцями й травою."""
	rng = random.Random(91)
	grain = fbm(SIZE, 11, 10, 5)
	wide = fbm(SIZE, 12, 3, 4)
	base = mix(np.tile(np.array((88, 68, 48), dtype=float), (SIZE, SIZE, 1)), (128, 100, 66), wide)
	base = base * (0.7 + grain * 0.6)[..., None]
	grass = smooth(0.52, 0.72, fbm(SIZE, 13, 4, 5))
	blades = fbm(SIZE, 14, 40, 3)
	green = mix(np.tile(np.array((48, 92, 46), dtype=float), (SIZE, SIZE, 1)), (112, 150, 62), blades)
	base = base * (1 - grass[..., None]) + green * grass[..., None]
	height = grain * 0.4 + grass * blades * 0.6
	img = Image.new("L", (SIZE * 3, SIZE * 3), 0)
	tone = Image.new("L", (SIZE * 3, SIZE * 3), 0)
	draw = ImageDraw.Draw(img)
	paint = ImageDraw.Draw(tone)
	for _ in range(240):
		x, y = rng.uniform(0, SIZE), rng.uniform(0, SIZE)
		rx, ry = rng.uniform(2, 9), rng.uniform(2, 7)
		value = rng.randint(90, 190)
		for ox in (0, 1, 2):
			for oy in (0, 1, 2):
				box = [x + ox * SIZE - rx, y + oy * SIZE - ry, x + ox * SIZE + rx, y + oy * SIZE + ry]
				draw.ellipse(box, fill=255)
				paint.ellipse(box, fill=value)
	pebble = np.asarray(img.crop((SIZE, SIZE, SIZE * 2, SIZE * 2)).filter(ImageFilter.GaussianBlur(1.0)), dtype=float) / 255
	value = np.asarray(tone.crop((SIZE, SIZE, SIZE * 2, SIZE * 2)).filter(ImageFilter.GaussianBlur(1.0)), dtype=float)
	stone = np.dstack([value * 0.92, value * 0.9, value * 0.92])
	base = base * (1 - pebble[..., None]) + stone * pebble[..., None]
	shadow = np.clip(np.roll(pebble, (3, 3), (0, 1)) - pebble, 0, 1)
	base = base * (1 - shadow[..., None] * 0.45)
	height = height + pebble * 0.8
	save("earth", base)
	save("earth_n", normal_map(height, 2.6), normal=True)


def rock():
	"""Дика скеля: грані з нахилом, тріщини, лишайник і мох."""
	rng = random.Random(143)
	cells = 5
	points = []
	for gy in range(cells):
		for gx in range(cells):
			points.append(((gx + rng.uniform(0.05, 0.95)) / cells * SIZE, (gy + rng.uniform(0.05, 0.95)) / cells * SIZE))
	yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(float)
	xx = xx + (fbm(SIZE, 301, 5, 4) - 0.5) * 46
	yy = yy + (fbm(SIZE, 302, 5, 4) - 0.5) * 46
	best = np.full((SIZE, SIZE), 1e9)
	second = np.full((SIZE, SIZE), 1e9)
	height = np.zeros((SIZE, SIZE))
	tone = np.zeros((SIZE, SIZE))
	for px, py in points:
		dx = (xx - px + SIZE / 2) % SIZE - SIZE / 2
		dy = (yy - py + SIZE / 2) % SIZE - SIZE / 2
		d = np.sqrt(dx * dx + dy * dy)
		closer = d < best
		second = np.where(closer, best, np.minimum(second, d))
		best = np.where(closer, d, best)
		# Кожна грань нахилена по-своєму — звідси «колота» скеля.
		slope = rng.uniform(-1, 1) * dx / 90 + rng.uniform(-1, 1) * dy / 90
		height = np.where(closer, rng.uniform(0.3, 0.8) + slope * 0.55, height)
		tone = np.where(closer, rng.uniform(0.0, 1.0), tone)
	edge = second - best
	grain = fbm(SIZE, 303, 14, 5)
	wide = fbm(SIZE, 304, 3, 4)
	base = mix(np.tile(np.array((100, 104, 122), dtype=float), (SIZE, SIZE, 1)), (140, 128, 120), tone)
	base = mix(base, (92, 112, 116), smooth(0.55, 0.8, wide))
	base = base * (0.72 + grain * 0.56)[..., None]
	base = base * (0.8 + 0.3 * np.clip(height, 0, 1.2))[..., None]
	seam = (1.0 - smooth(1.0, 7.0, edge)) * smooth(0.35, 0.6, fbm(SIZE, 305, 5, 3))
	base = mix(base, (40, 38, 50), seam * 0.85)
	crack = cracks(SIZE, 26, 307, 1.4)
	base = mix(base, (34, 32, 42), crack * 0.75)
	lichen = smooth(0.66, 0.78, fbm(SIZE, 308, 7, 5))
	base = mix(base, (176, 168, 122), lichen * 0.45)
	moss = smooth(0.6, 0.75, fbm(SIZE, 309, 4, 5))
	green = np.array((72, 120, 78)) * (0.7 + fbm(SIZE, 310, 30, 3) * 0.6)[..., None]
	base = base * (1 - moss[..., None] * 0.7) + green * moss[..., None] * 0.7
	relief = height * 1.6 + grain * 0.45 - seam * 0.5 - crack * 0.4 + moss * 0.2
	save("rock", base)
	save("rock_n", normal_map(relief, 2.8), normal=True)


def streaks(seed, across, along):
	"""Шум, витягнутий по вертикалі: across — частота впоперек, along — вздовж."""
	rng = np.random.default_rng(seed)
	white = rng.standard_normal((SIZE, SIZE))
	fy = np.fft.fftfreq(SIZE)[:, None] * SIZE
	fx = np.fft.fftfreq(SIZE)[None, :] * SIZE
	out = np.real(np.fft.ifft2(np.fft.fft2(white) * np.exp(-((fx / across) ** 2 + (fy / along) ** 2))))
	out -= out.min()
	return out / out.max()


def bark():
	"""Старе дерево: поздовжні борозни."""
	ridges = streaks(21, 26, 3)
	warp = ((fbm(SIZE, 22, 4, 3) - 0.5) * 46).astype(int)
	yy, xx = np.mgrid[0:SIZE, 0:SIZE]
	ridges = ridges[yy, (xx + warp) % SIZE]
	ridges = smooth(0.25, 0.75, ridges)
	grain = streaks(23, 90, 12)
	furrow = 1.0 - smooth(0.12, 0.42, ridges)
	base = mix(np.tile(np.array((96, 64, 44), dtype=float), (SIZE, SIZE, 1)), (160, 118, 74), ridges)
	base = base * (0.72 + grain * 0.55)[..., None]
	base = mix(base, (36, 22, 20), furrow * 0.9)
	lichen = smooth(0.66, 0.82, fbm(SIZE, 24, 5, 5))
	base = mix(base, (104, 142, 100), lichen * 0.5)
	save("bark", base)
	save("bark_n", normal_map(ridges + grain * 0.2 - furrow * 0.3, 3.4), normal=True)


def seal():
	"""Печать посеред тронної зали: кільця, руни й заплющене-розплющене око."""
	big = 2048
	img = Image.new("L", (big, big), 0)
	draw = ImageDraw.Draw(img)
	c = big / 2

	def ring(r, w, value=255):
		draw.ellipse([c - r, c - r, c + r, c + r], outline=value, width=w)

	ring(1000, 18)
	ring(955, 6)
	ring(770, 12)
	ring(735, 4)
	ring(500, 8)
	glyphs = [
		[[0, -1, 0, 1], [0, 1, 0.55, 0.45], [0, 0.35, 0.55, -0.2]],
		[[-0.45, -1, -0.45, 1], [-0.45, 1, 0.45, 0.4], [-0.45, 0.2, 0.45, -1]],
		[[0, -1, 0, 1], [0, 0.1, -0.55, 0.9], [0, 0.1, 0.55, 0.9]],
		[[-0.45, -1, 0.45, 1], [0.45, -1, -0.45, 1], [-0.45, -1, -0.45, 1]],
		[[0, -1, 0.55, 0], [0.55, 0, 0, 1], [0, 1, -0.55, 0], [-0.55, 0, 0, -1]],
	]
	for i in range(24):
		a = math.tau * i / 24
		cx, cy = c + math.sin(a) * 862, c - math.cos(a) * 862
		ca, sa = math.cos(a), math.sin(a)
		for x0, y0, x1, y1 in glyphs[(i * 3) % len(glyphs)]:
			pts = []
			for x, y in ((x0, y0), (x1, y1)):
				x, y = x * 55, -y * 55
				pts.append((cx + x * ca - y * sa, cy + x * sa + y * ca))
			draw.line(pts, fill=255, width=16)
	# Промені від ока до кола.
	for i in range(16):
		a = math.tau * (i + 0.5) / 16
		draw.line([(c + math.sin(a) * 520, c - math.cos(a) * 520), (c + math.sin(a) * 715, c - math.cos(a) * 715)], fill=200, width=10)
		x, y = c + math.sin(a) * 640, c - math.cos(a) * 640
		draw.ellipse([x - 20, y - 20, x + 20, y + 20], outline=230, width=8)
	# Око: дві дуги, райдужка, зіниця, вії вниз.
	lid = []
	for i in range(61):
		t = i / 60 * 2 - 1
		lid.append((c + t * 430, c - (1 - t * t) * 230))
	low = [(x, 2 * c - y) for x, y in lid]
	draw.line(lid, fill=255, width=26, joint="curve")
	draw.line(low, fill=255, width=26, joint="curve")
	ring(175, 22)
	ring(120, 6)
	draw.ellipse([c - 38, c - 130, c + 38, c + 130], fill=255)
	for i in range(1, 12):
		x, y = low[i * 5]
		t = i * 5 / 60 * 2 - 1
		draw.line([(x, y), (x + t * 60, y + 110)], fill=235, width=14)
	img = img.resize((1024, 1024), Image.LANCZOS)
	glow = img.filter(ImageFilter.GaussianBlur(14))
	sharp = np.asarray(img, dtype=float) / 255
	soft = np.asarray(glow, dtype=float) / 255
	wear = 0.72 + fbm(1024, 33, 10, 4) * 0.28
	alpha = np.clip(sharp * wear + soft * 0.75, 0, 1)
	color = np.zeros((1024, 1024, 4))
	color[..., 0] = 110 + sharp * 120
	color[..., 1] = 255
	color[..., 2] = 205 + sharp * 40
	color[..., 3] = alpha * 255
	save("seal", color, alpha=True)


def door():
	"""Дві стулки брами на одній картинці: ліва половина — ліва стулка.
	Кована деревина, залізні пояси, золоті рами, руни й велике око навпіл."""
	n = 1024
	half = n // 2
	yy, xx = np.mgrid[0:n, 0:n].astype(float)
	grain = np.asarray(Image.fromarray((streaks(401, 90, 8) * 255).astype(np.uint8)).resize((n, n), Image.BICUBIC), dtype=float) / 255
	wide = np.asarray(Image.fromarray((fbm(SIZE, 402, 3, 4) * 255).astype(np.uint8)).resize((n, n), Image.BICUBIC), dtype=float) / 255
	plank = (xx % 85.3) / 85.3
	gap = 1.0 - smooth(0.0, 0.06, np.minimum(plank, 1 - plank))
	tone = np.sin((xx // 85.3) * 12.9) * 0.5 + 0.5
	base = mix(np.tile(np.array((58, 36, 40), dtype=float), (n, n, 1)), (104, 66, 48), tone)
	base = base * (0.65 + grain * 0.7)[..., None] * (0.85 + wide * 0.3)[..., None]
	base = mix(base, (20, 12, 16), gap * 0.9)
	height = grain * 0.25 - gap * 0.7

	def layer():
		img = Image.new("L", (n, n), 0)
		return img, ImageDraw.Draw(img)

	def array(img, blur=0.0):
		if blur:
			img = img.filter(ImageFilter.GaussianBlur(blur))
		return np.asarray(img, dtype=float) / 255

	iron_img, iron = layer()
	gold_img, gold = layer()
	carve_img, carve = layer()
	rivet_img, rivet = layer()
	for left in (0, half):
		# Залізні пояси.
		for y in (70, 360, 700, 950):
			iron.rectangle([left, y - 30, left + half, y + 30], fill=255)
			for k in range(9):
				x = left + 34 + k * 56
				rivet.ellipse([x - 13, y - 13, x + 13, y + 13], fill=255)
		# Золота рама стулки.
		gold.rectangle([left + 10, 10, left + half - 10, n - 10], outline=255, width=14)
		gold.rectangle([left + 34, 34, left + half - 34, n - 34], outline=255, width=5)
		# Коріння-плетиво в нижній частині.
		cx = left + half / 2
		for k in range(4):
			r = 40 + k * 34
			gold.arc([cx - r, 825 - r * 0.8, cx + r, 825 + r * 0.8], 200 + k * 40, 520 + k * 25, fill=255, width=9)
		gold.ellipse([cx - 22, 803, cx + 22, 847], outline=255, width=9)
		# Руни стовпчиком ближче до стику.
		rx = half - 92 if left == 0 else half + 92
		for k in range(4):
			cy = 440 + k * 62
			shapes = [[(0, -24), (0, 24)], [(0, -24), (18, -6)], [(0, 2), (18, 20)]] if k % 2 == 0 else \
				[[(-16, -24), (16, 24)], [(16, -24), (-16, 24)], [(-16, -24), (-16, 24)]]
			for a, b in shapes:
				carve.line([(rx + a[0], cy + a[1]), (rx + b[0], cy + b[1])], fill=255, width=9)
	# Око через обидві стулки.
	c, ey = half, 215
	upper = [(c + t / 40 * 390, ey - (1 - (t / 40) ** 2) * 115) for t in range(-40, 41)]
	lower = [(x, 2 * ey - y) for x, y in upper]
	gold.line(upper, fill=255, width=20, joint="curve")
	gold.line(lower, fill=255, width=20, joint="curve")
	gold.ellipse([c - 92, ey - 92, c + 92, ey + 92], outline=255, width=16)
	carve.ellipse([c - 62, ey - 62, c + 62, ey + 62], outline=255, width=12)
	carve.ellipse([c - 17, ey - 66, c + 17, ey + 66], fill=255)
	for i in range(1, 12):
		x, y = lower[i * 7 - 2]
		t = (i * 7 - 2) / 40 - 1
		gold.line([(x, y + 6), (x + t * 40, y + 62)], fill=255, width=9)

	iron_a = array(iron_img, 1.5)
	rivet_a = array(rivet_img, 3.0)
	gold_a = array(gold_img, 1.0)
	carve_a = array(carve_img, 1.0)
	noise_big = np.asarray(Image.fromarray((fbm(SIZE, 403, 12, 4) * 255).astype(np.uint8)).resize((n, n), Image.BICUBIC), dtype=float) / 255
	metal = np.array((70, 68, 82)) * (0.7 + noise_big * 0.6)[..., None]
	base = base * (1 - iron_a[..., None]) + metal * iron_a[..., None]
	edge = np.clip(array(iron_img, 4.0) - np.roll(array(iron_img, 4.0), 6, 0), -1, 1)
	base = base + edge[..., None] * 90
	shine = np.clip(rivet_a - np.roll(rivet_a, (5, 5), (0, 1)), 0, 1)
	base = base * (1 - rivet_a[..., None]) + np.array((126, 118, 128)) * rivet_a[..., None]
	base = base + shine[..., None] * 110
	yellow = np.array((214, 160, 62)) * (0.65 + noise_big * 0.7)[..., None]
	drop = np.clip(np.roll(gold_a, (5, 5), (0, 1)) - gold_a, 0, 1)
	base = base * (1 - drop[..., None] * 0.6)
	base = base * (1 - gold_a[..., None]) + yellow * gold_a[..., None]
	base = base + np.clip(gold_a - np.roll(gold_a, (4, 4), (0, 1)), 0, 1)[..., None] * 60
	base = mix(base, (18, 40, 40), carve_a * 0.85)
	height = height + iron_a * 0.8 + rivet_a * 1.2 + gold_a * 1.0 - carve_a * 0.9
	save("door", base)
	save("door_n", normal_map(height, 3.0), normal=True)
	# Сяйво різьби: окремою картинкою поверх стулок.
	glow = np.zeros((n, n, 4))
	glow[..., 0] = 90 + carve_a * 130
	glow[..., 1] = 255
	glow[..., 2] = 215
	glow[..., 3] = np.clip(carve_a * 0.95 + array(carve_img, 12.0) * 0.9, 0, 1) * 255
	save("door_glow", glow, alpha=True)


def spots():
	n = 128
	yy, xx = np.mgrid[0:n, 0:n].astype(float)
	r = np.sqrt((xx - n / 2 + 0.5) ** 2 + (yy - n / 2 + 0.5) ** 2) / (n / 2)
	alpha = np.clip(1 - r, 0, 1) ** 1.8
	out = np.full((n, n, 4), 255.0)
	out[..., 3] = alpha * 255
	save("glow_spot", out, alpha=True)
	h, w = 256, 64
	yy, xx = np.mgrid[0:h, 0:w].astype(float)
	v = yy / h
	streak = 0.55 + 0.45 * noise(w, 9, 71, h)
	side = np.sin(np.clip(xx / (w - 1), 0, 1) * math.pi)
	alpha = smooth(0.0, 0.25, v) * (1 - smooth(0.55, 1.0, v)) * streak * (0.6 + 0.4 * side)
	out = np.full((h, w, 4), 255.0)
	out[..., 3] = np.clip(alpha, 0, 1) * 255
	save("shaft", out, alpha=True)


if __name__ == "__main__":
	os.makedirs(OUT, exist_ok=True)
	flagstones()
	wall_blocks()
	rock()
	earth()
	bark()
	seal()
	door()
	spots()
	print("готово:", OUT)
