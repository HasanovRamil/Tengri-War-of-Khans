extends Node
## What keeps a player in the game and treats them fairly (no server needed):
##   - a saved game comes first on the home screen, and a new game asks before it takes its place
##   - "Oyunu qur" opens with the last choices and its button is never locked
##   - the end of a game: my own result, another game at once, an easier or a harder one
##   - the research tree is in view on a PC and on a phone from its first frame
##   - a broken daily chain says so, and day 1 can be taken without paying
##   - the new privacy rules can wait: the game against the computer needs no account
##   - the rulers' names are in the chosen language
##   - no chest is sold to someone who already has every ruler
## xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/player_care_shots.tscn
const Privacy := preload("res://scripts/ui/privacy.gd")
var OUT := (OS.get_environment("TEMP").replace("\\", "/") if OS.get_name() == "Windows" else "/tmp").path_join("godot_care") + "/"
var fails := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	App.clear_save()
	App.keep_setup({})
	App.seen_once("first_ai_game")
	get_window().size = Vector2i(540, 1170)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await _frames(3)
	_names()
	await _new_game()
	await _tree(Vector2i(540, 1170), "tree_phone")
	await _tree(Vector2i(1280, 800), "tree_pc")
	get_window().size = Vector2i(540, 1170)
	await _frames(4)
	await _end()
	await _account_pages()
	App.clear_save()
	App.keep_setup({})
	print("RESULT ", "OK" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(1 if fails else 0)


## Every ruler with a known name in the chosen language shows it (they all stood in Azerbaijani)
func _names() -> void:
	var was: String = I18n.lang
	for l in ["en", "ru", "de"]:
		I18n.lang = l
		var left := Data.roster.keys().filter(func(id): return "ə" in I18n.roster_name(id, String(Data.roster[id].name)).to_lower())
		_check(left.size() <= 2, "%s: ruler names are translated (still Azerbaijani: %s)" % [l, left])
	I18n.lang = "en"
	_check(I18n.roster_name("europeanHuns.ernek", "Ernək") == "Ernak", "a ruler's English name")
	I18n.lang = was


func _new_game() -> void:
	App.go("setup")
	await _frames(8)
	var s = _scene()
	var go: Button = s.find_child("Continue", true, false)
	_check(go != null and not go.disabled, "the set-up button is open from the start")
	s.size_id = "small"
	s.map_type = "lakes"
	s.rivals = 1
	s.difficulty = "hard"
	s._start()
	await _frames(20)
	_check(_scene().scene_file_path.ends_with("game.tscn"), "without a saved game the new one starts at once")
	App.go("home")
	await _frames(8)
	var first: Control = _scene().find_child("Continue", true, false)
	var new_b: Control = _scene().find_child("NewGame", true, false)
	_check(first != null and first.position.y < new_b.position.y, "«Davam et» stands above «Yeni oyun»")
	await _shot("home")
	var before := FileAccess.get_file_as_string(App.SAVE)
	App.go("setup")
	await _frames(8)
	s = _scene()
	_check(s.size_id == "small" and s.map_type == "lakes" and s.rivals == 1, "the last choices are kept")
	s._start()
	await _frames(4)
	var ask := s.find_child("Ask", true, false)
	_check(ask != null and FileAccess.get_file_as_string(App.SAVE) == before, "a saved game: the question comes, nothing is lost yet")
	await _shot("ask_new_game")
	App.go_back()
	await _frames(4)
	_check(s.find_child("Ask", true, false) == null and _scene() == s, "Back closes only the question")
	App.go("academy")
	await _frames(8)
	(_scene().find_child("Start", true, false) as Button).pressed.emit()
	await _frames(4)
	_check(_scene().find_child("Ask", true, false) != null and FileAccess.get_file_as_string(App.SAVE) == before, "the lesson asks too")
	App.continue_game()
	await _frames(20)


func _tree(size: Vector2i, name: String) -> void:
	get_window().size = size
	await _frames(6)
	var g = _scene()
	TechTree._cams.clear()
	g.open_screen("research")
	await _frames(12)
	var t: TechTree = g._screen.find_children("*", "TechTree", true, false)[0]
	var middle := t._s(Vector2(t._size, t._size) / 2)
	_check(middle.distance_to(t.size / 2) < 2.0 and t.size.y > 100, "the ruler is in the middle of the research tree (%s, %s of %s)" % [size, middle, t.size])
	await _shot(name)
	g.close_screen()
	await _frames(3)


func _end() -> void:
	var g = _scene()
	g._screen_kind = ""
	g.state.over = true
	var rival: String = g.state.players.filter(func(p): return p.id != g.ME)[0].id
	g.state.winner = rival
	g.state.winners = [rival]
	g.state.scoreLimit = int(Rules.score(g.state, g.ME) * 1.2)
	g._game_over()
	await _frames(6)
	await _shot("lost")
	var other: Button = g._screen.find_child("PlayOther", true, false)
	_check(g._screen.find_child("PlayAgain", true, false) != null, "a lost game offers another one")
	_check(other != null and I18n.t("Normal") in other.text, "after a loss on Çətin: Normal is offered")
	g.close_screen()
	g.state.winner = g.ME
	g.state.winners = [g.ME]
	g._game_over()
	await _frames(6)
	await _shot("won")
	other = g._screen.find_child("PlayOther", true, false)
	_check(other != null and I18n.t("Xaqan") in other.text, "after a win on Çətin: Xaqan is offered")
	var seed_before := int(g.state.seed)
	(g._screen.find_child("PlayAgain", true, false) as Button).pressed.emit()
	await _frames(20)
	g = _scene()
	_check(int(g.state.round) == 1 and int(g.state.seed) != seed_before and g.state.players.size() == 2 and g.state.difficulty == "hard", "«Yenidən oyna»: a new map with the same settings")
	# every town lost: another game from there too
	g._defeated()
	await _frames(6)
	await _shot("defeated")
	_check(g._screen.find_child("PlayAgain", true, false) != null, "a defeat offers another game")


func _account_pages() -> void:
	var real_server := Net.server
	Net.server = "http://127.0.0.1:1" # nobody answers: a real server would refuse the made-up sign-in
	Net.token = "test"
	Net.user_name = "Test"
	Store.wallet = {"qut": 100, "streak": {"count": 11, "claimedToday": false, "missed": 1, "restorable": true, "restoreCost": 72, "next": 1}}
	get_tree().change_scene_to_file("res://scenes/streak.tscn")
	await _frames(8)
	var s = _scene()
	_check(not "11" in (s.find_child("Count", true, false) as Label).text, "a broken chain is not shown as 11 days in a row")
	await _shot("streak_broken")
	(s.find_child("Take", true, false) as Button).pressed.emit()
	await _frames(4)
	_check(s.find_child("Ask", true, false) != null, "«Götür» on a broken chain asks: start again (free) or restore")
	await _shot("streak_ask")
	# every ruler owned: the chests are not for sale
	var had: Array = Store.owned.duplicate()
	var had_premium: bool = Store.premium
	Store.premium = true
	StoreScreen.tab = "chests"
	get_tree().change_scene_to_file("res://scenes/store.tscn")
	await _frames(8)
	var all := Data.roster.keys().all(func(r): return Store.owns_ruler(r))
	var open: Button = _scene().find_child("Open_standard", true, false)
	_check(not all or (open != null and open.disabled), "with every ruler owned the chests are closed (all owned: %s)" % all)
	await _shot("store_all_owned")
	Store.premium = had_premium
	Store.owned = had
	# the rules can wait
	get_tree().change_scene_to_file("res://scenes/home.tscn")
	await _frames(6)
	Privacy.ask_again(get_tree())
	await _frames(20)
	await _shot("privacy")
	_check(get_tree().root.has_node("PrivacyAsk"), "the new rules are asked")
	App.go_back()
	await _frames(6)
	_check(not get_tree().root.has_node("PrivacyAsk") and _scene().scene_file_path.ends_with("home.tscn"), "Back puts them off and stays in the game")
	Privacy.ask_again(get_tree())
	await _frames(3)
	_check(not get_tree().root.has_node("PrivacyAsk"), "put off: not asked again on the offline pages")
	App.go("leaderboard")
	await _frames(8)
	_check(get_tree().root.has_node("PrivacyAsk"), "an account page asks again")
	App.go_back()
	await _frames(8)
	_check(_scene().scene_file_path.ends_with("home.tscn"), "putting it off there goes home")
	Privacy.postponed = false
	Net.token = ""
	Net.server = real_server
	Net.user_name = ""
	Store.wallet = {}


func _scene() -> Node:
	return get_tree().current_scene


func _check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await get_tree().create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
