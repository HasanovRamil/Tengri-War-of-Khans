extends Node
## What a turn costs on the real game screen: godot --path godot --rendering-driver opengl3 res://tests/perf_probe.tscn
## Prints the milliseconds of the parts the player waits for (order, redraw, selection, the computers' plan, the round).
func _t(name: String, f: Callable, n := 5) -> void:
	var t0 := Time.get_ticks_usec()
	for i in n:
		f.call()
	print("%-28s %7.1f ms" % [name, (Time.get_ticks_usec() - t0) / 1000.0 / n])


func _ready() -> void:
	App.seen_once("first_ai_game")
	var players := []
	for i in 9:
		players.append({"civId": Data.civ_ids[i], "isAI": i > 0, "name": "P%d" % i, "ruler": 2})
	var s := MapGen.new_game({"seed": 1000, "size": 32, "mapType": "continents", "difficulty": "hard", "players": players})
	for r in int(OS.get_environment("ROUNDS") if OS.get_environment("ROUNDS") != "" else "14"):
		var all := {}
		for p in s.players:
			if p.alive:
				all[p.id] = AI.plan(s, p.id)
		s = Turn.resolve_round(s, all)
	App.pending = {"save": {"mode": "ai", "state": s, "orders": [], "me": "p0", "pending": {}}}
	var g: Node = load("res://scenes/game.tscn").instantiate()
	add_child(g)
	for i in 20:
		await get_tree().process_frame
	print("round %d, units %d, mine %d" % [int(s.round), s.units.size(), s.units.values().filter(func(u): return u.owner == "p0").size()])
	var mine: Array = s.units.values().filter(func(u): return u.owner == "p0")
	_t("clone", func(): Turn.clone(s))
	_t("visible_tiles", func(): Rules.visible_tiles(s, "p0"))
	_t("mapped_tiles", func(): Rules.mapped_tiles(s, "p0"))
	_t("intel_tiles", func(): Rules.intel_tiles(s, "p0"))
	_t("StateView.to_map", func(): StateView.to_map(s, "p0"))
	var m := StateView.to_map(s, "p0")
	_t("map.load_data", func(): g.map.load_data(m))
	_t("_sync_units", func(): g._sync_units(g.plan))
	_t("_refresh_hud", func(): g._refresh_hud())
	for f in ["_refresh_cards", "_refresh_rank", "_refresh_rail", "_refresh_wide", "_refresh_unit_bar", "_refresh_sheet"]:
		_t("  " + f, func(): g.call(f))
	_t("  score", func(): Rules.score(s, "p0"))
	_t("  income", func(): Rules.player_income(s, Rules.player(s, "p0")))
	_t("_redraw", func(): g._redraw())
	_t("select my unit", func(): g.select_tile(Vector2i(mine[0].x, mine[0].y)))
	_t("_save", func(): g._save())
	_t("research screen", func(): g.open_screen("research"), 2)
	g.close_screen()
	_t("AI.plan ×8", func():
		for p in s.players:
			if p.isAI:
				AI.plan(s, p.id), 1)
	var all := {}
	for p in s.players:
		all[p.id] = AI.plan(s, p.id)
	_t("resolve_round", func(): Turn.resolve_round(s, all), 2)
	_t("resolve_round + replay", func(): Turn.resolve_round(s, all, [{"state": s, "events": 0}]), 2)
	var t0 := Time.get_ticks_usec()
	for i in 60:
		await get_tree().process_frame
	print("idle frame %.1f ms, draw calls %d, video memory %d MB" % [(Time.get_ticks_usec() - t0) / 60000.0, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576)])
	get_tree().quit()
