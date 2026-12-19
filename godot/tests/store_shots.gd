extends Node
## Desktop + portrait smoke test for every ruler for real money (RulerStore, from the store's Krallar tab).
## xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/store_shots.tscn
var OUT := _tmp_dir("godot_store")


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_window().size = Vector2i(1280, 800)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await _frames(3)
	App.go("rulers")
	await _frames(15)
	var store = get_tree().current_scene
	if not store is RulerStore:
		_fail("rulers scene did not open")
		return
	store._filter = "america"
	var americas: Array = store._filtered_civs()
	if americas.size() != 2 or not americas.has("inca") or not americas.has("aztec"):
		_fail("Americas filter must include Inca and Aztec")
		return
	store._filter = "all"
	store._build()
	await _frames(4)
	if not _check_grid(store, 2):
		return
	await _shot("desktop")

	# A resize must rebuild the layout without losing the store screen.
	get_window().size = Vector2i(900, 1400)
	await _frames(15)
	store = get_tree().current_scene
	if not store is RulerStore or not _check_grid(store, 2):
		_fail("store did not adapt to portrait size")
		return
	await _shot("portrait")

	# Check a common narrow phone viewport as well as a large portrait tablet.
	get_window().size = Vector2i(390, 844)
	await _frames(15)
	store = get_tree().current_scene
	if not store is RulerStore or not _check_grid(store, 2):
		_fail("store did not adapt to narrow phone size")
		return
	await _shot("phone")

	# A state whose three rulers are all yours leaves the store; one partly owned stays.
	var saved_owned: Array = Store.owned.duplicate()
	var saved_premium: bool = Store.premium
	Store.premium = false
	Store.owned = ["rome:1", "rome:2", "rome:3", "ottoman:1"]
	store._build()
	await _frames(4)
	var left: Array = store._filtered_civs()
	if left.has("rome") or not left.has("ottoman") or not left.has("mamluk"):
		_fail("the store must hide only states whose three rulers are all owned")
		return
	if not _check_grid(store, 2):
		return

	# The state pick lists only owned states (free ones + bought), with the way to the store below.
	for wide in [false, true]:
		get_window().size = Vector2i(1280, 800) if wide else Vector2i(390, 844)
		await _frames(6)
		Setup.mode = "ai"
		App.go("setup")
		await _frames(10)
		var st = get_tree().current_scene
		st.step = 1
		st._build()
		await _frames(8)
		var mine: Array = Setup.owned_civs()
		var expected: Array = (Store.data.freeLevel1 as Array) + ["rome", "ottoman"]
		if mine.size() != expected.size() or not mine.all(func(c): return expected.has(c)):
			_fail("owned states %s, expected %s" % [mine, expected])
			return
		# the player picks a ruler (the state comes with it): one card per owned ruler
		var grid := st.find_child("RulerGrid", true, false) as GridContainer
		var want := 0
		for c in mine:
			want += Store.owned_rulers(c).size()
		if grid == null or grid.get_child_count() != want:
			_fail("ruler pick shows %d cards, owns %d rulers" % [grid.get_child_count() if grid != null else -1, want])
			return
		var btn := st.find_child("StoreButton", true, false) as Button
		if btn == null:
			_fail("the state pick has no way to the store")
			return
		await _shot("setup_" + ("desktop" if wide else "phone"))
		var psc := st.find_child("PageScroll", true, false) as ScrollContainer
		if psc != null:
			psc.scroll_vertical = 100000
			await _frames(4)
			await _shot("setup_" + ("desktop" if wide else "phone") + "_bottom")
		if wide:
			# the store and back: the page comes back where it was
			st.sel = "rome"
			btn.pressed.emit()
			await _frames(10)
			if not get_tree().current_scene is StoreScreen:
				_fail("the store button did not open the store")
				return
			get_tree().current_scene._back()
			await _frames(10)
			st = get_tree().current_scene
			if not st is Setup or st.step != 1 or st.sel != "rome":
				_fail("coming back from the store must return to the state pick")
				return
	Store.owned = saved_owned
	Store.premium = saved_premium
	print("STORE_SMOKE_OK")
	get_tree().quit()


func _check_grid(store: RulerStore, expected_columns: int) -> bool:
	if store._scroll == null or not is_instance_valid(store._scroll):
		_fail("store scroll container is missing")
		return false
	if store._detail_holder == null or store._detail_holder.get_child_count() == 0:
		_fail("ruler detail panel is missing")
		return false
	var margin := store._scroll.get_child(0) as MarginContainer
	if margin == null or margin.get_child_count() == 0:
		_fail("store card holder is missing")
		return false
	var holder := margin.get_child(0) as VBoxContainer
	if holder == null or holder.get_child_count() == 0:
		_fail("store card grid holder is empty")
		return false
	var grid := holder.get_child(0) as GridContainer
	if grid == null or grid.get_child_count() != store._filtered_civs().size():
		_fail("filtered civilization cards do not match the selected filter")
		return false
	if grid.columns != expected_columns:
		_fail("unexpected card columns: %d" % grid.columns)
		return false
	return true


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")


func _fail(reason: String) -> void:
	push_error("STORE_SMOKE_FAILED: " + reason)
	get_tree().quit(1)


## Where screenshots go: /tmp/<name>/ (CI uploads those), the user temp folder on Windows
static func _tmp_dir(name: String) -> String:
	var root := OS.get_environment("TEMP") if OS.get_name() == "Windows" else "/tmp"
	return root.replace("\\", "/").path_join(name) + "/"
