extends Node
## A new player's first tap: the gift, then the lesson (ui/welcome.gd). Against a real server (see online_shots.gd):
##   TENGRI_SERVER=http://127.0.0.1:3998 xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/welcome_shots.tscn
## Without a server only the signed-out part runs. "DONE fails=0"; screenshots in /tmp/godot_welcome
const Privacy := preload("res://scripts/ui/privacy.gd")
const HomeTour := preload("res://scripts/ui/home_tour.gd")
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
	if OS.get_environment("TENGRI_SERVER") == "":
		Net.server = "http://127.0.0.1:9" # nobody answers: the real server is not asked
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().process_frame
	await get_tree().process_frame
	_run()


func _run() -> void:
	# ---- signed out, against the computer
	_forget()
	Welcome._shown = false
	await _open("home")
	check(_find("WelcomeGift") != null, "a new player without an account: the offer comes by itself")
	_scene()._build()
	await _frames(4)
	check(_find("WelcomeGift") != null, "it stays when the page is built anew")
	App.go_back()
	await _frames(4)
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
	# ---- back home: the short look round, one time
	await _open("home")
	for i in 5:
		check(_find("HomeTour") != null, "the look round, step %d" % (i + 1))
		if i == 2:
			_scene()._build()
			await _frames(4)
			check(_find("HomeTour") != null and HomeTour.step == 2, "it stays at its step when the page is built anew")
		await get_tree().create_timer(0.4).timeout
		var words := _find("Words") as Control
		check(words.size.y < get_viewport().get_visible_rect().size.y * 0.35 and get_viewport().get_visible_rect().encloses(words.get_global_rect()), "its words fit the screen")
		await _shot("6_tour_%d" % (i + 1))
		_press("Next")
		await _frames(4)
	check(_find("HomeTour") == null, "the look round is over")
	await _open("home")
	check(_find("HomeTour") == null, "and does not come again")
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
	Net.logout()
	# leave from a quiet page: a request still on its way at the exit crashed the engine on CI
	App.seen_once("welcome")
	App.seen_once("home_tour")
	await _open("home")
	await get_tree().create_timer(1.5).timeout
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
	await get_tree().create_timer(1.0).timeout
	await _shot("3_chest")
	_press("TapToOpen")
	await _until(func(): return _find("Learn") != null)
	check(_find("Learn") != null and _find("OpenAgain") == null and _find("ToCollection") == null, "the rulers and one button: learn to play")
	await get_tree().create_timer(2.5).timeout
	check((_find("Learn").get_parent() as Control).modulate.a > 0.9, "the button is in view once the cards have turned")
	await _shot("4_gift")
	_press("Learn")
	await _frames(20)
	check(_name() == "game" and _scene().tutorial_game, "then the lesson")
	await _shot("5_lesson")
	App.clear_save()
	await _open("home")
	App.go_back()
	await _frames(4)
	check(_find("HomeTour") == null and _name() == "home", "Back ends the look round")
	_press("Online")
	await _frames(8)
	check(_name() == "online", "the next «Onlayn» goes online")
	# the letter about unused coupons: one button takes them (codes the test server does not know: says why)
	await _open("mail")
	await _until(func(): return not _scene().data.is_empty())
	_scene().data = {"unread": 1, "rewards": 0, "mail": [{"id": "c1", "kind": "system", "key": "Kupon kodu", "bodyKey": "Götürmədiyin kupon var: {codes}. «Kuponu götür» düyməsinə bas və ya kodu Kupon bölməsində yaz.", "params": {"codes": "PLAYSTORE1000, TENGRI1000", "qut": 2000}, "at": Time.get_unix_time_from_system() * 1000.0}]}
	_scene().open_id = "c1"
	_scene()._build()
	await _frames(4)
	await _shot("7_coupons")
	_press("TakeCoupons")
	await _until(func(): return _scene()._coupons.has("c1"))
	await _frames(3)
	check(_find("TakeCoupons") == null and _scene()._coupons.has("c1"), "the coupon letter's button answers")
	# the same new account on another phone, its gift taken but never played: the lesson
	_forget()
	await Store.load_wallet()
	await _open("home")
	_press("Online")
	await _until(func(): return _name() == "game")
	check(_name() == "game" and _scene().tutorial_game, "gift taken, never played: the lesson")
	# a chest never opened on an account that has played here: on the screen at once, then home without a lesson
	App.clear_save()
	_forget()
	App.seen_once("first_ai_game")
	App.seen_once("home_tour")
	Welcome._shown = false
	Store.wallet["starter"] = {"available": true}
	await _open("home")
	await _until(func(): return _name() == "store")
	check(_name() == "store" and Welcome.gift and not Welcome.active, "an unopened starter chest comes on the screen by itself")
	Welcome.gift = false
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
	for k in ["welcome", "tutorial_done", "tutorial_full", "first_ai_game", "home_tour"]:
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
