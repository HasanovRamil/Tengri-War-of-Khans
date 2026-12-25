class_name Data
extends RefCounted
## The game tables, read from res://shared/*.json — a copy of the repository's shared/ folder
## (scripts/sync-shared.ts). The TypeScript app and server read the very same files.

static var _ready := false
static var civs: Dictionary  # civId -> civ (same fields as src/game/civs.ts)
static var civ_ids: Array  # in file order
static var rulers: Dictionary
## what each state called its commanders (Paşa, Noyan…): civ -> {az, en, ru, tr}
static var commanders: Dictionary
static var units: Dictionary  # base, names, cost, cavalry, meleeCavalry, lancers, cargo, shipPortLevel, shipUpgrade, villagerCost
static var buildings: Dictionary  # cost, names, maxLevel, levelTech, levelYield, upgradeCost, portLevelTech, portUpgradeCost
static var techs: Dictionary  # branches, common, unique
## each state's battle style: civId -> {az|en|ru|tr: [strong side, weak side]} (shared/doctrines.json)
static var doctrines: Dictionary
static var game: Dictionary  # mapSizes, mapTypes, winModes, scoreLimits, difficulties, numbers...
static var all_techs: Dictionary  # id -> tech
static var common: Array
## the ruler roster (shared/roster.json): id -> {id, civId, name, rarity, legacy, unitType...}
static var roster: Dictionary
## ids of rulers the catalogue had twice: dropped id -> kept id (an owner of the dropped one holds the kept one)
static var roster_merged: Dictionary
static var _trees := {}  # civId -> research tree


## roster id -> {en, tr, ru}: the rulers' names in other languages (the website reads the same file)
static var ruler_names: Dictionary


static func ensure() -> void:
	if _ready:
		return
	_ready = true
	civs = JS.load_json("res://shared/civs.json")
	civ_ids = civs.keys()
	rulers = JS.load_json("res://shared/rulers.json")
	commanders = JS.load_json("res://shared/commanders.json")
	units = JS.load_json("res://shared/units.json")
	buildings = JS.load_json("res://shared/buildings.json")
	techs = JS.load_json("res://shared/techs.json")
	game = JS.load_json("res://shared/game.json")
	doctrines = JS.load_json("res://shared/doctrines.json")
	var ros: Dictionary = JS.load_json("res://shared/roster.json")
	for r in ros.rulers:
		roster[r.id] = r
	roster_merged = ros.get("merged", {})
	ruler_names = JS.load_json("res://shared/ruler-names.json")
	common = techs.common
	for t in techs.common:
		all_techs[t.id] = t
	for t in techs.unique:
		all_techs[t.id] = t


static func civ(id: String) -> Dictionary:
	ensure()
	return civs[id]


static func num(key: String) -> int:
	ensure()
	return game.numbers[key]


## Elçilik, Andlaşma, İttifaq ticarəti: open from the start in İttifaq mode, gone in İttifaqsız mode (ALLIANCE_TECHS)
const ALLIANCE_TECHS := ["embassy", "covenant", "allianceTrade"]


## The research tree a civ sees: common techs with its unique ones swapped in (techTreeFor).
## mode = the state's diplomacyMode ("" = simple): İttifaqsız drops the alliance techs, Casuslar grows from Törə
static func tree_for(civ_id: String, mode = "") -> Array:
	ensure()
	var no_alliance: bool = mode == "noAlliance"
	var key := civ_id + ("|noAlliance" if no_alliance else "")
	if _trees.has(key):
		return _trees[key]
	var c: Dictionary = civs[civ_id]
	var out := []
	for t0 in common:
		var t: Dictionary = t0
		if no_alliance:
			if ALLIANCE_TECHS.has(t.id):
				continue
			if t.get("requires") == "embassy":
				t = t.duplicate()
				t.requires = "tore"
		var requires = civ_tech_id(civ_id, t.requires) if t.get("requires") else null
		var requires2 = civ_tech_id(civ_id, t.requires2) if t.get("requires2") else null
		var excludes = civ_tech_id(civ_id, t.excludes) if t.get("excludes") else null
		var uid = c.uniqueTechs.get(t.id)
		var x: Dictionary
		if uid == null:
			x = t.duplicate()
		else:
			x = all_techs[uid].duplicate()
			x.branch = t.branch
			x.tier = t.tier
		_set_or_erase(x, "requires", requires)
		_set_or_erase(x, "requires2", requires2)
		_set_or_erase(x, "excludes", excludes)
		out.append(x)
	_trees[key] = out
	return out


static func _set_or_erase(d: Dictionary, k: String, v) -> void:
	if v == null:
		d.erase(k)
	else:
		d[k] = v


static func civ_tech_id(civ_id: String, common_id: String) -> String:
	ensure()
	return civs[civ_id].uniqueTechs.get(common_id, common_id)


static func has_tech(techs_list: Array, civ_id: String, common_id: String) -> bool:
	return techs_list.has(civ_tech_id(civ_id, common_id)) or techs_list.has(common_id)


## The leading ruler's start tech: his own (civs.json levels[i].startTech) or the state's. No ruler (the computer, old saves) = the 3rd.
static func civ_start_tech(civ_id: String, ruler = null) -> String:
	ensure()
	var c: Dictionary = civs[civ_id]
	var lvl := 2
	if ruler is int or ruler is float:
		var n := int(ruler)
		if n >= 0 and n <= 2 and float(ruler) == float(n):
			lvl = n
	var levels: Array = c.get("levels", [])
	if lvl < levels.size() and levels[lvl] is Dictionary and levels[lvl].has("startTech"):
		return String(levels[lvl].startTech)
	return String(c.startTech)


static func starting_techs(civ_id: String, mode = "", ruler = null) -> Array:
	ensure()
	var start_tech := civ_start_tech(civ_id, ruler)
	var start_id := civ_tech_id(civ_id, start_tech)
	var out: Array = [start_id]
	if mode == "alliance":
		for id in ALLIANCE_TECHS:
			out.append(civ_tech_id(civ_id, id))
	var start_units := {}
	var st = all_techs.get(start_id)
	if st != null:
		for u in st.get("unlocksUnits", []):
			start_units[u] = true
	if start_id != start_tech:
		var raw_st = all_techs.get(start_tech)
		if raw_st != null:
			for u in raw_st.get("unlocksUnits", []):
				start_units[u] = true
	if start_units.is_empty():
		return out
	for t in tree_for(civ_id, mode):
		if t.get("unique", false):
			continue
		var uu: Array = t.get("unlocksUnits", [])
		var ub: Array = t.get("unlocksBuildings", [])
		if uu.is_empty() or not ub.is_empty():
			continue
		var all_known := true
		for u in uu:
			if not start_units.has(u):
				all_known = false
				break
		if all_known and not out.has(t.id):
			out.append(t.id)
	return out


static func researched_count(techs_list: Array, civ_id: String, mode = "") -> int:
	# the free starting techs of any of the state's rulers (the price does not depend on who leads)
	var free: Array = []
	for r in [0, 1, 2]:
		free.append_array(starting_techs(civ_id, mode, r))
	var n := 0
	for t in techs_list:
		if not free.has(t):
			n += 1
	return n


const DIPLOMACY_TECHS := ["embassy", "covenant", "spies", "informers", "greatMap", "spyNetwork"]


static func tech_cost(tech: Dictionary, city_count: int, civ_id: String, techs_list: Array, mode = "") -> int:
	var tier: int = tech.get("costTier", tech.tier)
	var base: int = tier * 2 + maxi(0, city_count - 1) + floori(researched_count(techs_list, civ_id, mode) / 2.0)
	var discount := (0.1 if techs_list.has("writing") else 0.0) + (0.15 if techs_list.has("madrasa") else 0.0)
	var civ_mult := 1.0
	if civ_id == "maratha" and tech.id == "mountaineering":
		civ_mult = 0.5
	elif civ_id == "russia":
		civ_mult = 1.1
	elif civ_id == "gokturk" and tech.branch == "navy":
		civ_mult = 1.2
	elif civ_id == "japan" and DIPLOMACY_TECHS.has(tech.id):
		civ_mult = 1.2
	return maxi(1, JS.jround(base * (1 - discount) * civ_mult * float(tech.get("costMult", 1))))


static func locked_by(techs_list: Array, civ_id: String, tech_id: String, mode = ""):
	for t in tree_for(civ_id, mode):
		if t.id == tech_id:
			var ex = t.get("excludes")
			return ex if ex != null and techs_list.has(ex) else null
	return null
