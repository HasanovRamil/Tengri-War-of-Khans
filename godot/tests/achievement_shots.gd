extends Node
## The achievements page and the unlock popup, on a phone and a wide window, in every language.
## xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/achievement_shots.tscn
## The account is made up here (no server: the page shows what Awards last heard).
var OUT := _tmp_dir("godot_achievements")


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_window().size = Vector2i(390, 844)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await _frames(3)
	# a signed-in account with nothing behind it: asking the server fails at once and the page keeps the cache
	Net.server = "http://127.0.0.1:9"
	Net.token = "test-token"
	Net.user_name = "Sınaq"
	var now := Time.get_unix_time_from_system() * 1000.0
	var open := {}
	var i := 0
	for id in ["played_1", "played_5", "kills_1", "kills_5", "kills_25", "won_1", "wonEasy_1", "research_1", "built_1", "trained_1", "kills_500"]:
		open[id] = now - i * 3600000.0
		i += 1
	Awards.data = {"owner": Net.user_name, "unlocked": open, "progress": {"kills": 60, "played": 7, "won": 2, "research": 30, "built": 40, "trained": 70, "civsPlayed": ["ottoman", "safavid"]}, "games": 7, "profile": {"title": "kills_500"}, "queued": 0}
	Awards.seen = open.keys()
	Awards.since = now

	App.go("achievements")
	await _frames(15)
	var page = get_tree().current_scene
	if not page is AchievementsScreen:
		_fail("achievements page did not open")
		return
	var list := page.find_child("AchievementList", true, false) as GridContainer
	if list == null or list.get_child_count() != AchievementsScreen.PAGE:
		_fail("the page must show the first %d cards (%s)" % [AchievementsScreen.PAGE, list.get_child_count() if list else "no list"])
		return
	if page.find_child("RecentUnlocks", true, false) == null or page.find_child("AchievementSummary", true, false) == null:
		_fail("summary or recent unlocks missing")
		return
	# open cards come first, newest first
	if not String(list.get_child(0).name).ends_with("played_1"):
		_fail("the newest unlock is not first: " + String(list.get_child(0).name))
		return
	await _shot("phone")

	# a hidden achievement says nothing about itself until it is open
	page.cat = "legend"
	page.status = "locked"
	page._build()
	await _frames(4)
	list = page.find_child("AchievementList", true, false)
	var hidden: Dictionary = Achievements.by_id("wonOneCity_1")
	var leaked := false
	for c in list.get_children():
		for l in c.find_children("*", "Label", true, false):
			if (l as Label).text.contains(Achievements.text(hidden.name, I18n.lang)):
				leaked = true
	if leaked or list.get_child_count() == 0:
		_fail("a locked hidden achievement shows its name (or the section is empty)")
		return
	await _shot("phone_hidden")

	# search
	page.cat = ""
	page.status = "all"
	page.query = "qwertyzz"
	page._build()
	await _frames(4)
	if page.find_child("NothingFound", true, false) == null:
		_fail("a search that matches nothing must say so")
		return
	page.query = Achievements.text(Achievements.by_id("kills_25").name, I18n.lang)
	page._build()
	await _frames(4)
	list = page.find_child("AchievementList", true, false)
	if list.get_child_count() < 1 or list.find_child("Ach_kills_25", false, false) == null:
		_fail("search by name did not find the card")
		return

	# filters: one rarity, one section
	page.query = ""
	page.rarity = "legendary"
	page.cat = "military"
	page._build()
	await _frames(4)
	list = page.find_child("AchievementList", true, false)
	for c in list.get_children():
		var a := Achievements.by_id(String(c.name).substr(4))
		if a.rarity != "legendary" or a.cat != "military":
			_fail("filter let through " + String(c.name))
			return
	page.rarity = ""
	page.cat = ""
	page._build()

	# a wide window: two columns, the side menu
	get_window().size = Vector2i(1280, 800)
	await _frames(15)
	page = get_tree().current_scene
	list = page.find_child("AchievementList", true, false)
	if list == null or list.columns < 2:
		_fail("wide window must show the cards in columns")
		return
	await _shot("wide")

	# the popup: three cards, then "+1 more"
	Awards.celebrate(["kills_25", "won_1", "wonOneCity_1", "played_5"])
	await _frames(40)
	if Awards._layer == null or Awards._layer.get_child_count() == 0:
		_fail("the unlock popup did not show")
		return
	await _shot("popup")

	# every text has its translation (texts asked for in another language with none are collected)
	for lang in App.LANGS.map(func(x): return x[0]).filter(func(c): return c != "az"):
		I18n.lang = lang
		I18n.missing = {}
		App.go("achievements")
		await _frames(10)
		get_tree().current_scene.status = "locked"
		get_tree().current_scene._build()
		await _frames(4)
		for id in ["kills_25", "played_5"]:
			Awards.popup_card(id).free()
		Awards.popup_card("+2").free()
		if not (I18n.missing as Dictionary).is_empty():
			_fail("%s: texts without translation: %s" % [lang, (I18n.missing as Dictionary).keys()])
			return
		await _shot("wide_" + lang)
	I18n.missing = null
	I18n.lang = "az"

	# the profile shows the count and the chosen title
	App.go("profile")
	await _frames(15)
	if get_tree().current_scene.find_child("AchievementsSection", true, false) == null:
		_fail("the profile has no achievements section")
		return
	await _shot("profile")

	# on a phone the popup is one small card at the top, not a curtain over the screen
	get_window().size = Vector2i(540, 1170)
	await _frames(10)
	for c in Awards._layer.get_children():
		c.queue_free()
	Awards._queue.clear()
	Awards._showing = false
	Awards.celebrate(["kills_25"])
	await _frames(30)
	var card: Control = Awards._layer.get_child(Awards._layer.get_child_count() - 1)
	if card.size.y > 160.0:
		_fail("the phone popup is %d px tall: it must stay one row" % int(card.size.y))
		return
	await _shot("popup_phone")

	# during a game unlocks wait, and come all together when it ends
	Awards.hold_popups(true)
	var before := Awards._layer.get_child_count()
	Awards.celebrate(["won_1"])
	await _frames(5)
	if Awards._layer.get_child_count() != before or Awards._held.size() != 1:
		_fail("a popup showed during the game")
		return
	Awards.hold_popups(false)
	if not Awards._held.is_empty():
		_fail("the held unlocks were not shown after the game")
		return
	Net.token = ""
	print("ACHIEVEMENT_SHOTS_OK ", OUT)
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")


func _fail(reason: String) -> void:
	push_error("ACHIEVEMENT_SHOTS_FAILED: " + reason)
	Net.token = ""
	get_tree().quit(1)


static func _tmp_dir(name: String) -> String:
	var root := OS.get_environment("TEMP") if OS.get_name() == "Windows" else "/tmp"
	return root.replace("\\", "/").path_join(name) + "/"
