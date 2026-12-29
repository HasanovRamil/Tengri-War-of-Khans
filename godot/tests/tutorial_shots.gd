extends Node
## The lesson, played through like a person: xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/tutorial_shots.tscn
## Home → "Təlim" → the draw → each step done the way the card asks; screenshots to /tmp/godot_tutorial.
var OUT := _tmp_dir("godot_tutorial")
var fails := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_window().size = Vector2i(540, 1170)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await _frames(2)
	_run()


func check(ok: bool, what: String) -> void:
	print(("ok: " if ok else "FAIL: ") + what)
	if not ok:
		fails += 1


func _tut(g) -> Tutorial:
	for c in g._ui.get_children():
		if c is Tutorial:
			return c
	return null


func _run() -> void:
	App.start_tutorial()
	await _frames(20)
	var g = get_tree().current_scene
	for c in g._ui.get_children():
		if c is OrderDraw:
			c._press()
			c._press()
	await _frames(5)
	var t := _tut(g)
	check(t != null and t._id() == "intro", "lesson starts after the draw")
	await _shot("1_intro")
	t.next_step()
	await _frames(3)
	check(t._id() == "king", "step: tap the ruler")
	await _shot("2_king")
	var k = t._king()
	g.tap_tile(Vector2i(k.x, k.y))
	await _frames(3)
	check(t._id() == "move", "tapping the ruler moves on")
	await _shot("3_move")
	var target := ""
	for key in g.reach:
		target = key
		break
	var xy = Turn._xy(target)
	g.tap_tile(Vector2i(xy[0], xy[1]))
	await _frames(30)
	check(t._id() == "city", "a move moves on")
	var cap = t._capital()
	g.tap_tile(Vector2i(cap.x, cap.y))
	await _frames(3)
	check(t._id() == "build", "tapping the capital moves on")
	await _shot("4_build")
	var spot = t._build_spot()
	check(spot != null, "a building spot next to the capital")
	var kinds: Array = Rules.buildable_here(g.plan, t._me(), spot).filter(func(b): return b != "road")
	g.order({"kind": "build", "x": spot.x, "y": spot.y, "building": kinds[0]})
	await _frames(3)
	check(t._id() == "villager", "building moves on (%s)" % kinds[0])
	await _shot("5_villager")
	g.train_villager(cap.id)
	await _frames(3)
	check(t._id() == "research", "a villager moves on")
	await _shot("6_research")
	g.open_screen("research")
	await _frames(3)
	await _shot("6b_research_open")
	var me = t._me()
	var bought := false
	for id in Rules.available_techs(me):
		if g.order({"kind": "research", "techId": id}):
			bought = true
			break
	if not bought:
		g.close_screen() # closing the research tree moves the lesson on by itself
	await _frames(3)
	check(t._id() == "end", "research step done (bought: %s)" % bought)
	await _shot("7_end")
	g.end_turn()
	while g._thread != null or g.busy:
		if g._replay_final.size():
			g.skip_replay()
		await _frames(1)
	await _frames(3)
	check(t._id() == "practice_lumber", "the guided practice starts after the first round")
	await _shot("8_practice_lumber")
	for expected in ["practice_assign", "practice_upgrade", "practice_barracks", "practice_train", "fight_village"]:
		t.next_step()
		await _frames(3)
		check(t._id() == expected, "guided lesson: %s" % expected)
	# the fights, played like a person: a ready rider, a free village near, a weak enemy, a small enemy town
	var rounds := 0
	check(t._fighter != "" and t._target.x >= 0, "the lesson sets up a soldier and a village close by")
	var cap0 = t._capital()
	check(Rules.idist(t._target.x, t._target.y, cap0.x, cap0.y) <= 5, "the village is near the capital")
	await _shot("9_fight_village")
	rounds += await _walk_to(g, t, t._target)
	check(t._id() == "fight_village", "still the village step after arriving")
	await _shot("9b_arrived")
	rounds += await _round(g)
	await _shot("9c_take_village")
	check(g.order({"kind": "capture", "unitId": t._fighter}), "Kəndi tut is ordered")
	rounds += await _round(g)
	check(t._id() == "fight_attack", "the village taken, the strike step comes")
	check(t._foe != "" and g.plan.units.has(t._foe), "a weak enemy soldier stands next to my rider")
	var pc: Dictionary = Rules.preview_combat(g.plan, g.plan.units[t._fighter], g.plan.units[t._foe])
	check(int(pc.damage) >= int(g.plan.units[t._foe].hp) and int(pc.retaliation) == 0, "one blow takes it down and my rider takes no blow back")
	await _shot("10_fight_attack")
	check(g.order({"kind": "attack", "unitId": t._fighter, "targetId": t._foe}), "the strike is ordered")
	rounds += await _round(g)
	check(t._id() == "fight_city", "the enemy soldier is gone, the town step comes")
	var town = Rules.city_at(g.plan, t._target.x, t._target.y)
	check(town != null and town.get("owner") != null and town.owner != g.ME, "a small enemy town close by")
	print("town at %d tiles from my rider" % Rules.idist(t._target.x, t._target.y, g.plan.units[t._fighter].x, g.plan.units[t._fighter].y))
	await _shot("11_fight_city")
	rounds += await _walk_to(g, t, t._target)
	rounds += await _round(g)
	check(g.order({"kind": "capture", "unitId": t._fighter}), "Şəhəri tut is ordered")
	await _shot("11b_take_city")
	rounds += await _round(g)
	check(t._id() == "outro", "the town taken, the last card")
	check(t._taken == 2, "both the village and the town were taken")
	check(t._king() != null and g.state.units.has(t._fighter), "my ruler and my rider are alive")
	check(Rules.player(g.state, g.ME).alive and not g.state.over, "the game goes on")
	check(rounds <= 8, "the three fights take %d rounds" % rounds)
	await _shot("12_outro")
	t.next_step()
	await _frames(3)
	check(_tut(g) == null, "the guided lesson closes")
	check(g.tutorial_guard.is_empty(), "the computer is free again after the lesson")

	# the first ordinary game against the computer: nothing to fight near, so the fight steps pass at once
	g.queue_free()
	await _frames(2)
	App.new_game({"seed": 7, "size": 16, "mapType": "pangea", "difficulty": "easy",
		"players": [{"civId": "ottoman", "isAI": false, "name": "Sən"}, {"civId": "gokturk", "isAI": true, "ruler": 0}]}, "ai")
	await _frames(20)
	g = get_tree().current_scene
	for c in g._ui.get_children():
		if c is OrderDraw or c is Tutorial:
			c.queue_free()
	await _frames(2)
	var t2 := Tutorial.make(g)
	g._ui.add_child(t2)
	await _frames(2)
	t2.step = Tutorial.STEPS.map(func(x): return x.id).find("fight_village")
	t2._show()
	await _frames(4)
	check(t2._id() == "outro", "first ordinary game: no soldier or target near, the fights are passed at once")
	t2.finish()

	# "Akademiya" from the home screen: the guided game on top, then the guide's chapters as lessons (mock-up 26)
	g.queue_free()
	await _frames(2)
	var academy = load("res://scenes/academy.tscn").instantiate()
	get_tree().root.add_child(academy)
	await _frames(4)
	check(academy is AcademyScreen, "the Təlim screen opens")
	var shown := _all_texts(academy)
	var listed := 0
	for lesson in AcademyScreen.LESSONS:
		var chapter: String = I18n.t(lesson[0]).split(" — ")[0]
		if shown.any(func(x): return I18n.upper(String(x)) == I18n.upper(chapter)):
			listed += 1
	check(listed == AcademyScreen.LESSONS.size(), "every guide chapter is listed as a lesson (%d shown)" % listed)
	var go_text := I18n.t("Başlayaq!")
	check(go_text in shown or I18n.upper(go_text) in shown, "the start card has Başlayaq!")  # the gold button is in capitals
	await _shot("10_academy")
	# the guide is read chapter by chapter
	academy._selected = 0
	academy._build()
	await _frames(3)
	check(I18n.t("Növbəti") in _all_texts(academy), "a guide chapter can be read")
	await _shot("11_guide")
	academy.queue_free()
	print("DONE fails=%d" % fails)
	get_tree().quit(1 if fails else 0)


## One round played to the end (the replay skipped); returns 1
func _round(g) -> int:
	g.end_turn()
	while g._thread != null or g.busy:
		if g._replay_final.size():
			g.skip_replay()
		await _frames(1)
	await _frames(3)
	return 1


## Walk my lesson soldier to the target, a round at a time; returns the rounds played (the last move is planned, not played)
func _walk_to(g, t, to: Vector2i) -> int:
	var n := 0
	for i in 6:
		var u: Dictionary = g.plan.units[t._fighter]
		if u.x == to.x and u.y == to.y:
			return n
		g.tap_tile(Vector2i(u.x, u.y))
		await _frames(2)
		var best := ""
		var bd := 999.0
		for key in Rules.reachable(g.plan, u):
			var xy = Turn._xy(key)
			var d := Rules.dist(xy[0], xy[1], to.x, to.y)
			if d < bd:
				bd = d
				best = key
		var xy = Turn._xy(best)
		g.order({"kind": "move", "unitId": t._fighter, "x": xy[0], "y": xy[1]})
		await _frames(3)
		u = g.plan.units[t._fighter]
		if u.x == to.x and u.y == to.y:
			return n
		n += await _round(g)
	return n


func _all_texts(n: Node) -> Array:
	var out := []
	for c in n.get_children():
		if c is Label or c is Button:
			out.append(c.text)
		out.append_array(_all_texts(c))
	return out


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")


## Where screenshots go: /tmp/<name>/ (CI uploads those), the user temp folder on Windows
static func _tmp_dir(name: String) -> String:
	var root := OS.get_environment("TEMP") if OS.get_name() == "Windows" else "/tmp"
	return root.replace("\\", "/").path_join(name) + "/"
