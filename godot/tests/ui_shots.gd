extends Node
## Screenshots of the menu screens with the side menu (wide) and the bottom tabs (phone):
##   PORT=3998 DATA_DIR=$(mktemp -d) DEV_SHOW_CODE=1 ADMIN_EMAILS=ci-admin@example.com npx tsx server/index.ts &
##   TENGRI_SERVER=http://127.0.0.1:3998 xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/ui_shots.tscn
## One account with premium, a friend's public game in the open lobby and three own games.
const Privacy := preload("res://scripts/ui/privacy.gd")

var OUT := _tmp_dir("godot_ui")

var fails := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	Net.logout()
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().process_frame
	await get_tree().process_frame
	_run()


func check(ok: bool, what: String) -> void:
	print(("ok: " if ok else "FAIL: ") + what)
	if not ok:
		fails += 1


func _signup(name: String, email: String) -> String:
	Net.token = ""
	var r: Dictionary = await Net.start_signup(name, email, "parol456", Privacy.version())
	if r.ok:
		r = await Net.finish_signup(email, str(r.data.devCode))
	else:
		r = await Net.login(email, "parol456")
	check(r.ok, "signed up " + name)
	return Net.token


func _run() -> void:
	var stamp := str(Time.get_ticks_usec() % 100000)
	var me := "Ramil" + stamp
	var tok_me := await _signup(me, "ramil%s@example.com" % stamp)
	var tok_friend := await _signup("Bagir" + stamp, "bagir%s@example.com" % stamp)
	var tok_admin := await _signup("CiAdmin", "ci-admin@example.com")
	# logged out: the account screen
	Net.token = ""
	for size in [["wide", Vector2i(1280, 800)], ["phone", Vector2i(540, 1170)]]:
		get_window().size = size[1]
		await _frames(4)
		App.go("account")
		await _frames(10)
		await _shot(size[0] + "_account")
		App.go("home")
		await _frames(10)
		await _shot(size[0] + "_home")
	Net.token = tok_admin
	var r: Dictionary = await Net.call_api("GET", "/api/admin/users")
	check(r.ok, "admin: user list")
	for u in (r.data if r.ok else []):
		if str(u.get("username", "")) in [me, "Bagir" + stamp]:
			await Net.call_api("POST", "/api/admin/users/%s/premium" % u.id, {"premium": true})
	# the friend opens a public game
	Net.token = tok_friend
	r = await Net.call_api("POST", "/api/games", {"civId": "ottoman", "sizeId": "large", "aiCount": 1, "maxHumans": 4, "mapType": "continents", "visibility": "public"})
	check(r.ok, "friend: public game " + str(r.get("error", "")))
	# my own games
	Net.token = tok_me
	Net.user_name = me
	var first_game := ""
	for spec in [["small", "pangea"], ["medium", "continents"], ["large", "lakes"]]:
		r = await Net.call_api("POST", "/api/games", {"civId": "gokturk", "sizeId": spec[0], "aiCount": 1, "maxHumans": 3, "mapType": spec[1]})
		check(r.ok, "own game " + spec[0])
		if r.ok and first_game == "":
			first_game = str(r.data.id)
	await Store.sync_account()

	for size in [["wide", Vector2i(1280, 800)], ["phone", Vector2i(540, 1170)]]:
		get_window().size = size[1]
		await _frames(4)
		App.go("online")
		await _frames(6)
		await _until(func(): return get_tree().current_scene is Control and get_tree().current_scene.get("loading") == false)
		await _frames(60)
		await _shot(size[0] + "_online")
		Profile.return_to_scene = "online"
		App.go("profile")
		await _frames(30)
		await _shot(size[0] + "_profile")
		App.go("store")
		await _frames(20)
		await _shot(size[0] + "_store")
		App.go("friends")
		await _frames(20)
		await _shot(size[0] + "_friends")
		Lobby.game_id = first_game
		App.go("lobby")
		await _frames(40)
		await _shot(size[0] + "_lobby")
		Setup.mode = "create"
		App.go("setup")
		await _frames(15)
		await _shot(size[0] + "_setup1")
		var st = get_tree().current_scene
		st.step = 1
		st._build()
		await _frames(10)
		await _shot(size[0] + "_setup2")
	print("fails: ", fails)
	get_tree().quit(1 if fails else 0)


func _until(cond: Callable, max_frames := 600) -> void:
	for i in max_frames:
		if cond.call():
			return
		await get_tree().process_frame
	check(false, "timed out waiting")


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
