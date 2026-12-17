extends Node
## The research tree (the ruler's own portrait in the centre, ★ on the state's own researches) and
## "Öz ordun" (each soldier's picture beside its name), for a few states and rulers:
##   xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/research_army_shots.tscn
## SHOT_CIVS=vikings:2,gokturk:0 picks the states and rulers (default below).
var OUT := _tmp_dir("godot_research_army")


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await _frames(3)
	get_window().size = Vector2i(540, 1170)
	App.seen_once("first_ai_game") # no lesson in these games
	I18n.lang = OS.get_environment("SHOT_LANG") if OS.get_environment("SHOT_LANG") != "" else "az"
	var list := OS.get_environment("SHOT_CIVS")
	if list == "":
		list = "vikings:2,mongols:0,ottoman:1"
	for item in list.split(","):
		var civ: String = item.split(":")[0]
		var ruler := int(item.split(":")[1]) if item.contains(":") else 2
		var others := Data.civ_ids.duplicate()
		others.erase(civ)
		var players := [{"civId": civ, "isAI": false, "name": "Sən", "ruler": ruler}]
		for i in 2:
			players.append({"civId": others[i], "isAI": true, "ruler": 1})
		App.pending = {"mode": "ai", "opts": {"seed": 4242, "size": 16, "mapType": "pangea", "difficulty": "normal", "players": players}}
		var g: Node = load("res://scenes/game.tscn").instantiate()
		add_child(g)
		await _frames(20)
		for c in g._ui.get_children():
			if c is OrderDraw:
				c.queue_free()
		await _frames(2)
		g.open_screen("research")
		await _frames(10)
		if g._screen_kind != "research" or g._screen == null:
			push_error("RESEARCH_SHOTS_FAILED: research screen did not open")
			get_tree().quit(1)
			return
		await _shot("%s_%d_research" % [civ, ruler])
		# the whole tree, then one of the state's own researches picked (★)
		var tree := _find_tree(g._screen)
		if tree != null:
			tree.center(tree._min_zoom())
			await _frames(3)
			await _shot("%s_%d_research_all" % [civ, ruler])
			for n in tree._nodes:
				if n.tech.get("unique", false):
					tree.center(1.0)
					tree._cam = tree.size / 2 - (n.pos as Vector2) * tree._zoom
					tree._keep()
					tree._tap(tree._s(n.pos))
					break
			await _frames(4)
			await _shot("%s_%d_research_own" % [civ, ruler])
		g.close_screen()
		g.open_screen("army")
		await _frames(10)
		await _shot("%s_%d_army" % [civ, ruler])
		# scroll down to the soldiers
		var sc := _find_scroll(g._screen)
		if sc != null:
			sc.scroll_vertical = 420
			await _frames(4)
			await _shot("%s_%d_army_list" % [civ, ruler])
		g.close_screen()
		g.queue_free()
		await _frames(4)
	print("RESEARCH_ARMY_SHOTS_OK")
	get_tree().quit()


func _find_tree(n: Node) -> TechTree:
	if n is TechTree:
		return n
	for c in n.get_children():
		var r := _find_tree(c)
		if r != null:
			return r
	return null


func _find_scroll(n: Node) -> ScrollContainer:
	if n is ScrollContainer:
		return n
	for c in n.get_children():
		var r := _find_scroll(c)
		if r != null:
			return r
	return null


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
