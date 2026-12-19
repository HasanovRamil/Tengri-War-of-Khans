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
	for expected in ["practice_assign", "practice_upgrade", "practice_barracks", "practice_train", "outro"]:
		t.next_step()
		await _frames(3)
		check(t._id() == expected, "guided lesson: %s" % expected)
		if expected == "outro":
			await _shot("9_outro")
	t.next_step()
	await _frames(3)
	check(_tut(g) == null, "the guided lesson closes")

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
		if chapter in shown:
			listed += 1
	check(listed == AcademyScreen.LESSONS.size(), "every guide chapter is listed as a lesson (%d shown)" % listed)
	var go_text := I18n.t("Başlayaq!")
	check(go_text in shown or I18n.upper(go_text) in shown, "the start card has Başlayaq!")  # the gold button is in capitals
	await _shot("10_academy")
	# the guide is read chapter by chapter
	academy._selected = 0
	academy._build()
	await _frames(3)
	check(I18n.upper(I18n.t("Növbəti")) in _all_texts(academy), "a guide chapter can be read")
	await _shot("11_guide")
	academy.queue_free()
	print("DONE fails=%d" % fails)
	get_tree().quit(1 if fails else 0)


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
