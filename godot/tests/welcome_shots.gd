extends Node
## A new player's first tap: the gift, then the lesson (ui/welcome.gd). Against a real server (see online_shots.gd):
##   TENGRI_SERVER=http://127.0.0.1:3998 xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/welcome_shots.tscn
## Without a server only the signed-out part runs. "DONE fails=0"; screenshots in /tmp/godot_welcome
const Privacy := preload("res://scripts/ui/privacy.gd")
const Welcome := preload("res://scripts/ui/welcome.gd")
var OUT := "/tmp/godot_welcome/"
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


func _run() -> void:
	# ---- signed out, against the computer
	_forget()
	await _open("home")
	_press("NewGame")
	await _frames(4)
	check(_find("WelcomeGift") != null and _name() == "home", "the first «Yeni oyun»: the gift is offered")
	await _shot("1_offer")
	App.go_back()
	await _frames(4)
	check(_find("WelcomeGift") == null and _name() == "home" and not Welcome.active, "Back closes the offer")
	_press("NewGame")
	await _frames(4)
	_press("TakeGift")
	await _frames(8)
	check(_name() == "account" and _scene().mode == "signup", "«Hədiyyəni götür» opens the sign-up form")
	await _shot("2_signup")
	App.go_back()
	await _frames(8)
	check(_name() == "home" and not Welcome.active, "Back from the form: home")
	_press("NewGame")
	await _frames(4)
	_press("Later")
	await _frames(20)
	check(_name() == "game" and _scene().tutorial_game, "«Sonra»: the lesson starts at once")
	App.clear_save()
	await _open("home")
	_press("NewGame")
	await _frames(8)
	check(_name() == "setup", "the second «Yeni oyun» goes to the set-up")
	# ---- an older player on this device is left alone
	_forget()
	App.seen_once("first_ai_game")
	await _open("home")
	_press("NewGame")
	await _frames(8)
	check(_name() == "setup", "who has played here before sees no welcome")
	_forget()
	await _open("home")
	_press("Online")
	await _frames(8)
	check(_name() == "account" and _scene().mode == "signup" and Welcome.active, "the first «Onlayn»: the sign-up form, the gift after it")
	if OS.get_environment("TENGRI_SERVER") != "":
		await _with_server()
	_forget()
	print("DONE fails=%d" % fails)
	get_tree().quit(1 if fails else 0)


func _with_server() -> void:
	var stamp := str(Time.get_ticks_usec() % 100000)
	var acc := _scene()
	acc._inputs.username.text = "Yeni" + stamp
	acc._inputs.email.text = "yeni%s@gmail.com" % stamp
	acc._inputs.password.text = "gizli123"
	acc._inputs.password2.text = "gizli123"
	acc._set_consent(true)
	acc.age.year = int(Time.get_date_dict_from_system(true).year) - 30
	acc.age.month = 5
	await acc._submit()
	await _frames(4)
	check(acc.mode == "signupCode", "the code page (%s)" % acc.error)
	if acc._inputs.has("code") and acc._inputs.code.text == "":
		acc._inputs.code.text = str(acc.f.code)
	await acc._submit()
	await _until(func(): return _name() == "store" and _find("TapToOpen") != null)
	check(_name() == "store" and _find("TapToOpen") != null, "signed up: the gift chest stands ready")
	await _shot("3_chest")
	_press("TapToOpen")
	await _until(func(): return _find("Learn") != null)
	check(_find("Learn") != null and _find("OpenAgain") == null and _find("ToCollection") == null, "the rulers and one button: learn to play")
	await _frames(6)
	await _shot("4_gift")
	_press("Learn")
	await _frames(20)
	check(_name() == "game" and _scene().tutorial_game, "then the lesson")
	await _shot("5_lesson")
	App.clear_save()
	await _open("home")
	_press("Online")
	await _frames(8)
	check(_name() == "online", "the next «Onlayn» goes online")
	# the same new account on another phone, its gift taken but never played: the lesson
	_forget()
	await Store.load_wallet()
	await _open("home")
	_press("Online")
	await _until(func(): return _name() == "game")
	check(_name() == "game" and _scene().tutorial_game, "gift taken, never played: the lesson")
	# an account that has played before, on a new phone
	App.clear_save()
	_forget()
	Store.wallet["level"] = 5
	await _open("home")
	Store.wallet["level"] = 5
	_press("Online")
	await _frames(8)
	check(_name() == "online", "an experienced account on a new phone goes online at once")


func _forget() -> void:
	App.clear_save()
	var cfg := ConfigFile.new()
	cfg.load(App.SETTINGS)
	for k in ["welcome", "tutorial_done", "tutorial_full", "first_ai_game"]:
		cfg.set_value("seen", k, null)
	cfg.set_value("app", "ai_games_done", null)
	cfg.save(App.SETTINGS)
	Welcome.active = false


func _scene() -> Node:
	return get_tree().current_scene


func _name() -> String:
	var s := _scene()
	return "" if s == null else s.scene_file_path.get_file().get_basename()


func _find(n: String) -> Node:
	var s := _scene()
	if s == null:
		return null
	var f := s.find_child(n, true, false)
	return null if f == null or f.is_queued_for_deletion() else f


func _press(n: String) -> void:
	var b := _find(n) as BaseButton
	check(b != null, "button %s is there" % n)
	if b != null:
		b.pressed.emit()


func _open(s: String) -> void:
	App.go(s)
	await _frames(8)


func _until(ok: Callable) -> void:
	for i in 600:
		if ok.call():
			return
		await get_tree().process_frame


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
