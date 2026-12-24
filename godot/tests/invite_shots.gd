extends Node
## The friend invite, end to end against a real server (server/index.ts) started with DEV_SHOW_CODE=1:
##   PORT=3998 DATA_DIR=$(mktemp -d) DEV_SHOW_CODE=1 npx tsx server/index.ts &
##   TENGRI_SERVER=http://127.0.0.1:3998 xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/invite_shots.tscn
## A opens Dostlar → «Dostunu dəvət et» (the code, the link, the share buttons); B signs up with A's code on the
## account screen's field and is A's friend at once; C (a new account) types A's code in the sheet later.
## Screenshots to /tmp/godot_invite.
const Privacy := preload("res://scripts/ui/privacy.gd")
const ADULT := {"birthYear": 1990, "birthMonth": 5, "parentConsent": false}
var OUT := "/tmp/godot_invite/"
var fails := 0


func check(ok: bool, what: String) -> void:
	print(("ok: " if ok else "FAIL: ") + what)
	if not ok:
		fails += 1


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_window().size = Vector2i(540, 1170)
	Net.logout()
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().process_frame
	await get_tree().process_frame
	_run()


func _signup(name: String, code := "") -> bool:
	var email := "%s@example.com" % name.to_lower()
	var r: Dictionary = await Net.start_signup(name, email, "parol456", Privacy.version(), ADULT, code)
	if not r.ok:
		print(r.error)
		return false
	r = await Net.finish_signup(email, str(r.data.devCode))
	return r.ok


func _open_sheet() -> Node:
	App.go("friends")
	await _frames(20)
	var f := get_tree().current_scene
	var b := f.find_child("InviteFriend", true, false) as Button
	check(b != null, "Dostlar has «Dostunu dəvət et»")
	b.pressed.emit()
	for i in 60:
		await _frames(2)
		var c := f.find_child("InviteCode", true, false)
		if c != null:
			break
	await _frames(4)
	return f


func _run() -> void:
	var stamp := str(Time.get_ticks_usec() % 100000)
	check(await _signup("Aydan" + stamp), "A signs up")
	var f := await _open_sheet()
	var code_l := f.find_child("InviteCode", true, false) as Label
	var code := code_l.text if code_l != null else ""
	check(code.length() == 6, "the sheet shows a 6-letter code (%s)" % code)
	check(f.find_child("CopyInvite", true, false) != null and f.find_child("ShareWhatsApp", true, false) != null and f.find_child("ShareTelegram", true, false) != null, "copy, WhatsApp and Telegram buttons")
	check(f.find_child("FriendCode", true, false) != null, "a new account can type a friend's code")
	await _shot("1_invite_sheet")
	(f.find_child("CopyInvite", true, false) as Button).pressed.emit()
	await _frames(2)
	check(code in DisplayServer.clipboard_get() and "/invite/" + code in DisplayServer.clipboard_get(), "Kopyala puts the line with the code and the link on the clipboard")

	# B signs up with the code on the account screen's field
	Net.logout()
	AccountScreen.start_mode = "signup"
	App.go("account")
	await _frames(12)
	var acc := get_tree().current_scene
	var field := acc.find_child("Field_invite", true, false) as LineEdit
	check(field != null, "the sign-up form has the invite code field")
	if field != null:
		field.text = code.to_lower()
		var sc := acc.find_child("PageScroll", true, false) as ScrollContainer
		if sc != null:
			sc.ensure_control_visible(field)
	await _frames(4)
	await _shot("2_signup_with_code")
	check(await _signup("Behruz" + stamp, InviteSheet.norm(code.to_lower())), "B signs up with A's code")
	var fr: Dictionary = await Net.call_api("GET", "/api/friends")
	check(fr.ok and fr.data.friends.any(func(x): return x.name == "Aydan" + stamp), "B and A are friends at once")
	f = await _open_sheet()
	check(f.find_child("FriendCode", true, false) == null, "after a code, no box for another one")
	await _shot("3_invited_by")

	# C types the code later, in the sheet
	Net.logout()
	check(await _signup("Celil" + stamp), "C signs up without a code")
	f = await _open_sheet()
	var e := f.find_child("FriendCode", true, false) as LineEdit
	e.text = code
	(f.find_child("SendFriendCode", true, false) as Button).pressed.emit()
	for i in 60:
		await _frames(2)
		if not e.editable:
			break
	check(not e.editable, "C's code is accepted in the sheet")
	await _shot("4_code_typed")
	print("DONE fails=%d" % fails)
	get_tree().quit(1 if fails else 0)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
