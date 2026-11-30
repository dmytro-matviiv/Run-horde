extends Node
## Рахує наперед, яку шкіру ховає кожна річ (щоб одягання було миттєвим).
## Запускати після змін моделей броні:
##   godot --headless res://tools/bake_skin_masks.tscn

func _ready() -> void:
	CharacterBuilder._masks_loaded = true   # рахуємо все заново
	CharacterBuilder._part_cover = {}
	var parts := {}
	for base: Dictionary in ItemDb.BASES.values():
		for part: String in base.get("parts", []):
			parts[part] = true
	var started := Time.get_ticks_msec()
	for gender: String in ["male", "female"]:
		var prefix := "Female_" if gender == "female" else "Male_"
		for part: String in parts:
			var path := CharacterBuilder.OUTFITS + prefix + CharacterBuilder._gender_part(part, gender) + ".gltf"
			if not ResourceLoader.exists(path):
				continue
			var person := CharacterBuilder.build({"gender": gender, "skin": 1, "hair": 1}, {})
			var skeleton: Skeleton3D = person.find_children("*", "Skeleton3D", true, false)[0]
			var body: MeshInstance3D = null
			for node in skeleton.get_children():
				if node is MeshInstance3D and String(node.name).begins_with("Super"):
					body = node
			var meshes := CharacterBuilder._attach(path, skeleton, Color.WHITE)
			CharacterBuilder._cover_for(gender, part, meshes, body, skeleton)
			person.free()
			print(gender, " ", part)
	var holder := Resource.new()
	holder.set_meta(&"masks", CharacterBuilder._part_cover)
	var error := ResourceSaver.save(holder, CharacterBuilder.MASKS_PATH, ResourceSaver.FLAG_COMPRESS)
	print("BAKE ", CharacterBuilder._part_cover.size(), " масок, помилка ", error, ", ", (Time.get_ticks_msec() - started) / 1000.0, " с")
	get_tree().quit(0 if error == OK else 1)
