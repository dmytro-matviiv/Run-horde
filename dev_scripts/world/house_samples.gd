extends RefCounted

## Зразки будинків для галереї (house_gallery.gd): різні форми, поверхи, дахи й палітри.

static func sets(name: String) -> Array:
	if name == "palettes":
		return _palettes()
	return _basic()

static func _blk(x: int, z: int, w: int, d: int, f: int, extra: Dictionary = {}) -> Dictionary:
	var b := {"x": x, "z": z, "w": w, "d": d, "f": f}
	b.merge(extra)
	return b

static func _basic() -> Array:
	return [
		{"spec": {"name": "cottage", "blocks": [_blk(0, 0, 2, 2, 1)], "base": "stone", "chimney": 1, "seed": 1, "vines": 0.6},
			"pal": {"roof": "terracotta", "wall": "cream", "stone": "warm"}},
		{"spec": {"name": "narrow3", "blocks": [_blk(0, 0, 2, 3, 3)], "base": "stone", "upper": "grid", "chimney": 1, "seed": 2},
			"pal": {"roof": "blue", "wall": "ochre", "stone": "grey"}},
		{"spec": {"name": "wide", "blocks": [_blk(0, 0, 4, 2, 2)], "base": "stone", "upper": "plaster", "porch": true, "chimney": 2, "seed": 3, "windows": 0.8},
			"pal": {"roof": "red", "wall": "peach", "stone": "warm"}},
		{"spec": {"name": "Lshape", "blocks": [_blk(0, 0, 3, 2, 2), _blk(0, -3, 2, 3, 2, {"attach": 0})], "base": "stone", "upper": "grid", "chimney": 1, "seed": 4},
			"pal": {"roof": "brown", "wall": "white", "stone": "cool"}},
		{"spec": {"name": "tower", "blocks": [_blk(0, 0, 2, 2, 3, {"roof": "tower"})], "base": "stone", "upper": "stone", "seed": 5, "windows": 0.4},
			"pal": {"roof": "green", "stone": "cool"}},
		{"spec": {"name": "tavern", "blocks": [_blk(0, 0, 4, 2, 2), _blk(1, 2, 2, 2, 2, {"attach": 2})], "base": "stone", "upper": "grid", "porch": true, "chimney": 2, "seed": 6, "balcony": [1, 2, 0]},
			"pal": {"roof": "terracotta", "wall": "cream", "stone": "warm", "wood": "dark"}},
		{"spec": {"name": "shop", "blocks": [_blk(0, 0, 3, 2, 2)], "base": "plaster", "upper": "grid", "shop": true, "chimney": 1, "seed": 7, "door": [1, 1, 0]},
			"pal": {"roof": "orange", "wall": "sage", "stone": "grey"}},
		{"spec": {"name": "hall", "blocks": [_blk(0, 0, 5, 3, 2)], "base": "stone", "upper": "plaster", "chimney": 2, "seed": 8, "windows": 0.9},
			"pal": {"roof": "slate", "wall": "sand", "stone": "grey"}},
		{"spec": {"name": "long", "blocks": [_blk(0, 0, 2, 4, 2)], "base": "plaster", "upper": "grid", "chimney": 1, "seed": 9},
			"pal": {"roof": "red", "wall": "blue", "stone": "grey"}},
		{"spec": {"name": "manor", "blocks": [_blk(0, 0, 3, 3, 3)], "base": "stone", "upper": "plaster", "porch": true, "chimney": 2, "seed": 10, "windows": 0.8},
			"pal": {"roof": "terracotta", "wall": "pink", "stone": "rose"}},
		{"spec": {"name": "hut", "blocks": [_blk(0, 0, 2, 2, 2)], "base": "plaster", "upper": "plaster", "chimney": 1, "seed": 11, "vines": 1.0},
			"pal": {"roof": "green", "wall": "ochre", "wood": "light"}},
		{"spec": {"name": "inn", "blocks": [_blk(0, 0, 3, 3, 2), _blk(3, 0, 2, 2, 1, {"attach": 3, "ridge": "z"})], "base": "stone", "upper": "grid", "chimney": 1, "seed": 12},
			"pal": {"roof": "orange", "wall": "white", "stone": "warm", "wood": "dark"}},
	]

static func _palettes() -> Array:
	var items: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var Pal = load("res://dev_scripts/world/house_palette.gd")
	for n in 12:
		var spec: Dictionary = _basic()[n % 12].spec.duplicate(true)
		items.append({"spec": spec, "pal": Pal.random_palette(rng)})
	return items
