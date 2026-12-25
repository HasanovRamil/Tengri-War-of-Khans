class_name I18n
extends RefCounted
## Texts in the chosen language, from res://shared/i18n/<lang>.json .
## The key is the Azerbaijani text; Azerbaijani needs no table. Game data (civs, techs,
## units, buildings) come from the data part of the same files.

static var lang := "az"
static var _tables := {}

const TERRAIN := {"field": "Tarla", "forest": "Meşə", "mountain": "Dağ", "water": "Dayaz su", "ocean": "Okean", "fog": "Kəşf olunmayıb"}


static func _table() -> Dictionary:
	return _table_of(lang)


static func _table_of(l: String) -> Dictionary:
	if l == "az":
		return {}
	if not _tables.has(l):
		var tb = JS.load_json("res://shared/i18n/%s.json" % l)
		_tables[l] = tb if tb is Dictionary else {}
	return _tables[l]


## Where a language has no text of its own, English is shown (Turkish falls back to Azerbaijani, as before)
static func fallback() -> String:
	return "az" if lang in ["az", "tr"] else "en"


## t("{city}: şəhər xanası doludur", params); "@tech:id" and "@t:text" in params are translated
## Tests set this to collect texts asked for in another language that have no translation
## (texts taken from a list, e.g. I18n.t(spec[1]), are not seen by scripts/godot-i18n-check.ts)
static var missing = null


static func t(az: String, params := {}) -> String:
	var tb := _table()
	var out: String = tb.get("ui", {}).get(az, _table_of(fallback()).get("ui", {}).get(az, az)) if tb.size() else az
	if missing != null and tb.size() and not tb.get("ui", {}).has(az) and az.strip_edges() != "":
		missing[az] = true
	for _pass in 2:
		for k in params:
			out = out.replace("{" + String(k) + "}", _ref(_param(params[k])))
	return out


## Numbers from the server's JSON arrive as floats: 5000.0 is shown as "5000"
static func _param(v) -> String:
	return str(int(v)) if v is float and v == floorf(v) else str(v)


## A village has no name of its own ("Kənd 3"), so it is translated; town names are not
static func city_name(n: String) -> String:
	if n.begins_with("Kənd ") and n.substr(5).is_valid_int():
		return t("Kənd {n}", {"n": n.substr(5)})
	return n


## Upper case by the rules of the language: i → İ in Azerbaijani and Turkish ("PAKETİ AL")
static func upper(s: String) -> String:
	return s.replace("i", "İ").to_upper() if lang in ["az", "tr"] else s.to_upper()


static func _ref(v: String) -> String:
	if v.begins_with("Kənd "):
		return city_name(v)
	if v.begins_with("@t:"):
		return t(v.substr(3))
	if v.begins_with("@tech:"):
		return tech_name(v.substr(6))
	return v


static func _data(kind: String, id: String):
	var tb := _table()
	if tb.size() == 0:
		return null
	return tb.data.get(kind, {}).get(id)


static func tech_name(id: String) -> String:
	var r = _data("techs", id)
	return r[0] if r != null else String(Data.all_techs.get(id, {}).get("name", id))


static func tech_text(id: String) -> String:
	var r = _data("techs", id)
	return r[1] if r != null else String(Data.all_techs.get(id, {}).get("text", ""))


## `rid`: the ruler who leads. The soldiers of his age have their own words (a musketeer is no "Oxçu", a slinger no "Mancanaq")
static func unit_name(type: String, civ := "", rid := "") -> String:
	if type == "commander" and civ != "" and Data.commanders.has(civ):
		var c: Dictionary = Data.commanders[civ]
		return c.get(lang, c.az)
	var shown = SoldierArt.name_of(rid, civ, type)
	if shown != null:
		return String(shown.get(lang, shown.az))
	# a state's own name for a common unit (Əfşar topu = Zənburək)
	if civ != "" and Data.civs.has(civ):
		var un = Data.civs[civ].get("unitNames", {}).get(type)
		if un != null:
			return String(un.get(lang, un.az))
	# a ruler's 11th that is one of the state's own soldiers takes that soldier's name (and its translation)
	var own = Data.units.get("baseOf", {}).get(type)
	if own != null:
		return unit_name(String(own), civ, rid)
	if type == "ship" and civ != "":
		var row = _data("civs", civ)
		return row[4] if row != null else String(Data.civs[civ].shipName)
	var r = _data("units", type)
	return r if r != null else String(Data.units.names.get(type, type))


## A roster ruler's name (shared/roster.json id): the translation when there is one, else the catalogue's own
static func roster_name(id: String, az: String) -> String:
	if lang == "az":
		return az
	Data.ensure()
	var names: Dictionary = Data.ruler_names.get(id, {})
	# languages without their own spelling show the English one, never the Azerbaijani
	if names.has(lang) or names.has("en"):
		return String(names.get(lang, names.get("en")))
	# one of a state's three first rulers: named in rulers.json
	var r: Dictionary = Data.roster.get(id, {})
	if r.get("legacy") is String:
		var at := String(r.legacy).split(":")
		var rs: Dictionary = Data.rulers.get(at[0], {})
		var list: Array = rs.get(lang, rs.get("en", []))
		if at.size() > 1 and int(at[1]) >= 1 and int(at[1]) <= list.size():
			return String(list[int(at[1]) - 1])
	return az


static func building_name(type: String) -> String:
	var r = _data("buildings", type)
	return r if r != null else String(Data.buildings.names.get(type, type))


static func branch_name(b: String) -> String:
	var r = _data("branches", b)
	return r if r != null else String(Data.techs.branches.get(b, b))


static func civ_name(id: String) -> String:
	var r = _data("civs", id)
	return r[0] if r != null else String(Data.civs[id].name)


static func civ_strengths(id: String) -> Array:
	var r = _data("civs", id)
	var all: Array = [r[5], r[6], r[7]] if r != null else Data.civs[id].strengths
	return all.filter(func(x): return String(x) != "")


static func civ_weakness(id: String) -> String:
	var r = _data("civs", id)
	return String(r[8]) if r != null and r.size() > 8 else String(Data.civs[id].get("weakness", ""))


## The state's battle style in the chosen language: [strong side, weak side], [] when it has none
static func civ_doctrine(id: String) -> Array:
	Data.ensure()
	var d: Dictionary = Data.doctrines.get(id, {})
	if d.is_empty():
		return []
	return Array(d.get(lang, d.get("az", [])))


## The civ's ruler levels ({level, title, hero, text}) in the chosen language
static func civ_levels(id: String) -> Array:
	var r = _data("civs", id)
	var out: Array = []
	var levels: Array = Data.civs[id].get("levels", [])
	for i in levels.size():
		var l: Dictionary = levels[i]
		if r != null and r.size() > 11 + i * 3:
			out.append({"level": l.get("level", i + 1), "title": r[9 + i * 3], "hero": r[10 + i * 3], "text": r[11 + i * 3]})
		else:
			out.append(l)
	return out


static func civ_short(id: String) -> String:
	var r = _data("civs", id)
	return r[1] if r != null else String(Data.civs[id].short)


static func terrain(kind: String) -> String:
	return t(TERRAIN.get(kind, kind))


## How a player is shown: computer rivals by their nation, people by their name
static func player_name(p: Dictionary) -> String:
	if p.isAI:
		return civ_short(p.civId)
	var n := String(p.name)
	if n.begins_with("Oyunçu "):
		return t("Oyunçu {n}", {"n": n.substr(7)})
	return t(n) if n == "Sən" else n


## The title of a ruler level ("Çöl başçısı"), or "" when the state has none (rulers.json "titles")
static func ruler_title(civ: String, i: int) -> String:
	var ts = Data.rulers[civ].get("titles")
	if ts == null:
		return ""
	return String(ts.get(lang, ts.az)[i])


static func ruler_name(p: Dictionary) -> String:
	# a roster ruler (the 10+1 army) leads: its own name
	var rid = p.get("rulerId")
	if rid is String and Data.roster.has(rid):
		var rr: Dictionary = Data.roster[rid]
		if not (rr.get("legacy") is String):
			return roster_name(rid, String(rr.name))
	var r = p.get("ruler")
	if r != null:
		var rs: Dictionary = Data.rulers[p.civId]
		return rs.get(lang, rs.az)[r]
	var row = _data("civs", p.civId)
	return row[3] if row != null else String(Data.civs[p.civId].king)
