extends SceneTree
## Headless checks: godot --headless --path godot -s res://tests/run_tests.gd
## Exits with code 1 if anything fails.

var failed := 0
var checks := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failed += 1


func _initialize() -> void:
	await process_frame
	_grid()
	_pathing()
	_fx()
	_achievements()
	# a check section that crashed never reaches its checks: treat a short run as a failure
	const EXPECTED := 17
	if checks < EXPECTED:
		print("FAIL only %d of %d checks ran (a section crashed)" % [checks, EXPECTED])
		failed += 1
	print("%d FAILED" % failed if failed else "all %d godot checks ok" % checks)
	quit(1 if failed else 0)


func _grid() -> void:
	var g := TileGrid.new(18, 18)
	check(g.neighbors(Vector2i(0, 0)).size() == 3 and g.neighbors(Vector2i(5, 5)).size() == 8, "square grid: 8 neighbours inside, 3 in a corner (Polytopia rules)")
	check(g.distance(Vector2i(0, 0), Vector2i(3, 2)) == 3, "diagonal steps count as one")
	for c in [Vector2i(0, 0), Vector2i(17, 17), Vector2i(4, 11)]:
		check(g.from_world(g.to_world(c)) == c, "tile %s -> world -> tile round trip" % c)


func _pathing() -> void:
	var g := TileGrid.new(5, 5)
	var terrain := func(c: Vector2i) -> String: return "water" if c.x == 2 and c.y < 4 else ("mountain" if c == Vector2i(1, 1) else "field")
	var nobody := func(_c: Vector2i) -> bool: return false
	var r := Pathing.reach(g, Vector2i(0, 0), "rider", terrain, nobody)
	check(r.has(Vector2i(1, 2)) and not r.has(Vector2i(1, 1)) and not r.has(Vector2i(2, 0)), "rider: 2 steps, not onto mountain or water")
	check(Pathing.path_to(r, Vector2i(0, 0), Vector2i(1, 2)).size() == 2, "path is walked tile by tile")
	var w := Pathing.reach(g, Vector2i(0, 0), "warrior", terrain, func(c: Vector2i) -> bool: return c == Vector2i(1, 0))
	check(not w.has(Vector2i(1, 0)) and w.has(Vector2i(0, 1)), "cannot walk onto another unit")
	var boat := Pathing.reach(g, Vector2i(2, 0), "boat", terrain, nobody)
	check(boat.has(Vector2i(2, 2)) and not boat.has(Vector2i(1, 0)), "boats stay on water")


func _fx() -> void:
	var fx: Node = root.get_node("FxPool")
	var settings: Node = root.get_node("Settings")
	settings.set_quality(0)
	for i in 50:
		fx.footstep(Vector3.ZERO, "field")
	check(fx.live_count() <= fx.limit() and fx.limit() == 8, "low quality: at most %d live effects after 50 footsteps (%d)" % [fx.limit(), fx.live_count()])
	check(fx.get_child_count() == fx.POOL_SIZE, "no new nodes are made during play (pool of %d)" % fx.POOL_SIZE)
	settings.set_quality(2)

## The achievement tables and rules as the app reads them (the counting itself: tests/conformance.gd)
func _achievements() -> void:
	var d := Achievements.data()
	check(d.achievements.size() >= 250 and d.categories.size() == 15, "achievements: %d in %d sections" % [d.achievements.size(), d.categories.size()])
	var k := Achievements.by_id("kills_25")
	check(Achievements.describe(k, "en").contains("25") and not Achievements.describe(k, "az").contains("{n}"), "a description carries its target")
	check(Achievements.text(k.name, "xx") == Achievements.text(k.name, "az"), "an unknown language falls back to Azerbaijani")
	check(Achievements.evaluate({"kills": 25}, ["kills_1"]).has("kills_25") and not Achievements.evaluate({"kills": 24}, []).has("kills_25"), "unlocks at the target, not before")
	check(Achievements.evaluate({"kills": 25}, ["kills_1", "kills_5", "kills_25"]).is_empty(), "nothing is unlocked twice")
	var every := true
	for a in d.achievements:
		for r in a.rewards:
			if not r in ["medal", "badge", "title"]:
				every = false
	check(every, "rewards are only medals, badges and titles (no gameplay advantage)")
