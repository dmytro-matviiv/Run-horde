extends Node

## Системна кнопка «назад» на телефоні й Esc — одна дія на всю гру:
##  1) верхнє вікно закривається саме (ловить ui_cancel першим);
##  2) у світі й данжі без вікон відкривається пауза;
##  3) екран будівлі поверх міста закривається, і герой стоїть, де стояв;
##  4) у головне меню ця кнопка не веде ніколи — туди лише кнопки на екрані.
## Гру вона закриває тільки з головного меню (application/config/quit_on_go_back вимкнено).

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.go_back_requested.connect(press, CONNECT_DEFERRED)

## Системна «назад»: проганяється по вікнах як Esc; якщо ніхто не взяв і це головне меню — вихід.
func press() -> void:
	# Під екраном завантаження натиск дістався б сцені, яку вже замінюють.
	if SceneLoader.is_busy():
		return
	var root := get_tree().root
	var down := InputEventAction.new()
	down.action = &"ui_cancel"
	down.pressed = true
	root.push_input(down)
	var used := root.is_input_handled()
	var up := InputEventAction.new()
	up.action = &"ui_cancel"
	up.pressed = false
	root.push_input(up)
	var scene := get_tree().current_scene
	if not used and scene != null and scene.scene_file_path == GameState.MAIN_MENU_SCENE:
		get_tree().quit()

## Сюди доходить лише те, чого не взяло жодне вікно (цей вузол — перший в автозавантаженні,
## тож чує ввід останнім): закрити екран будівлі, відкритий поверх міста.
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	var host := GameState.overlay_host
	if is_instance_valid(host) and host.call("has_screen"):
		get_viewport().set_input_as_handled()
		GameState.return_from_ui()
