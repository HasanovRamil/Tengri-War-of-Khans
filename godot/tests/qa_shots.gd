extends Node
## Screenshots of every menu screen and every window those screens open, in a phone and a PC
## window and in every language, for a person to look at:
##   godot --path godot --rendering-driver opengl3 res://tests/qa_shots.tscn
## QA_WIDE=1: 1280×800 PC window. QA_LANG=en: one language only (default: all).
## With QA_LOGIN / QA_PASSWORD (a real account) the logged-in screens are shot too.
## The shots go to <tmp>/godot_qa[_wide]/. Nothing is bought, deleted or changed on the account.

var OUT := ""
var _size := Vector2i(540, 1170)
var errors: Array = []
var ctx := ""

const SKIP := ["Effektlər", "Musiqi", "Səs cavabı", "Tam ekran (F11)", "Pəncərə rejimi (Esc)", "Oyundan çıx", "Çıxış", "Hesabı sil", "Şifrəni dəyiş", "Al", "Satın al", "Sil", "Rədd et"]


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
	var wide := OS.get_environment("QA_WIDE") == "1"
	_size = Vector2i(1280, 800) if wide else Vector2i(540, 1170)
	var root := OS.get_environment("TEMP").replace("\\", "/") if OS.get_name() == "Windows" else "/tmp"
	OUT = root.path_join("godot_qa_wide" if wide else "godot_qa") + "/"
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await _frames(2)
	App.seen_once("first_ai_game")
	var keep_lang: String = I18n.lang
	var langs: Array = App.LANGS.map(func(x): return x[0])
	if OS.get_environment("QA_LANG") != "":
		langs = [OS.get_environment("QA_LANG")]
	var login := OS.get_environment("QA_LOGIN")
	var logged := false
	if login != "":
		var r: Dictionary = await Net.login(login, OS.get_environment("QA_PASSWORD"))
		logged = r.ok
		print("login: ", r.ok, " ", r.error)
	for l in langs:
		I18n.lang = l
		await _screen(l, "home", func(): pass)
		await _popups(l, "home")
		await _screen(l, "academy", func(): pass)
		await _screen(l, "setup_ai", func(): Setup.mode = "ai", "setup")
		await _setup_steps(l)
		await _screen(l, "setup_hotseat", func(): Setup.mode = "hotseat", "setup")
		await _screen(l, "store", func(): StoreScreen.return_to_scene = "home")
		await _screen(l, "achievements", func(): pass)
		if logged:
			await _screen(l, "online", func(): pass)
			await _screen(l, "profile", func(): Profile.return_to_scene = "home")
			await _screen(l, "friends", func(): Friends.invite_game = "")
			await _screen(l, "setup_create", func(): Setup.mode = "create", "setup")
		else:
			await _screen(l, "account", func(): AccountScreen.return_to_scene = "online")
	I18n.lang = keep_lang
	print("===== %d errors =====" % errors.size())
	var seen := {}
	for e in errors:
		var key: String = e.split(" :: ")[1]
		if not seen.has(key):
			seen[key] = true
			print("ERR ", e)
	get_tree().quit(1 if errors.size() else 0)


func _screen(l: String, name: String, prep: Callable, scene := "") -> void:
	ctx = "%s %s" % [l, name]
	prep.call()
	get_tree().change_scene_to_file("res://scenes/%s.tscn" % (scene if scene != "" else name))
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = _size
	await _frames(12)
	for i in 40:
		var s = get_tree().current_scene
		if s != null and s.get("loading") != true:
			break
		await _frames(3)
	await _frames(4)
	await _shot("%s_%s" % [l, name])
	# a long screen: its bottom too
	var sc := _first_scroll(get_tree().current_scene)
	if sc != null and sc.get_v_scroll_bar().max_value > sc.size.y + 40:
		sc.scroll_vertical = int(sc.get_v_scroll_bar().max_value)
		await _frames(4)
		await _shot("%s_%s_end" % [l, name])


## Each button of the home screen that opens a window over it: shot with the window open
func _popups(l: String, name: String) -> void:
	var count := _buttons(get_tree().current_scene).size()
	for i in count:
		await _screen_quiet(name)
		var bs := _buttons(get_tree().current_scene)
		if i >= bs.size():
			break
		var b: BaseButton = bs[i]
		var text := _text_of(b)
		if _skip(text) or _skip(b.tooltip_text) or b.name == "Quit":
			continue
		var before := get_tree().current_scene
		var kids := _count(before)
		ctx = "%s %s → %s" % [l, name, text]
		b.pressed.emit()
		await _frames(10)
		if get_tree().current_scene == before and _count(before) > kids + 3:
			await _shot("%s_%s_pop%d" % [l, name, i])


func _setup_steps(l: String) -> void:
	var st = get_tree().current_scene
	if st == null or st.get("step") == null:
		return
	st.size_id = "massive"
	st._build()
	await _frames(6)
	await _shot("%s_setup_massive" % l)
	st.step = 1
	st._build()
	await _frames(8)
	await _shot("%s_setup_states" % l)


func _screen_quiet(name: String) -> void:
	get_tree().change_scene_to_file("res://scenes/%s.tscn" % name)
	await _frames(10)


func _first_scroll(n: Node) -> ScrollContainer:
	if n == null:
		return null
	if n is ScrollContainer and n.is_visible_in_tree():
		return n
	for c in n.get_children():
		var r := _first_scroll(c)
		if r != null:
			return r
	return null


func _skip(text: String) -> bool:
	text = text.lstrip("⇥♛→←✕🗑🔑 ").strip_edges().to_lower()
	for a in SKIP:
		if text == a.to_lower() or text == I18n.t(a).to_lower():
			return true
	return false


func _buttons(n: Node) -> Array:
	var out := []
	_collect(n, out)
	return out


func _collect(n: Node, out: Array) -> void:
	if n == null:
		return
	if n is CanvasItem and not n.is_visible_in_tree():
		return
	if n is BaseButton and not n.disabled and n.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		out.append(n)
	for c in n.get_children():
		_collect(c, out)


func _text_of(b: BaseButton) -> String:
	if b is Button and b.text != "":
		return b.text
	var parts := []
	_labels(b, parts)
	return " ".join(parts) if parts.size() else "<%s>" % b.name


func _labels(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is Label and c.text != "":
			out.append(c.text)
		_labels(c, out)


func _count(n: Node) -> int:
	if n == null or not is_instance_valid(n):
		return 0
	var k := 1
	for c in n.get_children():
		k += _count(c)
	return k


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
