extends Node
## The home screen at phone, tall phone, tablet, PC and phone-on-its-side sizes, without and with a saved game, in all
## languages; checks that every button is there, on the screen, and opens its screen:
## xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/home_shots.tscn
var OUT := _tmp_dir("godot_home")
const SIZES := [["phone", Vector2i(720, 1280)], ["tall", Vector2i(540, 1170)], ["tablet", Vector2i(900, 1200)], ["pc", Vector2i(1280, 800)], ["phone_side", Vector2i(1560, 720)]]
## the parts of the settings panel (the gear)
const SHEET := ["Coupon", "Achievements", "Guide", "Complaints"]
var fails := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	App.clear_save()
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await _frames(2)
	_run()


func _run() -> void:
	await _sizes("new", ["NewGame", "Online"], ["Continue"])
	# a saved game: start one against the computer and play a round
	Setup.mode = "ai"
	App.go("setup")
	await _frames(8)
	var st = get_tree().current_scene
	st.size_id = "small"
	st._start()
	await _frames(30)
	var g = get_tree().current_scene
	for c in g._ui.get_children():
		if c is OrderDraw:
			c._press()
			await _frames(3)
			c._press()
			await _frames(3)
	g.end_turn()
	while g._thread != null:
		await _frames(1)
	g.skip_replay()
	await _frames(3)
	await _sizes("saved", ["Continue", "NewGame", "Online"], [])
	for l in App.LANGS.map(func(x): return x[0]).filter(func(c): return c != "az"):
		App.set_lang(l)
		get_window().size = Vector2i(720, 1280)
		App.go("home")
		await _frames(10)
		await _shot("saved_phone_" + l)
	App.set_lang("az")
	# the taps go where they should
	get_window().size = Vector2i(720, 1280)
	for t in [["NewGame", "setup"], ["Academy", "academy"], ["Store", "store"], ["QutPill", "store"], ["Collection", "collection"], ["Leaderboard", "leaderboard"], ["DailyChain", "streak"], ["Achievements", "achievements"], ["Mail", "account"], ["Friends", "account"], ["Guide", "academy"], ["Continue", "game"]]:
		App.go("home")
		await _frames(8)
		if t[0] in SHEET:
			await _open_sheet()
		var b := get_tree().current_scene.find_child(t[0], true, false) as BaseButton
		b.pressed.emit()
		await _frames(12)
		var now: String = get_tree().current_scene.scene_file_path.get_file().get_basename()
		_check(now == t[1], "%s opens %s (got %s)" % [t[0], t[1], now])
	App.go("home")
	await _frames(8)
	# the "i" opens the rule guide itself, not the Təlim card
	await _open_sheet()
	get_tree().current_scene.find_child("Guide", true, false).pressed.emit()
	await _frames(10)
	_check(get_tree().current_scene.get("_selected") == 0, "the i button opens the rule guide")
	# the online count shows once the server answers
	App.go("home")
	await _frames(4)
	Home.online_players = 12
	get_tree().current_scene._show_online()
	await _frames(4)
	_check(get_tree().current_scene.find_child("OnlineCount", true, false).visible, "the online count shows")
	await _shot("saved_phone_online12")
	App.clear_save()
	print("home_shots: %d failed" % fails)
	get_tree().quit(1 if fails else 0)


func _sizes(tag: String, want: Array, not_want: Array) -> void:
	for s in SIZES:
		get_window().size = s[1]
		await _frames(4)
		App.go("home")
		await _frames(12)
		var home := get_tree().current_scene as Control
		var view := home.get_viewport_rect()
		for n in want + ["Store", "Collection", "Leaderboard", "Academy", "DailyChain", "PlayerCard", "QutPill", "Mail", "Friends", "Settings"]:
			var b := home.find_child(n, true, false) as Control
			_check(b != null, "%s %s: %s is there" % [tag, s[0], n])
			if b != null:
				var r := b.get_global_rect()
				_check(view.grow(2).encloses(r), "%s %s: %s is on the screen %s" % [tag, s[0], n, r])
		for n in not_want:
			_check(home.find_child(n, true, false) == null, "%s %s: no %s" % [tag, s[0], n])
		# the planks stay above the tiles, the tiles above the daily chain, and none overlap the logo
		var tiles := (home.find_child("Store", true, false) as Control).get_global_rect()
		var logo := (home.find_child("Logo", true, false) as Control).get_global_rect()
		for n in want:
			var m := home.find_child(n, true, false) as Control
			if m != null:
				var r := m.get_global_rect()
				_check(r.end.y <= tiles.position.y + 2, "%s %s: %s stays above the tiles" % [tag, s[0], n])
				_check(r.position.x >= logo.end.x or r.position.y >= logo.end.y - logo.size.y * 0.12, "%s %s: %s stays under the logo" % [tag, s[0], n])
		await _shot("%s_%s" % [tag, s[0]])
		# the settings: every part on the screen, a switch keeps the panel open, the tap beside it closes it
		await _open_sheet()
		for n in SHEET + ["Sound", "Music", "MoreSettings", "Close"]:
			var b := home.find_child(n, true, false) as Control
			_check(b != null and view.grow(2).encloses(b.get_global_rect()), "%s %s: %s is in the settings" % [tag, s[0], n])
			if b != null:
				_check(b.size.y >= 43.9 * home._u, "%s %s: %s is large enough to tap" % [tag, s[0], n])
		await _shot("%s_%s_settings" % [tag, s[0]])
		var was: bool = Sfx.music
		(home.find_child("Music", true, false) as BaseButton).pressed.emit()
		await _frames(3)
		_check(Sfx.music != was and home.find_child("Music", true, false) != null, "%s %s: the music switch works" % [tag, s[0]])
		(home.find_child("Music", true, false) as BaseButton).pressed.emit()
		await _frames(3)
		(home.find_child("Close", true, false) as BaseButton).pressed.emit()
		await _frames(3)
		_check(home.find_child("SettingsSheet", true, false) == null, "%s %s: the settings close" % [tag, s[0]])


func _open_sheet() -> void:
	(get_tree().current_scene.find_child("Settings", true, false) as BaseButton).pressed.emit()
	await _frames(4)


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL ", what)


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
