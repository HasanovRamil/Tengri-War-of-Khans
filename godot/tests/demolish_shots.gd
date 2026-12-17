extends Node
## Tearing down costs something; a gold mine leaves its gold mountain gold; a forest can be cut down directly.
## xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/demolish_shots.tscn
var OUT := _tmp_dir("godot_demolish")
var g: Node
var gold := Vector2i.ZERO
var wood := Vector2i.ZERO


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_window().size = Vector2i(540, 1170)
	var lang := OS.get_environment("TENGRI_LANG")
	I18n.lang = lang if lang != "" else "az"
	App.seen_once("first_ai_game")
	App.pending = {"mode": "ai", "opts": {
		"seed": 4242, "size": 16, "mapType": "pangea", "difficulty": "normal",
		"players": [{"civId": "timurid", "isAI": false, "name": "Sən"}, {"civId": "seljuk", "isAI": true}],
	}}
	g = load("res://scenes/game.tscn").instantiate()
	add_child(g)
	await _frames(10)
	for n in g.find_children("*", "", true, false):
		if n.get_script() != null and n.get_script().get_global_name() == "OrderDraw":
			n.queue_free()
	_stage(g.state)
	g._new_round()
	g.rig.level = 2.6
	g.rig.focus_on(g.map.to_px(gold))
	await _frames(20)
	# 1. our gold mine: "Dağıt" now shows its price
	g.select_tile(gold)
	await _frames(20)
	await _shot("1_medeni_dagit")
	# 2. torn down: the mountain is still a gold mountain, a new mine can go on it
	g.order({"kind": "demolish", "x": gold.x, "y": gold.y})
	g.select_tile(gold)
	await _frames(20)
	await _shot("2_qizil_dagi_qalir")
	# 3. a bare forest of ours: "Meşəni qır" with its price, no lumber camp needed
	g.select_tile(wood)
	await _frames(20)
	await _shot("3_mese")
	# 4. cut down: open field
	g.order({"kind": "clearForest", "x": wood.x, "y": wood.y})
	g.select_tile(wood)
	await _frames(20)
	await _shot("4_tarla")
	get_tree().quit()


## Beside our capital: a gold mountain with a mine on it, and a bare forest
func _stage(s: Dictionary) -> void:
	var cap: Dictionary = Rules.cities_of(s, "p0")[0]
	var me := Rules.player(s, "p0")
	if not me.techs.has("mining"):
		me.techs.append("mining")
	me.resources = {"food": 9, "wood": 9, "stone": 9, "gold": 9}
	gold = Vector2i(cap.x + 1, cap.y + 1)
	wood = Vector2i(cap.x - 1, cap.y + 1)
	for c in [gold, wood]:
		var t = Rules.tile_at(s, c.x, c.y)
		t.erase("building")
		t.erase("resource")
		t.erase("road")
		t.owner = "p0"
		t.ownerCity = cap.id
	var gt = Rules.tile_at(s, gold.x, gold.y)
	gt.terrain = "mountain"
	gt.resource = "gold"
	gt.building = {"type": "goldmine", "growIn": 0, "worked": false, "level": 1}
	var wt = Rules.tile_at(s, wood.x, wood.y)
	wt.terrain = "forest"
	for id in s.units.keys():
		var u: Dictionary = s.units[id]
		if absi(int(u.x) - cap.x) <= 2 and absi(int(u.y) - cap.y - 1) <= 1:
			s.units.erase(id)
	for t in s.tiles:
		if absi(int(t.x) - cap.x) <= 6 and absi(int(t.y) - cap.y) <= 6:
			me.explored[int(t.y) * int(s.width) + int(t.x)] = 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
	print("shot ", name)


static func _tmp_dir(name: String) -> String:
	var root := OS.get_environment("TEMP") if OS.get_name() == "Windows" else "/tmp"
	return root.replace("\\", "/").path_join(name) + "/"
