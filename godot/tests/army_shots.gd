extends Node
## Ordu 10 / 11 / 12 on screen: "Oyunu qur" (ruler buttons + army line, the state card) and the store's ruler panel.
##   xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/army_shots.tscn
var OUT := _tmp_dir("godot_army")


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await _frames(3)
	for size in [["wide", Vector2i(1280, 800)], ["phone", Vector2i(540, 1170)]]:
		get_window().size = size[1]
		await _frames(4)
		Setup.mode = "ai"
		App.go("setup")
		await _frames(10)
		var st = get_tree().current_scene
		st.step = 1
		st.sel = "mongols"
		st.ruler_pick["mongols"] = 2
		st._build()
		await _frames(8)
		await _shot(size[0] + "_setup")
		st._show_civ_details("mongols")
		await _frames(10)
		await _shot(size[0] + "_civ_card")
		App.go("rulers")
		await _frames(15)
		var store = get_tree().current_scene
		store._select("mongols", 3)
		await _frames(10)
		await _shot(size[0] + "_store")
	print("ARMY_SHOTS_OK")
	get_tree().quit()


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
