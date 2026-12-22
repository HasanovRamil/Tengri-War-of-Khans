extends SceneTree
## Every unit type has a fighting and a moving sound, the special ones the right one, and every sound a file:
##   godot --headless --path godot -s res://tests/sound_map.gd

var fails := 0


func _eq(what: String, got: String, want: String) -> void:
	if got != want:
		fails += 1
		printerr("SOUND_MAP %s: %s, expected %s" % [what, got, want])


func _init() -> void:
	Data.ensure()
	var S = load("res://scripts/sound.gd")
	var base: Dictionary = Data.units.base
	for type in base:
		var a: String = S.attack_name(type, int(base[type].range))
		for n in ([a + "1", a + "2"] if a == "arrow" or a == "sword" else [a]) + [S.move_name(type)]:
			if not S.NAMES.has(n):
				fails += 1
				printerr("SOUND_MAP %s: unknown sound %s" % [type, n])
	for list in [S.CAMELS, S.GUNS, S.CANNONS]:
		for type in list:
			if not base.has(type):
				fails += 1
				printerr("SOUND_MAP no unit %s" % type)
	_eq("catapult mongols", S.attack_name("catapult", 3, "mongols"), "catapult")
	_eq("catapult ottoman", S.attack_name("catapult", 3, "ottoman"), "cannon")
	_eq("catapult gunpowder", S.attack_name("catapult", 3, "france", ["gunpowder"]), "cannon")
	_eq("zamburak", S.attack_name("zamburak", 2), "cannon")
	_eq("zamburak move", S.move_name("zamburak"), "camel")
	_eq("trebuchet", S.attack_name("trebuchet", 3), "catapult")
	_eq("janissary", S.attack_name("janissary", 2), "musket")
	_eq("redcoat", S.attack_name("redcoat", 2), "musket")
	_eq("grenadier", S.attack_name("grenadier", 1), "sword")
	_eq("archer", S.attack_name("archer", 2), "arrow")
	_eq("horseArcher", S.attack_name("horseArcher", 2), "arrow")
	_eq("rider", S.attack_name("rider", 1), "horse")
	_eq("warrior", S.attack_name("warrior", 1), "sword")
	_eq("ship", S.attack_name("ship", 2), "naval")
	_eq("ship move", S.move_name("ship"), "ship_move")
	_eq("ruler's elephant", S.attack_name("royal_timurid_emir_teymur", 1), "elephant")
	_eq("ruler's elephant move", S.move_name("royal_timurid_emir_teymur"), "elephant_move")
	_eq("camelArcher move", S.move_name("royal_persia_iii_artakserks"), "camel")
	for n in S.NAMES:
		if not FileAccess.file_exists("res://audio/%s.mp3" % n):
			fails += 1
			printerr("SOUND_MAP no file for %s" % n)
	print("SOUND_MAP_OK" if fails == 0 else "SOUND_MAP_FAILED %d" % fails)
	quit(0 if fails == 0 else 1)
