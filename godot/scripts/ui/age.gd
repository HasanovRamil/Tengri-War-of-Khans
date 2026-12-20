extends RefCounted
## The age question on sign-up and when the rules are accepted again (shared/privacy.json ageByCountry /
## adultAge): the minimum age is the one the player's country sets (16 in Germany, 14 in Korea, 13 elsewhere).
## Neutral: no year or month is chosen in advance, and the picker does not say which answer lets the player in.
## The server keeps only "under 18 or not"; the birth date itself is never stored. A player under that age gets no
## account, and this device remembers that answer for a day so the form cannot be retried with another year.
## Used through `const Age := preload("res://scripts/ui/age.gd")` (no class_name, like privacy.gd).

const UNDER := "Hesab yalnız {age} yaşdan yuxarı oyunçular üçündür"
const NEEDS_BIRTH := "Doğum ilini və ayını seç"
const NEEDS_PARENT := "18 yaşın tamam deyilsə, valideyninin və ya qanuni nümayəndənin razılığı lazımdır"
const PARENT_BOX := "Valideynim və ya qanuni nümayəndəm razıdır"
const FILE := "user://age_gate.cfg"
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


## The minimum age for an account in the player's country (shared/privacy.json ageByCountry; 13 elsewhere).
## With no region on the device the server decides (it knows the IP's country), so the form starts from 13.
static func min_age() -> int:
	var table: Dictionary = _limit("ageByCountry", {})
	var c := country()
	var local := int(table.get(c, _limit("minAge", 13))) if c != "" else int(_limit("minAge", 13))
	return maxi(local, server_min)


## Asks the server which minimum age applies (the stricter of the IP's and the device's country). Call when a
## form with the age opens; on_done runs after the answer when the age changed.
static func refresh(on_done := Callable()) -> void:
	var r: Dictionary = await Net.call_api("GET", "/api/age?country=" + country())
	if r.ok and r.data is Dictionary and int(r.data.get("minAge", 0)) > 0:
		var before := min_age()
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


## The whole age part of a form: the picker, the parent's box when the answer is under 18, and the reason when
## it is under the minimum age. `st` holds {"year", "month", "parent"} and is changed in place; the part rebuilds itself.
static func form(st: Dictionary, on_change := Callable()) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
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
			box.add_child(UiKit.label(under_text(), 18, Color("ff8a80"), true))


## «Doğum ilin və ayın: [İl ▾] [Ay ▾]». on_change(year, month) after each pick.
static func picker(year: int, month: int, on_change: Callable) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.set_meta("age_picker", true)
	box.add_child(UiKit.label(I18n.t("Doğum ilin və ayın"), 19, UiKit.DIM))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var now_year := int(Time.get_date_dict_from_system(true).year)
	var y := _option(I18n.t("İl"))
	for i in 100:
		y.add_item(str(now_year - i), now_year - i)
		if now_year - i == year:
			y.select(i + 1)
	var m := _option(I18n.t("Ay"))
	for i in 12:
		m.add_item(I18n.t(["Yanvar", "Fevral", "Mart", "Aprel", "May", "İyun", "İyul", "Avqust", "Sentyabr", "Oktyabr", "Noyabr", "Dekabr"][i]), i + 1)
		if i + 1 == month:
			m.select(i + 1)
	y.set_meta("age_year", true)
	m.set_meta("age_month", true)
	var changed := func(_i: int): on_change.call(y.get_selected_id(), m.get_selected_id())
	y.item_selected.connect(changed)
	m.item_selected.connect(changed)
	row.add_child(y)
	row.add_child(m)
	box.add_child(UiKit.label(I18n.t("Doğum tarixini saxlamırıq: yalnız 18 yaşdan kiçik olub-olmadığını qeyd edirik."), 15, UiKit.DIM))
	return box


static func _option(placeholder: String) -> OptionButton:
	var ob := OptionButton.new()
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob.custom_minimum_size.y = 52
	ob.add_theme_font_size_override("font_size", 19)
	ob.fit_to_longest_item = false
	Yurt.style_option(ob)
	ob.add_item(placeholder, 0)
	ob.select(0)
	return ob


## A tick box with words; a tap anywhere on the row ticks or unticks it. cb(on)
static func tick_row(text: String, on: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = on
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 58)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var tick := Panel.new()
	tick.custom_minimum_size = Vector2(52, 52)
	tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UiKit.box(UiKit.GOLD if on else UiKit.PANEL2, 10, UiKit.GOLD if on else Color(UiKit.GOLD, 0.6))
	sb.set_border_width_all(2)
	tick.add_theme_stylebox_override("panel", sb)
	tick.draw.connect(func():
		if on:
			var c := tick.size / 2.0
			tick.draw_polyline(PackedVector2Array([c + Vector2(-11, 0), c + Vector2(-3, 8), c + Vector2(12, -9)]), UiKit.ON_GOLD, 4.0, true))
	row.add_child(tick)
	var l := UiKit.label(text, 19, UiKit.TEXT, true)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(l)
	b.toggled.connect(func(v: bool): cb.call_deferred(v))
	# the row grows with the words on a narrow screen
	l.resized.connect(func(): b.custom_minimum_size.y = maxf(58.0, l.size.y + 8.0))
	return b
