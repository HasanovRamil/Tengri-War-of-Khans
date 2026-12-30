extends Node
## The store drawn like Ramil's four pictures: every tab at the pictures' own size, a phone, a tall phone and
## a PC window; signed in with Qut and signed out. Checks that each tab's buttons are there, on the screen,
## and do what they say (the chest asks first, a missing Qut goes to the Qut tab, the rulers list opens).
## No server: the wallet is the test's.
## xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/magaza_shots.tscn
var OUT := _tmp_dir("godot_magaza")
const SIZES := [["ref", Vector2i(756, 1344)], ["phone", Vector2i(390, 844)], ["tall", Vector2i(720, 1600)], ["pc", Vector2i(1280, 800)]]
var fails := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	Net.server = "http://127.0.0.1:9"
	App.set_lang("az")
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await _frames(2)
	_run()


func _wallet(qut: int) -> Dictionary:
	var q: Dictionary = Store.data.qut
	var days: Array = q.streak.days
	var upcoming := []
	for i in 7:
		upcoming.append((days[4 + i] as Dictionary).merged({"day": 5 + i}))
	# the week's chest: a few rulers of each rarity from the roster
	var pool := []
	var want := {"standard": 20, "rare": 7, "epic": 2, "legendary": 1}
	for id in Data.roster:
		var r: Dictionary = Data.roster[id]
		if r.has("unitType") and Data.civs.has(String(r.civId)) and int(want[r.rarity]) > 0:
			want[r.rarity] = int(want[r.rarity]) - 1
			pool.append(id)
	return {
		"qut": qut, "level": 7, "xpIn": 420, "xpNeed": 700, "levelReward": 50, "levelPending": 1,
		"streak": {"count": 4, "claimedToday": false, "missed": 0, "restorable": false, "restoreCost": 0, "next": 5, "upcoming": upcoming},
		"starter": {"available": true, "chest": "standard"},
		"video": {"n": 3, "perDay": 10, "qut": 10},
		"online": {"n": 2, "perDay": 5, "win": 10, "loss": 5},
		"leaderboard": {"week": 1, "pts": 7, "games": 3},
		"missions": [{"id": "play1", "text": "1 oyun bitir", "target": 1, "qut": 25, "progress": 1, "claimed": false},
			{"id": "kills10", "text": "10 düşmən əsgəri məhv et", "target": 10, "qut": 25, "progress": 4, "claimed": false}],
		"weekly": {"cost": 1000, "pool": pool, "opened": [pool[0], pool[pool.size() - 1]], "left": pool.slice(1, pool.size() - 1), "epicChance": 0.04, "odds": {"standard": 0.78, "rare": 0.18, "epic": 0.026, "legendary": 0.0065}},
		"rotation": {"ends": (Time.get_unix_time_from_system() + 5.5 * 86400.0) * 1000.0, "discount": 0, "rulers": [
			{"id": "ottoman.fatih-sultan-mehmed", "price": 14000}, {"id": "europeanHuns.attila", "price": 14000}, {"id": "seljuk.alp-arslan", "price": 14000}]},
		"chests": {"blocker": "", "minAge": 18, "list": q.chests, "duplicateQut": Store.data.shop.duplicateQut},
		"owned": ["seljuk:3", "seljuk.alp-arslan"],
	}


func _run() -> void:
	Net.token = "test"
	Net.user_name = "Ramil"
	Store.premium = false
	Store.owned = ["seljuk:3", "seljuk.alp-arslan"]
	Store.free_level1 = false
	for sz in SIZES:
		get_window().size = sz[1]
		await _frames(4)
		for t in ["chests", "weekly", "kings", "qut", "free"]:
			StoreScreen.tab = t
			Store.wallet = _wallet(1250)
			App.go("store")
			await _frames(12)
			var st = get_tree().current_scene
			_check(st is StoreScreen, "%s %s: the store opens" % [sz[0], t])
			if not st is StoreScreen:
				continue
			st._rotation = Store.wallet.rotation
			st._build()
			await _frames(6)
			_check(st.find_child("Page_" + t, true, false) != null, "%s %s: the tab's page is there" % [sz[0], t])
			for id in ["Back", "QutPill", "Tab_chests", "Tab_qut", "Tab_kings", "Tab_free", "Store", "Collection", "Leaderboard", "Academy"]:
				_on_screen(st, id, "%s %s" % [sz[0], t])
			match t:
				"chests":
					for id in ["Open_standard", "Open_rare", "Open_epic", "Open_legendary", "Odds_standard", "Odds_epic", "Odds_legendary", "StarterRow", "ChestNote", "SeeWeekly"]:
						_present(st, id, "%s chests" % sz[0])
				"weekly":
					for id in ["OpenWeekly", "WeeklyOdds", "WeeklyLeft", "WeeklyRulers"]:
						_present(st, id, "%s weekly" % sz[0])
				"qut":
					for p in Store.data.qut.packs:
						_present(st, "Buy_" + String(p.id), "%s qut" % sz[0])
				"kings":
					for c in ["ottoman.fatih-sultan-mehmed", "europeanHuns.attila", "seljuk.alp-arslan"]:
						_present(st, "BuyKing_" + c.replace(".", "_"), "%s kings" % sz[0])
					for id in ["Filter_all", "Filter_missing", "Mode_collections", "NextPage"]:
						_present(st, id, "%s kings" % sz[0])
				"free":
					for id in ["DailyRow", "LevelRow", "Mission_play1", "OnlineRow", "LeaderboardRow", "LedgerRow", "StarterFree", "PromoRow", "PromoEdit", "PromoGo"]:
						_present(st, id, "%s free" % sz[0])
					# video ads only in the phone apps: no "Video izlə" on PC, the browser or itch.io
					var video := st.find_child("VideoRow", true, false) != null
					if video != Layout.has_ads():
						fails += 1
						push_error("VideoRow shown=%s but has_ads=%s (%s free)" % [video, Layout.has_ads(), sz[0]])
			await _shot("%s_%s" % [sz[0], t])
			# the lower part of the page, a screen at a time
			# (the page may be laid out again meanwhile: find the scroll each time)
			if sz[0] == "ref":
				for k in [1, 2, 3]:
					var sc := st.find_child("PageScroll", true, false) as ScrollContainer if is_instance_valid(st) else null
					if sc == null:
						break
					sc.scroll_vertical = int(sc.size.y * 0.9 * k)
					await _frames(3)
					await _shot("%s_%s_%d" % [sz[0], t, k])

	# a big Qut is short on the pill (10k, 12.3k, 1.2m), a small one whole; never rounded up
	for c in [[0, "0"], [950, "950"], [9999, "9,999"], [10000, "10k"], [12345, "12.3k"], [12399, "12.3k"], [99999, "99.9k"],
			[100000, "100k"], [123456, "123k"], [999999, "999k"], [1000000, "1m"], [1250000, "1.2m"], [12345678, "12.3m"],
			[100000000, "100m"], [1000000000, "1b"], [-12345, "-12.3k"]]:
		_check(Yurt.short_num(int(c[0])) == String(c[1]), "short_num(%d) is %s (got %s)" % [c[0], c[1], Yurt.short_num(int(c[0]))])
	for sz in [["phone", Vector2i(390, 844)], ["pc", Vector2i(1280, 800)]]:
		get_window().size = sz[1]
		await _frames(4)
		for q in [[9999, "9,999"], [12500, "12.5k"], [1250000, "1.2m"]]:
			Store.wallet = _wallet(int(q[0]))
			for scene in ["store", "home"]:
				StoreScreen.tab = "chests"
				App.go(scene)
				await _frames(12)
				var cs = get_tree().current_scene
				var bal := cs.find_child("Balance", true, false) as Label if cs != null else null
				_check(bal != null and bal.text == String(q[1]), "%s %s: the pill says %s (got %s)" % [sz[0], scene, q[1], bal.text if bal != null else "none"])
				_on_screen(cs, "QutPill", "%s %s big Qut" % [sz[0], scene])
				await _shot("big_qut_%s_%s_%d" % [sz[0], scene, int(q[0])])

	# the red carpet opens the week's chest
	StoreScreen.tab = "chests"
	App.go("store")
	await _frames(12)
	(get_tree().current_scene.find_child("SeeWeekly", true, false) as BaseButton).pressed.emit()
	await _frames(4)
	_check(StoreScreen.tab == "weekly" and get_tree().current_scene.find_child("OpenWeekly", true, false) != null, "Bax opens the week's chest")

	# the chest asks before it spends Qut
	get_window().size = Vector2i(756, 1344)
	await _frames(4)
	StoreScreen.tab = "chests"
	Store.wallet = _wallet(5000)
	App.go("store")
	await _frames(12)
	var s = get_tree().current_scene
	s._close_modal()
	await _frames(2)
	(s.find_child("Open_rare", true, false) as BaseButton).pressed.emit()
	await _frames(4)
	_check(s.find_child("Modal", true, false) != null and s.find_child("Confirm", true, false) != null, "the chest asks before it spends Qut")
	await _shot("ref_chest_confirm")
	(s.find_child("Cancel", true, false) as BaseButton).pressed.emit()
	await _frames(4)
	_check(s._modal == null, "Ləğv et closes the question")
	# what came out
	s._show_drops("Sandıq açıldı!", [{"rulerId": "ottoman.osman-qazi", "civId": "ottoman", "rarity": "standard"}, {"rulerId": "goldenHorde.batu-xan", "civId": "goldenHorde", "rarity": "epic", "duplicate": true, "qut": 1500}])
	await _frames(4)
	await _shot("ref_chest_result")
	s._close_modal()
	await _frames(4)
	# not enough Qut: the Qut tab
	Store.wallet = _wallet(100)
	s._build()
	await _frames(4)
	(s.find_child("Open_epic", true, false) as BaseButton).pressed.emit()
	await _frames(6)
	_check(StoreScreen.tab == "qut", "not enough Qut: the Qut tab opens")
	# a chest closed by the server (country / age)
	StoreScreen.tab = "chests"
	var w := _wallet(5000)
	w.chests.blocker = "Sandıqlar sənin ölkəndə bağlıdır"
	Store.wallet = w
	s._build()
	await _frames(4)
	var note := s.find_child("ChestNote", true, false) as Label
	_check(note != null and note.text.contains("bağlıdır"), "a closed chest says why")
	await _shot("ref_chest_closed")
	# a ruler of the roster: its sheet, then the Epic filter and the next page
	StoreScreen.tab = "kings"
	StoreScreen.kings_mode = "rulers"
	Store.wallet = _wallet(5000)
	s._build()
	await _frames(4)
	s._ruler_sheet("ottoman.fatih-sultan-mehmed")
	await _frames(4)
	_check(s.find_child("BuyRuler", true, false) != null, "an Epic ruler can be bought from its sheet")
	await _shot("ref_ruler_sheet")
	s._close_modal()
	await _frames(2)
	s._ruler_sheet("ottoman.orxan-qazi")
	await _frames(4)
	_check(s.find_child("BuyRuler", true, false) == null, "a Standard or Rare ruler only comes from chests")
	await _shot("ref_ruler_sheet_chest_only")
	s._close_modal()
	await _frames(2)
	(s.find_child("Filter_missing", true, false) as BaseButton).pressed.emit()
	await _frames(4)
	_check(StoreScreen.roster_filter == "missing", "the filter: the ones not owned")
	_check(s.find_child("King_seljuk_alp-arslan", true, false) == null, "an owned ruler is not in the missing filter")
	await _shot("ref_kings_missing")
	(s.find_child("NextPage", true, false) as BaseButton).pressed.emit()
	await _frames(4)
	_check(StoreScreen.roster_page == 1, "the next page")
	StoreScreen.roster_filter = "all"
	StoreScreen.roster_page = 0
	# collections
	StoreScreen.kings_mode = "collections"
	s._collections = [{"civId": "ottoman", "total": 14, "owned": 1, "missing": [], "buyable": ["ottoman.osman-qazi"], "cost": 500}, {"civId": "seljuk", "total": 6, "owned": 6, "missing": [], "buyable": [], "cost": 0}]
	s._build()
	await _frames(4)
	_check(s.find_child("Collection_ottoman", true, false) != null, "a collection row")
	await _shot("ref_collections")
	StoreScreen.kings_mode = "rulers"
	# a broken chain: restore or start again
	StoreScreen.tab = "free"
	var wb := _wallet(5000)
	wb.streak.missed = 1
	wb.streak.restorable = true
	wb.streak.restoreCost = 58
	Store.wallet = wb
	s._build()
	await _frames(4)
	_check(s.find_child("RestoreStreak", true, false) != null and s.find_child("RestartStreak", true, false) != null, "a broken chain offers restore and restart")
	await _shot("ref_free_broken")
	# rulers are sold for Qut only: no way from here to the old list with real prices
	StoreScreen.tab = "kings"
	s._build()
	await _frames(4)
	_check(s.find_child("ToRulers", true, false) == null, "no ruler is sold for real money")

	# signed out: the pill asks to sign in, the tabs still show
	Net.token = ""
	Store.wallet = {}
	for t in ["chests", "free"]:
		StoreScreen.tab = t
		App.go("store")
		await _frames(12)
		var g = get_tree().current_scene
		var bal := g.find_child("Balance", true, false) as Label
		_check(bal != null and bal.text == I18n.t("Daxil ol"), "signed out %s: the pill says Daxil ol" % t)
		await _shot("guest_%s" % t)

	print("MAGAZA_SHOTS %s, %d failed" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails else 0)


func _present(st: Node, id: String, where: String) -> void:
	_check(st.find_child(id, true, false) != null, "%s: %s is there" % [where, id])


func _on_screen(st: Control, id: String, where: String) -> void:
	var n := st.find_child(id, true, false) as Control
	if n == null:
		_check(false, "%s: %s is missing" % [where, id])
		return
	var r := n.get_global_rect()
	var vp := st.get_viewport_rect()
	_check(vp.encloses(r.grow(-1.0)) and r.size.x > 4.0, "%s: %s on the screen" % [where, id])


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		push_error("MAGAZA: " + what)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")


static func _tmp_dir(name: String) -> String:
	var root := OS.get_environment("TEMP") if OS.get_name() == "Windows" else "/tmp"
	return root.replace("\\", "/").path_join(name) + "/"
