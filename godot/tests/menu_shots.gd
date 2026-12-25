extends Node
## Walks through the menus like a person and saves screenshots:
## xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/menu_shots.tscn
## home → set up (settings, states, ruler) → the turn-order draw → play 2 rounds → home shows "Davam et" → continue
## → one phone with 2 players (cover screens, replay) → language switch.
var OUT := _tmp_dir("godot_menu")


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_window().size = Vector2i(540, 1170)
	App.clear_save()
	# outlive the scene changes
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().process_frame
	await get_tree().process_frame
	_run()


func _scene() -> Node:
	return get_tree().current_scene


func _run() -> void:
	App.go("home")
	await _frames(10)
	await _shot("1_home")
	Setup.mode = "ai"
	App.go("setup")
	await _frames(8)
	var st := _scene()
	st.size_id = "small"
	st._build()
	await _frames(5)
	await _shot("2_settings")
	st.step = 1
	st.sel = "mamluk"
	st.ruler_pick["mamluk"] = 1
	st._build()
	await _frames(8)
	await _shot("3_states")
	st._start()
	await _frames(20)
	var g := _scene()
	print("game: me %s, ruler %s, king %s" % [g.ME, Rules.player(g.state, g.ME).get("ruler"), _king_name(g)])
	await _frames(40)
	await _shot("4a_draw")
	await _close_draw(g)
	await _shot("4_game")
	for r in 2:
		g.end_turn()
		while g._thread != null:
			await _frames(1)
		g.skip_replay()
		await _frames(2)
	print("after 2 rounds: round %d" % g.state.round)
	g.order({"kind": "research", "techId": Rules.available_techs(Rules.player(g.plan, g.ME))[0]})
	App.go("home")
	await _frames(10)
	await _shot("5_home_continue")
	App.continue_game()
	await _frames(20)
	g = _scene()
	print("continued: round %d, orders kept %d" % [g.state.round, g.orders.size()])
	# one phone, two people
	Setup.mode = "hotseat"
	App.go("setup")
	await _frames(8)
	st = _scene()
	st.size_id = "small"
	st.rivals = 1
	st.step = 1
	st.picked = ["gokturk", "byzantium"]
	st._build()
	await _frames(8)
	await _shot("6_hotseat_states")
	App.clear_save() # with a saved game "Yeni oyun" asks first (tests/player_care_shots.gd)
	st._start()
	await _frames(20)
	g = _scene()
	await _shot("7a_draw_hotseat")
	await _close_draw(g)
	await _shot("7_cover")
	g._cover.queue_free()
	g._cover = null
	print("hotseat: first %s" % g.ME)
	g.end_turn()
	await _frames(5)
	print("hotseat: second %s (cover %s)" % [g.ME, g._cover != null])
	g._cover.queue_free()
	g._cover = null
	g.end_turn()
	while g._thread != null:
		await _frames(1)
	await _frames(3)
	print("hotseat: cover before replay %s" % (g._cover != null))
	App.set_lang("en")
	App.go("home")
	await _frames(10)
	await _shot("8_home_en")
	App.set_lang("az")
	get_tree().quit()


## The opening draw: skip to the result, then "Oyuna başla"
func _close_draw(g) -> void:
	for c in g._ui.get_children():
		if c is OrderDraw:
			c._press()
			await _frames(3)
			await _shot("draw_result")
			c._press()
			await _frames(3)
			print("draw closed")
			return
	print("no draw shown")


func _king_name(g) -> String:
	for id in g.state.units:
		var u: Dictionary = g.state.units[id]
		if u.owner == g.ME and u.type == "king":
			return u.name
	return "?"


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
	print("shot ", name)


## Where screenshots go: /tmp/<name>/ (CI uploads those), the user temp folder on Windows
static func _tmp_dir(name: String) -> String:
	var root := OS.get_environment("TEMP") if OS.get_name() == "Windows" else "/tmp"
	return root.replace("\\", "/").path_join(name) + "/"
