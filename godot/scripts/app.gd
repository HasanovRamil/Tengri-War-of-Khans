extends Node
## Autoload "App": what lives across screens — the chosen language, the game being started
## or continued, and the one saved offline game (user://save.json).

const Privacy := preload("res://scripts/ui/privacy.gd")
const SETTINGS := "user://settings.cfg"
const SAVE := "user://save.json"
const LANGS := [["az", "Azərbaycanca"], ["tr", "Türkçe"], ["en", "English"], ["ru", "Русский"], ["es", "Español"], ["pt", "Português"], ["de", "Deutsch"], ["fr", "Français"], ["id", "Bahasa Indonesia"], ["zh", "简体中文"], ["ja", "日本語"], ["ko", "한국어"]]

## Text size, chosen in Settings: -2 … +2 (0 = the middle, which is already a little larger than
## the sizes written in the code). Every font size set on a control is multiplied when the control
## enters the tree (see _scale_text), so screens built later follow the choice.
const TEXT_FACTORS := [0.88, 0.96, 1.06, 1.18, 1.32]
var text_size := 0

## What the game screen should start: {"opts": {...}, "mode": "ai"|"hotseat"}, {"save": {...}} or {"online": id}
var pending := {}

## New players: until this many games against the computer are finished, "Oyunu qur" starts on Asan
const NEW_PLAYER_GAMES := 2
## phone notifications (Android only; does nothing elsewhere): scripts/reminders.gd
var reminders: Reminders
## notifications from the server (Android, the Play build): scripts/push.gd
var push: PushDevice


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		I18n.lang = cfg.get_value("app", "lang", _device_lang())
		text_size = clampi(int(cfg.get_value("app", "text_size", 0)), -2, 2)
		# the count of finished games came later: someone who played before it is not new
		if not cfg.has_section_key("app", "ai_games_done"):
			cfg.set_value("app", "ai_games_done", NEW_PLAYER_GAMES)
			cfg.save(SETTINGS)
	else:
		I18n.lang = _device_lang()
		# the very first start: a new player, counted from 0
		cfg.set_value("app", "ai_games_done", 0)
		cfg.save(SETTINGS)
	get_tree().node_added.connect(_on_node_added)
	# Android's Back closes a window or goes one screen back (go_back); without this it closed the whole game
	get_tree().quit_on_go_back = false
	reminders = Reminders.new()
	reminders.name = "Reminders"
	add_child(reminders)
	push = PushDevice.new()
	push.name = "Push"
	add_child(push)


func text_factor() -> float:
	return TEXT_FACTORS[text_size + 2]


func set_text_size(n: int) -> void:
	text_size = clampi(n, -2, 2)
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("app", "text_size", text_size)
	cfg.save(SETTINGS)
	UiKit.retheme()


func _on_node_added(n: Node) -> void:
	if n is Control:
		_scale_text.call_deferred(n)
		_let_finger_scroll(n)


## A list must scroll wherever the finger lands. Panels, buttons and cards stop touches by default, so a
## drag that began on one never reached its list: inside a list they pass it on (a tap still presses).
func _let_finger_scroll(c: Control) -> void:
	if c is ScrollContainer:
		# with no dead zone the smallest shake of a finger was a scroll, and the tap was lost
		if c.scroll_deadzone == 0:
			c.scroll_deadzone = 12
		return
	if c.mouse_filter != Control.MOUSE_FILTER_STOP or c is LineEdit or c is TextEdit or c is Range or c is TechTree:
		return
	var up := c.get_parent()
	while up is Control:
		if up is ScrollContainer:
			c.mouse_filter = Control.MOUSE_FILTER_PASS
			return
		up = up.get_parent()


## Multiply the font sizes set on one control by the chosen factor, once
func _scale_text(c) -> void:
	if not is_instance_valid(c) or c.has_meta("ts"):
		return
	c.set_meta("ts", true)
	var f := text_factor()
	if is_equal_approx(f, 1.0):
		return
	for k in ["font_size", "normal_font_size", "bold_font_size", "italics_font_size", "mono_font_size"]:
		if c.has_theme_font_size_override(k):
			c.add_theme_font_size_override(k, maxi(8, roundi(c.get_theme_font_size(k) * f)))


func _device_lang() -> String:
	var l := OS.get_locale_language()
	# older Android reports Indonesian with its old code "in"
	if l == "in":
		l = "id"
	for x in LANGS:
		if x[0] == l:
			return l
	return "az"


func set_lang(l: String) -> void:
	I18n.lang = l
	UiKit.refresh_fallbacks()
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("app", "lang", l)
	cfg.save(SETTINGS)


## True if this was seen before on this device; marks it seen (e.g. an online game's opening draw)
func seen_once(key: String) -> bool:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	if cfg.get_value("seen", key, false):
		return true
	cfg.set_value("seen", key, true)
	cfg.save(SETTINGS)
	return false


## Was this seen before on this device? (does not mark it)
func has_seen(key: String) -> bool:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	return bool(cfg.get_value("seen", key, false))


## Games against the computer played to the end (won or lost; not the lesson, one phone or online)
func ai_games_done() -> int:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	return int(cfg.get_value("app", "ai_games_done", 0))


func count_ai_game_done() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("app", "ai_games_done", int(cfg.get_value("app", "ai_games_done", 0)) + 1)
	cfg.save(SETTINGS)


func is_new_player() -> bool:
	return ai_games_done() < NEW_PLAYER_GAMES


## The difficulty a new player chose on "Oyunu qur" ("" = not chosen): kept while they are new
func picked_difficulty() -> String:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	return String(cfg.get_value("app", "difficulty_pick", ""))


func pick_difficulty(id: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("app", "difficulty_pick", id)
	cfg.save(SETTINGS)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back.call_deferred() # after the notification has gone through the tree


## Android's Back button: the top window closes, else the screen's own "‹" is pressed, in a game the menu
## opens, and on the home screen the game goes to the background. Close buttons are in the group UiKit.BACK_CLOSES.
func go_back() -> void:
	if get_tree().root.has_node("PrivacyAsk") and not get_tree().root.has_node("AgeSheet"):
		Privacy.put_off(get_tree()) # the same as «Sonra»: the game against the computer needs no account
		return
	var closers := get_tree().get_nodes_in_group(UiKit.BACK_CLOSES)
	closers.reverse()
	for b in closers:
		if b.is_visible_in_tree() and not _going(b):
			b.pressed.emit()
			return
	var s := get_tree().current_scene
	if s == null:
		return
	if s.scene_file_path.ends_with("/home.tscn"):
		Layout.quit_game()
	elif s.scene_file_path.ends_with("/game.tscn"):
		s._open_menu()
	elif s.get("_modal") is Node and is_instance_valid(s.get("_modal")):
		return # a chest is opening: wait for its button
	else:
		var back := s.find_child("Back", true, false) as BaseButton
		if back != null:
			back.pressed.emit()
		else:
			go("home")


## Is this node, or anything it stands in, already being removed?
func _going(n: Node) -> bool:
	while n != null:
		if n.is_queued_for_deletion():
			return true
		n = n.get_parent()
	return false


func go(scene: String) -> void:
	Net.track("screen", {"name": scene})
	if Privacy.postponed and (scene in Privacy.ONLINE_SCENES or (scene == "game" and pending.has("online"))):
		# «Sonra» was for the game against the computer: the account's own pages ask first
		Privacy.postponed = false
		Privacy.ask_again(get_tree())
	get_tree().change_scene_to_file("res://scenes/%s.tscn" % scene)


## Home after «Sonra» in the rules window
func go_home_offline() -> void:
	get_tree().change_scene_to_file("res://scenes/home.tscn")


func new_game(opts: Dictionary, mode: String, tutorial := false) -> void:
	send_left_game()
	pending = {"opts": opts, "mode": mode, "tutorial": tutorial}
	go("game")


## The lesson: a small map, one easy rival, the guide on
func start_tutorial() -> void:
	Data.ensure()
	var others: Array = Data.civ_ids.filter(func(c): return c != "gokturk")
	new_game({
		"seed": 20261125, "size": 12, "mapType": "pangea", "winMode": "score", "scoreLimit": 3000, "difficulty": "easy",
		"players": [{"civId": "gokturk", "isAI": false, "name": "Sən", "ruler": 2}, {"civId": others[randi() % others.size()], "isAI": true, "ruler": 0}],
	}, "ai", true)


## An online game: the game screen loads it from the server
func open_online(id: String) -> void:
	pending = {"online": id}
	go("game")


func continue_game() -> void:
	var s = load_save()
	if s == null:
		return
	pending = {"save": s}
	go("game")


# ---------- the saved game ----------


## {mode, state, orders, pending, current, v}
func save_game(data: Dictionary) -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f != null:
		data.v = 1
		f.store_string(JSON.stringify(data))


func load_save():
	if not FileAccess.file_exists(SAVE):
		return null
	var v = JS.load_json(SAVE)
	if typeof(v) != TYPE_DICTIONARY or not v.has("state"):
		return null
	# Massagetae were merged into the Saka: an older save plays on with the Saka
	if typeof(v["state"]) == TYPE_DICTIONARY and typeof(v["state"].get("players")) == TYPE_ARRAY:
		for p in v["state"]["players"]:
			if typeof(p) == TYPE_DICTIONARY and p.get("civId") == "massagetae":
				p["civId"] = "saka"
	return v


## A new game takes the place of the saved one: the old game against the computer still counts for the
## achievements as far as it was played (the server replays it; a game left halfway is not "played")
func send_left_game() -> void:
	var old = load_save()
	if old == null or old.get("mode") != "ai" or typeof(old.get("record")) != TYPE_DICTIONARY:
		return
	var awards := get_node_or_null("/root/Awards")
	if awards != null:
		awards.submit(old.record)


## Before a new game takes the place of a saved one: ask, with the way back into the saved game first.
## Without a saved game `start` runs at once.
func ask_new_game(host: Control, start: Callable) -> void:
	var saved = load_save()
	if saved == null:
		start.call()
		return
	var n := int(saved.state.get("round", 1))
	UiKit.ask(host, I18n.t("Yarımçıq oyunun var"), I18n.t("Yeni oyun başlasan, {n}-ci turda qalan oyunun silinəcək.", {"n": n}), [
		[I18n.t("Davam et") + " · " + I18n.t("Tur {n}", {"n": n}), "main", continue_game],
		[I18n.t("Yeni oyun"), "danger", start],
	])


## The choices of the last game set up against the computer ("Oyunu qur" opens with them)
func last_setup() -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	var v = cfg.get_value("app", "last_setup", {})
	return v if v is Dictionary else {}


func keep_setup(d: Dictionary) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("app", "last_setup", d)
	cfg.save(SETTINGS)


func clear_save() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
