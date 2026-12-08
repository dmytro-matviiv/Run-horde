extends Node

## ЧИ ВИСТАЧАЄ ВОРОГІВ КВЕСТАМ: для кожної цілі «переможи/здобудь» рахує, скільки ворогів виставить
## спавнер (WorldSpawner.roster + іменні з QuestWorld), і чи знаходиться кожній купці вільне місце.
## Запуск: godot_test.sh res://dev_scripts/world/camp_supply_probe.tscn

func _ready() -> void:
	var spawner := WorldSpawner.new()
	var npcs := WorldNpcs.all()
	var data := WorldData.shared()
	var short := 0
	var nowhere := 0
	var total := 0
	for quest: Dictionary in QuestData.QUESTS:
		var named: Array = []
		for spec: Dictionary in quest.get("spawns", []):
			named.append(String(spec.id))
		spawner.camps.clear()
		for index in (quest.objectives as Array).size():
			var objective: Dictionary = quest.objectives[index]
			var kind := String(objective.kind)
			if (kind != "kill" and kind != "collect") or bool(objective.get("dungeon", false)) or not objective.has("at"):
				continue
			if kind == "collect" and not objective.has("from"):
				continue
			total += 1
			var pack: Array = WorldSpawner.roster(quest, index, 0)
			var have := pack.size()
			for target: String in objective.get("targets" if kind == "kill" else "from", []):
				if named.has(target):
					have += int(objective.get("count", 1))
			var need := int(objective.get("count", 1))
			if kind == "kill" and have < need and not pack.any(func(id: String) -> bool: return WorldMobs.BOSSES.has(id)):
				short += 1
				print("CS: %s «%s» треба %d, вийде %d" % [quest.id, objective.get("label", ""), need, have])
			if kind == "collect" and have < ceili(need / float(objective.get("chance", 0.7))):
				short += 1
				print("CS: %s «%s» здобути %d, ворогів лише %d" % [quest.id, objective.get("label", ""), need, have])
			var size := int(objective.get("pack", 3 if pack.size() >= 6 else 2))
			var number := 0
			while not pack.is_empty():
				pack = pack.slice(size)
				var at: Vector2 = objective.at
				var pos: Vector3 = spawner._free_spot(at, npcs, data, hash("%s:%d" % [quest.id, index]) + number,
					objective.get("ring", Vector2(3.0, 14.0)))
				if pos == Vector3.INF:
					nowhere += 1
					print("CS: %s ціль %d — купці %d нема місця біля %s" % [quest.id, index, number, at])
				else:
					spawner.camps.append({"pos": pos})
				number += 1
	print("CS: цілей «переможи/здобудь» %d, бракує ворогів %d, без місця %d" % [total, short, nowhere])
	spawner.free()
	get_tree().quit()
