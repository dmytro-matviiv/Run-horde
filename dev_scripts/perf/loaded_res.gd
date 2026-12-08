extends Node

## ЩО СПРАВДІ ЛЕЖИТЬ У ПАМ'ЯТІ (без вікна): завантажені ресурси по теках і найбільші з них —
## так видно, чи не тягне гра старі моделі або локації, які вже не використовуються.
## -- [dungeon] [list=<частина шляху>]

const KINDS := ["png", "jpg", "jpeg", "webp", "glb", "gltf", "fbx", "obj", "scn", "tscn", "res", "tres", "wav", "ogg", "mp3", "gdshader"]

func _ready() -> void:
	var dungeon := false
	var nothing := false   # лише автозавантажувані скрипти — те, що є вже в головному меню
	var wanted := ""
	for a: String in OS.get_cmdline_user_args():
		if a == "dungeon":
			dungeon = true
		elif a == "none":
			nothing = true
		elif a.begins_with("list="):
			wanted = a.get_slice("=", 1)
	PerfSettings.persist_settings = false
	PerfSettings.auto_quality = false
	PerfSettings.apply_quality(0, false)
	if nothing:
		await get_tree().process_frame
	elif dungeon:
		GameState.dungeon_level = 0
		add_child((load("res://scenes/dungeon/dungeon.tscn") as PackedScene).instantiate())
		for i in 300:
			await get_tree().process_frame
			get_tree().paused = false
	else:
		GameState.town_return_spot = Vector3(0.0, WorldData.shared().height_at(0.0, 80.0), 80.0)
		add_child((load("res://scenes/world/open/open_world.tscn") as PackedScene).instantiate())
		for i in 300:
			await get_tree().process_frame
	var files: Array[String] = []
	_collect("res://", files)
	var folders := {}   # тека -> [кількість, байти]
	var big: Array = []
	for path: String in files:
		if not ResourceLoader.has_cached(path):
			continue
		var size := _size(path)
		var parts := path.trim_prefix("res://").split("/")
		var folder := "/".join(parts.slice(0, mini(3, parts.size() - 1)))
		var row: Array = folders.get(folder, [0, 0])
		row[0] += 1
		row[1] += size
		folders[folder] = row
		big.append([size, path])
		if wanted != "" and path.contains(wanted):
			print("LR+ ", path, " ", size / 1024, " КБ")
	var names := folders.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return folders[a][1] > folders[b][1])
	var total := 0
	for name_: String in names:
		total += int(folders[name_][1])
	print("LR: разом у пам'яті файлів %d, %d МБ (розміри імпортованих)" % [big.size(), total / 1048576])
	for i in mini(names.size(), 30):
		print("LR:   %6d КБ  %4d  %s" % [folders[names[i]][1] / 1024, folders[names[i]][0], names[i]])
	big.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for i in mini(big.size(), 25):
		print("LR:   найбільші: %6d КБ  %s" % [big[i][0] / 1024, big[i][1]])
	get_tree().quit()

## Розмір того, що вантажиться насправді: для імпортованих — файл з .godot/imported.
func _size(path: String) -> int:
	var import := path + ".import"
	if FileAccess.file_exists(import):
		var config := ConfigFile.new()
		if config.load(import) == OK:
			var total := 0
			for key: String in config.get_section_keys("remap"):
				if key.begins_with("path"):
					var target: String = config.get_value("remap", key)
					var f := FileAccess.open(target, FileAccess.READ)
					if f != null:
						total = maxi(total, f.get_length())
			return total
	var file := FileAccess.open(path, FileAccess.READ)
	return file.get_length() if file != null else 0

func _collect(dir: String, into: Array[String]) -> void:
	for sub: String in DirAccess.get_directories_at(dir):
		if dir == "res://" and (sub.begins_with(".") or sub in ["dev_scripts", "android", "builds", "tmp_before_chunks"]):
			continue
		_collect(dir.path_join(sub), into)
	for file: String in DirAccess.get_files_at(dir):
		if file.get_extension() in KINDS:
			into.append(dir.path_join(file))
