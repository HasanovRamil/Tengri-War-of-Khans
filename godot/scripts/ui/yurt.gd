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
const PANEL_CORNER := 58.0

## The layout of the last frame: [wide, unit] (a phone: unit = width / 756; a PC: the backdrop's scale)
static var last_wide := false
static var last_unit := 1.0
## the plates' pictures, loaded before the first draw (a texture first loaded inside a draw call shows white)
static var _parts := {}


static func _load_plates() -> void:
	for k in ["yt_gold", "yt_tab_on", "yt_tab_off", "lp_plank", "lp_plank_gold"]:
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
## "qut_pill": the account's Qut in the coin pill by the gear (its "+" opens the store);
## "page": which page this is (default: the title): redrawn as the same page, it keeps its scroll.
static func frame(root: Control, title_text: String, back: Callable, opts := {}) -> Dictionary:
	var keep := UiKit._scroll_of(root, str(opts.get("page", title_text)))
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
		# the low-poly yurt, covering the screen (a taller phone: cut at the sides)
		var c := maxf(vs.x / PHONE.x, vs.y / PHONE.y)
		bg_rect = Rect2(Vector2((vs.x - PHONE.x * c) / 2.0, vs.y - PHONE.y * c), PHONE * c)
	last_wide = wide
	last_unit = u
	var dark := ColorRect.new()
	dark.color = Color8(16, 10, 6)
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dark)
	var bg := picture(root, "lp_bg_pc" if wide else "lp_bg", bg_rect)
	bg.name = "Backdrop"
	bg.modulate = Color(0.8, 0.76, 0.72)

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
	if opts.has("panel_title"):
		# the title on a plank over the panel's top edge (the login mock-up's "GİRİŞ")
		var size_px := (24.0 if wide else 30.0) * u
		var t := outlined(I18n.upper(str(opts.panel_title)), size_px, CREAM, pr.size.x * 0.7)
		var tw: float = t.get_theme_font("font").get_string_size(t.text, HORIZONTAL_ALIGNMENT_LEFT, -1, t.get_theme_font_size("font_size")).x
		var ph := size_px * 2.1
		var pw := minf(tw + ph * 2.2, pr.size.x * 0.8)
		var plank := Control.new()
		plank.name = "PanelTitle"
		plank.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plank.position = Vector2(pr.get_center().x - pw / 2.0, pr.position.y - ph * 0.42)
		plank.size = Vector2(pw, ph)
		plank.draw.connect(func(): draw_plate(plank, "lp_plank", Rect2(Vector2.ZERO, plank.size)))
		root.add_child(plank)
		t.size.x = pw
		t.position = plank.position + Vector2(0, ph / 2.0 - t.size.y / 2.0)
		root.add_child(t)
		pad.y += ph * 0.4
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


## "‹" and the title on its plank at the top left, the gear (and the coin pill) at the top right.
## Returns the bottom of the header.
static func header(root: Control, vs: Vector2, wide: bool, u: float, title_text: String, back: Callable, opts := {}) -> float:
	var k := u * (0.8 if wide else 1.0)
	var top := (14.0 if wide else 30.0) * u
	var side := (16.0 if wide else 22.0) * u
	var bs := Vector2(64, 64) * k
	var x := side
	if back.is_valid():
		var b := picture_button(root, "on_back", Rect2(Vector2(side, top), bs), back)
		b.name = "Back"
		b.set_meta("back", true)
		b.tooltip_text = I18n.t("Geri")
		x = side + bs.x * 0.78
	var right := vs.x - side
	if opts.get("gear", true):
		var g := picture_button(root, "yt_gear_cap", Rect2(Vector2(vs.x - side - bs.x, top), bs), func(): UiKit.open_settings(root, func(): UiKit.retheme(); root.get_tree().change_scene_to_file(root.scene_file_path)))
		g.name = "Settings"
		g.tooltip_text = I18n.t("Ayarlar")
		right = vs.x - side - bs.x - 10.0 * k
	if opts.get("qut_pill", false):
		var pw := Vector2(204, 53) * k
		qut_pill(root, Rect2(Vector2(right - pw.x, top + (bs.y - pw.y) / 2.0), pw), _here(root))
		right -= pw.x + 10.0 * k
	var cy := top + bs.y / 2.0
	var bottom := top + bs.y
	if opts.get("title_logo", false):
		# our logo at the top instead of the title (the login screens); the panel carries the title
		var lh := (115.0 if wide else 190.0) * u
		var ly := (4.0 if wide else top + bs.y * 0.6)
		var logo := picture(root, "logo", Rect2(Vector2(vs.x / 2.0 - lh * 0.65, ly), Vector2(lh * 1.3, lh)))
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.name = "Logo"
		return ly + lh + (6.0 if wide else 26.0) * u
	if title_text != "":
		var size_px := (26.0 if wide else 30.0) * u
		var t := outlined(I18n.upper(title_text), size_px, CREAM, 10000.0)
		var font := t.get_theme_font("font")
		var tw: float = font.get_string_size(t.text, HORIZONTAL_ALIGNMENT_LEFT, -1, t.get_theme_font_size("font_size")).x
		var ph := bs.y * 0.86
		var pad_l := (bs.x * 0.36) if back.is_valid() else ph * 0.5
		var pw := minf(tw + pad_l + ph * 0.75, right - x)
		var plank := Control.new()
		plank.name = "TitlePlank"
		plank.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plank.position = Vector2(x, cy - ph / 2.0)
		plank.size = Vector2(pw, ph)
		plank.draw.connect(func(): draw_plate(plank, "lp_plank", Rect2(Vector2.ZERO, plank.size)))
		root.add_child(plank)
		if back.is_valid():
			root.move_child(plank, root.get_node("Back").get_index())
		t.name = "Title"
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		t.size.x = pw - pad_l - ph * 0.5
		t.clip_text = true
		t.position = Vector2(x + pad_l, cy - t.size.y / 2.0)
		root.add_child(t)
	return bottom


## The row of small square buttons at the bottom left (sound, music, achievements, home, the guide) and
## the version line at the bottom; returns the top of the row. items: [[picture, icon, tooltip, callback, off, name], …]
static func band(root: Control, vs: Vector2, wide: bool, u: float, items: Array = []) -> float:
	var k := u * (0.72 if wide else 1.0)
	var d := 58.0 * k
	var note_h := (20.0 if wide else 26.0) * u
	var top := vs.y - note_h - d - 4.0 * u
	if items.is_empty():
		items = [
			["hm_round", "speaker", "Effektlər", func(): Sfx.set_option("sfx", not Sfx.get("sfx")); _rebuild(root), not Sfx.get("sfx"), "Sound"],
			["hm_round", "note", "Musiqi", func(): Sfx.set_option("music", not Sfx.get("music")); _rebuild(root), not Sfx.get("music"), "Music"],
			["hm_round", "i_award", "Nailiyyətlər", func(): AchievementsScreen.return_to_scene = _here(root); App.go("achievements"), false, "Achievements"],
			["hm_round", "i_yurt", "Ana menyu", func(): App.go("home"), false, "Home"],
			["hm_round", "i_info", "Oyun bələdçisi", func(): AcademyScreen.open_guide = true; App.go("academy"), false, "Guide"],
		]
	var gap := d + 10.0 * k
	var x0 := (16.0 if wide else 22.0) * u
	for i in items.size():
		var s: Array = items[i]
		var rb := picture_button(root, s[0], Rect2(x0 + gap * i, top, d, d), s[3])
		rb.tooltip_text = I18n.t(s[2])
		rb.name = s[5]
		if s[1] != "":
			icon_in(rb, UiKit.art(s[1]), 0.6)
		if s[4]:
			rb.self_modulate = Color(0.62, 0.6, 0.58)
			if s[1] != "":
				rb.get_child(rb.get_child_count() - 1).modulate = Color(0.62, 0.6, 0.58)
			var slash := Control.new()
			slash.set_anchors_preset(Control.PRESET_FULL_RECT)
			slash.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slash.draw.connect(func(): slash.draw_line(slash.size * 0.26, slash.size * 0.74, UiKit.DANGER, maxf(2.0, 3.0 * u), true))
			rb.add_child(slash)
	# one line: the version
	var boot := root.get_node_or_null("/root/Boot")
	var line := "Tengri: War of Khans"
	if boot != null and int(boot.build) > 0:
		line += " · v1.0.%d" % int(boot.build)
	var note := outlined(line, (13.0 if wide else 15.0) * u, Color(CREAM, 0.8), vs.x - 24.0 * u)
	note.add_theme_constant_override("outline_size", maxi(2, roundi(3.0 * u)))
	note.position = Vector2(12.0 * u, vs.y - note_h / 2.0 - note.size.y / 2.0 - 2.0 * u)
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
	var qut := int(w.get("qut", 0))
	var text := "…" if w.is_empty() else "%s Qut" % short_num(qut)
	if not Net.logged_in():
		text = I18n.t("Daxil ol")
	elif not w.is_empty() and absi(qut) >= SHORT_FROM:
		pill.tooltip_text += " · %s Qut" % _thousands(qut)
	var l := outlined(text, 18.0 * k, Color.WHITE, 104.0 * k)
	l.name = "Balance"
	l.position = Vector2(48 * k, 26.5 * k - l.size.y / 2.0)
	pill.add_child(l)
	if w.is_empty() and Net.logged_in():
		Store.load_wallet()
	return pill


## Below this a number is shown whole ("9,999"); from here on it is short ("10k")
const SHORT_FROM := 10000


## A big number made short for a small place (the Qut pill): 9,999 stays whole, then 10k, 12.3k, 99.9k,
## 100k, 999k, 1m, 1.2m, 12.3m, 100m, 1b. One decimal under 100 of the unit, none from 100 on; always
## cut down, never rounded up, so the pill never shows more Qut than there is (12,399 is 12.3k, not 12.4k).
static func short_num(n: int) -> String:
	var a := absi(n)
	if a < SHORT_FROM:
		return _thousands(n)
	var unit := 1000
	var suffix := "k"
	if a >= 1000000000:
		unit = 1000000000
		suffix = "b"
	elif a >= 1000000:
		unit = 1000000
		suffix = "m"
	var tenths := a / (unit / 10)
	var body := ""
	if tenths < 1000 and tenths % 10 != 0:
		body = "%d.%d" % [tenths / 10, tenths % 10]
	else:
		body = str(a / unit)
	return ("-" if n < 0 else "") + body + suffix


static func _thousands(n: int) -> String:
	var t := str(absi(n))
	var out := ""
	while t.length() > 3:
		out = "," + t.substr(t.length() - 3) + out
		t = t.substr(0, t.length() - 3)
	return ("-" if n < 0 else "") + t + out


## A section of a screen without the big panel: the smaller carved frame (profile)
static func section_box(pad := 22.0) -> StyleBoxTexture:
	# the carved rim is about 24 px wide: words never start on it
	return box_of("yt_panel_s", 43, 1.0, Vector4(maxf(pad, 30.0), pad, maxf(pad, 30.0), pad))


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


## A 9-patch box of a kit picture drawn at `scale` (corners and all), for low bars where the
## full-size corners would not fit; the scaled picture is made once and kept
static var _small := {}


static func small_box(pic: String, m: int, scale: float, pad := Vector4(10, 6, 10, 6)) -> StyleBoxTexture:
	var key := "%s@%.2f" % [pic, scale]
	if not _small.has(key):
		var src: Texture2D = UiKit.art(pic)
		var tex: Texture2D = src
		if src != null and scale != 1.0:
			var img := src.get_image()
			if img.is_compressed():
				img.decompress()
			img.resize(maxi(3, roundi(img.get_width() * scale)), maxi(3, roundi(img.get_height() * scale)), Image.INTERPOLATE_LANCZOS)
			tex = ImageTexture.create_from_image(img)
		_small[key] = tex
	var sb := StyleBoxTexture.new()
	sb.texture = _small[key]
	var mm := maxi(1, roundi(m * scale))
	sb.texture_margin_left = mm
	sb.texture_margin_right = mm
	sb.texture_margin_top = mm
	sb.texture_margin_bottom = mm
	sb.content_margin_left = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_right = pad.z
	sb.content_margin_bottom = pad.w
	return sb


## The small framed plate (cards, rows, the second buttons)
static func plate_box(pad := 14.0) -> StyleBoxTexture:
	return box_of("yt_plate", 17, 1.0, Vector4(pad, pad * 0.7, pad, pad * 0.7))


## The light wood button's frame (the second actions)
static func wood_box(pad := 14.0, red := false) -> StyleBoxTexture:
	return box_of("lp_red" if red else "lp_wood", 18, 1.0, Vector4(pad, pad * 0.6, pad, pad * 0.6))


## A drop-down (OptionButton) in the low-poly look: a wood plank with a gold arrow, and its list
## a dark carved board with gold edges, gold rows on hover, no grey radio dots, at most
## `rows` rows tall (it scrolls past that). u: the screen's scale.
static func style_option(ob: OptionButton, u := 1.0, rows := 9) -> void:
	ob.focus_mode = Control.FOCUS_NONE
	ob.flat = false
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		ob.add_theme_stylebox_override(st, wood_box(16.0 * u))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		ob.add_theme_color_override(c, CREAM)
	ob.add_theme_color_override("font_outline_color", OUTLINE)
	ob.add_theme_constant_override("outline_size", roundi(3.0 * u))
	ob.add_theme_constant_override("arrow_margin", roundi(14.0 * u))
	var pm := ob.get_popup()
	var fs := roundi(18.0 * u)
	var board := StyleBoxFlat.new()
	board.bg_color = Color("2b1a0e")
	board.border_color = Color("c9963f")
	board.set_border_width_all(maxi(2, roundi(3.0 * u)))
	board.set_corner_radius_all(roundi(10.0 * u))
	board.shadow_color = Color(0, 0, 0, 0.55)
	board.shadow_size = roundi(10.0 * u)
	board.set_content_margin_all(8.0 * u)
	pm.add_theme_stylebox_override("panel", board)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color("d9a441")
	hover.set_corner_radius_all(roundi(6.0 * u))
	pm.add_theme_stylebox_override("hover", hover)
	var line := StyleBoxLine.new()
	line.color = Color(0.79, 0.59, 0.25, 0.35)
	line.thickness = 1
	pm.add_theme_stylebox_override("separator", line)
	pm.add_theme_font_size_override("font_size", fs)
	pm.add_theme_color_override("font_color", CREAM)
	pm.add_theme_color_override("font_hover_color", Color("1b1006"))
	pm.add_theme_color_override("font_disabled_color", SOFT)
	pm.add_theme_constant_override("v_separation", roundi(12.0 * u))
	pm.add_theme_constant_override("h_separation", roundi(10.0 * u))
	pm.add_theme_constant_override("item_start_padding", roundi(14.0 * u))
	pm.add_theme_constant_override("item_end_padding", roundi(14.0 * u))
	# the chosen row: a small gold dot instead of Godot's grey radio buttons
	var none := ImageTexture.create_from_image(Image.create(maxi(1, roundi(10.0 * u)), 1, false, Image.FORMAT_RGBA8))
	var dot_img := Image.create(maxi(4, roundi(10.0 * u)), maxi(4, roundi(10.0 * u)), false, Image.FORMAT_RGBA8)
	var r := dot_img.get_width() / 2.0
	for y in dot_img.get_height():
		for x in dot_img.get_width():
			if Vector2(x + 0.5 - r, y + 0.5 - r).length() <= r:
				dot_img.set_pixel(x, y, Color("f2c76e"))
	var dot := ImageTexture.create_from_image(dot_img)
	for k in ["radio_unchecked", "radio_unchecked_disabled", "unchecked", "unchecked_disabled"]:
		pm.add_theme_icon_override(k, none)
	for k in ["radio_checked", "radio_checked_disabled", "checked", "checked_disabled"]:
		pm.add_theme_icon_override(k, dot)
	# a long list scrolls instead of covering the whole screen
	# (Window.max_size is ignored when a side is under min_size, so the width gets a big cap)
	pm.max_size = Vector2i(8192, roundi((fs + 12.0 * u) * 1.35 * rows + 16.0 * u))
	# the list as wide as the plank, right under it
	ob.resized.connect(func():
		pm.min_size = Vector2i(roundi(ob.size.x), 0))


## The text field's frame
static func field_box(pad := 14.0) -> StyleBoxTexture:
	return box_of("yt_field", 12, 1.0, Vector4(pad, 6, pad, 6))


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
	var normal := wood_box(16)
	var hover := wood_box(16)
	hover.modulate_color = Color(1.12, 1.08, 1.04)
	var down := wood_box(16)
	down.modulate_color = Color(0.82, 0.8, 0.78)
	var off := wood_box(16)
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
	h.add_theme_constant_override("separation", roundi(height * 0.14))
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
			# three or four tabs share the row: smaller ends leave room for the word
			e.content_margin_left = height * (0.7 if items.size() <= 2 else 0.4)
			e.content_margin_right = height * (0.7 if items.size() <= 2 else 0.4)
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
	# the boxes were low for typing a password or an e-mail (54 px on a PC): a fifth taller, never under 64
	var text_px := roundi(height * 0.34)
	height = maxf(height * 1.2, 64.0)
	e.custom_minimum_size = Vector2(0, height)
	e.add_theme_font_size_override("font_size", text_px + 2)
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
