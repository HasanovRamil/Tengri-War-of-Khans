extends "res://tests/touch_scroll.gd"
## Phones: the soldiers of a city stand in one row that slides left and right under a finger (also one that
## starts on a card), without training anybody; the arrow slides it too, and the place is kept after an order.
## xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/card_row.tscn


func _ready() -> void:
	Input.emulate_touch_from_mouse = true
	get_window().size = Vector2i(720, 1560)
	App.pending = {"mode": "ai", "opts": {"seed": 4242, "size": 16, "mapType": "pangea", "difficulty": "normal", "players": [
		{"civId": "timurid", "isAI": false, "name": "Sən", "ruler": 2}, {"civId": "rome", "isAI": true, "ruler": 1}]}}
	var g: Node = load("res://scenes/game.tscn").instantiate()
	add_child(g)
	await _frames(20)
	for c in g._ui.get_children():
		if c is OrderDraw:
			c.queue_free()
	var s: Dictionary = g.state
	var me: Dictionary = Rules.player(s, g.ME)
	me.resources = {"food": 90, "wood": 90, "stone": 90, "gold": 90}
	me.techs.append_array(["smithing", "horsemanship", "archery"])
	var home: Dictionary = Rules.cities_of(s, g.ME)[0]
	home.level = 4
	var n := 0
	for t in s.tiles:
		if n < 2 and t.get("ownerCity") == home.id and not t.get("cityId") and Rules.unit_at(s, t.x, t.y) == null:
			t.terrain = "field"
			t.erase("resource")
			t.building = {"type": "barracks", "growIn": 0, "worked": false, "level": 2}
			n += 1
	g.plan = Turn.clone(s)
	g._redraw()
	g.select_tile(Vector2i(int(home.x), int(home.y)))
	await _frames(12)
	var sc := g._ui.find_child("CardScroll", true, false) as ScrollContainer
	var bar := sc.get_h_scroll_bar()
	_check(bar.max_value - bar.page > 50.0, "more cards than fit (%d px wide row, %d in view)" % [bar.max_value, bar.page])
	_check(g._ui.find_child("CardsRight", true, false).visible and not g._ui.find_child("CardsLeft", true, false).visible, "the arrow stands only where more cards wait")
	await _shot("1")
	var r := sc.get_global_rect()
	var had: int = g.orders.size()
	await _drag(r.position + Vector2(400, 60), r.position + Vector2(180, 64), 10)
	await _frames(20)
	_check(sc.scroll_horizontal > 100, "a finger on a card slides the row (%d px)" % sc.scroll_horizontal)
	_check(g.orders.size() == had, "sliding trains nobody")
	_check(g._ui.find_child("CardsLeft", true, false).visible, "and back: the left arrow")
	await _shot("2")
	var at := sc.scroll_horizontal
	var card: Button = null
	for b in sc.find_children("*", "Button", true, false):
		if not b.disabled and r.encloses(b.get_global_rect()) and b.get_global_rect().position.x > r.position.x + 100:
			card = b
			break
	var p := card.get_global_rect().get_center()
	await _touch(p, true)
	await _frames(2)
	await _touch(p, false)
	await _frames(15)
	_check(g.orders.size() == had + 1, "a tap on a card trains one soldier")
	sc = g._ui.find_child("CardScroll", true, false)
	_check(absi(sc.scroll_horizontal - at) < 12, "the row stays where it was after the order (%d, %d)" % [at, sc.scroll_horizontal])
	sc.scroll_horizontal = 0
	await _frames(3)
	(g._ui.find_child("CardsRight", true, false) as Button).pressed.emit()
	await get_tree().create_timer(0.5).timeout
	_check(sc.scroll_horizontal > 100, "a tap on the arrow slides on")
	print("CARD ROW: %d failed" % fails)
	get_tree().quit(1 if fails else 0)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/cards_%s.png" % name)
