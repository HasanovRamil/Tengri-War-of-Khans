extends SceneTree
## Soldiers' movement, engine only (fast, no window):
##   godot --headless --path godot -s res://tests/move_check.gd
## Every move order of the computer: did the unit reach the planned tile? If not: a fail event with
## its reason, or the unit died. Anything else is reported as unexplained.
## The replay: in the first frame that contains a move event, the unit stands on the event's "to"
## tile, and "from" is where the unit stood before. Exit 1 on any problem.
## MOVE_GAMES=quick: only the first game.

var problems: Array = []


func _init() -> void:
	Data.ensure()
	var games := [
		{"name": "medium-4", "size": 16, "n": 4, "map": "pangea", "rounds": 30, "seed": 501},
		{"name": "large-6-archipelago", "size": 20, "n": 6, "map": "archipelago", "rounds": 30, "seed": 502},
		{"name": "massive-9", "size": 32, "n": 9, "map": "continents", "rounds": 25, "seed": 503},
	]
	if OS.get_environment("MOVE_GAMES") == "quick":
		games = games.slice(0, 1)
	var t0 := Time.get_ticks_msec()
	for g in games:
		_play(g)
	print("\n%d problems, %.1f s" % [problems.size(), (Time.get_ticks_msec() - t0) / 1000.0])
	for p in problems.slice(0, 30):
		print("  ", p)
	quit(1 if problems.size() else 0)


func _play(cfg: Dictionary) -> void:
	var players := []
	for i in cfg.n:
		players.append({"civId": Data.civ_ids[(i * 7 + cfg.seed) % Data.civ_ids.size()], "isAI": true, "name": "P%d" % i, "ruler": i % 3})
	var s := MapGen.new_game({"seed": cfg.seed, "size": cfg.size, "mapType": cfg.map, "difficulty": "hard", "winMode": "conquest", "players": players})
	var moves := 0
	var reached := 0
	var died := 0
	var reasons := {}
	var replay_moves := 0
	for r in cfg.rounds:
		if s.over:
			break
		var all := {}
		for p in s.players:
			if p.alive:
				all[p.id] = AI.plan(s, p.id)
		var frames := [{"state": s, "events": 0}]
		var before := s
		s = Turn.resolve_round(s, all, frames)
		var ev: Array = s.lastEvents
		# orders → outcome
		var fail_of := {}
		for e in ev:
			if e.kind == "fail" and e.get("unitId"):
				fail_of[e.unitId] = e.text
		for pid in all:
			for o in all[pid]:
				if o.kind != "move":
					continue
				moves += 1
				var u = s.units.get(o.unitId)
				var moved_away := false
				for e in ev:
					if e.kind in ["move", "embark", "disembark"] and e.get("unitId") == o.unitId and e.kind != "move":
						moved_away = true
				if u != null and int(u.x) == int(o.x) and int(u.y) == int(o.y):
					reached += 1
				elif u == null:
					died += 1
				elif fail_of.has(o.unitId):
					reasons[fail_of[o.unitId]] = reasons.get(fail_of[o.unitId], 0) + 1
				elif _stopped_short(ev, o):
					# two rules stop a unit on the way without a fail event: a blocked path ("go as close as
					# possible") and an enemy that took the tile first (the move becomes an attack that walks closer)
					reasons["(yolda dayandı: yol bağlı / düşmən xananı əvvəl tutdu; oyunçuya səbəb deyilmir)"] = reasons.get("(yolda dayandı: yol bağlı / düşmən xananı əvvəl tutdu; oyunçuya səbəb deyilmir)", 0) + 1
				elif _moved_later(ev, o):
					reasons["(sonra başqa əmr: hücum/gəmi)"] = reasons.get("(sonra başqa əmr: hücum/gəmi)", 0) + 1
				else:
					problems.append("%s r%d: %s %s planned (%d,%d), stands (%d,%d), no reason" % [cfg.name, int(before.round), pid, o.unitId, o.x, o.y, u.x, u.y])
					if OS.get_environment("MOVE_DEBUG") != "":
						print("   was at (%d,%d); its orders: %s" % [before.units[o.unitId].x, before.units[o.unitId].y, str(all[pid].filter(func(x): return x.get("unitId") == o.unitId))])
						for e in ev:
							if e.get("unitId") == o.unitId or e.get("targetId") == o.unitId:
								print("     ", e)
		# replay frames vs move events
		var last_pos := {}
		for id in before.units:
			last_pos[id] = Vector2i(before.units[id].x, before.units[id].y)
		var fi := 1
		for i in ev.size():
			var e: Dictionary = ev[i]
			if e.kind != "move":
				continue
			replay_moves += 1
			var from := Vector2i(e.from[0], e.from[1])
			var to := Vector2i(e.to[0], e.to[1])
			if last_pos.has(e.unitId) and last_pos[e.unitId] != from:
				problems.append("%s r%d: move of %s starts at %s, the unit stood at %s" % [cfg.name, int(before.round), e.unitId, from, last_pos[e.unitId]])
			last_pos[e.unitId] = to
			while fi < frames.size() and int(frames[fi].events) <= i:
				fi += 1
			if fi >= frames.size():
				continue
			if _touched_between(ev, e.unitId, i + 1, int(frames[fi].events)):
				continue
			var fu = frames[fi].state.units.get(e.unitId)
			if fu != null and Vector2i(fu.x, fu.y) != to:
				problems.append("%s r%d: replay frame shows %s at (%d,%d), the move went to %s" % [cfg.name, int(before.round), e.unitId, fu.x, fu.y, to])
			if absi(to.x - from.x) > 6 or absi(to.y - from.y) > 6:
				problems.append("%s r%d: %s jumped %s → %s" % [cfg.name, int(before.round), e.unitId, from, to])
		# a unit that disembarks/embarks or is pushed has its own events: keep last_pos in step
	var pct := 100.0 * reached / maxf(1, moves)
	print("%s: %d rounds, %d move orders: %d reached (%.0f%%), %d died on the way, replay moves checked %d" % [cfg.name, int(s.round) - 1, moves, reached, pct, died, replay_moves])
	var rs := []
	for k in reasons:
		rs.append([reasons[k], k])
	rs.sort()
	rs.reverse()
	for x in rs:
		print("    %5d  %s" % [x[0], x[1]])


func _stopped_short(ev: Array, o: Dictionary) -> bool:
	for e in ev:
		if e.kind == "move" and e.get("unitId") == o.unitId and (int(e.to[0]) != int(o.x) or int(e.to[1]) != int(o.y)):
			return true
	return false


## another event after the move moved or carried the same unit (an attack's step, a ship)
func _moved_later(ev: Array, o: Dictionary) -> bool:
	for e in ev:
		if e.get("unitId") == o.unitId and e.kind in ["embark", "disembark", "attack", "raid"]:
			return true
	return false


func _touched_between(ev: Array, id: String, a: int, b: int) -> bool:
	for k in range(a, mini(b, ev.size())):
		var x: Dictionary = ev[k]
		if x.get("unitId") == id or x.get("targetId") == id:
			return true
	return false
