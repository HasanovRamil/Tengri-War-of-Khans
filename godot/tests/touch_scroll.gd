extends Node
## A finger on a phone, sent as real touch events (which Godot also turns into mouse events, as on
## Android): the map must follow the finger 1:1, a tap must count once, and every list must scroll
## wherever the finger lands on it, also on a button or a card.
## godot --path godot --rendering-driver opengl3 res://tests/touch_scroll.tscn
var fails := 0
var taps := 0


func _ready() -> void:
	# ScrollContainer only drags where the device says it has a touchscreen
	Input.emulate_touch_from_mouse = true
	get_window().size = Vector2i(540, 1170)
	await _frames(10)
	await _menus()
	await _game()
	print("TOUCH RESULT: %d failed" % fails)
	get_tree().quit(1 if fails else 0)


func _menus() -> void:
	for scene in ["setup", "store", "rulers"]:
		if not ResourceLoader.exists("res://scenes/%s.tscn" % scene):
			continue
		var s: Node = load("res://scenes/%s.tscn" % scene).instantiate()
		add_child(s)
		if s is Control:
			s.set_anchors_preset(Control.PRESET_FULL_RECT)
		await _frames(20)
		await _lists(s, scene)
		s.queue_free()
		await _frames(3)


func _game() -> void:
	var g: Node = load("res://scenes/game.tscn").instantiate()
	add_child(g)
	await _frames(30)
	# --- the map follows the finger 1:1
	var mid := get_viewport().get_visible_rect().get_center()
	g.rig.position = g.rig.bounds.get_center()
	await _frames(3)
	var level: float = g.rig.level
	var before: Vector2 = g.rig.position
	await _drag(mid, mid + Vector2(0, -60), 10)
	var moved: float = absf(g.rig.position.y - before.y) * level
	_check(absf(moved - 60.0) < 20.0, "map drag: finger 60 px, map %.0f px" % moved)
	# --- a tap counts once
	g.rig.tapped.connect(func(_w): taps += 1)
	await _touch(mid, true)
	await _frames(2)
	await _touch(mid, false)
	await _frames(3)
	_check(taps == 1, "map tap counted %d times" % taps)
	g.select_tile(Vector2i(-1, -1))
	# --- the sheets and screens in the game
	for c in g.state.cities.values():
		if c.owner == g.ME:
			g.select_tile(Vector2i(c.x, c.y))
	await _frames(15)
	await _lists(g._ui, "game/city")
	for kind in ["research", "diplomacy", "academy", "menu"]:
		g.open_screen(kind)
		await _frames(15)
		await _lists(g._ui, "game/" + kind)
		g.close_screen()
		await _frames(5)
	g._open_turn_order()
	await _frames(5)
	await _lists(g._ui, "game/turn order")


## Drag every list that has more than it shows, from a grid of points on it
func _lists(root: Node, where: String) -> void:
	for sc: ScrollContainer in root.find_children("*", "ScrollContainer", true, false):
		if not is_instance_valid(sc) or not sc.is_visible_in_tree() or sc.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED:
			continue
		var bar := sc.get_v_scroll_bar()
		var room := bar.max_value - bar.page
		if room < 8.0:
			continue
		var rect := sc.get_global_rect().intersection(get_viewport().get_visible_rect())
		var bad := []
		var n := 0
		for fy in [0.3, 0.6, 0.9]:
			for fx in [0.12, 0.35, 0.5, 0.65, 0.88]:
				if not is_instance_valid(sc):
					print("FAIL %s: a drag rebuilt the list" % where)
					fails += 1
					return
				sc.scroll_vertical = 0
				await _frames(1)
				var at := rect.position + rect.size * Vector2(fx, fy)
				await _drag(at, at - Vector2(0, minf(140.0, rect.size.y * 0.28 + 30.0)), 8)
				if not is_instance_valid(sc):
					continue
				n += 1
				if sc.scroll_vertical < 4:
					bad.append("(%.2f,%.2f)" % [fx, fy])
				await _frames(12)
		_check(bad.is_empty(), "%s %s: %d of %d drags did nothing %s" % [where, sc.name, bad.size(), n, " ".join(bad)])


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _drag(from: Vector2, to: Vector2, steps: int) -> void:
	await _touch(from, true)
	var last := from
	for i in steps:
		var p := from.lerp(to, float(i + 1) / steps)
		var e := InputEventScreenDrag.new()
		e.index = 0
		e.position = _px(p)
		e.relative = _px(p) - _px(last)
		last = p
		Input.parse_input_event(e)
		await _frames(1)
	await _touch(to, false)


func _touch(p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = _px(p)
	e.pressed = down
	Input.parse_input_event(e)
	await _frames(1)


func _px(p: Vector2) -> Vector2:
	return get_tree().root.get_final_transform() * p


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
