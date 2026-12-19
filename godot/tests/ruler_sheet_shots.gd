extends Node
## The ruler's full-screen sheet ("Hamısına bax"): the store's short form with the button, then the
## sheet itself (soldiers, city guard, commanders with pictures; "?" where a picture is missing).
##   xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/ruler_sheet_shots.tscn
var OUT := _tmp_dir("godot_ruler_sheet")
var fails := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await _frames(3)
	for size in [["wide", Vector2i(1280, 800)], ["phone", Vector2i(540, 1170)]]:
		get_window().size = size[1]
		await _frames(4)
		App.go("rulers")
		await _frames(15)
		var store = get_tree().current_scene
		store._select("ottoman", 3)
		await _frames(10)
		await _shot(size[0] + "_store_short")
		RulerSheet.open(store, "ottoman", 2)
		await _frames(10)
		var sheet: Node = store.get_child(store.get_child_count() - 1)
		for id in ["Name", "Portrait", "Army", "Special", "Unit_warrior", "Unit_militia", "Close"]:
			if sheet.find_child(id, true, false) == null:
				push_error("RULER SHEET: %s missing" % id)
				fails += 1
		await _shot(size[0] + "_sheet_top")
		# a roster ruler: its own 11th soldier
		RulerSheet.open(store, "europeanHuns", 2, String(Data.roster["europeanHuns.attila"].unitType), "europeanHuns.attila")
		await _frames(10)
		await _shot(size[0] + "_sheet_roster")
		store.get_child(store.get_child_count() - 1).queue_free()
		await _frames(3)
		var sc: ScrollContainer = _find_scroll(store.get_child(store.get_child_count() - 1))
		for i in 4:
			sc.scroll_vertical += int(sc.size.y * 0.85)
			await _frames(6)
			await _shot(size[0] + "_sheet_%d" % (i + 1))
		store.get_child(store.get_child_count() - 1).queue_free()
		await _frames(3)
	print("RULER_SHEET_SHOTS_OK" if fails == 0 else "RULER_SHEET_SHOTS FAILED %d" % fails)
	get_tree().quit()


func _find_scroll(n: Node) -> ScrollContainer:
	if n is ScrollContainer:
		return n
	for c in n.get_children():
		var r := _find_scroll(c)
		if r != null:
			return r
	return null


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
	print("shot ", name)


## Where screenshots go: /tmp/<name>/ (CI uploads those), the user temp folder on Windows
static func _tmp_dir(name: String) -> String:
	var root := OS.get_environment("TEMP") if OS.get_name() == "Windows" else "/tmp"
	return root.replace("\\", "/").path_join(name) + "/"
