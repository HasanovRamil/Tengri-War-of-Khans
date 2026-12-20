extends Node
## The map close up, as on the phone (Teymurilər, a nation with its own faces and town pictures):
## xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/map_shots.tscn
var OUT := _tmp_dir("godot_map")
var g: Node


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var wide := OS.get_environment("TENGRI_WIDE") == "1"
	get_window().size = Vector2i(1280, 800) if wide else Vector2i(540, 1170)
	App.seen_once("first_ai_game")
	App.pending = {"mode": "ai", "opts": {
		"seed": 4242, "size": 16, "mapType": "pangea", "difficulty": "normal",
		"players": [{"civId": "timurid", "isAI": false, "name": "Sən"}, {"civId": "seljuk", "isAI": true}, {"civId": "rome", "isAI": true}, {"civId": "ottoman", "isAI": true}],
	}}
	g = load("res://scenes/game.tscn").instantiate()
	add_child(g)
	await _frames(10)
	for n in g.find_children("*", "", true, false):
		if n.get_script() != null and n.get_script().get_global_name() == "OrderDraw":
			n.queue_free()
	await _frames(10)
	var pre := "wide_" if wide else ""
	await _shot(pre + "1_start")
	for r in 8:
		_play_round()
		g.end_turn()
		while g._thread != null:
			await _frames(1)
		g.skip_replay()
		await _frames(2)
	# every soldier on the map is drawn as itself: an id from my plan (a soldier I trained) may belong
	# to another unit after the round (the computers trained first), and its old picture was kept
	var wrong := []
	for id in g.units:
		var u = g.plan.units.get(id)
		if u != null and (g.units[id].unit_type != u.type or g.units[id].owner_id != u.owner):
			wrong.append("%s drawn as %s/%s, is %s/%s" % [id, g.units[id].unit_type, g.units[id].owner_id, u.type, u.owner])
	if not wrong.is_empty():
		push_error("MAP_FAILED: units drawn as other units: " + ", ".join(PackedStringArray(wrong)))
		get_tree().quit(1)
		return
	print("units drawn as themselves: ", g.units.size())
	# the case itself: an id from my plan now names another state's unit of another kind
	var mine := ""
	for id in g.plan.units:
		if g.plan.units[id].owner == "p0" and g.units.has(id):
			mine = id
			break
	var other := Rules.player(g.plan, "p1")
	g.plan.units[mine].owner = "p1"
	g.plan.units[mine].type = "ship" if g.plan.units[mine].type != "ship" else "warrior"
	g._sync_units(g.plan)
	var v = g.units.get(mine)
	if v == null or v.unit_type != g.plan.units[mine].type or v.owner_id != "p1" or other.is_empty():
		push_error("MAP_FAILED: a reused id keeps the old unit's picture")
		get_tree().quit(1)
		return
	print("a reused id is drawn as its new unit")
	g.plan = Turn.clone(g.state)
	g._redraw()
	var cap: Dictionary = Rules.cities_of(g.plan, "p0")[0]
	g.select_tile(Vector2i(-1, -1))
	g.rig.level = 2.2
	g.rig.focus_on(g.map.to_px(Vector2i(cap.x, cap.y)))
	await _frames(20)
	await _shot(pre + "2_close")
	for id in g.plan.units:
		var u: Dictionary = g.plan.units[id]
		if u.owner == "p0" and u.type != "king" and not u.fresh:
			g.select_tile(Vector2i(u.x, u.y))
			break
	await _frames(20)
	await _shot(pre + "3_unit")
	g.select_tile(Vector2i(-1, -1))
	g.rig.level = 1.0
	await _frames(20)
	await _shot(pre + "4_far")
	get_tree().quit()


func _play_round() -> void:
	var s: Dictionary = g.plan
	var me := Rules.player(s, "p0")
	var avail := Rules.available_techs(me)
	if avail.size():
		g.order({"kind": "research", "techId": avail[0]})
	for t in s.tiles:
		if t.get("owner") == "p0" and not t.get("cityId"):
			for b in Rules.buildable_here(s, me, t):
				if b != "road" and Rules.can_afford(me.resources, Rules.building_cost(me, b)):
					g.order({"kind": "build", "x": t.x, "y": t.y, "building": b})
					break
	for c in Rules.cities_of(s, "p0"):
		g.train_villager(c.id)
		for ut in ["rider", "archer", "warrior"]:
			if g.order({"kind": "train", "cityId": c.id, "unitType": ut}):
				break
	for id in s.units.keys():
		var u = g.plan.units.get(id)
		if u == null or u.owner != "p0" or u.moved or u.fresh or u.type == "king":
			continue
		g.select_tile(Vector2i(u.x, u.y))
		if g.reach.size():
			var keys: Array = g.reach.keys()
			var xy := Turn._xy(keys[keys.size() - 1])
			g.tap_tile(Vector2i(xy[0], xy[1]))


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
	print("shot ", name)


## Where screenshots go: /tmp/<name>/ (CI uploads those), the user temp folder on Windows
static func _tmp_dir(name: String) -> String:
	var root := OS.get_environment("TEMP") if OS.get_name() == "Windows" else "/tmp"
	return root.replace("\\", "/").path_join(name) + "/"
