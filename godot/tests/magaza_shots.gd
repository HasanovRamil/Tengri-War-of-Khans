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
	return {
		"qut": qut, "level": 7, "xpIn": 420, "xpNeed": 700, "levelReward": 50, "levelPending": 1,
		"daily": {"next": 5, "claimedToday": false, "rewards": q.daily, "chest": "small"},
		"video": {"n": 3, "perDay": 10, "qut": 12},
		"missions": [{"id": "play1", "text": "1 oyun bitir", "target": 1, "qut": 25, "progress": 1, "claimed": false},
			{"id": "kills10", "text": "10 düşmən əsgəri məhv et", "target": 10, "qut": 25, "progress": 4, "claimed": false}],
		"rotation": {"ends": (Time.get_unix_time_from_system() + 5.5 * 86400.0) * 1000.0, "price": q.rotation.price, "level": 3, "civs": ["ottoman", "europeanHuns", "seljuk"]},
		"chests": {"blocker": "", "minAge": 18, "list": q.chests},
		"owned": ["seljuk:3"],
	}


func _run() -> void:
	Net.token = "test"
	Net.user_name = "Ramil"
	Store.premium = false
	Store.owned = ["seljuk:3"]
	for sz in SIZES:
		get_window().size = sz[1]
		await _frames(4)
		for t in ["chests", "qut", "kings", "free"]:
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
			_check(st.find_child("Tab_" + t, true, false) != null, "%s %s: the tab's page is there" % [sz[0], t])
			for id in ["Back", "QutPill", "DailyBadge", "Tab_chests", "Tab_qut", "Tab_kings", "Tab_free", "Home", "AllRulers"]:
				_on_screen(st, id, "%s %s" % [sz[0], t])
			match t:
				"chests":
					for id in ["Open_small", "Open_khan", "Open_legend", "OpenChosen", "Odds0", "Odds2"]:
						_present(st, id, "%s chests" % sz[0])
				"qut":
					for p in Store.data.qut.packs:
						_present(st, "Buy_" + String(p.id), "%s qut" % sz[0])
				"kings":
					for c in ["ottoman", "europeanHuns", "seljuk"]:
						_present(st, "BuyKing_" + c, "%s kings" % sz[0])
					_present(st, "ToRulers", "%s kings" % sz[0])
				"free":
					for d in range(1, 8):
						_present(st, "Day%d" % d, "%s free" % sz[0])
					_present(st, "LevelRow", "%s free" % sz[0])
					_present(st, "Mission_play1", "%s free" % sz[0])
			await _shot("%s_%s" % [sz[0], t])

	# the chest asks before it spends Qut
	get_window().size = Vector2i(756, 1344)
	await _frames(4)
	StoreScreen.tab = "chests"
	Store.wallet = _wallet(5000)
	App.go("store")
	await _frames(12)
	var s = get_tree().current_scene
	(s.find_child("Open_khan", true, false) as BaseButton).pressed.emit()
	await _frames(4)
	_check(s.find_child("Modal", true, false) != null and s.find_child("Confirm", true, false) != null, "the chest asks before it spends Qut")
	await _shot("ref_chest_confirm")
	(s.find_child("Cancel", true, false) as BaseButton).pressed.emit()
	await _frames(4)
	_check(s._modal == null, "Ləğv et closes the question")
	# what came out
	s._show_drops("Sandıq açıldı!", [{"civId": "ottoman", "level": 1}, {"civId": "mongols", "level": 2}, {"civId": "persia", "level": 3}], 0)
	await _frames(4)
	await _shot("ref_chest_result")
	s._close_modal()
	await _frames(4)
	# not enough Qut: the Qut tab
	Store.wallet = _wallet(100)
	s._build()
	await _frames(4)
	(s.find_child("Open_legend", true, false) as BaseButton).pressed.emit()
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
	# the rulers list for real money
	StoreScreen.tab = "kings"
	s._build()
	await _frames(4)
	(s.find_child("ToRulers", true, false) as BaseButton).pressed.emit()
	await _frames(12)
	_check(get_tree().current_scene is RulerStore, "Bax opens every ruler for real money")
	get_tree().current_scene._back()
	await _frames(12)
	_check(get_tree().current_scene is StoreScreen, "back from the rulers comes to the store")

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
