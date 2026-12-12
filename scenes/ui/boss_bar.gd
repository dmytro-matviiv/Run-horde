extends VBoxContainer
class_name BossBar

## ВЕЛИКА СМУГА БОСА угорі посередині екрана: ім'я з черепами з боків, широка
## смуга здоров'я й тонкий «слід» втраченого здоров'я, що наздоганяє смугу.
## Показується, поки бос б'ється з героєм.

const WIDTH := 440.0
const HEIGHT := 18.0
const TRAIL_SPEED := 0.35   # частка смуги за секунду

var _name: Label
var _bar: ProgressBar
var _trail: ProgressBar
var _ticks: Control
var _shown: Object

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 3)
	anchor_left = 0.5
	anchor_right = 0.5
	offset_left = -WIDTH * 0.5
	offset_right = WIDTH * 0.5
	offset_top = 50.0
	_name = Label.new()
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.hud_text(_name, 20, UiTheme.HEADING)
	_name.add_theme_constant_override("outline_size", 7)
	add_child(_name)
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(WIDTH, HEIGHT + 6)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	var frame := Panel.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.09, 0.05, 0.07, 0.92)
	box.border_color = Color(0.93, 0.7, 0.3)
	box.set_border_width_all(2)
	box.set_corner_radius_all(9)
	box.shadow_color = Color(0, 0, 0, 0.45)
	box.shadow_size = 6
	frame.add_theme_stylebox_override("panel", box)
	frame.size = holder.custom_minimum_size
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(frame)
	_trail = _fill(Color(1.0, 0.82, 0.45))
	holder.add_child(_trail)
	_bar = _fill(Color(0.86, 0.14, 0.17))
	holder.add_child(_bar)
	_ticks = Control.new()
	_ticks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(_ticks)
	visible = false

func _fill(color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.position = Vector2(3, 3)
	bar.size = Vector2(WIDTH - 6, HEIGHT)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = color.lightened(0.35)
	box.border_width_top = 3
	box.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("fill", box)
	bar.max_value = 1.0
	bar.step = 0.0
	bar.value = 1.0
	return bar

## Бос, якого показувати (null — сховати).
func watch(enemy: Enemy3D) -> void:
	if enemy == null:
		visible = false
		_shown = null
		return
	var share := clampf(enemy.current_hp / maxf(enemy.max_hp, 1.0), 0.0, 1.0)
	if _shown != enemy:
		_shown = enemy
		_name.text = Loc.t(enemy.display_name)
		_trail.value = share
		_mark_phases(enemy)
	visible = true
	_bar.value = share

## Позначки фаз: на цих рубежах бос змінює тактику.
func _mark_phases(enemy: Enemy3D) -> void:
	for tick in _ticks.get_children():
		tick.queue_free()
	if enemy.phases == null:
		return
	for threshold: float in enemy.definition.get("phase_thresholds", BossPhases.THRESHOLDS):
		var tick := ColorRect.new()
		tick.color = Color(1.0, 0.9, 0.6, 0.85)
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tick.size = Vector2(2, HEIGHT)
		tick.position = Vector2(3.0 + (WIDTH - 6.0) * threshold - 1.0, 3.0)
		_ticks.add_child(tick)

func _process(delta: float) -> void:
	if visible and _trail.value > _bar.value:
		_trail.value = maxf(_trail.value - TRAIL_SPEED * delta, _bar.value)
