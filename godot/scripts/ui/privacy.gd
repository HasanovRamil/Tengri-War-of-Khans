extends RefCounted
## Privacy: the privacy rules (shared/privacy.json: the same text the server shows on /privacy, in az / en / tr / ru)
## and the window that shows them. Its version goes up when the text changes in an important way: the server
## keeps which version each account accepted, and the app asks again when it is lower (Store.sync_account).
## The window opens three ways:
##   "read"     from Ayarlar: only «Bağla»
##   "signup"   from the sign-up form: «Bağla» and «Oxudum, qəbul edirəm» (that one ticks the box)
##   "required" an account that has not accepted this version: «Oxudum, qəbul edirəm», «Hesabdan çıx» or
##              «Sonra» (only the game against the computer, which needs no account),
##              and a tap outside does not close it; the birth year and month are asked too (age.gd)
## Used through `const Privacy := preload("res://scripts/ui/privacy.gd")`: no class_name, so adding it did
## not change the global classes (a Windows pack update is enough, no new installer).

const Age := preload("res://scripts/ui/age.gd")

static var _data := {}
## the age answer in the "required" window (the rules are global since version 2: the country's minimum age, a parent under 18)
static var age_answer := {"year": 0, "month": 0, "parent": false}
## the player chose an age under the minimum once: the next press deletes the account
static var _under_warned := false
## the "required" window is up (sync_account runs often: one window is enough)
static var asking := false
## «Sonra» was pressed: no more asking on the offline pages; App.go asks again before one of ONLINE_SCENES
static var postponed := false
const ONLINE_SCENES := ["online", "lobby", "friends", "store", "profile", "leaderboard", "mail", "streak", "ledger", "complaints"]


static func data() -> Dictionary:
	if _data.is_empty():
		var d = JS.load_json("res://shared/privacy.json")
		_data = d if d is Dictionary else {}
	return _data


static func version() -> int:
	return int(data().get("version", 1))


## The text in the chosen language; English when there is none (Azerbaijani for Turkish)
static func text() -> Dictionary:
	var texts: Dictionary = data().get("texts", {})
	return texts.get(I18n.lang, texts.get(I18n.fallback(), texts.get("az", {})))


## Paragraphs as BBCode: **bold** → [b], lines that start with "• " become one bulleted list
static func bbcode(paras: Array) -> String:
	var re := RegEx.create_from_string("\\*\\*(.+?)\\*\\*")
	var out := PackedStringArray()
	var items := PackedStringArray()
	for p in paras:
		var s: String = re.sub(String(p).replace("[", "[lb]"), "[b]$1[/b]", true)
		if s.begins_with("• "):
			items.append(s.substr(2))
			continue
		if items.size():
			out.append("[ul]" + "\n".join(items) + "[/ul]")
			items.clear()
		out.append(s)
	if items.size():
		out.append("[ul]" + "\n".join(items) + "[/ul]")
	return "\n".join(out)


static func _rich(bb: String, size := 19, color := UiKit.TEXT) -> RichTextLabel:
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.scroll_active = false
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_theme_font_override("normal_font", UiKit.font("Commissioner_500Medium"))
	t.add_theme_font_override("bold_font", UiKit.font("Commissioner_700Bold"))
	t.add_theme_font_size_override("normal_font_size", size)
	t.add_theme_font_size_override("bold_font_size", size)
	t.add_theme_color_override("default_color", color)
	t.add_theme_constant_override("paragraph_separation", 8)
	t.add_theme_constant_override("line_separation", 3)
	t.text = bb
	return t


## Opens the window over `host`. `on_accept` runs on «Oxudum, qəbul edirəm»: it may await, and returns ""
## when all is well or an error to show (the window then stays open). `on_leave` runs on «Hesabdan çıx».
## Returns the dark cover that holds the window (tests press its buttons).
static func open(host: Control, mode := "read", on_accept := Callable(), on_leave := Callable(), on_later := Callable()) -> Control:
	var t := text()
	var cover := ColorRect.new()
	cover.color = Color(0.01, 0.03, 0.07, 0.8)
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_STOP
	cover.set_meta("privacy", mode)
	var close := func():
		if is_instance_valid(cover):
			cover.queue_free()
	if mode != "required":
		cover.gui_input.connect(func(e: InputEvent):
			if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.pressed:
				close.call())
	host.add_child(cover)
	var view := host.get_viewport_rect().size
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(center)
	var panel := PanelContainer.new()
	var ps := UiKit.box(UiKit.PANEL, 24, UiKit.GOLD)
	ps.set_border_width_all(2)
	ps.set_content_margin_all(0)
	ps.shadow_color = Color(0, 0, 0, 0.55)
	ps.shadow_size = 18
	panel.add_theme_stylebox_override("panel", ps)
	panel.custom_minimum_size.x = minf(760.0, view.x - 28.0)
	panel.gui_input.connect(func(_e: InputEvent): panel.accept_event())
	center.add_child(panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	panel.add_child(outer)

	# --- the head: a scroll in a gold ring, the title and (not when it must be answered) a round ✕
	var head := MarginContainer.new()
	for k in ["left", "right"]:
		head.add_theme_constant_override("margin_" + k, 18)
	head.add_theme_constant_override("margin_top", 16)
	head.add_theme_constant_override("margin_bottom", 4)
	outer.add_child(head)
	var hr := HBoxContainer.new()
	hr.add_theme_constant_override("separation", 12)
	head.add_child(hr)
	var emblem := PanelContainer.new()
	emblem.add_theme_stylebox_override("panel", UiKit.disc(Color("1e1812"), 52, UiKit.GOLD, 8))
	emblem.custom_minimum_size = Vector2(52, 52)
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ic := TextureRect.new()
	ic.texture = UiKit.art("b_scroll")
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	emblem.add_child(ic)
	hr.add_child(emblem)
	var title := UiKit.title(I18n.t("Qaydalar"), 30)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hr.add_child(title)
	if mode != "required":
		hr.add_child(UiKit._close_button(close))
	outer.add_child(UiKit._ornament_rule())

	# --- the text, scrolled: the full title, the date, the intro and the ten parts
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.set_meta("privacy_scroll", true)
	outer.add_child(sc)
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k in ["left", "right"]:
		m.add_theme_constant_override("margin_" + k, 22)
	m.add_theme_constant_override("margin_top", 4)
	m.add_theme_constant_override("margin_bottom", 8)
	sc.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	m.add_child(v)
	if mode == "required":
		var why := UiKit.label(I18n.t("Məxfilik qaydaları yenilənib. Onlayn oynamağa davam etmək üçün oxu və qəbul et."), 20, UiKit.GOLD, true)
		v.add_child(why)
	var head_title := UiKit.label(String(t.get("title", "")), 24, UiKit.GOLD)
	head_title.add_theme_font_override("font", UiKit.font("Alegreya_800ExtraBold"))
	v.add_child(head_title)
	v.add_child(UiKit.label(String(t.get("updated", "")), 16, UiKit.DIM))
	v.add_child(_rich(bbcode(t.get("intro", []))))
	for sec in t.get("sections", []):
		var h := UiKit.label(String(sec.get("title", "")), 22, UiKit.GOLD, true)
		h.add_theme_font_override("font", UiKit.font("Alegreya_800ExtraBold"))
		v.add_child(h)
		v.add_child(_rich(bbcode(sec.get("paras", []))))

	# --- the buttons stay at the bottom, outside the scroll
	var foot := MarginContainer.new()
	for k in ["left", "right"]:
		foot.add_theme_constant_override("margin_" + k, 18)
	foot.add_theme_constant_override("margin_top", 10)
	foot.add_theme_constant_override("margin_bottom", 16)
	outer.add_child(foot)
	var fv := VBoxContainer.new()
	fv.add_theme_constant_override("separation", 8)
	foot.add_child(fv)
	if mode == "required":
		fv.add_child(Age.form(age_answer, func(): _under_warned = false))
	var err := UiKit.label("", 18, Color("ff8a80"), true)
	err.visible = false
	fv.add_child(err)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	fv.add_child(row)
	var buttons: Array[Button] = []
	if mode == "read":
		buttons.append(UiKit.button(I18n.t("Bağla"), close, "second"))
	else:
		var second := UiKit.button(I18n.t("Hesabdan çıx") if mode == "required" else I18n.t("Bağla"), func():
			if mode == "required" and on_leave.is_valid():
				on_leave.call()
			close.call(), "second")
		second.set_meta("privacy_button", "leave" if mode == "required" else "close")
		buttons.append(second)
		# a lambda keeps the value a variable had when it was made: connect after the button exists
		var accept := UiKit.button(I18n.t("Oxudum, qəbul edirəm"), func(): pass, "main")
		accept.pressed.connect(func():
			if accept.disabled:
				return
			accept.disabled = true
			err.visible = false
			var problem = ""
			if on_accept.is_valid():
				problem = await on_accept.call()
			if not is_instance_valid(cover):
				return
			if problem is String and problem != "":
				err.text = problem
				err.visible = true
				accept.disabled = false
				return
			close.call())
		accept.set_meta("privacy_button", "accept")
		buttons.append(accept)
	for b in buttons:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 64
		row.add_child(b)
	if mode == "required" and on_later.is_valid():
		var later := UiKit.button(I18n.t("Sonra, kompüterə qarşı oynayacağam"), func():
			on_later.call()
			close.call(), "link")
		later.set_meta("privacy_button", "later")
		fv.add_child(later)
	if buttons.size() == 1:
		buttons[0].set_meta("privacy_button", "close")

	# the window fills the screen's height less a margin; the text scrolls inside
	var fit := func():
		if is_instance_valid(sc):
			var room := host.get_viewport_rect().size.y - 40.0 - head.get_combined_minimum_size().y - foot.get_combined_minimum_size().y - 22.0
			sc.custom_minimum_size.y = maxf(160.0, minf(m.get_combined_minimum_size().y, room))
	m.minimum_size_changed.connect(fit)
	fit.call_deferred()
	panel.modulate.a = 0.0
	var tw := panel.create_tween()
	tw.tween_property(panel, "modulate:a", 1.0, 0.16)
	return cover


## The "required" window over everything (any screen), for an account that has not accepted this version:
## accepting tells the server, «Hesabdan çıx» signs out and goes home.
## the server could not take the acceptance (not about the age): do not ask again until the app restarts
static var let_pass := false


## «Sonra» (or Android's Back): the window closes; an account page goes home, where the computer game is
static func put_off(tree: SceneTree) -> void:
	postponed = true
	var layer := tree.root.get_node_or_null("PrivacyAsk")
	if layer != null:
		asking = false
		layer.queue_free()
	var scene := tree.current_scene
	# a frame later: the page may still be opening (App.go asked and then changed the scene)
	(func():
		scene = tree.current_scene
		if scene == null:
			return
		var name := scene.scene_file_path.get_file().get_basename()
		if name in ONLINE_SCENES or (name == "game" and scene.get("mode") == "online"):
			App.go_home_offline()).call_deferred()


static func ask_again(tree: SceneTree) -> void:
	if asking or let_pass or postponed or tree == null:
		return
	asking = true
	var layer := CanvasLayer.new()
	layer.layer = 90
	layer.name = "PrivacyAsk"
	tree.root.add_child(layer)
	var host := Control.new()
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.theme = UiKit.theme()
	layer.add_child(host)
	_under_warned = false
	Age.refresh()
	var cover := open(host, "required", func():
		var a := age_answer
		var why := Age.problem(int(a.year), int(a.month), a.parent == true)
		if why == Age.UNDER and not _under_warned:
			_under_warned = true
			return I18n.t("{age} yaşın tamam deyilsə, hesabın və bütün məlumatların silinəcək. Doğrudursa, yenidən bas.", {"age": Age.min_age()})
		if why != "" and why != Age.UNDER:
			return I18n.t(why)
		var r: Dictionary = await Net.accept_privacy(version(), Age.body(int(a.year), int(a.month), a.parent == true))
		if not r.ok and r.data is Dictionary and r.data.get("deleted", false) == true:
			# the server deleted the account and signed the player out: home, and no sign-up today on this device
			Age.block(int(r.data.get("minAge", 0)))
			var scene := tree.current_scene
			if scene != null and scene.scene_file_path.get_file().get_basename() in ["online", "profile", "lobby", "friends", "store"]:
				App.go.call_deferred("home")
			return ""
		# only an answer about the age keeps the window open (the player can correct it). Any other
		# refusal (an older server, no internet) never traps the player: the window closes, the game
		# goes on and asks again later. No forced update on a phone (huseyn, 20 Dec 2026).
		if not r.ok and r.data is Dictionary and r.data.has("minAge"):
			return String(r.error)
		if not r.ok:
			let_pass = true
		return "",
	func():
		Net.logout()
		var scene := tree.current_scene
		if scene != null and scene.scene_file_path.get_file().get_basename() in ["online", "profile", "lobby", "friends"]:
			App.go("home"),
	func(): put_off(tree))
	cover.tree_exited.connect(func():
		asking = false
		if is_instance_valid(layer):
			layer.queue_free())
