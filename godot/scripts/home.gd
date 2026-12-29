class_name Home
extends Control
## The home screen: the sky of Tengri with the logo, the mountains and the camp; on the ground the main button
## (the game left halfway, or a new one), the two others and the daily chain on a red carpet; the four sections
## in the bar at the bottom. The gear opens the settings (settings_sheet.gd: sound, music, the coupon, the
## achievements, the guide, complaints). A PC window (16:10 to 2:1) has the buttons beside the logo.
## The colours, fonts and shapes are in ui/tg.gd; sizes are in units, a phone is 390 units wide.

const PHONE_W := 390.0
## on a lower screen (a tablet) the column gets narrower than the screen
const PHONE_MIN_H := 690.0
const WIDE_H := 560.0
const OUTLINE := Color("1b1006")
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
var _online_title: Label
var _online_mid := 0.0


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
	dark.color = Tg.NIGHT
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark)
	if _wide:
		_u = vs.y / WIDE_H
		_sx = 0.0
		_sw = vs.x
		_build_wide(vs)
	else:
		# a column 390 units wide: the whole width of a phone, the middle of a tablet or a square window
		_u = minf(vs.x / PHONE_W, vs.y / PHONE_MIN_H)
		_sw = PHONE_W * _u
		_sx = (vs.x - _sw) / 2.0
		_build_tall(vs)
	_ask_online()


# ---------- the layout ----------


## A phone (and a tablet: the same column in the middle): the player and the round of icons on top, the logo in
## the sky, then from the ground down the main button, the two others, the daily chain and the four sections.
## The scene stands on the main button, so the yurts keep their place on every height of screen.
func _build_tall(vs: Vector2) -> void:
	var h := vs.y / _u
	var saved := App.load_save() != null
	var gold_y := h - 392.0
	_scene("tg_scene", vs, _sx + _sw / 2.0, gold_y * _u, 451.0, 390.0)
	var pill := _top_right(_sx + _sw - 9.0 * _u, 17.0 * _u, true)
	_player_card(Vector2(_sx + 14.0 * _u, 14.0 * _u), minf(168.0, (pill - _sx) / _u - 81.0))
	var room := gold_y - 64.0
	var lh := minf(268.0, room * 0.69)
	_logo(Rect2(_sx + _sw / 2.0 - lh * 0.4757 * _u, (64.0 + room * 0.022) * _u, lh * 0.9514 * _u, lh * _u))
	_buttons(Vector2(_sx + 16.0 * _u, gold_y * _u), saved)
	_daily_chain(Rect2(_sx + 16.0 * _u, (h - 210.0) * _u, 358.0 * _u, 114.0 * _u))
	_sections(vs, _sx + 8.0 * _u, 374.0 * _u)


## A PC window and a phone on its side: the logo in the sky at the left, the buttons and the chain at the right
func _build_wide(vs: Vector2) -> void:
	var w := vs.x / _u
	var saved := App.load_save() != null
	_scene("tg_scene_pc", vs, vs.x * 0.3, 404.0 * _u, 380.0, 985.0)
	_top_right(vs.x - 12.0 * _u, 14.0 * _u, false)
	_player_card(Vector2(18.0, 14.0) * _u, 240.0)
	_logo(Rect2((w * 0.3 - 128.0) * _u, 62.0 * _u, 256.0 * _u, 269.0 * _u))
	var x := minf(w * 0.72 - 179.0, w - 400.0)
	_buttons(Vector2(x, 104.0) * _u, saved)
	_daily_chain(Rect2(Vector2(x, 286.0) * _u, Vector2(358.0, 114.0) * _u))
	_sections(vs, vs.x / 2.0 - 280.0 * _u, 560.0 * _u)


# ---------- the parts ----------


## The sky, the mountains and the camp: `ground` (the picture's units, the picture is `pw` wide) stands at `gy`
func _scene(pic: String, vs: Vector2, cx: float, gy: float, ground: float, pw: float) -> void:
	var tex := UiKit.art(pic)
	if tex == null:
		return
	var k := maxf(vs.x / pw, gy / ground)
	var sz := Vector2(pw, pw * tex.get_height() / tex.get_width()) * k
	var x := clampf(cx - sz.x / 2.0, vs.x - sz.x, 0.0)
	var bg := _picture(pic, Rect2(Vector2(x, gy - ground * k), sz))
	bg.name = "Backdrop"


## The face of the player's best ruler in a gold ring, the name and the level (from the account)
func _player_card(at: Vector2, name_w: float) -> void:
	var card := Tg.tap(self, Rect2(at, Vector2(63.0 + name_w, 52.0) * _u), func():
		Profile.return_to_scene = "home"
		App.go("profile" if Net.logged_in() else "account"))
	card.name = "PlayerCard"
	card.tooltip_text = I18n.t("Profil")
	Tg.canvas(card, Rect2(Vector2.ZERO, Vector2(52, 52) * _u), func(c: Control):
		c.draw_circle(c.size / 2.0, c.size.x / 2.0, Tg.RIM, true, -1.0, true))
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
	face.position = Vector2(1.5, 1.5) * _u
	face.size = Vector2(49, 49) * _u
	card.add_child(face)
	var who := Net.user_name if Net.logged_in() and Net.user_name != "" else I18n.t("Daxil ol")
	var lvl := int(Store.wallet.get("level", 0)) if Net.logged_in() else 0
	var nl := Tg.label(who, 18.0 * _u, Color.WHITE, name_w * _u, Tg.HEAVY)
	nl.name = "PlayerName"
	nl.position = Vector2(63.0 * _u, (15.5 if lvl > 0 else 26.0) * _u - nl.size.y / 2.0)
	card.add_child(nl)
	if lvl > 0:
		var ll := Tg.label(I18n.t("Səviyyə {n}", {"n": lvl}), 15.0 * _u, Tg.LIGHT_GOLD, name_w * _u)
		ll.name = "PlayerLevel"
		ll.position = Vector2(63.0 * _u, 35.5 * _u - ll.size.y / 2.0)
		card.add_child(ll)


## The Qut pill, the gear (settings), the friends and the letter: under each other on a phone, in a row on a PC.
## Gives the pill's left edge
func _top_right(right: float, top: float, column: bool) -> float:
	var bs := 46.0 * _u
	var specs := [
		["Settings", "tg_i_gear", "Ayarlar", func(): SettingsSheet.open(self, _u)],
		["Friends", "tg_i_people", "Dostlar", func():
			if Net.logged_in():
				Friends.invite_game = ""
				App.go("friends")
			else:
				App.go("account")],
		["Mail", "tg_i_mail", "Mesajlar", func(): App.go("mail" if Net.logged_in() else "account")],
	]
	for i in specs.size():
		var at := Vector2(right - bs, top + (0.0 if i == 0 else (4.0 + 48.0 * i) * _u)) if column else Vector2(right - bs * (i + 1), top)
		var b := Tg.tap(self, Rect2(at, Vector2(bs, bs)), specs[i][3])
		b.name = specs[i][0]
		b.tooltip_text = I18n.t(specs[i][2])
		Tg.icon(b, specs[i][1], Rect2(Vector2(9.0, 9.0) * _u, Vector2(28.0, 28.0) * _u))
		if specs[i][0] == "Mail" and mail_unread > 0:
			var badge := Tg.canvas(b, Rect2(Vector2(27.0, 2.0) * _u, Vector2(18.0, 18.0) * _u), func(c: Control):
				c.draw_circle(c.size / 2.0, c.size.x / 2.0, Color("c8372b"), true, -1.0, true))
			badge.name = "MailBadge"
			var n := Tg.label(str(mini(mail_unread, 99)), 13.0 * _u, Color.WHITE, 18.0 * _u, Tg.HEAVY, HORIZONTAL_ALIGNMENT_CENTER)
			n.position.y = (badge.size.y - n.size.y) / 2.0
			badge.add_child(n)
	return _qut_pill(right - (48.0 * _u if column else bs * 3.0 + 6.0 * _u), top + 23.0 * _u)


## The Qut of the account in a dark pill with a gold plus; a tap opens the store. Gives its left edge
func _qut_pill(right: float, cy: float) -> float:
	var qut := int(Store.wallet.get("qut", 0))
	var text := "…" if Store.wallet.is_empty() else Yurt.short_num(qut)
	if not Net.logged_in():
		text = I18n.t("Daxil ol")
	var l := Tg.label(text, 18.0 * _u, Tg.TEXT, 96.0 * _u, Tg.HEAVY)
	l.name = "Balance"
	var tw := Tg.text_width(l)
	var w := tw + 45.0 * _u
	var b := Tg.tap(self, Rect2(right - w, cy - 22.0 * _u, w, 44.0 * _u), func():
		StoreScreen.return_to_scene = "home"
		App.go("store"))
	b.name = "QutPill"
	b.tooltip_text = I18n.t("Mağaza")
	Tg.canvas(b, Rect2(0, 4.0 * _u, w, 36.0 * _u), func(c: Control):
		var sb := UiKit.box(Color("14323a"), roundi(18 * _u), Color("c99a4a"))
		sb.set_border_width_all(maxi(1, roundi(1.5 * _u)))
		c.draw_style_box(sb, Rect2(Vector2.ZERO, c.size))
		var p := Vector2(c.size.x - 18.0 * _u, c.size.y / 2.0)
		c.draw_circle(p, 11.0 * _u, Tg.GOLD, true, -1.0, true)
		c.draw_rect(Rect2(p - Vector2(5.5, 1.6) * _u, Vector2(11.0, 3.2) * _u), Tg.INK)
		c.draw_rect(Rect2(p - Vector2(1.6, 5.5) * _u, Vector2(3.2, 11.0) * _u), Tg.INK))
	l.position = Vector2(11.0 * _u, 22.0 * _u - l.size.y / 2.0)
	b.add_child(l)
	return right - w


func _logo(r: Rect2) -> void:
	var logo := TextureRect.new()
	logo.name = "Logo"
	logo.texture = UiKit.art("logo")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(logo, r)
	add_child(logo)


## The main button in gold (the game left halfway, or a new one) and the others in turquoise under it
func _buttons(at: Vector2, saved: bool) -> void:
	if saved:
		var st = App.load_save()
		var b := Tg.metal(self, Rect2(at, Vector2(358.0, 92.0) * _u), true, _u, App.continue_game)
		b.name = "Continue"
		b.tooltip_text = I18n.t("Davam et")
		_gold_words(b, I18n.t("Davam et"), I18n.t("Tur {n}", {"n": int(st.state.round)}), "")
		_half(Rect2(at + Vector2(0.0, 101.0) * _u, Vector2(173.0, 68.0) * _u), "NewGame", "Yeni oyun", "tg_i_swords", func(): _setup("ai"), false)
		_half(Rect2(at + Vector2(185.0, 101.0) * _u, Vector2(173.0, 68.0) * _u), "Online", "Onlayn", "tg_i_flag", _online, true)
	else:
		var b := Tg.metal(self, Rect2(at, Vector2(358.0, 92.0) * _u), true, _u, func(): _setup("ai"))
		b.name = "NewGame"
		b.tooltip_text = I18n.t("Yeni oyun")
		_gold_words(b, I18n.t("Yeni oyun"), "", "")
		_half(Rect2(at + Vector2(0.0, 101.0) * _u, Vector2(358.0, 68.0) * _u), "Online", "Onlayn", "tg_i_flag", _online, true)


## The arrow head, the title with a line under it and the two small diamonds of the gold button
func _gold_words(b: Button, title: String, sub: String, _pic: String) -> void:
	Tg.canvas(b, Rect2(Vector2.ZERO, b.size), func(c: Control):
		var o := Vector2(45.0, 23.0) * _u
		Tg.poly(c, PackedVector2Array([o + Vector2(1, 1) * _u, o + Vector2(33, 20) * _u, o + Vector2(9, 20) * _u]), Color("5a300f"))
		Tg.poly(c, PackedVector2Array([o + Vector2(1, 39) * _u, o + Vector2(9, 20) * _u, o + Vector2(33, 20) * _u]), Tg.INK)
		var m := Color("a86c24")
		Tg.poly(c, PackedVector2Array([Vector2(297, 43) * _u, Vector2(302, 36.5) * _u, Vector2(307, 43) * _u, Vector2(302, 49.5) * _u]), m)
		c.draw_polyline(PackedVector2Array([Vector2(313, 43) * _u, Vector2(321, 34) * _u, Vector2(329, 43) * _u, Vector2(321, 52) * _u, Vector2(313, 43) * _u]), m, 2.2 * _u, true))
	var t := Tg.label(title, 33.0 * _u, Tg.INK, 192.0 * _u, Tg.TITLE_BOLD)
	t.position = Vector2(98.0 * _u, (33.0 if sub != "" else 42.0) * _u - t.size.y / 2.0)
	b.add_child(t)
	if sub != "":
		var s := Tg.label(sub, 17.0 * _u, Tg.INK, 192.0 * _u, Tg.HEAVY)
		s.position = Vector2(98.0 * _u, 60.5 * _u - s.size.y / 2.0)
		b.add_child(s)


## A turquoise button: the icon and the title beside each other in the middle; the online one has its line below
func _half(r: Rect2, id: String, title: String, pic: String, cb: Callable, online: bool) -> void:
	var b := Tg.metal(self, r, false, _u, cb)
	b.name = id
	b.tooltip_text = I18n.t("Onlayn oyun" if online else title)
	var ic := 32.0 * _u
	var gap := 10.0 * _u
	var t := Tg.label(I18n.t(title), 21.0 * _u, Tg.TEXT, r.size.x - 74.0 * _u, Tg.TITLE)
	var tw := Tg.text_width(t)
	var block := maxf(tw, 72.0 * _u) if online else tw
	var x := (r.size.x - ic - gap - block) / 2.0
	var cy := 31.0 * _u
	Tg.icon(b, pic, Rect2(x, cy - ic / 2.0, ic, ic))
	t.position = Vector2(x + ic + gap, cy - t.size.y / 2.0)
	b.add_child(t)
	if not online:
		return
	_online_title = t
	_online_mid = cy
	var l := Tg.label("", 15.0 * _u, Tg.ONLINE, r.size.x - x - ic - gap - 18.0 * _u)
	l.name = "OnlineCount"
	l.position = Vector2(t.position.x, cy + 12.0 * _u - l.size.y / 2.0)
	_online_label = l
	_online_dot = Tg.canvas(b, Rect2(t.position.x, cy + 8.0 * _u, 8.0 * _u, 8.0 * _u), func(c: Control):
		c.draw_circle(c.size / 2.0, c.size.x / 2.0, Color("8fe05a"), true, -1.0, true))
	_online_dot.name = "OnlineDot"
	b.add_child(l)
	_show_online()


## [id, title, icon, callback]
func _tile_specs() -> Array:
	return [
		["Store", "Mağaza", "tg_i_chest", func(): StoreScreen.return_to_scene = "home"; StoreScreen.tab = "chests"; App.go("store")],
		["Collection", "Kolleksiya", "tg_i_helmet", func(): CollectionScreen.return_to_scene = "home"; App.go("collection")],
		["Leaderboard", "Liderlik", "tg_i_trophy", func(): LeaderboardScreen.return_to_scene = "home"; App.go("leaderboard")],
		["Academy", "Akademiya", "tg_i_book", func(): App.go("academy")],
	]


## The dark bar at the bottom with the four sections
func _sections(vs: Vector2, x: float, w: float) -> void:
	var top := vs.y - 84.0 * _u
	Tg.canvas(self, Rect2(0, top, vs.x, 84.0 * _u), func(c: Control):
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Tg.MENU)
		Tg.gold_line(c, c.size.x, 0.0, _u, x + w / 2.0))
	var specs := _tile_specs()
	var cw := w / specs.size()
	for i in specs.size():
		var b := Tg.tap(self, Rect2(x + cw * i, top + 4.0 * _u, cw, 74.0 * _u), specs[i][3])
		b.name = specs[i][0]
		b.tooltip_text = I18n.t(specs[i][1])
		Tg.icon(b, specs[i][2], Rect2((cw - 34.0 * _u) / 2.0, 6.0 * _u, 34.0 * _u, 34.0 * _u))
		var l := Tg.label(I18n.t(specs[i][1]), 16.0 * _u, Tg.TEXT, cw - 4.0 * _u, Tg.BOLD, HORIZONTAL_ALIGNMENT_CENTER)
		l.position = Vector2(2.0 * _u, 53.0 * _u - l.size.y / 2.0)
		b.add_child(l)


## The daily chain on the red carpet: the account's 7-day login calendar (the server's rewards)
func _daily_chain(r: Rect2) -> void:
	var b := Tg.tap(self, r, func(): StreakScreen.return_to_scene = "home"; App.go("streak"))
	b.name = "DailyChain"
	b.tooltip_text = I18n.t("Gündəlik zəncir")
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
	var kind_of := func(day: int) -> String:
		if day == today and not claimed:
			return "today"
		if day <= done:
			return "taken"
		return "chest" if day == n else "later"
	var at := func(day: int) -> Vector2: return Vector2([46.5, 95.5, 138.1, 180.7, 223.3, 265.9, 311.5][day - 1], 77.0) * _u
	Tg.canvas(b, Rect2(Vector2.ZERO, r.size), func(c: Control):
		Tg.carpet(c, Rect2(Vector2.ZERO, c.size), _u)
		c.draw_line(at.call(1), at.call(n), Color("d9a24a"), 2.0 * _u)
		for day in range(1, n + 1):
			if day != today:
				Tg.day_stone(c, at.call(day), kind_of.call(day), _u)
		Tg.day_stone(c, at.call(today), kind_of.call(today), _u))
	for day in range(1, n + 1):
		var c: Vector2 = at.call(day)
		if day == n:
			Tg.icon(b, "tg_i_chest", Rect2(c - Vector2(12.5, 12.5) * _u, Vector2(25, 25) * _u))
			continue
		var gold: bool = kind_of.call(day) != "later"
		var dl := Tg.label(str(day), 18.0 * _u, Tg.INK if gold else Tg.TEXT, 30.0 * _u, Tg.HEAVY, HORIZONTAL_ALIGNMENT_CENTER)
		dl.position = c - dl.size / 2.0
		b.add_child(dl)
	var gift: Dictionary = st.get("gift", {}) if st.get("gift") is Dictionary else {}
	var reward := int(gift.get("qut", rewards[clampi(today - 1, 0, rewards.size() - 1)]))
	var line := I18n.t("Bu gün") + " +%d Qut" % reward if not claimed else I18n.t("Bu günün mükafatı alındı")
	if not claimed and gift.has("chest"):
		line = I18n.t("Bu gün") + ": " + I18n.t(StoreScreen.CHEST_NAMES.get(String(gift.chest), String(gift.chest)))
	if not Net.logged_in():
		line = I18n.t("Mükafat üçün hesaba daxil ol")
	var rl := Tg.label(line, 17.0 * _u, Tg.LIGHT_GOLD, 165.0 * _u, Tg.HEAVY, HORIZONTAL_ALIGNMENT_RIGHT)
	rl.position = Vector2(166.0 * _u, 27.0 * _u - rl.size.y / 2.0)
	b.add_child(rl)
	var title := Tg.label(I18n.t("Gündəlik zəncir"), 19.0 * _u, Tg.TEXT, 296.0 * _u - minf(Tg.text_width(rl), 165.0 * _u), Tg.TITLE)
	title.position = Vector2(27.0 * _u, 26.0 * _u - title.size.y / 2.0)
	b.add_child(title)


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
	# with a line under it the title moves up; the dot stands before the words
	_online_title.position.y = _online_mid - (10.0 * _u if known else 0.0) - _online_title.size.y / 2.0
	_online_label.position.x = _online_title.position.x + (13.0 * _u if _online_dot.visible else 0.0)
	_fit(_online_label, 15.0 * _u, 88.0 * _u)


## The largest size up to `px` at which the words fit `width`
func _fit(l: Label, px: float, width: float) -> void:
	var fs := roundi(px)
	var f := l.get_theme_font("font")
	while fs > 8 and f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
		fs -= 1
	l.add_theme_font_size_override("font_size", fs)


# ---------- helpers ----------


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
