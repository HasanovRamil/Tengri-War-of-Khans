class_name StateView
extends RefCounted
## The engine state (same shape as GameState in TS) → what GameMap draws, as one player sees it:
## unexplored tiles are clouds ("fog"), explored ones nobody of ours sees now are dimmed, and tiles
## seen only through spies (Kəşfiyyat) carry an eye mark.


## me = the player whose eyes we use ("" = see everything)
static func to_map(s: Dictionary, me := "") -> Dictionary:
	var w: int = s.width
	var vis := {}
	var explored: Array = []
	var intel := {}
	var mapped := {}
	if me != "":
		vis = Rules.visible_tiles(s, me)
		explored = Rules.player(s, me).explored
		# Böyük xəritə: rival land counts as explored at once; spy-only tiles get an eye mark
		mapped = Rules.mapped_tiles(s, me)
		intel = Rules.intel_tiles(s, me)
	# markets grow with their caravan partners
	var links := {}
	var owners := {}
	for t in s.tiles:
		var b = t.get("building")
		if b != null and b.type == "market" and t.get("owner"):
			owners[t.owner] = true
	for pid in owners:
		var l := Rules.caravan_links(s, pid)
		for k in l:
			links[k] = l[k].size()
	var tiles := []
	for t in s.tiles:
		var i: int = int(t.y) * w + int(t.x)
		if me != "" and (explored.size() <= i or explored[i] != 1) and not mapped.has(i) and not vis.has(i):
			tiles.append({"x": t.x, "y": t.y, "terrain": "fog", "resource": null, "building": null, "road": false, "owner": null, "city": null})
			continue
		var b = t.get("building")
		tiles.append({
			"x": t.x, "y": t.y, "terrain": t.terrain,
			"resource": t.get("resource"),
			"building": {"type": b.type, "level": b.get("level", 1), "grow": b.growIn > 0, "worked": b.worked} if b != null else null,
			"road": t.get("road", false),
			"owner": t.get("owner"),
			"city": t.get("cityId"),
			"dim": me != "" and not vis.has(i),
			"intel": intel.has(i),
			"links": links.get("%d,%d" % [t.x, t.y], 0),
			"mine": me != "" and t.get("owner") == me,
			"hurt": b != null and b.has("hp") and (me == "" or vis.has(i)),
			# a damaged road / bridge shows its health only while in sight
			"roadHp": t.get("roadHp") if t.get("road", false) and (me == "" or vis.has(i)) else null,
		})
	var cities := []
	var city_ids: Array = s.cities.keys()
	city_ids.sort()
	for id in city_ids:
		var c: Dictionary = s.cities[id]
		var i: int = int(c.y) * w + int(c.x)
		if me != "" and (explored.size() <= i or explored[i] != 1) and not mapped.has(i) and not vis.has(i):
			continue
		cities.append({"id": c.id, "name": c.name, "x": c.x, "y": c.y, "owner": c.get("owner"), "level": c.level, "capital": c.isCapital, "walls": c.walls})
	var players := []
	for p in s.players:
		players.append({"id": p.id, "civ": p.civId, "color": p.color, "name": p.name, "ai": p.isAI})
	# how each people stands with the viewer, as the soldiers' lights: mine green, at war red, the rest white
	var sides := {}
	if me != "":
		for p in s.players:
			sides[p.id] = "me" if p.id == me else ("foe" if Diplomacy.relation(s, me, p.id) == "war" else "neutral")
	return {"format": 1, "seed": s.seed, "width": s.width, "height": s.height, "mapType": s.get("mapType"), "players": players, "tiles": tiles, "cities": cities, "units": [], "sides": sides}
