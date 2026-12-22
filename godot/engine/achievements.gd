class_name Achievements
extends RefCounted
## Port of src/game/achievements.ts (keep the two in step; tests/conformance.gd compares them).
## The definitions: res://shared/achievements.json (scripts/make-achievements.py).
## Achievements give only cosmetic rewards. The server grants them; the app shows what the server sent.

const COUNTERS := [
	"attacks", "kingsSlain", "heroesSlain", "navalKills", "pvpKills",
	"capturesPlayer", "villagesTaken", "capitalsTaken", "wallsStormed", "pvpCaptures", "citiesLost", "capitalLost",
	"eliminations", "commanders", "kingReturns", "rebellions", "villagers",
	"b_farm", "b_goldmine", "b_market", "b_road", "b_barracks", "b_port", "b_walls", "producers", "upgrades",
	"research", "peaces", "alliances", "deals", "gifts", "tributes",
	"embarks", "landings", "shipUpgrades", "raids", "razed",
	"peakTiles", "peakArmy", "peakGold", "peakScore", "cityLevel", "roundsAlive",
]
const PRODUCERS := ["hunter", "gatherer", "lumber", "quarry", "fishery"]
const BUILD_COUNTERS := ["farm", "goldmine", "market", "road", "barracks", "port", "walls"]

static var _data: Dictionary = {}
static var _by_id: Dictionary = {}
static var _stat_by_id: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JS.load_json("res://shared/achievements.json")
		for a in _data.achievements:
			a.target = int(a.target)
			_by_id[a.id] = a
		for s in _data.stats:
			_stat_by_id[s.id] = s
	return _data


static func by_id(id: String) -> Dictionary:
	data()
	return _by_id.get(id, {})


static func stat_by_id(id: String) -> Dictionary:
	data()
	return _stat_by_id.get(id, {})


static func new_tracker() -> Dictionary:
	return {}


static func _counts(tr: Dictionary, pid: String) -> Dictionary:
	if not tr.has(pid):
		var c := {}
		for k in COUNTERS:
			c[k] = 0
		tr[pid] = c
	return tr[pid]


static func _add(tr: Dictionary, pid, key: String, n := 1) -> void:
	if pid == null or String(pid) == "":
		return
	var c := _counts(tr, String(pid))
	c[key] = int(c[key]) + n


static func _all_units(s: Dictionary) -> Dictionary:
	var out := {}
	for id in s.units:
		var u: Dictionary = s.units[id]
		out[u.id] = u
		for c in u.get("cargo", []):
			out[c.id] = c
	return out


static func _is_human(s: Dictionary, pid) -> bool:
	if pid == null or String(pid) == "":
		return false
	var p = Rules.find_player(s, String(pid))
	return p != null and not p.isAI


## Count one resolved round: before = the state the round started from, after = the result (after.lastEvents)
static func track_round(tr: Dictionary, before: Dictionary, after: Dictionary) -> void:
	var old := _all_units(before)
	for p in after.players:
		_counts(tr, p.id)
	for e in after.get("lastEvents", []):
		match String(e.kind):
			"attack":
				_add(tr, e.playerId, "attacks")
				var target = old.get(e.targetId)
				var attacker = old.get(e.unitId)
				if e.get("killed", false) and target != null:
					if target.type == "king":
						_add(tr, e.playerId, "kingsSlain")
					if target.type == "commander":
						_add(tr, e.playerId, "heroesSlain")
					if attacker != null and Rules.is_naval(attacker.type):
						_add(tr, e.playerId, "navalKills")
					if _is_human(after, target.owner):
						_add(tr, e.playerId, "pvpKills")
				if e.get("attackerDied", false) and attacker != null and target != null:
					if attacker.type == "king":
						_add(tr, target.owner, "kingsSlain")
					if attacker.type == "commander":
						_add(tr, target.owner, "heroesSlain")
					if _is_human(after, attacker.owner):
						_add(tr, target.owner, "pvpKills")
			"capture":
				var c = before.cities.get(e.cityId)
				var from = e.get("from")
				if from == null or String(from) == "":
					_add(tr, e.playerId, "villagesTaken")
				else:
					_add(tr, e.playerId, "capturesPlayer")
					_add(tr, from, "citiesLost")
					if c != null and c.get("isCapital", false):
						_add(tr, e.playerId, "capitalsTaken")
						_add(tr, from, "capitalLost")
					if c != null and c.get("walls", false):
						_add(tr, e.playerId, "wallsStormed")
					if _is_human(after, from):
						_add(tr, e.playerId, "pvpCaptures")
			"eliminated":
				_add(tr, e.get("by"), "eliminations")
			"commander":
				_add(tr, e.playerId, "commanders")
			"kingReturns":
				_add(tr, e.playerId, "kingReturns")
			"kingDied":
				_add(tr, e.playerId, "rebellions")
			"trainVillager":
				_add(tr, e.playerId, "villagers")
			"build":
				if BUILD_COUNTERS.has(e.building):
					_add(tr, e.playerId, "b_" + String(e.building))
				if PRODUCERS.has(e.building):
					_add(tr, e.playerId, "producers")
			"upgrade":
				_add(tr, e.playerId, "upgrades")
			"research":
				_add(tr, e.playerId, "research")
			"deal":
				if e.get("accepted", false):
					if e.get("demand", false):
						_add(tr, e.get("from"), "tributes")
					else:
						_add(tr, e.playerId, "deals")
						_add(tr, e.get("from"), "deals")
						if e.get("treaty") == "peace":
							_add(tr, e.playerId, "peaces")
							_add(tr, e.get("from"), "peaces")
						if e.get("treaty") == "alliance":
							_add(tr, e.playerId, "alliances")
							_add(tr, e.get("from"), "alliances")
			"gift":
				_add(tr, e.playerId, "gifts")
			"embark":
				_add(tr, e.playerId, "embarks")
			"disembark":
				_add(tr, e.playerId, "landings")
			"upgradeShip":
				_add(tr, e.playerId, "shipUpgrades")
			"raid":
				_add(tr, e.playerId, "raids")
				if e.get("destroyed", false):
					_add(tr, e.playerId, "razed")
	# what each living player holds now: the best of these counts
	var tiles := {}
	for t in after.tiles:
		var o = t.get("owner")
		if o != null and String(o) != "":
			tiles[o] = int(tiles.get(o, 0)) + 1
	var level := {}
	for id in after.cities:
		var c: Dictionary = after.cities[id]
		var o = c.get("owner")
		if o != null and String(o) != "" and int(c.level) > int(level.get(o, 0)):
			level[o] = int(c.level)
	for p in after.players:
		if not p.alive:
			continue
		var c := _counts(tr, p.id)
		c.roundsAlive = int(c.roundsAlive) + 1
		c.peakTiles = maxi(int(c.peakTiles), int(tiles.get(p.id, 0)))
		c.peakArmy = maxi(int(c.peakArmy), Rules.army_count(after, p.id))
		c.peakGold = maxi(int(c.peakGold), int(p.resources.gold))
		c.peakScore = maxi(int(c.peakScore), Rules.score(after, p.id))
		c.cityLevel = maxi(int(c.cityLevel), int(level.get(p.id, 0)))


static func _won_by(s: Dictionary, pid: String) -> bool:
	return bool(s.get("over", false)) and (s.get("winner") == pid or s.get("winners", []).has(pid))


static func _b(v: bool) -> int:
	return 1 if v else 0


## What the game gave this player (src/game/achievements.ts gameSummary).
## ctx = {online: bool, humans: int, finished: bool}. tr may be null: then only the final state counts.
static func game_summary(tr, s: Dictionary, pid: String, ctx: Dictionary) -> Dictionary:
	var p = Rules.find_player(s, pid)
	if p == null:
		return {}
	var has_tr: bool = tr != null
	var c: Dictionary = tr.get(pid, {}) if has_tr else {}
	var n := func(k: String) -> int: return int(c.get(k, 0))
	var st = p.get("stats")
	var zero := {"food": 0, "wood": 0, "stone": 0, "gold": 0}
	var earned: Dictionary = st.earned if st != null else zero
	var spent: Dictionary = st.spent if st != null else zero
	var finished: bool = ctx.get("finished", false)
	var online: bool = ctx.get("online", false)
	var humans: int = int(ctx.get("humans", 0))
	var won := finished and _won_by(s, pid)
	Data.ensure()
	var civ = Data.civs.get(p.civId)
	var turk: bool = civ != null and civ.get("group", "") == "turk"
	var civ_id: String = String(p.civId) if civ != null else ""
	var diff: String = String(s.get("difficulty", "normal"))
	var mode: String = String(s.get("winMode", "rounds"))
	var my_cities := 0
	var top_level := 0
	for id in s.cities:
		var cc: Dictionary = s.cities[id]
		if cc.get("owner") == pid:
			my_cities += 1
			top_level = maxi(top_level, int(cc.level))
	var explored := 0
	var ex: Array = p.get("explored", [])
	for v in ex:
		if JS.truthy(v):
			explored += 1
	var explored_pct := floori(explored * 100.0 / ex.size()) if ex.size() > 0 else 0
	var ships := 0
	var cavalry := 0
	var by_type: Dictionary = st.trainedByType if st != null else {}
	var cav: Array = Rules.cavalry()
	for type in by_type:
		var k := int(by_type[type])
		if Data.units.base.has(type) and Rules.is_naval(type):
			ships += k
		if cav.has(type):
			cavalry += k
	var max_rivals := 0
	for m in Data.game.mapSizes:
		if int(m.size) == int(s.width):
			max_rivals = int(m.maxRivals)
	var hard := diff == "hard" or diff == "khagan"
	var quick := mode == "conquest" or mode == "score"
	var land := 0
	for t in s.tiles:
		if t.get("owner") == pid:
			land += 1
	var kills: int = int(st.unitsKilled) if st != null else 0
	var map_type: String = String(s.get("mapType", "pangea"))
	return {
		"kills": kills,
		"kingsSlain": n.call("kingsSlain"),
		"heroesSlain": n.call("heroesSlain"),
		"attacks": n.call("attacks"),
		"captures": int(st.citiesCaptured) if st != null else 0,
		"capturesPlayer": n.call("capturesPlayer"),
		"peakCities": maxi(int(st.peakCities) if st != null else 0, my_cities),
		"peakTiles": maxi(n.call("peakTiles"), land),
		"eliminations": n.call("eliminations"),
		"played": _b(finished),
		"won": _b(won),
		"roundsAlive": n.call("roundsAlive"),
		"commanders": n.call("commanders"),
		"kingReturns": n.call("kingReturns"),
		"peakScore": maxi(n.call("peakScore"), Rules.score(s, pid) if p.alive else 0),
		"cityLevel": maxi(n.call("cityLevel"), top_level),
		"villagers": n.call("villagers"),
		"goldEarned": int(earned.gold),
		"foodEarned": int(earned.food),
		"woodEarned": int(earned.wood),
		"stoneEarned": int(earned.stone),
		"resEarned": int(earned.food) + int(earned.wood) + int(earned.stone) + int(earned.gold),
		"peakGold": maxi(n.call("peakGold"), int(p.resources.gold)),
		"goldSpent": int(spent.gold),
		"built": int(st.buildingsBuilt) if st != null else 0,
		"b_farm": n.call("b_farm"),
		"b_goldmine": n.call("b_goldmine"),
		"b_market": n.call("b_market"),
		"b_road": n.call("b_road"),
		"b_barracks": n.call("b_barracks"),
		"b_port": n.call("b_port"),
		"b_walls": n.call("b_walls"),
		"producers": n.call("producers"),
		"upgrades": n.call("upgrades"),
		"research": n.call("research"),
		"techs": p.techs.size(),
		"trained": int(st.unitsTrained) if st != null else 0,
		"peakArmy": maxi(n.call("peakArmy"), Rules.army_count(s, pid) if p.alive else 0),
		"cavalryTrained": cavalry,
		"peaces": n.call("peaces"),
		"alliances": n.call("alliances"),
		"deals": n.call("deals"),
		"gifts": n.call("gifts"),
		"tributes": n.call("tributes"),
		"met": p.get("met", []).size(),
		"explored": explored_pct,
		"villagesTaken": n.call("villagesTaken"),
		"mapType": map_type if finished else "",
		"mapWon": map_type if won else "",
		"ships": ships,
		"embarks": n.call("embarks"),
		"landings": n.call("landings"),
		"navalKills": n.call("navalKills"),
		"shipUpgrades": n.call("shipUpgrades"),
		"capitalsTaken": n.call("capitalsTaken"),
		"wallsStormed": n.call("wallsStormed"),
		"raids": n.call("raids"),
		"razed": n.call("razed"),
		"wonFlawless": _b(won and n.call("citiesLost") == 0 and has_tr),
		"onlinePlayed": _b(online and finished),
		"onlineWon": _b(online and won),
		"pvpKills": n.call("pvpKills"),
		"pvpCaptures": n.call("pvpCaptures"),
		"onlineTeamWon": _b(online and won and bool(s.get("teamMode", false))),
		"onlineCrowd": _b(online and finished and humans >= 4),
		"onlineCrowdWon": _b(online and won and humans >= 4),
		"wonEasy": _b(won and diff == "easy"),
		"wonNormal": _b(won and diff == "normal"),
		"wonHard": _b(won and diff == "hard"),
		"wonKhagan": _b(won and diff == "khagan"),
		"wonConquest": _b(won and mode == "conquest"),
		"wonScore": _b(won and mode == "score"),
		"wonFast": _b(won and quick and int(s.round) <= 60),
		"wonBig": _b(won and int(s.width) >= 26),
		"wonCrowd": _b(won and s.players.size() >= 8),
		"wonNoAlliance": _b(won and s.get("diplomacyMode") == "noAlliance"),
		"wonMaxRivals": _b(won and max_rivals > 0 and s.players.size() - 1 >= max_rivals),
		"civ": civ_id if finished else "",
		"civWon": civ_id if won else "",
		"turkWon": _b(won and turk),
		"worldWon": _b(won and civ != null and not turk),
		"turkCivWon": civ_id if won and turk else "",
		"worldCivWon": civ_id if won and civ != null and not turk else "",
		"wonOneCity": _b(won and hard and my_cities == 1),
		"wonNoKill": _b(won and hard and st != null and kills == 0 and n.call("attacks") == 0 and has_tr),
		"wonNoLoss": _b(won and hard and st != null and int(st.unitsLost) == 0),
		"wonAfterRebellion": _b(won and n.call("rebellions") > 0),
		"wonKhaganConquest": _b(won and diff == "khagan" and mode == "conquest"),
		"wonKhaganMassive": _b(won and diff == "khagan" and int(s.width) >= 32),
		"wonLightning": _b(won and quick and int(s.round) <= 30),
		"wonLastStand": _b(won and n.call("capitalLost") > 0),
	}


## Add one game to an account's progress (a new dictionary)
static func apply_summary(progress: Dictionary, sum: Dictionary) -> Dictionary:
	var out := progress.duplicate(true)
	for stat in data().stats:
		if stat.agg == "meta" or not sum.has(stat.src):
			continue
		var v = sum[stat.src]
		if stat.agg == "set":
			var list: Array = out.get(stat.id, []) if typeof(out.get(stat.id)) == TYPE_ARRAY else []
			if typeof(v) == TYPE_STRING and v != "" and not list.has(v):
				list.append(v)
				list.sort()
			out[stat.id] = list
		else:
			var cur := int(out.get(stat.id, 0)) if typeof(out.get(stat.id)) in [TYPE_INT, TYPE_FLOAT] else 0
			var num := int(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] else 0
			out[stat.id] = cur + num if stat.agg == "sum" else maxi(cur, num)
	return out


## The value an achievement's stat has reached (a set stat: how many different ones)
static func stat_value(progress: Dictionary, stat_id: String, unlocked_count: int) -> int:
	var stat := stat_by_id(stat_id)
	if stat.is_empty():
		return 0
	if stat.agg == "meta":
		return unlocked_count
	var v = progress.get(stat_id)
	if typeof(v) == TYPE_ARRAY:
		return v.size()
	if typeof(v) in [TYPE_INT, TYPE_FLOAT]:
		return int(v)
	return 0


## Newly reached achievements (ids in file order); unlocked = ids already held
static func evaluate(progress: Dictionary, unlocked: Array) -> Array:
	var have := {}
	for id in unlocked:
		have[id] = true
	var count := 0
	for id in have:
		if not by_id(id).is_empty():
			count += 1
	var out := []
	while true:
		var more := false
		for a in data().achievements:
			if have.has(a.id):
				continue
			if stat_value(progress, a.stat, count) >= int(a.target):
				have[a.id] = true
				out.append(a.id)
				count += 1
				more = true
		if not more:
			break
	return out


## Cosmetics earned: titles (platinum and up), badges (gold and up) and a frame per rarity
static func cosmetics(unlocked: Array) -> Dictionary:
	var titles := []
	var badges := []
	var rarities := {}
	for a in data().achievements:
		if not unlocked.has(a.id):
			continue
		rarities[a.rarity] = true
		if a.rewards.has("title"):
			titles.append(a.id)
		if a.rewards.has("badge"):
			badges.append(a.id)
	var frames := []
	for f in data().frames:
		if rarities.has(f.rarity):
			frames.append(f.id)
	return {"titles": titles, "badges": badges, "frames": frames}


## Text in the app's language (falls back to Azerbaijani)
static func text(t, lang: String) -> String:
	if typeof(t) != TYPE_DICTIONARY:
		return ""
	return String(t.get(lang, t.get("az" if lang in ["az", "tr"] else "en", t.get("az", ""))))


## An achievement's description: what has to be done (the stat's template with the target)
static func describe(a: Dictionary, lang: String) -> String:
	var stat := stat_by_id(a.stat)
	if stat.is_empty():
		return ""
	var t = stat.get("one") if int(a.target) == 1 and stat.get("one") != null else stat.get("many")
	if t == null:
		t = stat.get("one")
	return text(t, lang).replace("{n}", str(int(a.target)))
