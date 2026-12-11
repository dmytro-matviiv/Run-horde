class_name PerfBench
extends CanvasLayer

## ТЕСТ ШВИДКОСТІ НА САМОМУ ТЕЛЕФОНІ (два дотики по лічильнику FPS). Почергово ховає частини
## картинки й міряє кадри — з таблиці видно, що саме найдорожче на цьому пристрої. Знімок екрана
## з таблицею — усе, що треба, щоб оптимізувати далі. Гру після тесту повертає як було.

const SETTLE := 0.8
const MEASURE := 2.2

var _status: Label
var _hidden: Array = []

func start() -> void:
	layer = 121
	process_mode = Node.PROCESS_MODE_ALWAYS
	_status = Label.new()
	_status.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_status.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_status.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_status.position.y -= 40
	_status.add_theme_font_size_override("font_size", 22)
	_status.add_theme_color_override("font_color", Color(1.0, 0.9, 0.4))
	_status.add_theme_color_override("font_outline_color", Color.BLACK)
	_status.add_theme_constant_override("outline_size", 8)
	add_child(_status)
	_run()

func _run() -> void:
	PerfSettings.benching = true
	var old_cap := Engine.max_fps
	var old_scale := get_tree().root.scaling_3d_scale
	Engine.max_fps = 0
	var cases := [
		["Усе як є", func() -> void: pass],
		["Без землі", _hide_named.bind(["Terrain"])],
		["Без будівель і міста", _hide_named.bind(["Town", "TownDetail"])],
		["Без рослин і декору (партії)", _hide_class.bind("MultiMeshInstance3D")],
		["Без жителів, тварин і ворогів", _hide_living],
		["Без героя", _hide_hero],
		["Без частинок і вогню", _hide_particles],
		["Без інтерфейсу", _hide_hud],
		["3D у роздільності 30%", func() -> void: get_tree().root.scaling_3d_scale = 0.3],
	]
	var rows: Array = []
	for i in cases.size():
		_status.text = Loc.t("Тест швидкості %d з %d: %s… (не ходіть)") % [i + 1, cases.size(), Loc.t(cases[i][0])]
		(cases[i][1] as Callable).call()
		await _wait(SETTLE)
		rows.append([cases[i][0], await _measure()])
		_restore()
		get_tree().root.scaling_3d_scale = old_scale
	Engine.max_fps = old_cap
	PerfSettings.benching = false
	_show(rows, old_scale)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func _measure() -> float:
	var start_usec := Time.get_ticks_usec()
	var frames := 0
	while Time.get_ticks_usec() - start_usec < MEASURE * 1000000.0:
		await get_tree().process_frame
		frames += 1
	return frames / ((Time.get_ticks_usec() - start_usec) / 1000000.0)

func _hide(node: Node) -> void:
	if node != null and "visible" in node and node.visible:
		node.visible = false
		_hidden.append(node)

func _restore() -> void:
	for node: Variant in _hidden:
		if is_instance_valid(node):
			node.visible = true
	_hidden.clear()

func _scene() -> Node:
	return get_tree().current_scene

func _hide_named(names: Array) -> void:
	for n: String in names:
		for node: Node in _scene().find_children(n, "Node3D", true, false):
			_hide(node)

func _hide_class(kind: String) -> void:
	for node: Node in _scene().find_children("*", kind, true, false):
		_hide(node)

func _hide_living() -> void:
	for n: String in ["Townsfolk", "Fauna", "Enemies", "Quests"]:
		_hide(_scene().get_node_or_null(n))
	for node: Node in _scene().find_children("Npc_*", "Node3D", true, false):
		_hide(node)
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		_hide(node)

func _hide_hero() -> void:
	var player := _scene().get_node_or_null("Player")
	if player != null:
		for child: Node in player.get_children():
			if child is Node3D and not child is Camera3D and not child is CollisionShape3D:
				_hide(child)

func _hide_particles() -> void:
	_hide_class("CPUParticles3D")
	_hide_class("GPUParticles3D")

func _hide_hud() -> void:
	for node: Node in _scene().find_children("*", "CanvasLayer", true, false):
		_hide(node)

func _show(rows: Array, scale_used: float) -> void:
	_status.queue_free()
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.05, 0.08, 0.94)
	box.set_corner_radius_all(10)
	box.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", box)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	panel.add_child(column)
	var base: float = rows[0][1]
	var window := DisplayServer.window_get_size()
	var lines := PackedStringArray([
		Loc.t("ТЕСТ ШВИДКОСТІ — зробіть знімок екрана"),
		Loc.t("%s • %s • екран %dx%d %.0f Гц • %s, 3D %d%%") % [RenderingServer.get_video_adapter_name(),
			"OpenGL" if PerfSettings.is_compatibility() else "Vulkan", window.x, window.y,
			DisplayServer.screen_get_refresh_rate(), Loc.t(PerfSettings.get_quality_title()), roundi(scale_used * 100.0)],
		"",
	])
	for row: Array in rows:
		var gain: float = float(row[1]) - base
		lines.append(Loc.t("%s: %.0f FPS (%.1f мс)%s") % [Loc.t(row[0]), row[1], 1000.0 / maxf(row[1], 0.1),
			"" if row == rows[0] else "   %+.0f" % gain])
	var text := Label.new()
	text.text = "\n".join(lines)
	text.add_theme_font_size_override("font_size", 18)
	text.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	column.add_child(text)
	var close := Button.new()
	close.text = "Закрити"
	close.custom_minimum_size = Vector2(0, 48)
	close.pressed.connect(queue_free)
	column.add_child(close)
