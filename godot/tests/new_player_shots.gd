extends Node
## A new player's first games against the computer start on Asan, with "Yeni oyunçu üçün tövsiyə olunur";
## a difficulty they choose themselves is kept; after 2 finished games the page starts on Normal as before.
## xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/new_player_shots.tscn → "DONE fails=0"
## Screenshots to /tmp/godot_new_player. The player's own settings are put back at the end.
var OUT := "/tmp/godot_new_player/"
var fails := 0


func check(ok: bool, what: String) -> void:
	print(("ok: " if ok else "FAIL: ") + what)
	if not ok:
		fails += 1


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_window().size = Vector2i(540, 1170)
	# survive the scene changes of App.new_game: live under the root, not as the scene
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().process_frame
	await get_tree().process_frame
	_run()


func _run() -> void:
	var cfg := ConfigFile.new()
	cfg.load(App.SETTINGS)
	var had_done = cfg.get_value("app", "ai_games_done", null)
	var had_pick = cfg.get_value("app", "difficulty_pick", null)
	_put("ai_games_done", 0)
	_put("difficulty_pick", null)
	App.keep_setup({}) # another test's last game is not this player's
	Setup.mode = "ai"
	check(App.is_new_player(), "0 finished games: a new player")
	var s := await _open()
	check(s.difficulty == "easy", "a new player starts on Asan (%s)" % s.difficulty)
	var tip := s.find_child("NewPlayerTip", true, false)
	check(tip != null and I18n.t("Yeni oyunçu üçün tövsiyə olunur") in tip.text, "the tip is shown next to the difficulty")
	await _scroll_to(s, tip)
	await _shot("1_new_player_easy")
	check(s.rivals == 3 and s.size_id == "medium", "map size and rivals stay as they were (16×16, 3)")
	# their own choice stays
	s.difficulty = "normal"
	App.pick_difficulty("normal")
	s.queue_free()
	await _frames(2)
	s = await _open()
	check(s.difficulty == "normal", "the difficulty they chose is kept")
	s.queue_free()
	await _frames(2)
	# a game against the computer that ends counts; the lesson does not
	App.new_game({"seed": 11, "size": 12, "mapType": "pangea", "difficulty": "easy",
		"players": [{"civId": "ottoman", "isAI": false, "name": "Sən"}, {"civId": "gokturk", "isAI": true, "ruler": 0}]}, "ai")
	await _frames(20)
	var g = get_tree().current_scene
	g._count_ai_end()
	g._count_ai_end()
	check(App.ai_games_done() == 1, "one ended game counts once (%d)" % App.ai_games_done())
	App.start_tutorial()
	await _frames(20)
	get_tree().current_scene._count_ai_end()
	check(App.ai_games_done() == 1, "the lesson does not count")
	App.count_ai_game_done()
	check(not App.is_new_player(), "after 2 finished games: not new any more")
	get_tree().current_scene.queue_free()
	await _frames(2)
	s = await _open()
	check(s.difficulty == "normal" and s.find_child("NewPlayerTip", true, false) == null, "after 2 games: Normal and no tip, as before")
	await _shot("2_after_two_games")
	s.queue_free()
	_put("ai_games_done", had_done)
	_put("difficulty_pick", had_pick)
	print("DONE fails=%d" % fails)
	get_tree().quit(1 if fails else 0)


func _open() -> Node:
	var s: Node = load("res://scenes/setup.tscn").instantiate()
	get_tree().root.add_child(s)
	if Store.changed.is_connected(s._on_store_changed):
		Store.changed.disconnect(s._on_store_changed)
	await _frames(12)
	return s


func _scroll_to(s: Node, n) -> void:
	var sc := s.find_child("PageScroll", true, false) as ScrollContainer
	if sc != null and n != null:
		sc.scroll_vertical = int(sc.get_v_scroll_bar().max_value)
	await _frames(6)


func _put(key: String, v) -> void:
	var cfg := ConfigFile.new()
	cfg.load(App.SETTINGS)
	if v == null:
		if cfg.has_section_key("app", key):
			cfg.erase_section_key("app", key)
	else:
		cfg.set_value("app", key, v)
	cfg.save(App.SETTINGS)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
