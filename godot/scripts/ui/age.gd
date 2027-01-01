extends RefCounted
## The age question on sign-up and when the rules are accepted again (shared/privacy.json ageByCountry /
## adultAge): a new account needs accountAge (16) in every country; an account that exists keeps the age its
## country sets (16 in Germany, 14 in Korea, 13 elsewhere).
## Neutral: no year or month is chosen in advance, and the picker does not say which answer lets the player in.
## The server keeps only "under 18 or not"; the birth date itself is never stored. A player under that age gets no
## account, and this device remembers that answer for a day so the form cannot be retried with another year.
## Used through `const Age := preload("res://scripts/ui/age.gd")` (no class_name, like privacy.gd).

const UNDER := "Hesab yalnız {age} yaşdan yuxarı oyunçular üçündür"
const NEEDS_BIRTH := "Doğum ilini və ayını seç"
const NEEDS_PARENT := "18 yaşın tamam deyilsə, valideyninin və ya qanuni nümayəndənin razılığı lazımdır"
const PARENT_BOX := "Valideynim və ya qanuni nümayəndəm razıdır"
const FILE := "user://age_gate.cfg"
const Tg := preload("res://scripts/ui/tg.gd")
const RED := Color("ffa08c")
static var _limits := {}
## the minimum age the server named for this player (it also knows the IP's country); 0 = not asked yet
static var server_min := 0
const BLOCK_SECONDS := 24 * 3600


static func _limit(key: String, fallback):
	if _limits.is_empty():
		var d = JS.load_json("res://shared/privacy.json")
		_limits = d if d is Dictionary else {}
	return _limits.get(key, fallback)


## The device's region ("AZ" from "az_AZ"); "" when the locale names none. The server also looks at the IP's
## country and takes the stricter of the two.
static func country() -> String:
	var parts := OS.get_locale().replace("-", "_").split("_")
	for i in range(1, parts.size()):
		if parts[i].length() == 2:
			return parts[i].to_upper()
	return ""


## The minimum age: accountAge (16) on sign-up; signed in, the one of the player's country (ageByCountry; 13 elsewhere).
## With no region on the device the server decides (it knows the IP's country), so a signed-in player's form starts from 13.
static func min_age() -> int:
	var table: Dictionary = _limit("ageByCountry", {})
	var c := country()
	var local := int(table.get(c, _limit("minAge", 13))) if c != "" else int(_limit("minAge", 13))
	if Net.token == "":
		local = maxi(local, int(_limit("accountAge", 16)))
	return maxi(local, server_min)


## Asks the server which minimum age applies (the stricter of the IP's and the device's country). Call when a
## form with the age opens; on_done runs after the answer when the age changed.
static func refresh(on_done := Callable()) -> void:
	var before := min_age()
	# the last answer may be of a sign-up (16) and this one of an account that exists, or the other way round
	server_min = 0
	var r: Dictionary = await Net.call_api("GET", "/api/age?country=" + country())
	if r.ok and r.data is Dictionary and int(r.data.get("minAge", 0)) > 0:
		server_min = int(r.data.minAge)
		if min_age() != before and on_done.is_valid():
			on_done.call()


static func adult_age() -> int:
	return int(_limit("adultAge", 18))


## Whole months since the birth month (the day is not asked, so the month counts as not yet full)
static func months_old(year: int, month: int) -> int:
	var now := Time.get_date_dict_from_system(true)
	return int(now.year) * 12 + int(now.month) - 1 - (year * 12 + month - 1)


## "" (not answered yet), "under" (under the minimum age: no account), "minor" (up to 18: a parent must agree) or "adult"
static func status(year: int, month: int) -> String:
	if year <= 0 or month < 1 or month > 12:
		return ""
	var m := months_old(year, month)
	if m <= min_age() * 12:
		return "under"
	if m <= adult_age() * 12:
		return "minor"
	return "adult"


static func body(year: int, month: int, parent: bool) -> Dictionary:
	return {"birthYear": year, "birthMonth": month, "parentConsent": parent, "country": country()}


## The reason this answer cannot go on yet ("" = it can)
static func problem(year: int, month: int, parent: bool) -> String:
	match status(year, month):
		"":
			return NEEDS_BIRTH
		"under":
			return UNDER
		"minor":
			return "" if parent else NEEDS_PARENT
	return ""


static func blocked() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(FILE) != OK:
		return false
	return Time.get_unix_time_from_system() - float(cfg.get_value("age", "under_at", 0.0)) < BLOCK_SECONDS


## The minimum age the last refusal named (for the message while the device is blocked)
static func blocked_age() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(FILE) != OK:
		return min_age()
	return int(cfg.get_value("age", "min_age", min_age()))


## age: the minimum age that refused the answer (the server's, or this device's table)
static func block(age := 0) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("age", "under_at", Time.get_unix_time_from_system())
	cfg.set_value("age", "min_age", age if age > 0 else min_age())
	cfg.save(FILE)


## The refusal in the player's language: «Hesab yalnız 16 yaşdan yuxarı …»
static func under_text(age := 0) -> String:
	return I18n.t(UNDER, {"age": age if age > 0 else min_age()})


static func _u() -> float:
	return Tg.unit((Engine.get_main_loop() as SceneTree).root.get_visible_rect().size)


## The whole age part of a form: the picker, the parent's box when the answer is under 18, and the reason when
## it is under the minimum age. `st` holds {"year", "month", "parent"} and is changed in place; the part rebuilds itself.
static func form(st: Dictionary, on_change := Callable()) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(8 * _u()))
	box.set_meta("age_form", true)
	_fill(box, st, on_change)
	return box


static func _fill(box: VBoxContainer, st: Dictionary, on_change: Callable) -> void:
	if not is_instance_valid(box) or box.is_queued_for_deletion():
		return
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	var redo := func(): _fill.call_deferred(box, st, on_change)
	box.add_child(picker(int(st.get("year", 0)), int(st.get("month", 0)), func(y: int, m: int):
		st.year = y
		st.month = m
		if status(y, m) != "minor":
			st.parent = false
		redo.call()
		if on_change.is_valid():
			on_change.call()))
	match status(int(st.get("year", 0)), int(st.get("month", 0))):
		"minor":
			var t := tick_row(I18n.t(PARENT_BOX), st.get("parent", false) == true, func(on: bool):
				st.parent = on
				redo.call()
				if on_change.is_valid():
					on_change.call())
			t.set_meta("age_parent", true)
			box.add_child(t)
		"under":
			box.add_child(Tg.para(under_text(), 17.0, _u(), RED))


## «Doğum ilin və ayın: [İl ▾] [Ay ▾]». on_change(year, month) after each pick.
## A plank opens its own list in a window (sheet()), not Godot's drop-down: on a phone that drop-down did not
## follow the finger (a drag picked a row or did nothing), and the 100 years were 9 thin rows at a time.
static func picker(year: int, month: int, on_change: Callable) -> Control:
	var box := VBoxContainer.new()
	var u := _u()
	box.add_theme_constant_override("separation", roundi(4 * u))
	box.set_meta("age_picker", true)
	box.add_child(Tg.para(I18n.t("Doğum ilin və ayın"), 16.0, u, Tg.MUTED))
	var row := Tg.row(u, 8.0)
	box.add_child(row)
	var now_year := int(Time.get_date_dict_from_system(true).year)
	var years: Array = []
	for i in 100:
		years.append([str(now_year - i), now_year - i])
	var months: Array = []
	for i in 12:
		months.append([I18n.t(MONTHS[i]), i + 1])
	var st := {"year": year, "month": month}
	var y := _plank(I18n.t("İl"), years, year, 4, I18n.t("Doğum ilin"), func(v: int):
		st.year = v
		on_change.call(st.year, st.month))
	var m := _plank(I18n.t("Ay"), months, month, 3, I18n.t("Doğum ayın"), func(v: int):
		st.month = v
		on_change.call(st.year, st.month))
	y.set_meta("age_year", true)
	m.set_meta("age_month", true)
	row.add_child(y)
	row.add_child(m)
	box.add_child(Tg.para(I18n.t("Doğum tarixini saxlamırıq: yalnız 18 yaşdan kiçik olub-olmadığını qeyd edirik."), 15.0, u, Tg.MUTED, true, Tg.BODY))
	return box


const MONTHS := ["Yanvar", "Fevral", "Mart", "Aprel", "May", "İyun", "İyul", "Avqust", "Sentyabr", "Oktyabr", "Noyabr", "Dekabr"]


## The field that shows the choice (or «İl» / «Ay» before one) and opens the list. items: [[text, value]]
static func _plank(placeholder: String, items: Array, value: int, cols: int, title: String, on_pick: Callable) -> Button:
	var u := _u()
	var b := Button.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 46.0 * u
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.set_meta("ts", true)
	b.add_theme_font_override("font", UiKit.font(Tg.BOLD))
	b.add_theme_font_size_override("font_size", roundi(17 * u))
	b.add_theme_constant_override("outline_size", 0)
	for k in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Tg.TILE
		sb.border_color = Color("a9c6c4")
		sb.set_border_width_all(maxi(1, roundi(1.5 * u)))
		sb.content_margin_left = 12.0 * u
		sb.content_margin_right = 34.0 * u
		b.add_theme_stylebox_override(k, sb)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, Tg.TEXT)
	b.draw.connect(func():
		var m := Vector2(b.size.x - 19.0 * u, b.size.y / 2.0)
		b.draw_polyline(PackedVector2Array([m + Vector2(-6, -3) * u, m + Vector2(0, 3.5) * u, m + Vector2(6, -3) * u]), Tg.RIM, 2.8 * u, true))
	b.text = placeholder
	for it in items:
		if int(it[1]) == value:
			b.text = String(it[0])
	b.set_meta("age_value", value if b.text != placeholder else 0)
	b.pressed.connect(func():
		sheet(b, title, items, int(b.get_meta("age_value", 0)), cols, func(v: int):
			b.set_meta("age_value", v)
			for it in items:
				if int(it[1]) == v:
					b.text = String(it[0])
			on_pick.call(v)))
	return b


## A window over everything with the choices as big buttons in a grid; a long list (the years) scrolls with the
## finger, and a drag is never taken as a pick. on_pick(value), then the window closes; a tap outside closes it.
## Returns the window's cover (tests press its buttons: meta "age_choice" = the value).
static func sheet(from: Control, title: String, items: Array, value: int, cols: int, on_pick: Callable) -> Control:
	var tree := from.get_tree()
	var layer := CanvasLayer.new()
	layer.layer = 95
	layer.name = "AgeSheet"
	tree.root.add_child(layer)
	var u := _u()
	var host := Control.new()
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.theme = UiKit.theme()
	layer.add_child(host)
	var close := func():
		if is_instance_valid(layer):
			layer.queue_free()
	var cover := Tg.veil(host, false)
	cover.set_meta("age_sheet", true)
	cover.gui_input.connect(func(e: InputEvent):
		if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.pressed:
			close.call())
	var view := cover.get_viewport_rect().size
	var v := Tg.window(cover, u)
	Tg.window_head(v, title, u, close)
	var grid := GridContainer.new()
	grid.columns = cols
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", roundi(5 * u))
	grid.add_theme_constant_override("v_separation", roundi(5 * u))
	var row_h := 48.0 * u
	var rows := ceili(items.size() / float(cols))
	var full := rows * row_h + (rows - 1) * 5.0 * u
	var room := maxf(240.0 * u, view.y * 0.62)
	var sc: ScrollContainer = null
	if full > room:
		sc = ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.scroll_deadzone = 12
		sc.custom_minimum_size.y = room
		sc.set_meta("age_scroll", true)
		v.add_child(sc)
		sc.add_child(grid)
	else:
		v.add_child(grid)
	# where the list stood when the finger went down: a press that ends after the list moved was a drag
	var down := {"at": -1}
	var chosen: Button = null
	for it in items:
		var val := int(it[1])
		var on := val == value
		var b := Button.new()
		b.text = String(it[0])
		b.custom_minimum_size = Vector2(0, row_h)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.clip_text = true
		b.set_meta("ts", true)
		b.add_theme_font_override("font", UiKit.font(Tg.BOLD))
		b.add_theme_font_size_override("font_size", roundi(17 * u))
		b.add_theme_constant_override("outline_size", 0)
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		for k in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color("1f626a") if on or k in ["pressed", "hover_pressed"] else Tg.TILE
			if on:
				sb.border_width_bottom = roundi(4 * u)
				sb.border_color = Tg.RIM
			b.add_theme_stylebox_override(k, sb)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(c, Tg.TEXT)
		b.set_meta("age_choice", val)
		b.button_down.connect(func(): down.at = sc.scroll_vertical if sc != null else 0)
		b.pressed.connect(func():
			var at := int(down.at)
			down.at = -1
			if sc != null and at >= 0 and absi(sc.scroll_vertical - at) > 6:
				return
			UiKit._click()
			on_pick.call(val)
			close.call())
		grid.add_child(b)
		if on:
			chosen = b
	# the list opens at the chosen year, not at the top
	if sc != null and chosen != null:
		grid.sort_children.connect(func():
			if is_instance_valid(sc) and is_instance_valid(chosen):
				sc.scroll_vertical = int(maxf(0.0, chosen.position.y - room * 0.4)), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	return cover


## A tick box with words; a tap anywhere on the row ticks or unticks it. cb(on)
static func tick_row(text: String, on: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = on
	b.focus_mode = Control.FOCUS_NONE
	var u := _u()
	b.custom_minimum_size = Vector2(0, 44) * u
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	var row := Tg.row(u, 11.0)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var tick := Control.new()
	tick.custom_minimum_size = Vector2(30, 30) * u
	tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tick.draw.connect(func(): Tg.tick_box(tick, Rect2(Vector2(1, 1) * u, tick.size - Vector2(2, 2) * u), on, u))
	row.add_child(tick)
	var l := Tg.para(text, 17.0, u)
	row.add_child(l)
	b.toggled.connect(func(v: bool): cb.call_deferred(v))
	# the row grows with the words on a narrow screen
	l.resized.connect(func(): b.custom_minimum_size.y = maxf(44.0 * u, l.get_combined_minimum_size().y + 8.0 * u))
	return b
