extends Node

## Усі скрипти, сцени й шейдери гри мають читатися (без вікна).

const ROOTS := ["res://scripts", "res://scenes", "res://dev_scripts/world", "res://dev_scripts/perf"]

func _ready() -> void:
	var files: Array[String] = []
	for root: String in ROOTS:
		_collect(root, files)
	var bad := 0
	for path: String in files:
		var resource := ResourceLoader.load(path)
		var ok := resource != null
		if resource is GDScript:
			ok = (resource as GDScript).can_instantiate()
		if not ok:
			bad += 1
			print("PARSE: ПОМИЛКА ", path)
	print("PARSE: перевірено ", files.size(), ", помилок ", bad)
	get_tree().quit(1 if bad > 0 else 0)

func _collect(dir: String, into: Array[String]) -> void:
	for sub: String in DirAccess.get_directories_at(dir):
		_collect(dir.path_join(sub), into)
	for file: String in DirAccess.get_files_at(dir):
		if file.get_extension() in ["gd", "tscn", "scn", "gdshader"]:
			into.append(dir.path_join(file))
