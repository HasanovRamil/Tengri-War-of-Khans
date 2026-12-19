class_name MapGen
extends RefCounted
## Port of src/game/mapgen.ts: a new game from options (same seed → the same map as in TypeScript).

const PALETTE := ["#e53935", "#1e88e5", "#43a047", "#fdd835", "#8e24aa", "#fb8c00", "#00bcd4", "#ec407a", "#6d4c41", "#f5f5f5", "#263238", "#c0ca33", "#1a237e", "#80cbc4", "#ff8a80", "#827717"]


static func sq(v: float) -> float:
	return v * v


static func _smooth(land: Array, size: int, passes: int, need: int) -> Array:
	for _pass in passes:
		var nxt := []
		for y in size:
			for x in size:
				var c := 0
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						var xx := x + dx
						var yy := y + dy
						if xx >= 0 and yy >= 0 and xx < size and yy < size and land[yy * size + xx]:
							c += 1
				nxt.append(c >= need)
		land = nxt
	return land


static func _blobs(s: Dictionary, size: int, count: int, radius: float, jitter: float, gap: float) -> Array:
	var centres := []
	var tries := 0
	while centres.size() < count and tries < count * 40:
		var x := 1 + Rules.rand(s) * (size - 3)
		var y := 1 + Rules.rand(s) * (size - 3)
		var close := false
		for c in centres:
			if Rules.dist(c[0], c[1], x, y) < radius * 1.6:
				close = true
				break
		tries += 1
		if close:
			continue
		centres.append([x, y, radius * (0.7 + Rules.rand(s) * 0.6)])
	var land := []
	for y in size:
		for x in size:
			var ds := []
			for c in centres:
				ds.append(Rules.hyp(c[0] - x, c[1] - y) - c[2])
			JS.stable_sort(ds, func(a, b): return a - b)
			var near: float = ds[0] if ds.size() > 0 else 99.0
			var second: float = ds[1] if ds.size() > 1 else 99.0
			var noise := (Rules.rand(s) - 0.5) * jitter
			var strait := gap > 0 and second - near < gap and near > -1
			land.append(near + noise < 0 and not strait)
	return land


static func _land_mask(s: Dictionary, size: int, type: String, players: int) -> Array:
	var cx := (size - 1) / 2.0
	var n := size * size
	var edge := func(x: int, y: int) -> float: return Rules.dist(x, y, cx, cx) / (size / 2.0)
	if type == "drylands":
		var land := []
		for i in n:
			land.append(Rules.rand(s) > 0.08 + sq(sq(edge.call(i % size, floori(i / float(size))))) * 0.5)
		return _smooth(land, size, 2, 4)
	if type == "lakes":
		var land := []
		for i in n:
			land.append(Rules.rand(s) > 0.12 + sq(sq(edge.call(i % size, floori(i / float(size))))) * 0.45)
		land = _smooth(land, size, 2, 4)
		var lakes := maxi(2, JS.jround(n / 55.0))
		for k in lakes:
			var lx := floori(Rules.rand(s) * size)
			var ly := floori(Rules.rand(s) * size)
			var r := 0.8 + Rules.rand(s) * 1.4
			for y in size:
				for x in size:
					if Rules.hyp(x - lx, y - ly) <= r:
						land[y * size + x] = false
		return land
	if type == "continents":
		var count := mini(5, maxi(2, ceili(players / 2.0)))
		return _smooth(_blobs(s, size, count, size / (4.2 if count >= 4 else 3.4), 1.6, 1.6), size, 1, 4)
	if type == "archipelago":
		return _smooth(_blobs(s, size, JS.jround(n / 22.0), 2.2, 1.2, 1.3), size, 1, 4)
	if type == "waterWorld":
		return _blobs(s, size, JS.jround(n / 34.0), 1.1, 0.6, 1)
	var land := []
	for y in size:
		for x in size:
			land.append(Rules.rand(s) > 0.25 + sq(edge.call(x, y)) * 0.55)
	return _smooth(land, size, 3, 5)


## opts: {seed, size, maxRounds, mapType, winMode, scoreLimit, difficulty, players: [{civId, isAI, name, team, ruler, rulerId}], teamMode, diplomacyMode}
static func new_game(opts: Dictionary, pick = null) -> Dictionary:
	Data.ensure()
	var size: int = opts.get("size", 14)
	# "simple" is the default and is not stored (older saves have no mode)
	var mode = opts.get("diplomacyMode")
	if mode != "alliance" and mode != "noAlliance":
		mode = ""
	var seed: int = opts.get("seed", randi() % 1000000000)
	var win_mode: String = opts.get("winMode", "score")
	var s := {
		"seed": seed,
		"rngState": seed,
		"width": size,
		"height": size,
		"tiles": [],
		"cities": {},
		"units": {},
		"players": [],
		"round": 1,
		"maxRounds": opts.get("maxRounds", 30 if win_mode == "rounds" else int(Data.game.maxRoundsOpen)),
		"nextId": 1,
		"over": false,
		"lastEvents": [],
		"winMode": win_mode,
		"scoreLimit": opts.get("scoreLimit", int(Data.game.defaultScoreLimit)),
		"mapType": opts.get("mapType", "pangea"),
		"difficulty": opts.get("difficulty", "normal"),
		"diplomacy": {"relations": {}, "since": {}, "offers": []},
	}
	var players: Array = opts.players
	var land := _land_mask(s, size, s.mapType, players.size())
	var capital_spots := _pick_spots(size, players.size(), func(i): return land[i])
	# 1.5 = the capital and all 8 neighbours (the whole 3x3 territory) are land on every map type,
	# so a palace never stands half in the sea
	var home_r := 1.5
	for sp in capital_spots:
		for y in size:
			for x in size:
				if Rules.hyp(x - sp[0], y - sp[1]) <= home_r:
					land[y * size + x] = true
	if s.mapType == "continents" or s.mapType == "pangea":
		_sprinkle_islets(s, size, land)

	for y in size:
		for x in size:
			var is_land_tile: bool = land[y * size + x]
			var r := Rules.rand(s)
			var t := {"x": x, "y": y, "terrain": "field"}
			if not is_land_tile:
				t.terrain = "water"
			elif r < 0.3:
				t.terrain = "forest"
			elif r < 0.42:
				t.terrain = "mountain"
			s.tiles.append(t)
	for t in s.tiles:
		if t.terrain != "water":
			continue
		var near := false
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var n = Rules.tile_at(s, t.x + dx, t.y + dy)
				if n != null and n.terrain != "water" and n.terrain != "ocean":
					near = true
		if not near:
			t.terrain = "ocean"
	for t in s.tiles:
		if t.terrain != "water" and t.terrain != "ocean":
			continue
		var coast := false
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var n = Rules.tile_at(s, t.x + dx, t.y + dy)
				if n != null and n.terrain != "water" and n.terrain != "ocean":
					coast = true
		if coast:
			if Rules.rand(s) < 0.3:
				t.resource = "fish"
		elif Rules.rand(s) < 0.07:
			t.resource = "pearl"
	for t in s.tiles:
		if t.terrain == "mountain" and Rules.rand(s) < 0.3:
			t.resource = "gold"
		if t.terrain == "forest" and Rules.rand(s) < 0.3:
			t.resource = "animal"
		if t.terrain == "field" and Rules.rand(s) < 0.2:
			t.resource = "fruit"

	var land_tiles := []
	for t in s.tiles:
		if t.terrain == "field" or t.terrain == "forest":
			land_tiles.append(t)
	var spots := []
	for sp in capital_spots:
		spots.append(Rules.tile_at(s, sp[0], sp[1]))
	for i in players.size():
		var po: Dictionary = players[i]
		var civ: Dictionary = Data.civs[po.civId]
		var lead := _roster_lead(po.civId, po.get("rulerId"))
		var level = lead.get("ruler") if not lead.is_empty() else po.get("ruler")
		var p := {
			"id": "p%d" % i,
			"civId": po.civId,
			"name": po.get("name", civ.short),
			"color": civ.color,
			"isAI": po.isAI,
			"resources": {"food": 6, "wood": 4, "stone": 2, "gold": 4},
			"techs": Data.starting_techs(po.civId, mode, level),
			"rebellion": 0,
			"alive": true,
			"commandersUsed": 0,
			"explored": [],
			"villagers": 0,
		}
		var ruler = level
		if ruler is int and ruler >= 0 and ruler <= 2:
			p.ruler = ruler
		if not lead.is_empty():
			p.rulerId = lead.id
		if po.isAI:
			for dd in Data.game.difficulties:
				if dd.id == s.difficulty:
					for k in ["food", "wood", "stone", "gold"]:
						p.resources[k] += dd.start[k]
		s.players.append(p)
		var spot: Dictionary = spots[i]
		spot.terrain = "field"
		spot.erase("resource")
		var id := "c%d" % s.nextId
		s.nextId += 1
		s.cities[id] = {"id": id, "name": civ.cityNames[0], "x": spot.x, "y": spot.y, "owner": p.id, "level": 1, "pop": 0, "isCapital": true, "commanderGiven": false, "walls": false}
		spot.cityId = id
		Rules.claim_territory(s, s.cities[id])
		var kid := "u%d" % s.nextId
		s.nextId += 1
		s.units[kid] = {
			"id": kid, "owner": p.id, "type": "king",
			"name": lead.name if not lead.is_empty() else (Data.rulers[civ.id].az[p.ruler] if p.has("ruler") else civ.king),
			"x": spot.x, "y": spot.y, "hp": 20, "startX": spot.x, "startY": spot.y,
			"moved": false, "attacked": false, "fresh": false,
		}

	var shuffled := Rules.shuffle(s, land_tiles.duplicate())
	var village_no := 1
	for t in shuffled:
		if t.get("cityId"):
			continue
		var too_close := false
		for cid in s.cities:
			var c: Dictionary = s.cities[cid]
			if Rules.idist(c.x, c.y, t.x, t.y) < 3:
				too_close = true
				break
		if too_close:
			continue
		t.terrain = "field"
		t.erase("resource")
		var id := "c%d" % s.nextId
		s.nextId += 1
		s.cities[id] = {"id": id, "name": "Kənd %d" % village_no, "x": t.x, "y": t.y, "owner": null, "level": 1, "pop": 0, "isCapital": false, "commanderGiven": false, "walls": false}
		village_no += 1
		t.cityId = id
	if mode != "":
		s.diplomacyMode = mode
	# team mode: no alliances at all in İttifaqsız mode
	if opts.get("teamMode", false) and mode != "noAlliance":
		s.teamMode = true
		for i in players.size():
			if players[i].get("team") != null:
				s.players[i].team = players[i].team
		for a in s.players:
			for b in s.players:
				if a.id < b.id and a.get("team") != null and a.get("team") == b.get("team"):
					Diplomacy.set_relation(s, a.id, b.id, "alliance")
					if not a.has("met"):
						a.met = []
					if not a.met.has(b.id):
						a.met.append(b.id)
					if not b.has("met"):
						b.met = []
					if not b.met.has(a.id):
						b.met.append(a.id)
	distinct_colors(s.players)
	for p in s.players:
		Rules.update_explored(s, p.id)
	var ids: Array = s.players.map(func(p): return p.id)
	var seeded := TurnOrder.SeededPick.new(seed)  # kept in a variable: a Callable alone does not keep it alive
	var picker: Callable = pick if pick != null else seeded.pick
	var lot := TurnOrder.draw_turn_order(ids, picker)
	s.turnOrder = lot.order
	s.turnDraw = lot.draw
	TurnOrder.ensure(s)  # the fair schedule, made once from the drawn order
	return s


static func color_gap(a: String, b: String) -> float:
	var r1 := a.substr(1, 2).hex_to_int()
	var g1 := a.substr(3, 2).hex_to_int()
	var b1 := a.substr(5, 2).hex_to_int()
	var r2 := b.substr(1, 2).hex_to_int()
	var g2 := b.substr(3, 2).hex_to_int()
	var b2 := b.substr(5, 2).hex_to_int()
	var rm := (r1 + r2) / 2.0
	return sqrt((2 + rm / 256.0) * sq(r1 - r2) + 4 * sq(g1 - g2) + (2 + (255 - rm) / 256.0) * sq(b1 - b2))


static func distinct_colors(players: Array, min_gap := 150.0) -> void:
	var order := players.duplicate()
	JS.stable_sort(order, func(a, b): return int(a.isAI) - int(b.isAI))
	var taken := []
	var gap := func(c: String) -> float:
		if taken.is_empty():
			return 999.0
		var m := INF
		for t in taken:
			m = minf(m, color_gap(t, c))
		return m
	for p in order:
		if gap.call(p.color) < min_gap:
			var best: String = p.color
			var best_gap: float = gap.call(p.color)
			for c in PALETTE:
				var g: float = gap.call(c)
				if g > best_gap:
					best_gap = g
					best = c
			p.color = best
		taken.append(p.color)


static func _sprinkle_islets(s: Dictionary, size: int, land: Array) -> void:
	var clear := func(x: int, y: int, r: int) -> bool:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var xx := x + dx
				var yy := y + dy
				if xx >= 0 and yy >= 0 and xx < size and yy < size and land[yy * size + xx]:
					return false
		return true
	var spots := []
	for y in range(1, size - 1):
		for x in range(1, size - 1):
			spots.append([x, y])
	Rules.shuffle(s, spots)
	for sp in spots:
		var x: int = sp[0]
		var y: int = sp[1]
		if not clear.call(x, y, 3) or Rules.rand(s) < 0.35:
			continue
		land[y * size + x] = true
		var extra := floori(Rules.rand(s) * 4)
		var dirs := [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [-1, -1], [1, -1], [-1, 1]]
		Rules.shuffle(s, dirs)
		for k in extra:
			var xx: int = x + dirs[k][0]
			var yy: int = y + dirs[k][1]
			if xx >= 1 and yy >= 1 and xx < size - 1 and yy < size - 1:
				land[yy * size + xx] = true


static func _pick_spots(size: int, count: int, is_land_at: Callable) -> Array:
	var cx := (size - 1) / 2.0
	var all := []
	for y in range(1, size - 1):
		for x in range(1, size - 1):
			if Rules.dist(x, y, cx, cx) < size / 2.0 - 1:
				all.append([x, y])
	var landy := all.filter(func(t): return is_land_at.call(t[1] * size + t[0]))
	var use_land := landy.size() >= count * 4
	var pool: Array = landy if use_land else all
	var spots := []
	for i in count:
		var best: Array = pool[0]
		var best_d := -1.0
		for t in pool:
			var taken := false
			for o in spots:
				if o[0] == t[0] and o[1] == t[1]:
					taken = true
					break
			if taken:
				continue
			var d: float
			if spots.size():
				d = INF
				for o in spots:
					d = minf(d, Rules.dist(o[0], o[1], t[0], t[1]))
			else:
				d = 99 - Rules.dist(t[0], t[1], 2, 2)
			if not use_land and is_land_at.call(t[1] * size + t[0]):
				d += 0.5
			if d > best_d:
				best_d = d
				best = t
		spots.append(best)
	return spots

## A roster ruler that leads this civ, or {}; its old id ("ottoman:3") gives the ruler level (rosterLead)
static func _roster_lead(civ_id: String, ruler_id) -> Dictionary:
	if not (ruler_id is String) or not Data.roster.has(ruler_id):
		return {}
	var r: Dictionary = Data.roster[ruler_id]
	if r.civId != civ_id or not r.has("unitType"):
		return {}
	var out := {"id": r.id, "name": r.name}
	if r.get("legacy") is String:
		var lvl := int(str(r.legacy).split(":")[1]) - 1
		if lvl >= 0 and lvl <= 2:
			out.ruler = lvl
	return out
