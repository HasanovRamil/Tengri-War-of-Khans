extends Node
## A tap on a barracks trains the soldier in that barracks, a tap on a port builds the ship in that port.
## SHOT_W / SHOT_H pick the window (phone by default).
## xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/train_here.tscn
var fails := 0


func _ready() -> void:
	var w := int(OS.get_environment("SHOT_W")) if OS.get_environment("SHOT_W") != "" else 540
	var h := int(OS.get_environment("SHOT_H")) if OS.get_environment("SHOT_H") != "" else 1170
	get_window().size = Vector2i(w, h)
	App.pending = {"mode": "ai", "opts": {"seed": 4242, "size": 16, "mapType": "pangea", "difficulty": "normal", "players": [
		{"civId": "ottoman", "isAI": false, "name": "Sən", "ruler": 1}, {"civId": "rome", "isAI": true, "ruler": 1}]}}
	var g: Node = load("res://scenes/game.tscn").instantiate()
	add_child(g)
	await _frames(20)
	for c in g._ui.get_children():
		if c is OrderDraw:
			c.queue_free()
	var s: Dictionary = g.state
	var me: Dictionary = Rules.player(s, g.ME)
	var home: Dictionary = Rules.cities_of(s, g.ME)[0]
	me.resources = {"food": 90, "wood": 90, "stone": 90, "gold": 90}
	me.techs.append("fishing")
	home.level = 5
	var mine := []
	for t in s.tiles:
		if t.get("ownerCity") == home.id and not t.get("cityId") and Rules.unit_at(s, t.x, t.y) == null:
			mine.append(t)
	for i in 4:
		var t: Dictionary = mine[i]
		t.terrain = "field" if i < 2 else "water"
		t.erase("resource")
		t.building = {"type": "barracks" if i < 2 else "port", "growIn": 0, "worked": false, "level": 1}
	g.plan = Turn.clone(s)
	g._redraw()
	await _frames(5)
	for i in [1, 3]:
		var t: Dictionary = mine[i]
		var at := Vector2i(int(t.x), int(t.y))
		g.select_tile(at)
		await _frames(8)
		await _shot("%d_%s" % [w, t.building.type])
		var ut := "warrior" if i == 1 else "boat"
		var b := _button(g, ut)
		_check(b != null and not b.disabled, "%s: a button that trains here" % t.building.type)
		if b == null:
			continue
		b.pressed.emit()
		await _frames(8)
		var u = Rules.unit_at(g.plan, at.x, at.y)
		_check(u != null and u.type == ut and u.owner == g.ME, "%s: the new %s stands on the tapped tile" % [t.building.type, ut])
		_check(Rules.unit_at(g.plan, int(mine[i - 1].x), int(mine[i - 1].y)) == null, "the other one stays empty")
		await _shot("%d_%s_after" % [w, t.building.type])
	print("TRAIN HERE %s" % ("OK" if fails == 0 else "%d failed" % fails))
	get_tree().quit(1 if fails else 0)


func _button(g: Node, ut: String) -> Button:
	var b := g._ui.find_child("Train_" + ut, true, false) as Button
	if b == null and g._unit_bar != null and g._unit_bar.is_visible_in_tree() and g._unit_bar.get_child_count():
		b = g._unit_bar.get_child(0)
	return b


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/train_%s.png" % name)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
