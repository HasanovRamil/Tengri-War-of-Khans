extends Node
## Every menu screen in the yurt look, on a phone and in a PC window, signed out and signed in (no
## server: the lists stay empty), with screenshots and a check that each screen opens without errors:
##   xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/yurt_shots.tscn
## YURT_ONLY=account,profile limits it to some screens. Exit 1 on a script error.
var OUT := _tmp_dir("godot_yurt")
const SIZES := [["phone", Vector2i(720, 1280)], ["tall", Vector2i(720, 1560)], ["pc", Vector2i(1280, 720)], ["pc43", Vector2i(1024, 768)], ["pc1610", Vector2i(1280, 800)]]
var errors: Array = []
var ctx := ""


class Catch extends Logger:
	var owner_node
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, _error_type: int, script_backtrace: Array[ScriptBacktrace]) -> void:
		var where := "%s:%d %s" % [file, line, function]
		if script_backtrace.size() > 0:
			where = script_backtrace[0].format(0, 4).strip_edges().replace("\n", " | ")
		owner_node.call_deferred("_note", "%s %s @ %s" % [code, rationale, where])
	func _log_message(_message: String, _error: bool) -> void:
		pass


func _note(s: String) -> void:
	if "PNG" in s or "Can't save" in s or "Couldn't connect" in s or "HTTPRequest" in s:
		return
	errors.append("%s :: %s" % [ctx, s])


func _ready() -> void:
	var c := Catch.new()
	c.owner_node = self
	OS.add_logger(c)
	DirAccess.make_dir_recursive_absolute(OUT)
	Net.server = "http://127.0.0.1:9"
	App.set_lang(OS.get_environment("YURT_LANG") if OS.get_environment("YURT_LANG") != "" else "az")
	App.seen_once("first_ai_game")
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await _frames(2)
	_run()


func _screens() -> Array:
	return [
		["home", false, func(): pass, null],
		["home_account", true, func(): Store.wallet = {"qut": 1250, "level": 44, "daily": {"next": 3, "claimedToday": false, "rewards": [10, 15, 20, 25, 35, 50, 100]}}, func(s): s._build()],
		["account", false, func(): AccountScreen.return_to_scene = "home", null],
		["account_signup", false, func(): AccountScreen.start_mode = "signup", null],
		["account_code", false, func(): AccountScreen.start_mode = "signupCode"; AccountScreen.start_email = "ad@gmail.com", null],
		["academy", false, func(): pass, null],
		["setup", false, func(): Setup.mode = "ai", null],
		["setup_states", false, func(): Setup.mode = "ai", func(s): s.step = 1; s._build()],
		["setup_rarity", true, func(): Setup.mode = "ai"; Store.owned = ["ottoman.fatih-sultan-mehmed", "ottoman.osman-qazi", "ottoman.i-ehmed", "seljuk.alp-arslan", "seljuk.togrul-bey", "seljuk.i-qilinc-arslan"], func(s): s.step = 1; s.civ_filter = ""; s._build()],
		["setup_dropdown", false, func(): Setup.mode = "ai", func(s): s.step = 1; s._build(); (s.find_child("CivFilter", true, false) as OptionButton).show_popup()],
		["store", false, func(): StoreScreen.return_to_scene = "home", null],
		["rulers", false, func(): pass, null],
		["achievements", false, func(): AchievementsScreen.return_to_scene = "home", null],
		["settings", false, func(): pass, null],
		["online", true, func(): pass, null],
		["profile", true, func(): Profile.return_to_scene = "home"; Store.wallet = {"qut": 1250, "level": 7, "xpIn": 420, "xpNeed": 700}, func(s): s.me = {"name": "Ramil", "email": "ramil@example.com", "stats": {"played": 24, "won": 15, "playing": 2, "friends": 6}}; s._build()],
		["friends", true, func(): Friends.invite_game = "", null],
		["lobby", true, func(): pass, null],
		["mail", true, func(): pass, func(s): s.error = ""; s.data = _mail(); s.open_id = "m1"; s._build()],
		["mail_list", true, func(): pass, func(s): s.error = ""; s.data = _mail(); s.open_id = ""; s._build()],
		["complaints", true, func(): load("res://scripts/complaints.gd").return_to = "mail", func(s): s.error = ""; s.loaded = true; s.list = _complaints(); s.category = "payment"; s.draft = "Qut paketi aldım, balansa gəlmədi."; s._build()],
		["complaints_empty", true, func(): pass, func(s): s.error = ""; s.loaded = true; s.list = []; s._build()],
		["friends_list", true, func(): Friends.invite_game = "", func(s): s.error = ""; s.data = _friends(); s._build()],
		["friends_requests", true, func(): Friends.invite_game = "", func(s): s.error = ""; s.data = _friends(); s.tab = "requests"; s._build()],
		["lobby_room", false, func(): Lobby.code_hidden = false, func(s): s.g = _room(); s._build()],
		["collection", true, func(): CollectionScreen.detail_id = ""; Store.owned = ["seljuk.alp-arslan", "europeanHuns.attila", "ottoman.osman-qazi", "gokturk.bilge-qaghan"], null],
		["ruler_detail", true, func(): CollectionScreen.detail_id = "europeanHuns.attila", null],
		["ruler_detail_locked", true, func(): CollectionScreen.detail_id = "ottoman.fatih-sultan-mehmed", null],
		["crate_open", true, func(): StoreScreen.tab = "chests", func(s): s._show_drops("", [{"rulerId": "europeanHuns.attila", "civId": "europeanHuns", "rarity": "legendary"}], "legendary")],
		["crate_reveal", true, func(): StoreScreen.tab = "chests", func(s): s._reveal("", [{"rulerId": "europeanHuns.attila", "civId": "europeanHuns", "rarity": "legendary", "duplicate": true, "qut": 3000}], "legendary")],
		["streak", true, func(): Store.wallet = {"qut": 1250, "streak": {"count": 11, "claimedToday": false, "missed": 0, "restorable": false, "restoreCost": 0, "next": 12}}, null],
		["streak_two_months", true, func(): Store.wallet = {"qut": 1250, "streak": {"count": 57, "claimedToday": false, "missed": 0, "restorable": false, "restoreCost": 0, "next": 58}}, null],
		["streak_broken", true, func(): Store.wallet = {"qut": 1250, "streak": {"count": 11, "claimedToday": false, "missed": 1, "restorable": true, "restoreCost": 72, "next": 1}}, null],
		["leaderboard", true, func(): pass, func(s): s.data = _board(); s._build()],
		["ledger", true, func(): Store.wallet = {"qut": 1250}, func(s): s.loaded = true; s.error = ""; s.rows = _ledger(); s._build()],
		["lobby_hidden", false, func(): Lobby.code_hidden = true, func(s): s.g = _room(); s._build()],
	]


func _board() -> Dictionary:
	var names := ["Batur_Xan", "Alp_Tigin", "Kül_Təkin", "Altan_Xan", "Toxamış", "Elbəy", "Turan_Bəy", "Qara_Xan"]
	var rows := []
	for i in names.size():
		rows.append({"rank": i + 1, "name": names[i], "pts": 382 - i * 22, "wins": 100 - i * 8, "games": 120 - i * 6})
	rows.append({"rank": 142, "name": "Ramil", "pts": 48, "wins": 10, "games": 18, "me": true})
	return {"week": 1, "rows": rows, "me": 142, "rewards": Store.data.qut.leaderboard.rewards, "participation": Store.data.qut.leaderboard.participation}


func _ledger() -> Array:
	var now := Time.get_unix_time_from_system() * 1000.0
	var h := 3600000.0
	return [
		{"id": 9, "at": now - 0.5 * h, "kind": "video", "delta": 10},
		{"id": 8, "at": now - 2.0 * h, "kind": "online", "delta": 10},
		{"id": 7, "at": now - 4.0 * h, "kind": "wallet:daily", "delta": 60},
		{"id": 6, "at": now - 26.0 * h, "kind": "wallet:crate", "delta": -500},
		{"id": 5, "at": now - 28.0 * h, "kind": "wallet:weekly", "delta": -1000},
		{"id": 4, "at": now - 52.0 * h, "kind": "play", "delta": 1200},
		{"id": 3, "at": now - 56.0 * h, "kind": "wallet:restore", "delta": -74},
		{"id": 2, "at": now - 80.0 * h, "kind": "mail", "delta": 100},
	]


func _run() -> void:
	var only := OS.get_environment("YURT_ONLY").split(",", false)
	var sizes := OS.get_environment("YURT_SIZES").split(",", false)
	for sz in SIZES:
		if sizes.size() and not sizes.has(sz[0]):
			continue
		get_window().size = sz[1]
		for s in _screens():
			if only.size() and not only.has(s[0]):
				continue
			ctx = "%s/%s" % [sz[0], s[0]]
			if s[1]:
				Net.token = "test"
				Net.user_name = "Ramil"
			else:
				Net.token = ""
				Net.user_name = ""
			s[2].call()
			var scene: String = s[0].split("_")[0]
			scene = {"ruler": "collection", "crate": "store"}.get(scene, scene)
			if scene == "settings":
				get_tree().change_scene_to_file("res://scenes/home.tscn")
				await _frames(8)
				UiKit.open_settings(get_tree().current_scene, func(): pass)
			else:
				get_tree().change_scene_to_file("res://scenes/%s.tscn" % scene)
			await _frames(10)
			if s[3] != null:
				s[3].call(get_tree().current_scene)
				await _frames(6)
			var cur := get_tree().current_scene
			if cur != null and cur.has_method("_build") and cur.get("loading") == true:
				cur.set("loading", false)
				cur._build()
				await _frames(4)
			await _shot("%s_%s" % [sz[0], s[0]])
	print("===== %d errors =====" % errors.size())
	var seen := {}
	for e in errors:
		if not seen.has(e):
			seen[e] = true
			print("ERR ", e)
	get_tree().quit(1 if errors.size() else 0)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
	print("shot ", name)


static func _tmp_dir(name: String) -> String:
	var root := OS.get_environment("TEMP") if OS.get_name() == "Windows" else "/tmp"
	return root.replace("\\", "/").path_join(name) + "/"


## A waiting room as the server sends it (no server in this test)
static func _room() -> Dictionary:
	return {"code": "K7X29Q", "status": "lobby", "settings": {"sizeId": "medium", "turnSeconds": 180, "aiCount": 1, "maxHumans": 4, "visibility": "private", "mapType": "pangea", "winMode": "score", "scoreLimit": 5000, "difficulty": "normal"},
		"seats": [{"name": "Ramil", "civId": "ottoman", "ruler": 0, "isYou": true, "host": true, "ready": true}, {"name": "Orxan", "civId": "safavid", "ruler": 1, "isYou": false, "ready": true, "friend": "yes"}, {"name": "Tural", "civId": "gokturk", "ruler": 2, "isYou": false, "ready": false}],
		"closesIn": 3000000,
		"talk": [{"name": "Orxan", "kind": "p", "i": 0, "isYou": false}, {"name": "Tural", "kind": "p", "i": 3, "isYou": false}, {"name": "Ramil", "kind": "e", "i": 1, "isYou": true}]}


## The mailbox as the server sends it
static func _mail() -> Dictionary:
	var now := Time.get_unix_time_from_system() * 1000.0
	return {"unread": 2, "rewards": 1, "mail": [
		{"id": "m1", "kind": "reward", "title": "Server xətası üçün bağışla", "body": "Dünənki gecikməyə görə hər kəsə kiçik hədiyyə.", "qut": 150, "at": now - 3600000.0, "read": false},
		{"id": "m2", "kind": "system", "title": "Yeniləmə: yeni görünüş", "body": "Oyunun bütün ekranları yeniləndi.", "at": now - 90000000.0, "read": false},
		{"id": "m3", "kind": "system", "key": "Xoş gəldin, {name}!", "bodyKey": "Tengri yurduna xoş gəldin. Akademiyada oyunu addım-addım öyrən, sonra dostlarınla onlayn döyüşə çıx. Mükafatlar və xəbərlər bura gələcək.", "params": {"name": "Ramil"}, "at": now - 400000000.0, "read": true}]}


## My complaints as the server sends them (server/complaints.ts playerView)
static func _complaints() -> Array:
	var now := Time.get_unix_time_from_system() * 1000.0
	return [
		{"id": "c2", "at": now - 1800000.0, "category": "bug", "text": "Xəritə bəzən qara görünür, oyunu yenidən açanda düzəlir.", "status": "open", "replies": []},
		{"id": "c1", "at": now - 90000000.0, "category": "payment", "text": "Qut paketi aldım, amma balansa gəlmədi.", "status": "answered", "replies": [{"at": now - 80000000.0, "text": "Yoxladıq, Qut balansına əlavə olundu. Diqqətin üçün təşəkkür!", "qut": 150}]}]


## The friends list as the server sends it
static func _friends() -> Dictionary:
	var now := Time.get_unix_time_from_system() * 1000.0
	return {"friends": [{"id": "u1", "name": "Orxan", "online": true}, {"id": "u2", "name": "Tural", "online": false, "lastSeen": now - 7200000.0}, {"id": "u3", "name": "Aysel", "online": false, "lastSeen": null}],
		"incoming": [{"id": "u4", "name": "Babək"}], "outgoing": [{"id": "u5", "name": "Elxan"}],
		"invites": [{"from": "Orxan", "fromId": "u1", "code": "K7X29Q", "seats": 2, "maxHumans": 4, "gameId": "g1"}]}
