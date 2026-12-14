extends "res://scripts/story/modes/story_mode.gd"

## ЕПІЛОГ на площі: статуя тріскає, Святослав сходить з постаменту, стара Лада
## обіймає, могила з тіньовою стрілою, титри — і тріщить ще одна печать.

var _left := 1.5
var _running := false

func start() -> void:
	pass

func busy() -> bool:
	return _running

func _process(delta: float) -> void:
	if _running or finished:
		return
	_left -= delta
	if _left > 0.0 or get_tree().paused:
		return
	_running = true
	_play()

func _play() -> void:
	var statue: Node3D = story.statue
	var base := statue.global_position
	var forward := statue.global_basis.z
	var front := base + forward * 2.6
	front.y = story.streamer.height_at(front.x, front.z)
	player.global_position = base + forward * 6.0
	player.global_position.y = story.streamer.height_at(player.global_position.x, player.global_position.z) + 0.1
	player.story_face(base)
	story.call("_moment_begin")
	var cine: Cinematic = story.cine
	cine.set_fade(1.0)
	cine.shot(base + forward * 7.0 + Vector3(2.5, 3.0, 0), base + Vector3.UP * 2.6, base + forward * 4.6 + Vector3(1.2, 2.4, 0), base + Vector3.UP * 2.7, 6.0, 44.0)
	await cine.fade(0.0, 1.4)
	await cine.wait(1.0)
	await cine.say("aft_quiet")
	AudioManager.play(&"stone_break", -1.0, 2.0, 0.6)
	cine.shake(0.15, 1.4)
	Fx.puff(self, base + Vector3.UP * 2.4, Color(0.75, 0.76, 0.8), 2.4, 1.0)
	await cine.wait(1.2)
	AudioManager.play(&"stone_break", -1.0, 6.0, 0.8)
	cine.shake(0.3, 1.0)
	Fx.puff(self, base + Vector3.UP * 2.0, Color(0.75, 0.76, 0.8), 3.6, 1.4)
	# Камінь осипається: замість статуї на постаменті — жива людина.
	var old := statue.get_node_or_null(^"Body") as Node3D
	var top := old.global_position if old != null else base + Vector3.UP * 1.1
	if old != null:
		old.visible = false
	var sviat := StoryActor.new()
	sviat.setup(StoryCast.build("sviat"), 1.9)
	add_child(sviat)
	sviat.global_position = top
	sviat.face(player.global_position, true)
	sviat.play("Idle_Shield")
	await cine.wait(1.4)
	var down := sviat.create_tween()
	down.tween_property(sviat, "global_position", front, 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	await cine.wait(1.2)
	AudioManager.play(&"slam", -1.0, -4.0, 0.9)
	Fx.puff(self, front + Vector3.UP * 0.2, Color(0.6, 0.55, 0.45), 1.8, 0.6)
	cine.shot(front + forward * 3.2 + Vector3(1.4, 1.8, 0), front + Vector3.UP * 1.5, front + forward * 2.4 + Vector3(0.8, 1.7, 0), front + Vector3.UP * 1.55, 6.0, 40.0)
	await cine.say("aft_sviat1")
	await cine.say("aft_hero1")
	await cine.say("aft_sviat2")
	# Лада.
	var side := Vector3(forward.z, 0.0, -forward.x)
	var lada := StoryActor.new()
	lada.setup(StoryCast.build("old_lada"), 1.75)
	add_child(lada)
	lada.global_position = front + side * 5.0
	lada.global_position.y = story.streamer.height_at(lada.global_position.x, lada.global_position.z)
	var meet := front + side * 1.3
	meet.y = story.streamer.height_at(meet.x, meet.z)
	lada.walk_to(meet, 2.0, "Walk")
	cine.shot(front + forward * 4.6 + side * 2.0 + Vector3.UP * 2.1, front + side * 1.2 + Vector3.UP * 1.3,
		front + forward * 3.4 + side * 1.2 + Vector3.UP * 1.9, front + side * 0.7 + Vector3.UP * 1.4, 8.0, 44.0)
	await cine.wait(2.4)
	lada.face(front, true)
	sviat.face(meet)
	await cine.say("aft_lada1")
	await cine.say("aft_sviat3")
	await cine.say("aft_lada2")
	# Могила Северина.
	var grave: Vector3 = story.grave_point()
	cine.shot(grave + Vector3(1.6, 1.8, 2.8), grave + Vector3.UP * 0.6, grave + Vector3(0.6, 1.2, 1.7), grave + Vector3.UP * 0.7, 9.0, 42.0)
	await cine.say("aft_hero2")
	await cine.say("aft_forgive" if String(Story.flags().get("severyn", "")) == "forgive" else "aft_silent")
	cine.shot(base + forward * 9.0 + Vector3.UP * 3.0, base + Vector3.UP * 3.0, base + forward * 12.0 + Vector3.UP * 7.0, base + Vector3.UP * 7.0, 12.0, 52.0)
	if String(Story.flags().get("ending", "")) == "name":
		await cine.say("aft_name")
	await cine.title("ПОВІКИ ВІЯ", "Кінець", 3.0)
	await cine.title("Дякуємо, що пройшли цю дорогу", "Святослав · Лада · Северин · і ти", 3.0)
	await cine.fade(1.0, 1.0)
	AudioManager.play(&"stone_break", -1.0, -4.0, 0.5)
	await cine.title("…десь унизу тріснула ще одна печать", "Біля статуї відкрито «Орду»", 3.0)
	lada.queue_free()
	sviat.queue_free()
	Story.flags()["aftermath"] = false
	SaveManager.save_game()
	story.rebuild_statue()
	await cine.fade(0.0, 1.2)
	story.call("_moment_end")
	_running = false
	finished = true
