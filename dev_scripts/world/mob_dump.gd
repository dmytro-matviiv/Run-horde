extends Node

func _ready() -> void:
	for i in DungeonLevels.get_level_count():
		var level := DungeonLevels.get_level(i)
		print("== ", i, " ", level.title, " hp×", level.stats.hp, " dmg×", level.stats.damage)
		var enemies: Dictionary = level.get("enemies", {})
		for key: String in enemies:
			var idx := 0
			for e: Dictionary in enemies[key]:
				print("  ", key, idx, " ", e.get("name", "?"), " | ", e.get("kind", "melee"), " hp", e.get("hp"), " dmg", e.get("damage"), " spd", e.get("speed"), " h", e.get("height"), " grp", e.get("group", 1), " abil", (e.get("abilities", []) as Array).size(), " | ", String(e.get("model", "")).get_file())
				idx += 1
		var boss: Dictionary = level.get("boss", {})
		if not boss.is_empty():
			print("  BOSS ", boss.get("name", "?"), " hp", boss.get("hp"), " dmg", boss.get("damage"), " h", boss.get("height"), " | ", String(boss.get("model", "")).get_file())
	get_tree().quit(0)
