class_name Home
extends Control
## The home screen, drawn like the mock-up: inside a yurt with the curtains open onto the steppe camp
## at sunrise. Top: the player's card (face, name, ruler collection), the language pill, achievements
## and settings. The logo, then the ways to play as round medallions on the ground: a big one
## (continue the saved game, or a new game against the computer), "Kompüterə qarşı", "Onlayn",
## "Bir cihazda". Below: Təlim / Mağaza / Profil plates, the sound switches on a braided band, one line.
##
## The pictures (art/ui/hm_*.webp) are cut from the mock-up and laid out in its own pixels (756×1344):
## the backdrop covers the screen and the logo and the medallions keep their place in it; the top row
## keeps to the top edge and the plates and the band to the bottom edge. A wide PC window shows the
## same tall screen in the middle, over a dim, blurred copy of the backdrop.

const REF := Vector2(756.0, 1344.0)
const CREAM := Color("f6ead0")
const LABEL_GOLD := Color("f7d78b")
const OUTLINE := Color("1b1006")
## a round face (the player's ruler) inside the gold ring of the card
const ROUND_SHADER := "shader_type canvas_item;\nvoid fragment() {\n\tCOLOR = texture(TEXTURE, UV);\n\tCOLOR.a *= smoothstep(0.5, 0.47, length(UV - vec2(0.5)));\n}\n"

var _built_for := Vector2.ZERO
# the layout of the last build: the tall screen's left edge, width and scale (top and bottom rows),
# and where the backdrop's middle (logo, medallions) lands
var _sx := 0.0
var _sw := 0.0
var _u := 1.0
var _mid_s := 1.0
var _mid_o := Vector2.ZERO


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	# the PC layout may resize the screen: lay out again once the real size is known
	resized.connect(func():
		if absf(size.x - _built_for.x) > 1.0 or absf(size.y - _built_for.y) > 1.0:
			_build())
	Layout.fullscreen_changed.connect(_on_fullscreen_changed)


func _on_fullscreen_changed() -> void:
	if is_inside_tree():
		_build()


func _build() -> void:
	UiKit.clear(self)
	var vs := size if size.x > 0.0 and size.y > 0.0 else get_viewport_rect().size
	_built_for = size
	# the tall screen: the whole width on a phone, a 9:16 column in the middle of a wide window
	_sw = vs.x if vs.x <= vs.y * REF.x / REF.y * 1.02 else vs.y * REF.x / REF.y
	_sx = (vs.x - _sw) / 2.0
	_u = _sw / REF.x
	var dark := ColorRect.new()
	dark.color = Color8(16, 10, 6)
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark)
	if _sx > 1.0:
		# a wide window: a dim, blurred backdrop at the sides
		var ss := maxf(vs.x / REF.x, vs.y / REF.y)
		var side := _picture("hm_bg_blur", Rect2(vs / 2.0 - REF * ss / 2.0, REF * ss))
		side.modulate = Color(0.55, 0.5, 0.46)
	# the backdrop covers the tall screen
	var bg_s := maxf(_sw / REF.x, vs.y / REF.y)
	var bg_o := Vector2(_sx + _sw / 2.0 - REF.x / 2.0 * bg_s, vs.y / 2.0 - REF.y / 2.0 * bg_s)
	_picture("hm_bg", Rect2(bg_o, REF * bg_s))
	if _sx > 1.0:
		_edge_shade(vs)
	var plates_top := _bottom(1094.0, vs)
	if bg_o.y + 1094.0 * bg_s <= plates_top + 1.0:
		_mid_s = bg_s
		_mid_o = bg_o
	else:
		# a short screen (a tablet): the middle shrinks to fit between the top row and the plates
		_mid_s = maxf(0.45 * _u, (plates_top - 175.0 * _u) / (1094.0 - 150.0))
		_mid_o = Vector2(_sx + _sw / 2.0 - REF.x / 2.0 * _mid_s, plates_top - 1094.0 * _mid_s)

	# our own logo where the mock-up has its logo (godot/icon.png's emblem, without the square)
	var logo := TextureRect.new()
	logo.name = "Logo"
	logo.texture = UiKit.art("logo")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(logo, _mid(Rect2(223, 146, 310, 318)))
	add_child(logo)

	_medallions()
	_top_row(vs)
	_bottom_rows(vs)


# ---------- the medallions ----------


func _medallions() -> void:
	var saved = App.load_save()
	if saved != null:
		var st: Dictionary = saved.state
		var big := _medallion("hm_continue", Rect2(96, 778, 311, 311), App.continue_game, "Continue")
		big.tooltip_text = I18n.t("Davam et")
		_text_on(big, I18n.upper(I18n.t("Davam et")), Vector2(155.5, 196), 38, LABEL_GOLD, 240.0)
		# "Tur 44" in the laurel: the word on top, the number under it, in whatever order the language has
		var word := " ".join(I18n.t("Tur {n}", {"n": "#"}).split("#")).strip_edges()
		_text_on(big, word, Vector2(155.5, 236), 16, CREAM, 64.0)
		_text_on(big, str(int(st.round)), Vector2(155.5, 262), 30, CREAM, 74.0)
		_small_medallion("hm_komp", Rect2(330, 626, 172, 172), "Kompüterə qarşı", func(): _setup("ai"), Vector2(86, 151), "Ai")
		_small_medallion("hm_online", Rect2(505, 724, 172, 172), "Onlayn", _online, Vector2(86, 138), "Online")
		_small_medallion("hm_device", Rect2(440, 910, 162, 168), Layout.one_device(), func(): _setup("hotseat"), Vector2(81, 142), "Hotseat")
	else:
		# no saved game: the big medallion starts a game against the computer, the other two move up
		var big := _medallion("hm_big", Rect2(96, 778, 311, 311), func(): _setup("ai"), "Ai")
		big.tooltip_text = I18n.t("Kompüterə qarşı")
		_text_on(big, I18n.upper(I18n.t("Kompüterə qarşı")), Vector2(155.5, 210), 32, LABEL_GOLD, 220.0, 2)
		_small_medallion("hm_online", Rect2(330, 626, 172, 172), "Onlayn", _online, Vector2(86, 138), "Online")
		_small_medallion("hm_device", Rect2(510, 726, 162, 168), Layout.one_device(), func(): _setup("hotseat"), Vector2(81, 142), "Hotseat")


func _online() -> void:
	App.go("online" if Net.logged_in() else "account")


## A small medallion with its name low on the ring (the mock-up's place for it)
func _small_medallion(pic: String, r: Rect2, text: String, cb: Callable, at: Vector2, id: String) -> void:
	var b := _medallion(pic, r, cb, id)
	b.tooltip_text = I18n.t(text)
	_text_on(b, I18n.upper(I18n.t(text)), at, 19, CREAM, r.size.x * 0.86, 2)


## A round picture button laid out in the backdrop's pixels; only its round part takes taps
func _medallion(pic: String, r: Rect2, cb: Callable, id: String) -> TextureButton:
	var b := _picture_button(pic, _mid(r), cb)
	b.name = "Medallion" + id
	var img := b.texture_normal.get_image() if b.texture_normal != null else null
	if img != null:
		var mask := BitMap.new()
		mask.create_from_image_alpha(img, 0.4)
		b.texture_click_mask = mask
	return b


## A label over a picture button, centred on `at` (the picture's own pixels), shrunk to fit `width`
func _text_on(host: Control, text: String, at: Vector2, size_px: float, color: Color, width: float, lines := 1) -> void:
	var k := host.size.x / float(host.get_meta("tex_w", host.size.x))
	var l := outlined(text, size_px * k, color, width * k, lines)
	l.position = at * k - l.size / 2.0
	host.add_child(l)


## A bold label with a dark outline, kept at its size (the art does not grow with the text setting);
## shrunk until it fits `width` on one line, or on `lines` lines broken at the spaces
static func outlined(text: String, size_px: float, color: Color, width: float, lines := 1) -> Label:
	var l := Label.new()
	l.set_meta("ts", true)
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var f := UiKit.font("Commissioner_700Bold")
	l.add_theme_font_override("font", f)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", OUTLINE)
	l.add_theme_constant_override("outline_size", maxi(3, roundi(size_px * 0.22)))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override("shadow_offset_y", maxi(1, roundi(size_px * 0.08)))
	var words := text.split(" ", false)
	var fs := int(size_px)
	var rows := PackedStringArray([text])
	while fs > 9:
		rows = _wrap(words, f, fs, width) if lines > 1 and words.size() > 1 else PackedStringArray([text])
		var widest := 0.0
		for w in rows:
			widest = maxf(widest, f.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		if widest <= width and rows.size() <= lines:
			break
		fs -= 1
	# one line when it fits on one
	if f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= width:
		rows = PackedStringArray([text])
	l.text = "\n".join(rows)
	l.add_theme_font_size_override("font_size", fs)
	# two lines sit close, as in the picture
	l.add_theme_constant_override("line_spacing", -roundi(fs * 0.22))
	l.size = Vector2(width, f.get_height(fs) * rows.size() - roundi(fs * 0.22) * (rows.size() - 1))
	return l


static func _wrap(words: PackedStringArray, f: Font, fs: int, width: float) -> PackedStringArray:
	var out := PackedStringArray()
	var cur := ""
	for w in words:
		var next := w if cur == "" else cur + " " + w
		if cur != "" and f.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
			out.append(cur)
			cur = w
		else:
			cur = next
	if cur != "":
		out.append(cur)
	return out


# ---------- the top row ----------


func _top_row(vs: Vector2) -> void:
	var top := 70.0 * _u
	# the player's card: face, name ("Daxil ol" without an account), the ruler collection as a bar
	var card := _picture_button("hm_card", Rect2(_sx, top, 302 * _u, 104 * _u), func():
		Profile.return_to_scene = "home"
		App.go("profile" if Net.logged_in() else "account"))
	card.name = "PlayerCard"
	card.tooltip_text = I18n.t("Profil")
	var face := TextureRect.new()
	face.texture = Profile.face_texture()
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = ROUND_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	face.material = mat
	face.position = Vector2(23, 11) * _u
	face.size = Vector2(82, 82) * _u
	card.add_child(face)
	var who := Net.user_name if Net.logged_in() and Net.user_name != "" else I18n.t("Daxil ol")
	var name_l := _plain(who, 19.0 * _u, CREAM, 166.0 * _u)
	name_l.position = Vector2(114 * _u, 37 * _u - name_l.size.y / 2.0)
	card.add_child(name_l)
	var owned := 0
	var total := 0
	for civ in Data.civ_ids:
		for lvl in 3:
			total += 1
			if Store.owns(civ, lvl + 1):
				owned += 1
	var count := _plain("♛ %d/%d" % [owned, total], 13.0 * _u, Color(CREAM, 0.88), 80.0 * _u)
	count.position = Vector2(114 * _u, 61 * _u - count.size.y / 2.0)
	card.add_child(count)
	var bar := Control.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.position = Vector2(198, 55) * _u
	bar.size = Vector2(78, 12) * _u
	var part := float(owned) / float(maxi(total, 1))
	bar.draw.connect(func():
		var bs := UiKit.box(Color(0.06, 0.04, 0.02, 0.85), int(bar.size.y / 2.0), Color(LABEL_GOLD, 0.6))
		bs.set_border_width_all(1)
		bar.draw_style_box(bs, Rect2(Vector2.ZERO, bar.size))
		if part > 0.0:
			var fr := Rect2(Vector2(2, 2), Vector2(maxf(bar.size.y - 4.0, (bar.size.x - 4.0) * part), bar.size.y - 4.0))
			bar.draw_style_box(UiKit.box(UiKit.GOLD, int(fr.size.y / 2.0)), fr))
	card.add_child(bar)

	# the language in the middle: the globe in the coin, the language's name, ▾ in the round button
	var pill := _picture_button("hm_pill", Rect2(_sx + _sw / 2.0 - 102 * _u + 12 * _u, top + 18 * _u, 204 * _u, 53 * _u), _open_langs)
	pill.name = "LanguagePill"
	pill.tooltip_text = I18n.t("Dil")
	var globe := TextureRect.new()
	globe.texture = UiKit.art("m_globe")
	globe.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	globe.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	globe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	globe.position = Vector2(8, 8) * _u
	globe.size = Vector2(38, 38) * _u
	pill.add_child(globe)
	var lang_name := I18n.lang.to_upper()
	for x in App.LANGS:
		if x[0] == I18n.lang:
			lang_name = x[1]
	var ln := _plain(lang_name, 17.0 * _u, CREAM, 104.0 * _u)
	ln.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ln.position = Vector2(48 * _u, 26.5 * _u - ln.size.y / 2.0)
	pill.add_child(ln)
	var chev := Control.new()
	chev.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chev.position = Vector2(159, 9) * _u
	chev.size = Vector2(36, 36) * _u
	chev.draw.connect(func():
		var c := chev.size / 2.0 + Vector2(0, chev.size.y * 0.06)
		var w := chev.size.x * 0.2
		chev.draw_polyline(PackedVector2Array([c + Vector2(-w, -w * 0.5), c + Vector2(0, w * 0.5), c + Vector2(w, -w * 0.5)]), Color("4a2a08"), maxf(2.0, chev.size.x * 0.11), true))
	pill.add_child(chev)

	# achievements and settings in the frame at the right edge
	var fx := _sx + _sw - 146 * _u
	_picture("hm_frame", Rect2(fx, top - 2 * _u, 146 * _u, 100 * _u))
	var ach := _bare_button(Rect2(fx + 32 * _u, top + 25 * _u, 46 * _u, 46 * _u), func():
		AchievementsScreen.return_to_scene = "home"
		App.go("achievements"))
	ach.name = "Achievements"
	ach.tooltip_text = I18n.t("Nailiyyətlər")
	_icon_in(ach, load("res://art/icons/medal.webp"), 0.92)
	var gear := _bare_button(Rect2(fx + 83 * _u, top + 23 * _u, 48 * _u, 48 * _u), func(): UiKit.open_settings(self, func(): App.go("home")))
	gear.name = "Settings"
	gear.tooltip_text = I18n.t("Ayarlar")
	_icon_in(gear, UiKit.art("gear"), 1.0)


func _plain(text: String, size_px: float, color: Color, width: float) -> Label:
	var l := outlined(text, size_px, color, width)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.add_theme_constant_override("outline_size", maxi(2, roundi(size_px * 0.14)))
	return l


# ---------- the plates, the band and the line under it ----------


func _bottom_rows(vs: Vector2) -> void:
	var y := _bottom(1094.0, vs)
	var plates := _picture("hm_plates", Rect2(_sx + 50 * _u, y, 658 * _u, 134 * _u))
	# three tap areas over the three plates, each with its name low on the plate
	var items := [
		["Təlim", "Academy", 50.0, 226.0, func(): App.go("academy")],
		["Mağaza", "Store", 276.0, 208.0, func(): StoreScreen.return_to_scene = "home"; App.go("store")],
		["Profil", "Profile", 484.0, 224.0, func(): Profile.return_to_scene = "home"; App.go("profile" if Net.logged_in() else "account")],
	]
	for it in items:
		var b := _bare_button(Rect2(_sx + it[2] * _u, y, it[3] * _u, 134 * _u), it[4], plates)
		b.name = "Plate" + str(it[1])
		b.tooltip_text = I18n.t(it[0])
		var l := outlined(I18n.upper(I18n.t(it[0])), 19.0 * _u, CREAM, it[3] * 0.72 * _u)
		l.position = Vector2(b.size.x / 2.0, 101 * _u) - l.size / 2.0
		b.add_child(l)

	# the braided band with the round switches: sound effects, music, voice; on a PC also fullscreen, quit
	var band := NinePatchRect.new()
	band.texture = UiKit.art("hm_band")
	band.patch_margin_left = 110
	band.patch_margin_right = 104
	band.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE_FIT
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# drawn at the mock-up's own scale, so the ends keep their shape and the middle tiles
	band.position = Vector2(_sx, _bottom(1238.0, vs))
	band.size = Vector2(REF.x, 74.0)
	band.scale = Vector2(_u, _u)
	add_child(band)
	var specs: Array = []
	for o in [["sfx", "speaker", "Effektlər"], ["music", "note", "Musiqi"], ["voice", "speech", "Səs cavabı"]]:
		specs.append([o[1], o[2], func(): Sfx.set_option(o[0], not Sfx.get(o[0])); _build(), not Sfx.get(o[0]), ""])
	if Layout.is_pc():
		var fs := Layout.is_fullscreen()
		specs.append(["windowed" if fs else "fullscreen", "Pəncərə rejimi (Esc)" if fs else "Tam ekran (F11)", Layout.toggle_fullscreen, false, ""])
		specs.append(["m_exit", "Oyundan çıx", Layout.quit_game, false, "Quit"])
	var gap := 90.0 * _u
	var d := 66.0 * _u
	var cy := band.position.y + 37.0 * _u
	var x0 := _sx + _sw / 2.0 - gap * (specs.size() - 1) / 2.0
	for i in specs.size():
		var s: Array = specs[i]
		var b := _picture_button("hm_round", Rect2(x0 + gap * i - d / 2.0, cy - d / 2.0, d, d), s[2])
		b.tooltip_text = I18n.t(s[1])
		if s[4] != "":
			b.name = s[4]
		_icon_in(b, UiKit.art(s[0]), 0.56)
		if s[3]:
			# switched off: dim, with a red slash
			for c in b.get_children():
				c.modulate = Color(1, 1, 1, 0.4)
			var slash := Control.new()
			slash.set_anchors_preset(Control.PRESET_FULL_RECT)
			slash.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slash.draw.connect(func(): slash.draw_line(slash.size * 0.28, slash.size * 0.72, UiKit.DANGER, maxf(2.0, 3.0 * _u), true))
			b.add_child(slash)

	# one line: how many states and the ways to play, and the version the player runs
	var note_text := "{n} dövlət · kompüterə qarşı, dostlarla bir kompüterdə və ya onlayn" if Layout.is_pc() else "{n} dövlət · kompüterə qarşı, dostlarla bir telefonda və ya onlayn"
	var note_line := I18n.t(note_text, {"n": Data.civ_ids.size()})
	# the build number, also after a background update; 0 = the editor
	var boot := get_node_or_null("/root/Boot")
	if boot != null and int(boot.build) > 0:
		note_line += " · v1.0.%d" % int(boot.build)
	var note := outlined(note_line, 14.0 * _u, Color(CREAM, 0.9), _sw - 24.0 * _u)
	note.add_theme_constant_override("outline_size", maxi(2, roundi(3.0 * _u)))
	note.position = Vector2(_sx + 12.0 * _u, _bottom(1328.0, vs) - note.size.y / 2.0)
	add_child(note)


# ---------- helpers ----------


func _bottom(ref_y: float, vs: Vector2) -> float:
	return vs.y - (REF.y - ref_y) * _u


## A rect in the backdrop's pixels → on the screen (the logo, the medallions)
func _mid(r: Rect2) -> Rect2:
	return Rect2(_mid_o + r.position * _mid_s, r.size * _mid_s)


func _place(c: Control, r: Rect2) -> void:
	c.position = r.position
	c.size = r.size


func _picture(pic: String, r: Rect2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = UiKit.art(pic)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(t, r)
	add_child(t)
	return t


## A picture that is a button: a little brighter under the mouse, darker while pressed
func _picture_button(pic: String, r: Rect2, cb: Callable) -> TextureButton:
	var b := TextureButton.new()
	b.texture_normal = UiKit.art(pic)
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	b.focus_mode = Control.FOCUS_NONE
	if b.texture_normal != null:
		b.set_meta("tex_w", float(b.texture_normal.get_width()))
	_place(b, r)
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	_press_look(b, b)
	add_child(b)
	return b


## An invisible tap area (an icon in the frame, a plate of the picture under it)
func _bare_button(r: Rect2, cb: Callable, shown: CanvasItem = null) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	_place(b, r)
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	_press_look(b, shown if shown != null else b)
	add_child(b)
	return b


func _icon_in(b: Control, tex: Texture2D, part: float) -> void:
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


static func _press_look(b: BaseButton, shown: CanvasItem) -> void:
	b.mouse_entered.connect(func(): shown.modulate = Color(1.12, 1.1, 1.05))
	b.mouse_exited.connect(func(): shown.modulate = Color.WHITE)
	b.button_down.connect(func(): shown.modulate = Color(0.82, 0.8, 0.78))
	b.button_up.connect(func(): shown.modulate = Color.WHITE)


## A wide window: the tall screen's edges fade into the dim sides
func _edge_shade(vs: Vector2) -> void:
	for k in [0, 1]:
		var g := Gradient.new()
		g.set_color(0, Color(0, 0, 0, 0.6) if k == 0 else Color(0, 0, 0, 0))
		g.set_color(1, Color(0, 0, 0, 0) if k == 0 else Color(0, 0, 0, 0.6))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.width = 64
		gt.height = 4
		var w := 40.0 * _u
		var r := TextureRect.new()
		r.texture = gt
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_SCALE
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_place(r, Rect2(_sx + (0.0 if k == 0 else _sw - w), 0, w, vs.y))
		add_child(r)


## The ruler of a saved game's player
static func _portrait(p: Dictionary) -> Texture2D:
	var path := "res://art/portraits/%s_%d.webp" % [p.civId, int(p.get("ruler", 2))]
	return load(path) if ResourceLoader.exists(path) else MapArt.portrait(p.civId)


## The language list: a dim cover with a window of the languages; tapping outside or ✕ closes it
func _open_langs() -> void:
	var cover := ColorRect.new()
	cover.color = Color(0, 0, 0, 0.62)
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.gui_input.connect(func(e: InputEvent):
		if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.pressed:
			cover.queue_free())
	add_child(cover)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(center)
	var panel := PanelContainer.new()
	var ps := UiKit.box(UiKit.PANEL, 18, UiKit.GOLD)
	ps.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel", ps)
	panel.custom_minimum_size.x = minf(420.0, get_viewport_rect().size.x - 40.0)
	panel.gui_input.connect(func(_e: InputEvent): panel.accept_event())
	center.add_child(panel)
	var m := MarginContainer.new()
	for k in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + k, 14)
	panel.add_child(m)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 12)
	m.add_child(list)
	var head := HBoxContainer.new()
	list.add_child(head)
	var globe := TextureRect.new()
	globe.texture = UiKit.art("m_globe")
	globe.custom_minimum_size = Vector2(34, 34)
	globe.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	globe.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	globe.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(globe)
	var t := UiKit.title(I18n.t("Dil"), 28)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(t)
	var close := UiKit.button("✕", func(): cover.queue_free(), "tab")
	close.custom_minimum_size = Vector2(48, 48)
	close.tooltip_text = I18n.t("Bağla")
	head.add_child(close)
	list.add_child(UiKit.lang_grid(1, func(): cover.queue_free(); _build(), 60.0))


func _setup(mode: String) -> void:
	Setup.mode = mode
	App.go("setup")


static func _flag(id: String, size: int) -> TextureRect:
	var r := TextureRect.new()
	var path := "res://art/flags/%s.webp" % id
	r.texture = load(path) if ResourceLoader.exists(path) else null
	r.custom_minimum_size = Vector2(size, size)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return r
