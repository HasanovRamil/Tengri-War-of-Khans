extends Node
## Leaving the game by mistake must not lose this round's orders (game against the computer, one phone).
## 1) an order, then the app goes to the background at once (before the 1.5 s save timer): back in the game, it is there
## 2) "Geri" (undo) is saved too: the order taken back does not come back
## 3) one phone: the second person's orders and the first person's finished plan both come back
## 4) leaving while the computers play the round: the round is not counted twice for the achievements

var fails := []


func _ready() -> void:
	App.seen_once("first_ai_game")
	App.clear_save()
	await _frames(2)
	# 1) background right after the order
	var g := await _open({"opts": _opts(false), "mode": "ai", "tutorial": false})
	var want := _two_orders(g)
	_check(g.orders.size() == 2, "1: two orders given")
	g.propagate_notification(NOTIFICATION_APPLICATION_PAUSED)
	await _close(g)
	g = await _open({"save": App.load_save()})
	_check(g.orders.size() == 2 and JSON.stringify(g.orders) == JSON.stringify(want), "1: both orders back after leaving")
	_check(JSON.stringify(g.plan) == JSON.stringify(_planned(g, want)), "1: the map shows them (the plan)")
	# 2) undo, then the screen is closed straight away
	g.undo()
	_check(g.orders.size() == 1, "2: one order taken back")
	await _close(g)
	g = await _open({"save": App.load_save()})
	_check(g.orders.size() == 1 and JSON.stringify(g.orders[0]) == JSON.stringify(want[0]), "2: the order taken back stays gone")
	await _close(g)
	# 3) one phone, two people
	App.clear_save()
	g = await _open({"opts": _opts(true), "mode": "hotseat", "tutorial": false})
	var first: String = g.ME
	var mine := _two_orders(g)
	g.end_turn() # the phone goes to the second person
	var second: String = g.ME
	_check(second != first, "3: the second person plans now")
	var theirs := _two_orders(g)
	g.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	await _close(g)
	g = await _open({"save": App.load_save()})
	_check(g.ME == second and JSON.stringify(g.orders) == JSON.stringify(theirs), "3: the second person's orders are back")
	_check(JSON.stringify(g.pending_orders.get(first, [])) == JSON.stringify(mine), "3: the first person's finished plan is kept")
	await _close(g)
	# 4) leaving while the round is played
	App.clear_save()
	g = await _open({"opts": _opts(false), "mode": "ai", "tutorial": false})
	_two_orders(g)
	g.end_turn()
	_check(g._thread != null, "4: the computers are thinking")
	g._save() # e.g. the app goes to the background now
	var sv = App.load_save()
	_check(sv.record.orders.size() == 0 and sv.orders.size() == 2 and int(sv.state.round) == 1, "4: the save made at 'Turu bitir' stands (round not counted yet)")
	while g._thread != null:
		await get_tree().process_frame
	# the round is played, its replay runs: a save now is the next round, without orders
	g._save()
	sv = App.load_save()
	_check(int(sv.state.round) == 2 and sv.orders.is_empty() and sv.record.orders.size() == 1, "4: during the replay the next round is saved, counted once")
	await _close(g)
	App.clear_save()
	for f in fails:
		print("keep_orders FAIL: ", f)
	print("keep_orders: ", "all ok" if fails.is_empty() else "%d failed" % fails.size())
	get_tree().quit(1 if fails.size() else 0)


func _opts(two_people: bool) -> Dictionary:
	var players := [{"civId": "gokturk", "isAI": false, "name": "A"}]
	if two_people:
		players.append({"civId": "rome", "isAI": false, "name": "B"})
	players.append({"civId": "persia", "isAI": true, "ruler": 0})
	return {"seed": 777, "size": 12, "mapType": "pangea", "difficulty": "easy", "players": players}


## Two orders that always work in round 1: research, and a villager in the capital
func _two_orders(g: Node) -> Array:
	var me := Rules.player(g.plan, g.ME)
	g.order({"kind": "research", "techId": Rules.available_techs(me)[0]})
	for c in Rules.cities_of(g.plan, g.ME):
		if c.isCapital:
			g.order({"kind": "trainVillager", "cityId": c.id})
	return g.orders.duplicate(true)


func _planned(g: Node, list: Array) -> Dictionary:
	var p: Dictionary = g._fresh_plan()
	for o in list:
		Turn.apply_order(p, Rules.player(p, g.ME), o, [])
	return p


func _open(pending: Dictionary) -> Node:
	App.pending = pending
	var g: Node = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(g)
	get_tree().current_scene = g
	await _frames(10)
	g.close_screen()
	for c in g._ui.get_children():
		if c == g._cover:
			c.queue_free()
	await _frames(2)
	return g


func _close(g: Node) -> void:
	g.queue_free()
	await _frames(3)


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails.append(what)


func _frames(n: int) -> void:
	for k in n:
		await get_tree().process_frame
