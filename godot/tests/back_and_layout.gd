extends Node
## Android's Back button (App.go_back), the home screen's buttons on 16:9 screens, the profile's ruler count
## and the state names on the ruler cards:
##   godot --path godot --rendering-driver opengl3 res://tests/back_and_layout.tscn
## Screenshots go to <tmp>/godot_back/. Exit 1 when a check fails.
var OUT := ""
var fails := 0


func _ready() -> void:
	OUT = (OS.get_environment("TEMP").replace("\\", "/") if OS.get_name() == "Windows" else "/tmp") + "/godot_back/"
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await _frames(3)
	App.seen_once("first_ai_game")
	Net.logout()
	I18n.lang = "az"
	await _home_layout()
	await _back()
	await _counts()
	await _names()
	print("DONE fails=%d" % fails)
	get_tree().quit(1 if fails else 0)


func check(ok: bool, what: String) -> void:
	print(("ok: " if ok else "FAIL: ") + what)
	if not ok:
		fails += 1


func _scene() -> Node:
	return get_tree().current_scene


func _name() -> String:
	return _scene().scene_file_path.get_file().get_basename()


func _open(scene: String) -> void:
	get_tree().change_scene_to_file("res://scenes/%s.tscn" % scene)
	await _frames(14)


## Android sends this notification when Back is pressed
func _press_back() -> void:
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(12)


func _home_layout() -> void:
	for sz in [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1366, 768), Vector2i(1920, 1080), Vector2i(2340, 1080), Vector2i(1024, 768), Vector2i(540, 1170)]:
		get_window().size = sz
		await _open("home")
		var bs := _scene().find_children("*", "BaseButton", true, false).filter(func(b): return b.is_visible_in_tree())
		var hit := ""
		for i in bs.size():
			for j in range(i + 1, bs.size()):
				var x: Rect2 = bs[i].get_global_rect().intersection(bs[j].get_global_rect())
				if not bs[i].is_ancestor_of(bs[j]) and not bs[j].is_ancestor_of(bs[i]) and x.size.x > 3 and x.size.y > 3:
					hit += " %s/%s" % [bs[i].name, bs[j].name]
		check(hit == "", "home %dx%d: no button covers another%s" % [sz.x, sz.y, hit])
		await _shot("home_%dx%d" % [sz.x, sz.y])


func _back() -> void:
	get_window().size = Vector2i(540, 1170)
	check(not get_tree().quit_on_go_back, "Back does not close the app by itself")
	await _open("home")
	(_scene().find_child("Settings", true, false) as BaseButton).pressed.emit()
	await _frames(4)
	check(_settings_open(), "the settings are open")
	await _press_back()
	check(_name() == "home" and not _settings_open(), "Back closes the settings, the home screen stays")
	for s in ["academy", "account", "achievements", "collection", "leaderboard", "streak", "store", "setup"]:
		Setup.mode = "ai"
		AchievementsScreen.return_to_scene = "home"
		StoreScreen.return_to_scene = "home"
		AccountScreen.return_to_scene = "home"
		await _open(s)
		await _press_back()
		check(_name() == "home", "Back on %s goes home (got %s)" % [s, _name()])
	RulerStore.return_to_scene = "store"
	await _open("rulers")
	await _press_back()
	check(_name() == "store", "Back on the ruler shop goes to the store (got %s)" % _name())
	# in a game: a screen closes, then the menu opens and closes; the game stays
	App.new_game({"seed": 7, "size": 12, "mapType": "pangea", "difficulty": "easy", "players": [
		{"civId": "ottoman", "isAI": false, "name": "Sən", "ruler": 2}, {"civId": "rome", "isAI": true, "name": "AI", "ruler": 0}]}, "ai")
	await _frames(30)
	var g := _scene()
	g.open_screen("research")
	await _frames(4)
	await _press_back()
	check(_name() == "game" and g._screen == null, "Back closes the research tree")
	await _press_back()
	check(_name() == "game" and _settings_open(), "Back in a game opens its menu")
	await _press_back()
	check(_name() == "game" and not _settings_open(), "Back again closes the menu, the game goes on")
	App.clear_save()


func _settings_open() -> bool:
	for c in get_tree().root.find_children("*", "ColorRect", true, false):
		if c.has_meta("settings") and not c.is_queued_for_deletion():
			return true
	return false


## The profile counts the same rulers as the collection page
func _counts() -> void:
	var p = load("res://scripts/profile.gd").new()
	var box: Control = null
	for m in ["_collection", "_rulers"]:
		if p.has_method(m):
			box = p.call(m)
	check(box != null, "the profile has its collection box")
	if box != null:
		var text := ""
		for l in box.find_children("*", "Label", true, false):
			text += l.text + " "
		var owned := Data.roster.keys().filter(func(id): return Store.owns_ruler(id)).size()
		check(text.contains("%d / %d" % [owned, Data.roster.size()]), "profile: %d / %d rulers (%s)" % [owned, Data.roster.size(), text.strip_edges()])
		box.free()
	p.free()


## A state's name fits its card
func _names() -> void:
	for sz in [Vector2i(1280, 800), Vector2i(540, 1170)]:
		get_window().size = sz
		await _open("rulers")
		await _frames(10)
		var bad := ""
		for l in _scene().find_children("*", "Label", true, false):
			if not (l.clip_text and l.is_visible_in_tree()) or l.get_parent().get_class() != "PanelContainer" or not l.has_meta("ts"):
				continue
			var f: Font = l.get_theme_font("font")
			var fs: int = l.get_theme_font_size("font_size")
			var one: bool = f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= l.size.x + 1.0
			var two: bool = l.autowrap_mode != TextServer.AUTOWRAP_OFF and l.get_line_count() <= 2 and l.size.y >= f.get_height(fs) * 2.0 - 5.0
			if not (one or two):
				bad += " «%s» %s, %d lines" % [l.text, l.size, l.get_line_count()]
		await _shot("rulers_%dx%d" % [sz.x, sz.y])
		check(bad == "", "ruler shop %dx%d: names fit%s" % [sz.x, sz.y, bad])


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
