extends Node
## Leaving the game while the computers are still thinking (the worker thread runs) must not crash.
## Two ways out: the screen freed straight away (only _exit_tree can save it), and the menu's "Əsas menyu".
## Without the fix the thread runs on with a freed game: "Thread destroyed without its completion", then a crash.

var fails := []


func _ready() -> void:
	App.seen_once("first_ai_game")
	await _frames(2)
	# 1) the screen is freed while the computers think
	var g := await _start_game()
	g.end_turn()
	_check(g._thread != null and g._thread.is_alive(), "1: the computers are thinking after end_turn")
	var t: Thread = g._thread
	g.queue_free()
	await _frames(2)
	_check(not t.is_started(), "1: the freed screen waited for the computers' thread")
	_join(t)
	await _frames(30)
	# 2) "Əsas menyu" while the computers think: the game waits for them, then goes home
	g = await _start_game()
	g.end_turn()
	_check(g._thread != null and g._thread.is_alive(), "2: the computers are thinking after end_turn")
	t = g._thread
	g._leave("home")
	g._leave("home") # a second press while waiting changes nothing
	var waited := 0
	while is_instance_valid(g) and waited < 1200:
		await get_tree().process_frame
		waited += 1
	_check(not is_instance_valid(g), "2: the game screen closed after the computers finished")
	_check(get_tree().current_scene != null and get_tree().current_scene.scene_file_path.ends_with("home.tscn"), "2: the home screen is open")
	_check(not t.is_started(), "2: the game waited for the computers' thread")
	_join(t)
	await _frames(30)
	for f in fails:
		print("leave_mid_round FAIL: ", f)
	print("leave_mid_round: ", "all ok" if fails.is_empty() else "%d failed" % fails.size())
	get_tree().quit(1 if fails.size() else 0)


## A 9-player game on a 24x24 map, put in as the current scene so App.go replaces it and not this test
func _start_game() -> Node:
	var players := []
	for i in 9:
		players.append({"civId": Data.civ_ids[i % Data.civ_ids.size()], "isAI": i > 0, "name": "P%d" % i})
	App.pending = {"opts": {"seed": 4242, "size": 24, "mapType": "continents", "difficulty": "hard", "players": players}, "mode": "ai", "tutorial": false}
	var g: Node = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(g)
	get_tree().current_scene = g
	await _frames(15)
	g.close_screen()
	await _frames(2)
	return g


## Without the fix the thread is never waited on: wait here, so the test itself ends cleanly
func _join(t: Thread) -> void:
	if t.is_started():
		t.wait_to_finish()


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails.append(what)


func _frames(n: int) -> void:
	for k in n:
		await get_tree().process_frame
