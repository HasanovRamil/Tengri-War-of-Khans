extends Node
## A choice on the game set-up page (a map type, a game type...) redraws the whole page: the page
## must stay where the player had scrolled to (it jumped back to the top after every tap).
## xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/setup_scroll.tscn  → "RESULT OK"
## The page also redraws itself when the store's answer comes back from the server (Store.changed); that moment
## depends on the network, so the test stops the page listening to the store, and looks the scroll box up again
## after every wait.
func _ready() -> void:
	get_window().size = Vector2i(540, 1170)
	var s: Node = load("res://scenes/setup.tscn").instantiate()
	add_child(s)
	# only the page's own redraws are measured here: the store's answers from the server (the market, the account)
	# redraw the page at a moment the network decides, so this page stops listening to them for the test
	if Store.changed.is_connected(s._on_store_changed):
		Store.changed.disconnect(s._on_store_changed)
	if Store.message.is_connected(s._on_store_message):
		Store.message.disconnect(s._on_store_message)
	await _frames(20)
	var sc := s.find_child("PageScroll", true, false) as ScrollContainer
	var most := int(sc.get_v_scroll_bar().max_value - sc.size.y)
	var want := mini(400, most - 10)
	sc.scroll_vertical = want
	await _frames(3)
	var at := _scroll(s).scroll_vertical
	# what a pill does: change the value, then redraw the page
	s.map_type = "archipelago"
	s._build()
	await _frames(6)
	sc = _scroll(s)
	var ok := at > 0 and absi(sc.scroll_vertical - at) <= 2
	print("scrolled ", at, " after the redraw ", sc.scroll_vertical)
	# moving to the next step starts at the top
	s.step = 1
	s._build()
	await _frames(6)
	sc = _scroll(s)
	var top := sc.scroll_vertical == 0
	print("next step starts at ", sc.scroll_vertical)
	print("RESULT ", "OK" if ok and top else "FAIL")
	get_tree().quit(0 if ok and top else 1)


func _scroll(s: Node) -> ScrollContainer:
	return s.find_child("PageScroll", true, false) as ScrollContainer


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
