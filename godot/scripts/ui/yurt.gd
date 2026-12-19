class_name Yurt
extends RefCounted
## The yurt look of the mock-ups (login, register, online, home; phone and PC) for every menu screen:
## the yurt as the backdrop, "‹" at the top left and the gear at the top right, the title in gold
## between two wings, the content in a dark panel with carved bronze corners, gold plate buttons,
## dark framed fields, and the braided band at the bottom with round buttons.
##
## The pictures (art/ui/yt_*.webp) are cut from the mock-ups by tools in the project folder
## (tengri-yurd/source/cut_yurt.py); the texts are drawn by the code in all four languages.
## A phone is laid out in the home screen's pixels (756 wide); a PC window (wider than tall) in the
## PC mock-up's pixels (1344×756), its yurt backdrop covering the window.

const CREAM := Color("f6ead0")
const LABEL_GOLD := Color("f7d78b")
const SOFT := Color("cfc3a6")
const OUTLINE := Color("1b1006")
const LINK := Color("f2c76e")
const PHONE := Vector2(756.0, 1344.0)
const PC := Vector2(1344.0, 756.0)
## where the PC backdrop has its empty panel (every PC screen draws its own panel over it)
const PC_PANEL := Rect2(316, 150, 714, 508)
## the panel picture's carved corners (px of the picture)
const PANEL_CORNER := 86.0

## The layout of the last frame: [wide, unit] (a phone: unit = width / 756; a PC: the backdrop's scale)
static var last_wide := false
static var last_unit := 1.0
## the plates' pictures, loaded before the first draw (a texture first loaded inside a draw call shows white)
static var _parts := {}


static func _load_plates() -> void:
	for k in ["yt_gold", "yt_tab_on", "yt_tab_off"]:
		if not _parts.has(k):
			_parts[k] = UiKit.plate_parts(k)


static func is_wide(c: Control) -> bool:
	var s := _size_of(c)
	return s.x > s.y


static func _size_of(c: Control) -> Vector2:
	return c.size if c.size.x > 0.0 and c.size.y > 0.0 else c.get_viewport_rect().size


# ---------- the whole screen ----------


## Builds the frame of a menu screen into `root` (cleared first) and returns
## {body: VBoxContainer (scrolls), bottom: VBoxContainer (under the scroll, in the panel),
##  panel: Control (the panel's inside), head: HBoxContainer (room for small buttons by the title),
##  wide: bool, u: float, rect: Rect2 (the panel on the screen)}.
## opts: "gear" (default true): the gear opens the settings; "band" (default true): the braided band;
## "scroll" (default true); "title_logo": our logo above the title (the login screen on a PC);
## "panel_rect": a Rect2 in the reference pixels for the panel instead of the default;
## "no_panel": the content stands on the yurt in its own framed sections (section_box), as on the profile;
## "qut_pill": the account's Qut in the coin pill by the gear (its "+" opens the store).
static func frame(root: Control, title_text: String, back: Callable, opts := {}) -> Dictionary:
	var keep := UiKit._scroll_of(root)
	UiKit.clear(root)
	root.set_meta("full_width", true)
	var vs := _size_of(root)
	var wide := vs.x > vs.y
	var u := 1.0
	var bg_rect: Rect2
	if wide:
		u = maxf(vs.x / PC.x, vs.y / PC.y)
		bg_rect = Rect2((vs - PC * u) / 2.0, PC * u)
	else:
		u = vs.x / PHONE.x
		# the home screen's backdrop (the mock-up at the bottom, the yurt's roof above it), dimmed:
		# inside the yurt, as in the login mock-up
		bg_rect = Rect2(Vector2(0, vs.y - (PHONE.y + Home.ROOF) * u), Vector2(PHONE.x, PHONE.y + Home.ROOF) * u)
	last_wide = wide
	last_unit = u
	var dark := ColorRect.new()
	dark.color = Color8(16, 10, 6)
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dark)
	var bg := picture(root, "yt_bg_pc" if wide else "hm_bg", bg_rect)
	bg.name = "Backdrop"
	if not wide:
		bg.modulate = Color(0.62, 0.56, 0.52)
		_shade(root, Rect2(0, 0, vs.x, 260.0 * u), true)

	# the band at the bottom (round buttons) and the line under it
	var band_top := vs.y
	if opts.get("band", true):
		band_top = band(root, vs, wide, u, opts.get("band_items", []))
	# the header: "‹", the title with its wings, the gear
	var head_bottom := header(root, vs, wide, u, title_text, back, opts)

	# the panel
	var pr: Rect2
	if opts.has("panel_rect"):
		var r: Rect2 = opts.panel_rect
		pr = Rect2(bg_rect.position + r.position * u, r.size * u) if wide else Rect2(r.position * u, r.size * u)
	elif wide:
		pr = Rect2(bg_rect.position + PC_PANEL.position * u, PC_PANEL.size * u)
		pr.position.y = maxf(pr.position.y, head_bottom + 6.0 * u)
		pr.end.y = minf(pr.end.y, band_top - 4.0 * u)
	else:
		pr = Rect2(Vector2(24.0 * u, head_bottom + 10.0 * u), Vector2(vs.x - 48.0 * u, 0))
		pr.end.y = band_top - 14.0 * u
	var corner := (58.0 if not wide else 64.0) * u
	var pad := Vector2(36.0, 34.0) * u if wide else Vector2(30.0, 30.0) * u
	if opts.get("no_panel", false):
		pr = Rect2(Vector2(16.0 * u, head_bottom + 8.0 * u), Vector2(vs.x - 32.0 * u, band_top - head_bottom - 16.0 * u))
		if wide:
			pr = Rect2(Vector2(vs.x / 2.0 - 560.0 * u, head_bottom + 6.0 * u), Vector2(1120.0 * u, band_top - head_bottom - 12.0 * u))
		pad = Vector2.ZERO
	else:
		panel(root, pr, corner)
	var inside := Rect2(pr.position + pad, pr.size - pad * 2.0)
	var v := VBoxContainer.new()
	v.name = "PanelInside"
	v.position = inside.position
	v.size = inside.size
	v.add_theme_constant_override("separation", int(10 * u))
	root.add_child(v)
	var head := HBoxContainer.new()
	head.name = "HeadRow"
	head.alignment = BoxContainer.ALIGNMENT_END
	head.visible = false
	v.add_child(head)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	if opts.get("scroll", true):
		var sc := ScrollContainer.new()
		sc.name = "PageScroll"
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.scroll_deadzone = 12
		v.add_child(sc)
		sc.add_child(body)
		if keep > 0:
			UiKit._restore_scroll(sc, keep)
	else:
		body.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(body)
	var bottom := VBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	v.add_child(bottom)
	return {"body": body, "bottom": bottom, "panel": v, "head": head, "wide": wide, "u": u, "rect": pr}


## "‹" at the top left, the title between two wings, the gear at the top right. Returns the bottom of the header.
static func header(root: Control, vs: Vector2, wide: bool, u: float, title_text: String, back: Callable, opts := {}) -> float:
	var k := u * (0.92 if wide else 1.0)
	var top := (36.0 if wide else 76.0) * u
	var bs := Vector2(90, 69) * k
	if back.is_valid():
		var b := picture_button(root, "on_back", Rect2(Vector2(0, top), bs), back)
		b.name = "Back"
		b.tooltip_text = I18n.t("Geri")
	if opts.get("gear", true):
		var g := picture_button(root, "yt_gear_cap", Rect2(Vector2(vs.x - bs.x, top), bs), func(): UiKit.open_settings(root, func(): UiKit.retheme(); root.get_tree().change_scene_to_file(root.scene_file_path)))
		g.name = "Settings"
		g.tooltip_text = I18n.t("Ayarlar")
	if opts.get("qut_pill", false):
		qut_pill(root, Rect2(Vector2(vs.x - bs.x - 214.0 * k, top + 8.0 * k), Vector2(204, 53) * k), _here(root))
	var cy := top + bs.y / 2.0
	var bottom := top + bs.y
	if opts.get("title_logo", false):
		# our logo above the title (the PC login screen)
		var lh := 92.0 * u
		var logo := picture(root, "logo", Rect2(Vector2(vs.x / 2.0 - lh * 0.5, 2.0 * u), Vector2(lh, lh)))
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.name = "Logo"
		cy = 2.0 * u + lh + 20.0 * u
		bottom = cy + 18.0 * u
	if title_text != "":
		var t := outlined(I18n.upper(title_text), (30.0 if wide else 34.0) * u, LABEL_GOLD, vs.x - 2.0 * bs.x - 150.0 * u)
		t.name = "Title"
		t.position = Vector2(vs.x / 2.0 - t.size.x / 2.0, cy - t.size.y / 2.0)
		root.add_child(t)
		if opts.get("qut_pill", false) and not wide:
			# a phone with the coin pill: the title at the left, after "‹" (the profile mock-up)
			t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			t.size.x = vs.x - 2.0 * bs.x - 230.0 * k
			t.position.x = bs.x + 10.0 * u
			return bottom
		var tw: float = t.get_theme_font("font").get_string_size(t.text, HORIZONTAL_ALIGNMENT_LEFT, -1, t.get_theme_font_size("font_size")).x
		var wh := 30.0 * u * 0.9
		var wl := Vector2(83, 30) * wh / 30.0
		var wr := Vector2(91, 30) * wh / 30.0
		var gap := 14.0 * u
		if vs.x / 2.0 - tw / 2.0 - gap - wl.x > bs.x:
			picture(root, "yt_wing_l", Rect2(Vector2(vs.x / 2.0 - tw / 2.0 - gap - wl.x, cy - wh / 2.0), wl))
			picture(root, "yt_wing_r", Rect2(Vector2(vs.x / 2.0 + tw / 2.0 + gap, cy - wh / 2.0), wr))
	return bottom


## The braided band with round buttons; returns its top. items: [[picture, icon, tooltip, callback, off, name], …];
## none given: sound, music, achievements, home, the rule guide (the online mock-up's row)
static func band(root: Control, vs: Vector2, wide: bool, u: float, items: Array = []) -> float:
	var k := u * (0.62 if wide else 1.0)
	var h := 74.0 * k
	var note_h := (20.0 if wide else 30.0) * u
	var top := vs.y - note_h - h
	var b := NinePatchRect.new()
	b.texture = UiKit.art("hm_band")
	b.patch_margin_left = 110
	b.patch_margin_right = 104
	b.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE_FIT
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.position = Vector2(0, top)
	b.size = Vector2(vs.x / k, 74.0)
	b.scale = Vector2(k, k)
	root.add_child(b)
	var strip := ColorRect.new()
	strip.color = Color8(16, 10, 6, 235)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.position = Vector2(0, top + h - 2.0)
	strip.size = Vector2(vs.x, note_h + 2.0)
	root.add_child(strip)
	if items.is_empty():
		items = [
			["hm_r_sound", "", "Effektlər", func(): Sfx.set_option("sfx", not Sfx.get("sfx")); _rebuild(root), not Sfx.get("sfx"), "Sound"],
			["hm_r_music", "", "Musiqi", func(): Sfx.set_option("music", not Sfx.get("music")); _rebuild(root), not Sfx.get("music"), "Music"],
			["hm_r_board", "", "Nailiyyətlər", func(): AchievementsScreen.return_to_scene = _here(root); App.go("achievements"), false, "Achievements"],
			["hm_round", "m_home", "Ana menyu", func(): App.go("home"), false, "Home"],
			["hm_r_info", "", "Oyun bələdçisi", func(): AcademyScreen.open_guide = true; App.go("academy"), false, "Guide"],
		]
	var d := 73.0 * k * (1.08 if wide else 1.0)
	var gap := d * 1.24
	var cy := top + h / 2.0
	var x0 := vs.x / 2.0 - gap * (items.size() - 1) / 2.0
	for i in items.size():
		var s: Array = items[i]
		var rb := picture_button(root, s[0], Rect2(x0 + gap * i - d / 2.0, cy - d / 2.0, d, d), s[3])
		rb.tooltip_text = I18n.t(s[2])
		rb.name = s[5]
		if s[1] != "":
			icon_in(rb, UiKit.art(s[1]), 0.5)
		if s[4]:
			rb.self_modulate = Color(0.62, 0.6, 0.58)
			var slash := Control.new()
			slash.set_anchors_preset(Control.PRESET_FULL_RECT)
			slash.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slash.draw.connect(func(): slash.draw_line(slash.size * 0.3, slash.size * 0.7, UiKit.DANGER, maxf(2.0, 3.0 * u), true))
			rb.add_child(slash)
	# one line: the version
	var boot := root.get_node_or_null("/root/Boot")
	var line := "Tengri: War of Khans"
	if boot != null and int(boot.build) > 0:
		line += " · v1.0.%d" % int(boot.build)
	var note := outlined(line, (13.0 if wide else 15.0) * u, Color(CREAM, 0.85), vs.x - 24.0 * u)
	note.add_theme_constant_override("outline_size", maxi(2, roundi(3.0 * u)))
	note.position = Vector2(12.0 * u, top + h + note_h / 2.0 - note.size.y / 2.0)
	root.add_child(note)
	return top


static func _here(root: Control) -> String:
	return root.scene_file_path.get_file().get_basename()


static func _rebuild(root: Control) -> void:
	if root.has_method("_build"):
		root.call("_build")
	else:
		root.get_tree().change_scene_to_file(root.scene_file_path)


# ---------- pieces ----------


## The coin pill with the account's Qut (as the server sent it; "…" until then); a tap opens the store
static func qut_pill(root: Control, r: Rect2, here: String) -> TextureButton:
	var pill := picture_button(root, "hm_pill", r, func():
		StoreScreen.return_to_scene = here
		App.go("store"))
	pill.name = "QutPill"
	pill.tooltip_text = I18n.t("Mağaza")
	var k := r.size.x / 204.0
	var w: Dictionary = Store.wallet
	var text := "…" if w.is_empty() else "%s Qut" % _thousands(int(w.get("qut", 0)))
	var l := outlined(text, 18.0 * k, Color.WHITE, 104.0 * k)
	l.position = Vector2(48 * k, 26.5 * k - l.size.y / 2.0)
	pill.add_child(l)
	if w.is_empty() and Net.logged_in():
		Store.load_wallet()
	return pill


static func _thousands(n: int) -> String:
	var t := str(absi(n))
	var out := ""
	while t.length() > 3:
		out = "," + t.substr(t.length() - 3) + out
		t = t.substr(0, t.length() - 3)
	return ("-" if n < 0 else "") + t + out


## A section of a screen without the big panel: the smaller carved frame (profile)
static func section_box(pad := 22.0) -> StyleBoxTexture:
	return box_of("yt_panel_s", 43, 1.0, Vector4(pad, pad, pad, pad))


## The dark panel with carved corners over `r` (corner: how big the carved corners are drawn)
static func panel(host: Control, r: Rect2, corner: float) -> NinePatchRect:
	var k := corner / PANEL_CORNER
	var n := NinePatchRect.new()
	n.name = "Panel"
	n.texture = UiKit.art("yt_panel")
	for side in ["left", "right", "top", "bottom"]:
		n.set("patch_margin_" + side, int(PANEL_CORNER))
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.position = r.position
	n.size = r.size / k
	n.scale = Vector2(k, k)
	host.add_child(n)
	return n


## A StyleBox of a yurt picture (a 9-patch: `m` px corners drawn `scale` times their size)
static func box_of(pic: String, m: int, scale := 1.0, pad := Vector4(14, 10, 14, 10)) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = UiKit.art(pic)
	sb.texture_margin_left = m
	sb.texture_margin_right = m
	sb.texture_margin_top = m
	sb.texture_margin_bottom = m
	sb.content_margin_left = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_right = pad.z
	sb.content_margin_bottom = pad.w
	# the corners at their mock-up size, the rest stretches
	if scale != 1.0:
		sb.expand_margin_left = 0
	return sb


## The small framed plate (cards, rows, the second buttons)
static func plate_box(pad := 14.0) -> StyleBoxTexture:
	return box_of("yt_plate", 17, 1.0, Vector4(pad, pad * 0.7, pad, pad * 0.7))


## The text field's frame
static func field_box(pad := 14.0) -> StyleBoxTexture:
	return box_of("yt_field", 10, 1.0, Vector4(pad, 6, pad, 6))


## The big panel as a StyleBox (dialogs, the settings window)
static func panel_box(pad := 40.0) -> StyleBoxTexture:
	return box_of("yt_panel", int(PANEL_CORNER), 1.0, Vector4(pad, pad, pad, pad))


## A plate of three pictures: `kind`_l / _m / _r (yt_gold, yt_tab_on, yt_tab_off); flip draws it mirrored
static func draw_plate(ci: CanvasItem, kind: String, r: Rect2, tint := Color.WHITE, flip := false) -> void:
	var parts: Array = _parts.get(kind, [])
	if parts.is_empty():
		parts = UiKit.plate_parts(kind)
		_parts[kind] = parts
	if parts.size() < 3 or parts[0] == null:
		return
	if not flip:
		UiKit.draw_plate(ci, parts, r, tint)
		return
	ci.draw_set_transform(Vector2(r.position.x * 2.0 + r.size.x, 0), 0.0, Vector2(-1, 1))
	UiKit.draw_plate(ci, parts, r, tint)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## The gold button with the diamond ends (the main action). Its height comes from custom_minimum_size.
static func gold_button(text: String, cb: Callable, enabled := true, height := 64.0) -> Button:
	_load_plates()
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, height)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.text = text
	b.add_theme_font_override("font", UiKit.font("Commissioner_700Bold"))
	b.add_theme_font_size_override("font_size", roundi(height * 0.36))
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(st, CREAM)
	b.add_theme_color_override("font_disabled_color", Color(CREAM, 0.6))
	b.add_theme_color_override("font_outline_color", Color("3a2206"))
	b.add_theme_constant_override("outline_size", maxi(3, roundi(height * 0.08)))
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		var e := StyleBoxEmpty.new()
		e.content_margin_left = height * 0.75
		e.content_margin_right = height * 0.75
		b.add_theme_stylebox_override(st, e)
	var under := Control.new()
	under.name = "Plate"
	under.show_behind_parent = true
	under.set_anchors_preset(Control.PRESET_FULL_RECT)
	under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	under.draw.connect(func():
		var mode := b.get_draw_mode()
		var tint := Color(1.1, 1.08, 1.04) if mode == BaseButton.DRAW_HOVER else (Color(0.85, 0.82, 0.8) if mode in [BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED] else Color.WHITE)
		if b.disabled:
			tint = Color(0.55, 0.52, 0.5)
		draw_plate(under, "yt_gold", Rect2(Vector2.ZERO, under.size), tint))
	b.add_child(under)
	for sig in ["mouse_entered", "mouse_exited", "button_down", "button_up"]:
		b.connect(sig, under.queue_redraw)
	b.disabled = not enabled
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	return b


## A dark framed button (the second actions; Google / guest in the mock-up), with an optional icon
static func plate_button(text: String, cb: Callable, icon: Texture2D = null, enabled := true, height := 60.0) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, height)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.text = text
	b.icon = icon
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", roundi(height * 0.55))
	b.add_theme_constant_override("h_separation", 12)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_font_override("font", UiKit.font("Commissioner_700Bold"))
	b.add_theme_font_size_override("font_size", roundi(height * 0.31))
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(st, CREAM)
	b.add_theme_color_override("font_disabled_color", Color(CREAM, 0.45))
	var normal := plate_box(16)
	var hover := plate_box(16)
	hover.modulate_color = Color(1.18, 1.12, 1.05)
	var down := plate_box(16)
	down.modulate_color = Color(0.82, 0.8, 0.78)
	var off := plate_box(16)
	off.modulate_color = Color(0.6, 0.58, 0.56)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", down)
	b.add_theme_stylebox_override("hover_pressed", down)
	b.add_theme_stylebox_override("disabled", off)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.disabled = not enabled
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	return b


## The two tabs of the login form (or any switch of 2–4): the chosen one gold with carved ends
static func tabs(items: Array, chosen: String, cb: Callable, height := 50.0) -> HBoxContainer:
	_load_plates()
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 0)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in items.size():
		var id: String = items[i][0]
		var on := id == chosen
		var b := Button.new()
		b.name = "Tab_" + id
		b.focus_mode = Control.FOCUS_NONE
		b.text = I18n.upper(items[i][1])
		b.clip_text = true
		b.custom_minimum_size = Vector2(0, height)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.add_theme_font_override("font", UiKit.font("Commissioner_700Bold"))
		b.add_theme_font_size_override("font_size", roundi(height * 0.38))
		var col := CREAM if on else SOFT
		for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(st, col if st != "font_hover_color" or on else CREAM)
		b.add_theme_color_override("font_outline_color", Color("3a2206") if on else OUTLINE)
		b.add_theme_constant_override("outline_size", 3)
		for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			var e := StyleBoxEmpty.new()
			e.content_margin_left = height * 0.7
			e.content_margin_right = height * 0.7
			b.add_theme_stylebox_override(st, e)
		# the ends: the first tab points left, the last one right; the gold one has its carved ends
		var first := i == 0
		var last := i == items.size() - 1
		var under := Control.new()
		under.show_behind_parent = true
		under.set_anchors_preset(Control.PRESET_FULL_RECT)
		under.mouse_filter = Control.MOUSE_FILTER_IGNORE
		under.draw.connect(func():
			var r := Rect2(Vector2.ZERO, under.size)
			var hov := b.get_draw_mode() == BaseButton.DRAW_HOVER
			var tint := Color(1.1, 1.08, 1.04) if hov else Color.WHITE
			if on:
				# gold, its point on the outer side (mirrored when it is the right tab)
				draw_plate(under, "yt_tab_on", r, tint, last and not first)
			else:
				# dark: pointed outer end, flat inner end
				draw_plate(under, "yt_tab_off", r, tint, first and not last))
		b.add_child(under)
		for sig in ["mouse_entered", "mouse_exited"]:
			b.connect(sig, under.queue_redraw)
		b.pressed.connect(UiKit._click)
		b.pressed.connect(func(): cb.call(id))
		h.add_child(b)
	return h


## A field: a label in gold capitals over the framed box with an icon at the left, the text, and an eye
## that shows the password. Returns [holder, LineEdit].
static func field(label_text: String, placeholder: String, text := "", icon := "", secret := false, height := 56.0) -> Array:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	if label_text != "":
		var l := UiKit.label(I18n.upper(label_text), roundi(height * 0.3), LABEL_GOLD, true)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.clip_text = true
		v.add_child(l)
	var e := UiKit.input(placeholder, text, secret)
	e.custom_minimum_size = Vector2(0, height)
	e.add_theme_font_size_override("font_size", roundi(height * 0.34))
	var left := 16.0
	if icon != "":
		left = height * 0.92
	var right := height * 0.9 if secret else 16.0
	var nb := field_box()
	nb.content_margin_left = left
	nb.content_margin_right = right
	var fb := field_box()
	fb.content_margin_left = left
	fb.content_margin_right = right
	fb.modulate_color = Color(1.25, 1.18, 1.05)
	e.add_theme_stylebox_override("normal", nb)
	e.add_theme_stylebox_override("focus", fb)
	e.add_theme_stylebox_override("read_only", nb)
	e.add_theme_color_override("font_color", CREAM)
	e.add_theme_color_override("font_placeholder_color", Color(SOFT, 0.6))
	v.add_child(e)
	if icon != "":
		var ic := TextureRect.new()
		ic.texture = UiKit.art("yt_i_" + icon)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.anchor_top = 0.5
		ic.anchor_bottom = 0.5
		ic.offset_left = height * 0.22
		ic.offset_right = height * 0.22 + height * 0.5
		ic.offset_top = -height * 0.26
		ic.offset_bottom = height * 0.26
		e.add_child(ic)
	if secret:
		var eye := Button.new()
		eye.name = "Eye"
		eye.flat = true
		eye.focus_mode = Control.FOCUS_NONE
		eye.icon = UiKit.art("yt_i_eye")
		eye.expand_icon = true
		eye.tooltip_text = I18n.t("Şifrəni göstər")
		eye.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			eye.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		eye.anchor_left = 1.0
		eye.anchor_right = 1.0
		eye.anchor_top = 0.5
		eye.anchor_bottom = 0.5
		eye.offset_left = -height * 0.78
		eye.offset_right = -height * 0.2
		eye.offset_top = -height * 0.22
		eye.offset_bottom = height * 0.22
		eye.pressed.connect(func():
			e.secret = not e.secret
			eye.modulate = Color(1.3, 1.2, 1.0) if not e.secret else Color.WHITE)
		e.add_child(eye)
	return [v, e]


## The tick box of the mock-up with its words beside it; a tap anywhere on the row ticks it
static func check(text: String, on: bool, cb: Callable, size := 30.0) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.flat = true
	b.toggle_mode = true
	b.button_pressed = on
	b.text = text
	b.icon = UiKit.art("yt_check_on" if on else "yt_check_off")
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", roundi(size))
	b.add_theme_constant_override("h_separation", 12)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", roundi(size * 0.62))
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st, CREAM)
	for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.toggled.connect(func(v: bool):
		b.icon = UiKit.art("yt_check_on" if v else "yt_check_off")
		cb.call(v))
	return b


## "── ✕ VƏ YA ✕ ──"
static func or_line(text: String, height := 26.0) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 10)
	for side in ["l", "r"]:
		var t := TextureRect.new()
		t.texture = UiKit.art("yt_or_" + side)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.custom_minimum_size = Vector2(height * 120.0 / 21.0, height)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(t)
		if side == "l":
			var l := UiKit.label(I18n.upper(text), roundi(height * 0.72), SOFT, true)
			l.autowrap_mode = TextServer.AUTOWRAP_OFF
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			h.add_child(l)
	return h


## A section title inside a panel: gold capitals between two small wings
static func section(text: String, size := 22.0) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 10)
	var wl := TextureRect.new()
	wl.texture = UiKit.art("yt_wing_l")
	wl.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wl.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	wl.custom_minimum_size = Vector2(size * 2.6, size)
	h.add_child(wl)
	var l := UiKit.label(I18n.upper(text), roundi(size), LABEL_GOLD, true)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.add_theme_color_override("font_outline_color", OUTLINE)
	l.add_theme_constant_override("outline_size", 4)
	h.add_child(l)
	var wr := TextureRect.new()
	wr.texture = UiKit.art("yt_wing_r")
	wr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	wr.custom_minimum_size = Vector2(size * 2.85, size)
	h.add_child(wr)
	return h


# ---------- small helpers (pictures, labels) ----------


static func outlined(text: String, size_px: float, color: Color, width: float, lines := 1) -> Label:
	return Home.outlined(text, size_px, color, width, lines)


static func picture(host: Control, pic: String, r: Rect2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = UiKit.art(pic)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.position = r.position
	t.size = r.size
	host.add_child(t)
	return t


static func picture_button(host: Control, pic: String, r: Rect2, cb: Callable) -> TextureButton:
	var b := TextureButton.new()
	b.texture_normal = UiKit.art(pic)
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.position = r.position
	b.size = r.size
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	Home._press_look(b, b)
	host.add_child(b)
	return b


static func icon_in(b: Control, tex: Texture2D, part: float) -> void:
	if tex == null:
		return
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.size = b.size * part
	t.position = (b.size - t.size) / 2.0
	b.add_child(t)


## A soft dark fade from the top (or the bottom) edge
static func _shade(host: Control, r: Rect2, from_top: bool) -> void:
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.55) if from_top else Color(0, 0, 0, 0))
	g.set_color(1, Color(0, 0, 0, 0) if from_top else Color(0, 0, 0, 0.55))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 64
	var t := TextureRect.new()
	t.texture = gt
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.position = r.position
	t.size = r.size
	host.add_child(t)
