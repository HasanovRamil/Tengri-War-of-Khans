class_name AI
extends RefCounted
## Port of src/game/ai.ts: the computer plans against a private copy of the state and keeps only
## the orders that succeed there.

const FORK_PICK := {
	"military": ["granary", "stirrup", "armor", "cannonShips", "madrasa"],
	"economy": ["trade", "stirrup", "armor", "harbourTrade", "divan"],
	"defense": ["granary", "stirrup", "castle", "harbourTrade", "madrasa"],
	"maneuver": ["granary", "camp", "armor", "harbourTrade", "madrasa"],
	"naval": ["trade", "stirrup", "armor", "cannonShips", "divan"],
}
const PREF_EXPAND := ["bargir", "kipchak", "keshik", "cossack", "sakaArcher", "rider", "horseArcher", "warrior", "archer", "spearman", "militia"]
const PREF_LATE := ["samurai", "teppo", "grenadier", "conquistador", "keshik", "cossack", "longbowman", "chukonu", "legionary", "guard", "phalanx", "spartan", "berserker", "immortal", "sakaArcher", "boru", "ghulam", "elephant", "kipchak", "qizilbash", "janissary", "lancer", "horseArcher", "rider", "archer", "zamburak", "catapult", "spearman", "warrior"]
const RES := ["food", "wood", "stone", "gold"]


static var _islands_cache_key := ""
static var _islands_cache := PackedInt32Array()


static func islands(s: Dictionary) -> PackedInt32Array:
	var key := "%s:%d:%d:%d:%s" % [str(s.get("seed", "")), int(s.width), int(s.height), s.tiles.size(), str(s.get("mapType", ""))]
	if key == _islands_cache_key and _islands_cache.size() == s.tiles.size():
		return _islands_cache
	var n: int = s.tiles.size()
	var w: int = s.width
	var id := PackedInt32Array()
	id.resize(n)
	id.fill(-1)
	var nxt := 0
	for i in n:
		if id[i] != -1 or not Rules.is_land(s.tiles[i]):
			continue
		var stack := [i]
		id[i] = nxt
		while stack.size():
			var j: int = stack.pop_back()
			var t: Dictionary = s.tiles[j]
			for nb in Rules.neighbors(s, t.x, t.y):
				var k: int = int(nb.y) * w + int(nb.x)
				if id[k] == -1 and (Rules.is_land(nb) or nb.get("road", false)):
					id[k] = nxt
					stack.append(k)
		nxt += 1
	_islands_cache_key = key
	_islands_cache = id
	return id


static func fork_skip(p: Dictionary, tech_id: String) -> bool:
	var t = null
	for x in Data.tree_for(p.civId):
		if x.id == tech_id:
			t = x
			break
	if t == null or t.get("excludes") == null:
		return false
	var want := []
	for id in FORK_PICK[Data.civs[p.civId].style]:
		want.append(Data.civ_tech_id(p.civId, id))
	return not want.has(t.id) and want.has(t.excludes)


## A villager's first workplaces, best first: they bring wood or food (the lumber hut costs food only)
const FIRST_JOBS := ["lumber", "hunter", "gatherer", "farm", "fishery"]


static func _jobs_with(s: Dictionary, p: Dictionary, ids: Array) -> Array:
	var q := p.duplicate()
	q.techs = ids
	var can := {}
	for t in s.tiles:
		if t.get("owner") == p.id:
			for b in Rules.buildable_here(s, q, t):
				can[b] = true
	return FIRST_JOBS.filter(func(b): return can.has(b))


## Neither a villager nor a workplace: no income but gold
static func _idle(s: Dictionary, p: Dictionary) -> bool:
	if p.villagers != 0:
		return false
	for t in s.tiles:
		if t.get("owner") == p.id and t.get("building") != null and Rules.is_workplace(t.building.type):
			return false
	return true


## The computer's orders for one player this round
static func plan(state: Dictionary, pid: String) -> Array:
	var original_player := Rules.player(state, pid)
	if not original_player.alive:
		return []
	var s := Turn.clone(state)
	for id in s.units:
		var u0: Dictionary = s.units[id]
		u0.startX = u0.x
		u0.startY = u0.y
		u0.moved = false
		u0.attacked = false
	var p := Rules.player(s, pid)
	if not p.alive:
		return []
	var w: int = s.width
	var orders := []
	var try_order := func(o: Dictionary) -> bool:
		var ev := []
		Turn.apply_order(s, p, o, ev)
		for e in ev:
			if e.kind == "fail":
				return false
		orders.append(o)
		return true

	# 0. diplomacy
	var rng := [JS.u32(JS.i32(JS.i32(state.seed) ^ JS.i32(state.round * 7919)) ^ JS.i32(int(pid.substr(1)) * 104729))]
	var rnd := func() -> float:
		rng[0] = JS.u32(rng[0] * 1664525 + 1013904223)
		return rng[0] / 4294967296.0
	for o in Diplomacy.ai_diplomacy(s, pid, rnd):
		try_order.call(o)
	var diff: String = state.get("difficulty", "normal") if TurnOrder.is_bot(p) else "normal"
	var lazy := func() -> bool: return diff == "easy" and rnd.call() < 0.5

	# 0b. a kingdom with neither a villager nor a workplace: its first wood, food and research go to a
	# workplace. A barracks bought first left such a rival stuck for the whole game (ai.ts)
	var first := _idle(s, p) and _jobs_with(s, p, p.techs).is_empty()

	# 1. research
	var at_war := false
	for o in s.players:
		if o.alive and o.id != pid and p.get("met", []).has(o.id) and Diplomacy.relation(s, pid, o.id) == "war":
			at_war = true
			break
	var techs := []
	for id in Rules.available_techs(p, s.get("diplomacyMode", "")):
		if not fork_skip(p, id):
			techs.append(Data.all_techs[id])
	# the barracks techs (Dəmirçilik, Atçılıq, Ox atma, Mühasirə) count one tier cheaper
	var barracks_ids := []
	for lvl_techs in Data.buildings.barracksLevelTechs:
		for bid in lvl_techs:
			barracks_ids.append(Data.civ_tech_id(p.civId, bid))
	JS.stable_sort(techs, func(a, b):
		if at_war and a.id == "embassy":
			return -1
		if at_war and b.id == "embassy":
			return 1
		return (int(a.tier) - (1 if barracks_ids.has(a.id) else 0)) - (int(b.tier) - (1 if barracks_ids.has(b.id) else 0)))
	if first:
		var ranks := {}
		for t in techs:
			var jobs := _jobs_with(s, p, p.techs + [t.id])
			ranks[t.id] = FIRST_JOBS.find(jobs[0]) if jobs.size() else FIRST_JOBS.size()
		JS.stable_sort(techs, func(a, b): return ranks[a.id] - ranks[b.id])
	for t in techs:
		if p.resources.gold - 2 >= Data.tech_cost(t, Rules.cities_of(s, pid).size(), p.civId, p.techs, s.get("diplomacyMode", "")):
			if not lazy.call():
				try_order.call({"kind": "research", "techId": t.id})
			break

	# 1b. one barracks per city; the wood for a first workplace is kept back
	var left: Dictionary = p.resources.duplicate()
	var barracks_cost := Rules.building_cost(p, "barracks")
	for k in barracks_cost:
		left[k] -= barracks_cost[k]
	var job_first := _idle(s, p)
	if job_first:
		for b in _jobs_with(s, p, p.techs):
			if Rules.can_afford(left, Rules.building_cost(p, b)):
				job_first = false
				break
	if not job_first and Rules.can_afford(p.resources, Rules.building_cost(p, "barracks")):
		for c in Rules.cities_of(s, pid):
			if Rules.city_barracks_level(s, c.id) > 0:
				continue
			var spot = null
			for t in s.tiles:
				if t.get("ownerCity") == c.id and Rules.buildable_here(s, p, t).has("barracks"):
					spot = t
					break
			if spot != null and try_order.call({"kind": "build", "x": spot.x, "y": spot.y, "building": "barracks"}):
				break

	# 2. one market per city
	if Rules.can_afford(p.resources, Rules.building_cost(p, "market")):
		for c in Rules.cities_of(s, pid):
			var spot = null
			for t in s.tiles:
				if t.get("ownerCity") == c.id and Rules.buildable_here(s, p, t).has("market"):
					spot = t
					break
			if spot != null and try_order.call({"kind": "build", "x": spot.x, "y": spot.y, "building": "market"}):
				break

	# economy on own tiles
	for t in s.tiles:
		if t.get("owner") != pid:
			continue
		for b in Rules.buildable_here(s, p, t):
			if b == "road" or b == "walls" or b == "port" or b == "barracks":
				continue
			var cost := Rules.building_cost(p, b)
			# before the first villager: no mines, and never the food he costs
			if p.villagers == 0 and (not FIRST_JOBS.has(b) or p.resources.food - cost.get("food", 0) < 2):
				break
			if Rules.can_afford(p.resources, cost):
				try_order.call({"kind": "build", "x": t.x, "y": t.y, "building": b})
			break

	# 2b. market exchange
	if Rules.markets_of(s, pid).size():
		var rich = null
		for k in RES:
			if p.resources[k] >= 12:
				rich = k
				break
		var poor = null
		for k in RES:
			if p.resources[k] <= 2 and k != rich:
				poor = k
				break
		if rich != null and poor != null:
			for i in 2:
				try_order.call({"kind": "exchange", "give": rich, "get": poor})

	# land masses and what lies beyond the sea
	var isle := islands(s)
	var seen := func(x: int, y: int) -> bool: return p.explored[y * w + x] == 1
	var target_cities := []
	for id in s.cities:
		var c: Dictionary = s.cities[id]
		if c.get("owner") != pid and Diplomacy.hostile(s, pid, c.get("owner")) and seen.call(c.x, c.y):
			target_cities.append(c)
	var home_isles := {}
	for c in Rules.cities_of(s, pid):
		home_isles[isle[int(c.y) * w + int(c.x)]] = true
	var overseas := target_cities.filter(func(c): return not home_isles.has(isle[int(c.y) * w + int(c.x)]))
	var nothing_at_home := not target_cities.any(func(c): return home_isles.has(isle[int(c.y) * w + int(c.x)]))
	var fog_tiles := []
	for t in s.tiles:
		if not seen.call(t.x, t.y) and t.terrain != "ocean":
			fog_tiles.append(t)
	var home_fog := fog_tiles.any(func(t): return home_isles.has(isle[int(t.y) * w + int(t.x)]))
	var explore: bool = nothing_at_home and overseas.is_empty() and not home_fog and fog_tiles.size() > 0
	var need_fleet: bool = nothing_at_home and (overseas.size() > 0 or explore)

	# 2a. ports
	if p.techs.has("sailing") or (need_fleet and p.techs.has("fishing")):
		for c in Rules.cities_of(s, pid):
			var has_port := false
			for t in s.tiles:
				if t.get("ownerCity") == c.id and t.get("building") != null and t.building.type == "port":
					has_port = true
					break
			if has_port:
				continue
			var spot = null
			for t in s.tiles:
				if t.get("ownerCity") == c.id and Rules.buildable_here(s, p, t).has("port"):
					spot = t
					break
			if spot != null and Rules.can_afford(p.resources, Rules.building_cost(p, "port")):
				try_order.call({"kind": "build", "x": spot.x, "y": spot.y, "building": "port"})

	# 2b. villagers
	var idle_count := 0
	for t in s.tiles:
		var b = t.get("building")
		if t.get("owner") == pid and b != null and not b.worked and Rules.is_workplace(b.type):
			idle_count += 1
	var reserve := 3 if Rules.army_count(s, pid) < 2 and p.villagers > 0 else 0
	var cs0 := Rules.cities_of(s, pid)
	var home = cs0[0] if cs0.size() else null
	var i := Rules.free_villagers(s, pid)
	while i < idle_count and home != null:
		if not Rules.can_train_villager(s, pid) or p.resources.food - 2 < reserve:
			break
		try_order.call({"kind": "trainVillager", "cityId": home.id})
		i += 1
	for t in s.tiles:
		var b = t.get("building")
		if t.get("owner") != pid or b == null or b.worked or not Rules.is_workplace(b.type):
			continue
		if Rules.free_villagers(s, pid) <= 0:
			break
		try_order.call({"kind": "assign", "x": t.x, "y": t.y, "on": true})

	# 2c. raise worked buildings
	for t in s.tiles:
		var b = t.get("building")
		if t.get("owner") != pid or b == null or not b.worked or Rules.upgrade_blocker(p, t) != null:
			continue
		var cost = Rules.upgrade_cost(p, t)
		if cost != null and Rules.can_afford(p.resources, cost):
			try_order.call({"kind": "upgrade", "x": t.x, "y": t.y})
	# 2c. barracks upgrade
	for t in s.tiles:
		var b = t.get("building")
		if t.get("owner") != pid or b == null or b.type != "barracks" or Rules.upgrade_blocker(p, t) != null:
			continue
		var cost = Rules.upgrade_cost(p, t)
		if cost != null and Rules.can_afford(p.resources, cost):
			try_order.call({"kind": "upgrade", "x": t.x, "y": t.y})

	# 2d. ports
	for t in s.tiles:
		var b = t.get("building")
		if t.get("owner") != pid or b == null or b.type != "port" or Rules.upgrade_blocker(p, t) != null:
			continue
		var cost = Rules.upgrade_cost(p, t)
		if cost != null:
			var c2: Dictionary = cost.duplicate()
			c2.gold = cost.get("gold", 0) + 2
			if Rules.can_afford(p.resources, c2):
				try_order.call({"kind": "upgrade", "x": t.x, "y": t.y})
	# 2e. bigger ships
	for u in Rules.units_of(s, pid):
		if not Rules.is_naval(u.type) or u.fresh or u.moved or u.attacked:
			continue
		var info := Rules.ship_upgrade_info(s, u)
		if not info.has("text"):
			var c3: Dictionary = info.cost.duplicate()
			c3.gold = info.cost.get("gold", 0) + 2
			if Rules.can_afford(p.resources, c3):
				try_order.call({"kind": "upgradeShip", "unitId": u.id})

	# 3. units
	var vis := Rules.visible_tiles(s, pid)
	var nearest := func(u: Dictionary, list: Array):
		var best = null
		var bd := INF
		for g in list:
			var d := Rules.dist(u.x, u.y, g.x, g.y)
			if d < bd:
				bd = d
				best = g
		return best
	var step_toward := func(u: Dictionary, goal) -> void:
		var best = null
		var bd := Rules.dist(u.x, u.y, goal.x, goal.y)
		for k in Rules.reachable(s, u):
			var xy := Turn._xy(k)
			var d := Rules.dist(xy[0], xy[1], goal.x, goal.y)
			if d < bd:
				bd = d
				best = xy
		if best != null:
			try_order.call({"kind": "move", "unitId": u.id, "x": best[0], "y": best[1]})

	for t in s.tiles:
		var b = t.get("building")
		if t.get("owner") == pid and ((b != null and b.get("hp") != null) or t.get("roadHp") != null):
			try_order.call({"kind": "repair", "x": t.x, "y": t.y})

	# a bridge cuts the enemy's way across the water; a plain road only once there is nothing better to do
	var raid := func(u: Dictionary, roads: bool) -> bool:
		var me = s.units.get(u.id)
		if me == null or me.attacked or me.type == "king" or (diff == "easy" and rnd.call() < 0.5):
			return false
		var r: int = Rules.unit_stats(s, me).range
		var best = null
		for y in range(me.y - r, me.y + r + 1):
			for x in range(me.x - r, me.x + r + 1):
				if not vis.has(y * w + x):
					continue
				var opts := Rules.raid_targets(s, me, x, y)
				if opts.is_empty():
					continue
				var bridge := Rules.is_bridge(s.tiles[y * w + x])
				var target := "villager" if opts.has("villager") else ("building" if opts.has("building") else "road")
				if target == "road" and not bridge and not roads:
					continue
				var d := 0 if target == "villager" else (1 if target == "building" or bridge else 2)
				if best == null or d < best.d:
					best = {"x": x, "y": y, "target": target, "d": d}
		return best != null and try_order.call({"kind": "raid", "unitId": me.id, "x": best.x, "y": best.y, "target": best.target})

	for u in Rules.units_of(s, pid):
		if not s.units.has(u.id) or u.fresh:
			continue
		var st := Rules.unit_stats(s, u)
		var naval := Rules.is_naval(u.type)
		var here: Dictionary = s.tiles[int(u.y) * w + int(u.x)]
		if not naval and here.get("cityId") and s.cities[here.cityId].get("owner") != pid and Diplomacy.hostile(s, pid, s.cities[here.cityId].get("owner")):
			try_order.call({"kind": "capture", "unitId": u.id})
			continue
		var enemies := []
		for id in s.units:
			var e: Dictionary = s.units[id]
			if e.owner != pid and Diplomacy.hostile(s, pid, e.owner) and vis.has(int(e.y) * w + int(e.x)):
				enemies.append(e)
		var in_range := enemies.filter(func(e): return Rules.idist(u.x, u.y, e.x, e.y) <= st.range)
		JS.stable_sort(in_range, func(a, b): return Rules.preview_combat(s, u, b).damage - b.hp - (Rules.preview_combat(s, u, a).damage - a.hp))
		if in_range.size() and not (naval and u.get("cargo", []).size()):
			var target: Dictionary = in_range[0]
			var c := Rules.preview_combat(s, u, target)
			var margin := 5 if diff == "easy" else (2 if diff == "normal" else (0 if diff == "hard" else -2))
			var bold: bool = rnd.call() < 0.45 if diff == "easy" else true
			if c.damage >= target.hp or (bold and c.retaliation < u.hp - margin):
				try_order.call({"kind": "attack", "unitId": u.id, "targetId": target.id})
				continue
		if raid.call(u, false):
			continue
		if u.type == "king":
			# never on a barracks: an occupied barracks trains nobody (he used to block his own army all game)
			var on = here.get("building")
			if here.get("cityId") or (on != null and on.type == "barracks"):
				var step = null
				for k in Rules.reachable(s, u):
					var xy := Turn._xy(k)
					var to: Dictionary = s.tiles[int(xy[1]) * w + int(xy[0])]
					var tb = to.get("building")
					if Rules.idist(xy[0], xy[1], u.x, u.y) == 1 and not to.get("cityId") and (tb == null or tb.type != "barracks"):
						step = xy
						break
				if step != null:
					try_order.call({"kind": "move", "unitId": u.id, "x": step[0], "y": step[1]})
			continue

		if naval:
			if u.get("cargo", []).size():
				var list: Array
				if overseas.size():
					list = overseas
				elif target_cities.size():
					list = target_cities
				else:
					list = fog_tiles.filter(func(t): return Rules.is_land(t))
				var goal = nearest.call(u, list)
				if goal != null:
					if not u.moved:
						step_toward.call(u, goal)
					var ship = s.units.get(u.id)
					if ship != null:
						var gi: int = isle[int(goal.y) * w + int(goal.x)]
						var shore := Rules.neighbors(s, ship.x, ship.y).filter(func(t): return Rules.is_land(t) and Rules.unit_at(s, t.x, t.y) == null and isle[int(t.y) * w + int(t.x)] == gi)
						JS.stable_sort(shore, func(a, b): return Rules.idist(a.x, a.y, goal.x, goal.y) - Rules.idist(b.x, b.y, goal.x, goal.y))
						for c in ship.get("cargo", []).duplicate():
							if shore.is_empty():
								break
							var spot: Dictionary = shore.pop_front()
							try_order.call({"kind": "disembark", "shipId": ship.id, "unitId": c.id, "x": spot.x, "y": spot.y})
				continue
			var prey = nearest.call(u, enemies.filter(func(e): return Rules.is_naval(e.type)))
			var fleet_size := 0
			var any_land := false
			for x in Rules.units_of(s, pid):
				if Rules.is_naval(x.type):
					fleet_size += 1
				elif x.type != "king":
					any_land = true
			if explore and (fleet_size > 1 or not any_land):
				var fog = nearest.call(u, fog_tiles)
				if fog != null:
					step_toward.call(u, fog)
			elif prey != null and not need_fleet:
				step_toward.call(u, prey)
			continue

		var my_isle: int = isle[int(u.y) * w + int(u.x)]
		var goals := target_cities.filter(func(c): return isle[int(c.y) * w + int(c.x)] == my_isle)
		if goals.is_empty():
			if need_fleet:
				var ship = null
				for sh in Rules.units_of(s, pid):
					if Rules.is_naval(sh.type) and Rules.cargo_room(sh) > 0 and Rules.idist(sh.x, sh.y, u.x, u.y) <= 1:
						ship = sh
						break
				if ship != null and try_order.call({"kind": "embark", "unitId": u.id, "shipId": ship.id}):
					continue
				var fleet := Rules.units_of(s, pid).filter(func(sh): return Rules.is_naval(sh.type) and Rules.cargo_room(sh) > 0)
				var dock = nearest.call(u, fleet)
				if dock != null:
					step_toward.call(u, dock)
					continue
			var fog = nearest.call(u, fog_tiles.filter(func(t): return isle[int(t.y) * w + int(t.x)] == my_isle or isle[int(t.y) * w + int(t.x)] == -1))
			if fog == null:
				continue
			goals.append(fog)
		var goal = nearest.call(u, goals)
		if goal != null:
			step_toward.call(u, goal)
		raid.call(u, true)

	# 4. train an army
	var expanding := false
	if Rules.cities_of(s, pid).size() < 4:
		for id in s.cities:
			var c: Dictionary = s.cities[id]
			if c.get("owner") == null and p.explored[int(c.y) * w + int(c.x)]:
				expanding = true
				break
	var pref: Array = PREF_EXPAND
	if not expanding:
		# later: the ruler's own soldiers first (12th, 11th, 10th), then the old list (ai.ts)
		pref = []
		var royal := Rules.royal_unit_of(p)
		if royal != "" and not Rules.is_naval(royal):
			pref.append(royal)
		var own: Array = [] if p.has("rulerId") else Rules.army_of(p.civId).slice(0, Rules.ruler_level(p) + 1)
		own.reverse()
		for t in own:
			if not Rules.is_naval(t):
				pref.append(t)
		pref.append_array(PREF_LATE)
	var fleet_room := 0
	for u in Rules.units_of(s, pid):
		if Rules.is_naval(u.type):
			fleet_room += Rules.cargo_room(u)
	var hungry: bool = p.villagers == 0 # the first villager's food is not spent on soldiers
	for c in Rules.cities_of(s, pid):
		var can := Rules.trainable_units(s, p, c)
		if (need_fleet or overseas.size()) and fleet_room < (4 if need_fleet else 2) and Rules.can_train_ship(s, pid):
			for t in ["bigShip", "ship", "boat"]:
				if can.has(t) and Rules.can_afford(p.resources, Rules.unit_cost(p, t)):
					try_order.call({"kind": "train", "cityId": c.id, "unitType": t})
					break
		if not Rules.can_train_soldier(s, pid) or lazy.call():
			continue
		for t in pref:
			if can.has(t) and Rules.can_afford(p.resources, Rules.unit_cost(p, t)):
				if hungry and p.resources.food - Rules.unit_cost(p, t).get("food", 0) < 4:
					continue
				try_order.call({"kind": "train", "cityId": c.id, "unitType": t})
				break
	return orders
