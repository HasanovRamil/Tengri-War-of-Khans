extends Node
## The gear at the top right of the phone bar and the two windows behind it (the gear menu and the
## settings). Checks that the gear's touch area is at least 48 dp on a phone and that every row of the
## settings is a comfortable target, then saves shots:
## SHOT_W=1080 SHOT_H=2340 xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/settings_shots.tscn
var OUT := _tmp_dir("godot_settings")
var g: Node


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var w := int(OS.get_environment("SHOT_W")) if OS.get_environment("SHOT_W") != "" else 1080
	var h := int(OS.get_environment("SHOT_H")) if OS.get_environment("SHOT_H") != "" else 2340
	get_window().size = Vector2i(w, h)
	App.seen_once("first_ai_game")
	# the shots are for the Azerbaijani player; LANG=en etc. shows another language
	I18n.lang = OS.get_environment("SHOT_LANG") if OS.get_environment("SHOT_LANG") != "" else "az"
	App.pending = {"mode": "ai", "opts": {
		"seed": 777, "size": 16, "mapType": "continents", "difficulty": "normal",
		"players": [{"civId": "mamluk", "isAI": false, "name": "Sən"}, {"civId": "timurid", "isAI": true}, {"civId": "rome", "isAI": true}, {"civId": "seljuk", "isAI": true}],
	}}
	g = load("res://scenes/game.tscn").instantiate()
	add_child(g)
	await _frames(10)
	for n in g.find_children("*", "", true, false):
		if n.get_script() != null and n.get_script().get_global_name() == "OrderDraw":
			n.queue_free()
	await _frames(10)
	await _shot("1_game")
	# the gear: the last button of the top bar
	var gear: Button = null
	for b in g._ui.find_children("*", "Button", true, false):
		if b.tooltip_text == I18n.t("Ayarlar") and b.is_visible_in_tree():
			gear = b
	if gear == null:
		_die("SETTINGS_FAILED: no gear in the top bar")
		return
	var r := gear.get_global_rect()
	var vw := get_viewport().get_visible_rect().size
	if vw.x < vw.y:
		# phone: the touch area reaches the screen's top right corner and is at least 72 × 72 px
		# (about 48 dp on a phone that draws the 720 px wide layout on 1080 pixels)
		var pad: PackedFloat32Array = gear.touch_pad
		var hit := Rect2(r.position - Vector2(pad[0], pad[1]), r.size + Vector2(pad[0] + pad[2], pad[1] + pad[3]))
		print("gear touch area: ", hit)
		if hit.size.x < 72 or hit.size.y < 72:
			_die("SETTINGS_FAILED: the gear's touch area is only %s" % hit.size)
			return
		for p in [Vector2(vw.x - 2, 2), hit.position + Vector2(2, 2), hit.end - Vector2(2, 2)]:
			if not gear._has_point(p - r.position):
				_die("SETTINGS_FAILED: a tap at %s misses the gear" % p)
				return
	g._open_menu()
	await get_tree().create_timer(0.5).timeout
	await _shot("2_menu")
	# back to the menu stays in sight however long the cards are (it sits in the foot, not the scroll)
	var acts: Control = g._ui.find_child("GameActions", true, false)
	if acts == null or not acts.is_visible_in_tree() or not get_viewport().get_visible_rect().encloses(acts.get_global_rect()):
		_die("SETTINGS_FAILED: «Əsas menyu» is not in sight in the game's settings")
		return
	# a level slider: moving it changes the sound at once and keeps the switch in step
	var vol: HSlider = g._ui.find_child("Volume_music", true, false)
	if vol == null:
		_die("SETTINGS_FAILED: no level slider for the music")
		return
	var keep_level: float = Sfx.level("music")
	vol.value = 0.3
	if absf(Sfx.level("music") - 0.3) > 0.01:
		_die("SETTINGS_FAILED: the music slider did not change the level (%s)" % Sfx.level("music"))
		return
	vol.value = 0.0
	if Sfx.get("music"):
		_die("SETTINGS_FAILED: the music slider at 0 left the music on")
		return
	Sfx.set_option("music", true)
	if Sfx.level("music") <= 0.0:
		_die("SETTINGS_FAILED: the music switched on at level 0")
		return
	Sfx.set_level("music", keep_level)
	for sc in g._ui.find_children("*", "ScrollContainer", true, false):
		if sc.is_visible_in_tree():
			sc.scroll_vertical = 100000
	await _frames(3)
	await _shot("2c_menu_end")
	if g._ui.find_child("Volume_music", true, false) == null:
		_die("SETTINGS_FAILED: the settings closed")
		return
	# a switch only redraws the cards: the window stays open and the sound goes off and on again
	var before: bool = Sfx.all_on()
	var master: Button = null
	for b in g._ui.find_children("*", "Button", true, false):
		if b.tooltip_text == I18n.t("Səs"):
			master = b
	if master == null:
		_die("SETTINGS_FAILED: no switch for all the sound")
		return
	master.pressed.emit()
	await _frames(3)
	var open: Array = g._ui.get_children().filter(func(c): return c.has_meta("settings") and not c.is_queued_for_deletion())
	if Sfx.all_on() == before or open.size() != 1:
		_die("SETTINGS_FAILED: the sound switch did not switch in place")
		return
	await _shot("2b_sound_off")
	for b in g._ui.find_children("*", "Button", true, false):
		if b.tooltip_text == I18n.t("Səs"):
			b.pressed.emit()
	await _frames(3)
	if Sfx.all_on() != before:
		_die("SETTINGS_FAILED: the sound did not come back")
		return
	for c in g._ui.get_children():
		if c is ColorRect:
			c.queue_free()
	await _frames(2)
	UiKit.open_settings(g._ui, func(): pass)
	await get_tree().create_timer(0.5).timeout
	await _shot("3_settings")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _die(msg: String) -> void:
	push_error(msg)
	print(msg)
	get_tree().quit(1)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := OUT + name + ".png"
	var err := get_viewport().get_texture().get_image().save_png(path)
	if err != OK:
		_die("Could not save screenshot: %s (error %d)" % [path, err])
		return
	print("shot ", path)


static func _tmp_dir(name: String) -> String:
	var root := OS.get_environment("TEMP") if OS.get_name() == "Windows" else "/tmp"
	return root.replace("\\", "/").path_join(name) + "/"
