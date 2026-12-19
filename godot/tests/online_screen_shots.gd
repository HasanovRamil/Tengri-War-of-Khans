extends Node
## The online screen at phone, tall phone, tablet and PC sizes, in all four languages, with open games
## and my games, empty, and without a bought ruler; checks that every button is there, on the screen,
## and opens its screen. No server: the lists are filled in by the test.
## xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/online_screen_shots.tscn
var OUT := _tmp_dir("godot_online_screen")
const SIZES := [["phone", Vector2i(720, 1280)], ["tall", Vector2i(720, 1600)], ["tablet", Vector2i(900, 1200)], ["pc", Vector2i(1280, 800)]]
var fails := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	# nothing listens here: every call fails at once, the screen keeps what the test gives it
	Net.server = "http://127.0.0.1:9"
	Net.token = "test"
	Net.user_name = "Ramil"
	Store.premium = true
	App.set_lang("az")
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await _frames(2)
	_run()


func _games() -> Array:
	var sizes: Array = Data.game.mapSizes
	var types: Array = Data.game.mapTypes
	var g := func(id: String, status: String, turn: bool, seats: int, maxh: int, si: int, ti: int) -> Dictionary:
		return {"id": id, "code": "12345" + str(si), "status": status, "yourTurn": turn, "round": 7, "host": "Bozqurd",
			"seats": range(seats).map(func(_i): return {}),
			"settings": {"sizeId": sizes[si % sizes.size()].id, "mapType": types[ti % types.size()].id, "maxHumans": maxh}}
	return [g.call("a", "playing", true, 3, 4, 1, 0), g.call("b", "playing", false, 2, 2, 0, 1), g.call("c", "lobby", false, 1, 4, 2, 2), g.call("d", "over", false, 4, 4, 1, 3)]


func _open() -> Array:
	var list := _games()
	list[0].host = "Xaqan"
	list[0].status = "lobby"
	list[1].host = "Atilla"
	list[1].status = "lobby"
	list[1].seats = [{}, {}]
	list[1].settings.maxHumans = 6
	return [list[0], list[1]]


func _fill(s: Node, games: Array, open: Array) -> void:
	await _until(func(): return s.get("loading") == false)
	await _frames(4)
	s.games = games
	s.open_games = open
	s.error = ""
	s.loading = false
	s._poll = 9999.0
	s._build()
	await _frames(4)


func _run() -> void:
	for s in SIZES:
		get_window().size = s[1]
		await _frames(4)
		App.go("online")
		await _frames(4)
		var scr := get_tree().current_scene
		await _fill(scr, _games(), _open())
		var view := (scr as Control).get_viewport_rect()
		for n in ["Back", "Bell", "Status", "QuickGame", "CreateRoom", "JoinRoom", "CodeEdit", "Home"]:
			var b := scr.find_child(n, true, false) as Control
			_check(b != null, "%s: %s is there" % [s[0], n])
			if b != null:
				_check(view.grow(2).encloses(b.get_global_rect()), "%s: %s is on the screen %s" % [s[0], n, b.get_global_rect()])
		_check(scr.find_child("OpenRow1", true, false) != null, "%s: two open games" % s[0])
		_check(scr.find_child("GameRow3", true, false) != null, "%s: four games of mine" % s[0])
		await _shot("full_" + s[0])
		# scrolled down to my games
		var sc := scr.find_child("PageScroll", true, false) as ScrollContainer
		sc.scroll_vertical = 100000
		await _frames(4)
		await _shot("scrolled_" + s[0])
	get_window().size = Vector2i(720, 1280)
	for l in ["en", "tr", "ru"]:
		App.set_lang(l)
		App.go("online")
		await _frames(4)
		await _fill(get_tree().current_scene, _games(), _open())
		await _shot("full_phone_" + l)
	App.set_lang("az")
	# nothing open, no games yet
	App.go("online")
	await _frames(4)
	await _fill(get_tree().current_scene, [], [])
	_check(get_tree().current_scene.find_child("NoOpenGames", true, false) != null, "empty: no open games said")
	await _shot("empty_phone")
	# no ruler bought: the buttons are dim, the big card sends to the store
	Store.premium = false
	App.go("online")
	await _frames(4)
	var locked := get_tree().current_scene
	await _fill(locked, [], _open())
	_check((locked.find_child("CreateRoom", true, false) as BaseButton).disabled, "locked: create is off")
	await _shot("locked_phone")
	(locked.find_child("QuickGame", true, false) as BaseButton).pressed.emit()
	await _frames(10)
	_check(_now() == "store", "locked: the big button opens the store (got %s)" % _now())
	Store.premium = true
	# the taps go where they should
	for t in [["Back", "home"], ["Home", "home"], ["Bell", "friends"], ["Status", "profile"], ["CreateRoom", "setup"], ["QuickGame", "setup"]]:
		App.go("online")
		await _frames(4)
		await _fill(get_tree().current_scene, _games(), _open())
		var b := get_tree().current_scene.find_child(t[0], true, false) as BaseButton
		Setup.mode = ""
		b.pressed.emit()
		await _frames(10)
		_check(_now() == t[1], "%s opens %s (got %s)" % [t[0], t[1], _now()])
		if t[0] == "QuickGame":
			_check(Setup.mode == "join" and Setup.join_code == "123451", "quick game joins the fullest open game (%s %s)" % [Setup.mode, Setup.join_code])
	# an open game's Qoşul and a wrong code
	App.go("online")
	await _frames(4)
	var scr2 := get_tree().current_scene
	await _fill(scr2, _games(), _open())
	(scr2.find_child("OpenRow1", true, false).find_child("Action", true, false) as BaseButton).pressed.emit()
	await _frames(10)
	_check(_now() == "setup" and Setup.join_code == "123450", "open row 2 joins its game (%s)" % Setup.join_code)
	App.go("online")
	await _frames(4)
	scr2 = get_tree().current_scene
	await _fill(scr2, _games(), _open())
	(scr2.find_child("CodeEdit", true, false) as LineEdit).text = "12"
	(scr2.find_child("JoinRoom", true, false) as BaseButton).pressed.emit()
	await _frames(4)
	_check(scr2.error != "" and _now() == "online", "a short code is refused")
	scr2.find_child("PageScroll", true, false).scroll_vertical = 100000
	await _frames(4)
	await _shot("bad_code")
	Net.token = ""
	Store.premium = false
	print("online_screen_shots: %d failed" % fails)
	get_tree().quit(1 if fails else 0)


func _now() -> String:
	return get_tree().current_scene.scene_file_path.get_file().get_basename()


func _until(cond: Callable, limit := 300) -> void:
	for i in limit:
		if cond.call():
			return
		await get_tree().process_frame


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL ", what)
	else:
		print("ok: ", what)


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
