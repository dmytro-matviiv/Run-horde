extends Node

## Чи компілюються шейдери (без вікна): після компіляції видно список uniform.
## Навмисно зламаний шейдер — контроль, що перевірка справді щось ловить.

const BROKEN := "shader_type spatial;\nuniform float a = 1.0;\nvoid fragment() { ALBEDO = vec3(a) * missing_thing; }\n"

func _ready() -> void:
	var broken := Shader.new()
	broken.code = BROKEN
	print("SH: контроль (зламаний) uniform = ", broken.get_shader_uniform_list().size())
	var files: Array[String] = []
	for root: String in ["res://scenes", "res://scripts", "res://assets"]:
		_collect(root, files)
	var checked := 0
	var bad := 0
	for path: String in files:
		var shader := ResourceLoader.load(path) as Shader
		var declared := _declared(shader.code)
		if declared == 0:
			continue
		checked += 1
		var found := shader.get_shader_uniform_list().size()
		if found == 0:
			bad += 1
			print("SH: НЕ КОМПІЛЮЄТЬСЯ ", path)
		elif path.contains("terrain"):
			print("SH: ", path.get_file(), " uniform ", found, " з ", declared)
	# Шейдер просвічування пишеться з коду.
	var source := StandardMaterial3D.new()
	source.vertex_color_use_as_albedo = true
	source.vertex_color_is_srgb = true
	var made := SeeThrough.convert_material(source)
	var window_uniforms := made.shader.get_shader_uniform_list().size()
	print("SH: просвічування uniform = ", window_uniforms)
	if window_uniforms == 0:
		bad += 1
	print("SH: перевірено ", checked, ", не компілюються ", bad)
	get_tree().quit(1 if bad > 0 else 0)

func _declared(code: String) -> int:
	var count := 0
	for line: String in code.split("\n"):
		var text := line.strip_edges()
		if text.begins_with("uniform ") or text.begins_with("global uniform "):
			if not text.begins_with("global "):
				count += 1
	return count

func _collect(dir: String, into: Array[String]) -> void:
	for sub: String in DirAccess.get_directories_at(dir):
		_collect(dir.path_join(sub), into)
	for file: String in DirAccess.get_files_at(dir):
		if file.get_extension() == "gdshader":
			into.append(dir.path_join(file))
