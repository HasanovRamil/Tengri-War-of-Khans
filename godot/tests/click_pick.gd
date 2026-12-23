extends Node
## Clicks with the mouse, as on a PC or in the browser, must land on what the player sees:
## - a click on a town's roofs or a soldier's head (drawn over the tiles behind them) chooses that
##   town or soldier, not the tile behind (it used to: "this land is not yours", or the chosen
##   soldier walked there);
## - a greyed order button answers a click with the reason.
## xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/click_pick.tscn  → "RESULT OK"
var g: Node
var bad := 0


func _ready() -> void:
	get_window().size = Vector2i(1280, 800)
	g = load("res://scenes/game.tscn").instantiate()
	add_child(g)
	await _frames(30)
	var cap: Dictionary = Rules.cities_of(g.plan, "p0")[0]
	var king: Dictionary
	for id in g.plan.units:
		var u = g.plan.units[id]
		if u.owner == "p0" and u.type == "king":
			king = u
	var town := Vector2i(cap.x, cap.y)
	g.rig.level = 1.2
	g.rig.focus_on(g.map.to_px(town))
	await _frames(5)
	# the king stands in the town: choose him, then click the town's roofs. Before the fix this
	# chose the tile behind the town and sent the king there.
	g.select_tile(town)
	await _frames(5)
	var r: Rect2 = g.map.town_rect(town)
	_expect(r.has_area(), "the town has a drawn rectangle")
	for dy in [-24.0, -32.0, -40.0]:
		await _click_world(g.map.to_px(town) + Vector2(0, dy))
		_expect(g.selected_tile == town, "a click %d px above the town's middle chooses the town (got %s)" % [dy, g.selected_tile])
	var k = g.plan.units[king.id]
	_expect(Vector2i(k.x, k.y) == town, "clicking the town's roofs did not move the chosen king")
	# walk the king out, then click his head
	g.select_tile(town)
	await _frames(5)
	var xy := Turn._xy(g.reach.keys()[0])
	g.tap_tile(Vector2i(xy[0], xy[1]))
	await _frames(40)
	k = g.plan.units[king.id]
	var at := Vector2i(k.x, k.y)
	g.select_tile(Vector2i(-1, -1))
	await _frames(3)
	for dy in [-10.0, -20.0, -30.0]:
		await _click_world(g.map.to_px(at) + Vector2(0, dy))
		_expect(g.selected_tile == at, "a click %d px above the king's feet chooses the king's tile (got %s)" % [dy, g.selected_tile])
	# the outline under the pointer follows the same choice
	g._update_hover(g.rig.get_canvas_transform() * (g.map.to_px(at) + Vector2(0, -20)))
	_expect(g._hover.visible and g._hover.position == g.map.to_px(at), "the hover outline sits on the king's tile")
	# a soldier still walking over a tile does not take the tap meant for that tile
	var walker: UnitView2D = g.units[king.id]
	var stand := walker.position
	var passing: Vector2 = g.map.to_px(at) + Vector2(400, 0)
	walker.position = passing
	_expect(g.pick_tile(passing + Vector2(0, -20)) != at, "a tap where a walking soldier passes is not a tap on him")
	_expect(g.pick_tile(stand + Vector2(0, -20)) == at, "a walking soldier is picked where he is going")
	walker.position = stand
	# the clear air beside the towers belongs to the tiles behind the town
	var box: Rect2 = g.map.town_rect(town)
	var solid := 0
	var clear := 0
	for iy in 20:
		for ix in 20:
			if g.map.town_shows(town, box.position + box.size * Vector2(ix + 0.5, iy + 0.5) / 20.0):
				solid += 1
			else:
				clear += 1
	print("town picture: %d solid, %d clear of 400" % [solid, clear])
	_expect(solid > 150 and clear > 10, "only the drawn part of the town takes a tap")
	# an empty tile far from towns and soldiers is still chosen by its diamond
	var far := Vector2i(-1, -1)
	for t in g.plan.tiles:
		var c := Vector2i(t.x, t.y)
		if g.explored(c) and Rules.unit_at(g.plan, c.x, c.y) == null and Rules.city_at(g.plan, c.x, c.y) == null and c.distance_to(at) > 3 and c.distance_to(town) > 3:
			far = c
			break
	if far.x >= 0:
		_expect(g.pick_tile(g.map.to_px(far)) == far, "an empty tile is chosen by its diamond")
	# a greyed soldier button says why when clicked
	g.select_tile(town)
	await _frames(10)
	var grey := _grey_button(g._ui)
	if grey != null:
		g.say("")
		var p: Vector2 = get_viewport().get_final_transform() * grey.get_global_rect().get_center()
		await _click_screen(p)
		_expect(g._toast.text != "", "a click on a greyed order button says why")
	else:
		print("note: no greyed order button on this map")
	print("RESULT ", "OK" if bad == 0 else "FAIL")
	get_tree().quit(0 if bad == 0 else 1)


func _expect(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		bad += 1


func _grey_button(n: Node) -> BaseButton:
	for c in n.get_children():
		if c is BaseButton and c.is_visible_in_tree() and c.disabled and c.get_signal_connection_list("gui_input").size() > 0:
			return c
		var r = _grey_button(c)
		if r != null:
			return r
	return null


func _click_world(w: Vector2) -> void:
	await _click_screen(get_viewport().get_final_transform() * (g.rig.get_canvas_transform() * w))


func _click_screen(p: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	Input.parse_input_event(m)
	await _frames(2)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = p
		e.global_position = p
		e.pressed = down
		if down:
			e.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(e)
		await _frames(3)
	await _frames(3)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
