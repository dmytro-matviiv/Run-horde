extends "res://scripts/story/modes/story_mode.gd"

## БРАМА ПОВІК біля статуї: вхід у фінальний бій.

const FINALE := "res://scenes/story/finale.tscn"

var _at := Vector2.ZERO

func start() -> void:
	_at = free_at(StoryWorld.statue_point() + Vector2(7.5, 7.0), 12.0, 2.2)
	var base := ground(_at)
	var holder := Node3D.new()
	add_child(holder)
	holder.global_position = base
	var stone := StoryDecor.textured("wall", 1.6, Color(0.4, 0.4, 0.55))
	for side: float in [-1.6, 1.6]:
		box(Vector3(0.7, 3.6, 0.7), Vector3(side, 1.8, 0), stone, holder)
		box(Vector3(1.0, 0.3, 1.0), Vector3(side, 0.15, 0), stone, holder)
	box(Vector3(4.2, 0.6, 0.8), Vector3(0, 3.8, 0), stone, holder)
	var veil := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2.5, 3.4)
	veil.mesh = quad
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(0.3, 0.12, 0.55, 0.62)
	veil.material_override = material
	veil.position = Vector3(0, 1.75, 0)
	holder.add_child(veil)
	var breathe := veil.create_tween().set_loops()
	breathe.tween_property(material, "albedo_color:a", 0.35, 1.6).set_trans(Tween.TRANS_SINE)
	breathe.tween_property(material, "albedo_color:a", 0.72, 1.6).set_trans(Tween.TRANS_SINE)
	for side: float in [-0.45, 0.45]:
		glow(Vector3(side, 2.6, 0.06), Color(0.45, 1.0, 0.85), 0.0042, holder)
	lamp(Vector3(0, 2.0, 1.0), Color(0.55, 0.35, 1.0), 2.4, 7.0, holder)
	label("Брама Повік", Vector3(0, 4.6, 0), holder, 52)
	spot("gate", "Увійти в Браму Повік", ground(_at + Vector2(0.0, 1.2)), 1.8)

func goal(_text: String) -> Array:
	return [ground(_at) + Vector3.UP * 5.0, Loc.t("Брама Повік"), null]

func interact(node: HavenSpot) -> void:
	if node.id != "mode:gate":
		return
	get_tree().paused = true
	hud.choose(Loc.t("Брама Повік"), Loc.t("За брамою — Вій. Відступати звідти нікуди. Готовий?"),
		[["go", Loc.t("Увійти"), true], ["later", Loc.t("Ще ні"), false]],
		func(id: String) -> void:
			get_tree().paused = false
			if id == "go":
				enter())

func enter() -> void:
	GameState.town_return_spot = ground(_at + Vector2(0.0, 3.0))
	player.store_vitals()
	SaveManager.save_game()
	SceneLoader.change_scene(FINALE, "Брама Повік")
