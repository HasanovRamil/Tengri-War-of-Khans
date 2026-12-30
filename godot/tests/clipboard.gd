extends Node
## Copy and paste (ui/tg.gd): a long press and a right click open «Yapışdır · Kopyala · Kəs» on a field, the paste sign
## takes the code out of a whole message, copying gives the clipboard the text, a hidden password is never copied.
##   xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/clipboard.tscn
const Tg := preload("res://scripts/ui/tg.gd")
var fails := 0


func _ready() -> void:
	get_window().size = Vector2i(780, 1690)
	await _frames(3)
	var host := Control.new()
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.theme = UiKit.theme()
	add_child(host)
	var e := Tg.field(2.0, "kod")
	host.add_child(e)
	e.position = Vector2(100, 600)
	e.size = Vector2(400, 92)
	await _frames(3)
	var seen := []
	e.text_changed.connect(func(t): seen.append(t))
	# a long press
	_press(Vector2(200, 640), true)
	await get_tree().create_timer(0.7).timeout
	_press(Vector2(200, 640), false)
	await _frames(3)
	var m := get_tree().root.get_node_or_null("ClipMenu")
	_check(m != null, "a long press opens the menu")
	_check(m != null and m.find_child("Paste", true, false) != null and m.find_child("Copy", true, false) == null, "an empty field offers only «Yapışdır»")
	DisplayServer.clipboard_set("salam dünya")
	(m.find_child("Paste", true, false) as Button).pressed.emit()
	await _frames(3)
	_check(e.text == "salam dünya" and seen.back() == "salam dünya", "«Yapışdır» puts the text in and says it changed (%s)" % e.text)
	_check(get_tree().root.get_node_or_null("ClipMenu") == null, "the menu closes")
	# a short tap opens nothing
	_press(Vector2(200, 640), true)
	await _frames(2)
	_press(Vector2(200, 640), false)
	await get_tree().create_timer(0.7).timeout
	_check(get_tree().root.get_node_or_null("ClipMenu") == null, "a short tap opens no menu")
	# copy a part, cut all
	e.select(0, 5)
	Tg.copy_from(e)
	_check(DisplayServer.clipboard_get() == "salam", "«Kopyala» takes the chosen part (%s)" % DisplayServer.clipboard_get())
	e.deselect()
	Tg.copy_from(e, true)
	_check(DisplayServer.clipboard_get() == "salam dünya" and e.text == "", "«Kəs» takes everything out")
	# the paste sign: the code out of a message
	e.max_length = 9
	var b := Tg.paste_sign(e, 2.0, "[A-Za-z0-9]{4}-[A-Za-z0-9]{4}")
	DisplayServer.clipboard_set(InviteSheet.share_text({"code": "K7X2-9QAB", "link": "https://tengriwarofkhans.com/i/K7X29QAB"}))
	b.pressed.emit()
	await _frames(2)
	_check(e.text == "K7X2-9QAB" and not b.visible, "the paste sign finds the code in the message (%s)" % e.text)
	# a secret field: paste yes, copy no
	var s: LineEdit = Tg.named_field("Şifrə", "", "gizli", 2.0, true)[1]
	host.add_child(s.get_parent())
	await _frames(2)
	Tg.clip_menu(s, Vector2(300, 900), 2.0)
	await _frames(2)
	m = get_tree().root.get_node_or_null("ClipMenu")
	_check(m != null and m.find_child("Copy", true, false) == null, "a hidden password is not offered to copy")
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/clip.png")
	print("CLIPBOARD OK" if fails == 0 else "CLIPBOARD %d FAILED" % fails)
	get_tree().quit(1 if fails else 0)


func _press(at: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = at
	ev.global_position = at
	get_viewport().push_input(ev, true)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1
