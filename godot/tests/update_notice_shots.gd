extends Node
## The "Yeni versiya var" notice on a phone (scripts/boot.gd). Needs a server that answers /api/app-version:
##   PORT=3998 npx tsx server/index.ts   (with data/desktop/godot/version.json, or set the Play build in the admin panel)
##   TENGRI_UPDATE_TEST=android TENGRI_SERVER=http://127.0.0.1:3998 TENGRI_UPDATE_APK=1 \
##     xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/update_notice_shots.tscn
## TENGRI_UPDATE_APK=1: the debug APK (follows every main build), 0: the Play Store game.
## TENGRI_PLAY_UPDATE=available|none|unknown stands in for Play's in-app update answer (the Play Store game goes by
## the server only when Play cannot be asked). EXPECT_NOTICE=1|0 makes the run fail when the notice does not match.
const OUT := "/tmp/godot_update/"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_window().size = Vector2i(540, 1170)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().process_frame
	await get_tree().process_frame
	get_node("/root/App").go("home")
	var boot := get_node("/root/Boot")
	# the check runs once at start; wait for the server's answer
	for i in 300:
		if boot._bar != null:
			break
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + "notice.png")
	print("offer: ", boot._offer)
	print("UPDATE NOTICE ", "SHOWN" if boot._bar != null else "NOT SHOWN")
	var expect := OS.get_environment("EXPECT_NOTICE")
	if expect != "" and (expect == "1") != (boot._bar != null):
		print("UPDATE NOTICE: expected ", "SHOWN" if expect == "1" else "NOT SHOWN")
		get_tree().quit(1)
		return
	get_tree().quit()
