extends Node
## The phone's Back key (App.go_back) closes what lies on top instead of the whole app:
## a window, then the choice on the map, then the menu opens; another screen goes back.
## xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/back_key.tscn  → "RESULT OK"
var bad := 0


func _ready() -> void:
	get_window().size = Vector2i(540, 1170)
	Net.token = "" # signed out: a late answer of the server must not change the screen under the test
	_expect(not get_tree().quit_on_go_back, "Back does not close the app by itself")
	# the tree keeps this node while the scenes change under it
	get_parent().remove_child.call_deferred(self)
	await tree_exited
	Engine.get_main_loop().root.add_child.call_deferred(self)
	await tree_entered
	await _go("game", 40)
	var g := get_tree().current_scene
	for id in g.plan.units:
		var u = g.plan.units[id]
		if u.owner == "p0" and u.type == "king":
			g.select_tile(Vector2i(u.x, u.y))
	await _frames(5)
	_expect(g.selected_tile.x >= 0, "a tile is chosen")
	await _back()
	_expect(g.selected_tile.x < 0 and _windows(g) == 0, "Back drops the choice first")
	await _back()
	_expect(_windows(g) == 1, "Back with nothing open opens the menu")
	await _back()
	_expect(_windows(g) == 0, "Back closes the menu")
	g.open_screen("research")
	await _frames(10)
	_expect(g._screen != null, "the research screen is open")
	await _back()
	_expect(g._screen == null, "Back closes the research screen")
	var yes := [false]
	g.confirm("a", "b", "c", func(): yes[0] = true)
	await _frames(5)
	await _back()
	await _back()
	_expect(not yes[0] and _windows(g) == 1, "Back answers a question with no, the next one opens the menu")
	_expect(get_tree().current_scene == g, "the game is still running")
	for s in ["store", "academy", "setup", "leaderboard", "streak", "collection", "mail", "online"]:
		await _go(s, 15)
		var from := get_tree().current_scene.scene_file_path
		for i in 4:
			if get_tree().current_scene.scene_file_path.ends_with("/home.tscn"):
				break
			await _back()
			await _frames(12)
		var now := get_tree().current_scene.scene_file_path
		_expect(now.ends_with("/home.tscn"), "Back leads home from %s (at %s)" % [from.get_file(), now.get_file()])
	# a window on the home screen closes, the app stays
	await _go("home", 40)
	var home := get_tree().current_scene
	UiKit.open_settings(home, func(): pass)
	await _frames(5)
	await _back()
	var left := 0
	for c in home.get_children():
		if c.has_meta("settings") and not c.is_queued_for_deletion():
			left += 1
	_expect(left == 0 and get_tree().current_scene == home, "Back closes a window on the home screen")
	print("RESULT ", "OK" if bad == 0 else "FAIL")
	get_tree().quit(0 if bad == 0 else 1)


func _windows(g: Node) -> int:
	var n := 0
	for c in g._ui.get_children():
		if c.has_meta("settings") and not c.is_queued_for_deletion():
			n += 1
	return n


func _go(scene: String, frames: int) -> void:
	App.go(scene)
	await _frames(frames)


func _back() -> void:
	App.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(4)


func _expect(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		bad += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
