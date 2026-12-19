class_name Home
extends Control
## The home screen, drawn one to one like the mock-up: inside a yurt with the curtains open onto the
## steppe camp at sunrise. Top: the player's card (face, name, achievements as the level bar), the coin
## pill (rulers owned of all, "+" opens the store), the letter (friends) and the gear (settings). Our
## logo, then four round medallions on the ground: the big one (continue the saved game, or a new game),
## "Kompüterə qarşı", "Onlayn" (with how many play online now) and "Bir cihazda". Below: Təlim / Mağaza /
## Profil plates, the round buttons on the braided band (sound, music, achievements, the rule guide) and
## one line.
##
## The pictures (art/ui/hm_*.webp) are cut from the mock-up and laid out in its own pixels (756×1344),
## scaled to the screen's width. The mock-up sits at the bottom; a taller phone shows more of the yurt's
## roof above it, with the top row at the top. A wider or shorter screen (a tablet, a PC window) shows
## it as a 9:16 column over a dim, blurred copy of the backdrop.

const REF := Vector2(756.0, 1344.0)
const CREAM := Color("f6ead0")
const LABEL_GOLD := Color("f7d78b")
const OUTLINE := Color("1b1006")
## roof in the backdrop above the mock-up's own top (a taller phone shows more of it)
const ROOF := 460.0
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
## players online, from the server (-1 = not known yet); kept between builds
static var online_players := -1
var _asking := false
var _online_pill: TextureRect
var _online_dot: Control
var _online_label: Label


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
	# the Qut on the pill: ask the server, draw again when it answers
	Store.wallet_changed.connect(_on_fullscreen_changed)
	Store.load_wallet()


func _on_fullscreen_changed() -> void:
	if is_inside_tree():
		_build()


func _build() -> void:
	UiKit.clear(self)
	var vs := size if size.x > 0.0 and size.y > 0.0 else get_viewport_rect().size
	_built_for = size
	# a phone (9:16 or taller): the mock-up across the whole width; anything wider or shorter (a tablet,
	# a PC window) shows it as a 9:16 column in the middle
	var tall := vs.y >= vs.x * REF.y / REF.x - 1.0
	_sw = vs.x if tall else vs.y * REF.x / REF.y
	_sx = (vs.x - _sw) / 2.0
	_u = _sw / REF.x
	var dark := ColorRect.new()
	dark.color = Color8(16, 10, 6)
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark)
	if not tall:
		# a dim, blurred backdrop at the sides
		var ss := maxf(vs.x / REF.x, vs.y / REF.y)
		var side := _picture("hm_bg_blur", Rect2(vs / 2.0 - REF * ss / 2.0, REF * ss))
		side.modulate = Color(0.55, 0.5, 0.46)
	# the mock-up sits at the bottom; a taller phone shows more of the yurt's roof above it (the
	# backdrop has 460 px of roof over the mock-up's own top)
	_mid_s = _u
	_mid_o = Vector2(_sx, vs.y - REF.y * _u)
	_picture("hm_bg", Rect2(_mid_o - Vector2(0, ROOF * _u), Vector2(REF.x, REF.y + ROOF) * _u))
	if not tall:
		_edge_shade(vs)

	# our own logo where the mock-up has its logo (godot/icon.png's emblem, without the square)
	var logo := TextureRect.new()
	logo.name = "Logo"
	logo.texture = UiKit.art("logo")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(logo, _mid(Rect2(218, 148, 320, 312)))
	add_child(logo)

	_medallions()
	_top_row()
	_bottom_rows(vs)
	_ask_online()


# ---------- the medallions ----------


func _medallions() -> void:
	# the big one: the saved game, or a new game against the computer
	var saved = App.load_save()
	if saved != null:
		var big := _medallion("hm_continue", Rect2(66, 748, 371, 371), App.continue_game, "Continue")
		big.tooltip_text = I18n.t("Davam et")
		_text_on(big, I18n.upper(I18n.t("Davam et")), Vector2(185.5, 226), 38, LABEL_GOLD, 240.0)
		# "Tur 44" in the laurel: the word on top, the number under it, in whatever order the language has
		var word := " ".join(I18n.t("Tur {n}", {"n": "#"}).split("#")).strip_edges()
		_text_on(big, word, Vector2(185.5, 266), 16, CREAM, 64.0)
		_text_on(big, str(int(saved.state.round)), Vector2(185.5, 292), 30, CREAM, 74.0)
	else:
		var big := _medallion("hm_big", Rect2(66, 748, 371, 371), func(): _setup("ai"), "New")
		big.tooltip_text = I18n.t("Yeni oyun")
		_text_on(big, I18n.upper(I18n.t("Yeni oyun")), Vector2(185.5, 244), 38, LABEL_GOLD, 230.0, 2)
	_small_medallion("hm_komp", Rect2(316, 612, 200, 200), "Kompüterə qarşı", func(): _setup("ai"), Vector2(100, 165), "Ai")
	var online := _small_medallion("hm_online", Rect2(491, 710, 200, 200), "Onlayn", _online, Vector2(100, 152), "Online")
	_small_medallion("hm_device", Rect2(430, 900, 182, 188), Layout.one_device(), func(): _setup("hotseat"), Vector2(91, 152), "Hotseat")
	# how many play online now: a green dot on the ring and "12 Oyunçu" under it (shown once known)
	var k := online.size.x / 200.0
	_online_dot = Control.new()
	_online_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_online_dot.position = Vector2(151, 47) * k - Vector2(9, 9) * k
	_online_dot.size = Vector2(18, 18) * k
	_online_dot.draw.connect(func():
		var c := _online_dot.size / 2.0
		_online_dot.draw_circle(c, c.x, Color("1d5a24"))
		_online_dot.draw_circle(c, c.x * 0.78, Color("47d65a"))
		_online_dot.draw_circle(c - Vector2(c.x, c.x) * 0.25, c.x * 0.25, Color(1, 1, 1, 0.55)))
	online.add_child(_online_dot)
	_online_pill = _picture("hm_count", _mid(Rect2(527, 874, 121, 32)))
	_online_pill.name = "OnlineCount"
	var dot := Control.new()
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.position = Vector2(13, 9) * _u
	dot.size = Vector2(14, 14) * _u
	dot.draw.connect(func(): dot.draw_circle(dot.size / 2.0, dot.size.x / 2.0, Color("47d65a")))
	_online_pill.add_child(dot)
	_online_label = _plain("", 15.0 * _u, CREAM, 88.0 * _u)
	_online_label.position = Vector2(31 * _u, 16 * _u - _online_label.size.y / 2.0)
	_online_pill.add_child(_online_label)
	_show_online()


func _online() -> void:
	App.go("online" if Net.logged_in() else "account")


## the online count from the server; an older server without it leaves the pill hidden
func _ask_online() -> void:
	if _asking:
		return
	_asking = true
	var r: Dictionary = await Net.call_api("GET", "/api/online")
	_asking = false
	if r.get("ok", false) and r.data is Dictionary and r.data.has("players"):
		online_players = int(r.data.players)
	if is_inside_tree():
		_show_online()


func _show_online() -> void:
	if not is_instance_valid(_online_pill):
		return
	var known := online_players >= 0
	_online_pill.visible = known
	_online_dot.visible = online_players > 0
	if known:
		_online_label.text = I18n.t("{n} oyunçu", {"n": online_players})


## A small medallion with its name low on the ring (the mock-up's place for it)
func _small_medallion(pic: String, r: Rect2, text: String, cb: Callable, at: Vector2, id: String) -> TextureButton:
	var b := _medallion(pic, r, cb, id)
	b.tooltip_text = I18n.t(text)
	_text_on(b, I18n.upper(I18n.t(text)), at, 19, CREAM, 150.0, 2)
	return b


## A round picture button laid out in the backdrop's pixels; only its round part takes taps
func _medallion(pic: String, r: Rect2, cb: Callable, id: String) -> TextureButton:
	var b := _picture_button(pic, _mid(r), cb)
	b.name = "Medallion" + id
	var img := b.texture_normal.get_image() if b.texture_normal != null else null
	if img != null:
		var mask := BitMap.new()
		mask.create_from_image_alpha(img, 0.6)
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
	l.text = "\n".join(rows)
	l.add_theme_font_size_override("font_size", fs)
	# two lines sit close, as in the picture
	l.add_theme_constant_override("line_spacing", -roundi(fs * 0.34))
	l.size = Vector2(width, f.get_height(fs) * rows.size() - roundi(fs * 0.34) * (rows.size() - 1))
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


func _top_row() -> void:
	var top := 70.0 * _u
	# the player's card: face, name ("Daxil ol" without an account), achievements as the level bar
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
	var name_l := _plain(who, 19.0 * _u, Color.WHITE, 166.0 * _u)
	name_l.position = Vector2(118 * _u, 36 * _u - name_l.size.y / 2.0)
	card.add_child(name_l)
	var got: int = Awards.unlocked_ids().size()
	var all: int = maxi(1, Achievements.data().achievements.size())
	var count := _plain("★ %d/%d" % [got, all], 15.0 * _u, Color(CREAM, 0.9), 70.0 * _u)
	count.position = Vector2(118 * _u, 58 * _u - count.size.y / 2.0)
	card.add_child(count)
	var bar := Control.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.position = Vector2(186, 51) * _u
	bar.size = Vector2(90, 14) * _u
	var part := float(got) / float(all)
	bar.draw.connect(func():
		var bs := UiKit.box(Color(0.08, 0.05, 0.02, 0.9), int(bar.size.y / 2.0), Color("8a6a3a"))
		bs.set_border_width_all(1)
		bar.draw_style_box(bs, Rect2(Vector2.ZERO, bar.size))
		if part > 0.0:
			var fr := Rect2(Vector2(2, 2), Vector2(maxf(bar.size.y - 4.0, (bar.size.x - 4.0) * part), bar.size.y - 4.0))
			bar.draw_style_box(UiKit.box(Color("e9b949"), int(fr.size.y / 2.0)), fr))
	card.add_child(bar)

	# the coin pill in the middle: the account's Qut once the server sent it, else the rulers the player has
	# of the whole roster; "+" (and the pill) → store
	var owned := 0
	var total := Data.roster.size()
	for id in Data.roster:
		if Store.owns_ruler(id):
			owned += 1
	var pill := _picture_button("hm_pill", Rect2(_sx + 388 * _u, top + 18 * _u, 204 * _u, 53 * _u), func():
		StoreScreen.return_to_scene = "home"
		App.go("store"))
	pill.name = "RulerPill"
	pill.tooltip_text = I18n.t("Hökmdar kolleksiyası")
	var pill_text := "%d/%d" % [owned, total]
	if Net.logged_in() and not Store.wallet.is_empty():
		pill_text = StoreScreen._num(Store.qut()) + " Qut"
		pill.tooltip_text = I18n.t("Qut al")
	var pl := _plain(pill_text, 19.0 * _u, Color.WHITE, 104.0 * _u)
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pl.position = Vector2(48 * _u, 26.5 * _u - pl.size.y / 2.0)
	pill.add_child(pl)

	# the frame at the right edge: the letter (friends and their invitations) and the gear (settings)
	var fx := _sx + _sw - 146 * _u
	_picture("hm_frame", Rect2(fx, top - 2 * _u, 146 * _u, 100 * _u))
	var mail := _bare_button(Rect2(fx + 26 * _u, top + 22 * _u, 56 * _u, 52 * _u), func():
		Friends.invite_game = ""
		App.go("friends" if Net.logged_in() else "account"))
	mail.name = "Friends"
	mail.tooltip_text = I18n.t("Dostlar")
	var gear := _bare_button(Rect2(fx + 82 * _u, top + 20 * _u, 50 * _u, 54 * _u), func(): UiKit.open_settings(self, func(): App.go("home")))
	gear.name = "Settings"
	gear.tooltip_text = I18n.t("Ayarlar")


func _plain(text: String, size_px: float, color: Color, width: float) -> Label:
	var l := outlined(text, size_px, color, width)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.add_theme_constant_override("outline_size", maxi(2, roundi(size_px * 0.14)))
	return l


# ---------- the plates, the band and the line under it ----------


func _bottom_rows(vs: Vector2) -> void:
	var y := _mid_o.y + 1094.0 * _u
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

	# the braided band with the mock-up's round buttons: sound effects, music, achievements, the rule
	# guide; on a PC also fullscreen and quit
	var band := NinePatchRect.new()
	band.texture = UiKit.art("hm_band")
	band.patch_margin_left = 110
	band.patch_margin_right = 104
	band.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE_FIT
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# drawn at the mock-up's own scale, so the ends keep their shape and the middle tiles
	band.position = Vector2(_sx, _mid_o.y + 1238.0 * _u)
	band.size = Vector2(REF.x, 74.0)
	band.scale = Vector2(_u, _u)
	add_child(band)
	var specs: Array = [
		["hm_r_sound", "", "Effektlər", func(): Sfx.set_option("sfx", not Sfx.get("sfx")); _build(), not Sfx.get("sfx"), "Sound"],
		["hm_r_music", "", "Musiqi", func(): Sfx.set_option("music", not Sfx.get("music")); _build(), not Sfx.get("music"), "Music"],
		["hm_r_board", "", "Nailiyyətlər", func(): AchievementsScreen.return_to_scene = "home"; App.go("achievements"), false, "Achievements"],
		["hm_r_info", "", "Oyun bələdçisi", func(): AcademyScreen.open_guide = true; App.go("academy"), false, "Guide"],
	]
	if Layout.is_pc():
		var fs := Layout.is_fullscreen()
		specs.append(["hm_round", "windowed" if fs else "fullscreen", "Pəncərə rejimi (Esc)" if fs else "Tam ekran (F11)", Layout.toggle_fullscreen, false, "Fullscreen"])
		specs.append(["hm_round", "m_exit", "Oyundan çıx", Layout.quit_game, false, "Quit"])
	var gap := 90.0 * _u
	var d := 73.0 * _u
	var cy := _mid_o.y + 1273.0 * _u
	var x0 := _sx + _sw / 2.0 - gap * (specs.size() - 1) / 2.0 + (0.0 if specs.size() == 4 else 0.0)
	if specs.size() == 4:
		x0 = _sx + 242.0 * _u
	for i in specs.size():
		var s: Array = specs[i]
		var b := _picture_button(s[0], Rect2(x0 + gap * i - d / 2.0, cy - d / 2.0, d, d), s[3])
		b.tooltip_text = I18n.t(s[2])
		b.name = s[5]
		if s[1] != "":
			_icon_in(b, UiKit.art(s[1]), 0.5)
		if s[4]:
			# switched off: dim, with a red slash
			b.self_modulate = Color(0.62, 0.6, 0.58)
			var slash := Control.new()
			slash.set_anchors_preset(Control.PRESET_FULL_RECT)
			slash.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slash.draw.connect(func(): slash.draw_line(slash.size * 0.3, slash.size * 0.7, UiKit.DANGER, maxf(2.0, 3.0 * _u), true))
			b.add_child(slash)

	# one line: the version the player runs, how many states and the ways to play
	var note_text := "{n} dövlət · kompüterə qarşı, dostlarla bir kompüterdə və ya onlayn" if Layout.is_pc() else "{n} dövlət · kompüterə qarşı, dostlarla bir telefonda və ya onlayn"
	var note_line := I18n.t(note_text, {"n": Data.civ_ids.size()})
	# the build number, also after a background update; 0 = the editor
	var boot := get_node_or_null("/root/Boot")
	if boot != null and int(boot.build) > 0:
		note_line += " · v1.0.%d" % int(boot.build)
	var note := outlined(note_line, 15.0 * _u, Color(CREAM, 0.92), _sw - 24.0 * _u)
	note.add_theme_constant_override("outline_size", maxi(2, roundi(3.0 * _u)))
	note.position = Vector2(_sx + 12.0 * _u, _mid_o.y + 1327.0 * _u - note.size.y / 2.0)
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
