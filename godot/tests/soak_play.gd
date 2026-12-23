extends Node
## Plays whole games on the real game screen the way a restless person does, and reports every
## script/engine error with the game and round it happened in:
## godot --path godot --rendering-driver opengl3 res://tests/soak_play.tscn
## SOAK_ROUNDS=n limits rounds per game (default 80).
var g: Node
var ctx := "boot"
var errors: Array = []
var rng := RandomNumberGenerator.new()


class Catch extends Logger:
	var owner_node
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, script_backtrace: Array[ScriptBacktrace]) -> void:
		var where := "%s:%d %s" % [file, line, function]
		if script_backtrace.size() > 0:
			where = script_backtrace[0].format(0, 4).strip_edges()
		owner_node.call_deferred("_note", "[%d] %s | %s | %s" % [error_type, code, rationale, where])
	func _log_message(_message: String, _error: bool) -> void:
		pass


func _note(s: String) -> void:
	errors.append("%s :: %s" % [ctx, s])


func _ready() -> void:
	var c := Catch.new()
	c.owner_node = self
	OS.add_logger(c)
	rng.seed = 4242
	# CI machines have no speech engine (libspeechd): asking for voices only prints an engine
	# error there, which this test would count. The voice is not what is being tested here.
	Sfx.voice = false
	# the games here save over the real "continue" game: keep it and put it back at the end
	var had_save := FileAccess.file_exists(App.SAVE)
	var own_save := FileAccess.get_file_as_string(App.SAVE) if had_save else ""
	get_window().size = Vector2i(540, 1170)
	App.seen_once("first_ai_game")
	var max_rounds := int(OS.get_environment("SOAK_ROUNDS")) if OS.get_environment("SOAK_ROUNDS") != "" else 80
	var games := [
		{"name": "ai-pangea-4", "mode": "ai", "humans": 1, "players": 4, "map": "pangea", "size": 16, "diff": "normal"},
		{"name": "ai-archipelago-6", "mode": "ai", "humans": 1, "players": 6, "map": "archipelago", "size": 18, "diff": "hard"},
		{"name": "hotseat-continents-3h", "mode": "hotseat", "humans": 3, "players": 5, "map": "continents", "size": 16, "diff": "easy"},
		{"name": "ai-water-conquest", "mode": "ai", "humans": 1, "players": 4, "map": "waterWorld", "size": 14, "diff": "khan", "win": "conquest"},
	]
	# SOAK_GAME=massive: one game on the largest map (32×32) against 8 computer rivals, with timings and screenshots
	if OS.get_environment("SOAK_GAME") == "massive":
		games = [{"name": "ai-massive-8", "mode": "ai", "humans": 1, "players": 9, "map": OS.get_environment("SOAK_MAP") if OS.get_environment("SOAK_MAP") != "" else "continents", "size": 32, "diff": "hard", "timings": true}]
		if OS.get_environment("SOAK_WIN") != "":
			games[0]["win"] = OS.get_environment("SOAK_WIN")
	for gi in games.size():
		await _play_game(gi, games[gi], max_rounds)
	if had_save:
		var f := FileAccess.open(App.SAVE, FileAccess.WRITE)
		f.store_string(own_save)
		f.close()
	else:
		App.clear_save()
	print("\n===== SOAK RESULT: %d errors =====" % errors.size())
	var seen := {}
	for e in errors:
		var key: String = e.split(" :: ")[1]
		if seen.has(key):
			seen[key].n += 1
		else:
			seen[key] = {"n": 1, "first": e}
	for k in seen:
		print("x%d  %s" % [seen[k].n, seen[k].first])
	get_tree().quit(1 if errors.size() else 0)


func _play_game(gi: int, cfg: Dictionary, max_rounds: int) -> void:
	ctx = "%s setup" % cfg.name
	var civs: Array = Data.civ_ids.duplicate()
	civs.shuffle()
	var players := []
	for i in cfg.players:
		var human: bool = i < cfg.humans
		players.append({"civId": civs[i], "isAI": not human, "name": "P%d" % i, "ruler": randi() % 3})
	var opts := {"seed": 1000 + gi * 77, "size": cfg.size, "mapType": cfg.map, "difficulty": cfg.diff, "players": players}
	if cfg.has("win"):
		opts.winMode = cfg.win
	App.pending = {"opts": opts, "mode": cfg.mode, "tutorial": false}
	await _load_game()
	for r in max_rounds:
		if g.state.over:
			break
		ctx = "%s round %d" % [cfg.name, int(g.state.round)]
		for _h in cfg.humans:
			if g.state.over:
				break
			await _play_round()
			# one phone: tap "Hazıram" on the cover
			var was_me: String = g.ME
			g.end_turn()
			await _frames(3)
			if cfg.mode == "hotseat" and g._cover != null:
				_press_text(g._cover, "Hazıram")
				await _frames(3)
			if g.ME != was_me and not g.busy:
				continue
		# wait for the computer and the replay
		var t0 := Time.get_ticks_msec()
		var slow_frames := 0
		var worst_frame := 0
		var last := Time.get_ticks_msec()
		while g._thread != null and Time.get_ticks_msec() - t0 < 120000:
			await _frames(1)
			var now := Time.get_ticks_msec()
			worst_frame = maxi(worst_frame, now - last)
			if now - last > 100:
				slow_frames += 1
			last = now
		if Time.get_ticks_msec() - t0 >= 120000:
			_note("the computer's turn took over 2 minutes")
		if cfg.get("timings", false):
			print("round %d: turn %d ms, worst frame while waiting %d ms (%d frames >100 ms), memory %d MB, textures %d MB, objects %d, nodes %d, units %d, cities %d" % [int(g.state.round), Time.get_ticks_msec() - t0, worst_frame, slow_frames, int(OS.get_static_memory_usage() / 1048576), int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576), int(Performance.get_monitor(Performance.OBJECT_COUNT)), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), g.state.units.size(), g.state.cities.size()])
			if OS.get_environment("SOAK_SIZES") == "1" and int(g.state.round) % 4 == 0:
				_sizes(g, "game")
				for c in g.get_children():
					_sizes(c, "game/" + c.name)
			if int(g.state.round) % 15 == 1:
				await RenderingServer.frame_post_draw
				var root := OS.get_environment("TEMP").replace("\\", "/") if OS.get_name() == "Windows" else "/tmp"
				DirAccess.make_dir_recursive_absolute(root.path_join("godot_soak"))
				get_viewport().get_texture().get_image().save_png(root.path_join("godot_soak/round_%d.png" % int(g.state.round)))
		if cfg.mode == "hotseat" and g._cover != null:
			await _frames(2)
			_press_text(g._cover, "Hazıram")
		await _frames(2)
		if rng.randf() < 0.3:
			# watch the whole replay sometimes
			var t1 := Time.get_ticks_msec()
			while g.busy and Time.get_ticks_msec() - t1 < 60000:
				await _frames(1)
		g.skip_replay()
		await _frames(3)
		# "Sona qədər izlə": the next round starts by itself 0.8 s after the last one, so on a slow machine
		# it may already be running here. Busy with nothing running is still an error
		var next_runs: bool = g._watching and (g._thread != null or g._replay_final.size() > 0)
		if g.busy and not next_runs:
			_note("still busy after the round ended")
		_check_state(g.state)
		# every person lost: the defeat sheet must be up once; then watch the rest
		if g.get("_shown_out") and not g.get("_watching"):
			if g._screen == null:
				_note("defeat sheet missing")
			else:
				await _frames(3)
				await RenderingServer.frame_post_draw
				var droot := OS.get_environment("TEMP").replace("\\", "/") if OS.get_name() == "Windows" else "/tmp"
				DirAccess.make_dir_recursive_absolute(droot.path_join("godot_soak"))
				get_viewport().get_texture().get_image().save_png(droot.path_join("godot_soak/defeat_%d.png" % int(g.state.round)))
				print("defeated at round %d" % int(g.state.round))
				_press_text(g._screen, "Sona qədər izlə")
				await _frames(3)
		# save and load again now and then, as a player who closes the app
		if r % 17 == 9 and cfg.mode != "online":
			ctx = "%s reload after round %d" % [cfg.name, int(g.state.round)]
			g._save()
			var sv = App.load_save()
			if sv == null:
				_note("save could not be loaded")
			else:
				App.pending = {"save": sv}
				await _load_game()
				if cfg.mode == "hotseat" and g._cover != null:
					_press_text(g._cover, "Hazıram")
					await _frames(2)
	ctx = "%s end" % cfg.name
	print("%s: played to round %d, over=%s, winner=%s, errors so far %d" % [cfg.name, int(g.state.round), str(g.state.over), str(g.state.get("winner")), errors.size()])
	await _frames(30)
	g.queue_free()
	await _frames(5)


func _load_game() -> void:
	if g != null:
		g.queue_free()
		await _frames(2)
	g = load("res://scenes/game.tscn").instantiate()
	add_child(g)
	await _frames(15)


## The plan of a person: the computer's own orders, plus poking around the screens
func _play_round() -> void:
	var me: String = g.ME
	var os: Array = AI.plan(g.state, me)
	for o in os:
		if rng.randf() < 0.9:
			g.order(o)
	if g.orders.size() and rng.randf() < 0.2:
		g.undo()
	await _frames(2)
	# tap tiles: own towns, own units, random tiles; press buttons in the panel that opens
	var taps := []
	for c in Rules.cities_of(g.plan, me):
		taps.append(Vector2i(c.x, c.y))
	for id in g.plan.units:
		var u = g.plan.units[id]
		if u.owner == me and rng.randf() < 0.4:
			taps.append(Vector2i(u.x, u.y))
	for i in 4:
		taps.append(Vector2i(rng.randi() % int(g.plan.width), rng.randi() % int(g.plan.height)))
	taps.shuffle()
	for c in taps.slice(0, 8):
		g.tap_tile(c)
		await _frames(1)
		if g._sheet != null and g._sheet.visible and rng.randf() < 0.6:
			await _monkey(g._sheet, 2)
		if rng.randf() < 0.3 and g.reach.size():
			var k = g.reach.keys()[rng.randi() % g.reach.size()]
			var xy := Turn._xy(k)
			g.tap_tile(Vector2i(xy[0], xy[1]))
			await _frames(1)
	g.select_tile(Vector2i(-1, -1))
	# the screens
	for kind in ["research", "diplomacy"]:
		if rng.randf() < 0.5:
			g.open_screen(kind)
			await _frames(2)
			await _monkey(g._screen, 3)
			g.close_screen()
			await _frames(1)
	if rng.randf() < 0.2:
		g._open_turn_order()
		await _frames(2)
	_close_popups()
	await _frames(1)


## buttons that leave the game screen (main menu, settings, account, shop)
const AVOID := ["Əsas menyu", "Ana ekran", "Ayarlar", "Oyundan çıx", "Hesab", "Onlayn", "Mağaza"]


func _monkey(root: Node, n: int) -> void:
	for i in n:
		if root == null or not is_instance_valid(root):
			return
		var bs: Array = []
		_buttons(root, bs)
		if bs.is_empty():
			return
		var b: BaseButton = bs[rng.randi() % bs.size()]
		b.pressed.emit()
		await _frames(2)
		# a confirmation that came up: say yes half the time
		for d in _dialogs():
			if rng.randf() < 0.5:
				var ds: Array = []
				_buttons(d, ds)
				if ds.size():
					ds[0].pressed.emit()
					await _frames(1)


func _buttons(n: Node, out: Array) -> void:
	if n is CanvasItem and not n.is_visible_in_tree():
		return
	if n is BaseButton and not n.disabled:
		# icon buttons ("Oyundan çıx" on the home screen) carry their name in the tooltip
		var t: String = (n.text if n is Button else "") + " " + n.tooltip_text
		var bad := false
		for a in AVOID:
			# the texts are in the player's language
			if t.findn(a) >= 0 or t.findn(I18n.t(a)) >= 0:
				bad = true
		if not bad:
			out.append(n)
	for c in n.get_children():
		_buttons(c, out)


func _dialogs() -> Array:
	var out := []
	if g == null or g._ui == null:
		return out
	for c in g._ui.get_children():
		if c is Control and c.visible and c != g._sheet and c != g._screen and c.name.findn("dialog") >= 0:
			out.append(c)
	return out


func _close_popups() -> void:
	if g._screen != null:
		g.close_screen()


func _press_text(root: Node, text: String) -> void:
	var bs: Array = []
	_buttons(root, bs)
	for b in bs:
		if b is Button and b.text.findn(I18n.t(text)) >= 0:
			b.pressed.emit()
			return


func _check_state(s: Dictionary) -> void:
	var pos := {}
	for id in s.units:
		var u: Dictionary = s.units[id]
		var k := "%d,%d" % [u.x, u.y]
		if pos.has(k):
			_note("two units on %s (%s, %s)" % [k, pos[k], id])
		pos[k] = id
		if float(u.hp) <= 0:
			_note("dead unit %s still on the map" % id)
	for p in s.players:
		for r in ["food", "wood", "stone", "gold"]:
			if p.resources.has(r) and float(p.resources[r]) < 0:
				_note("%s has negative %s: %s" % [p.id, r, str(p.resources[r])])


## The biggest Dictionary/Array members of a node (to find what keeps memory)
func _sizes(n: Node, tag: String) -> void:
	var out := []
	for pr in n.get_property_list():
		if pr.type == TYPE_DICTIONARY or pr.type == TYPE_ARRAY or pr.type >= TYPE_PACKED_BYTE_ARRAY:
			var v = n.get(pr.name)
			if v == null:
				continue
			var sz := 0
			if v is Dictionary or v is Array:
				sz = v.size()
			out.append([sz, pr.name])
	out.sort()
	out.reverse()
	print("  %s: %s" % [tag, str(out.slice(0, 8))])
	for c in n.get_children():
		if c.get_child_count() > 50:
			print("  %s/%s has %d children" % [tag, c.name, c.get_child_count()])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
