extends Node
## Plays the real game screen through its own panel and buttons and saves screenshots:
## xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/game_shots.tscn
var OUT := _tmp_dir("godot_game")
var g: Node


func _ready() -> void:
	var shot_w := OS.get_environment("SHOT_W")
	var shot_h := OS.get_environment("SHOT_H")
	var wide := shot_w != "" and shot_h != ""
	if wide:
		OUT = _tmp_dir("godot_game_wide")
		get_window().size = Vector2i(int(shot_w), int(shot_h))
	else:
		get_window().size = Vector2i(540, 1170)
	DirAccess.make_dir_recursive_absolute(OUT)
	g = load("res://scenes/game.tscn").instantiate()
	add_child(g)
	await _frames(20)
	await _shot("1_start")
	var cap := _my_city()
	var king: Dictionary = _my_king()
	# the king's tile: unit sheet and lit tiles
	g.rig.level = 1.2
	g.select_tile(Vector2i(king.x, king.y))
	await _frames(30)
	await _shot("2_king")
	# walk the king off the town, then open the town sheet
	g.tap_tile(_v(g.reach.keys()[0]))
	await _frames(40)
	g.select_tile(Vector2i(cap.x, cap.y))
	await _frames(10)
	await _shot("3_town")
	g.open_screen("research")
	await _frames(10)
	await _shot("4_research")
	g.close_screen()
	g.open_screen("diplomacy")
	await _frames(10)
	await _shot("5_diplomacy")
	g.close_screen()
	# play rounds like a person: research, build on own land, villagers, soldiers, explore
	for r in 10:
		_play_round()
		var n: int = g.orders.size()
		var t0 := Time.get_ticks_msec()
		g.end_turn()
		while g._thread != null:
			await _frames(1)
		var think := Time.get_ticks_msec() - t0
		if r == 4:
			await _frames(25)
			await _shot("6_replay")
		g.skip_replay()
		await _frames(2)
		print("round %d: %d orders, computer + round %d ms · %s" % [r + 1, n, think, g._top_res.text])
	# a building tile sheet
	for t in g.plan.tiles:
		if t.get("owner") == "p0" and t.get("building") != null:
			g.select_tile(Vector2i(t.x, t.y))
			break
	await _frames(20)
	await _shot("7_building")
	# the capital later in the game: train / build cards, some of them blocked with the reason
	# (after 10 rounds the computer may already have taken it: then there is no late city to show)
	var late_cities: Array = Rules.cities_of(g.plan, "p0")
	if late_cities.is_empty():
		print("late city: none left after 10 rounds, 7b/7c skipped")
	else:
		var cap2: Dictionary = late_cities[0]
		g.select_tile(Vector2i(cap2.x, cap2.y))
		await _frames(20)
		await _shot("7b_city_late")
		# a "build in the land" card jumps to a free spot of that kind
		var jumped := false
		for b in _all_buttons(g):
			if b.tooltip_text.find("·") >= 0 and not b.disabled and b.get_parent() is GridContainer:
				b.pressed.emit()
				jumped = true
				break
		await _frames(20)
		print("land card jump: ", jumped, " -> ", g.selected_tile)
		await _shot("7c_land_spot")
	g.select_tile(Vector2i(-1, -1))
	g.rig.fit_all()
	await _frames(40)
	await _shot("8_overview")

	# End-game statistics: open the real game-over screen and verify all three sections.
	g.state.over = true
	g.state.winner = g.ME
	g.state.winners = [g.ME]
	g._game_over()
	await _frames(6)
	if g._screen_kind != "over" or g._screen == null:
		push_error("GAME_STATS_SMOKE_FAILED: game-over screen did not open")
		get_tree().quit(1)
		return
	var stats_tabs := _find_tabs(g._screen)
	if stats_tabs == null or stats_tabs.get_tab_count() != 3:
		push_error("GAME_STATS_SMOKE_FAILED: expected general, army and economy tabs")
		get_tree().quit(1)
		return
	await _shot("9_endgame_statistics")
	get_tree().quit()


func _v(k: String) -> Vector2i:
	var xy := Turn._xy(k)
	return Vector2i(xy[0], xy[1])


func _my_city() -> Dictionary:
	return Rules.cities_of(g.plan, "p0")[0]


func _my_king():
	for id in g.plan.units:
		var u: Dictionary = g.plan.units[id]
		if u.owner == "p0" and u.type == "king":
			return u
	return null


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
	# soldiers walk to the farthest lit tile (exploring)
	for id in s.units.keys():
		var u = g.plan.units.get(id)
		if u == null or u.owner != "p0" or u.moved or u.fresh:
			continue
		g.select_tile(Vector2i(u.x, u.y))
		if g.reach.size():
			g.tap_tile(_v(g.reach.keys()[g.reach.size() - 1]))


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := OUT + name + ".png"
	var err := get_viewport().get_texture().get_image().save_png(path)
	if err != OK:
		push_error("Could not save visual review screenshot: %s (error %d)" % [path, err])
		get_tree().quit(1)
		return
	print("shot ", path)


func _find_tabs(node: Node) -> TabContainer:
	if node is TabContainer:
		return node
	for child in node.get_children():
		var found := _find_tabs(child)
		if found != null:
			return found
	return null


## Where screenshots go: /tmp/<name>/ (CI uploads those), the user temp folder on Windows
static func _tmp_dir(name: String) -> String:
	var root := OS.get_environment("TEMP") if OS.get_name() == "Windows" else "/tmp"
	return root.replace("\\", "/").path_join(name) + "/"


func _all_buttons(n: Node) -> Array:
	var out := []
	for c in n.get_children():
		if c is Button and c.is_visible_in_tree():
			out.append(c)
		out.append_array(_all_buttons(c))
	return out
