extends Node
## Roads and bridges have health: before and after an enemy burns a bridge and tears up a road.
## xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/raid_shots.tscn
var OUT := _tmp_dir("godot_raid")
var g: Node
var bridge := Vector2i.ZERO
var road := Vector2i.ZERO
var bank := Vector2i.ZERO
var bank_id := ""
var road_id := ""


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
	g.rig.focus_on(g.map.to_px(bridge))
	await _frames(20)
	# 1. before: our soldier on the bank, the enemy bridge tapped: "Körpünü yandır"
	_pick(bridge)
	await _frames(20)
	await _shot("1_evvel_korpu")
	# 2. one blow: the bridge is hurt (bar on it), the road under the farm too
	g.order({"kind": "raid", "unitId": bank_id, "x": bridge.x, "y": bridge.y, "target": "road"})
	g.order({"kind": "raid", "unitId": road_id, "x": road.x, "y": road.y, "target": "road"})
	_pick(bridge)
	await _frames(20)
	await _shot("2_zedelenib")
	# 3. after: the bridge has burned down (water again), the road is gone
	var s: Dictionary = g.state
	Rules.tile_at(s, bridge.x, bridge.y).erase("road")
	Rules.tile_at(s, road.x, road.y).erase("road")
	g._new_round()
	g.select_tile(Vector2i(-1, -1))
	await _frames(20)
	await _shot("3_sonra_dagidilib")
	# 4. the owner's view of a damaged bridge: health and the repair button
	s = g.state
	Rules.tile_at(s, bridge.x, bridge.y).road = true
	Rules.tile_at(s, bridge.x, bridge.y).roadHp = 4
	for c in [bridge, bridge + Vector2i(-1, 0), bridge + Vector2i(1, 0)]:
		Rules.tile_at(s, c.x, c.y).owner = "p0"
	g.state.units.erase(bank_id)
	g._new_round()
	g.select_tile(bridge)
	await _frames(20)
	await _shot("4_temir")
	get_tree().quit()


## A strip of the enemy's land beside our capital: a road with a farm on it, a bank, a bridge, a bank
func _stage(s: Dictionary) -> void:
	Diplomacy.set_relation(s, "p0", "p1", "war")
	var cap: Dictionary = Rules.cities_of(s, "p0")[0]
	var home: Dictionary = Rules.cities_of(s, "p1")[0]
	var y: int = cap.y + 2
	for x in range(cap.x - 1, cap.x + 5):
		var t = Rules.tile_at(s, x, y)
		t.terrain = "field"
		t.erase("resource")
		t.erase("building")
		t.erase("cityId")
		t.owner = "p1"
		t.ownerCity = home.id
		t.road = true
	for dy in [-1, 1]:
		var w = Rules.tile_at(s, cap.x + 2, y + dy)
		if not w.get("cityId"):
			w.terrain = "water"
			w.erase("building")
			w.erase("resource")
			w.erase("road")
	road = Vector2i(cap.x, y)
	bank = Vector2i(cap.x + 3, y)
	bridge = Vector2i(cap.x + 2, y)
	Rules.tile_at(s, bridge.x, bridge.y).terrain = "water"
	Rules.tile_at(s, road.x, road.y).building = {"type": "farm", "growIn": 0, "worked": false, "level": 1}
	for id in s.units.keys():
		var u: Dictionary = s.units[id]
		if absi(int(u.x) - cap.x - 2) <= 3 and absi(int(u.y) - y) <= 1:
			s.units.erase(id)
	var me := Rules.player(s, "p0")
	var a := Turn.spawn_unit(s, me, "warrior", bank.x, bank.y)
	a.fresh = false
	bank_id = a.id
	var b := Turn.spawn_unit(s, me, "warrior", road.x, road.y)
	b.fresh = false
	road_id = b.id
	for t in s.tiles:
		if absi(int(t.x) - cap.x) <= 6 and absi(int(t.y) - cap.y) <= 6:
			me.explored[int(t.y) * int(s.width) + int(t.x)] = 1


## Our soldier on the bank chosen, the tile tapped: the panel shows what can be struck there
func _pick(c: Vector2i) -> void:
	g.select_tile(c)
	g.selected_id = bank_id
	g._refresh()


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
