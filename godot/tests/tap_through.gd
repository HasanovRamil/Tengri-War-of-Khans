extends Node
## A finger tap on a town-panel button must not also tap the tile behind the panel
## (the panel rebuilds under the finger, so the release used to reach the map):
## godot --headless --path godot res://tests/tap_through.tscn  → "RESULT OK"
var g: Node

func _ready() -> void:
	get_window().size = Vector2i(540, 1170)
	g = load("res://scenes/game.tscn").instantiate()
	add_child(g)
	await _frames(20)
	var cap: Dictionary = Rules.cities_of(g.plan, "p0")[0]
	# move king off
	for id in g.plan.units:
		var u = g.plan.units[id]
		if u.owner == "p0" and u.type == "king":
			g.select_tile(Vector2i(u.x, u.y))
	await _frames(5)
	var xy := Turn._xy(g.reach.keys()[0])
	g.tap_tile(Vector2i(xy[0], xy[1]))
	await _frames(10)
	# open the town with a real finger tap, as a player does
	var cw: Vector2 = g.map.to_global(g.map.to_px(Vector2i(cap.x, cap.y)))
	var cs: Vector2 = get_viewport().get_final_transform() * (g.rig.get_canvas_transform() * cw)
	_touch(cs, true)
	await _frames(2)
	_touch(cs, false)
	await _frames(10)
	print("town open: ", g.selected_tile, " city ", Vector2i(cap.x, cap.y))
	# the button's text is in the player's language (it was found by its English text before)
	var b: Button = _find(g, I18n.t("Kəndli"))
	if b == null:
		print("RESULT FAIL: no villager button in the town panel")
		get_tree().quit(1)
		return
	var before: Vector2i = g.selected_tile
	var p: Vector2 = b.get_global_rect().get_center()
	# to window coords
	var wp: Vector2 = get_viewport().get_final_transform() * p
	var taps := [0]
	g.rig.tapped.connect(func(_w): taps[0] += 1)
	_touch(wp, true)
	await _frames(3)
	_touch(wp, false)
	await _frames(10)
	print("RESULT ", "OK" if taps[0] == 0 else "TAP-THROUGH", " sel after: ", g.selected_tile, " sheet: ", _texts(g._sheet_body).slice(0, 4))
	get_tree().quit(0 if taps[0] == 0 else 1)

func _touch(p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = p
	e.pressed = down
	Input.parse_input_event(e)

func _find(n: Node, t: String) -> Button:
	for c in n.get_children():
		if c is Button and c.visible and (t in c.text or _texts(c).has(t)):
			return c
		var r = _find(c, t)
		if r: return r
	return null

func _texts(n: Node) -> Array:
	var out := []
	for c in n.get_children():
		if c is Label: out.append(c.text)
		out.append_array(_texts(c))
	return out

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
