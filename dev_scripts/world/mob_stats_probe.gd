extends Node

## Сила ворогів початкових районів проти героя 1-го рівня: скільки ударів до смерті ворога
## і скільки ударів ворога до смерті героя (без здібностей і броні).

func _ready() -> void:
	var player_damage := 14.0
	var hero_script: Script = load("res://scenes/world/player_3d.gd")
	print("MS: удар героя ", player_damage, ", здоров'я героя ", hero_script.get_script_constant_map().get("BASE_MAX_HP", "?"))
	for id in ["slime", "fox", "wolf", "alpha_wolf", "raven", "boar", "bandit", "hunter", "mushling", "shroomer", "skeleton"]:
		var line := "MS: %-11s" % id
		for level in [1, 2, 3, 4]:
			var definition := WorldMobs.definition(id)
			if definition.is_empty():
				continue
			var scale := WorldMobs.scales(level)
			var enemy := Enemy3D.new()
			enemy.configure(definition, float(scale.hp), float(scale.damage))
			line += "  L%d: hp %5d (%3d уд.) шк %4.1f" % [level, int(enemy.max_hp), int(ceil(enemy.max_hp / player_damage)), enemy.damage]
			enemy.free()
		print(line)
	# іменні
	for quest: Dictionary in QuestData.QUESTS:
		for spec: Dictionary in quest.get("spawns", []):
			var definition := WorldMobs.definition(String(spec.mob))
			definition["hp"] = float(definition.get("hp", 30.0)) * float(spec.hp)
			var scale := WorldMobs.scales(int(spec.level))
			var enemy := Enemy3D.new()
			enemy.configure(definition, float(scale.hp), float(scale.damage))
			print("MS: іменний %-18s рівень %d: hp %5d (%d ударів) шкода %.1f" % [spec.name, int(spec.level), int(enemy.max_hp), int(ceil(enemy.max_hp / player_damage)), enemy.damage])
			enemy.free()
	get_tree().quit(0)
