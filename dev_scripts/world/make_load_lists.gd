extends Node

## Складає для великої сцени два списки для SceneLoader:
##   P — «чисті» ресурси (моделі, текстури, звуки без жодного скрипту): безпечно вантажити у фонових потоках;
##   S — скрипти й сцени зі скриптами: лише в головному потоці, по черзі. Їх компіляція у двох
##       потоках одночасно завішує Godot назавжди.
##
## Запускає make_load_lists.py (по одній сцені за процес, щоб кеш інших не заважав) і складає
## з результатів scripts/autoload/load_lists.gd.

var _classes := {}
var _seen := {}
var _scripted := {}
var _order: Array[String] = []
var _preload := RegEx.create_from_string("(?:preload\\s*\\(|^\\s*extends)\\s*[\"']([^\"']+)[\"']")

func _ready() -> void:
	var scene := ""
	var out := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("scene="):
			scene = arg.trim_prefix("scene=")
		elif arg.begins_with("out="):
			out = arg.trim_prefix("out=")
	for info: Dictionary in ProjectSettings.get_global_class_list():
		_classes[String(info["class"])] = String(info["path"])
	_walk(scene)
	# Лишаємо тільки те, що сцена справді тягне за собою під час звичайного завантаження.
	var loaded := load(scene)
	var lines := PackedStringArray()
	var pure := 0
	for path: String in _order:
		if path != scene and ResourceLoader.has_cached(path):
			var scripted: bool = _scripted.get(path, false)
			pure += 0 if scripted else 1
			lines.append(("S " if scripted else "P ") + path)
	var file := FileAccess.open(out, FileAccess.WRITE)
	file.store_string("\n".join(lines) + "\n")
	file.close()
	print("LISTS ", scene.get_file(), ": знайдено ", _order.size(), ", у фонові потоки ", pure, ", по черзі ", lines.size() - pure, " (сцена ", loaded != null, ")")
	get_tree().quit()

## Обхід залежностей: спершу діти, потім сам ресурс. Повертає, чи є десь усередині скрипт.
func _walk(path: String) -> bool:
	if _seen.has(path):
		return _scripted.get(path, false)
	_seen[path] = true
	var scripted := path.ends_with(".gd")
	for dependency: String in _dependencies(path):
		if _walk(dependency):
			scripted = true
	_scripted[path] = scripted
	_order.append(path)
	return scripted

func _dependencies(path: String) -> Array[String]:
	var result: Array[String] = []
	if path.ends_with(".gd"):
		var source := _without_comments(FileAccess.get_file_as_string(path))
		for line: String in source.split("\n"):
			var found := _preload.search(line)
			if found != null:
				var target := found.get_string(1)
				if not target.begins_with("res://"):
					target = path.get_base_dir().path_join(target)
				result.append(target)
		for name: String in _classes:
			if String(_classes[name]) != path and RegEx.create_from_string("\\b%s\\b" % name).search(source) != null:
				result.append(String(_classes[name]))
		return result
	for dependency: String in ResourceLoader.get_dependencies(path):
		var parts := dependency.split("::")
		for i in range(parts.size() - 1, -1, -1):
			if parts[i].begins_with("res://"):
				result.append(parts[i])
				break
	return result

func _without_comments(source: String) -> String:
	var lines := PackedStringArray()
	for line: String in source.split("\n"):
		var quote := ""
		var cut := line.length()
		var i := 0
		while i < line.length():
			var c := line[i]
			if quote != "":
				if c == "\\":
					i += 1
				elif c == quote:
					quote = ""
			elif c == "\"" or c == "'":
				quote = c
			elif c == "#":
				cut = i
				break
			i += 1
		lines.append(line.substr(0, cut))
	return "\n".join(lines)
