class_name UiKit
extends RefCounted
## The game screen's building blocks (labels, boxes, buttons) in the one Tengri look: dark turquoise
## panels, cut gold, cream text. The colours and the shapes come from Tg (scripts/ui/tg.gd).
const Privacy := preload("res://scripts/ui/privacy.gd")
const Tg := preload("res://scripts/ui/tg.gd")
const SettingsSheet := preload("res://scripts/ui/settings_sheet.gd")

const BG := Color("0a252d")
const PANEL := Color("0f3540")
const PANEL2 := Color("1f626a")
const GOLD := Color("f7d179")
const GOLD_DEEP := Color("8f5718")
const ON_GOLD := Color("2b1608")
const TURQ := Color("a5e0dc")
const TEXT := Color("f7eacb")
const DIM := Color("b9cfcb")
const DANGER := Color("ff9e86")
const OK := Color("b8ee8e")
const LINE := Color(0.788, 0.604, 0.29, 0.55)

const HitButton := preload("res://scripts/ui/hit_button.gd")

static var _fonts := {}
## The game screen on a phone writes its small lines larger (game.gd sets it, 1.0 anywhere else)
static var small_k := 1.0
static var _theme: Theme


## The old names of the game screen and the fonts of the one look they mean now
const NOW := {"Commissioner_500Medium": "AlegreyaSans_700Bold", "Commissioner_700Bold": "AlegreyaSans_800ExtraBold", "Alegreya_800ExtraBold": "Piazzolla_600SemiBold"}


static func font(name: String) -> FontFile:
	name = NOW.get(name, name)
	if not _fonts.has(name):
		# load() and not load_dynamic_font(): in an exported game only the imported font is packed
		var f: FontFile = load("res://fonts/%s.ttf" % name)
		# emoji, symbols and Chinese/Japanese/Korean come from bundled fonts: the web build has no system fonts
		if not name.begins_with("Noto") and name != "TengriSigns":
			f.fallbacks = _fallbacks(name)
		# Alegreya draws old-style figures by default ("0" like a small "o", "(0)" → "(o)"): use lining figures
		if name.begins_with("Alegreya") or name.begins_with("Piazzolla"):
			var ts := TextServerManager.get_primary_interface()
			f.opentype_feature_overrides = {ts.name_to_tag("lnum"): 1, ts.name_to_tag("onum"): 0}
		_fonts[name] = f
	return _fonts[name]


## The weight the Chinese/Japanese/Korean letters take next to each of the game's fonts
const CJK_WEIGHT := {"Commissioner_500Medium": 500, "Commissioner_700Bold": 700, "Alegreya_800ExtraBold": 800,
	"Piazzolla_600SemiBold": 600, "Piazzolla_700Bold": 700, "AlegreyaSans_500Medium": 500, "AlegreyaSans_700Bold": 700, "AlegreyaSans_800ExtraBold": 800}
static var _cjk := {}
static var _cjk_first := ""


static func _fallbacks(name: String) -> Array[Font]:
	# the game's own signs (food, swords, flag…) in gold come first, any other emoji from Noto
	var out: Array[Font] = [font("TengriSigns"), font("NotoEmoji"), font("NotoSansSymbols2"), font("NotoSansMath")]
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
		if not String(name).begins_with("Noto") and name != "TengriSigns":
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
		var tab := box(PANEL2 if on or st == "tab_hovered" else PANEL, 0)
		if on:
			tab.border_color = GOLD
			tab.border_width_bottom = 5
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
	t.set_font_size("font_size", "TabContainer", roundi(20 * small_k))
	t.set_constant("side_margin", "TabContainer", 0)
	t.set_constant("tab_separation", "TabContainer", 4)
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
	# cut straight, as every panel of the look; only a disc is round
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	if border.a > 0:
		sb.border_color = border
		sb.set_border_width_all(1)
	if bottom > 0:
		sb.border_color = GOLD_DEEP
		sb.border_width_bottom = bottom
	return sb


## A box with round ends (a switch, a count)
static func pill(c: Color, radius: int, border := Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var sb := box(c, radius, border)
	sb.set_corner_radius_all(radius)
	return sb


## A round plate `d` px wide for a number, a letter or an icon: no side padding, so it stays a circle
static func disc(c: Color, d: int, border := Color(0, 0, 0, 0), pad := 0) -> StyleBoxFlat:
	var sb := box(c, d / 2, border)
	sb.set_corner_radius_all(d / 2)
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
	l.add_theme_font_size_override("font_size", roundi(size * small_k) if size <= 24 else size)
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
	# cut metal: gold (main), turquoise in a bronze rim (second), the same with warm letters (danger)
	if kind in ["main", "second", "danger"]:
		var mb: Button = Yurt.gold_button(text, cb, enabled) if kind == "main" else Yurt.plate_button(text, cb, null, enabled, 60.0)
		mb.autowrap_mode = TextServer.AUTOWRAP_OFF
		if kind == "danger":
			for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
				mb.add_theme_color_override(st, Color("ffc0ae"))
		return mb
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


## A question over the screen: a title, a sentence and one button under another ([text, kind, callback], ...).
## Android's Back and a tap outside close it without choosing. Returns the cover.
static func ask(host: Control, title_text: String, body: String, choices: Array) -> Control:
	var tg = load("res://scripts/ui/tg.gd")
	var u: float = tg.unit(host.get_viewport_rect().size)
	var cover: ColorRect = tg.veil(host)
	cover.name = "Ask"
	var v: VBoxContainer = tg.window(cover, u)
	tg.window_head(v, title_text, u, func(): cover.queue_free())
	v.add_child(tg.para(body, 17.0, u, tg.TEXT, true, tg.BODY))
	for c in choices:
		var cb: Callable = c[2]
		var b: Button = tg.fit(tg.button(c[0], func():
			cover.queue_free()
			cb.call(), c[1] == "main", u, 56.0, true, "", 20.0), 260.0, u)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(b)
	return cover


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


## Settings (scripts/ui/settings_sheet.gd). `on_text` runs after the text size or the language changed (the screen
## rebuilds itself with them). `actions` are the game's own lines ([text, icon, callable], e.g. back to the menu).
static func open_settings(host: Control, on_text: Callable, actions: Array = [], on_complain := Callable()) -> void:
	SettingsSheet.open_more(host, Tg.unit(host.get_viewport_rect().size), on_text, actions, on_complain)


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


## A round ✕ (52 px, a comfortable thumb target) with a gold rim
## buttons that close a window: Android's Back presses the top one (App.go_back)
const BACK_CLOSES := "back_closes"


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
	SettingsSheet.open_coupon(host, Tg.unit(host.get_viewport_rect().size))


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


