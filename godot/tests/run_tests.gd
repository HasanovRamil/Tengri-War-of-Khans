extends SceneTree
## Headless checks: godot --headless --path godot -s res://tests/run_tests.gd
## Exits with code 1 if anything fails.

var failed := 0
var checks := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failed += 1


func _initialize() -> void:
	await process_frame
	_grid()
	_achievements()
	_turn_order()
	_net()
	_camera()
	_ships()
	_team_peace()
	_prices()
	_soldier_art()
	# a check section that crashed never reaches its checks: treat a short run as a failure
	const EXPECTED := 25 + 10 + 7 + 5 + 4 + 9
	if checks < EXPECTED:
		print("FAIL only %d of %d checks ran (a section crashed)" % [checks, EXPECTED])
		failed += 1
	print("%d FAILED" % failed if failed else "all %d godot checks ok" % checks)
	quit(1 if failed else 0)


func _grid() -> void:
	var g := TileGrid.new(18, 18)
	check(g.neighbors(Vector2i(0, 0)).size() == 3 and g.neighbors(Vector2i(5, 5)).size() == 8, "square grid: 8 neighbours inside, 3 in a corner (Polytopia rules)")
	check(g.distance(Vector2i(0, 0), Vector2i(3, 2)) == 3, "diagonal steps count as one")
	for c in [Vector2i(0, 0), Vector2i(17, 17), Vector2i(4, 11)]:
		check(g.from_world(g.to_world(c)) == c, "tile %s -> world -> tile round trip" % c)


func _achievements() -> void:
	var d := Achievements.data()
	check(d.achievements.size() >= 250 and d.categories.size() == 15, "achievements: %d in %d sections" % [d.achievements.size(), d.categories.size()])
	var k := Achievements.by_id("kills_25")
	check(Achievements.describe(k, "en").contains("25") and not Achievements.describe(k, "az").contains("{n}"), "a description carries its target")
	check(Achievements.text(k.name, "xx") == Achievements.text(k.name, "az"), "an unknown language falls back to Azerbaijani")
	check(Achievements.evaluate({"kills": 25}, ["kills_1"]).has("kills_25") and not Achievements.evaluate({"kills": 24}, []).has("kills_25"), "unlocks at the target, not before")
	check(Achievements.evaluate({"kills": 25}, ["kills_1", "kills_5", "kills_25"]).is_empty(), "nothing is unlocked twice")
	var every := true
	for a in d.achievements:
		for r in a.rewards:
			if not r in ["medal", "badge", "title"]:
				every = false
	check(every, "rewards are only medals, badges and titles (no gameplay advantage)")


## Fair turn order (engine/order.gd): the same fixed order-only game as scripts/turn-order-lib.ts → orderTrace()
func _turn_order() -> void:
	var players := []
	for i in 7:
		players.append({"id": "p%d" % i, "alive": true, "isAI": true})
	var s := {"players": players, "round": 1, "turnOrder": ["p3", "p0", "p5", "p1", "p6", "p2", "p4"]}
	TurnOrder.ensure(s)
	var drops := {5: 1, 6: 0, 13: 2, 20: 1, 28: 0}
	var text := ""
	for r in range(1, 41):
		s.round = r
		var order: Array = TurnOrder.turn_order(s).map(func(p): return p.id)
		text += ",".join(order) + ";"
		if drops.has(r):
			var gone: String = order[drops[r]]
			for p in players:
				if p.id == gone:
					p.alive = false
			TurnOrder.drop(s, gone)
	text += "epoch%d" % int(s.turnPlan.epoch)
	var h := text.sha256_text().left(16)
	check(h == "2e528ebd1036479e", "fixed order trace equals the TypeScript engine (%s)" % h)
	var rows := TurnOrder.build_schedule(["a", "b", "c", "d", "e"])
	var places_ok := true
	for who in ["a", "b", "c", "d", "e"]:
		for j in 5:
			var n := 0
			for row in rows:
				if row[j] == who:
					n += 1
			if n != 2:
				places_ok = false
	check(rows.size() == 10 and places_ok, "5 rulers: 10-round schedule, everyone in every place twice")


## The saved sign-in lasts: only the server's own "signed out" answer forgets it, and a save survives a reload.
func _net() -> void:
	var net_script: GDScript = load("res://scripts/net.gd")
	check(net_script.ends_session(401, {"error": "x", "signedOut": true}), "server says the sign-in is gone: sign out")
	check(net_script.ends_session(401, {"error": "Qeydiyyat lazımdır — hesabına daxil ol"}), "older server's sign-in error: sign out")
	check(not net_script.ends_session(401, {"error": "İstifadəçi adı / e-poçt və ya şifrə səhvdir"}), "wrong password: stay signed in")
	check(not net_script.ends_session(401, {}), "401 page from a proxy or Wi-Fi (not our JSON): stay signed in")
	check(not net_script.ends_session(502, {"signedOut": true}) and not net_script.ends_session(0, {}), "server down or no internet: stay signed in")
	var file := "user://net-test.cfg"
	var a: Node = net_script.new()
	a.server = "https://example.test"
	a.token = "tok-123"
	a.user_name = "Xaqan"
	a.save_cfg(file)
	var b: Node = net_script.new()
	b.load_cfg(file)
	check(b.token == "tok-123" and b.user_name == "Xaqan" and b.server == "https://example.test", "the saved sign-in is read back")
	check(not FileAccess.file_exists(file + ".tmp"), "no half-written copy is left behind")
	# the app closed in the middle of a save: the file being written is used
	DirAccess.remove_absolute(file)
	a.token = "tok-456"
	var cfg := ConfigFile.new()
	cfg.set_value("net", "token", "tok-456")
	cfg.set_value("net", "name", "Xaqan")
	cfg.save(file + ".tmp")
	var c: Node = net_script.new()
	c.load_cfg(file)
	check(c.token == "tok-456", "a save cut short still keeps the sign-in")
	DirAccess.remove_absolute(file + ".tmp")
	# the official domain: a sign-in saved with the old ocaq.net address moves there and stays signed in
	check(net_script.DEFAULT_SERVER == "https://tengriwarofkhans.com", "the game talks to the official domain")
	check(net_script.migrate_server("https://api.ocaq.net/ramilisaugur") == net_script.DEFAULT_SERVER and net_script.migrate_server(" https://API.ocaq.net/ramilisaugur/ ") == net_script.DEFAULT_SERVER and net_script.migrate_server("") == net_script.DEFAULT_SERVER, "the old address (any spelling) moves to the official domain")
	check(net_script.migrate_server("http://127.0.0.1:1313") == "http://127.0.0.1:1313" and net_script.migrate_server("https://example.test/") == "https://example.test", "a test or local server stays")
	var old := ConfigFile.new()
	old.set_value("net", "server", "https://api.ocaq.net/ramilisaugur")
	old.set_value("net", "token", "tok-old")
	old.set_value("net", "name", "Xaqan")
	old.save(file)
	var d: Node = net_script.new()
	d.load_cfg(file)
	check(d.server == net_script.DEFAULT_SERVER and d.token == "tok-old" and d.user_name == "Xaqan", "an old install moves to the official domain and stays signed in")
	var moved := ConfigFile.new()
	moved.load(file)
	check(str(moved.get_value("net", "server", "")) == net_script.DEFAULT_SERVER and str(moved.get_value("net", "token", "")) == "tok-old", "the move is saved, the sign-in with it")
	check(d.base_url() == net_script.DEFAULT_SERVER, "requests go to the official domain")
	check(d._use_legacy(HTTPRequest.RESULT_CANT_RESOLVE) and d.base_url() == net_script.LEGACY_SERVER, "while the official domain cannot be found, the old proxy answers")
	check(not d._use_legacy(HTTPRequest.RESULT_CANT_RESOLVE), "only one detour per request")
	d._legacy = false
	check(not d._use_legacy(HTTPRequest.RESULT_TIMEOUT) and d.base_url() == net_script.DEFAULT_SERVER, "a timeout does not switch servers")
	d.server = "http://127.0.0.1:1313"
	check(not d._use_legacy(HTTPRequest.RESULT_CANT_CONNECT) and d.base_url() == "http://127.0.0.1:1313", "a test or local server never switches")
	DirAccess.remove_absolute(file)
	d.free()
	a.free()
	b.free()
	c.free()


## The first zoom of a game looks at both sides of the screen and at the map (MapCamera.start_level):
## portrait and landscape phones, narrow and wide, small and huge maps
func _camera() -> void:
	var screens := [Vector2(720, 1280), Vector2(720, 1600), Vector2(720, 1080), Vector2(1600, 1000), Vector2(2222, 1000), Vector2(2560, 1000)]
	for n in [12, 16, 26, 32]:
		var rect := Rect2(0, 0, n * 72.0, n * 36.0 + 53.0)
		var ok_cover := true
		var ok_zoom := true
		for vs in screens:
			var lv := MapCamera.start_level(vs, rect)
			var seen: Vector2 = vs / lv
			# no frame of empty sea: the map covers the screen in both directions at the start
			# (only an extreme 2.56:1 screen with the smallest map stops at the closest zoom)
			if lv < MapCamera.MAX_ZOOM and (seen.x > rect.size.x + 0.5 or seen.y > rect.size.y + 0.5):
				ok_cover = false
			# zooming out still reaches the whole map, and not further than a little past it
			var lo := MapCamera.lowest_level(vs, rect)
			if lo > lv or vs.x / lo < rect.size.x * 0.99 and vs.y / lo < rect.size.y * 0.99:
				ok_zoom = false
		check(ok_cover, "camera: a %dx%d map fills portrait and landscape screens at the start" % [n, n])
		check(ok_zoom, "camera: a %dx%d map can be zoomed out to the whole map, not to a speck" % [n, n])
	var narrow := MapCamera.start_level(Vector2(720, 1600), Rect2(0, 0, 32 * 72.0, 32 * 36.0 + 53.0))
	check(is_equal_approx(narrow, 1.7), "camera: on a big map a narrow phone keeps the usual close start (%.2f)" % narrow)
	check(MapCamera.start_level(Vector2(2560, 1000), Rect2(0, 0, 12 * 72.0, 12 * 36.0 + 53.0)) <= MapCamera.MAX_ZOOM, "camera: the start never passes the closest zoom")


## Ship cargo (TypeScript twin: scripts/rules-test.ts "ship cargo"): a soldier is on the ship it was
## ordered onto and only there, passengers stand where their ship stands, unloading names the right ship
func _ships() -> void:
	var s := _two_player_game()
	var p: Dictionary = s.players[0]
	s.units.clear()
	var cx := 6
	var cy := 6
	for t in s.tiles:
		if absi(int(t.x) - cx) > 3 or absi(int(t.y) - cy) > 3:
			continue
		t.erase("cityId")
		t.erase("building")
		t.erase("owner")
		t.erase("road")
		t.terrain = "field" if int(t.x) <= cx else "water"
	var ship_a := Turn.spawn_unit(s, p, "ship", cx + 1, cy - 1)
	var ship_b := Turn.spawn_unit(s, p, "ship", cx + 1, cy + 1)
	var s1 := Turn.spawn_unit(s, p, "warrior", cx, cy)
	var s2 := Turn.spawn_unit(s, p, "warrior", cx, cy - 1)
	for u in [ship_a, ship_b, s1, s2]:
		u.fresh = false
	var orders := {p.id: [
		{"kind": "embark", "unitId": s1.id, "shipId": ship_b.id},
		{"kind": "embark", "unitId": s2.id, "shipId": ship_a.id},
		{"kind": "move", "unitId": ship_a.id, "x": cx + 3, "y": cy - 1},
	]}
	var g1 := Turn.resolve_round(s, orders)
	var w := _where(g1)
	check(w.get(s1.id, []) == [ship_b.id], "cargo: the soldier is on the ship it was ordered onto, only there (%s)" % [w.get(s1.id, [])])
	check(w.get(s2.id, []) == [ship_a.id], "cargo: the second soldier is on its own ship, only there")
	check(int(g1.units[ship_a.id].x) == cx + 3 and int(g1.units[ship_b.id].x) == cx + 1, "cargo: one ship sails, the other stays")
	var same_place := true
	for id in g1.units:
		var sh: Dictionary = g1.units[id]
		for c in sh.get("cargo", []):
			if c.x != sh.x or c.y != sh.y or c.owner != sh.owner:
				same_place = false
	check(same_place, "cargo: passengers stand where their ship stands and share its owner")
	var g2 := Turn.resolve_round(g1, {p.id: [{"kind": "disembark", "shipId": ship_b.id, "unitId": s1.id, "x": cx, "y": cy + 1}]})
	check(g2.units.has(s1.id) and not g2.units[ship_b.id].has("cargo") and g2.units[ship_a.id].cargo.size() == 1, "cargo: disembarking from one ship leaves the other ship's passenger aboard")
	var g3 := Turn.resolve_round(g1, {p.id: [{"kind": "disembark", "shipId": ship_b.id, "unitId": s2.id, "x": cx, "y": cy + 1}]})
	check(not g3.units.has(s2.id) and g3.units[ship_a.id].cargo[0].id == s2.id and g3.units[ship_b.id].cargo[0].id == s1.id, "cargo: a soldier cannot be unloaded from a ship it is not on")
	check(JSON.stringify(Turn.resolve_round(s, orders).units) == JSON.stringify(g1.units), "cargo: embarking is deterministic")


## Team mode (TypeScript twin: scripts/rules-test.ts "team mode"): a teammate's peace is that pair's own
func _team_peace() -> void:
	var s := MapGen.new_game({"seed": 11, "size": 18, "mapType": "drylands", "teamMode": true, "players": [
		{"civId": "ottoman", "isAI": false, "team": 0}, {"civId": "rome", "isAI": false, "team": 0},
		{"civId": "china", "isAI": false, "team": 1}, {"civId": "japan", "isAI": false, "team": 1}]})
	var ids := []
	for p in s.players:
		ids.append(String(p.id))
	for p in s.players:
		p.resources = {"food": 50, "wood": 50, "stone": 50, "gold": 50}
		p.techs.append("embassy")
		p.met = ids.filter(func(i): return i != p.id)
	var a: String = ids[0]
	var b: String = ids[1]
	var c: String = ids[2]
	var d: String = ids[3]
	check(Diplomacy.relation(s, a, b) == "alliance" and Diplomacy.relation(s, a, c) == "war", "team mode: teammates allied, rival teams at war")
	var g := Turn.resolve_round(s, {b: [{"kind": "offer", "to": c, "give": {}, "want": {}, "treaty": "peace"}]})
	var offer_id := ""
	for o in g.diplomacy.offers:
		if o.from == b and o.to == c:
			offer_id = o.id
	g = Turn.resolve_round(g, {c: [{"kind": "respond", "offerId": offer_id, "accept": true}]})
	check(Diplomacy.relation(g, b, c) == "peace", "team mode: the teammate and the rival are at peace")
	check(Diplomacy.relation(g, a, c) == "war", "team mode: my own war with that rival is untouched")
	check(Diplomacy.relation(g, b, d) == "war", "team mode: the rival's teammate is still at war with my teammate")
	check(Diplomacy.relation(g, a, b) == "alliance", "team mode: the team alliance stays")


func _two_player_game() -> Dictionary:
	var s := MapGen.new_game({"seed": 77, "size": 14, "mapType": "drylands", "players": [{"civId": "ottoman", "isAI": false}, {"civId": "rome", "isAI": false}]})
	for p in s.players:
		p.resources = {"food": 50, "wood": 50, "stone": 50, "gold": 50}
	return s


## unit id -> where it is: "map" and/or the ids of the ships carrying it
func _where(s: Dictionary) -> Dictionary:
	var out := {}
	for id in s.units:
		var u: Dictionary = s.units[id]
		out[id] = out.get(id, []) + ["map"]
		for c in u.get("cargo", []):
			out[c.id] = out.get(c.id, []) + [u.id]
	return out


## Every unit price of every state, with and without armour and Ordugah: the same text as
## scripts/price-check.ts (the hash must match), and the price card's steps add up to the price
func _prices() -> void:
	Data.ensure()
	var text := PackedStringArray()  # joined at the end: += on a text of some MB copies it every time (minutes)
	var parts_ok := true
	var doctrine_named := true
	for civ in Data.civ_ids:
		var own = Data.civs[civ].get("uniqueTechs", {}).get("armor")
		var sets := [[], ["armor"], ["camp"], ["armor", "camp"]]
		if own != null:
			sets.append([own])
		for techs in sets:
			var p := {"id": "x", "civId": civ, "techs": techs}
			for t in Data.units.cost:
				var info: Dictionary = Rules.unit_cost_parts(p, t)
				var c: Dictionary = info.cost
				text.append("%s/%s/%s:%d,%d,%d,%d;" % [civ, "+".join(PackedStringArray(techs)), t, int(c.get("food", 0)), int(c.get("wood", 0)), int(c.get("stone", 0)), int(c.get("gold", 0))])
				var sum := {}
				for k in ["food", "wood", "stone", "gold"]:
					sum[k] = int(info.base.get(k, 0))
				for part in info.parts:
					for k in part.delta:
						sum[k] += int(part.delta[k])
					if part.kind == "doctrine" and Data.doctrines.get(civ, {}).is_empty():
						doctrine_named = false
				for k in ["food", "wood", "stone", "gold"]:
					if sum[k] != int(c.get(k, 0)):
						parts_ok = false
	var h := "".join(text).sha256_text().left(16)
	check(h == "743845e117dc0d79", "every unit price of every state equals the TypeScript engine (%s)" % h)
	check(parts_ok, "the price card's steps add up to the real price for every state and soldier")
	check(doctrine_named, "every doctrine surcharge has its doctrine text to show")
	var huns := {"id": "x", "civId": "greatHuns", "techs": []}
	check(Rules.unit_cost(huns, "warrior").food == 3 and Rules.unit_cost_parts(huns, "warrior").parts[0].kind == "doctrine", "Great Huns Piyada: 3 food, the +1 explained as the battle style")


## Soldiers shared by rulers of one age: every ruler in one set, his own flag, the coat of his state
func _soldier_art() -> void:
	Data.ensure()
	var d: Dictionary = JS.load_json("res://shared/soldier-art.json")
	var seen := {}
	var bad := []
	for s in d.sets:
		for rid in d.sets[s]:
			if seen.has(rid) or not Data.roster.has(rid):
				bad.append(rid)
			seen[rid] = s
	check(bad.is_empty(), "soldier sets: every ruler exists and is in one set (%s)" % ", ".join(bad))
	var lost := []
	for rid in d.flags:
		if not ResourceLoader.exists("res://art/king_flags/%s.webp" % d.flags[rid]):
			lost.append(rid)
	for n in d.cloth:
		if not ResourceLoader.exists("res://art/soldiers/%s.webp" % n):
			lost.append(n)
	check(lost.is_empty(), "soldier sets: every flag and picture is there (%s)" % ", ".join(lost))
	var a := SoldierArt.picture("england.i-edvard", "warrior")
	var b := SoldierArt.picture("france.filipp-avqust", "warrior")
	check(a != null and b != null and a.get_image().get_data() != b.get_image().get_data(), "soldier sets: two states of one set look different")
	# a flag keeps the shape of the ruler's own picture: the Afshar pennant is a triangle, not an oblong cloth
	for w in [["afshar.nadir-sah", 0.9, 0.12], ["afshar.adil-sah", 0.9, 0.12], ["mughal.babur", 0.9, 0.12], ["china.yonqle", 0.9, 0.12], ["ottoman.fatih-sultan-mehmed", 0.92, 0.1],
			["maratha.sivaji", 0.93, 0.5], ["mamluk.aybek", 0.9, 0.5], ["vikings.boyuk-knud", 0.93, 0.93]]:
		var fl := SoldierArt.flag_of(w[0])
		check(SoldierArt.is_shaped(fl) and fl.get_pixel(int(fl.get_width() * w[1]), int(fl.get_height() * w[2])).a < 0.1 and fl.get_pixel(int(fl.get_width() * 0.3), int(fl.get_height() * 0.5)).a > 0.9, "soldier flags: %s keeps the shape of his flag" % w[0])
	var pen := SoldierArt.picture("afshar.nadir-sah", "warrior").get_image()
	var c0: Dictionary = d.cloth[SoldierArt.dress_of("afshar.nadir-sah") + "_warrior"]
	var cn := (c0.top as Array).size()
	check(pen.get_pixel(int(c0.x) + cn - 12, int(c0.top[cn - 12]) + 6).a < 0.1 and pen.get_pixel(int(c0.x) + 8, int(c0.top[8]) + 20).a > 0.9, "soldier flags: Nadir's men carry the triangle")
	check(not SoldierArt.is_shaped(SoldierArt.flag_of("gokturk.bilge-xaqan")) and SoldierArt.flag_texture("afshar.nadir-sah") != null, "soldier flags: oblong flags stay oblong, and the map has the pennant too")
	check(SoldierArt.picture("england.i-edvard", "ship") != null and SoldierArt.picture("rome.neron", "bigShip") != null and SoldierArt.picture("rome.neron", "boat") != null, "soldier sets: a set sails the ships of its fleet")
	check(SoldierArt.picture("babylon.hammurapi", "catapult") != null and SoldierArt.royal_picture("royal_rome_sezar") != null and SoldierArt.royal_picture("royal_rome_kaliqula") != null, "soldier sets: the ancient stone-throwers and the rulers' own soldiers are painted")
	var newest := []  # the kings of Chaldiran and Manzikert: seven soldiers of their own and the 11th
	for rid in ["ottoman.yavuz-sultan-selim", "safavid.sah-ismayil", "seljuk.alp-arslan", "byzantium.iv-roman-diogen", "greatHuns.mete-xan", "china.liu-banq",
			"europeanHuns.attila", "europeanHuns.bleda", "europeanHuns.karaton", "greatHuns.teoman", "greatHuns.cici", "ottoman.fatih-sultan-mehmed", "ottoman.iv-murad", "ottoman.genc-osman", "ottoman.osman-qazi", "ottoman.yildirim-beyazid",
			"france.lui-filipp", "france.xlodviq", "france.hugo-kapet", "france.xi-ludovik", "egypt.i-ptolemey", "poland.iii-yan-sobieski", "poland.stefan-batory", "poland.iv-vladislav-vaza",
			"assyria.i-tukulti-ninurta", "assyria.ii-assur-ubalit", "hittite.i-suppiluliuma", "hittite.iii-hattusili", "hittite.i-labarna", "hittite.telipinu"]:
		for t in ["warrior", "spearman", "archer", "rider", "horseArcher", "catapult", "militia"]:
			if SoldierArt.picture(rid, t) == null:
				newest.append(rid + " " + t)
		if SoldierArt.royal_picture(String(Data.roster[rid].unitType)) == null:
			newest.append(rid)
		if load("res://scripts/unit2d.gd").soldier_art(rid.get_slice(".", 0), "bigShip", 3, rid) == null:
			newest.append(rid + " bigShip")
	check(newest.is_empty(), "soldier sets: the kings painted in the newest style have their own men, and ships (%s)" % ", ".join(newest))
	var bad_kind := []
	for t in d.royal:
		var kind := String(d.royal[t])
		var who := SoldierArt.ruler_of_royal(t)
		if who == "" or not (d.cloth.has(kind) or Data.units.base.has(kind)):
			bad_kind.append(t)
	check(bad_kind.is_empty(), "soldier sets: every shared painting of a ruler's own soldier is there (%s)" % ", ".join(bad_kind))
	I18n.lang = "az"
	check(I18n.unit_name("catapult", "aztec", "aztec.i-montesuma") == "Mancanaq" and I18n.unit_name("catapult", "rome", "rome.neron") == "Ballista" and I18n.unit_name("catapult", "france", "france.napoleon") == "Top" and I18n.unit_name("catapult", "france", "france.filipp-avqust") == "Mancanaq" and I18n.unit_name("archer", "france", "france.napoleon") == "Tüfəngçi" and I18n.unit_name("archer", "france", "france.filipp-avqust") == "Oxçu", "soldier names: the word fits the man in the picture")
	check(I18n.unit_name("royal_russia_ryurik", "russia") == "Varyaq Oxçusu", "soldier names: no Strelets for Ryurik")
	var unit2d = load("res://scripts/unit2d.gd")
	var bare := []  # no ruler falls back to the flat little figures: his own set, a borrowed one, or the nearest arm
	for rid in Data.roster:
		var civ := String(Data.roster[rid].civId)
		if not Data.civs.has(civ):
			continue
		var men: Array = ["warrior", "spearman", "archer", "rider", "horseArcher", "catapult", "militia", "boat", "ship", "bigShip", String(Data.roster[rid].get("unitType", "warrior"))]
		for t in men + Array(Data.civ(civ).get("army", [])):
			if unit2d.soldier_art(civ, String(t), 3, rid) == null:
				bare.append("%s %s" % [rid, t])
		SoldierArt.forget()
	check(bare.is_empty(), "soldier sets: every soldier of every ruler is painted (%d missing: %s)" % [bare.size(), ", ".join(bare.slice(0, 12))])
	for k in d.kinds:
		if not d.cloth.has(d.kinds[k]):
			bad_kind.append(k)
	check(bad_kind.is_empty(), "soldier sets: every borrowed painting is there (%s)" % ", ".join(bad_kind))
	# loaded here, not named: a -s script compiles before the autoloads (App) exist
	var view = load("res://scripts/ui/army_view.gd")
	var notes: Dictionary = JS.load_json("res://shared/soldier-notes.json")
	var wrong := []
	for kind in ["absent", "name"]:
		for rid in notes[kind]:
			for ut in notes[kind][rid]:
				var civ := String(rid).get_slice(".", 0)
				if not Data.roster.has(rid) or not Data.units.base.has(ut) or Data.civ(civ).get("added", []).has(ut) or view.side_note(civ, ut, rid) == "":
					wrong.append("%s %s" % [rid, ut])
	check(wrong.is_empty(), "soldier notes: every note is for a real ruler and soldier, and shows on the card (%s)" % ", ".join(wrong))
	check(view.side_note("ottoman", "catapult", "ottoman.osman-qazi") != "" and view.side_note("ottoman", "catapult", "ottoman.fatih-sultan-mehmed") == "" and view.side_note("egypt", "catapult", "egypt.vii-kleopatra") == "", "soldier notes: Osman Qazi had no cannon, Fatih and Kleopatra keep theirs without a note")
