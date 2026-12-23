extends Node
## Autoload "App": what lives across screens — the chosen language, the game being started
## or continued, and the one saved offline game (user://save.json).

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


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		I18n.lang = cfg.get_value("app", "lang", _device_lang())
		text_size = clampi(int(cfg.get_value("app", "text_size", 0)), -2, 2)
	else:
		I18n.lang = _device_lang()
	get_tree().node_added.connect(_on_node_added)
	# the phone's Back key closes what is open (go_back); by default it closed the whole app
	get_tree().quit_on_go_back = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()


## The phone's Back key: the same as tapping the ✕ or "‹" that lies on top. Those controls carry the meta
## "back" (true on a button, or the function that closes the window). With none: the game drops its choice
## or opens its menu, another screen goes home, and only the home screen leaves the app.
func go_back() -> void:
	var seen: Array[Control] = []
	_draw_order(get_tree().root, seen)
	var scene := get_tree().current_scene
	var at_home := scene != null and scene.scene_file_path.ends_with("/home.tscn")
	for i in range(seen.size() - 1, -1, -1):
		var c := seen[i]
		if not c.has_meta("back") or (c is BaseButton and c.disabled):
			continue
		# a window over it with no way back of its own (e.g. rules that must be accepted) keeps it closed
		var mid := c.get_global_rect().get_center()
		for j in range(i + 1, seen.size()):
			var over := seen[j]
			if over.mouse_filter == Control.MOUSE_FILTER_STOP and not c.is_ancestor_of(over) and over.get_global_rect().has_point(mid):
				if at_home:
					get_tree().quit()
				return
		if c is BaseButton:
			c.pressed.emit()
		else:
			c.get_meta("back").call()
		return
	if scene != null and scene.has_method("on_back"):
		scene.on_back()
	elif at_home:
		get_tree().quit()
	elif scene != null:
		go("home")


## Every visible control, the ones drawn on top last (canvas layers by their number)
func _draw_order(n: Node, out: Array[Control]) -> void:
	var layers: Array[CanvasLayer] = []
	_walk_layer(n, out, layers)
	while not layers.is_empty():
		layers.sort_custom(func(a, b): return a.layer < b.layer)
		var next: CanvasLayer = layers.pop_front()
		if next.visible:
			for c in next.get_children():
				_walk_layer(c, out, layers)


func _walk_layer(n: Node, out: Array[Control], layers: Array[CanvasLayer]) -> void:
	if n is CanvasLayer:
		layers.append(n)
		return
	if n.is_queued_for_deletion() or (n is CanvasItem and not n.visible):
		return
	if n is Control:
		out.append(n)
	for c in n.get_children():
		_walk_layer(c, out, layers)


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


func go(scene: String) -> void:
	get_tree().change_scene_to_file("res://scenes/%s.tscn" % scene)


func new_game(opts: Dictionary, mode: String, tutorial := false) -> void:
	_send_left_game()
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
func _send_left_game() -> void:
	var old = load_save()
	if old == null or old.get("mode") != "ai" or typeof(old.get("record")) != TYPE_DICTIONARY:
		return
	var awards := get_node_or_null("/root/Awards")
	if awards != null:
		awards.submit(old.record)


func clear_save() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
