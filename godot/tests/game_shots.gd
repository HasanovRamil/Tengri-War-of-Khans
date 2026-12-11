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
	if wide:
		if not _check_construction_actions():
			return
		var dock := g._ui.find_child("WideCommandDock", true, false) as Control
		if dock == null:
			_die("WIDE_DOCK_FAILED: command dock is missing")
			return
		var dock_rect := dock.get_global_rect()
		var view_rect := get_viewport().get_visible_rect()
		var view_height := view_rect.size.y
		if dock_rect.size.y > 220.0 or dock_rect.position.y < view_height - 220.0:
			_die("WIDE_DOCK_GEOMETRY_FAILED: dock=%s viewport=%s" % [dock_rect, view_rect])
			return
		if g._btn_end == null or not g._btn_end.is_visible_in_tree():
			_die("WIDE_END_TURN_MISSING: the end-turn button is not visible")
			return
		var end_rect: Rect2 = g._btn_end.get_global_rect()
		if end_rect.position.x < 0.0 or end_rect.end.x > view_rect.size.x or end_rect.position.y < view_height - 220.0 or end_rect.end.y > view_height:
			_die("WIDE_END_TURN_GEOMETRY_FAILED: button=%s viewport=%s" % [end_rect, view_rect])
			return
		if g.map.grid == null or g.map._drawn_bounds.size.x <= 0 or g.map._drawn_bounds.size.y <= 0:
			_die("WIDE_MAP_NOT_DRAWN: map has no visible tiles")
			return
	await _shot("1_start")
	# the opening draw and what it explains
	g._show_draw("p0")
	var lot: OrderDraw = g._ui.get_child(g._ui.get_child_count() - 1)
	lot._press()
	await _frames(10)
	await _shot("1b_draw")
	lot._press()
	await _frames(3)
	var starters: Array = []
	var cap := _my_city()
	var king: Dictionary = _my_king()
	# the king's tile: unit sheet and lit tiles
	g.rig.level = 1.2
	g.select_tile(Vector2i(king.x, king.y))
	await _frames(30)
	if wide:
		var expanded_rect := (g._ui.find_child("WideCommandDock", true, false) as Control).get_global_rect()
		if expanded_rect.size.y < 240.0 or expanded_rect.size.y > 280.0:
			_die("WIDE_TILE_DOCK_GEOMETRY_FAILED: selected tile dock=%s" % expanded_rect)
			return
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
		# the side list names this round's order, and it turns by one every round
		var want: Array = TurnOrder.turn_order(g.state).map(func(p): return p.id)
		if not g._rail.visible or g._rail_ids != want:
			_die("ORDER_LIST_FAILED: the side list does not show this round's order")
			return
		if starters.size() and g._rail_ids.size() > 1 and starters.back() == want[0]:
			_die("ORDER_LIST_FAILED: the same ruler starts twice in a row")
			return
		starters.append(want[0])
		var t0 := Time.get_ticks_msec()
		g.end_turn()
		if r == 2:
			await _frames(6)
			await _shot("5b_starter")
		while g._thread != null:
			await _frames(1)
		var think := Time.get_ticks_msec() - t0
		if r == 4:
			await _frames(25)
			await _shot("6_replay")
		g.skip_replay()
		await _frames(2)
		for id in g.units:
			if g.units[id].has_node("FailMark"):
				_die("FAIL_MARK: a unit still has a mark after the round")
				return
		print("round %d: %d orders, computer + round %d ms · %s" % [r + 1, n, think, g._top_res.text])
	g._open_turn_order()
	await _frames(5)
	await _shot("6b_order_list")
	g._ui.get_child(g._ui.get_child_count() - 1).queue_free()
	# a building tile sheet
	for t in g.plan.tiles:
		if t.get("owner") == "p0" and t.get("building") != null:
			g.select_tile(Vector2i(t.x, t.y))
			break
	await _frames(20)
	await _shot("7_building")
	# the capital later in the game
	# (after 10 rounds the computer may already have taken it: then there is no late city to show)
	var late_cities: Array = Rules.cities_of(g.plan, "p0")
	if late_cities.is_empty():
		print("late city: none left after 10 rounds, 7b skipped")
	else:
		var cap2: Dictionary = late_cities[0]
		g.select_tile(Vector2i(cap2.x, cap2.y))
		await _frames(20)
		await _shot("7b_city_late")
	g.select_tile(Vector2i(-1, -1))
	g.rig.fit_all()
	await _frames(40)
	await _shot("8_overview")

	# Army intelligence is a separate full-screen panel; exercise its three real tabs.
	g.open_screen("army")
	await _frames(8)
	if g._screen_kind != "army" or g._screen == null:
		_die("ARMY_SMOKE_FAILED: army-intelligence screen did not open")
		return
	var army_tabs := _find_tabs(g._screen)
	if army_tabs == null or army_tabs.get_tab_count() != 3:
		_die("ARMY_SMOKE_FAILED: expected own, allied and rival army tabs")
		return
	for i in 3:
		army_tabs.current_tab = i
		await _frames(2)
	await _shot("8b_army_intelligence")
	g.close_screen()
	await _frames(2)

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


func _die(why: String) -> void:
	push_error(why)
	get_tree().quit(1)


func _v(k: String) -> Vector2i:
	var xy := Turn._xy(k)
	return Vector2i(xy[0], xy[1])


func _has_label_text(node: Node, wanted: String) -> bool:
	if node is Label and String(node.text).contains(wanted):
		return true
	for child in node.get_children():
		if _has_label_text(child, wanted):
			return true
	return false


func _check_construction_actions() -> bool:
	var p: Dictionary = Rules.player(g.plan, g.ME)
	var tile: Dictionary = g.plan.tiles[0]
	var old_tile := tile.duplicate(true)
	var old_techs: Array = p.techs.duplicate()
	var old_mapped: Dictionary = g._mapped.duplicate()
	var at := Vector2i(int(tile.x), int(tile.y))
	var index := at.y * int(g.plan.width) + at.x
	g._mapped[index] = true
	tile.owner = g.ME
	tile.erase("cityId")
	tile.erase("ownerCity")
	tile.building = null
	tile.erase("resource")
	if not p.techs.has("farming"):
		p.techs.append("farming")
	tile.terrain = "field"
	var farm_panel := TilePanel.build(g, at)
	var farm_ok := _has_label_text(farm_panel, "Tarla")
	farm_panel.free()
	if not p.techs.has("forestry"):
		p.techs.append("forestry")
	tile.terrain = "forest"
	var lumber_panel := TilePanel.build(g, at)
	var lumber_ok := _has_label_text(lumber_panel, "Odunçu")
	lumber_panel.free()
	tile.clear()
	tile.merge(old_tile, true)
	p.techs = old_techs
	g._mapped = old_mapped
	if not farm_ok:
		_die("FARM_ACTION_MISSING: owned field does not show Tarla construction")
		return false
	if not lumber_ok:
		_die("LUMBER_ACTION_MISSING: owned forest does not show Odunçu construction")
		return false
	return true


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

