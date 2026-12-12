extends Node
## The wide-screen game screen (classic strategy layout): top bar with resources and population,
## a low bottom band with the soldier types, the selection and the commands. Checks that the capital
## button moves the camera and that the soldier count / Tab select a soldier, then saves shots:
## SHOT_W=1600 SHOT_H=900 xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/hud_shots.tscn
var OUT := _tmp_dir("godot_hud")
var g: Node


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var w := int(OS.get_environment("SHOT_W")) if OS.get_environment("SHOT_W") != "" else 1280
	var h := int(OS.get_environment("SHOT_H")) if OS.get_environment("SHOT_H") != "" else 800
	get_window().size = Vector2i(w, h)
	App.seen_once("first_ai_game")
	App.pending = {"mode": "ai", "opts": {
		"seed": 777, "size": 24, "mapType": "continents", "difficulty": "normal",
		"players": [{"civId": "ottoman", "isAI": false, "name": "Sən"}, {"civId": "timurid", "isAI": true}, {"civId": "rome", "isAI": true}, {"civId": "seljuk", "isAI": true}],
	}}
	g = load("res://scenes/game.tscn").instantiate()
	add_child(g)
	await _frames(10)
	for n in g.find_children("*", "", true, false):
		if n.get_script() != null and n.get_script().get_global_name() == "OrderDraw":
			n.queue_free()
	await _frames(10)
	if g._unit_bar == null or not g._unit_bar.is_visible_in_tree():
		_die("HUD_FAILED: no command band on a wide screen")
		return
	await _shot("1_start")
	for r in 9:
		_play_round()
		g.end_turn()
		while g._thread != null:
			await _frames(1)
		g.skip_replay()
		await _frames(2)
	g.select_tile(Vector2i(-1, -1))
	g.rig.level = 1.3
	g._center_view()
	await _frames(20)
	await _shot("2_overview")
	# "Capital" brings the camera back home after it was moved away
	g.rig.position += Vector2(900, 400)
	var before: Vector2 = g.rig.position
	g._center_view()
	await _frames(5)
	if g.rig.position.distance_to(before) < 10.0:
		_die("HUD_FAILED: the capital button did not move the camera")
		return
	# the soldier count (top right) selects a soldier that can still move, and Tab goes on to the next one
	if g._ready_units().size() > 0:
		g._next_of(false)
		await _frames(10)
		if g.selected_id == "":
			_die("HUD_FAILED: Next selected no soldier")
			return
		await _shot("4_unit")
		var first: String = g.selected_id
		var ev := InputEventKey.new()
		ev.keycode = KEY_TAB
		ev.pressed = true
		g._unhandled_key_input(ev)
		await _frames(5)
		if g._ready_units().size() > 1 and g.selected_id == first:
			_die("HUD_FAILED: Tab did not move on to the next soldier")
			return
	else:
		print("no soldier can move after 9 rounds: Next not checked")
	var cap: Dictionary = Rules.cities_of(g.plan, "p0")[0] if Rules.cities_of(g.plan, "p0").size() else {}
	if not cap.is_empty():
		g.select_tile(Vector2i(cap.x, cap.y))
		g.rig.focus_on(g.map.to_px(Vector2i(cap.x, cap.y)))
		await _frames(20)
		await _shot("5_city")
		# a level 2 barracks: the soldier types it opens show on the left of the band
		for t in g.plan.tiles:
			if t.get("ownerCity") == cap.id and t.get("building") == null and not t.get("cityId") and Rules.is_land(t) and Rules.unit_at(g.plan, t.x, t.y) == null:
				t.building = {"type": "barracks", "growIn": 0, "worked": false, "level": 2}
				break
		var me := Rules.player(g.plan, "p0")
		for k in me.resources:
			me.resources[k] = 60
		g.select_tile(Vector2i(-1, -1))
		g._refresh()
		await _frames(10)
		var kinds := 0
		for c in g._unit_bar.get_children():
			if c is Button:
				kinds += 1
		if kinds < 2:
			_die("HUD_FAILED: a barracks opened %d soldier types on the band" % kinds)
			return
		await _shot("6_soldier_types")
		# late game: every research done and the strongest ruler, a level 3 barracks: the types fold
		# into a grid of small tiles in two rows
		for t in g.plan.tiles:
			var bb = t.get("building")
			if t.get("ownerCity") == cap.id and bb != null and bb.type == "barracks":
				bb.level = 3
		# the techs that open this state's own twelve soldiers (nine common ones and three of the ruler)
		me.ruler = 2
		var army: Array = ArmyView.units_of(String(me.civId), 2)
		var opened := []
		for id in Data.all_techs:
			var ups: Array = Data.all_techs[id].get("unlocksUnits", [])
			if ups.size() and ups.all(func(x): return army.has(x)):
				opened.append(id)
		me.techs = opened
		# and a level 3 port, so the three ships join the nine land soldiers
		for t in g.plan.tiles:
			if t.get("ownerCity") == cap.id and t.get("building") == null and not t.get("cityId") and Rules.is_land(t) and Rules.unit_at(g.plan, t.x, t.y) == null:
				t.building = {"type": "port", "growIn": 0, "worked": false, "level": 3}
				break
		for k in me.resources:
			me.resources[k] = 200
		g._refresh()
		await _frames(10)
		# the types come a page at a time: count them all with ">"
		var tiles: int = g._unit_bar.find_children("*", "Button", true, false).size()
		var pages := 1
		while g._army_next.visible and not g._army_next.disabled and pages < 10:
			g._army_next.pressed.emit()
			await _frames(3)
			tiles += g._unit_bar.find_children("*", "Button", true, false).size()
			pages += 1
		while g._army_page > 0:
			g._army_prev.pressed.emit()
		await _frames(3)
		print("soldier types on the band in the late game: ", tiles, " on ", pages, " pages")
		if tiles < 6:
			_die("HUD_FAILED: only %d soldier types in the late game" % tiles)
			return
		await _shot("7_many_soldier_types")
		# the "?" over the soldiers opens my army with health, prices and traits
		g.open_screen("soldiers")
		await _frames(15)
		await _shot("8_army_help")
		# a soldier standing on a field: the band splits, the soldier on the left, the field on the right
		g.close_screen()
		var field = null
		for t in g.plan.tiles:
			var fb = t.get("building")
			if t.get("ownerCity") == cap.id and fb != null and fb.type == "barracks":
				field = t
				break
		var mine = null
		for id in g.plan.units:
			if g.plan.units[id].owner == "p0":
				mine = g.plan.units[id]
				break
		if field != null and mine != null:
			mine.x = field.x
			mine.y = field.y
			g.select_tile(Vector2i(field.x, field.y))
			await _frames(15)
			await _shot("9_unit_on_field")
			# a field with no one on it: no soldier parts, only what it gives now and at the next level
			mine.x = cap.x
			mine.y = cap.y
			var farm = null
			for t in g.plan.tiles:
				if t.get("ownerCity") == cap.id and t.get("building") == null and not t.get("cityId") and Rules.is_land(t) and Rules.unit_at(g.plan, t.x, t.y) == null:
					farm = t
					break
			if farm != null:
				farm.building = {"type": "farm", "growIn": 0, "worked": true, "level": 1}
				g.select_tile(Vector2i(farm.x, farm.y))
				await _frames(15)
				if g._army_mod.visible:
					_die("HUD_FAILED: the soldier types stayed in the band for a field")
					return
				await _shot("10_field")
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
		for ut in ["rider", "archer", "warrior", "militia"]:
			if g.order({"kind": "train", "cityId": c.id, "unitType": ut}):
				break
	for id in s.units.keys():
		var u = g.plan.units.get(id)
		if u == null or u.owner != "p0" or u.moved or u.fresh or u.type == "king":
			continue
		# leave one soldier standing, so "Next" has someone to find
		if randi() % 3 == 0:
			continue
		g.select_tile(Vector2i(u.x, u.y))
		if g.reach.size():
			var keys: Array = g.reach.keys()
			var xy := Turn._xy(keys[keys.size() - 1])
			g.tap_tile(Vector2i(xy[0], xy[1]))


func _die(why: String) -> void:
	push_error(why)
	get_tree().quit(1)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := OUT + name + ".png"
	var err := get_viewport().get_texture().get_image().save_png(path)
	if err != OK:
		_die("Could not save screenshot: %s (error %d)" % [path, err])
		return
	print("shot ", path)


static func _tmp_dir(name: String) -> String:
	var root := OS.get_environment("TEMP") if OS.get_name() == "Windows" else "/tmp"
	return root.replace("\\", "/").path_join(name) + "/"
