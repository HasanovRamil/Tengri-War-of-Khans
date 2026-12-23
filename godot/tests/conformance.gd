extends SceneTree
## Conformance: the GDScript engine must play exactly like the TypeScript engine.
## Fixtures: npx tsx scripts/conformance.ts  →  tests/conformance/games.json
## (after any change of a rule or of the computer player: run it again and commit games.json with the change)
## Run:      godot --headless --path godot -s res://tests/conformance.gd [-- quick]
## Per game: the new map, then for every round the computer's orders and the state after the round.
## On the first difference the Godot state is written to /tmp/godot_conf_G_R.json; compare with
##   npx tsx scripts/conformance.ts dump G R


func _init() -> void:
	var quick := OS.get_cmdline_user_args().has("quick")
	var games: Array = JS.load_json("res://tests/conformance/games.json")
	var bad := 0
	var rounds_ok := 0
	var t0 := Time.get_ticks_msec()
	for gi in games.size():
		var g: Dictionary = games[gi]
		var s := MapGen.new_game(g.opts)
		if _hash_state(s) != g.start:
			print("FAIL game %d: new map differs" % gi)
			_dump(s, gi, 0)
			bad += 1
			continue
		var ok := true
		var tr := Achievements.new_tracker()
		for r in g.rounds.size():
			if quick and r >= 5:
				break
			var want: Dictionary = g.rounds[r]
			for pid in want.orders:
				if not Rules.player(s, pid).isAI:
					continue  # a person's orders come from the fixture as they are
				var mine := AI.plan(s, pid)
				# Mirror the deterministic reciprocal-war probe injected by scripts/conformance.ts.
				if int(s.round) % 13 == 0:
					var alive_players: Array = s.players.filter(func(candidate): return candidate.alive)
					if alive_players.size() >= 2 and Diplomacy.relation(s, alive_players[0].id, alive_players[1].id) != "war":
						if pid == alive_players[0].id:
							mine.append({"kind": "declareWar", "target": alive_players[1].id})
						elif pid == alive_players[1].id:
							mine.append({"kind": "declareWar", "target": alive_players[0].id})
				if Canon.text(mine) != Canon.text(want.orders[pid]):
					print("FAIL game %d round %d: orders of %s differ\n  godot: %s\n  ts:    %s" % [gi, r + 1, pid, Canon.text(mine).left(600), Canon.text(want.orders[pid]).left(600)])
					_dump(s, gi, r)
					ok = false
					break
			if not ok:
				break
			var before := s
			s = Turn.resolve_round(s, want.orders)
			Achievements.track_round(tr, before, s)
			if _hash_state(s) != want.hash:
				print("FAIL game %d round %d: state differs after the round (Godot %s, TS %s)" % [gi, r + 1, _hash_state(s), want.hash])
				_dump(s, gi, r + 1)
				ok = false
				break
			rounds_ok += 1
		if ok and not quick and g.has("ach") and _ach_hash(s, tr) != g.ach:
			print("FAIL game %d: achievement counts differ (Godot %s, TS %s)\n  godot: %s" % [gi, _ach_hash(s, tr), g.ach, _ach_text(s, tr).left(2000)])
			ok = false
		if ok:
			print("ok   game %d (%s, %d players, %d rounds)" % [gi, g.opts.mapType, g.opts.players.size(), g.rounds.size()])
		else:
			bad += 1
	print("%s: %d games, %d rounds equal, %.1f s" % ["all equal" if bad == 0 else "%d games differ" % bad, games.size(), rounds_ok, (Time.get_ticks_msec() - t0) / 1000.0])
	quit(1 if bad else 0)


## The same as achievementCheck() in scripts/conformance.ts
func _ach_text(s: Dictionary, tr: Dictionary) -> String:
	var humans := 0
	for p in s.players:
		if not p.isAI:
			humans += 1
	var out := {"tracker": tr}
	for p in s.players:
		var sum := Achievements.game_summary(tr, s, p.id, {"online": p.id == "p1", "humans": humans, "finished": true})
		var progress := Achievements.apply_summary({}, sum)
		out[p.id] = {"sum": sum, "progress": progress, "unlocked": Achievements.evaluate(progress, [])}
	return Canon.text(out)


func _ach_hash(s: Dictionary, tr: Dictionary) -> String:
	return _ach_text(s, tr).sha256_text().substr(0, 16)


## Ignore presentation-only replay markers when comparing gameplay state across engines.
func _hash_state(state: Dictionary) -> String:
	var comparable: Dictionary = state.duplicate(true)
	var events: Array = comparable.get("lastEvents", [])
	comparable["lastEvents"] = events.filter(func(event): return event.get("kind", "") != "movementBoundary")
	return Canon.hash16(comparable)


func _dump(s: Dictionary, g: int, r: int) -> void:
	var f := FileAccess.open((OS.get_environment("TEMP").replace("\\", "/") if OS.get_name() == "Windows" else "/tmp").path_join("godot_conf_%d_%d.json" % [g, r]), FileAccess.WRITE)
	f.store_string(Canon.text(s))
