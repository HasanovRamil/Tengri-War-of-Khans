extends Node
## Town name plates and town flags close up, every town in view (own, at war, at peace), with checks:
## every owned town and building flies its waving nation flag inside its tile, the plates are one
## see-through grey for all.
## Exits with code 1 if a check fails.
## xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/city_look_shots.tscn
## SHOTS_OUT = folder for the pictures (default /tmp/godot_city_look/), FRAMES = extra pictures of the waving.
var OUT := OS.get_environment("SHOTS_OUT") if OS.get_environment("SHOTS_OUT") != "" else "/tmp/godot_city_look/"
var g: Node
var failed := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failed += 1


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_window().size = Vector2i(540, 1170)
	App.set_lang("az")
	App.seen_once("first_ai_game")
	App.pending = {"mode": "ai", "opts": {
		"seed": 77, "size": 10, "mapType": "pangea", "difficulty": "normal",
		"players": [{"civId": "timurid", "isAI": false, "name": "Sən"}, {"civId": "seljuk", "isAI": true}, {"civId": "rome", "isAI": true}, {"civId": "ottoman", "isAI": true}],
	}}
	g = load("res://scenes/game.tscn").instantiate()
	add_child(g)
	await _frames(10)
	for n in g.find_children("*", "", true, false):
		if n.get_script() != null and n.get_script().get_global_name() == "OrderDraw":
			n.queue_free()
	# every town in view, as one player sees it: p1 at war with us, the others at peace
	var d := StateView.to_map(g.plan, "")
	d.sides = {"p0": "me", "p1": "foe", "p2": "neutral", "p3": "neutral"}
	g.map.viewer_id = "p0"
	# a few buildings of ours around the capital, so their small flags are in the pictures too
	var home: Dictionary = Rules.cities_of(g.plan, "p0")[0]
	for t in d.tiles:
		var off := Vector2i(int(t.x) - int(home.x), int(t.y) - int(home.y))
		if t.get("owner") == "p0" and off != Vector2i.ZERO and absi(off.x) <= 1 and absi(off.y) <= 1 \
				and not t.terrain in ["water", "ocean", "fog"]:
			t["building"] = {"type": "farm", "level": 1}
	g.map.load_data(d)
	g.select_tile(Vector2i(-1, -1))
	var cap: Dictionary = Rules.cities_of(g.plan, "p0")[0]
	g.rig.level = 2.2
	g.rig.focus_on(g.map.to_px(Vector2i(cap.x, cap.y)))
	await _frames(20)
	await _shot("1_close")
	_checks()
	# the cloth of my capital's flag moves on its own, without the map being drawn again
	var f: Dictionary = g.map.flags.pole_of(g.map.cities[Vector2i(cap.x, cap.y)])
	var xf: Transform2D = get_viewport().get_final_transform() * g.map.get_global_transform_with_canvas()
	var a: Vector2 = xf * (f.top as Vector2)
	var b: Vector2 = xf * ((f.top as Vector2) + (f.size as Vector2))
	var area := Rect2i(Vector2i(a) - Vector2i(2, 6), Vector2i(b - a) + Vector2i(4, 12))
	var before := get_viewport().get_texture().get_image().get_region(area)
	await get_tree().create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	var later := get_viewport().get_texture().get_image().get_region(area)
	check(before.get_data() != later.get_data(), "the flag waves (its pixels change over time)")
	g.rig.level = 1.0
	g.rig.focus_on(g.map.world_rect().get_center())
	await _frames(20)
	await _shot("2_all")
	# the flags wave: a second picture a little later shows them moved
	await get_tree().create_timer(0.4).timeout
	g.rig.level = 2.2
	g.rig.focus_on(g.map.to_px(Vector2i(cap.x, cap.y)))
	await _frames(20)
	await _shot("3_close_later")
	# FRAMES=n: n more pictures a tenth of a second apart, to make a moving picture of the waving
	for i in int(OS.get_environment("FRAMES") if OS.get_environment("FRAMES") != "" else "0"):
		await get_tree().create_timer(0.1).timeout
		await _shot("wave_%02d" % i)
	print("%d FAILED" % failed if failed else "all town mark checks ok")
	get_tree().quit(1 if failed else 0)


func _checks() -> void:
	var owned := 0
	for k in g.map.cities:
		if g.map.cities[k].get("owner") != null:
			owned += 1
	var flagged: Array = g.map.flags.flagged()
	check(owned > 0 and flagged.size() == owned and flagged.all(func(c): return c.owner != null), "one flag on every owned town (%d), none on free villages" % owned)
	var cap: Dictionary = g.map.flags.pole_of({"x": 0, "y": 0, "capital": true})
	var town: Dictionary = g.map.flags.pole_of({"x": 0, "y": 0, "capital": false})
	check(cap.size.x > town.size.x and town.size.x <= 16.0, "small flags, the capital's a little bigger (%s / %s)" % [cap.size, town.size])
	# owned buildings fly the same waving nation flag, smaller, and every cloth stays over its own tile
	var built: Array = g.map.flags.building_flagged()
	check(built.size() > 0 and built.all(func(t): return t.owner != null and t.get("building") != null), "a waving flag on every owned building (%d)" % built.size())
	var inside := true
	for t in built:
		var f: Dictionary = g.map.flags.building_pole_of(t)
		var mid: Vector2 = g.map.to_px(Vector2i(int(t.x), int(t.y)))
		inside = inside and f.top.x + 1.0 + f.size.x <= mid.x + MapArt.TW * 0.3 and f.size.x < town.size.x
	var cap_right: float = cap.top.x + 1.0 + cap.size.x - g.map.to_px(Vector2i.ZERO).x
	check(inside and cap_right <= MapArt.TW * 0.35, "flags stay over their tile, not out at its edge (capital cloth ends %.1f px right of the middle)" % cap_right)
	check(g.map.flags.cloth.material == MapFlags.wave_material() and MapFlags.wave_material().shader.code.contains("TIME"), "the cloth is moved by a shader")
	var bg := MapLabels.PLATE_BG
	check(absf(bg.r - bg.g) < 0.06 and absf(bg.g - bg.b) < 0.08 and bg.a > 0.4 and bg.a < 0.8, "name plates: see-through grey")
	check(MapLabels.NAME_COL == Color.WHITE and not FileAccess.get_file_as_string("res://scripts/map_labels.gd").contains("SIDE_COLORS"), "names in one colour for every town (no green / red by side)")


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
	print("shot ", name)
