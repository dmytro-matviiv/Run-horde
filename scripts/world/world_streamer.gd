class_name WorldStreamer
extends Node3D

## ПОТОКОВЕ ПІДВАНТАЖЕННЯ ВІДКРИТОГО СВІТУ.
## Світ 512×512 м порізаний на 16×16 шматків по 32 м (запечені в
## res://assets/world/chunks/c_XX_ZZ.scn: земля, колізія, дерева, будинки).
## Навколо героя тримаємо квадрат шматків: далі за радіус вивантаження —
## вилучаємо. Читання файлів іде в окремому потоці; за один кадр шматок або
## створюється з файлу, або додається в сцену (не разом) — щоб не було ривків.

signal chunk_added(cell: Vector2i, node: Node3D)
signal chunk_removed(cell: Vector2i)

const CHUNK := 32.0
const CELLS := 16
const HALF := 256.0
const DIR := "res://assets/world/chunks/"

## Скільки шматків від героя (по кожній осі) тримаємо: 2 → квадрат 5×5. На радіусі 1 (слабкі
## телефони) додається ще ряд попереду — камера дивиться на північ і бачить туди найдалі.
@export var load_radius := 2
## Далі цього шматки вивантажуються (трохи більше за load_radius — без «моргання»).
@export var unload_radius := 3

var focus: Node3D

var _chunks: Dictionary = {}     # Vector2i -> Node3D
var _pending: Dictionary = {}    # Vector2i -> String
var _built: Dictionary = {}      # Vector2i -> Node3D: створений, чекає наступного кадру
var _timer := 0.0
var _density := 1.0

static func cell_path(cell: Vector2i) -> String:
	return DIR + "c_%02d_%02d.scn" % [cell.x, cell.y]

static func cell_of(pos: Vector3) -> Vector2i:
	return Vector2i(floori((pos.x + HALF) / CHUNK), floori((pos.z + HALF) / CHUNK))

static func cell_origin(cell: Vector2i) -> Vector3:
	return Vector3(-HALF + cell.x * CHUNK, 0.0, -HALF + cell.y * CHUNK)

static func is_valid_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < CELLS and cell.y < CELLS

func _ready() -> void:
	_density = clampf(float(PerfSettings.get_value("decor_density")), 0.2, 1.0)

## Висота землі в точці — з карти висот (працює й там, де шматок ще не завантажено).
func height_at(x: float, z: float) -> float:
	return WorldData.shared().height_at(x, z)

func loaded_cells() -> Array:
	return _chunks.keys()

func is_loaded(cell: Vector2i) -> bool:
	return _chunks.has(cell)

## Чи завантажено квадрат шматків навколо точки (щоб не провалитися крізь землю).
func is_area_ready(pos: Vector3, radius: int = 1) -> bool:
	var c := cell_of(pos)
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var cell := Vector2i(c.x + dx, c.y + dz)
			if is_valid_cell(cell) and ResourceLoader.exists(cell_path(cell)) and not _chunks.has(cell):
				return false
	return true

## Чи є земля під героєм і за margin метрів довкола (щоб не провалитися крізь порожнечу).
func is_ground_ready(pos: Vector3, margin: float) -> bool:
	for dx: float in [-margin, margin]:
		for dz: float in [-margin, margin]:
			var cell := cell_of(pos + Vector3(dx, 0.0, dz))
			if not _chunks.has(cell) and is_valid_cell(cell) and ResourceLoader.exists(cell_path(cell)):
				return false
	return true

func _ahead() -> int:
	return 1 if load_radius <= 1 else 0

## Синхронне завантаження навколо точки — перед появою героя.
func preload_blocking(pos: Vector3, radius: int = 1) -> void:
	var c := cell_of(pos)
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var cell := Vector2i(c.x + dx, c.y + dz)
			if not is_valid_cell(cell) or _chunks.has(cell):
				continue
			var path := cell_path(cell)
			if not ResourceLoader.exists(path):
				continue
			_pending.erase(cell)
			if _built.has(cell):
				(_built[cell] as Node3D).free()
				_built.erase(cell)
			_add_chunk(cell, load(path) as PackedScene)

func _process(delta: float) -> void:
	if focus == null or not is_instance_valid(focus):
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.2
		_refresh()
	_poll()

func _refresh() -> void:
	var center := cell_of(focus.global_position)
	var wanted: Array = []
	for dz in range(-load_radius - _ahead(), load_radius + 1):
		for dx in range(-load_radius, load_radius + 1):
			var cell := Vector2i(center.x + dx, center.y + dz)
			if is_valid_cell(cell) and not _chunks.has(cell) and not _pending.has(cell) and not _built.has(cell):
				wanted.append(cell)
	wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - center).length_squared() < (b - center).length_squared())
	for cell: Vector2i in wanted:
		if _pending.size() >= 4:
			break
		var path := cell_path(cell)
		if not ResourceLoader.exists(path):
			continue
		if ResourceLoader.load_threaded_request(path) == OK:
			_pending[cell] = path
	for cell: Vector2i in _chunks.keys():
		var off := cell - center
		if absi(off.x) > unload_radius or off.y > unload_radius or off.y < -(unload_radius + _ahead()):
			_remove_chunk(cell)

func _poll() -> void:
	for cell: Vector2i in _built:
		var ready_node: Node3D = _built[cell]
		_built.erase(cell)
		_attach(cell, ready_node)
		return
	for cell: Vector2i in _pending.keys():
		var path: String = _pending[cell]
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_pending.erase(cell)
			var scene := ResourceLoader.load_threaded_get(path) as PackedScene
			if scene != null:
				_built[cell] = _create(cell, scene)
				return
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_pending.erase(cell)

func _add_chunk(cell: Vector2i, scene: PackedScene) -> void:
	if scene != null:
		_attach(cell, _create(cell, scene))

func _create(cell: Vector2i, scene: PackedScene) -> Node3D:
	var node := scene.instantiate() as Node3D
	node.name = "Chunk_%d_%d" % [cell.x, cell.y]
	node.position = cell_origin(cell)
	_apply_density(node)
	return node

func _attach(cell: Vector2i, node: Node3D) -> void:
	add_child(node)
	_chunks[cell] = node
	chunk_added.emit(cell, node)

## Створені, але ще не додані шматки не мають батька — звільняємо їх самі.
func _exit_tree() -> void:
	for node: Node3D in _built.values():
		node.free()
	_built.clear()

func _remove_chunk(cell: Vector2i) -> void:
	var node: Node3D = _chunks.get(cell)
	_chunks.erase(cell)
	if node != null:
		node.queue_free()
	chunk_removed.emit(cell)

## Дрібна рослинність на слабших рівнях якості — рідша (останні екземпляри не малюємо).
func _apply_density(node: Node) -> void:
	if _density >= 0.99:
		return
	for child in node.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := child as MultiMeshInstance3D
		if mmi.multimesh == null or not mmi.has_meta(&"density_scaled"):
			continue
		var full: int = mmi.multimesh.instance_count
		mmi.multimesh.visible_instance_count = int(full * _density)
