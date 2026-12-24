extends Node
## Visits every menu screen, presses every button on it one by one (the screen is opened again
## before each press) and writes where each button went, and any error it caused:
##   godot --path godot --rendering-driver opengl3 res://tests/nav_crawl.tscn
## With TENGRI_SERVER (a local server with DEV_SHOW_CODE=1) the logged-in screens are visited too.
## NAV_WIDE=1 uses a 1280×800 PC window. Screenshots of each screen go to <tmp>/godot_nav[_wide]/.
## Exit 1 when a button caused a script error.
const Privacy := preload("res://scripts/ui/privacy.gd")
## the server asks the age at sign-up: an adult, so no parent's consent
const SIGNUP_AGE := {"birthYear": 1990, "birthMonth": 5, "parentConsent": false}

var OUT := ""
var errors: Array = []
var ctx := ""
var report: Array = []

## buttons that would leave the app, open a web browser or delete data
const AVOID := ["Oyundan çıx", "Çıxış", "Hesabı sil", "Al", "Satın al", "Sil", "Rədd et", "Bax", "Azərbaycanca", "Türkçe", "English", "Русский", "Şifrəni dəyiş"]
var _size := Vector2i(540, 1170)
var _lang := "az" ## NAV_LANG=en also lists the texts that have no translation


class Catch extends Logger:
	var owner_node
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, _error_type: int, script_backtrace: Array[ScriptBacktrace]) -> void:
		var where := "%s:%d %s" % [file, line, function]
		if script_backtrace.size() > 0:
			where = script_backtrace[0].format(0, 4).strip_edges().replace("\n", " | ")
		owner_node.call_deferred("_note", "%s %s @ %s" % [code, rationale, where])
	func _log_message(_message: String, _error: bool) -> void:
		pass


func _note(s: String) -> void:
	if "PNG" in s or "Can't save" in s:
		return
	errors.append("%s :: %s" % [ctx, s])


func _ready() -> void:
	var c := Catch.new()
	c.owner_node = self
	OS.add_logger(c)
	var wide := OS.get_environment("NAV_WIDE") == "1"
	_size = Vector2i(1280, 800) if wide else Vector2i(540, 1170)
	_lang = OS.get_environment("NAV_LANG") if OS.get_environment("NAV_LANG") != "" else "az"
	if _lang != "az":
		I18n.missing = {}
	get_window().size = _size
	var root := OS.get_environment("TEMP").replace("\\", "/") if OS.get_name() == "Windows" else "/tmp"
	OUT = root.path_join("godot_nav_wide" if wide else "godot_nav") + ("" if _lang == "az" else "_" + _lang) + "/"
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().process_frame
	await get_tree().process_frame
	App.seen_once("first_ai_game")
	Net.logout()
	var screens := [
		["home", func(): pass],
		["academy", func(): pass],
		["setup", func(): Setup.mode = "ai"],
		["setup", func(): Setup.mode = "hotseat"],
		["store", func(): StoreScreen.return_to_scene = "home"],
		["account", func(): AccountScreen.return_to_scene = "online"],
		["achievements", func(): pass],
		["collection", func(): CollectionScreen.detail_id = ""],
		["leaderboard", func(): pass],
		["streak", func(): pass],
	]
	await _crawl(screens)
	if OS.get_environment("TENGRI_SERVER") != "":
		if await _login():
			await _crawl([
				["home", func(): pass],
				["online", func(): pass],
				["profile", func(): Profile.return_to_scene = "home"],
				["friends", func(): Friends.invite_game = ""],
				["setup", func(): Setup.mode = "create"],
				["store", func(): StoreScreen.return_to_scene = "online"],
				["mail", func(): pass],
				["ledger", func(): pass],
				["complaints", func(): pass],
				["leaderboard", func(): pass],
				["streak", func(): pass],
			], "in")
		else:
			errors.append("sign-up :: the signed-in screens were NOT visited")
		Net.logout()
	print("\n===== NAV REPORT =====")
	for r in report:
		print(r)
	if I18n.missing != null:
		print("===== %d texts without a translation (%s) =====" % [I18n.missing.size(), _lang])
		for k in I18n.missing:
			print("MISSING ", k)
	print("===== %d errors =====" % errors.size())
	var seen := {}
	for e in errors:
		var key: String = e.split(" :: ")[1]
		if not seen.has(key):
			seen[key] = true
			print("ERR ", e)
	get_tree().quit(1 if errors.size() else 0)


func _login() -> bool:
	var stamp := str(Time.get_ticks_usec() % 100000)
	var r: Dictionary = await Net.start_signup("Nav" + stamp, "nav%s@example.com" % stamp, "parol123", Privacy.version(), SIGNUP_AGE)
	if not r.ok:
		print("login failed: ", r)
		return false
	r = await Net.finish_signup("nav%s@example.com" % stamp, str(r.data.devCode))
	return r.ok


func _open(scene: String, prep: Callable) -> void:
	prep.call()
	I18n.lang = _lang
	get_tree().change_scene_to_file("res://scenes/%s.tscn" % scene)
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = _size
	await _frames(12)
	# screens that load from the server
	for i in 40:
		var s = get_tree().current_scene
		if s != null and s.get("loading") != true:
			break
		await _frames(3)
	await _frames(4)


func _crawl(screens: Array, tag := "out") -> void:
	for sc in screens:
		var name: String = sc[0]
		var label := "%s(%s)%s" % [name, Setup.mode if name == "setup" else "", "" if tag == "out" else "+login"]
		if name == "setup":
			sc[1].call()
			label = "setup(%s)%s" % [Setup.mode, "" if tag == "out" else "+login"]
		ctx = label + " open"
		await _open(name, sc[1])
		await _shot(label.replace("(", "_").replace(")", "").replace("+", "_"))
		var bs := _buttons(get_tree().root)
		report.append("== %s: %d buttons" % [label, bs.size()])
		if OS.get_environment("NAV_SHOTS_ONLY") == "1":
			continue
		for i in bs.size():
			await _open(name, sc[1])
			var now := _buttons(get_tree().root)
			if i >= now.size():
				break
			var b: BaseButton = now[i]
			var text := _text_of(b)
			if _avoid(text) or _avoid(b.tooltip_text):
				report.append("   [%d] %-34s  (not pressed)" % [i, text])
				continue
			ctx = "%s → %s" % [label, text]
			var before_kids := get_tree().root.get_child_count()
			var before_scene: Node = get_tree().current_scene
			var before_inner := _sig(before_scene)
			var err_before := errors.size()
			b.pressed.emit()
			await _frames(10)
			var after: Node = get_tree().current_scene
			var where := ""
			if after != before_scene:
				where = "→ " + (after.scene_file_path.get_file().get_basename() if after else "?")
			elif get_tree().root.get_child_count() != before_kids:
				where = "opens a window"
			elif is_instance_valid(before_scene) and _sig(before_scene) != before_inner:
				where = "changes the screen"
			else:
				where = "NOTHING HAPPENS"
			var bad := "  !! ERROR" if errors.size() > err_before else ""
			report.append("   [%d] %-34s  %s%s" % [i, text, where, bad])
			# close windows opened on the root
			for k in get_tree().root.get_children():
				if k is Window and k != get_window():
					k.queue_free()


func _avoid(text: String) -> bool:
	text = text.lstrip("⇥♛→←✕ ").strip_edges()
	for a in AVOID:
		if text.strip_edges().to_lower() == a.to_lower() or text.strip_edges().to_lower() == I18n.t(a).to_lower():
			return true
	return text.findn(I18n.t("Oyundan çıx")) >= 0 or text.findn(I18n.t("Hesabı sil")) >= 0


func _buttons(n: Node) -> Array:
	var out := []
	_collect(n, out)
	return out


func _collect(n: Node, out: Array) -> void:
	if n == self:
		return
	if n is CanvasItem and not n.is_visible_in_tree():
		return
	if n is BaseButton and not n.disabled and n.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		out.append(n)
	for c in n.get_children():
		_collect(c, out)


func _text_of(b: BaseButton) -> String:
	var t := ""
	if b is Button and b.text != "":
		t = b.text
	else:
		var parts := []
		_labels(b, parts)
		t = " ".join(parts)
	if t == "":
		t = "<%s>" % b.name
	t = t.replace("\n", " ")
	return t.substr(0, 34)


func _labels(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is Label and c.text != "":
			out.append(c.text)
		_labels(c, out)


## What the screen shows: its node count, the visible texts and which buttons look chosen
## (a screen that rebuilds itself with the same nodes but another option lit counts as changed)
func _sig(n: Node) -> String:
	var parts := PackedStringArray([str(_count_nodes(n))])
	_sig_walk(n, parts)
	return "|".join(parts)


func _sig_walk(n: Node, parts: PackedStringArray) -> void:
	if n == null or not is_instance_valid(n):
		return
	if n is CanvasItem and not n.visible:
		return
	if n is Label or n is Button or n is LineEdit:
		parts.append(n.text)
	if n is Button:
		var sb = n.get_theme_stylebox("normal")
		if sb is StyleBoxFlat:
			parts.append(sb.bg_color.to_html())
	for c in n.get_children():
		_sig_walk(c, parts)


func _count_nodes(n: Node) -> int:
	if n == null or not is_instance_valid(n):
		return 0
	var k := 1
	for c in n.get_children():
		k += _count_nodes(c)
	return k


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
