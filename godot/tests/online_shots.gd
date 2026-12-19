extends Node
## Online, end to end against a real server (server/index.ts) started with DEV_SHOW_CODE=1:
##   PORT=3998 DATA_DIR=$(mktemp -d) DEV_SHOW_CODE=1 npx tsx server/index.ts &
##   TENGRI_SERVER=http://127.0.0.1:3998 xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/online_shots.tscn
## Two people: A signs up through the account screen, B through Net. A creates a game (setup screen),
## B joins with the code, A starts it in the waiting room, both send orders, the round is played
## and A's screen shows the replay and round 2. Then "↶" after "Turu bitir" takes the orders back.
const Privacy := preload("res://scripts/ui/privacy.gd")

const ADULT := {"birthYear": 1990, "birthMonth": 5, "parentConsent": false}
var OUT := _tmp_dir("godot_online")

var fails := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_window().size = Vector2i(540, 1170)
	Net.logout()
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().process_frame
	await get_tree().process_frame
	_run()


func _scene() -> Node:
	return get_tree().current_scene


func check(ok: bool, what: String) -> void:
	print(("ok: " if ok else "FAIL: ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	var stamp := str(Time.get_ticks_usec() % 100000)
	# ---- A: sign up on the account screen
	App.go("home")
	await _frames(6)
	await _shot("1_home")
	App.go("account")
	await _frames(6)
	var acc := _scene()
	acc._go("signup")
	await _frames(2)
	acc._inputs.username.text = "Ramil" + stamp
	acc._inputs.email.text = "ramil%s@gmial.com" % stamp
	acc._inputs.password.text = "gizli123"
	acc._inputs.password2.text = "gizli123"
	acc._set_consent(true) # the rules box: no account without it
	acc.age.year = int(Time.get_date_dict_from_system(true).year) - 30 # the age question (an adult: no parent's box)
	acc.age.month = 5
	await _shot("2_signup")
	# a typo in the domain: the server names the right address, the app offers it
	await acc._submit()
	await _frames(4)
	check(acc.mode == "signup" and acc.suggestion == "ramil%s@gmail.com" % stamp, "e-mail typo: suggestion shown")
	await _shot("2b_signup_typo")
	acc._inputs.email.text = "ramil%s@example.com" % stamp
	await acc._submit()
	await _frames(4)
	check(acc.mode == "signupCode" and acc.f.code.length() == 6, "sign-up code step (dev code filled)")
	await _shot("3_code")
	await acc._submit()
	await _frames(10)
	check(Net.logged_in() and Net.user_name == "Ramil" + stamp, "A logged in")
	var tok_a := Net.token
	await _until(func(): return _scene() is Control and _scene().get("loading") == false)
	await _shot("4_online_empty")

	# ---- B: an account through Net only
	Net.token = ""
	var r: Dictionary = await Net.start_signup("Dost" + stamp, "dost%s@example.com" % stamp, "parol456", Privacy.version(), ADULT)
	r = await Net.finish_signup("dost%s@example.com" % stamp, str(r.data.devCode))
	check(r.ok, "B signed up")
	var tok_b := Net.token
	# B asks A to be friends
	r = await Net.call_api("POST", "/api/friends/request", {"name": "Ramil" + stamp})
	check(r.ok, "B sent a friend request")
	# ---- online play needs a bought ruler: the CI admin (ADMIN_EMAILS=ci-admin@example.com) gives A and B premium
	Net.token = ""
	r = await Net.start_signup("CiAdmin", "ci-admin@example.com", "parol789", Privacy.version(), ADULT)
	if r.ok:
		r = await Net.finish_signup("ci-admin@example.com", str(r.data.devCode))
	else:
		r = await Net.login("ci-admin@example.com", "parol789")
	check(r.ok, "admin logged in")
	r = await Net.call_api("GET", "/api/admin/users")
	check(r.ok, "admin: user list")
	for u in (r.data if r.ok else []):
		if str(u.get("username", "")) in ["Ramil" + stamp, "Dost" + stamp]:
			var pr: Dictionary = await Net.call_api("POST", "/api/admin/users/%s/premium" % u.id, {"premium": true})
			check(pr.ok, "premium for " + str(u.username))
	Net.token = tok_a
	Net.user_name = "Ramil" + stamp
	await Store.sync_account()
	check(Store.can_play_online(), "A can play online")

	# ---- A: the online screen shows 1 waiting, the friends screen accepts
	App.go("online")
	await _frames(4)
	await _until(func(): return _scene().alerts == 1)
	check(_scene().alerts == 1, "online screen: 1 friend request")
	await _shot("4b_online_alert")
	App.go("friends")
	await _frames(4)
	await _until(func(): return not _scene().data.is_empty())
	check(_scene().data.incoming.size() == 1, "friends: 1 request")
	await _shot("4c_friends_request")
	var fid: String = _scene().data.incoming[0].id
	await _scene().act("POST", "/api/friends/accept", {"id": fid})
	check(_scene().data.friends.size() == 1, "friend accepted")
	await _shot("4d_friends_list")

	# ---- A creates a game: 2 people, 1 computer rival, small map
	Setup.mode = "create"
	App.go("setup")
	await _frames(6)
	var st := _scene()
	st.size_id = "small"
	st.rivals = 1
	st._build()
	await _frames(4)
	await _shot("5_create_settings")
	st.step = 1
	st.sel = "gokturk"
	st._build()
	await _frames(4)
	await st._start_online()
	await _frames(10)
	check(_scene() is Lobby, "waiting room opened")
	await _until(func(): return not _scene().g.is_empty())
	var code: String = str(_scene().g.code)
	check(code.length() == 6, "invite code " + code)
	await _shot("6_lobby_alone")
	# a room nobody starts closes by itself after an hour: the room says how long is left
	var left: int = Lobby.minutes_left(_scene().g)
	check(_scene().g.get("closesIn") != null and left >= 59 and left <= 60, "waiting room: closes in %d min" % left)
	check(_has_text(_scene(), I18n.t("Oyun başlamasa, {m} dəqiqə sonra bağlanacaq", {"m": left})), "waiting room shows the closing time")

	# ---- A invites B from the waiting room; B sees the invitation and joins with its code
	Friends.invite_game = _scene().game_id
	App.go("friends")
	await _frames(4)
	await _until(func(): return not _scene().data.is_empty())
	await _scene()._invite(_scene().data.friends[0])
	check(_scene().invited.size() == 1, "B invited")
	await _shot("6b_invite")
	_scene()._back()
	await _frames(6)
	check(_scene() is Lobby, "back in the waiting room")
	Net.token = tok_b
	r = await Net.call_api("GET", "/api/friends")
	check(r.ok and r.data.invites.size() == 1 and str(r.data.invites[0].code) == code, "B got the invitation")
	r = await Net.call_api("POST", "/api/games/join", {"code": code, "civId": "rome", "ruler": 0})
	Net.token = tok_a
	check(r.ok, "B joined")
	var gid: String = r.data.id
	await _scene().refresh()
	await _frames(4)
	check(_scene().g.seats.size() == 2, "lobby shows 2 seats")
	var friend_seat: Dictionary = _scene().g.seats[1]
	check(friend_seat.get("friend", "none") == "yes", "lobby API marks the accepted friend")
	var friend_holder := CenterContainer.new()
	_scene()._friend_control(friend_seat, friend_holder)
	var friend_pill := friend_holder.get_child(0) as Label if friend_holder.get_child_count() == 1 else null
	check(friend_pill != null and friend_pill.text.contains(I18n.t("Dost")), "lobby renders the friend status pill")
	friend_holder.free()
	await _shot("7_lobby_two")

	# ---- A starts: the game opens
	await _scene()._start()
	await _frames(10)
	# wait until the game scene is actually current and loaded — right after _start() the current
	# scene may still be transitioning (a bare Node2D), so poll with get() and only then capture g
	await _until(func(): return _scene().get("state") is Dictionary and not _scene().state.is_empty())
	var g := _scene()
	check(g.mode == "online" and g.state.round == 1, "game loaded from the server, round 1")
	await _frames(10)
	await _shot("8_game_round1")

	# A: research something and send
	var me := Rules.player(g.plan, g.ME)
	var tech: String = Rules.available_techs(me)[0]
	check(g.order({"kind": "research", "techId": tech}), "order kept")
	await g._send_orders()
	check(g.net.submitted, "A's orders sent")
	await _frames(4)
	await _shot("9_sent_waiting")
	# "↶" takes them back, then send again
	await g._withdraw()
	check(not g.net.submitted and g.orders.size() == 1, "withdrawn, orders back on the map")
	await g._send_orders()
	check(g.net.submitted, "sent again")

	# ---- B sends nothing: the round is played
	Net.token = tok_b
	r = await Net.call_api("POST", "/api/games/%s/orders" % gid, {"round": 1, "orders": []})
	Net.token = tok_a
	check(r.ok, "B's orders sent")
	await g.load_online()
	await _frames(2)
	check(g._replay_final.size() > 0 or g.state.round == 2, "round 2 arrived (replay)")
	await _shot("10_replay")
	g.skip_replay()
	await _frames(6)
	check(g.state.round == 2 and Rules.player(g.state, g.ME).techs.has(tech), "round 2, research done on the server")
	check(not g.net.submitted, "new round: free to plan")
	await _shot("11_round2")

	# ---- left by mistake in the middle of the round: back in the game, the orders are still there
	var cap := ""
	for c in Rules.cities_of(g.plan, g.ME):
		if c.isCapital:
			cap = c.id
	check(g.order({"kind": "trainVillager", "cityId": cap}), "round 2: order kept")
	await _until(func(): return not g._draft_sync_running and not g._draft_sync_pending)
	App.go("online")
	await _frames(6)
	App.open_online(gid)
	await _frames(4)
	await _until(func(): return _scene().get("state") is Dictionary and not _scene().state.is_empty())
	g = _scene()
	await _frames(4)
	check(g.state.round == 2 and g.orders.size() == 1 and str(g.orders[0].get("cityId", "")) == cap, "back in the game: this round's order is kept")
	await _shot("11a_back_orders_kept")

	# ---- "Təslim ol": the menu offers it; A gives up, B is the last one playing and wins
	g._open_menu()
	await _frames(4)
	await _shot("11b_menu_surrender")
	check(g._can_surrender(), "menu: surrender offered")
	await g._surrender()
	await _until(func(): return g.state.get("over", false))
	await _frames(6)
	check(g.state.over and String(g.state.get("winner", "")) != g.ME and bool(Rules.player(g.plan, g.ME).get("surrendered", false)), "A surrendered: B wins, A's seat is the computer's")
	check(not g._can_surrender(), "no surrender after the end")
	await _shot("11c_after_surrender")

	# ---- the list of my games
	App.go("online")
	await _frames(4)
	await _until(func(): return _scene().get("loading") == false)
	check(_scene().games.size() == 1, "my games: 1")
	await _shot("12_my_games")

	# ---- profile: numbers; a wrong password does not delete (nor log out), the right one does
	App.go("profile")
	await _frames(4)
	await _until(func(): return not _scene().me.is_empty())
	var pf := _scene()
	check(pf.me.stats.played == 1 and pf.me.stats.playing == 0 and pf.me.stats.won == 0 and pf.me.stats.friends == 1, "profile: 1 game played (lost by surrender), 1 friend")
	await _shot("13_profile")
	# change the name, then the e-mail with a code
	pf._edit("name")
	pf._edit_inputs.username.text = "Xaqan" + stamp
	await _scroll_end(pf)
	await _shot("13b_profile_name")
	await pf._save_edit()
	await _frames(2)
	check(Net.user_name == "Xaqan" + stamp and pf.editing == "", "profile: name changed")
	pf._edit("email")
	pf._edit_inputs.email.text = "xaqan%s@gmail.con" % stamp
	pf._edit_inputs.password.text = "gizli123"
	await pf._save_edit()
	check(pf.editing == "email" and pf._edit_inputs.email.text == "xaqan%s@gmail.com" % stamp, "profile: e-mail typo fixed in the field")
	await _scroll_end(pf)
	await _shot("13c_profile_email_typo")
	pf._edit_inputs.email.text = "xaqan%s@example.com" % stamp
	pf._edit_inputs.password.text = "gizli123"
	await pf._save_edit()
	check(pf.editing == "emailCode" and pf._edit_inputs.code.text.length() == 6, "profile: e-mail code step")
	await _scroll_end(pf)
	await _shot("13d_profile_email_code")
	await pf._save_edit()
	await _frames(2)
	check(pf.editing == "" and pf.me.email == "xaqan%s@example.com" % stamp, "profile: e-mail changed")
	await _scroll_end(pf)
	await _shot("13e_profile_done")
	pf.deleting = true
	pf._build()
	pf._pass.text = "yanlis999"
	await pf._delete()
	check(Net.logged_in() and pf.del_error != "", "wrong password: still logged in, error shown")
	await _shot("14_delete_wrong")
	pf._pass.text = "gizli123"
	await pf._delete()
	await _frames(4)
	check(not Net.logged_in(), "account deleted, logged out")
	print("DONE fails=%d" % fails)
	get_tree().quit(1 if fails else 0)


func _until(cond: Callable, max_frames := 600) -> void:
	for i in max_frames:
		if cond.call():
			return
		await get_tree().process_frame
	check(false, "timed out waiting")


## the account forms sit at the bottom of the profile: scroll there for the screenshot
func _scroll_end(n: Node) -> void:
	await _frames(2)
	for sc in n.find_children("*", "ScrollContainer", true, false):
		sc.scroll_vertical = 100000
	# an achievement toast would cover the form
	for layer in Awards.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	await _frames(2)


## a Label anywhere under the node whose text contains this
func _has_text(n: Node, text: String) -> bool:
	if n is Label and (n as Label).text.contains(text):
		return true
	for c in n.get_children():
		if _has_text(c, text):
			return true
	return false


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
