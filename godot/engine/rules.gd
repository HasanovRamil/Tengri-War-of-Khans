class_name Rules
extends RefCounted
## Port of src/game/rules.ts. The state is a Dictionary with the very same JSON shape as GameState
## in TypeScript (tiles, cities, units, players…), so online states and saves load as they are.
## Keep this file in step with rules.ts; tests/conformance.gd catches any difference.

const FLAMMABLE := ["farm", "gatherer", "hunter", "lumber"]
const WHISTLING := ["archer", "horseArcher"]
const RES := ["food", "wood", "stone", "gold"]


static func cavalry() -> Array:
	Data.ensure()
	return Data.units.cavalry


## Foot soldiers, archers and pikemen (shared/units.json, the same lists as rules.ts)
static func foot() -> Array:
	Data.ensure()
	return Data.units.foot


static func archers() -> Array:
	Data.ensure()
	return Data.units.archers


static func pikes() -> Array:
	Data.ensure()
	return Data.units.pikes


## A soldier's own trait ("" = none), see trait_attack / trait_defense
static func unit_trait(type: String) -> String:
	Data.ensure()
	return String(Data.units.get("traits", {}).get(type, ""))


## Attack from the attacker's trait (rules.ts traitAttack)
static func trait_attack(s: Dictionary, a: Dictionary, d: Dictionary) -> int:
	var tr := unit_trait(a.type)
	if tr == "":
		return 0
	var t = tile_at(s, d.x, d.y)
	match tr:
		"openField":
			return 1 if t != null and t.terrain == "field" and not t.get("cityId") else 0
		"forest":
			return 1 if t != null and t.terrain == "forest" else 0
		"vsCity":
			return 1 if t != null and t.get("cityId") else 0
		"vsCav":
			return 1 if cavalry().has(d.type) else 0
		"vsFoot":
			return 1 if foot().has(d.type) else 0
		"enemyLand":
			return 1 if t != null and t.get("owner") and t.owner != a.owner else 0
	return 0


## Defence from the defender's trait; pierce: the attacker lowers it (rules.ts traitDefense)
static func trait_defense(s: Dictionary, d: Dictionary, a: Dictionary) -> int:
	var t = tile_at(s, d.x, d.y)
	var tr := unit_trait(d.type)
	var b := 0
	if tr == "cityDef" and t != null and t.get("cityId") and s.cities.has(t.cityId) and s.cities[t.cityId].get("owner") == d.owner:
		b += 1
	if tr == "mountainDef" and t != null and t.terrain == "mountain":
		b += 1
	if unit_trait(a.type) == "pierce":
		b -= 1
	return b


## The state's own soldiers: [10th, 11th, 12th]
static func army_of(civ_id: String) -> Array:
	Data.ensure()
	return Data.civs.get(civ_id, {}).get("army", [])


## The leading ruler's level 0…2 (none — the computer, old saves — leads with the 3rd)
static func ruler_level(p: Dictionary) -> int:
	var r = p.get("ruler")
	if r == null:
		return 2
	var n := int(r)
	return n if n >= 0 and n <= 2 and float(r) == float(n) else 2


## The state's own tech (or start tech) that opens this soldier ("" = none)
static func unlocking_tech(civ_id: String, ut: String, ruler = null) -> String:
	Data.ensure()
	var civ = Data.civs.get(civ_id)
	if civ == null:
		return ""
	var own: Array = civ.get("uniqueTechs", {}).values()
	if civ.get("startTech"):
		own.append(Data.civ_start_tech(civ_id, ruler))
	for id in own:
		var tech = Data.all_techs.get(id)
		if tech != null and tech.get("unlocksUnits", []).has(ut):
			return id
	return ""


static func max_level() -> int:
	Data.ensure()
	return Data.buildings.maxLevel


# ---------- costs ----------


static func port_level(t) -> int:
	if t == null:
		return 0
	var b = t.get("building")
	if b == null or b.type != "port":
		return 0
	return mini(max_level(), maxi(1, b.get("level", 1)))


static func cheaper(p: Dictionary, cost: Dictionary) -> Dictionary:
	if not p.techs.has("architecture") or not cost.get("wood", 0):
		return cost
	var c := cost.duplicate()
	c.wood = maxi(0, cost.wood - 1)
	return c


static func _add(c: Dictionary, k: String, n: int) -> Dictionary:
	var x := c.duplicate()
	x[k] = c.get(k, 0) + n
	return x


static func building_cost(p: Dictionary, type: String) -> Dictionary:
	Data.ensure()
	var c: Dictionary = Data.buildings.cost[type]
	if type == "road" and p.civId == "rome":
		return {}
	# doctrines (shared/doctrines.json): İspaniya roads +1 wood, Avropa Hunları walls +1 stone
	if type == "road" and p.civId == "spain":
		c = _add(c, "wood", 1)
	if type == "walls" and p.civId == "europeanHuns":
		c = _add(c, "stone", 1)
	if type == "walls" and p.civId == "china":
		c = c.duplicate()
		c.stone = maxi(0, c.get("stone", 0) - 1)
	return cheaper(p, c)


static func unit_cost(p: Dictionary, type: String) -> Dictionary:
	return unit_cost_parts(p, type).cost


## A soldier's price and why it is what it is, for the price cards (the same steps as the TypeScript
## unitCost, in the same order): {cost, base, parts: [{kind, delta, tech?}]}. kind: "strong" (this state's
## soldier is stronger or weaker: civs.json unitCost), "doctrine" (the state's weak side, doctrines.json),
## "armor" (Zireh or the state's own armour research), "armada" (İspaniya big ships), "camp" (Ordugah).
static func unit_cost_parts(p: Dictionary, type: String) -> Dictionary:
	Data.ensure()
	var civ: String = p.civId
	var parts := []
	var base: Dictionary = Data.units.cost[type]
	# a state whose own soldier is stronger (or weaker) pays its own price for it (civs.json unitCost)
	var c: Dictionary = Data.civs.get(civ, {}).get("unitCost", {}).get(type, base)
	var step := func(kind: String, before: Dictionary, after: Dictionary, extra := {}) -> void:
		var delta := {}
		for k in ["food", "wood", "stone", "gold"]:
			var d: int = int(after.get(k, 0)) - int(before.get(k, 0))
			if d != 0:
				delta[k] = d
		if not delta.is_empty():
			var part := {"kind": kind, "delta": delta}
			part.merge(extra)
			parts.append(part)
	step.call("strong", base, c)
	# doctrines (shared/doctrines.json, the weak side of each state)
	var cav := cavalry()
	var before := c
	if foot().has(type) and civ == "greatHuns":
		c = _add(c, "food", 1)
	if cav.has(type) and type != "elephant" and (civ == "ottoman" or civ == "england"):
		c = _add(c, "food", 1)
	if type == "elephant" and civ == "mughal":
		c = _add(c, "food", 2)
	if is_naval(type) and civ == "france":
		c = _add(c, "wood", 1)
	step.call("doctrine", before, c)
	if (foot().has(type) or cav.has(type)) and armor_on(p):
		before = c
		c = _add(c, "stone", 1)
		step.call("armor", before, c, {"tech": armor_tech(p)})
	if type == "bigShip" and p.civId == "spain" and c.get("wood", 0):
		before = c
		c = c.duplicate()
		c.wood = maxi(0, c.wood - 2)
		step.call("armada", before, c)
	if p.techs.has("camp") and c.get("food", 0):
		before = c
		c = c.duplicate()
		c.food = maxi(0, c.food - 1)
		step.call("camp", before, c, {"tech": "camp"})
	return {"cost": c, "base": base, "parts": parts}


## The research that armours this player's soldiers (Zireh or the state's own one), "" when none
static func armor_tech(p: Dictionary) -> String:
	if p.techs.has("armor"):
		return "armor"
	var id = Data.civs[p.civId].uniqueTechs.get("armor")
	return String(id) if id != null and p.techs.has(id) else ""


static func upgrade_cost(p: Dictionary, t: Dictionary):
	Data.ensure()
	var b = t.get("building")
	if b != null and b.type == "port":
		var lvl := port_level(t)
		if lvl >= max_level():
			return null
		var c: Dictionary = Data.buildings.portUpgradeCost[lvl - 1].duplicate()
		if lvl == 1 and p.civId == "england" and c.get("wood", 0):
			c.wood -= 1
		return cheaper(p, c)
	if b != null and b.type == "barracks":
		var blvl: int = b.get("level", 1)
		if blvl >= max_level():
			return null
		var bc: Dictionary = Data.buildings.barracksUpgradeCost[blvl - 1].duplicate()
		return cheaper(p, bc)
	if b == null or not is_workplace(b.type):
		return null
	var lvl2: int = b.get("level", 1)
	if lvl2 >= max_level():
		return null
	var c2: Dictionary = Data.buildings.upgradeCost[b.type][lvl2 - 1]
	# doctrines: Qızıl Orda upgrades +1 wood, Monqollar +1 stone
	if p.civId == "goldenHorde":
		c2 = _add(c2, "wood", 1)
	if p.civId == "mongols":
		c2 = _add(c2, "stone", 1)
	if b.type == "farm" and p.techs.has("granary"):
		return cheaper(p, _add(c2, "wood", 1))
	return cheaper(p, c2)


## Why the building can't be raised: {text, params} or null
static func upgrade_blocker_info(p: Dictionary, t: Dictionary):
	Data.ensure()
	var b = t.get("building")
	if b == null or not (is_workplace(b.type) or b.type == "port" or b.type == "barracks") or t.get("owner") != p.id:
		return {"text": "Burada yüksəldiləcək bina yoxdur"}
	var lvl: int = b.get("level", 1)
	if lvl >= max_level():
		return {"text": "Bina ən yüksək səviyyədədir"}
	if b.type == "barracks":
		return barracks_level_blocker(p, lvl + 1)
	var tech: String = Data.buildings.portLevelTech[lvl - 1] if b.type == "port" else Data.buildings.levelTech[b.type][lvl - 1]
	if not Data.has_tech(p.techs, p.civId, tech):
		return {"text": 'Əvvəl "{tech}" araşdırılmalıdır', "params": {"tech": "@tech:" + tech}}
	return null


static func upgrade_blocker(p: Dictionary, t: Dictionary):
	var w = upgrade_blocker_info(p, t)
	return null if w == null else w.text


static func rebellion_rounds(p: Dictionary) -> int:
	var extra := 1 if p.civId == "safavid" else (2 if p.civId == "macedon" else 0)
	return maxi(1, Data.num("rebellionRounds") + extra - (1 if p.techs.has("kurultai") else 0) - (1 if p.techs.has("yasa") else 0))


static func is_naval(type: String) -> bool:
	Data.ensure()
	return bool(Data.units.base[type].get("naval", false))


static func cargo_room(u: Dictionary) -> int:
	Data.ensure()
	return int(Data.units.cargo.get(u.type, 0)) - u.get("cargo", []).size()


# ---------- rng ----------


## mulberry32, exactly as in rules.ts (rngState grows past 32 bits there; the bit operators wrap it)
static func rand(s: Dictionary) -> float:
	s.rngState = int(s.rngState) + 0x6d2b79f5
	var t := JS.i32(s.rngState)
	t = JS.imul(t ^ JS.ushr(t, 15), t | 1)
	t = JS.i32(t ^ JS.i32(t + JS.imul(t ^ JS.ushr(t, 7), t | 61)))
	return float(JS.u32(t ^ JS.ushr(t, 14))) / 4294967296.0


static func shuffle(s: Dictionary, a: Array) -> Array:
	var i := a.size() - 1
	while i > 0:
		var j := floori(rand(s) * (i + 1))
		var t = a[i]
		a[i] = a[j]
		a[j] = t
		i -= 1
	return a


static func hyp(dx: float, dy: float) -> float:
	return sqrt(dx * dx + dy * dy)


# ---------- helpers ----------


static func tile_at(s: Dictionary, x: int, y: int):
	if x < 0 or y < 0 or x >= s.width or y >= s.height:
		return null
	return s.tiles[y * int(s.width) + x]


static func dist(ax: float, ay: float, bx: float, by: float) -> float:
	return maxf(absf(ax - bx), absf(ay - by))


static func idist(ax: int, ay: int, bx: int, by: int) -> int:
	return maxi(absi(ax - bx), absi(ay - by))


static func unit_at(s: Dictionary, x: int, y: int):
	for id in s.units:
		var u: Dictionary = s.units[id]
		if u.x == x and u.y == y:
			return u
	return null


static func city_at(s: Dictionary, x: int, y: int):
	var t = tile_at(s, x, y)
	if t == null or not t.get("cityId"):
		return null
	return s.cities[t.cityId]


static func player(s: Dictionary, id: String) -> Dictionary:
	for p in s.players:
		if p.id == id:
			return p
	push_error("no player " + id)
	return {}


static func find_player(s: Dictionary, id):
	for p in s.players:
		if p.id == id:
			return p
	return null


static func cities_of(s: Dictionary, pid) -> Array:
	var out := []
	for id in s.cities:
		var c: Dictionary = s.cities[id]
		if c.get("owner") == pid:
			out.append(c)
	return out


static func units_of(s: Dictionary, pid: String) -> Array:
	var out := []
	for id in s.units:
		var u: Dictionary = s.units[id]
		if u.owner == pid:
			out.append(u)
	return out


static func is_land(t: Dictionary) -> bool:
	return t.terrain != "water" and t.terrain != "ocean"


const BRIDGE_DIRS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]

## A bridge crosses exactly one water tile: the two tiles on opposite sides of it (straight first, then
## diagonal) are land. Returns that direction, or Vector2i.ZERO when the water is wider than one tile.
static func bridge_span(s: Dictionary, t: Dictionary) -> Vector2i:
	for d in BRIDGE_DIRS:
		var a = tile_at(s, int(t.x) - d.x, int(t.y) - d.y)
		var b = tile_at(s, int(t.x) + d.x, int(t.y) + d.y)
		if a != null and b != null and is_land(a) and is_land(b) and a.terrain != "fog" and b.terrain != "fog":
			return d
	return Vector2i.ZERO


static func can_afford(r: Dictionary, cost: Dictionary) -> bool:
	for k in cost:
		if r[k] < cost.get(k, 0):
			return false
	return true


static func pay(r: Dictionary, cost: Dictionary) -> void:
	for k in cost:
		r[k] -= cost.get(k, 0)


static func new_id(s: Dictionary, prefix: String) -> String:
	var n: int = s.nextId
	s.nextId = n + 1
	return prefix + str(n)


# ---------- fog of war ----------


static func visible_tiles(s: Dictionary, pid: String, with_intel := true) -> Dictionary:
	var vis := {}
	var w: int = s.width
	var reveal := func(cx: int, cy: int, r: int) -> void:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var t = tile_at(s, cx + dx, cy + dy)
				if t != null:
					vis[int(t.y) * w + int(t.x)] = true
	var ids := [pid]
	ids.append_array(Diplomacy.allies(s, pid))
	for id in ids:
		var me = find_player(s, id)
		var extra := 1 if me != null and me.techs.has("courier") else 0
		var royal := 1 if me != null and me.techs.has("royalRoad") else 0
		for u in units_of(s, id):
			var ut = tile_at(s, u.x, u.y)
			var navy := 1 if me != null and me.civId == "england" and unit_stats(s, u).get("naval", false) else 0
			var base := 2 if ut != null and ut.terrain == "mountain" else 1
			var road := royal if ut != null and ut.get("road", false) else 0
			reveal.call(u.x, u.y, base + extra + road + navy)
		for c in cities_of(s, id):
			reveal.call(c.x, c.y, (3 if c.level >= 3 else 2) + extra)
		if me != null and with_intel:
			for i in intel_sight(s, me):
				vis[i] = true
	return vis


static func rivals_of(s: Dictionary, pid: String) -> Dictionary:
	var friends := {pid: true}
	for a in Diplomacy.allies(s, pid):
		friends[a] = true
	var out := {}
	for p in s.players:
		if p.alive and not friends.has(p.id):
			out[p.id] = true
	return out


static func intel_sight(s: Dictionary, p: Dictionary) -> Dictionary:
	var out := {}
	if not Data.has_tech(p.techs, p.civId, "spies"):
		return out
	var rivals := rivals_of(s, p.id)
	var w: int = s.width
	var informers := Data.has_tech(p.techs, p.civId, "informers")
	for id in s.cities:
		var c: Dictionary = s.cities[id]
		if not c.get("owner") or not rivals.has(c.owner):
			continue
		if c.isCapital or informers:
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var t = tile_at(s, c.x + dx, c.y + dy)
					if t != null:
						out[int(t.y) * w + int(t.x)] = true
	if Data.has_tech(p.techs, p.civId, "spyNetwork"):
		for t in s.tiles:
			if t.get("owner") and rivals.has(t.owner):
				out[int(t.y) * w + int(t.x)] = true
	return out


## Tiles seen only through spies (drawn with an eye mark): spy sight and the great map, minus own sight
static func intel_tiles(s: Dictionary, pid: String) -> Dictionary:
	var p = find_player(s, pid)
	if p == null:
		return {}
	var all := intel_sight(s, p)
	all.merge(mapped_tiles(s, pid))
	if all.is_empty():
		return all
	var own := visible_tiles(s, pid, false)
	var out := {}
	for i in all:
		if not own.has(i):
			out[i] = true
	return out


static func mapped_tiles(s: Dictionary, pid: String) -> Dictionary:
	var out := {}
	var ids := [pid]
	ids.append_array(Diplomacy.allies(s, pid))
	var w: int = s.width
	for id in ids:
		var p = find_player(s, id)
		if p == null or not Data.has_tech(p.techs, p.civId, "greatMap"):
			continue
		var rivals := rivals_of(s, id)
		for t in s.tiles:
			if t.get("owner") and rivals.has(t.owner):
				out[int(t.y) * w + int(t.x)] = true
	return out


static func update_explored(s: Dictionary, pid: String) -> void:
	var p = find_player(s, pid)
	if p == null or not p.alive:
		return
	var n: int = s.tiles.size()
	if p.explored.size() != n:
		var e := []
		e.resize(n)
		e.fill(0)
		p.explored = e
	var seen := {}
	var w: int = s.width
	var unit_owner := {}
	for id in s.units:
		var u: Dictionary = s.units[id]
		unit_owner[int(u.y) * w + int(u.x)] = u.owner
	for i in mapped_tiles(s, pid):
		p.explored[i] = 1
	for i in visible_tiles(s, pid):
		p.explored[i] = 1
		var t: Dictionary = s.tiles[i]
		if t.get("owner") and t.owner != pid:
			seen[t.owner] = true
		var uo = unit_owner.get(i)
		if uo != null and uo != pid:
			seen[uo] = true
	for other in seen:
		var o = find_player(s, other)
		if o == null:
			continue
		if not p.has("met"):
			p.met = []
		if not p.met.has(other):
			p.met.append(other)
		if not o.has("met"):
			o.met = []
		if not o.met.has(pid):
			o.met.append(pid)


# ---------- stats ----------


static func unit_stats(s: Dictionary, u: Dictionary) -> Dictionary:
	Data.ensure()
	var p := player(s, u.owner)
	var civ: Dictionary = Data.civs[p.civId]
	var st: Dictionary = Data.units.base[u.type].duplicate()
	var over: Dictionary = civ.units.get(u.type, {})
	for k in over:
		st[k] = over[k]
	var t: Array = p.techs
	var type: String = u.type
	var cav := cavalry()
	if not st.get("naval", false) and type != "king" and type != "commander" and armor_on(p):
		st.defense += 1
	if (type == "king" or type == "commander") and t.has("orkhonOath"):
		st.hp += 5
	if type == "king" and p.civId == "macedon":
		st.attack += 2
	if cav.has(type) and type != "lancer" and p.civId == "rome":
		st.attack = maxi(1, st.attack - 1)
	if t.has("goldenArmor") and ["rider", "horseArcher", "sakaArcher"].has(type):
		st.hp += 2
	if type == "catapult":
		if t.has("shahiCannon"):
			st.attack += 3
		elif t.has("gunpowder"):
			st.attack += 2
		if t.has("siegeEngineers"):
			st.attack += 2
	if st.get("naval", false):
		if t.has("navigation"):
			st.move += 1
		if t.has("cannonShips"):
			st.attack += 1
		if t.has("balticFleet"):
			st.hp += 2
		if t.has("armada"):
			st.attack += 1
			st.hp += 1
		if t.has("royalNavy"):
			st.move += 1
			st.attack += 1
	if type == "grenadier" and t.has("obliqueOrder"):
		st.attack += 1
	if cav.has(type) and type != "elephant" and t.has("barding"):
		st.hp += 3
	if foot().has(type) and t.has("steel"):
		st.attack += 1
	if type == "commander" and t.has("yasa"):
		st.hp += 2
	return st



static func _start_tech_unlocks_unit(civ_id: String, ut: String, ruler = null) -> bool:
	Data.ensure()
	var civ = Data.civs.get(civ_id)
	if civ == null:
		return false
	var tech = Data.all_techs.get(Data.civ_start_tech(civ_id, ruler))
	if tech == null:
		return false
	return tech.get("unlocksUnits", []).has(ut)

static func trainable_units(s: Dictionary, p: Dictionary, city: Dictionary) -> Array:
	Data.ensure()
	var b_lvl := city_barracks_level(s, city.id)
	var list := ["militia"] if b_lvl == 0 else ["militia", "warrior"]
	for id in p.techs:
		var tech = Data.all_techs.get(id)
		if tech == null:
			continue
		for ut in tech.get("unlocksUnits", []):
			if not list.has(ut):
				list.append(ut)
	# the 10+1 army: a roster ruler brings its own soldier and none of the civ's old army (rules.ts)
	var royal := royal_unit_of(p)
	if royal != "":
		if not list.has(royal):
			list.append(royal)
		var closed := []
		for ut in army_of(p.civId):
			if ut != royal:
				closed.append(ut)
		return _trainable_filter(s, p, city, list, closed, b_lvl)
	# the ruler's army: ruler 1 → army[0], ruler 2 → + army[1], ruler 3 → + army[2]
	var army := army_of(p.civId)
	var lead := ruler_level(p)
	for i in army.size():
		if i > lead or list.has(army[i]):
			continue
		# a soldier the state's own tech opens still needs that tech; the rest come with the barracks
		if unlocking_tech(p.civId, army[i], p.get("ruler")) != "":
			continue
		list.append(army[i])
	var banned := ["horseArcher"] if p.civId == "persia" else []
	for i in range(lead + 1, army.size()):
		banned.append(army[i])
	return _trainable_filter(s, p, city, list, banned, b_lvl)


## The 11th soldier of the player's roster ruler, or "" (royalUnitOf)
static func royal_unit_of(p: Dictionary) -> String:
	Data.ensure()
	var id = p.get("rulerId")
	if not (id is String) or not Data.roster.has(id):
		return ""
	return str(Data.roster[id].get("unitType", ""))


static func _trainable_filter(s: Dictionary, p: Dictionary, city: Dictionary, list: Array, banned: Array, b_lvl: int) -> Array:
	var out := []
	for ut in list:
		if banned.has(ut):
			continue
		if is_naval(ut):
			if free_port(s, city, int(Data.units.shipPortLevel.get(ut, 1))) != null:
				out.append(ut)
			continue
		if ut == "militia":
			out.append(ut)
		elif b_lvl > 0 and free_barracks(s, city, unit_barracks_level(ut, p.civId, p.get("ruler"))) != null:
			out.append(ut)
	return out


static func is_workplace(type: String) -> bool:
	return type != "road" and type != "walls" and type != "port" and type != "market" and type != "barracks"


static func city_barracks_level(s: Dictionary, city_id: String) -> int:
	var lvl := 0
	for t in s.tiles:
		var b = t.get("building")
		if t.get("ownerCity") == city_id and b != null and b.type == "barracks":
			lvl = maxi(lvl, clampi(int(b.get("level", 1)), 1, max_level()))
	return lvl


## A barracks of the city nobody stands on; `at` ([x, y]) = only the one on that tile
static func free_barracks(s: Dictionary, city: Dictionary, min_level := 1, at := []):
	for t in s.tiles:
		if at.size() == 2 and (t.x != at[0] or t.y != at[1]):
			continue
		var b = t.get("building")
		if t.get("ownerCity") == city.id and b != null and b.type == "barracks" and clampi(int(b.get("level", 1)), 1, max_level()) >= min_level and unit_at(s, t.x, t.y) == null:
			return t
	return null


## Qışla: tikmək üçün araşdırma lazım deyil; hər səviyyə üçün iki konkret araşdırma (2: Dəmirçilik + Atçılıq, 3: Ox atma + Mühasirə)
## Why a barracks of this level can't be built / reached yet (null = allowed)
static func barracks_level_blocker(p: Dictionary, level: int):
	Data.ensure()
	var all: Array = Data.buildings.barracksLevelTechs
	var need: Array = all[level - 1] if level - 1 < all.size() else []
	var missing := []
	for t in need:
		if not Data.has_tech(p.techs, p.civId, t):
			missing.append(t)
	if missing.size() == 1:
		return {"text": 'Əvvəl "{tech}" araşdırılmalıdır', "params": {"tech": "@tech:" + missing[0]}}
	if missing.size() > 1:
		return {"text": 'Əvvəl "{a}" və "{b}" araşdırılmalıdır', "params": {"a": "@tech:" + missing[0], "b": "@tech:" + missing[1]}}
	return null


static func unit_barracks_level(ut: String, civ_id := "", ruler = null) -> int:
	# strict-lv2
	if ut == "militia":
		return 0
	if ut == "warrior":
		return 1
	# the state's own starting unit (Babur's elephant, Monqol keşiki...) comes from a level-1 barracks
	if civ_id != "" and _start_tech_unlocks_unit(civ_id, ut, ruler):
		return 1
	Data.ensure()
	var m: Dictionary = Data.units.get("barracksUnitLevel", {})
	if m.has(ut):
		return maxi(2, int(m[ut]))
	return maxi(2, 2)


static func army_cap(s: Dictionary, pid: String) -> int:
	var bonus := 0
	for t in s.tiles:
		var b = t.get("building")
		if t.get("owner") == pid and b != null and b.type == "barracks" and int(b.get("level", 1)) >= max_level():
			bonus += 1
	return villager_cap(s, pid) + bonus


static func building_max_hp(b: Dictionary) -> int:
	# TENGRI_SCALED_BUILDING_HP
	var _base_hp: int = int(5 + 5 * mini(max_level(), maxi(1, b.get("level", 1))))
	var _lvl: int = clampi(int(b.get("level", 1)) if b != null else 1, 1, max_level())
	var _is_bar: bool = (b != null and str(b.get("type", "")) == "barracks")
	var _bonus: int = (4 if _is_bar else 2) if _lvl == 1 else ((6 if _is_bar else 3) if _lvl == 2 else (10 if _is_bar else 5))
	return _base_hp * _lvl + _bonus


static func building_hp(b: Dictionary) -> int:
	return b.hp if b.has("hp") and b.hp != null else building_max_hp(b)


static func is_flammable(type: String) -> bool:
	return FLAMMABLE.has(type)


static func raid_damage(s: Dictionary, u: Dictionary, b: Dictionary) -> int:
	return _strike_damage(s, u, is_flammable(b.type))


static func _strike_damage(s: Dictionary, u: Dictionary, flammable: bool) -> int:
	var st := unit_stats(s, u)
	var siege := 2 if u.type == "catapult" else 1
	var huns := 1.5 if player(s, u.owner).civId == "europeanHuns" else 1.0
	return maxi(1, JS.jround(st.attack * (3 if flammable else 2) * siege * huns))


# ---------- roads and bridges have health too ----------

## A road over water
static func is_bridge(t: Dictionary) -> bool:
	return t.get("road", false) and not is_land(t)


## A road 5, a wooden bridge 10 (shared/buildings.json)
static func road_max_hp(t: Dictionary) -> int:
	Data.ensure()
	return int(Data.buildings.bridgeHp) if is_bridge(t) else int(Data.buildings.roadHp)


static func road_hp(t: Dictionary) -> int:
	return int(t.roadHp) if t.get("roadHp") != null else road_max_hp(t)


## Health a unit knocks off a road / bridge in one strike: a wooden bridge burns like a field
static func road_damage(s: Dictionary, u: Dictionary, t: Dictionary) -> int:
	return _strike_damage(s, u, is_bridge(t))


## Repairing a damaged road or bridge to full: wood
static func road_repair_cost(t: Dictionary):
	if t.get("roadHp") == null:
		return null
	return {"wood": maxi(1, ceili((road_max_hp(t) - int(t.roadHp)) / 4.0))}


# ---------- tearing down is never free ----------

## Tearing down a building of ours: half of what it cost to build, rounded up (shared/buildings.json)
static func demolish_cost(b: Dictionary) -> Dictionary:
	Data.ensure()
	var c: Dictionary = Data.buildings.cost.get(b.type, {})
	var out := {}
	for k in ["food", "wood", "stone", "gold"]:
		if int(c.get(k, 0)) > 0:
			out[k] = ceili(int(c[k]) / 2.0)
	return out


## Cutting down a forest of ours to open field
static func clear_forest_cost() -> Dictionary:
	Data.ensure()
	var out := {}
	for k in Data.buildings.clearForestCost:
		out[k] = int(Data.buildings.clearForestCost[k])
	return out


## What lies under a building and stays when we tear it down: a gold seam, fish, pearls (meyvə, heyvan go)
static func kept_on_demolish(r) -> bool:
	Data.ensure()
	return r != null and Data.buildings.keepOnDemolish.has(r)


## A forest of ours with nothing built on it (not a city) can be cut down
static func can_clear_forest(p: Dictionary, t: Dictionary) -> bool:
	return t.get("owner") == p.id and t.terrain == "forest" and t.get("building") == null and t.get("cityId") == null


## Mending everything damaged on this tile (its building and its road / bridge) in one go
static func tile_repair_cost(t: Dictionary):
	var b = t.get("building")
	var a = repair_cost(b) if b != null else null
	var r = road_repair_cost(t) if t.get("road", false) else null
	if a == null:
		return r
	if r == null:
		return a
	var out: Dictionary = a.duplicate()
	for k in r:
		out[k] = int(out.get(k, 0)) + int(r[k])
	return out


static func repair_cost(b: Dictionary):
	if not b.has("hp") or b.hp == null:
		return null
	var n := maxi(1, ceili((building_max_hp(b) - b.hp) / 4.0))
	return {"wood": n} if is_flammable(b.type) else {"stone": n}


## Buildings that are not workplaces but still have health and can be struck down
static func is_raidable_extra(type: String) -> bool:
	return type == "barracks" or type == "market"


## What this unit may strike on that tile: the enemy building, the villager working it, and the road or
## bridge. A bridge is struck from a bank or a ship beside it (or from range), and only while nobody stands
## on it, so no soldier is ever left standing in the water.
static func raid_targets(s: Dictionary, u: Dictionary, x: int, y: int) -> Array:
	var t = tile_at(s, x, y)
	if t == null or not t.get("owner") or t.owner == u.owner or not Diplomacy.hostile(s, u.owner, t.owner):
		return []
	var b = t.get("building")
	var st := unit_stats(s, u)
	var d := idist(u.x, u.y, x, y)
	var guard = unit_at(s, x, y)
	if guard != null and guard.owner != u.owner:
		return []
	var out := []
	# every building with health can be struck: workplaces, barracks, markets; a port on the water
	# is hit by ships (any) or shot from land by archers, horse archers and siege — never by melee
	var port: bool = b != null and b.type == "port" and (st.get("naval", false) or st.range >= 2)
	if b != null and (is_workplace(b.type) or is_raidable_extra(b.type) or port):
		var ok: bool = d <= st.range if st.range >= 2 else (d == 0 or (st.get("naval", false) and d == 1))
		if ok:
			out.append("building")
			if b.worked:
				out.append("villager")
	if t.get("road", false):
		var bridge := is_bridge(t)
		var rok: bool = d <= st.range if st.range >= 2 else ((d == 1) if bridge else (d == 0 and not st.get("naval", false)))
		if rok and not (bridge and guard != null):
			out.append("road")
	return out


static func free_port(s: Dictionary, city: Dictionary, level := 1, at := []):
	for t in s.tiles:
		if at.size() == 2 and (t.x != at[0] or t.y != at[1]):
			continue
		if t.get("ownerCity") == city.id and port_level(t) >= level and t.building.get("hp") == null and unit_at(s, t.x, t.y) == null:
			return t
	return null


static func buildable_here(s: Dictionary, p: Dictionary, t: Dictionary) -> Array:
	Data.ensure()
	if t.get("owner") != p.id:
		return []
	var out := []
	var unlocked := {"hunter": true, "gatherer": true}
	for id in p.techs:
		var tech = Data.all_techs.get(id)
		if tech != null:
			for b in tech.get("unlocksBuildings", []):
				unlocked[b] = true
	if t.get("cityId"):
		var c: Dictionary = s.cities[t.cityId]
		if unlocked.has("walls") and not c.walls:
			out.append("walls")
		return out
	var road: bool = t.get("road", false)
	# roads with Yol; never on mountains (like Polytopia)
	if is_land(t) and not road and t.terrain != "mountain" and unlocked.has("road"):
		out.append("road")
	# Körpü: a road over one tile of shallow water with land on both opposite sides (straight or diagonal)
	# (not over a ship standing there: it would be left on the bridge)
	if t.terrain == "water" and not road and t.get("building") == null and unlocked.has("road") and Data.has_tech(p.techs, p.civId, "bridge") and bridge_span(s, t) != Vector2i.ZERO and unit_at(s, t.x, t.y) == null:
		out.append("road")
	# a bridge carries only its road: no port or fishery on it
	if t.get("building") != null or (not is_land(t) and road):
		return out
	var res = t.get("resource")
	if t.terrain == "field" and res == "fruit":
		out.append("gatherer")
	if t.terrain == "forest" and res == "animal":
		out.append("hunter")
	if t.terrain == "field" and unlocked.has("farm"):
		out.append("farm")
	if t.terrain == "forest" and unlocked.has("lumber"):
		out.append("lumber")
	if t.terrain == "mountain" and res == "gold" and unlocked.has("goldmine"):
		out.append("goldmine")
	elif t.terrain == "mountain" and unlocked.has("quarry"):
		out.append("quarry")
	if t.terrain == "water" and res == "fish" and unlocked.has("fishery") and is_coast(s, t):
		out.append("fishery")
	if t.terrain == "water" and unlocked.has("port"):
		for n in neighbors(s, t.x, t.y):
			if is_land(n) and n.get("owner") == p.id:
				out.append("port")
				break
	if t.terrain == "field" and res == null and unlocked.has("market") and t.get("ownerCity") and not city_has_market(s, t.ownerCity):
		out.append("market")
	if t.terrain == "field" and res == null and t.get("ownerCity") and barracks_level_blocker(p, 1) == null:
		out.append("barracks")
	return out


static func available_techs(p: Dictionary, mode = "") -> Array:
	var out := []
	for t in Data.tree_for(p.civId, mode):
		if p.techs.has(t.id):
			continue
		var r = t.get("requires")
		if r != null and not (p.techs.has(r) or Data.has_tech(p.techs, p.civId, r)):
			continue
		var r2 = t.get("requires2")
		if r2 != null and not Data.has_tech(p.techs, p.civId, r2):
			continue
		var ex = t.get("excludes")
		if ex != null and p.techs.has(ex):
			continue
		out.append(t.id)
	return out


# ---------- caps ----------


static func city_room(c: Dictionary) -> int:
	return int(c.level) + 1


static func villager_cap(s: Dictionary, pid: String) -> int:
	var n := 0
	for c in cities_of(s, pid):
		n += city_room(c)
	return n


static func can_train_villager(s: Dictionary, pid: String) -> bool:
	var p = find_player(s, pid)
	return (p.villagers if p != null else 0) < villager_cap(s, pid)


static func can_train_soldier(s: Dictionary, pid: String) -> bool:
	return army_count(s, pid) < army_cap(s, pid)


static func navy_cap(s: Dictionary, pid: String) -> int:
	var n := 0
	for t in s.tiles:
		if t.get("owner") == pid:
			n += port_level(t)
	return n


## {to, cost} or {text, params}
static func ship_upgrade_info(s: Dictionary, u: Dictionary) -> Dictionary:
	Data.ensure()
	var up = Data.units.shipUpgrade.get(u.type)
	if up == null:
		return {"text": "Bu gəmini böyütmək olmur"}
	var p := player(s, u.owner)
	if not Data.has_tech(p.techs, p.civId, up.tech):
		return {"text": 'Əvvəl "{tech}" araşdırılmalıdır', "params": {"tech": "@tech:" + up.tech}}
	var t = tile_at(s, u.x, u.y)
	if t == null or t.get("owner") != u.owner or port_level(t) == 0:
		return {"text": "Gəmi öz limanında olmalıdır"}
	var need: int = Data.units.shipPortLevel.get(up.to, 1)
	if port_level(t) < need:
		return {"text": "Liman {n}-ci səviyyədə olmalıdır", "params": {"n": str(need)}}
	var cost: Dictionary = up.cost.duplicate()
	if port_level(t) >= 3 and cost.get("wood", 0):
		cost.wood -= 1
	if up.to == "bigShip" and p.civId == "spain" and cost.get("wood", 0):
		cost.wood = maxi(0, cost.wood - 2)
	return {"to": up.to, "cost": cheaper(p, cost)}


static func navy_count(s: Dictionary, pid: String) -> int:
	var n := 0
	for u in units_of(s, pid):
		if is_naval(u.type):
			n += 1
	return n


static func can_train_ship(s: Dictionary, pid: String) -> bool:
	return navy_count(s, pid) < navy_cap(s, pid)


static func army_count(s: Dictionary, pid: String) -> int:
	var n := 0
	for u in units_of(s, pid):
		if u.type != "king" and u.type != "commander" and not is_naval(u.type):
			n += 1
		for c in u.get("cargo", []):
			if c.type != "king" and c.type != "commander":
				n += 1
	return n


# ---------- map ----------


static func neighbors(s: Dictionary, x: int, y: int) -> Array:
	var out := []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var t = tile_at(s, x + dx, y + dy)
			if t != null:
				out.append(t)
	return out


static func doctrine_move(s: Dictionary, u: Dictionary, st: Dictionary) -> int:
	if st.get("naval", false):
		return 0
	var here = tile_at(s, u.x, u.y)
	var land_owner = here.get("owner") if here != null else null
	if not land_owner or land_owner == u.owner or not Diplomacy.hostile(s, u.owner, land_owner):
		return 0
	var d := 0
	var civ: String = player(s, u.owner).civId
	var cav := cavalry()
	if cav.has(u.type) and civ == "seljuk":
		d -= 1
	if cav.has(u.type) and civ == "china":
		d += 1
	if player(s, land_owner).civId == "russia":
		d += 1
	return d


static func can_enter(s: Dictionary, u: Dictionary, t: Dictionary, st = null) -> bool:
	if st == null:
		st = unit_stats(s, u)
	# nor on a bridge (Körpü): a ship would stand in the way of the soldiers crossing it
	if st.get("naval", false):
		return not is_land(t) and not t.get("road", false)
	if t.terrain == "mountain" and not t.get("cityId"):
		return can_climb(s, u, t)
	return is_land(t) or (t.terrain == "water" and t.get("road", false))


## Dağçılıq: every land unit climbs mountains. Göytürk riders (not elephants) climb even without it.
static func can_climb(s: Dictionary, u: Dictionary, _t: Dictionary) -> bool:
	var p := player(s, u.owner)
	if p.civId == "gokturk" and cavalry().has(u.type) and u.type != "elephant":
		return true
	return Data.has_tech(p.techs, p.civId, "mountaineering")


static func occupancy(s: Dictionary) -> Dictionary:
	var m := {}
	var w: int = s.width
	for id in s.units:
		var u: Dictionary = s.units[id]
		m[int(u.y) * w + int(u.x)] = u.owner
	return m


## Reachable tiles: "x,y" -> moves left (insertion order kept, like the JS Map). No zone of control
## (2026-12-18): a unit passes right by an enemy; only a unit standing on a tile blocks it.
## free: tile indices (y*width+x) to treat as empty — own units that leave this round
static func reachable(s: Dictionary, u: Dictionary, free := {}) -> Dictionary:
	var st := unit_stats(s, u)
	var occ := occupancy(s)
	var w: int = s.width
	var p := player(s, u.owner)
	var nomad: bool = p.techs.has("nomadMarch")
	var naval: bool = st.get("naval", false)
	var slowed := (1 if u.get("slowedRound") == s.round else 0) + doctrine_move(s, u, st)
	var start_tile = tile_at(s, u.x, u.y)
	var home := 1 if not naval and p.techs.has("nomad") and start_tile != null and start_tile.get("owner") == u.owner else 0
	var move: float = maxf(0, st.move + home - slowed)
	var best := {}
	best["%d,%d" % [u.x, u.y]] = move
	var queue := [[int(u.x), int(u.y), move]]
	var roadish := func(tt: Dictionary) -> bool:
		return tt.get("road", false) or JS.truthy(tt.get("cityId")) or (nomad and tt.terrain == "field" and not naval and (u.type == "rider" or u.type == "horseArcher"))
	while queue.size():
		JS.stable_sort(queue, func(a, b): return b[2] - a[2])
		var cur: Array = queue.pop_front()
		var x: int = cur[0]
		var y: int = cur[1]
		var left: float = cur[2]
		var from = tile_at(s, x, y)
		for t in neighbors(s, x, y):
			if not can_enter(s, u, t, st):
				continue
			if t.get("owner") != null and Diplomacy.in_war_grace(s, u.owner, t.owner):
				continue
			if occ.has(int(t.y) * w + int(t.x)) and not free.has(int(t.y) * w + int(t.x)):
				continue
			var cost := 0.5 if roadish.call(from) and roadish.call(t) else 1.0
			var remain := left - cost
			if remain < 0:
				continue
			if not naval and (t.terrain == "forest" or t.terrain == "mountain") and not t.get("road", false):
				remain = 0
			var k := "%d,%d" % [t.x, t.y]
			if best.get(k, -1.0) >= remain:
				continue
			best[k] = remain
			if remain > 0:
				queue.append([int(t.x), int(t.y), remain])
	best.erase("%d,%d" % [u.x, u.y])
	return best


## Why a move to (x, y) cannot go now (the order fails, no detour): {"text": template, "params"?: …}, so the
## player learns what closed the way — mostly a unit that a ruler earlier in the round's order moved there.
## free: as in reachable (own units that leave this round). Mirrors blockedWhy in rules.ts.
static func blocked_why(s: Dictionary, u: Dictionary, x: int, y: int, free := {}) -> Dictionary:
	var st := unit_stats(s, u)
	var t = tile_at(s, x, y)
	if t == null or not can_enter(s, u, t, st):
		return {"text": "Bu vahid o xanaya gedə bilməz"}
	if t.get("owner") != null and Diplomacy.in_war_grace(s, u.owner, t.owner):
		return {"text": "Müharibə möhləti bitənədək qarşı tərəfin ərazisinə girmək olmaz"}
	var key := "%d,%d" % [x, y]
	var w: int = s.width
	var there = unit_at(s, x, y)
	if there != null and there.id != u.id and not free.has(y * w + x):
		if there.owner == u.owner:
			return {"text": "Hədəf xanada öz vahidin dayanır"}
		var who: String = player(s, there.owner).name
		if there.get("moved", false):
			return {"text": "{who} vahidi səndən əvvəl hədəf xanaya girdi", "params": {"who": who}}
		return {"text": "Hədəf xanada {who} vahidi dayanır", "params": {"who": who}}
	# one rival unit standing on the only way through: the nearest to the target (then by row, column)
	var span: int = int(st.move) + 2
	var near: Array = []
	for id in s.units:
		var v: Dictionary = s.units[id]
		if v.owner != u.owner and idist(v.x, v.y, u.x, u.y) <= span:
			near.append(v)
	JS.stable_sort(near, func(a, b):
		var d: int = idist(a.x, a.y, x, y) - idist(b.x, b.y, x, y)
		if d != 0:
			return d
		if int(a.y) != int(b.y):
			return int(a.y) - int(b.y)
		return int(a.x) - int(b.x))
	for v in near:
		var rest: Dictionary = s.units.duplicate()
		rest.erase(v.id)
		var without: Dictionary = s.duplicate()
		without.units = rest
		if not reachable(without, u, free).has(key):
			continue
		var who: String = player(s, v.owner).name
		if v.get("moved", false):
			return {"text": "Səndən əvvəl hərəkət edən {who} vahidi yolu kəsdi", "params": {"who": who}}
		return {"text": "Yolu {who} vahidi kəsdi", "params": {"who": who}}
	if not near.is_empty():
		var own: Dictionary = {}
		for id in s.units:
			if s.units[id].owner == u.owner:
				own[id] = s.units[id]
		var without_rivals: Dictionary = s.duplicate()
		without_rivals.units = own
		if reachable(without_rivals, u, free).has(key):
			return {"text": "Yolu bir neçə yad vahid kəsdi"}
	var alone: Dictionary = s.duplicate()
	alone.units = {u.id: u}
	if reachable(alone, u, free).has(key):
		return {"text": "Yolu öz vahidlərin kəsir"}
	return {"text": "Hədəf bu turda hərəkət məsafəsindən uzaqdır"}


# ---------- combat ----------


static func is_lancer(s: Dictionary, u: Dictionary) -> bool:
	return Data.units.lancers.has(u.type) or (u.type == "rider" and player(s, u.owner).civId == "macedon")


static func charge_bonus(s: Dictionary, a: Dictionary, d: Dictionary) -> float:
	if not is_lancer(s, a) or not a.get("moved", false):
		return 1.0
	var t = tile_at(s, d.x, d.y)
	return 1.5 if t != null and t.terrain == "field" and not t.get("cityId") else 1.0


## Nizə sırası: a pikeman with another friendly pikeman next to it stands as a line
static func in_pike_row(s: Dictionary, u: Dictionary) -> bool:
	for t in neighbors(s, u.x, u.y):
		var o = unit_at(s, t.x, t.y)
		if o != null and o.id != u.id and o.owner == u.owner and pikes().has(o.type):
			return true
	return false


## Nizəçi ⟷ fil: a lone pikeman ×1.5, a pike row ×2. Other pairs: type_bonus
static func type_bonus_at(s: Dictionary, att: Dictionary, def: Dictionary, attacking: bool) -> float:
	if pikes().has(att.type) and def.type == "elephant":
		return 2.0 if in_pike_row(s, att) else 1.5
	if attacking and def.type == "elephant" and unit_trait(att.type) == "vsElephant":
		return 2.0
	# archers over foot and riders over archers work only when they strike, not when they are struck
	var melee: Array = Data.units.meleeCavalry
	if not attacking and ((melee.has(att.type) and archers().has(def.type)) or (archers().has(att.type) and foot().has(def.type))):
		return 1.0
	return type_bonus(att.type, def.type)


static func type_bonus(att: String, def: String) -> float:
	var cav := cavalry()
	var melee: Array = Data.units.meleeCavalry
	if pikes().has(att) and cav.has(def):
		return 2.0
	if att == "elephant" and melee.has(def):
		return 1.5
	if melee.has(att) and archers().has(def):
		return 1.5
	if archers().has(att) and foot().has(def):
		return 1.0 if def == "legionary" else 1.5
	return 1.0


static func defense_bonus(s: Dictionary, d: Dictionary, attacker: Dictionary) -> float:
	var t: Dictionary = tile_at(s, d.x, d.y)
	var b := 1.0
	if t.get("cityId"):
		var c: Dictionary = s.cities[t.cityId]
		if c.get("owner") == d.owner:
			var owner := player(s, d.owner)
			var wall := 2.5 if owner.civId == "seljuk" else 3.0
			b = (wall + (1 if owner.techs.has("greatWall") else 0) + (1 if owner.techs.has("castle") else 0)) if c.walls else 1.5
			if owner.techs.has("hillForts"):
				b += 0.5
		if attacker.type == "catapult":
			var at: Array = player(s, attacker.owner).techs
			b /= 3.0 if at.has("shahiCannon") or at.has("artillery") else 2.0
	elif t.terrain == "mountain":
		b = mountain_defense(s, d.owner)
	elif t.terrain == "forest":
		b = 1.25
	return maxf(b, 0.5)


## Mountain defence: ×1.5. Maratha hold hills best: ×1.75.
static func mountain_defense(s: Dictionary, owner: String) -> float:
	return 1.75 if player(s, owner).civId == "maratha" else 1.5


static func cannon_bonus(s: Dictionary, u: Dictionary) -> int:
	if u.type != "catapult":
		return 0
	var t: Array = player(s, u.owner).techs
	var civ: String = player(s, u.owner).civId
	var battery: bool = t.has("artilleryCorps") or civ == "france"
	var elephants: bool = t.has("mughalArtillery") or civ == "mughal"
	if not battery and not elephants:
		return 0
	var bonus := 0
	var nxt := []
	for n in neighbors(s, u.x, u.y):
		var o = unit_at(s, n.x, n.y)
		if o != null and o.owner == u.owner:
			nxt.append(o)
	if battery and nxt.any(func(o): return o.type == "catapult"):
		bonus += 3 if civ == "france" and t.has("artilleryCorps") else 2
	if elephants and nxt.any(func(o): return o.type == "elephant"):
		bonus += 3 if civ == "mughal" and t.has("mughalArtillery") else 2
	return bonus


static func doctrine_defense(s: Dictionary, d: Dictionary, t) -> int:
	var civ: String = player(s, d.owner).civId
	if civ == "maratha" and foot().has(d.type) and t != null and t.terrain == "field" and not t.get("cityId"):
		return -1
	return 0


static func situational_attack(s: Dictionary, a: Dictionary, d: Dictionary) -> int:
	var p := player(s, a.owner)
	var t = tile_at(s, d.x, d.y)
	var b := 0
	if cavalry().has(a.type) and a.type != "elephant" and Data.has_tech(p.techs, p.civId, "stirrup") and t != null and t.terrain == "field" and not t.get("cityId"):
		b += 1
	if foot().has(a.type) and p.techs.has("steel") and t != null and t.get("cityId"):
		b += 1
	if a.type == "samurai" and p.civId == "japan" and a.hp < 3:
		b += 2
	# Dəvə qorxusu: a rider standing next to an enemy Zənburək hits 1 less (horses shy at camels)
	if cavalry().has(a.type) and a.type != "elephant" and _camel_near(s, a):
		b -= 1
	return b


static func _camel_near(s: Dictionary, a: Dictionary) -> bool:
	for t in neighbors(s, a.x, a.y):
		var o = unit_at(s, t.x, t.y)
		if o != null and o.type == "zamburak" and o.owner != a.owner and Diplomacy.hostile(s, a.owner, o.owner):
			return true
	return false


static func decimal_bonus(s: Dictionary, u: Dictionary) -> int:
	var p := player(s, u.owner)
	if not p.techs.has("decimalArmy"):
		return 0
	var friends := 0
	for t in neighbors(s, u.x, u.y):
		var o = unit_at(s, t.x, t.y)
		if o != null and o.owner == u.owner:
			friends += 1
	return 1 if friends >= 2 else 0


## Damage = share of force × (attack + 2) × 2.25: at attack 2 the old ×4.5, higher attack no longer counts twice
const DMG_BASE := 2.0
const DMG_SCALE := 2.25


## Zireh is on: the common tech, or a state's own tech in its slot that says so; Onluq sistem is not armour ("noArmor")
static func armor_on(p: Dictionary) -> bool:
	if p.techs.has("armor"):
		return true
	var id = Data.civs[p.civId].uniqueTechs.get("armor")
	return id != null and p.techs.has(id) and not Data.all_techs.get(id, {}).get("noArmor", false)


static func preview_combat(s: Dictionary, a: Dictionary, d: Dictionary) -> Dictionary:
	var ast := unit_stats(s, a)
	var dst := unit_stats(s, d)
	var d_tile = tile_at(s, d.x, d.y)
	var acv: Dictionary = Data.civs[player(s, a.owner).civId]
	var malazgird := 1 if acv.get("enemyLandAttack", false) and d_tile != null and d_tile.get("owner") and d_tile.owner != a.owner else 0
	var king_hunt := 2 if acv.get("kingHunter", false) and d.type == "king" else 0
	# Nizəli atlı fil ilə döyüşəndə +1 hücum
	var lancer_vs_elephant := 1 if d.type == "elephant" and is_lancer(s, a) else 0
	var a_atk: float = (ast.attack + decimal_bonus(s, a) + malazgird + king_hunt + cannon_bonus(s, a) + situational_attack(s, a, d) + lancer_vs_elephant + trait_attack(s, a, d)) * maxf(type_bonus_at(s, a, d, true), charge_bonus(s, a, d))
	var holy := 0.5 if d_tile != null and d_tile.get("owner") == d.owner and player(s, d.owner).techs.has("tengri") else 0.0
	var d_doc := doctrine_defense(s, d, d_tile)
	var d_def: float = maxf(0.5, dst.defense + decimal_bonus(s, d) + holy + d_doc + trait_defense(s, d, a)) * type_bonus_at(s, d, a, false)
	var a_force: float = a_atk * (float(a.hp) / float(ast.hp))
	var d_force: float = d_def * (float(d.hp) / float(dst.hp)) * defense_bonus(s, d, a)
	var total := a_force + d_force
	if total == 0:
		total = 1.0
	var damage := maxi(1, JS.jround((a_force / total) * (a_atk + DMG_BASE) * DMG_SCALE))
	var in_range: bool = idist(a.x, a.y, d.x, d.y) <= dst.range
	var retaliation := JS.jround((d_force / total) * (d_def + DMG_BASE) * DMG_SCALE) if d.hp - damage > 0 and in_range else 0
	return {"damage": damage, "retaliation": retaliation}


# ---------- territory & cities ----------


static func claim_territory(s: Dictionary, c: Dictionary) -> void:
	var r := 2 if c.level >= 3 else 1
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var t = tile_at(s, c.x + dx, c.y + dy)
			if t == null:
				continue
			var oc = t.get("ownerCity")
			if oc and oc != c.id and s.cities.has(oc) and s.cities[oc].get("owner"):
				continue
			if c.get("owner") == null:
				t.erase("owner")
			else:
				t.owner = c.owner
			t.ownerCity = c.id


static func set_city_owner(s: Dictionary, c: Dictionary, owner) -> void:
	c.owner = owner
	c.isCapital = false
	var keep: bool = owner != null and player(s, owner).civId == "ottoman"
	for t in s.tiles:
		if t.get("ownerCity") == c.id:
			if owner == null:
				t.erase("owner")
			else:
				t.owner = owner
			var b = t.get("building")
			if b == null:
				continue
			if keep and b.worked:
				player(s, owner).villagers += 1
			else:
				b.worked = false
	claim_territory(s, c)


static func strongest_city(s: Dictionary, pid: String):
	var cs := cities_of(s, pid)
	JS.stable_sort(cs, func(a, b): return (b.level - a.level) if b.level != a.level else (b.pop - a.pop))
	return cs[0] if cs.size() else null


static func connected_to_capital(s: Dictionary, c: Dictionary) -> bool:
	if not c.get("owner"):
		return false
	var cap = null
	for cc in cities_of(s, c.owner):
		if cc.isCapital:
			cap = cc
			break
	if cap == null or cap.id == c.id:
		return false
	var seen := {"%d,%d" % [c.x, c.y]: true}
	var q := [[int(c.x), int(c.y)]]
	while q.size():
		var cur: Array = q.pop_front()
		if cur[0] == cap.x and cur[1] == cap.y:
			return true
		for t in neighbors(s, cur[0], cur[1]):
			var k := "%d,%d" % [t.x, t.y]
			if seen.has(k):
				continue
			if not (t.get("road", false) or t.get("cityId")) or t.get("owner") != c.owner:
				continue
			seen[k] = true
			q.append([int(t.x), int(t.y)])
	return false


static func city_buildings(s: Dictionary, c: Dictionary) -> Array:
	var out := []
	for t in s.tiles:
		if t.get("ownerCity") == c.id and t.get("building") != null and is_workplace(t.building.type):
			out.append(t)
	return out


static func worked_buildings(s: Dictionary, pid: String) -> Array:
	var out := []
	for t in s.tiles:
		var b = t.get("building")
		if t.get("owner") == pid and b != null and b.worked and is_workplace(b.type):
			out.append(t)
	return out


static func free_villagers(s: Dictionary, pid: String) -> int:
	var p = find_player(s, pid)
	return (p.villagers if p != null else 0) - worked_buildings(s, pid).size()


static func building_yield(p: Dictionary, type: String, level := 1) -> Dictionary:
	if not is_workplace(type):
		return {}
	var y: Dictionary = Data.buildings.levelYield[type][mini(max_level(), maxi(1, level)) - 1]
	if Data.has_tech(p.techs, p.civId, "mountainWealth"):
		if type == "quarry":
			return _add(y, "stone", 1)
		if type == "goldmine":
			return _add(y, "gold", 1)
	return y


static func player_income(s: Dictionary, p: Dictionary) -> Dictionary:
	var r := {"food": 0, "wood": 0, "stone": 0, "gold": 0}
	var loyal_only: bool = p.rebellion > 0 and (p.techs.has("royalRoad") or p.civId == "persia")
	if p.rebellion > 0 and not loyal_only:
		return r
	var t: Array = p.techs
	for c in cities_of(s, p.id):
		var linked := connected_to_capital(s, c)
		if loyal_only and not c.isCapital and not linked:
			continue
		r.gold += 1 + floori(c.level / 2.0)
		# Bazar: only a city that has built its market earns the extra gold
		if Data.has_tech(t, p.civId, "market") and city_has_market(s, c.id):
			r.gold += 1
		if t.has("registan"):
			r.gold += 1
		if linked:
			r.gold += Data.num("roadLinkGold")
			if t.has("silkRoad"):
				r.gold += 2
			elif Data.has_tech(t, p.civId, "trade"):
				r.gold += 1
			if t.has("romanRoads"):
				r.gold += 1
			if t.has("caravan"):
				r.gold += 1
		if c.isCapital and t.has("tore"):
			r.gold += 1
		if t.has("divan"):
			r.gold += 1
		var best_port := 0
		var any_port := false
		var shipyard := false
		for tt in s.tiles:
			if tt.get("ownerCity") == c.id:
				var pl := port_level(tt)
				best_port = maxi(best_port, pl)
				if pl > 0:
					any_port = true
				if pl >= 3:
					shipyard = true
		if t.has("harbourTrade"):
			r.gold += best_port
		if p.civId == "england" and any_port:
			r.gold += 1
		if p.civId == "spain" and overseas(s, p.id, c):
			r.gold += 2
		if shipyard:
			r.gold += 1
		for bt in city_buildings(s, c):
			var b: Dictionary = bt.building
			if not b.worked or b.growIn > 0:
				continue
			var y := building_yield(p, b.type, b.get("level", 1))
			for k in y:
				r[k] += y[k]
	if t.has("observatory"):
		r.gold += mini(4, floori(t.size() / 5.0))
	r.gold += caravan_gold(s, p.id) + pearl_gold(s, p.id)
	return r


static func overseas(s: Dictionary, pid: String, c: Dictionary) -> bool:
	var cap = null
	for x in cities_of(s, pid):
		if x.isCapital:
			cap = x
			break
	if cap == null or cap.id == c.id:
		return false
	var w: int = s.width
	var seen := {int(cap.y) * w + int(cap.x): true}
	var queue := [cap]
	while queue.size():
		var at = queue.pop_back()
		for n in neighbors(s, at.x, at.y):
			var i: int = int(n.y) * w + int(n.x)
			if seen.has(i) or not (is_land(n) or n.get("road", false)):
				continue
			if n.x == c.x and n.y == c.y:
				return false
			seen[i] = true
			queue.append(n)
	return true


# ---------- coast, markets, caravans, pearls ----------


static func is_coast(s: Dictionary, t: Dictionary) -> bool:
	if t.terrain != "water" and t.terrain != "ocean":
		return false
	for n in neighbors(s, t.x, t.y):
		if is_land(n):
			return true
	return false


static func city_has_market(s: Dictionary, city_id: String) -> bool:
	for t in s.tiles:
		if t.get("ownerCity") == city_id and t.get("building") != null and t.building.type == "market":
			return true
	return false


static func markets_of(s: Dictionary, pid: String) -> Array:
	var out := []
	for t in s.tiles:
		if t.get("owner") == pid and t.get("building") != null and t.building.type == "market":
			out.append(t)
	return out


static func exchange_rate(p: Dictionary) -> int:
	return 2 if p.civId == "safavid" else Data.num("exchangeRate")


## market "x,y" -> partner markets ["x,y", ...]
static func caravan_links(s: Dictionary, pid: String) -> Dictionary:
	var out := {}
	var mine := markets_of(s, pid)
	if mine.is_empty():
		return out
	var friends := {pid: true}
	for a in Diplomacy.allies(s, pid):
		friends[a] = true
	var w: int = s.width
	var is_node := func(t: Dictionary) -> bool:
		return (t.get("road", false) or JS.truthy(t.get("cityId"))) and t.get("owner") and friends.has(t.owner)
	var markets := []
	for t in s.tiles:
		if t.get("building") != null and t.building.type == "market" and t.get("owner") and friends.has(t.owner):
			markets.append(t)
	var comp := {}
	var nxt := 0
	for t in s.tiles:
		var i0: int = int(t.y) * w + int(t.x)
		if not is_node.call(t) or comp.has(i0):
			continue
		var id := nxt
		nxt += 1
		var q := [t]
		comp[i0] = id
		while q.size():
			var c = q.pop_back()
			for n in neighbors(s, c.x, c.y):
				var ni: int = int(n.y) * w + int(n.x)
				if comp.has(ni) or not is_node.call(n):
					continue
				comp[ni] = id
				q.append(n)
	var nets_of := {}
	for m in markets:
		var ns := {}
		for n in neighbors(s, m.x, m.y):
			var ci = comp.get(int(n.y) * w + int(n.x))
			if ci != null:
				ns[ci] = true
		nets_of["%d,%d" % [m.x, m.y]] = ns
	for m in mine:
		var mk := "%d,%d" % [m.x, m.y]
		var a: Dictionary = nets_of[mk]
		var partners := []
		for o in markets:
			var ok := "%d,%d" % [o.x, o.y]
			if ok == mk:
				continue
			for x in nets_of[ok]:
				if a.has(x):
					partners.append(ok)
					break
		out[mk] = partners
	return out


static func caravan_gold(s: Dictionary, pid: String) -> int:
	var g := 0
	var links := caravan_links(s, pid)
	for k in links:
		g += Data.num("caravanGold") * mini(Data.num("caravanMax"), links[k].size())
	return g


static func pearl_gold(s: Dictionary, pid: String) -> int:
	var n := 0
	for u in units_of(s, pid):
		var t = tile_at(s, u.x, u.y)
		if is_naval(u.type) and t != null and t.get("resource") == "pearl" and not is_coast(s, t):
			n += 1
	return n * Data.num("pearlGold")


static func score(s: Dictionary, pid: String) -> int:
	var p := player(s, pid)
	var cs := cities_of(s, pid)
	var lv := 0
	for c in cs:
		lv += c.level * 40
	var units := 0
	for u in units_of(s, pid):
		units += 1 + u.get("cargo", []).size()
	var land := 0
	for t in s.tiles:
		if t.get("owner") == pid:
			land += 1
	return cs.size() * 100 + lv + p.villagers * 5 + p.techs.size() * 30 + floori(p.resources.gold / 5.0) + units * 10 + land * 5
