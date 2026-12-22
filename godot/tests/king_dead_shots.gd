extends Node
## My ruler is dead: the note at the start of the round, the refused order's words, and the soldiers still walk.
## godot --path godot --rendering-driver opengl3 res://tests/king_dead_shots.tscn → /tmp/godot_king/*.png
func _ready() -> void:
	App.seen_once("first_ai_game")
	get_window().size = Vector2i(1280, 800) if OS.get_environment("TENGRI_WIDE") == "1" else Vector2i(640, 1170)
	var s := MapGen.new_game({"seed": 5, "size": 14, "mapType": "pangea", "difficulty": "easy", "players": [{"civId": "ottoman", "isAI": false, "name": "Sən", "ruler": 2}, {"civId": "rome", "isAI": true}]})
	var me: Dictionary = Rules.player(s, "p0")
	me.resources = {"food": 50, "wood": 50, "stone": 50, "gold": 50}
	for id in s.units.keys():
		if s.units[id].owner == "p0" and s.units[id].type == "king":
			s.units.erase(id)
	me.rebellion = 3
	App.pending = {"save": {"mode": "ai", "state": s, "orders": [], "me": "p0", "pending": {}}}
	var g: Node = load("res://scenes/game.tscn").instantiate()
	add_child(g)
	await _frames(20)
	g.end_turn()
	while g._thread != null:
		await _frames(1)
	await _frames(2)
	g.skip_replay()
	await _frames(5)
	var ok: bool = is_instance_valid(g._king_note) and int(Rules.player(g.state, "p0").rebellion) == 2
	await _shot("1_note")
	var city: Dictionary = Rules.cities_of(g.plan, "p0")[0]
	g.select_tile(Vector2i(city.x, city.y))
	ok = ok and not g.order({"kind": "train", "cityId": city.id, "unitType": "militia"}) and g._toast.text.contains("2")
	g._king_note.queue_free()
	await _frames(3)
	await _shot("2_refused")
	print("king_dead_shots: ", "all ok" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("/tmp/godot_king")
	get_viewport().get_texture().get_image().save_png("/tmp/godot_king/%s.png" % n)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
