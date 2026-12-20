extends Node

## Перевірка титульних карток: кілька палітр, знімки в заданих секундах (DEV).
##   Аргументи після "--": style=<gold|teal|silver> text=<напис> sub=<підпис> len=<с> shots=<с через кому>
var _card: TitleCard
var _style := "gold"
var _length := 4.4
var _shots: Array = [0.5, 1.2, 1.9, 2.6, 3.4]
var _t := 0.0
var _tag := "gold"

func _ready() -> void:
	var text := "РУННА ОРДА"
	var sub := "Пролог · Ніч, яку забули"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("style="):
			_style = arg.substr(6)
		elif arg.begins_with("text="):
			text = arg.substr(5)
		elif arg.begins_with("sub="):
			sub = arg.substr(4)
		elif arg.begins_with("len="):
			_length = float(arg.substr(4))
		elif arg.begins_with("shots="):
			_shots.clear()
			for part: String in arg.substr(6).split(","):
				_shots.append(float(part))
		elif arg.begins_with("lang=en"):
			TranslationServer.set_locale("en")
	_tag = _style + "_" + str(text.length())
	var layer := CanvasLayer.new()
	add_child(layer)
	var back := ColorRect.new()
	back.color = Color.BLACK
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(back)
	_card = TitleCard.new()
	layer.add_child(_card)
	_card.begin(Loc.t(text), Loc.t(sub), _style)

func _process(delta: float) -> void:
	_t += delta
	_card.update(_t, _length)
	if not _shots.is_empty() and _t >= float(_shots[0]):
		var at: float = _shots.pop_front()
		DirAccess.make_dir_recursive_absolute("D:/RuneHorde_work/tmp/cap/title")
		get_viewport().get_texture().get_image().save_png("D:/RuneHorde_work/tmp/cap/title/%s_%d.png" % [_tag, int(at * 10)])
	if _t > _length + 0.3:
		get_tree().quit()
