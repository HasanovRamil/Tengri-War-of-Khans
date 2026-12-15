class_name UiKit
extends RefCounted
## Unified Tengri strategy HUD: deep midnight navy, warm imperial gold, turquoise status,
## parchment text and restrained shadows. Shared tokens keep every screen visually consistent.

const BG := Color("071522")
const PANEL := Color("0c1d2c")
const PANEL2 := Color("142b3d")
const GOLD := Color("e9aa32")
const GOLD_DEEP := Color("a96d1d")
const ON_GOLD := Color("241707")
const TURQ := Color("45c6bc")
const TEXT := Color("f4e8cc")
const DIM := Color("a8b5c2")
const DANGER := Color("cf5145")
const OK := Color("65b66a")
const LINE := Color(0.91, 0.66, 0.22, 0.42)

static var _fonts := {}
static var _theme: Theme


static func font(name: String) -> FontFile:
	if not _fonts.has(name):
		# load() and not load_dynamic_font(): in an exported game only the imported font is packed
		var f: FontFile = load("res://fonts/%s.ttf" % name)
		# emoji and symbols come from bundled fonts: the web build has no system fonts
		if not name.begins_with("Noto"):
			f.fallbacks = [font("NotoEmoji"), font("NotoSansSymbols2"), font("NotoSansMath")]
		# Alegreya draws old-style figures by default ("0" like a small "o", "(0)" → "(o)"): use lining figures
		if name.begins_with("Alegreya"):
			var ts := TextServerManager.get_primary_interface()
			f.opentype_feature_overrides = {ts.name_to_tag("lnum"): 1, ts.name_to_tag("onum"): 0}
		_fonts[name] = f
	return _fonts[name]


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font("Commissioner_500Medium")
	t.default_font_size = roundi(22 * App.text_factor())
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 18))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.25)
	sb.set_corner_radius_all(4)
	t.set_stylebox("grabber", "VScrollBar", sb)
	t.set_stylebox("grabber_highlight", "VScrollBar", sb)
	t.set_stylebox("scroll", "VScrollBar", StyleBoxEmpty.new())
	# tabs (diplomacy, end-of-game statistics) in the look of the segmented switch, no grey plate
	for st in ["tab_selected", "tab_unselected", "tab_hovered", "tab_disabled"]:
		var on: bool = st == "tab_selected"
		var tab := box(PANEL2.lerp(GOLD, 0.16) if on else (PANEL2 if st == "tab_hovered" else PANEL), 12, GOLD if on else LINE)
		t.set_stylebox(st, "TabContainer", tab)
	t.set_stylebox("tab_focus", "TabContainer", StyleBoxEmpty.new())
	t.set_stylebox("tabbar_background", "TabContainer", StyleBoxEmpty.new())
	var tab_body := StyleBoxEmpty.new()
	tab_body.content_margin_top = 12
	t.set_stylebox("panel", "TabContainer", tab_body)
	t.set_color("font_selected_color", "TabContainer", GOLD)
	t.set_color("font_unselected_color", "TabContainer", DIM)
	t.set_color("font_hovered_color", "TabContainer", TEXT)
	t.set_font("font", "TabContainer", font("Commissioner_700Bold"))
	t.set_font_size("font_size", "TabContainer", 19)
	t.set_constant("side_margin", "TabContainer", 0)
	t.set_constant("tab_separation", "TabContainer", 8)
	# tooltips (resources, command buttons, the mini map on wide screens) in the panel look
	var tip := box(PANEL, 10, GOLD)
	tip.set_border_width_all(1)
	tip.content_margin_left = 10
	tip.content_margin_right = 10
	tip.content_margin_top = 6
	tip.content_margin_bottom = 6
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font("font", "TooltipLabel", font("Commissioner_500Medium"))
	t.set_font_size("font_size", "TooltipLabel", 16)
	_theme = t
	return t


## Forget the theme so the next screen gets one with the new text size
static func retheme() -> void:
	_theme = null


static func box(c: Color, radius := 14, border := Color(0, 0, 0, 0), bottom := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	if border.a > 0:
		sb.border_color = border
		sb.set_border_width_all(1)
		sb.shadow_color = Color(0, 0, 0, 0.34)
		sb.shadow_size = 5
		sb.shadow_offset = Vector2(0, 2)
	if bottom > 0:
		sb.border_color = GOLD_DEEP
		sb.border_width_bottom = bottom
	return sb


## A round plate `d` px wide for a number, a letter or an icon: no side padding, so it stays a circle
static func disc(c: Color, d: int, border := Color(0, 0, 0, 0), pad := 0) -> StyleBoxFlat:
	var sb := box(c, d / 2, border)
	sb.set_content_margin_all(pad)
	return sb


## A thin gold progress line (lesson steps, guide chapters): no padding, so it stays 5 px high
static func thin_bar(max_value: float, track := Color(0, 0, 0, 0.35)) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = max_value
	bar.custom_minimum_size = Vector2(0, 5)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for part in [["background", track], ["fill", GOLD]]:
		var sb := box(part[1], 3)
		sb.set_content_margin_all(0)
		bar.add_theme_stylebox_override(part[0], sb)
	return bar


static func label(text: String, size := 22, color := TEXT, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if bold:
		l.add_theme_font_override("font", font("Commissioner_700Bold"))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## A title in the Alegreya font. It does not wrap: a wrapping label has no width of its own, so in a
## row (HBoxContainer) without "expand" Godot 4.7 squeezed titles to one letter per line ("O/n/l/i/n/e").
static func title(text: String, size := 30, color := GOLD) -> Label:
	var l := label(text, size, color)
	l.add_theme_font_override("font", font("Alegreya_800ExtraBold"))
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l


## kind: "main" (gold), "second" (navy), "danger", "link" (turquoise text, no plate),
## "tab" / "tab_on" (one part of a segmented switch: the chosen one is navy with gold text and rim)
static func button(text: String, cb: Callable, kind := "second", enabled := true) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 64)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", font("Commissioner_700Bold"))
	b.add_theme_font_size_override("font_size", 22)
	if kind in ["link", "tab", "tab_on"]:
		var on := kind == "tab_on"
		var fill := Color(0, 0, 0, 0) if kind == "link" else (PANEL2.lerp(GOLD, 0.16) if on else Color(0, 0, 0, 0))
		var rim := GOLD if on else Color(0, 0, 0, 0)
		for st in ["normal", "hover", "pressed", "disabled"]:
			var f := fill
			if st == "hover" and not on:
				f = Color(PANEL2, 0.6)
			elif st == "pressed":
				f = Color(PANEL2, 0.8) if not on else fill
			var sb := box(f, 12, rim if st != "disabled" else Color(0, 0, 0, 0))
			if on:
				sb.set_border_width_all(2)
			b.add_theme_stylebox_override(st, sb)
		var col := TURQ if kind == "link" else (GOLD if on else DIM)
		for st in ["font_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(st, col)
		b.add_theme_color_override("font_hover_color", col.lightened(0.15) if kind == "link" else TEXT if not on else GOLD)
		b.add_theme_color_override("font_disabled_color", col.darkened(0.45))
		if kind == "link":
			b.custom_minimum_size = Vector2(0, 44)
			b.add_theme_font_size_override("font_size", 19)
		b.disabled = not enabled
		b.pressed.connect(_click)
		b.pressed.connect(cb)
		return b
	var bg := GOLD if kind == "main" else (DANGER if kind == "danger" else PANEL2)
	var fg := ON_GOLD if kind == "main" else TEXT
	var bottom := 4 if kind == "main" else 0
	b.add_theme_stylebox_override("normal", box(bg, 14, LINE if kind == "second" else Color(0, 0, 0, 0), bottom))
	b.add_theme_stylebox_override("hover", box(bg.lightened(0.06), 14, LINE if kind == "second" else Color(0, 0, 0, 0), bottom))
	b.add_theme_stylebox_override("pressed", box(bg.darkened(0.15), 14))
	b.add_theme_stylebox_override("disabled", box(bg.darkened(0.35), 14))
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(st, fg)
	b.add_theme_color_override("font_disabled_color", fg.darkened(0.45))
	b.disabled = not enabled
	b.pressed.connect(_click)
	b.pressed.connect(cb)
	return b


## A menu button in the look of the home screen mock-up: a gold (main) or navy plate with a gold rim,
## an icon on the left behind a thin divider, the label in the title font, and an optional
## turquoise note on the right ("Tur 31"). `icon` is a texture (a gold menu icon or a portrait).
static func menu_button(icon: Texture2D, text: String, cb: Callable, main := false, note := "") -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.flat = true
	b.custom_minimum_size = Vector2(0, 64)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.pressed.connect(_click)
	b.pressed.connect(cb)
	# the plate from the mock-up: its two carved ends and a plain middle that stretches
	var parts := plate_parts("plate_gold" if main else "plate_navy")
	b.draw.connect(func():
		var mode := b.get_draw_mode()
		var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
		var tint := Color(1.08, 1.08, 1.08) if mode == BaseButton.DRAW_HOVER else Color.WHITE
		draw_plate(b, parts, Rect2(Vector2(0, 2.0 if down else 0.0), b.size), tint))
	var fg := ON_GOLD if main else TEXT
	var line_col := Color("6b4c16") if main else Color(GOLD, 0.7)
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 30
	h.offset_right = -30
	h.add_theme_constant_override("separation", 14)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var ic := TextureRect.new()
	ic.texture = icon
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(60, 52)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)
	h.add_child(_vline(line_col))
	var l := label(text, 27, fg)
	l.name = "Text"
	l.add_theme_font_override("font", font("Alegreya_800ExtraBold"))
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = true
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(l)
	if note != "":
		h.add_child(_vline(line_col))
		var n := label(note, 20, TURQ if not main else ON_GOLD)
		n.add_theme_font_override("font", font("Alegreya_800ExtraBold"))
		n.autowrap_mode = TextServer.AUTOWRAP_OFF
		n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(n)
	else:
		# keep the label centred on the plate: as wide on the right as the icon on the left
		var pad := Control.new()
		pad.custom_minimum_size.x = 60 + 16
		pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(pad)
	return b


## A segmented switch: [[id, text], ...] in a dark rounded tray, the chosen one lit
static func segmented(items: Array, chosen: String, cb: Callable) -> PanelContainer:
	var tray := PanelContainer.new()
	var ts := box(Color(0, 0, 0, 0.28), 14, LINE)
	ts.set_content_margin_all(4)
	tray.add_theme_stylebox_override("panel", ts)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	tray.add_child(h)
	for it in items:
		var id: String = it[0]
		var b := button(it[1], func(): cb.call(id), "tab_on" if id == chosen else "tab")
		b.custom_minimum_size = Vector2(0, 52)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(b)
	return tray


## A compact square-ish tile (icon over a short label) for the less used menu items, three in a row
static func tile_button(icon: Texture2D, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 96)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("normal", box(Color(PANEL, 0.88), 16, Color(GOLD, 0.45), 3))
	b.add_theme_stylebox_override("hover", box(Color(PANEL2, 0.95), 16, Color(GOLD, 0.8), 3))
	b.add_theme_stylebox_override("pressed", box(Color(PANEL2, 0.95), 16, GOLD, 1))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(_click)
	b.pressed.connect(cb)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var ic := TextureRect.new()
	ic.texture = icon
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(0, 40)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(ic)
	var l := title(text, 19, TEXT)
	l.name = "Text"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(l)
	return b


static func _vline(c: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = c
	r.custom_minimum_size = Vector2(2, 34)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A plate in three parts (res://art/ui/<kind>_l / _m / _r, cut from the mock-ups, see plate_parts): the ends keep
## their shape at any height, the middle stretches to the width
static func draw_plate(ci: CanvasItem, parts: Array, r: Rect2, tint := Color.WHITE) -> void:
	if parts.size() < 3 or parts[0] == null or parts[1] == null or parts[2] == null:
		return
	var l: Texture2D = parts[0]
	var m: Texture2D = parts[1]
	var rr: Texture2D = parts[2]
	var k := r.size.y / float(l.get_height())
	var lw := l.get_width() * k
	var rw := rr.get_width() * k
	ci.draw_texture_rect(l, Rect2(r.position, Vector2(lw, r.size.y)), false, tint)
	ci.draw_texture_rect(m, Rect2(r.position + Vector2(lw - 1.0, 0), Vector2(maxf(0.0, r.size.x - lw - rw + 2.0), r.size.y)), false, tint)
	ci.draw_texture_rect(rr, Rect2(r.position + Vector2(r.size.x - rw, 0), Vector2(rw, r.size.y)), false, tint)


## The three pictures of a plate, loaded up front (a texture first loaded inside a draw call shows white)
static func plate_parts(kind: String) -> Array:
	return [art(kind + "_l"), art(kind + "_m"), art(kind + "_r")]


## A button that is just a picture from res://art/ui (gear, zoom, centre, globe); lighter on hover
static func picture_button(name: String, cb: Callable, size: Vector2) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.flat = true
	b.custom_minimum_size = size
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.pressed.connect(_click)
	b.pressed.connect(cb)
	var tex := art(name)
	b.draw.connect(func():
		var mode := b.get_draw_mode()
		var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
		var tint := Color(1.12, 1.12, 1.12) if mode == BaseButton.DRAW_HOVER else Color.WHITE
		if tex != null:
			b.draw_texture_rect(tex, Rect2(Vector2(0, 1.5 if down else 0.0), b.size), false, tint))
	return b


## A round button with a gold rim and an icon (the language globe, the in-game gear and zoom)
static func round_icon_button(icon: Texture2D, cb: Callable, size := 64.0, tint := Color.WHITE) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(size, size)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.071, 0.09, 0.2, 0.92) if st != "hover" else Color(0.11, 0.14, 0.28, 0.95)
		if st == "pressed":
			sb.bg_color = PANEL2
		sb.set_corner_radius_all(int(size / 2.0))
		sb.set_border_width_all(2)
		sb.border_color = GOLD if st != "disabled" else Color(GOLD, 0.35)
		sb.shadow_color = Color(0, 0, 0, 0.4)
		sb.shadow_size = 4
		sb.shadow_offset = Vector2(0, 2)
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(_click)
	b.pressed.connect(cb)
	var ic := TextureRect.new()
	ic.texture = icon
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.modulate = tint
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.set_anchors_preset(Control.PRESET_FULL_RECT)
	var pad := size * 0.22
	ic.offset_left = pad
	ic.offset_top = pad
	ic.offset_right = -pad
	ic.offset_bottom = -pad
	b.add_child(ic)
	return b


## Settings: text size in five steps (the middle is the default) and the three sound switches.
## `on_text` runs after the text size changed (the screen rebuilds itself with the new size).
static func open_settings(host: Control, on_text: Callable) -> void:
	var cover := ColorRect.new()
	cover.color = Color(0, 0, 0, 0.6)
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.gui_input.connect(func(e: InputEvent):
		if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.pressed:
			cover.queue_free())
	host.add_child(cover)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(center)
	var panel := PanelContainer.new()
	var ps := box(PANEL, 18, GOLD)
	ps.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel", ps)
	panel.custom_minimum_size.x = minf(560.0, host.get_viewport_rect().size.x - 40.0)
	panel.gui_input.connect(func(e: InputEvent): panel.accept_event())
	center.add_child(panel)
	# a scroll inside: with large text on a low PC window the window is taller than the screen
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(sc)
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + k, 20)
	sc.add_child(m)
	var fit := func():
		if is_instance_valid(sc):
			sc.custom_minimum_size.y = minf(m.get_combined_minimum_size().y, host.get_viewport_rect().size.y - 40.0)
	m.minimum_size_changed.connect(fit)
	fit.call_deferred()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	m.add_child(v)
	var t := title(I18n.t("Ayarlar"), 30)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	v.add_child(label(I18n.t("Yazı ölçüsü"), 20, GOLD, true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	for i in 5:
		var n := i - 2
		var on := n == App.text_size
		var b := button("A", func():
			App.set_text_size(n)
			cover.queue_free()
			on_text.call(), "main" if on else "second")
		b.add_theme_font_override("font", font("Alegreya_800ExtraBold"))
		b.add_theme_font_size_override("font_size", 16 + i * 5)
		b.set_meta("ts", true)  # the five "A"s keep their own sizes
		b.custom_minimum_size = Vector2(0, 64)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	var names := ["Çox kiçik", "Kiçik", "Orta", "Böyük", "Çox böyük"]
	var cur := label(I18n.t(names[App.text_size + 2]) + " · " + I18n.t("Xaqanların Savaşı"), 20, DIM)
	cur.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(cur)
	v.add_child(label(I18n.t("Dil"), 20, GOLD, true))
	v.add_child(lang_grid(2, func(): cover.queue_free(); retheme(); on_text.call(), 52.0))
	v.add_child(label(I18n.t("Səs"), 20, GOLD, true))
	for o in [["sfx", "Effektlər", "speaker"], ["music", "Musiqi", "note"], ["voice", "Səs cavabı", "speech"]]:
		var key: String = o[0]
		v.add_child(_switch_row(I18n.t(o[1]), art(o[2]), Sfx.get(key), func():
			Sfx.set_option(key, not Sfx.get(key))
			cover.queue_free()
			open_settings(host, on_text)))
	v.add_child(button(I18n.t("Bağla"), func(): cover.queue_free()))


## One language of App.LANGS as a row: a round code badge ("AZ"), the language's own name and a tick
## on the chosen one (a gold rim too). The home language window, the profile and the settings use it.
static func lang_button(code: String, name: String, on: bool, cb: Callable, height := 56.0) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, height)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.tooltip_text = name
	var fill := PANEL2.lerp(GOLD, 0.16) if on else PANEL2
	for st in ["normal", "hover", "pressed", "focus"]:
		var f := fill
		if st == "hover":
			f = fill.lightened(0.06)
		elif st == "pressed":
			f = fill.darkened(0.15)
		var sb := box(f, 14, GOLD if on else LINE)
		if on:
			sb.set_border_width_all(2)
		if st == "focus":
			sb = box(Color(0, 0, 0, 0), 14)
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(_click)
	b.pressed.connect(cb)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10
	row.offset_right = -14
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var badge := Label.new()
	badge.text = code.to_upper()
	badge.custom_minimum_size = Vector2(height - 18.0, height - 18.0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_theme_stylebox_override("normal", disc(GOLD if on else Color("0b1726"), int(height - 18.0), Color(0, 0, 0, 0) if on else LINE))
	badge.add_theme_font_override("font", font("Commissioner_700Bold"))
	badge.add_theme_font_size_override("font_size", 14)
	badge.add_theme_color_override("font_color", ON_GOLD if on else DIM)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(badge)
	var l := label(name, 20, GOLD if on else TEXT, true)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(l)
	var tick := label("✓" if on else "", 22, GOLD, true)
	tick.custom_minimum_size.x = 22
	tick.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(tick)
	return b


## All the languages of App.LANGS in a grid; `on_pick` runs after the language was saved
static func lang_grid(columns: int, on_pick: Callable, height := 56.0) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	var tree := Engine.get_main_loop() as SceneTree
	var app = tree.root.get_node_or_null("App") if tree != null else null
	var langs: Array = app.LANGS if app != null else [["az", "Azərbaycanca"]]
	for l in langs:
		var code: String = l[0]
		var b := lang_button(code, l[1], I18n.lang == code, func():
			if app != null:
				app.set_lang(code)
			else:
				I18n.lang = code
			on_pick.call(), height)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(b)
	return g


## One on/off line of the settings: icon, name and a switch drawn on the right (the whole line is the button)
static func _switch_row(text: String, icon: Texture2D, on: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 56)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus"]:
		var f := PANEL2 if st != "hover" else PANEL2.lightened(0.06)
		b.add_theme_stylebox_override(st, box(f, 14, LINE) if st != "focus" else box(Color(0, 0, 0, 0), 14))
	b.pressed.connect(_click)
	b.pressed.connect(cb)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 14
	row.offset_right = -14
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	if icon != null:
		var ic := TextureRect.new()
		ic.texture = icon
		ic.custom_minimum_size = Vector2(28, 28)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.modulate = Color.WHITE if on else Color(1, 1, 1, 0.45)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)
	var l := label(text, 20, TEXT if on else DIM, true)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(l)
	var sw := Control.new()
	sw.custom_minimum_size = Vector2(56, 30)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sw.draw.connect(func():
		var r := Rect2(Vector2.ZERO, sw.size)
		var track := StyleBoxFlat.new()
		track.bg_color = GOLD if on else Color("0b1726")
		track.border_color = GOLD if on else Color(DIM, 0.5)
		track.set_border_width_all(2)
		track.set_corner_radius_all(int(r.size.y / 2.0))
		sw.draw_style_box(track, r)
		var d := r.size.y - 8.0
		var x := r.size.x - d - 4.0 if on else 4.0
		sw.draw_circle(Vector2(x + d / 2.0, r.size.y / 2.0), d / 2.0, ON_GOLD if on else DIM))
	row.add_child(sw)
	return b


## A picture from res://art/ui (the menu icons, the logo, the menu background)
static func art(name: String) -> Texture2D:
	for ext in ["png", "webp"]:
		var p := "res://art/ui/%s.%s" % [name, ext]
		if ResourceLoader.exists(p):
			return load(p)
	return null


## The button click (found in the tree: headless test scripts compile without the autoloads)
static func _click() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var s = tree.root.get_node_or_null("Sfx") if tree != null else null
	if s != null:
		s.click()


## "🍖2 🪵1" from a cost dictionary
static func cost_text(cost: Dictionary) -> String:
	var parts := PackedStringArray()
	for k in ["food", "wood", "stone", "gold"]:
		if cost.get(k, 0):
			parts.append(Diplomacy.RES_ICON[k] + str(cost[k]))
	return " ".join(parts) if parts.size() else I18n.t("pulsuz")


static func clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


## A text field in the Tengri look (secret = password dots)
static func input(placeholder: String, text := "", secret := false) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.text = text
	e.secret = secret
	e.custom_minimum_size = Vector2(0, 64)
	e.add_theme_font_size_override("font_size", 24)
	e.add_theme_color_override("font_color", TEXT)
	e.add_theme_color_override("font_placeholder_color", DIM.darkened(0.2))
	e.add_theme_color_override("caret_color", GOLD)
	e.add_theme_stylebox_override("normal", box(PANEL, 12, LINE))
	e.add_theme_stylebox_override("focus", box(PANEL2, 12, GOLD))
	e.virtual_keyboard_enabled = true
	e.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD if secret else LineEdit.KEYBOARD_TYPE_DEFAULT
	e.set("virtual_keyboard_show_on_focus", true)
	e.focus_mode = Control.FOCUS_ALL
	e.mouse_filter = Control.MOUSE_FILTER_STOP
	if OS.has_feature("web") and DisplayServer.is_touchscreen_available():
		e.set_meta("_last_prompt", 0)
		e.gui_input.connect(func(ev: InputEvent):
			var tapped: bool = (ev is InputEventScreenTouch and ev.pressed) or (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT)
			if not tapped:
				return
			var now: int = Time.get_ticks_msec()
			if now - int(e.get_meta("_last_prompt", 0)) < 450:
				return
			e.set_meta("_last_prompt", now)
			var js: String = "window.prompt(%s, %s)" % [JSON.stringify(placeholder), JSON.stringify("" if secret else e.text)]
			var res = JavaScriptBridge.eval(js)
			if res != null:
				e.text = str(res)
				e.text_changed.emit(e.text)
		)
	return e


## The main screens of the side menu: [id, title, icon in res://art/ui]. "settings" opens the settings window.
const NAV := [
	["home", "Ana menyu", "m_home"],
	["online", "Online", "l_swords"],
	["profile", "Profil", "m_profile"],
	["store", "Mağaza", "m_crown"],
	["settings", "Ayarlar", "gear"],
]
const SIDE_BG := Color("0d1330")


## A landscape window wide enough for the side menu (PC, tablet on its side)
static func is_wide(c: Control) -> bool:
	var s := c.get_viewport_rect().size
	return s.x > s.y and s.x >= 1100.0


## The frame of the main menu screens (Online, Profil, Kolleksiya, Dostlar): the side menu on the left
## in a wide window, a tab bar at the bottom on a phone. Returns the box the screen fills.
## The screen takes the whole window (Layout keeps other menus in a centred column).
static func nav_frame(root: Control, active: String) -> VBoxContainer:
	clear(root)
	root.set_meta("full_width", true)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 0)
	if is_wide(root):
		var h := HBoxContainer.new()
		h.set_anchors_preset(Control.PRESET_FULL_RECT)
		h.add_theme_constant_override("separation", 0)
		root.add_child(h)
		h.add_child(_sidebar(root, active))
		h.add_child(content)
	else:
		var v := VBoxContainer.new()
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.add_theme_constant_override("separation", 0)
		root.add_child(v)
		v.add_child(content)
		v.add_child(_tab_bar(root, active))
	return content


static func _nav_go(root: Control, id: String) -> void:
	var here := root.scene_file_path.get_file().get_basename()
	if id == "settings":
		open_settings(root, func(): retheme(); root.get_tree().change_scene_to_file(root.scene_file_path))
		return
	if id == here:
		return
	var tree := root.get_tree()
	# the screens' "back" goes where the menu came from
	if id == "profile":
		Profile.return_to_scene = here if here != "store" else "home"
	elif id == "store":
		StoreScreen.return_to_scene = here if here != "profile" else "home"
	tree.change_scene_to_file("res://scenes/%s.tscn" % id)


static func _sidebar(root: Control, active: String) -> Control:
	var side := PanelContainer.new()
	side.custom_minimum_size.x = 262
	var sb := StyleBoxFlat.new()
	sb.bg_color = SIDE_BG
	sb.border_color = Color(GOLD, 0.35)
	sb.border_width_right = 2
	side.add_theme_stylebox_override("panel", sb)
	var layer := Control.new()
	side.add_child(layer)
	# the steppe from the home screen fades in at the bottom, as in the mock-ups
	var pic := TextureRect.new()
	pic.texture = art("menu_bg")
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.modulate = Color(0.8, 0.8, 0.85)
	pic.anchor_left = 0.0
	pic.anchor_right = 1.0
	pic.anchor_top = 0.55
	pic.anchor_bottom = 1.0
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(pic)
	var fade := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, SIDE_BG)
	g.set_color(1, Color(SIDE_BG, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 64
	fade.texture = gt
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.stretch_mode = TextureRect.STRETCH_SCALE
	fade.anchor_right = 1.0
	fade.anchor_top = 0.55
	fade.anchor_bottom = 0.75
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fade)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for k in ["left", "right"]:
		m.add_theme_constant_override("margin_" + k, 14)
	m.add_theme_constant_override("margin_top", 18)
	layer.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	m.add_child(v)
	var logo := TextureRect.new()
	logo.texture = art("logo")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(0, 150)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(logo)
	var rule := ColorRect.new()
	rule.color = Color(GOLD, 0.4)
	rule.custom_minimum_size = Vector2(0, 1)
	v.add_child(rule)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	v.add_child(gap)
	for n in NAV:
		v.add_child(_side_item(root, n[0], I18n.t(n[1]), n[2], n[0] == active))
	return side


static func _side_item(root: Control, id: String, text: String, icon: String, on: bool) -> Button:
	var b := Button.new()
	b.name = "Nav_" + id
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 58)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var normal: StyleBox = box(GOLD, 12, Color(0, 0, 0, 0), 3) if on else StyleBoxEmpty.new()
	var hover: StyleBox = box(GOLD.lightened(0.06), 12, Color(0, 0, 0, 0), 3) if on else box(Color(PANEL2, 0.6), 12)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(_click)
	b.pressed.connect(func(): _nav_go(root, id))
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 14
	h.offset_right = -10
	h.add_theme_constant_override("separation", 14)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var ic := TextureRect.new()
	ic.texture = art(icon)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(36, 36)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if on:
		ic.modulate = Color(0.25, 0.17, 0.08)
	h.add_child(ic)
	var l := title(text, 23, ON_GOLD if on else TEXT)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(l)
	if on:
		var arrow := label("›", 24, ON_GOLD, true)
		arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		arrow.autowrap_mode = TextServer.AUTOWRAP_OFF
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(arrow)
	return b


static func _tab_bar(root: Control, active: String) -> Control:
	var bar := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = SIDE_BG
	sb.border_color = Color(GOLD, 0.45)
	sb.border_width_top = 2
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 6
	sb.content_margin_bottom = 10
	bar.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 2)
	bar.add_child(h)
	for n in NAV:
		var id: String = n[0]
		var on: bool = id == active
		var b := Button.new()
		b.name = "Nav_" + id
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 84)
		for st in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		b.pressed.connect(_click)
		b.pressed.connect(func(): _nav_go(root, id))
		var v := VBoxContainer.new()
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 3)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(v)
		var pill := PanelContainer.new()
		pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ps := box(GOLD if on else Color(0, 0, 0, 0), 16)
		ps.content_margin_left = 14
		ps.content_margin_right = 14
		ps.content_margin_top = 4
		ps.content_margin_bottom = 4
		pill.add_theme_stylebox_override("panel", ps)
		v.add_child(pill)
		var ic := TextureRect.new()
		ic.texture = art(n[2])
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(34, 34)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if on:
			ic.modulate = Color(0.25, 0.17, 0.08)
		pill.add_child(ic)
		var l := label(I18n.t(n[1]), 15, GOLD if on else DIM, on)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.clip_text = true
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(l)
		h.add_child(b)
	return bar


## Which side-menu item a screen belongs to (lobby, setup, account → Online; setting up a game
## against the computer or on one device → Ana menyu)
static func nav_section(root: Control) -> String:
	var here := root.scene_file_path.get_file().get_basename()
	if here in ["online", "profile", "store", "home"]:
		return here
	if here == "achievements":
		return "profile"
	if here == "setup":
		var m = root.get("mode")
		return "online" if m in ["create", "join", "seat", "room"] else "home"
	if here == "academy":
		return "home"
	return "online"


## The round "←" of the mock-ups (gold rim on navy)
static func back_button(cb: Callable, size := 60.0) -> Button:
	var b := Button.new()
	b.name = "Back"
	b.text = "←"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(size, size)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", font("Commissioner_700Bold"))
	b.add_theme_font_size_override("font_size", 28)
	for st in ["normal", "hover", "pressed", "focus"]:
		var s := StyleBoxFlat.new()
		s.bg_color = PANEL if st != "hover" else PANEL2
		s.set_corner_radius_all(int(size / 2.0))
		s.set_border_width_all(2)
		s.border_color = Color(GOLD, 0.8)
		b.add_theme_stylebox_override(st, s)
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(st, TEXT)
	b.pressed.connect(_click)
	b.pressed.connect(cb)
	return b


## A screen in the menu frame: "←" and the title, a scrolling body and a bottom bar, all inside nav_frame.
## Returns [body: VBoxContainer, bottom: VBoxContainer, header: HBoxContainer (room for buttons on the right)]
static func nav_page(root: Control, active: String, title_text: String, back: Callable) -> Array:
	var keep := _scroll_of(root)
	var holder := nav_frame(root, active)
	var wide := is_wide(root)
	var pad := 28 if wide else 16
	var m := MarginContainer.new()
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_left", pad)
	m.add_theme_constant_override("margin_right", pad)
	m.add_theme_constant_override("margin_top", 18 if wide else 20)
	m.add_theme_constant_override("margin_bottom", 12)
	holder.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	m.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	v.add_child(head)
	head.add_child(back_button(back))
	var tl := title(title_text, 44 if wide else 38)
	tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tl)
	var sc := ScrollContainer.new()
	sc.name = "PageScroll"
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	sc.add_child(body)
	if keep > 0:
		_restore_scroll(sc, keep)
	var bottom := VBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	v.add_child(bottom)
	return [body, bottom, head]


## Screens with the "keep_scroll" meta rebuild themselves (a poll, a switch): they stay where the
## player had scrolled to
static func _scroll_of(root: Control) -> int:
	var old := root.find_child("PageScroll", true, false) as ScrollContainer
	return old.scroll_vertical if old != null and root.has_meta("keep_scroll") else 0


## The new page has no height until it is laid out
static func _restore_scroll(sc: ScrollContainer, y: int) -> void:
	for i in 2:
		await (Engine.get_main_loop() as SceneTree).process_frame
		if not is_instance_valid(sc) or not sc.is_inside_tree():
			return
	sc.scroll_vertical = y


## A full screen: background, header with "‹" and a title, a scrolling body and a bottom bar.
## Returns [body: VBoxContainer, bottom: VBoxContainer]
static func page(root: Control, title_text: String, back: Callable) -> Array:
	# a PC / tablet window: the same side menu as the main screens, the screen takes the whole window
	if is_wide(root):
		var parts := nav_page(root, nav_section(root), title_text, back)
		return [parts[0], parts[1]]
	var keep := _scroll_of(root)
	clear(root)
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for k in ["left", "right"]:
		m.add_theme_constant_override("margin_" + k, 18)
	m.add_theme_constant_override("margin_top", 24)
	m.add_theme_constant_override("margin_bottom", 18)
	root.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	m.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	v.add_child(head)
	head.add_child(back_button(back, 56.0))
	var tl := title(title_text, 36)
	tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tl)
	var sc := ScrollContainer.new()
	sc.name = "PageScroll"
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	sc.add_child(body)
	if keep > 0:
		_restore_scroll(sc, keep)
	var bottom := VBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	v.add_child(bottom)
	return [body, bottom]


## A portrait in a gold ring (the face is clipped to the circle)
static func round_face(tex: Texture2D, size := 76.0) -> Control:
	var holder := Panel.new()
	holder.custom_minimum_size = Vector2(size, size)
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var bg := StyleBoxFlat.new()
	bg.bg_color = PANEL2
	bg.set_corner_radius_all(int(size / 2.0))
	holder.add_theme_stylebox_override("panel", bg)
	var face := TextureRect.new()
	face.texture = tex
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	face.set_anchors_preset(Control.PRESET_FULL_RECT)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(face)
	var ring := Panel.new()
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rs := StyleBoxFlat.new()
	rs.bg_color = Color(0, 0, 0, 0)
	rs.set_corner_radius_all(int(size / 2.0))
	rs.set_border_width_all(maxi(2, roundi(size / 28.0)))
	rs.border_color = GOLD
	ring.add_theme_stylebox_override("panel", rs)
	holder.add_child(ring)
	return holder


## A small rounded picture of a map type (the real land mask of MapGen, so "Göllər" has lakes and
## "Arxipelaq" islands); `seed` varies it per game. Cached.
static var _map_previews := {}


static func map_preview(map_type: String, size: int, seed: int) -> Texture2D:
	var key := "%s_%d_%d" % [map_type, size, seed]
	if _map_previews.has(key):
		return _map_previews[key]
	var s := {"seed": seed, "rngState": seed}
	var land: Array = MapGen._land_mask(s, size, map_type, 4)
	var k := 1
	var img := Image.create(size * k, size * k, false, Image.FORMAT_RGBA8)
	var dry := map_type == "drylands"
	for y in size:
		for x in size:
			var on: bool = land[y * size + x]
			var c: Color
			if on:
				var coast := false
				for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
					var nx: int = x + d[0]
					var ny: int = y + d[1]
					if nx < 0 or ny < 0 or nx >= size or ny >= size or not land[ny * size + nx]:
						coast = true
				c = Color("c9a865") if dry else Color("4f9a45")
				if coast:
					c = Color("e0cf8f") if dry else Color("8fbf5a")
			else:
				var deep := float(mini(mini(x, size - 1 - x), mini(y, size - 1 - y))) / (size / 2.0)
				c = Color("3d8fd1").lerp(Color("1f5e9e"), clampf(1.0 - deep, 0.0, 1.0) * 0.7)
			img.fill_rect(Rect2i(x * k, y * k, k, k), c)
	# soft coasts: grow the tiny picture smoothly
	img.resize(size * 10, size * 10, Image.INTERPOLATE_CUBIC)
	var tex := ImageTexture.create_from_image(img)
	_map_previews[key] = tex
	return tex
