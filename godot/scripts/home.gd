class_name Home
extends Control
## The home screen of the low-poly mock-ups (tengri-yurd/lowpoly/01_home): inside the yurt.
## A phone: the player's face, name and level at the top left, the Qut pill, the friends' letter and the
## gear at the top right, our wolf logo, three wooden planks (Yeni oyun, Onlayn oyun with how many play
## now, Davam et with the saved game's turn), four square tiles (Mağaza, Kolleksiya, Liderlik,
## Akademiya), the daily chain (the login calendar of the account), the small square buttons and one line.
## A PC window (16:10 to 2:1): the same, the three planks as big square tiles in a row, the four small
## tiles under them and the daily chain at the right (01_home_b).
##
## Laid out in the mock-up's pixels: a phone 756 wide (the top row from the top, the tiles, the chain
## and the buttons from the bottom, the planks in the middle); a PC 1344×756 over the whole window.

const REF := Vector2(756.0, 1344.0)
const PC := Vector2(1344.0, 756.0)
const CREAM := Color("f6ead0")
const LABEL_GOLD := Color("f7d78b")
const SOFT := Color("d9c9a6")
const OUTLINE := Color("1b1006")
const GREEN := Color("5fd35f")
## a round face (the player's ruler) inside the frame of the card
const ROUND_SHADER := "shader_type canvas_item;\nvoid fragment() {\n\tCOLOR = texture(TEXTURE, UV);\n\tCOLOR.a *= smoothstep(0.5, 0.47, length(UV - vec2(0.5)));\n}\n"

var _built_for := Vector2.ZERO
## the layout of the last build: the column's left edge and width, the unit (screen px per mock-up px)
var _sx := 0.0
var _sw := 0.0
var _u := 1.0
var _wide := false
## players online, from the server (-1 = not known yet); kept between builds
static var online_players := -1
## unread letters in the mailbox (asked once the screen opens, and when a letter comes)
static var mail_unread := 0
var _asking := false
var _online_label: Label
var _online_dot: Control


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	resized.connect(func():
		if absf(size.x - _built_for.x) > 1.0 or absf(size.y - _built_for.y) > 1.0:
			_build())
	Layout.fullscreen_changed.connect(_on_fullscreen_changed)
	Store.wallet_changed.connect(_on_wallet)
	if Net.logged_in() and Store.wallet.is_empty():
		Store.load_wallet()
	if Net.logged_in():
		Net.mail_changed.connect(_ask_mail)
		_ask_mail()
	# opened from a notification about the saved game: straight into it (the day's reward is here, on home)
	if App.reminders != null and App.reminders.opened_kind == "game":
		App.reminders.route.call_deferred()
	elif App.reminders != null:
		App.reminders.opened_kind = ""


func _ask_mail() -> void:
	var r: Dictionary = await Net.call_api("GET", "/api/mail")
	if not is_inside_tree() or not r.ok or not r.data is Dictionary:
		return
	var n := int(r.data.get("unread", 0))
	if n != mail_unread:
		mail_unread = n
		_build()


func _on_fullscreen_changed() -> void:
	if is_inside_tree():
		_build()


func _on_wallet() -> void:
	if is_inside_tree():
		_build()


## A landscape screen from 16:10 up (a PC window, a phone turned on its side, 19.5:9 and wider too)
## has the PC mock-up's own layout, scaled to the height and centred; others keep the tall one
static func wide_layout(vs: Vector2) -> bool:
	var a := vs.x / maxf(1.0, vs.y)
	return a >= 1.58


func _build() -> void:
	UiKit.clear(self)
	var vs := size if size.x > 0.0 and size.y > 0.0 else get_viewport_rect().size
	_built_for = size
	_wide = wide_layout(vs)
	var dark := ColorRect.new()
	dark.color = Color8(16, 10, 6)
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark)
	if _wide:
		var s := maxf(vs.x / PC.x, vs.y / PC.y)
		var bg := _picture("lp_bg_pc", Rect2((vs - PC * s) / 2.0, PC * s))
		bg.name = "Backdrop"
		_sx = 0.0
		_sw = vs.x
		_u = minf(vs.x / PC.x, vs.y / PC.y)
		_build_wide(vs)
	else:
		# the backdrop covers the screen; the layout is a column 756 wide (the whole width of a phone,
		# the middle of a tablet or a square window)
		var c := maxf(vs.x / REF.x, vs.y / REF.y)
		var bg := _picture("lp_bg", Rect2(Vector2((vs.x - REF.x * c) / 2.0, vs.y - REF.y * c), REF * c))
		bg.name = "Backdrop"
		_sw = minf(vs.x, vs.y * REF.x / REF.y)
		_sx = (vs.x - _sw) / 2.0
		_u = _sw / REF.x
		_build_tall(vs)
	_ask_online()


# ---------- a phone ----------


func _build_tall(vs: Vector2) -> void:
	_player_card(Rect2(_p(30, 32), Vector2(150, 150) * _u), true)
	_top_right(_sx + _sw - 22.0 * _u, 36.0 * _u, 1.0, true)
	_logo(Rect2(_p(234, 62), Vector2(288, 222) * _u))
	# from the bottom: the line, the small buttons, the daily chain, the tiles
	var note_y := vs.y - 18.0 * _u
	var row_top := vs.y - 118.0 * _u
	_small_buttons(Vector2(_sx + 22.0 * _u, row_top), 58.0 * _u)
	_note(note_y)
	var chain := Rect2(_sx + 46.0 * _u, row_top - 16.0 * _u - 172.0 * _u, 664.0 * _u, 172.0 * _u)
	_daily_chain(chain, false)
	var tiles_top := chain.position.y - 22.0 * _u - 160.0 * _u
	var tw := 124.0 * _u
	var xs := [84.0, 239.0, 394.0, 549.0]
	var tiles := _tile_specs()
	for i in tiles.size():
		_tile(tiles[i], Rect2(Vector2(_sx + xs[i] * _u, tiles_top), Vector2(tw, tw)), 21.0 * _u)
	# the planks in the middle of what is left
	var planks := _plank_specs()
	var ph := 122.0 * _u
	var gap := 34.0 * _u
	var top_free := 372.0 * _u
	var block := ph * planks.size() + gap * (planks.size() - 1)
	var y0 := top_free + maxf(0.0, (tiles_top - 24.0 * _u - top_free - block) / 2.0)
	for i in planks.size():
		_plank(planks[i], Rect2(Vector2(_sx + 160.0 * _u, y0 + (ph + gap) * i), Vector2(440.0 * _u, ph)))


# ---------- a PC window ----------


func _build_wide(vs: Vector2) -> void:
	var o := (vs - PC * _u) / 2.0
	var at := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * _u
	_player_card(Rect2(Vector2(22, 22) * _u, Vector2(132, 132) * _u), false)
	_top_right(vs.x - 18.0 * _u, 20.0 * _u, 0.82)
	_logo(Rect2(at.call(507, 10), Vector2(330, 174) * _u))
	# the three big tiles
	var planks := _plank_specs()
	var bw := 232.0 * _u
	var gap := 30.0 * _u
	var x0 := o.x + 672.0 * _u - (bw * planks.size() + gap * (planks.size() - 1)) / 2.0
	for i in planks.size():
		_big_tile(planks[i], Rect2(Vector2(x0 + (bw + gap) * i, o.y + 262.0 * _u), Vector2(bw, 220.0 * _u)))
	# the four small tiles and the daily chain
	# above the row of small buttons at the bottom left: on a 16:9 screen the store tile reached down into it
	var row_top := vs.y - 94.0 * _u
	var ty := minf(552.0, (row_top - 8.0 * _u - o.y) / _u - 142.0)
	var tiles := _tile_specs()
	var sw := 142.0 * _u
	for i in tiles.size():
		_tile(tiles[i], Rect2(at.call(352 + 160 * i, ty), Vector2(sw, sw)), 17.0 * _u, true)
	_daily_chain(Rect2(at.call(1012, ty), Vector2(312, 168) * _u), true)
	_small_buttons(Vector2(18.0 * _u, row_top), 48.0 * _u)
	_note(vs.y - 14.0 * _u)


# ---------- the parts ----------


## The face of the player's best ruler in its frame, the name and the level (from the account)
func _player_card(r: Rect2, below: bool) -> void:
	var card := _bare_button(Rect2(r.position, r.size + (Vector2(60, 96) * _u if below else Vector2(260, 0) * _u)), func():
		Profile.return_to_scene = "home"
		App.go("profile" if Net.logged_in() else "account"))
	card.name = "PlayerCard"
	card.tooltip_text = I18n.t("Profil")
	if below:
		card.position.x -= 30.0 * _u
	var frame := _nine("lp_tile", 17, Rect2(r.position, r.size))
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
	face.position = r.position + r.size * 0.08
	face.size = r.size * 0.84
	add_child(face)
	var who := Net.user_name if Net.logged_in() and Net.user_name != "" else I18n.t("Daxil ol")
	var lvl := int(Store.wallet.get("level", 0)) if Net.logged_in() else 0
	var lvl_text := I18n.t("Səviyyə {n}", {"n": lvl}) if lvl > 0 else ""
	if below:
		var nl := outlined(I18n.upper(who), 24.0 * _u, CREAM, 210.0 * _u)
		nl.position = Vector2(r.get_center().x - nl.size.x / 2.0, r.end.y + 10.0 * _u)
		nl.name = "PlayerName"
		add_child(nl)
		if lvl_text != "":
			var pl := _plate_label(lvl_text, 19.0 * _u, Vector2(r.get_center().x, nl.position.y + nl.size.y + 22.0 * _u))
			pl.name = "PlayerLevel"
	else:
		# the PC card: the name on a plank at the right of the face, the level on a plate under it
		var pw := 250.0 * _u
		var plank := Control.new()
		plank.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plank.position = Vector2(r.end.x - 14.0 * _u, r.position.y + r.size.y * 0.18)
		plank.size = Vector2(pw, r.size.y * 0.36)
		plank.draw.connect(func(): Yurt.draw_plate(plank, "lp_plank", Rect2(Vector2.ZERO, plank.size)))
		add_child(plank)
		move_child(plank, frame.get_index())
		var nl := outlined(I18n.upper(who), 22.0 * _u, CREAM, pw - 60.0 * _u)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		nl.position = plank.position + Vector2(30.0 * _u, plank.size.y / 2.0 - nl.size.y / 2.0)
		nl.name = "PlayerName"
		add_child(nl)
		if lvl_text != "":
			var pl := _plate_label(lvl_text, 17.0 * _u, Vector2(plank.position.x + 90.0 * _u, plank.position.y + plank.size.y + 26.0 * _u))
			pl.name = "PlayerLevel"


## Words on the small dark plate, centred on `c`
func _plate_label(text: String, size_px: float, c: Vector2) -> Control:
	var l := outlined(text, size_px, CREAM, 400.0)
	var f := l.get_theme_font("font")
	var w: float = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x + size_px * 1.6
	var r := Rect2(c - Vector2(w, size_px * 1.8) / 2.0, Vector2(w, size_px * 1.8))
	var p := _nine("yt_plate", 17, r)
	l.size.x = w
	l.position = r.position + (r.size - l.size) / 2.0
	add_child(l)
	return p


## The Qut pill, the letter (friends) and the gear, right-aligned at `right`
func _top_right(right: float, top: float, k: float, two_rows := false) -> void:
	var bs := 60.0 * _u * k
	var pw := Vector2(204, 53) * _u * k * 1.05
	var by := top + (pw.y + 14.0 * _u if two_rows else 0.0)
	var pill_right := right if two_rows else right - bs * 3.0 - 32.0 * _u
	var pill := Yurt.qut_pill(self, Rect2(Vector2(pill_right - pw.x, top + (0.0 if two_rows else (bs - pw.y) / 2.0)), pw), "home")
	pill.name = "QutPill"
	top = by
	var gear := _picture_button("yt_gear_cap", Rect2(right - bs, top, bs, bs), func(): UiKit.open_settings(self, func(): App.go("home")))
	gear.name = "Settings"
	gear.tooltip_text = I18n.t("Ayarlar")
	# the letter: the mailbox (rewards and news from the game); a red count while letters are unread
	var mail := _bare_button(Rect2(right - bs * 2.0 - 10.0 * _u, top, bs, bs), func(): App.go("mail" if Net.logged_in() else "account"))
	mail.name = "Mail"
	mail.tooltip_text = I18n.t("Mesajlar")
	_nine("lp_sq", 12, Rect2(Vector2.ZERO, mail.size), mail)
	_icon_in(mail, UiKit.art("i_mail"), 0.62)
	# friends: the list, the invites (before only from the profile and the online page)
	var friends := _bare_button(Rect2(right - bs * 3.0 - 20.0 * _u, top, bs, bs), func():
		if Net.logged_in():
			Friends.invite_game = ""
			App.go("friends")
		else:
			App.go("account"))
	friends.name = "Friends"
	friends.tooltip_text = I18n.t("Dostlar")
	_nine("lp_sq", 12, Rect2(Vector2.ZERO, friends.size), friends)
	_icon_in(friends, UiKit.art("m_people"), 0.62)
	if mail_unread > 0:
		var badge := Label.new()
		badge.name = "MailBadge"
		badge.text = str(mini(mail_unread, 99))
		badge.add_theme_font_override("font", UiKit.font("Commissioner_700Bold"))
		badge.add_theme_font_size_override("font_size", int(16 * _u))
		badge.add_theme_color_override("font_color", Color.WHITE)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var bb := UiKit.box(Color("c8372b"), 12, Color("3a1a10"))
		bb.set_border_width_all(2)
		badge.add_theme_stylebox_override("normal", bb)
		badge.size = Vector2(26, 26) * _u
		badge.position = Vector2(bs - 18.0 * _u, -8.0 * _u)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mail.add_child(badge)


func _logo(r: Rect2) -> void:
	var logo := TextureRect.new()
	logo.name = "Logo"
	logo.texture = UiKit.art("logo")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(logo, r)
	add_child(logo)


## [id, title, icon, sub line, gold, callback]; Davam et only with a saved game
func _plank_specs() -> Array:
	var out := [
		["NewGame", "Yeni oyun", "lp_i_swords", "", false, func(): _setup("ai")],
		["Online", "Onlayn oyun", "lp_i_helmet", "online", false, _online],
	]
	var saved = App.load_save()
	if saved != null:
		# the game left halfway comes first: it is what most players came back for
		out.push_front(["Continue", "Davam et", "lp_i_map", I18n.t("Tur {n}", {"n": int(saved.state.round)}), true, App.continue_game])
	return out


## [id, title, icon, callback]
func _tile_specs() -> Array:
	return [
		["Store", "Mağaza", "lp_i_chest", func(): StoreScreen.return_to_scene = "home"; StoreScreen.tab = "chests"; App.go("store")],
		["Collection", "Kolleksiya", "lp_i_collection", func(): CollectionScreen.return_to_scene = "home"; App.go("collection")],
		["Leaderboard", "Liderlik", "lp_i_trophy", func(): LeaderboardScreen.return_to_scene = "home"; App.go("leaderboard")],
		["Academy", "Akademiya", "lp_i_book", func(): App.go("academy")],
	]


## A wooden plank (phone): the icon at the left, the title and a line under it
func _plank(spec: Array, r: Rect2) -> void:
	var b := _bare_button(r, spec[5])
	b.name = spec[0]
	b.tooltip_text = I18n.t(spec[1])
	var kind := "lp_plank_gold" if spec[4] else "lp_plank"
	var under := Control.new()
	under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	under.set_anchors_preset(Control.PRESET_FULL_RECT)
	under.draw.connect(func(): Yurt.draw_plate(under, kind, Rect2(Vector2.ZERO, r.size)))
	b.add_child(under)
	var ic := TextureRect.new()
	ic.texture = UiKit.art(spec[2])
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.position = Vector2(62.0, 22.0) * _u
	ic.size = Vector2(80.0, r.size.y / _u - 44.0) * _u
	b.add_child(ic)
	var tx := 150.0 * _u
	var title := outlined(I18n.upper(I18n.t(spec[1])), 36.0 * _u, CREAM, r.size.x - tx - 60.0 * _u)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var has_sub: bool = spec[3] != ""
	title.position = Vector2(tx, r.size.y * (0.38 if has_sub else 0.5) - title.size.y / 2.0)
	b.add_child(title)
	if has_sub:
		_sub_line(b, spec[3], Vector2(tx, r.size.y * 0.7), 21.0 * _u, r.size.x - tx - 60.0 * _u, false)


## A big square tile (PC): the icon on top, the title and a line under it
func _big_tile(spec: Array, r: Rect2) -> void:
	var b := _bare_button(r, spec[5])
	b.name = spec[0]
	b.tooltip_text = I18n.t(spec[1])
	var frame := _nine("lp_tile", 17, Rect2(Vector2.ZERO, r.size), b)
	if spec[4]:
		frame.self_modulate = Color(1.35, 1.12, 0.72)
	var ic := TextureRect.new()
	ic.texture = UiKit.art(spec[2])
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.position = Vector2(r.size.x * 0.25, r.size.y * 0.1)
	ic.size = Vector2(r.size.x * 0.5, r.size.y * 0.46)
	b.add_child(ic)
	var title := outlined(I18n.upper(I18n.t(spec[1])), 26.0 * _u, CREAM, r.size.x - 24.0 * _u)
	title.position = Vector2(12.0 * _u, r.size.y * 0.64 - title.size.y / 2.0)
	b.add_child(title)
	if spec[3] != "":
		_sub_line(b, spec[3], Vector2(r.size.x / 2.0, r.size.y * 0.8), 17.0 * _u, r.size.x - 24.0 * _u, true)


## The line under a plank's title: "Tur 44", or the online count with a green dot
func _sub_line(host: Control, what: String, at: Vector2, size_px: float, width: float, centred: bool) -> void:
	var l := outlined("", size_px, SOFT, width)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if centred else HORIZONTAL_ALIGNMENT_LEFT
	l.add_theme_constant_override("outline_size", maxi(2, roundi(size_px * 0.16)))
	if what == "online":
		_online_label = l
		var dot := Control.new()
		dot.name = "OnlineDot"
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.size = Vector2(size_px, size_px) * 0.62
		dot.draw.connect(func(): dot.draw_circle(dot.size / 2.0, dot.size.x / 2.0, GREEN))
		_online_dot = dot
		host.add_child(dot)
		l.name = "OnlineCount"
	else:
		l.text = what
	l.position = Vector2(at.x - (width / 2.0 if centred else 0.0), at.y - l.size.y / 2.0)
	host.add_child(l)
	if what == "online":
		_show_online()


## A small square tile with its icon and its name under it
func _tile(spec: Array, r: Rect2, size_px: float, label_inside := false) -> void:
	var b := _bare_button(r, spec[3])
	b.name = spec[0]
	b.tooltip_text = I18n.t(spec[1])
	_nine("lp_tile", 17, Rect2(Vector2.ZERO, r.size), b)
	var ic := TextureRect.new()
	ic.texture = UiKit.art(spec[2])
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if label_inside:
		ic.position = Vector2(r.size.x * 0.22, r.size.y * 0.1)
		ic.size = Vector2(r.size.x * 0.56, r.size.y * 0.5)
	else:
		ic.position = r.size * 0.14
		ic.size = r.size * 0.72
	b.add_child(ic)
	var l := outlined(I18n.upper(I18n.t(spec[1])), size_px, CREAM, r.size.x + (0.0 if label_inside else 30.0 * _u) - (16.0 * _u if label_inside else 0.0))
	if label_inside:
		l.position = Vector2(8.0 * _u, r.size.y * 0.76 - l.size.y / 2.0)
	else:
		l.position = Vector2(-15.0 * _u, r.size.y + 8.0 * _u)
	b.add_child(l)


## The daily chain: the account's 7-day login calendar (the server's rewards); a tap opens the free tab
func _daily_chain(r: Rect2, wide: bool) -> void:
	var b := _bare_button(r, func(): StreakScreen.return_to_scene = "home"; App.go("streak"))
	b.name = "DailyChain"
	b.tooltip_text = I18n.t("Gündəlik zəncir")
	_nine("yt_panel_s", 43, Rect2(Vector2.ZERO, r.size), b)
	# the server sends the chain as "streak" (count, claimedToday, next, gift); this read an old "daily"
	# field that no longer comes, so the home screen always said day 0/7 and +10 while the store said day 4
	var st_raw = Store.wallet.get("streak") if Net.logged_in() else null
	var st: Dictionary = st_raw if st_raw is Dictionary else {}
	var rewards: Array = Store.data.get("qut", {}).get("daily", [10, 15, 20, 25, 35, 50, 100])
	var n := 7
	var count := int(st.get("count", 0))
	var next := int(st.get("next", 1))
	var claimed := bool(st.get("claimedToday", false))
	# how far the chain stands: the days taken in this round of 7 (a broken chain starts again at 1)
	var done := 0
	if claimed:
		done = posmod(count - 1, 7) + 1 if count > 0 else 0
	elif next > 1:
		done = posmod(count, 7)
	var today := clampi(done if claimed else done + 1, 1, n)
	var title_w := (r.size.x - 40.0 * _u) if wide else 230.0 * _u
	var title := outlined(I18n.upper(I18n.t("Gündəlik zəncir")), (20.0 if wide else 27.0) * _u, LABEL_GOLD, title_w, 1 if wide else 2)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if wide else HORIZONTAL_ALIGNMENT_LEFT
	title.position = Vector2(20.0 * _u, 16.0 * _u) if wide else Vector2(34.0 * _u, r.size.y * 0.42 - title.size.y / 2.0)
	b.add_child(title)
	var sub := outlined(I18n.t("{n}/{all} gün", {"n": done, "all": n}), (16.0 if wide else 19.0) * _u, SOFT, title_w)
	sub.horizontal_alignment = title.horizontal_alignment
	sub.position = Vector2(title.position.x, title.position.y + title.size.y + 4.0 * _u)
	b.add_child(sub)
	# the days: taken (gold), today (bright), still to come (dark); the last one a chest
	var cell := Vector2(44, 48) * _u if not wide else Vector2(30, 34) * _u
	var gap := 12.0 * _u if not wide else 8.0 * _u
	var per_row := 5 if not wide else n
	var x0 := r.size.x - 34.0 * _u - (cell.x * per_row + gap * (per_row - 1)) if not wide else (r.size.x - (cell.x * n + gap * (n - 1))) / 2.0
	var y0 := 24.0 * _u if not wide else sub.position.y + sub.size.y + 6.0 * _u
	for i in n:
		var row := i / per_row
		var col := i % per_row
		var p := Vector2(x0 + (cell.x + gap) * col, y0 + (cell.y + 10.0 * _u) * row)
		var day := i + 1
		var pic := "lp_sq" if day <= done else "lp_sq_dark"
		var sq := _nine(pic, 9, Rect2(p, cell), b)
		if day == today and not claimed:
			sq.self_modulate = Color(1.45, 1.18, 0.7)
		elif day > done:
			sq.self_modulate = Color(0.85, 0.82, 0.8)
		if day == n:
			var ch := TextureRect.new()
			ch.texture = UiKit.art("lp_i_chest")
			ch.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ch.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ch.position = p + cell * 0.1
			ch.size = cell * 0.8
			b.add_child(ch)
		else:
			var dl := outlined(str(day), cell.y * 0.5, CREAM if day <= done or day == today else SOFT, cell.x)
			dl.position = p + (cell - dl.size) / 2.0
			b.add_child(dl)
	var gift: Dictionary = st.get("gift", {}) if st.get("gift") is Dictionary else {}
	var reward := int(gift.get("qut", rewards[clampi(today - 1, 0, rewards.size() - 1)]))
	var line := I18n.t("Bu günün mükafatı: +{n} QUT", {"n": reward}) if not claimed else I18n.t("Bu günün mükafatı alındı")
	if not claimed and gift.has("chest"):
		line = I18n.t("Bu günün mükafatı: {g} · {n}-ci gün", {"g": I18n.t(StoreScreen.CHEST_NAMES.get(String(gift.chest), String(gift.chest))), "n": next})
	if not Net.logged_in():
		line = I18n.t("Mükafat üçün hesaba daxil ol")
	var rl := outlined(line, (15.0 if wide else 17.0) * _u, CREAM, (r.size.x - 30.0 * _u) if wide else (cell.x * 3 + gap * 2 + 10.0 * _u), 1 if wide else 2)
	if wide:
		rl.position = Vector2(15.0 * _u, r.size.y - 14.0 * _u - rl.size.y)
	else:
		rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		rl.position = Vector2(x0 + (cell.x + gap) * 2 + 4.0 * _u, y0 + cell.y + 10.0 * _u + cell.y / 2.0 - rl.size.y / 2.0)
	b.add_child(rl)


## The small square buttons at the bottom left, each with its name under it: sound, music, a coupon code,
## complaints, achievements, the guide (a PC: fullscreen, quit)
func _small_buttons(at: Vector2, d: float) -> void:
	var specs: Array = [
		["speaker", "Səs", "Effektlər", func(): Sfx.set_option("sfx", not Sfx.get("sfx")); _build(), not Sfx.get("sfx"), "Sound"],
		["note", "Musiqi", "Musiqi", func(): Sfx.set_option("music", not Sfx.get("music")); _build(), not Sfx.get("music"), "Music"],
		["i_coupon", "Kupon", "Kupon kodu", func(): UiKit.open_coupon(self), false, "Coupon"],
		["i_complaint", "Şikayət", "Şikayət yaz", UiKit.open_complaints, false, "Complaints"],
		["i_award", "Nailiyyət", "Nailiyyətlər", func(): AchievementsScreen.return_to_scene = "home"; App.go("achievements"), false, "Achievements"],
		["i_info", "Bələdçi", "Oyun bələdçisi", func(): AcademyScreen.open_guide = true; App.go("academy"), false, "Guide"],
	]
	if Layout.is_pc():
		var fs := Layout.is_fullscreen()
		specs.append(["windowed" if fs else "fullscreen", "Pəncərə" if fs else "Tam ekran", "Pəncərə rejimi (Esc)" if fs else "Tam ekran (F11)", Layout.toggle_fullscreen, false, "Fullscreen"])
		specs.append(["m_exit", "Oyundan çıx", "Oyundan çıx", Layout.quit_game, false, "Quit"])
	var step := d + 12.0 * _u
	for i in specs.size():
		var sp: Array = specs[i]
		var b := _picture_button("hm_round", Rect2(at.x + step * i, at.y, d, d), sp[3])
		b.tooltip_text = I18n.t(sp[2])
		b.name = sp[5]
		_icon_in(b, UiKit.art(sp[0]), 0.6)
		if sp[4]:
			b.get_child(b.get_child_count() - 1).modulate = Color(0.62, 0.6, 0.58)
		var cap := outlined(I18n.t(sp[1]), 14.0 * _u, CREAM, step - 2.0 * _u)
		cap.name = "Caption"
		cap.position = Vector2((d - cap.size.x) / 2.0, d + 2.0 * _u)
		b.add_child(cap)
		if sp[4]:
			b.self_modulate = Color(0.62, 0.6, 0.58)
			var slash := Control.new()
			slash.set_anchors_preset(Control.PRESET_FULL_RECT)
			slash.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slash.draw.connect(func(): slash.draw_line(slash.size * 0.26, slash.size * 0.74, UiKit.DANGER, maxf(2.0, 3.0 * _u), true))
			b.add_child(slash)


## One line at the bottom: the game's name and the build
func _note(cy: float) -> void:
	var line := "Tengri: War of Khans"
	var boot := get_node_or_null("/root/Boot")
	if boot != null and int(boot.build) > 0:
		line = "v1.0.%d · %s" % [int(boot.build), line]
	var note := outlined(line, 15.0 * _u, Color(CREAM, 0.8), 600.0 * _u)
	note.add_theme_constant_override("outline_size", maxi(2, roundi(3.0 * _u)))
	note.position = Vector2(size.x / 2.0 - note.size.x / 2.0 if size.x > 0.0 else _sx + _sw / 2.0 - note.size.x / 2.0, cy - note.size.y / 2.0)
	add_child(note)


# ---------- online ----------


func _online() -> void:
	App.go("online" if Net.logged_in() else "account")


## the online count from the server; an older server without it leaves the line empty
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
	if not is_instance_valid(_online_label):
		return
	var known := online_players >= 0
	_online_label.visible = known
	# "1 player" (the player himself) reads as an empty game: under FEW the line invites a friend instead
	const FEW := 5
	_online_dot.visible = known and online_players >= FEW
	if known and online_players < FEW:
		_online_label.text = I18n.t("Dostunla oyna")
	elif known:
		var fs := _online_label.get_theme_font_size("font_size")
		_online_label.text = I18n.t("{n} oyunçu", {"n": online_players})
		var tw: float = _online_label.get_theme_font("font").get_string_size(_online_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var left := _online_label.position.x
		if _online_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
			left = _online_label.position.x + _online_label.size.x / 2.0 - (tw + fs) / 2.0
			_online_label.position.x += fs * 0.5
		else:
			_online_label.position.x = left + fs * 0.9
		_online_dot.position = Vector2(left, _online_label.position.y + _online_label.size.y / 2.0 - _online_dot.size.y / 2.0)


# ---------- helpers ----------


func _p(x: float, y: float) -> Vector2:
	return Vector2(_sx + x * _u, y * _u)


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


## A 9-patch picture (its corners `m` px of the picture, drawn at the unit's scale)
func _nine(pic: String, m: int, r: Rect2, host: Control = null) -> NinePatchRect:
	var n := NinePatchRect.new()
	n.texture = UiKit.art(pic)
	for side in ["left", "right", "top", "bottom"]:
		n.set("patch_margin_" + side, m)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var k := clampf(_u * 1.1, 0.4, 3.0)
	n.position = r.position
	n.size = r.size / k
	n.scale = Vector2(k, k)
	(host if host != null else self).add_child(n)
	return n


## A picture that is a button: a little brighter under the mouse, darker while pressed
func _picture_button(pic: String, r: Rect2, cb: Callable) -> TextureButton:
	var b := TextureButton.new()
	b.texture_normal = UiKit.art(pic)
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_place(b, r)
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	_press_look(b, b)
	add_child(b)
	return b


## A tap area over the parts drawn in it
func _bare_button(r: Rect2, cb: Callable) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	_place(b, r)
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	_press_look(b, b)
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



static func _press_look(b: BaseButton, shown: CanvasItem) -> void:
	b.mouse_entered.connect(func(): shown.modulate = Color(1.12, 1.1, 1.05))
	b.mouse_exited.connect(func(): shown.modulate = Color.WHITE)
	b.button_down.connect(func(): shown.modulate = Color(0.82, 0.8, 0.78))
	b.button_up.connect(func(): shown.modulate = Color.WHITE)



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
