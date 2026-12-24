class_name UiKit
extends RefCounted
## Unified Tengri look, as in the yurt mock-ups: dark leather brown panels with bronze frames, warm
## imperial gold, parchment text and restrained shadows. Shared tokens keep every screen consistent;
## the menu screens' frame, panels, buttons and fields are drawn by Yurt (scripts/ui/yurt.gd).
const Privacy := preload("res://scripts/ui/privacy.gd")

const BG := Color("140e0a")
const PANEL := Color("201913")
const PANEL2 := Color("2e241a")
const GOLD := Color("e9aa32")
const GOLD_DEEP := Color("a96d1d")
const ON_GOLD := Color("241707")
const TURQ := Color("45c6bc")
const TEXT := Color("f4e8cc")
const DIM := Color("bcae92")
const DANGER := Color("cf5145")
const OK := Color("65b66a")
const LINE := Color(0.80, 0.62, 0.38, 0.45)

const HitButton := preload("res://scripts/ui/hit_button.gd")

static var _fonts := {}
static var _theme: Theme


static func font(name: String) -> FontFile:
	if not _fonts.has(name):
		# load() and not load_dynamic_font(): in an exported game only the imported font is packed
		var f: FontFile = load("res://fonts/%s.ttf" % name)
		# emoji, symbols and Chinese/Japanese/Korean come from bundled fonts: the web build has no system fonts
		if not name.begins_with("Noto"):
			f.fallbacks = _fallbacks(name)
		# Alegreya draws old-style figures by default ("0" like a small "o", "(0)" → "(o)"): use lining figures
		if name.begins_with("Alegreya"):
			var ts := TextServerManager.get_primary_interface()
			f.opentype_feature_overrides = {ts.name_to_tag("lnum"): 1, ts.name_to_tag("onum"): 0}
		_fonts[name] = f
	return _fonts[name]


## The weight the Chinese/Japanese/Korean letters take next to each of the game's fonts
const CJK_WEIGHT := {"Commissioner_500Medium": 500, "Commissioner_700Bold": 700, "Alegreya_800ExtraBold": 800}
static var _cjk := {}
static var _cjk_first := ""


static func _fallbacks(name: String) -> Array[Font]:
	var out: Array[Font] = [font("NotoEmoji"), font("NotoSansSymbols2"), font("NotoSansMath")]
	for c in cjk_order():
		out.append(_cjk_font(c, int(CJK_WEIGHT.get(name, 500))))
	return out


## Han characters are shared by the three languages but drawn differently: the chosen language's font comes first
static func cjk_order() -> Array:
	match I18n.lang:
		"ja":
			return ["JP", "SC", "KR"]
		"ko":
			return ["KR", "SC", "JP"]
	return ["SC", "JP", "KR"]


static func _cjk_font(region: String, weight: int) -> Font:
	var key := "%s%d" % [region, weight]
	if not _cjk.has(key):
		var v := FontVariation.new()
		v.base_font = load("res://fonts/NotoSans%s.ttf" % region)
		v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_cjk[key] = v
	return _cjk[key]


## After a change of language: put that language's Chinese/Japanese/Korean font first in every loaded font
static func refresh_fallbacks() -> void:
	var first: String = cjk_order()[0]
	if first == _cjk_first:
		return
	_cjk_first = first
	for name in _fonts:
		if not String(name).begins_with("Noto"):
			_fonts[name].fallbacks = _fallbacks(name)


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font("Commissioner_500Medium")
	t.default_font_size = roundi(22 * App.text_factor())
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 14, LINE))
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
	refresh_fallbacks()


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
	# the yurt plates: gold with diamond ends (main), the dark framed plate (second, danger)
	if kind == "main":
		return Yurt.gold_button(text, cb, enabled)
	if kind in ["second", "danger"]:
		var pb := Yurt.plate_button(text, cb, null, enabled, 60.0)
		pb.autowrap_mode = TextServer.AUTOWRAP_OFF
		pb.add_theme_font_size_override("font_size", 21)
		if kind == "danger":
			for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
				pb.add_theme_color_override(st, Color("ff8a7a"))
		return pb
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
		var col := Yurt.LINK if kind == "link" else (GOLD if on else DIM)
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


## A segmented switch: [[id, text], ...] in a dark rounded tray, the chosen one lit
static func segmented(items: Array, chosen: String, cb: Callable) -> PanelContainer:
	var tray := PanelContainer.new()
	tray.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	tray.add_child(Yurt.tabs(items, chosen, cb, 52.0))
	return tray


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


## A button that is just a picture from res://art/ui (gear, zoom, centre, globe); lighter on hover.
## `icon` > 0: the picture is drawn that many px wide, centred, and the button around it is only the
## (larger) touch area; a soft gold glow behind the picture shows the press.
static func picture_button(name: String, cb: Callable, size: Vector2, icon := 0.0) -> Button:
	var b: Button = HitButton.new()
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
		var r := Rect2(Vector2.ZERO, b.size)
		if icon > 0.0:
			r = Rect2((b.size - Vector2(icon, icon)) / 2.0, Vector2(icon, icon))
			if down:
				b.draw_circle(r.get_center(), icon * 0.72, Color(GOLD, 0.22))
		if tex != null:
			b.draw_texture_rect(tex, Rect2(r.position + Vector2(0, 1.5 if down else 0.0), r.size), false, tint))
	return b


## A round button with a gold rim and an icon (the language globe, the in-game gear and zoom)
static func round_icon_button(icon: Texture2D, cb: Callable, size := 64.0, tint := Color.WHITE) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(size, size)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.11, 0.085, 0.06, 0.92) if st != "hover" else Color(0.17, 0.13, 0.09, 0.95)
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


## Settings: the sound (one switch for all and one for each part), the text size in five steps (the
## middle is the default), the language and the privacy rules, each in its own card. `on_text` runs
## after the text size or the language changed (the screen rebuilds itself with them). `actions` are the game's own lines
## under the cards ([text, kind, callable], e.g. back to the menu, surrender); with them, the gold
## button at the bottom goes back to the game, without them it closes the window.
static func open_settings(host: Control, on_text: Callable, actions: Array = [], on_complain := Callable()) -> void:
	var cover := ColorRect.new()
	cover.color = Color(0.04, 0.03, 0.02, 0.72)
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.gui_input.connect(func(e: InputEvent):
		if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.pressed:
			cover.queue_free())
	cover.set_meta("settings", true)
	host.add_child(cover)
	var close := func(): cover.queue_free()
	var view := host.get_viewport_rect().size
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(center)
	var panel := PanelContainer.new()
	# the carved low-poly frame of the menus (mock-up 25)
	var ps := Yurt.small_box("yt_panel", int(Yurt.PANEL_CORNER), 0.62, Vector4(10, 10, 10, 10))
	panel.add_theme_stylebox_override("panel", ps)
	panel.custom_minimum_size.x = minf(600.0, view.x - 28.0)
	panel.gui_input.connect(func(e: InputEvent): panel.accept_event())
	center.add_child(panel)
	# the inner gold line a few px inside the rim, as on the plates of the menus
	var ins := StyleBoxFlat.new()
	ins.bg_color = Color(0, 0, 0, 0)
	ins.border_color = Color(GOLD, 0.22)
	ins.set_border_width_all(1)
	ins.set_corner_radius_all(19)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	panel.add_child(outer)
	# --- the head: a gear in a gold ring, the title, a round ✕; a gold rule with a diamond under it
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
	emblem.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	emblem.custom_minimum_size = Vector2(52, 52)
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ge := TextureRect.new()
	ge.texture = art("yt_gear_cap")
	ge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	emblem.add_child(ge)
	hr.add_child(emblem)
	var t := title(I18n.upper(I18n.t("Ayarlar")), 30, Yurt.LABEL_GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hr.add_child(t)
	var x := Screens.close_btn(close)
	hr.add_child(x)
	outer.add_child(_ornament_rule())
	# a scroll inside: with large text on a low PC window the window is taller than the screen
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(sc)
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k in ["left", "right"]:
		m.add_theme_constant_override("margin_" + k, 18)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_bottom", 4)
	sc.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	m.add_child(v)
	# the gold button stays at the bottom, outside the scroll
	var foot := MarginContainer.new()
	for k in ["left", "right"]:
		foot.add_theme_constant_override("margin_" + k, 18)
	foot.add_theme_constant_override("margin_top", 12)
	foot.add_theme_constant_override("margin_bottom", 18)
	outer.add_child(foot)
	var done := Yurt.gold_button(I18n.upper(I18n.t("Davam et") if actions.size() else I18n.t("Bağla")), close, true, 62.0)
	foot.add_child(done)
	var fit := func():
		if is_instance_valid(sc):
			var room := host.get_viewport_rect().size.y - 40.0 - head.get_combined_minimum_size().y - foot.get_combined_minimum_size().y - 20.0
			sc.custom_minimum_size.y = minf(m.get_combined_minimum_size().y, room)
	m.minimum_size_changed.connect(fit)

	# --- the cards; a switch only redraws them, the window stays open
	var build := func(again: Callable):
		for c in v.get_children():
			c.queue_free()
		# sound: one switch for all on the card's head, one line for each part
		var snd := _card(v, I18n.t("Səs"), art("speaker"))
		var all_on: bool = Sfx.all_on()
		var master := Button.new()
		master.flat = true
		master.focus_mode = Control.FOCUS_NONE
		master.custom_minimum_size = Vector2(80, 48)
		master.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		master.tooltip_text = I18n.t("Səs")
		for st in ["normal", "hover", "pressed", "focus"]:
			master.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		var msw := _switch(all_on)
		msw.set_anchors_preset(Control.PRESET_FULL_RECT)
		master.add_child(msw)
		master.pressed.connect(_click)
		master.pressed.connect(func():
			Sfx.set_all(not Sfx.all_on())
			again.call(again))
		snd[0].add_child(master)
		var opts := [["sfx", "Effektlər", "speaker"], ["music", "Musiqi", "note"], ["voice", "Səs cavabı", "i_voice"]]
		if not Sfx.has_voice():
			opts.pop_back()
		for i in opts.size():
			var o: Array = opts[i]
			var key: String = o[0]
			if i > 0:
				snd[1].add_child(_hair())
			snd[1].add_child(_switch_row(I18n.t(o[1]), art(o[2]), Sfx.get(key), func():
				Sfx.set_option(key, not Sfx.get(key))
				again.call(again)))
			# how loud: a gold slider under the switch (0 switches the part off)
			snd[1].add_child(_volume_row(key, I18n.t(o[1]), func(): again.call(again)))
		# phone notifications (Android): the day's reward, a game left halfway; at most one a day
		if Reminders.shows_switch() and App.reminders != null:
			var nt := _card(v, I18n.t("Xatırlatmalar"), art("yt_i_mail"))
			var ns := _switch_row(I18n.t("Bildirişlər"), art("yt_i_mail"), App.reminders.is_on(), func():
				App.reminders.set_enabled(not App.reminders.is_on())
				again.call(again))
			ns.name = "NotifSwitch"
			nt[1].add_child(ns)
			var nd := label(I18n.t("Gündəlik mükafat və yarımçıq oyun, gündə ən çox bir dəfə."), 17, DIM)
			nd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			nt[1].add_child(nd)
		# the text size: five "A"s in a tray, the chosen one lit
		var ts := _card(v, I18n.t("Yazı ölçüsü"), null, "Aa")
		var tray := PanelContainer.new()
		var tsb := box(Color(0, 0, 0, 0.3), 14, LINE)
		tsb.set_content_margin_all(4)
		tray.add_theme_stylebox_override("panel", tsb)
		ts[1].add_child(tray)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		tray.add_child(row)
		for i in 5:
			var n := i - 2
			var b := button("A", func():
				if n == App.text_size:
					return
				App.set_text_size(n)
				cover.queue_free()
				on_text.call(), "tab_on" if n == App.text_size else "tab")
			b.add_theme_font_override("font", font("Alegreya_800ExtraBold"))
			b.add_theme_font_size_override("font_size", 16 + i * 6)
			b.set_meta("ts", true)  # the five "A"s keep their own sizes
			b.custom_minimum_size = Vector2(0, 60)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(b)
		var names := ["Çox kiçik", "Kiçik", "Orta", "Böyük", "Çox böyük"]
		var cur := label(I18n.t(names[App.text_size + 2]), 18, DIM)
		cur.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ts[1].add_child(cur)
		# the language
		var lg := _card(v, I18n.t("Dil"), art("i_globe"))
		lg[1].add_child(lang_grid(2, func(): cover.queue_free(); retheme(); on_text.call(), 56.0))
		# the privacy rules: the same text the player accepted at sign-up (scripts/ui/privacy.gd)
		var pv := _card(v, I18n.t("Məxfilik siyasəti"), art("b_scroll"))
		var read := button(I18n.t("Qaydaları oxu"), func(): Privacy.open(host, "read"), "second")
		read.set_meta("privacy_open", true)
		pv[1].add_child(read)
		# the contact page and «download my data» are web pages of the server (the latter asks for the password)
		var links := HBoxContainer.new()
		links.add_theme_constant_override("separation", 10)
		pv[1].add_child(links)
		for l in [["Əlaqə", "/contact", "privacy_contact"], ["Məlumatlarımı yüklə", "/my-data", "privacy_my_data"]]:
			var page: String = l[1]
			var lb := button(I18n.t(l[0]), func(): OS.shell_open(Net.base_url() + page), "second")
			lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lb.set_meta(l[2], true)
			links.add_child(lb)
		# a coupon code (from a post): typed here, the server gives its Qut once per account
		var cc := _card(v, I18n.t("Kupon kodu"), art("i_coupon"))
		var coupon := button(I18n.t("Kupon kodunu daxil et"), func(): open_coupon(host), "second")
		coupon.icon = art("i_coupon")
		coupon.add_theme_constant_override("icon_max_width", 40)
		coupon.set_meta("coupon_open", true)
		cc[1].add_child(coupon)
		# complaints about the game (scripts/complaints.gd); in a game the button saves it and leaves
		var cp := _card(v, I18n.t("Şikayətlər"), art("i_complaint"))
		cp[1].add_child(label(I18n.t("Oyunda nəsə düz işləmir? Bizə yaz, oxuyub cavab verəcəyik."), 17, DIM))
		if not actions.is_empty() and on_complain.is_valid():
			cp[1].add_child(label(I18n.t("Oyun yadda qalır, şikayətdən sonra ona qayıda bilərsən."), 15, DIM))
		var write := button(I18n.t("Şikayət yaz"), func():
			cover.queue_free()
			if on_complain.is_valid():
				on_complain.call()
			else:
				open_complaints(), "second")
		write.icon = art("i_complaint")
		write.add_theme_constant_override("icon_max_width", 40)
		write.set_meta("complaints_open", true)
		if actions.is_empty() or on_complain.is_valid():
			cp[1].add_child(write)
		else:
			cp[0].get_parent().get_parent().queue_free()
		fit.call_deferred()
	# the game's own lines (back to the menu, surrender) side by side in the foot, over the gold
	# button, so they are always in sight however long the cards are
	if actions.size():
		var foot_v := VBoxContainer.new()
		foot_v.add_theme_constant_override("separation", 10)
		foot.remove_child(done)
		foot.add_child(foot_v)
		var ar := HBoxContainer.new()
		ar.name = "GameActions"
		ar.add_theme_constant_override("separation", 10)
		foot_v.add_child(ar)
		foot_v.add_child(done)
		for a in actions:
			var ab := button(a[0], a[2], a[1])
			if a.size() > 3:
				ab.icon = art(a[3])
				ab.expand_icon = false
				ab.add_theme_constant_override("icon_max_width", 40)
			ab.custom_minimum_size = Vector2(0, 60)
			ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ab.add_theme_font_size_override("font_size", 20)
			ar.add_child(ab)
	build.call(build)
	# open with a short fade and grow, so the window does not just snap in
	panel.modulate.a = 0.0
	panel.pivot_offset = Vector2(panel.custom_minimum_size.x / 2.0, 300)
	panel.scale = Vector2(0.94, 0.94)
	var tw := panel.create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, 0.16)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.2)
	panel.resized.connect(func(): panel.pivot_offset = panel.size / 2.0)


## A card of the settings: a darker plate with a thin gold rim, its head (icon or a short glyph and
## the name in gold) and a body under it. Returns [head row, body]: a switch can go on the head.
static func _card(into: Control, text: String, icon: Texture2D, glyph := "") -> Array:
	var card := PanelContainer.new()
	# the carved yurt box of the menus, its corners drawn small
	var cs := Yurt.box_of("yt_panel_s", 43, 0.5, Vector4(16, 10, 16, 14))
	card.add_theme_stylebox_override("panel", cs)
	into.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.custom_minimum_size.y = 44
	v.add_child(h)
	if icon != null:
		var ic := TextureRect.new()
		ic.texture = icon
		ic.custom_minimum_size = Vector2(28, 28)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(ic)
	elif glyph != "":
		var gl := title(glyph, 22, GOLD)
		gl.custom_minimum_size.x = 28
		gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		gl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(gl)
	var l := title(text, 23, GOLD)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	v.add_child(body)
	return [h, body]


## A hairline between the lines of a card
static func _hair() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(GOLD, 0.14)
	r.custom_minimum_size.y = 1
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A thin gold rule with a small diamond in the middle, fading out to both sides
static func _ornament_rule() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 22)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		var y := c.size.y / 2.0
		var mid := c.size.x / 2.0
		var reach := c.size.x / 2.0 - 30.0
		for i in 24:
			var f0 := float(i) / 24.0
			var f1 := float(i + 1) / 24.0
			var col := Color(GOLD, 0.75 * (1.0 - f0))
			c.draw_line(Vector2(mid + 14 + reach * f0, y), Vector2(mid + 14 + reach * f1, y), col, 1.5)
			c.draw_line(Vector2(mid - 14 - reach * f0, y), Vector2(mid - 14 - reach * f1, y), col, 1.5)
		c.draw_colored_polygon(PackedVector2Array([Vector2(mid, y - 6), Vector2(mid + 6, y), Vector2(mid, y + 6), Vector2(mid - 6, y)]), GOLD)
		c.draw_circle(Vector2(mid - 14, y), 2.0, GOLD)
		c.draw_circle(Vector2(mid + 14, y), 2.0, GOLD))
	return c


## A round ✕ (52 px, a comfortable thumb target) with a gold rim
## buttons that close a window: Android's Back presses the top one (App.go_back)
const BACK_CLOSES := "back_closes"


static func _close_button(cb: Callable) -> Button:
	var b := Button.new()
	b.add_to_group(BACK_CLOSES)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(52, 52)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.tooltip_text = I18n.t("Bağla")
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := disc(PANEL2 if st != "hover" else PANEL2.lightened(0.08), 52, Color(GOLD, 0.6))
		if st == "pressed":
			sb.bg_color = PANEL2.darkened(0.2)
		if st == "focus":
			sb = disc(Color(0, 0, 0, 0), 52)
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(_click)
	b.pressed.connect(cb)
	var cross := Control.new()
	cross.set_anchors_preset(Control.PRESET_FULL_RECT)
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cross.draw.connect(func():
		var c := cross.size / 2.0
		var d := 9.0
		cross.draw_line(c + Vector2(-d, -d), c + Vector2(d, d), GOLD, 3.0, true)
		cross.draw_line(c + Vector2(d, -d), c + Vector2(-d, d), GOLD, 3.0, true))
	b.add_child(cross)
	return b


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
	badge.add_theme_stylebox_override("normal", disc(GOLD if on else Color("201913"), int(height - 18.0), Color(0, 0, 0, 0) if on else LINE))
	badge.add_theme_font_override("font", font("Commissioner_700Bold"))
	badge.add_theme_font_size_override("font_size", 14)
	badge.add_theme_color_override("font_color", ON_GOLD if on else DIM)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(badge)
	# a long own name ("Bahasa Indonesia") was cut to "Bahasa Indo…" on a phone: smaller letters for it
	var l := label(name, 20 if name.length() <= 12 else 16, GOLD if on else TEXT, true)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(l)
	var tick := label("✓" if on else "", 22, GOLD, true)
	tick.custom_minimum_size.x = 22 if on else 0
	tick.visible = on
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


## One on/off line of the settings: icon, name and a switch on the right (the whole line is the button).
## Flat, so the lines sit inside one card with hairlines between them.
static func _switch_row(text: String, icon: Texture2D, on: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 58)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := box(Color(1, 1, 1, 0.04) if st == "hover" else (Color(1, 1, 1, 0.07) if st == "pressed" else Color(0, 0, 0, 0)), 12)
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(_click)
	b.pressed.connect(cb)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 4
	row.offset_right = -2
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	if icon != null:
		var plate := PanelContainer.new()
		plate.add_theme_stylebox_override("panel", disc(PANEL2 if on else Color("201913"), 40, Color(GOLD, 0.35) if on else LINE, 7))
		plate.custom_minimum_size = Vector2(40, 40)
		plate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := TextureRect.new()
		ic.texture = icon
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.modulate = Color.WHITE if on else Color(1, 1, 1, 0.4)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.add_child(ic)
		row.add_child(plate)
	var l := label(text, 21, TEXT if on else DIM, true)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(l)
	var sw := _switch(on)
	row.add_child(sw)
	return b


## An on/off switch: a gold track with a dark knob on the right when on, a dark one on the left when off
static func _switch(on: bool) -> Control:
	var sw := Control.new()
	sw.custom_minimum_size = Vector2(62, 34)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sw.draw.connect(func():
		var r := Rect2(Vector2(sw.size.x - 62.0, (sw.size.y - 34.0) / 2.0), Vector2(62, 34))
		var track := StyleBoxFlat.new()
		track.bg_color = GOLD if on else Color("201913")
		track.border_color = GOLD_DEEP if on else Color(DIM, 0.45)
		track.set_border_width_all(2)
		track.set_corner_radius_all(17)
		sw.draw_style_box(track, r)
		var d := r.size.y - 8.0
		var x := r.position.x + (r.size.x - d - 4.0 if on else 4.0)
		var c := Vector2(x + d / 2.0, r.position.y + r.size.y / 2.0)
		sw.draw_circle(c + Vector2(0, 1.5), d / 2.0, Color(0, 0, 0, 0.3))
		sw.draw_circle(c, d / 2.0, ON_GOLD if on else DIM))
	return sw


## The level of one sound part under its switch: a gold slider and the percent. Dragging changes the
## sound at once; letting go saves it and redraws the cards (`done`), as a level of 0 switches the part off.
static func _volume_row(key: String, what: String, done: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.custom_minimum_size.y = 44
	var pad := Control.new()
	pad.custom_minimum_size.x = 58
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pad)
	var sl := volume_slider(Sfx.level(key) if Sfx.get(key) else 0.0)
	sl.name = "Volume_" + key
	sl.tooltip_text = I18n.t("{what}: səs səviyyəsi", {"what": what})
	row.add_child(sl)
	var pc := label("%d%%" % roundi(sl.value * 100.0), 18, DIM)
	pc.custom_minimum_size.x = 62
	pc.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pc.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(pc)
	sl.value_changed.connect(func(x: float):
		pc.text = "%d%%" % roundi(x * 100.0)
		Sfx.set_level(key, x, false))
	var finish := func():
		Sfx.set_level(key, sl.value, true)
		if key == "sfx":
			Sfx.click()
		done.call_deferred()
	sl.drag_ended.connect(func(_changed: bool): finish.call())
	sl.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT and not sl.has_meta("dragging"):
			finish.call())
	sl.drag_started.connect(func(): sl.set_meta("dragging", true))
	return row


## A gold slider 0..1 on a dark track, with a round gold knob (big enough for a thumb)
static func volume_slider(v: float) -> HSlider:
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = v
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.custom_minimum_size = Vector2(120, 40)
	sl.focus_mode = Control.FOCUS_NONE
	sl.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var track := box(Color("201913"), 6, Color(DIM, 0.45))
	track.set_border_width_all(1)
	track.content_margin_top = 5
	track.content_margin_bottom = 5
	var fill := box(GOLD, 6, GOLD_DEEP)
	fill.set_border_width_all(1)
	fill.content_margin_top = 5
	fill.content_margin_bottom = 5
	sl.add_theme_stylebox_override("slider", track)
	sl.add_theme_stylebox_override("grabber_area", fill)
	sl.add_theme_stylebox_override("grabber_area_highlight", fill)
	sl.add_theme_icon_override("grabber", _knob(30, GOLD))
	sl.add_theme_icon_override("grabber_highlight", _knob(30, GOLD.lightened(0.18)))
	sl.add_theme_icon_override("grabber_disabled", _knob(30, DIM))
	return sl


static var _knobs := {}


## A round knob: a gold disc with a dark rim and a light top, as a texture (drawn once per colour)
static func _knob(d: int, c: Color) -> Texture2D:
	var k := "%d_%s" % [d, c.to_html()]
	if _knobs.has(k):
		return _knobs[k]
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var r := d / 2.0
	for y in d:
		for x in d:
			var dist := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			var a := clampf(r - dist, 0.0, 1.0)
			if a <= 0.0:
				continue
			var col := c
			if dist > r - 3.0:
				col = ON_GOLD
			elif y < r * 0.7:
				col = c.lightened(0.25 * (1.0 - y / (r * 0.7)))
			img.set_pixel(x, y, Color(col, a))
	var t := ImageTexture.create_from_image(img)
	_knobs[k] = t
	return t


## The coupon window: type a code from a post, the server gives its Qut once per account
static func open_coupon(host: Control) -> void:
	if not Net.logged_in():
		App.go("account")
		return
	var cover := ColorRect.new()
	cover.color = Color(0.04, 0.03, 0.02, 0.72)
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.set_meta("coupon", true)
	cover.gui_input.connect(func(e: InputEvent):
		if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.pressed:
			cover.queue_free())
	host.add_child(cover)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Yurt.small_box("yt_panel", int(Yurt.PANEL_CORNER), 0.62, Vector4(26, 22, 26, 24)))
	panel.custom_minimum_size.x = minf(560.0, host.get_viewport_rect().size.x - 28.0)
	panel.gui_input.connect(func(e: InputEvent): panel.accept_event())
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	var hr := HBoxContainer.new()
	hr.add_theme_constant_override("separation", 12)
	v.add_child(hr)
	var ic := TextureRect.new()
	ic.texture = art("i_coupon")
	ic.custom_minimum_size = Vector2(44, 44)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hr.add_child(ic)
	var t := title(I18n.upper(I18n.t("Kupon kodu")), 28, Yurt.LABEL_GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hr.add_child(t)
	hr.add_child(Screens.close_btn(func(): cover.queue_free()))
	v.add_child(label(I18n.t("Instagram və başqa yerlərdə paylaşdığımız kodu yaz, Qut qazan. Hər kod bir hesaba bir dəfə keçir."), 17, DIM, true))
	var e := LineEdit.new()
	e.name = "CouponEdit"
	e.placeholder_text = I18n.t("Kupon kodu")
	e.custom_minimum_size.y = 58
	e.max_length = 32
	e.add_theme_font_override("font", font("Commissioner_700Bold"))
	e.add_theme_font_size_override("font_size", 24)
	e.alignment = HORIZONTAL_ALIGNMENT_CENTER
	e.text_changed.connect(func(x: String):
		var up := x.replace("İ", "I").replace("ı", "I").to_upper()
		if up != x:
			var col := e.caret_column
			e.text = up
			e.caret_column = col)
	v.add_child(e)
	var say := label("", 17, DIM, true)
	say.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(say)
	var busy := [false]
	var go := func():
		var code := e.text.strip_edges().replace("İ", "I").replace("ı", "I").to_upper()
		if code == "":
			say.text = I18n.t("Kupon kodunu yaz")
			say.add_theme_color_override("font_color", DANGER)
			return
		if busy[0]:
			return
		busy[0] = true
		say.text = I18n.t("Yoxlanılır…")
		say.add_theme_color_override("font_color", DIM)
		var r: Dictionary = await Store.wallet_act("promo", {"code": code})
		busy[0] = false
		if not is_instance_valid(say):
			return
		if not r.ok:
			say.text = String(r.get("error", ""))
			say.add_theme_color_override("font_color", DANGER)
			return
		e.text = ""
		say.text = I18n.t("Kupon qəbul olundu: +{q} Qut", {"q": int(r.result.get("qut", 0))})
		say.add_theme_color_override("font_color", OK)
	var ok_b := Yurt.gold_button(I18n.upper(I18n.t("Təsdiqlə")), go, true, 60.0)
	ok_b.name = "CouponGo"
	v.add_child(ok_b)
	e.text_submitted.connect(func(_x): go.call())
	e.grab_focus.call_deferred()


## The complaints page (or the account page first); it comes back to the home screen
static func open_complaints() -> void:
	load("res://scripts/complaints.gd").return_to = "home"
	App.go("complaints" if Net.logged_in() else "account")


## A picture from res://art/ui (the menu icons, the logo, the menu background)
static func art(name: String) -> Texture2D:
	for ext in ["webp"]:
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
	e.custom_minimum_size = Vector2(0, 76)
	e.add_theme_font_size_override("font_size", 25)
	e.add_theme_color_override("font_color", TEXT)
	e.add_theme_color_override("font_placeholder_color", DIM.darkened(0.2))
	e.add_theme_color_override("caret_color", GOLD)
	var nb := Yurt.field_box(16)
	var fb := Yurt.field_box(16)
	fb.modulate_color = Color(1.25, 1.18, 1.05)
	e.add_theme_stylebox_override("normal", nb)
	e.add_theme_stylebox_override("focus", fb)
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


## A landscape window wide enough for the side menu (PC, tablet on its side)
static func is_wide(c: Control) -> bool:
	var s := c.get_viewport_rect().size
	return s.x > s.y and s.x >= 1100.0


## The frame of a menu screen that draws its own header (Kolleksiya): the yurt, the gear, the panel and
## the braided band (Yurt.frame). Returns the box in the panel the screen fills. It takes the whole window.
static func nav_frame(root: Control, active: String) -> VBoxContainer:
	var f := Yurt.frame(root, "", Callable(), {"scroll": false})
	var body: VBoxContainer = f.body
	body.add_theme_constant_override("separation", 0)
	return body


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


## The carved "‹" cap of the mock-ups (forward: the mirrored "›", to open a screen from a card)
static func back_button(cb: Callable, size := 60.0, forward := false) -> Button:
	var b := Button.new()
	b.name = "Back"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(size * 90.0 / 69.0, size)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.tooltip_text = "" if forward else I18n.t("Geri")
	for st in ["normal", "hover", "pressed", "focus"]:
		var s := StyleBoxTexture.new()
		s.texture = art("yt_fwd_cap" if forward else "on_back")
		if st == "hover":
			s.modulate_color = Color(1.12, 1.1, 1.05)
		elif st == "pressed":
			s.modulate_color = Color(0.82, 0.8, 0.78)
		b.add_theme_stylebox_override(st, s)
	b.pressed.connect(_click)
	b.pressed.connect(cb)
	return b


## A menu screen in the yurt frame: "‹", the title, a scrolling body and a bottom bar in the panel.
## Returns [body: VBoxContainer, bottom: VBoxContainer, header: HBoxContainer (room for buttons on the right)]
static func nav_page(root: Control, active: String, title_text: String, back: Callable, opts := {}) -> Array:
	var f := Yurt.frame(root, title_text, back, opts)
	return [f.body, f.bottom, f.head]


## A screen that redraws itself in place stays where the player had scrolled to: one with the
## "keep_scroll" meta always, any other while it shows the same page (`page`, by default its title).
## A choice (a map type, a game type, a tab of buttons) redraws the whole page, and the list used to
## jump back to its top after every tap. A screen that moves to another step sets the one-off meta
## "scroll_top" (or passes another page) to start at the top.
static func _scroll_of(root: Control, page := "") -> int:
	var old := root.find_child("PageScroll", true, false) as ScrollContainer
	var same: bool = page != "" and str(root.get_meta("frame_page", "")) == page
	var top: bool = root.has_meta("scroll_top")
	if top:
		root.remove_meta("scroll_top")
	if page != "":
		root.set_meta("frame_page", page)
	if old == null or top:
		return 0
	return old.scroll_vertical if root.has_meta("keep_scroll") or same else 0


## The new page has no height until it is laid out
static func _restore_scroll(sc: ScrollContainer, y: int) -> void:
	# set on each of the first frames: a page whose parts size themselves a frame later (pictures,
	# wrapped text) would otherwise clamp the place back towards the top
	for i in 3:
		await (Engine.get_main_loop() as SceneTree).process_frame
		if not is_instance_valid(sc) or not sc.is_inside_tree():
			return
		if i > 0:
			sc.scroll_vertical = y


## A full screen in the yurt frame (the same as nav_page). Returns [body: VBoxContainer, bottom: VBoxContainer]
static func page(root: Control, title_text: String, back: Callable) -> Array:
	var f := Yurt.frame(root, title_text, back)
	return [f.body, f.bottom]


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
