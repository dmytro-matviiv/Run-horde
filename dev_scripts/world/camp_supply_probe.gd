extends Node

## ЧИ ВИСТАЧАЄ ВОРОГІВ КВЕСТАМ: для кожної цілі «переможи N» рахує, скільки таких ворогів є в таборах
## поруч (у радіусі цілі, не менше 60 м). Якщо менше за N — доведеться чекати відродження.
## Запуск: godot_test.sh res://dev_scripts/world/camp_supply_probe.tscn

func _ready() -> void:
	var spawner := WorldSpawner.new()
	spawner._plan_camps()
	for spot: Array in [["загін", Vector2(-48, 134)], ["нива", Vector2(-102, 96)], ["млин", Vector2(-80, 112)]]:
		var line := "CS: табори біля %s %s:" % [spot[0], spot[1]]
		for camp: Dictionary in spawner.camps:
			var pos: Vector3 = camp.pos
			var d := Vector2(pos.x, pos.z).distance_to(spot[1])
			if d < 100.0:
				line += " %s(%.0f м, %.0f/%.0f) %s;" % [camp.id, d, pos.x, pos.z, str(camp.mobs)]
		print(line)
	var short := 0
	var total := 0
	for quest: Dictionary in QuestData.QUESTS:
		var named := []
		for spec: Dictionary in quest.get("spawns", []):
			named.append(String(spec.id))
		for objective: Dictionary in quest.objectives:
			var kind := String(objective.kind)
			if (kind != "kill" or bool(objective.get("dungeon", false))) and not (kind == "collect" and objective.has("from")):
				continue
			total += 1
			var targets: Array = objective.get("targets" if kind == "kill" else "from", [])
			var need := int(objective.get("count", 1))
			if kind == "collect":   # здобич падає не з кожного
				need = ceili(need / float(objective.get("chance", 0.7)))
			var at: Vector2 = objective.at
			var radius := maxf(float(objective.get("radius", 90.0 if kind == "collect" else 0.0)), 60.0)
			var have := 0
			for camp: Dictionary in spawner.camps:
				var pos: Vector3 = camp.pos
				if Vector2(pos.x, pos.z).distance_to(at) > radius:
					continue
				for entry: Array in camp.mobs:
					var definition := WorldMobs.definition(String(entry[0]))
					if targets.has(String(entry[0])):
						have += int(entry[1]) * maxi(int(definition.get("group", 1)), 1)
				if String(camp.boss) != "" and targets.has(String(camp.boss)):
					have += 1
			for target: String in targets:
				if named.has(target):
					have += need
			if have < need:
				short += 1
				print("CS: %s «%s» треба %d, поруч %d (%.0f м)" % [quest.id, objective.get("label", ""), need, have, radius])
	print("CS: цілей «переможи/здобудь» %d, з них бракує ворогів %d; таборів %d" % [total, short, spawner.camps.size()])
	spawner.free()
	get_tree().quit()
