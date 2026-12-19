extends Control
## The online screen, drawn like the mock-up: the same yurt and steppe camp as the home screen.
## Top: "‹" back, the title, the friends pill (invitations + friend requests) and who is logged in.
## Then a big card "Sürətli oyun" (join an open game at once, or create an open game when there is
## none), "Otaq yarat" (the setup screen) and "Otağa qoşul" (a 6-digit room code), the open games
## (public games waiting for players) and my games (waiting room → lobby, playing → the map).
## Below: the sound switches and the home button on the braided band, one line.
##
## The pictures (art/ui/on_*.webp, with hm_bg, hm_pill, hm_band, hm_round from the home screen)
## are cut from the mock-up and laid out in its own pixels (756×1344). The top row keeps to the top
## edge and the band to the bottom edge; the cards and the lists scroll between them. A wide PC
## window shows the same tall screen in the middle, over a dim, blurred copy of the backdrop.

const REF := Vector2(756.0, 1344.0)
const CREAM := Color("f6ead0")
const LABEL_GOLD := Color("f7d78b")
const SOFT := Color("cfc3a6")
const GREEN := Color("c9f5c4")
## the scrolling part starts at this line of the mock-up
const TOP_Y := 186.0
const ROW_STEP := 105.0

var games: Array = []
var open_games: Array = [] ## public games waiting for players (the open lobby)
var alerts := 0 ## game invitations + friend requests waiting
var error := ""
var loading := true
var code := ""
var _code_edit: LineEdit
var _poll := 0.0
var _built_for := Vector2.ZERO
var _sx := 0.0
var _sw := 0.0
var _u := 1.0
var _content: Control
static var game_filter := "all"


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_meta("keep_scroll", true)
	# a PC window: the whole width, the screen keeps its own tall column (Layout)
	set_meta("full_width", true)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if not Net.logged_in():
		App.go.call_deferred("account")
		return
	Net.game_changed.connect(func(_id): refresh())
	Net.friends_changed.connect(refresh)
	_build()
	resized.connect(func():
		if absf(size.x - _built_for.x) > 1.0 or absf(size.y - _built_for.y) > 1.0:
			_build())
	Layout.fullscreen_changed.connect(func():
		if is_inside_tree():
			_build())
	refresh()


func _process(delta: float) -> void:
	_poll -= delta
	if _poll <= 0.0:
		_poll = 20.0
		if not loading and not _typing():
			refresh()


func _typing() -> bool:
	return _code_edit != null and is_instance_valid(_code_edit) and _code_edit.has_focus()


func refresh() -> void:
	loading = true
	var r: Dictionary = await Net.call_api("GET", "/api/games")
	loading = false
	if not is_inside_tree():
		return
	if r.status == 401:
		App.go("account")
		return
	error = "" if r.ok else r.error
	if r.ok:
		var first := games.is_empty()
		games = r.data
		# my games at once: the open lobby and the friends below may take longer
		if first and not _typing():
			_build()
	var o: Dictionary = await Net.call_api("GET", "/api/lobby")
	if not is_inside_tree():
		return
	if o.ok:
		open_games = o.data
	var f: Dictionary = await Net.call_api("GET", "/api/friends")
	if not is_inside_tree():
		return
	if f.ok:
		alerts = f.data.invites.size() + f.data.incoming.size()
	# a rebuild while a room code is being typed would close the phone's keyboard
	if not _typing():
		_build()


func _build() -> void:
	if _code_edit != null and is_instance_valid(_code_edit):
		code = _code_edit.text
	var keep := UiKit._scroll_of(self)
	UiKit.clear(self)
	_code_edit = null
	var vs := size if size.x > 0.0 and size.y > 0.0 else get_viewport_rect().size
	_built_for = size
	# a PC window (16:10 to 2:1): the PC mock-up, the quick game and the rooms at the left, the lists at the right
	if Home.wide_layout(vs):
		_build_wide(vs, keep)
		return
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
		var ss := maxf(vs.x / REF.x, vs.y / REF.y)
		var side := _picture(self, "hm_bg_blur", Rect2(vs / 2.0 - REF * ss / 2.0, REF * ss))
		side.modulate = Color(0.55, 0.5, 0.46)
	var bg_s := maxf(_sw / REF.x, vs.y / REF.y)
	var bg_o := Vector2(_sx + _sw / 2.0 - REF.x / 2.0 * bg_s, vs.y / 2.0 - REF.y / 2.0 * bg_s)
	_picture(self, "hm_bg", Rect2(bg_o, REF * bg_s))

	# the cards and the lists scroll between the top row and the band
	var sc := ScrollContainer.new()
	sc.name = "PageScroll"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	var top := 172.0 * _u
	sc.position = Vector2(_sx, top)
	sc.size = Vector2(_sw, _bottom(1234.0, vs) - top)
	add_child(sc)
	_content = Control.new()
	_content.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.add_child(_content)
	var h := _cards()
	h = _open_list(h)
	h = _my_games(h)
	_content.custom_minimum_size = Vector2(_sw, (h + 16.0 - TOP_Y) * _u)
	if keep > 0:
		UiKit._restore_scroll(sc, keep)

	if _sx > 1.0:
		_edge_shade(vs)
	_top_row()
	_band(vs)


# ---------- a PC window ----------

const PC := Vector2(1344.0, 756.0)
## the PC mock-up's scale and where its top left corner lands (it covers the window)
var _s := 1.0
var _o := Vector2.ZERO


## A rect in the PC mock-up's pixels → on the screen
func _p(r: Rect2) -> Rect2:
	return Rect2(_o + r.position * _s, r.size * _s)


## The PC mock-up: the yurt with the quick-game picture and the two room cards at the left, the open
## games and my games in the panel at the right; the top row and the band keep to the window's edges
func _build_wide(vs: Vector2, keep: int) -> void:
	_s = maxf(vs.x / PC.x, vs.y / PC.y)
	_o = (vs - PC * _s) / 2.0
	_sx = 0.0
	_sw = vs.x
	var dark := ColorRect.new()
	dark.color = Color8(16, 10, 6)
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark)
	_picture(self, "yt_online_pc", Rect2(_o, PC * _s))
	var can := Store.can_play_online()

	# the quick game
	var sub := "Açıq oyunlardan birinə dərhal qoşul" if not open_games.is_empty() else "Açıq oyun yoxdur: öz açıq oyununu yarat, başqaları qoşulsun"
	if not can:
		sub = "Onlayn oynamaq üçün ən azı bir hökmdar al"
	_wide_text(I18n.upper(I18n.t("Sürətli oyun")), Vector2(378, 173), 30, LABEL_GOLD, 420)
	_wide_text(I18n.t(sub), Vector2(378, 202), 15, CREAM, 470)
	var find_text := "Oyun axtar" if not open_games.is_empty() else "Açıq oyun yarat"
	if not can:
		find_text = "Hökmdarlara bax"
	var find := _picture_button(self, "on_find", _p(Rect2(266, 334, 224, 52)), _quick if can else _to_store)
	find.name = "QuickGame"
	find.tooltip_text = I18n.t(find_text)
	_label_on(find, I18n.upper(I18n.t(find_text)), Vector2(176, 33.5), 23, CREAM, 186)

	# create a room / join a room by its code
	_wide_text(I18n.upper(I18n.t("Otaq yarat")), Vector2(246, 521), 21, LABEL_GOLD, 220)
	_wide_text(I18n.t("Öz otağını qur və dostlarını dəvət et"), Vector2(246, 557), 14, CREAM, 190, 2)
	var create := _picture_button(self, "on_gold", _p(Rect2(172, 584, 150, 46)), func(): Setup.mode = "create"; App.go("setup"))
	create.name = "CreateRoom"
	_label_on(create, I18n.upper(I18n.t("Yarat")), Vector2(105, 32), 23, CREAM, 150)
	_lock(create, can)
	_wide_text(I18n.upper(I18n.t("Otağa qoşul")), Vector2(511, 521), 21, LABEL_GOLD, 220)
	_code_edit = LineEdit.new()
	_code_edit.name = "CodeEdit"
	_code_edit.placeholder_text = I18n.t("Otaq kodunu daxil et…")
	_code_edit.text = code
	_code_edit.max_length = 6
	_code_edit.virtual_keyboard_enabled = true
	_code_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_code_edit.add_theme_font_override("font", UiKit.font("Commissioner_700Bold"))
	_code_edit.add_theme_font_size_override("font_size", int(14 * _s))
	_code_edit.add_theme_color_override("font_color", CREAM)
	_code_edit.add_theme_color_override("font_placeholder_color", Color(CREAM, 0.5))
	_code_edit.add_theme_color_override("caret_color", UiKit.GOLD)
	for st in ["normal", "focus", "read_only"]:
		var e := StyleBoxEmpty.new()
		e.content_margin_left = 4 * _s
		_code_edit.add_theme_stylebox_override(st, e)
	_code_edit.set_meta("ts", true)
	var er := _p(Rect2(422, 545, 180, 26))
	_code_edit.position = er.position
	_code_edit.size = er.size
	_code_edit.text_submitted.connect(func(_t): _join())
	add_child(_code_edit)
	var join := _picture_button(self, "on_gold", _p(Rect2(437, 584, 150, 46)), _join)
	join.name = "JoinRoom"
	_label_on(join, I18n.upper(I18n.t("Qoşul")), Vector2(105, 32), 23, CREAM, 150)
	_lock(join, can)

	# the lists in the panel at the right, in the phone's row look scaled to the panel
	var pr := _p(Rect2(714, 164, 498, 464))
	var sc := ScrollContainer.new()
	sc.name = "PageScroll"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	sc.position = pr.position
	sc.size = pr.size
	add_child(sc)
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.add_child(holder)
	var keep_u := _u
	_u = pr.size.x / 662.0
	_content = Control.new()
	_content.mouse_filter = Control.MOUSE_FILTER_PASS
	_content.position = Vector2(-47.0 * _u, 0)
	holder.add_child(_content)
	var h := _open_list(TOP_Y - 14.0)
	h = _my_games(h)
	holder.custom_minimum_size = Vector2(pr.size.x, (h + 10.0 - TOP_Y) * _u)
	_u = keep_u
	if keep > 0:
		UiKit._restore_scroll(sc, keep)

	# the top row: "‹" and the title, our logo in the middle, the friends pill, who is logged in, the gear
	_u = _s
	var back := _picture_button(self, "on_back", Rect2(0, 30 * _s, 82 * _s, 63 * _s), func(): App.go("home"))
	back.name = "Back"
	back.tooltip_text = I18n.t("Geri")
	_picture(self, "on_helmet", Rect2(90 * _s, 38 * _s, 52 * _s, 47 * _s))
	var title := Home.outlined(I18n.upper(I18n.t("Onlayn")), 28.0 * _s, LABEL_GOLD, 200.0 * _s)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.position = Vector2(150 * _s, 62 * _s - title.size.y / 2.0)
	add_child(title)
	var logo := _picture(self, "logo", Rect2(vs.x / 2.0 - 46 * _s, 6 * _s, 92 * _s, 95 * _s))
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.name = "Logo"
	var gear := _picture_button(self, "yt_gear_cap", Rect2(vs.x - 82 * _s, 30 * _s, 82 * _s, 63 * _s), func(): UiKit.open_settings(self, func(): UiKit.retheme(); App.go("online")))
	gear.name = "Settings"
	gear.tooltip_text = I18n.t("Ayarlar")
	_friends_and_status(vs.x - 82 * _s - 8 * _s, 36 * _s, _s * 0.92)
	_wide_band(vs)
	_u = keep_u


## A label centred on `at` (the PC mock-up's pixels)
func _wide_text(text: String, at: Vector2, size_px: float, color: Color, width: float, lines := 1) -> Label:
	var l := Home.outlined(text, size_px * _s, color, width * _s, lines)
	l.position = _o + at * _s - l.size / 2.0
	add_child(l)
	return l


## The braided band of the PC mock-up: sound effects, music, voice, fullscreen, home; the line under it
func _wide_band(vs: Vector2) -> void:
	var items: Array = []
	for o in [["sfx", "speaker", "Effektlər"], ["music", "note", "Musiqi"], ["voice", "speech", "Səs cavabı"]]:
		items.append(["hm_round", o[1], o[2], func(): Sfx.set_option(o[0], not Sfx.get(o[0])); _build(), not Sfx.get(o[0]), "Switch_" + o[0]])
	if Layout.is_pc():
		var fs := Layout.is_fullscreen()
		items.append(["hm_round", "windowed" if fs else "fullscreen", "Pəncərə rejimi (Esc)" if fs else "Tam ekran (F11)", Layout.toggle_fullscreen, false, "Fullscreen"])
	items.append(["hm_round", "m_home", "Ana menyu", func(): App.go("home"), false, "Home"])
	Yurt.band(self, vs, true, _s, items)


# ---------- the top row ----------


func _top_row() -> void:
	var back := _picture_button(self, "on_back", Rect2(_sx, 80 * _u, 90 * _u, 69 * _u), func(): App.go("home"))
	back.name = "Back"
	back.tooltip_text = I18n.t("Geri")
	_picture(self, "on_helmet", Rect2(_sx + 94 * _u, 88 * _u, 60 * _u, 54 * _u))
	var title := Home.outlined(I18n.upper(I18n.t("Onlayn")), 31.0 * _u, LABEL_GOLD, 220.0 * _u)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.position = Vector2(_sx + 158 * _u, 115 * _u - title.size.y / 2.0)
	add_child(title)

	_friends_and_status(_sx + _sw, 72 * _u, _u)


## The friends pill (invitations + friend requests) and who is logged in, ending at `right`; k: the scale
func _friends_and_status(right: float, top: float, k: float) -> void:
	var keep_u := _u
	_u = k
	# friends: the people in the coin, "Dostlar", + in the round button, a red count when someone waits
	var pill := _picture_button(self, "hm_pill", Rect2(right - 158 * _u - 210 * _u, top + 16 * _u, 204 * _u, 53 * _u), func(): App.go("friends"))
	pill.name = "Bell"
	pill.tooltip_text = I18n.t("Dostlar")
	_icon_in(pill, UiKit.art("m_people"), 0.0, Rect2(Vector2(9, 9) * _u, Vector2(36, 36) * _u))
	var fl := Home.outlined(I18n.t("Dostlar"), 17.0 * _u, CREAM, 104.0 * _u)
	fl.position = Vector2(48 * _u, 26.5 * _u - fl.size.y / 2.0)
	pill.add_child(fl)
	var plus := Control.new()
	plus.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plus.position = Vector2(159, 9) * _u
	plus.size = Vector2(36, 36) * _u
	plus.draw.connect(func():
		var c := plus.size / 2.0
		var w := plus.size.x * 0.24
		var th := maxf(2.0, plus.size.x * 0.12)
		plus.draw_line(c - Vector2(w, 0), c + Vector2(w, 0), Color("4a2a08"), th, true)
		plus.draw_line(c - Vector2(0, w), c + Vector2(0, w), Color("4a2a08"), th, true))
	pill.add_child(plus)
	if alerts > 0:
		var dot := PanelContainer.new()
		var ds := UiKit.box(UiKit.DANGER, int(11 * _u))
		ds.content_margin_left = 6 * _u
		ds.content_margin_right = 6 * _u
		ds.content_margin_top = 0
		ds.content_margin_bottom = 0
		dot.add_theme_stylebox_override("panel", ds)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var n := UiKit.label(str(alerts), 15.0 * _u, Color.WHITE, true)
		n.set_meta("ts", true)
		n.autowrap_mode = TextServer.AUTOWRAP_OFF
		dot.add_child(n)
		dot.position = Vector2(180, -8) * _u
		pill.add_child(dot)

	# who is logged in, in the green pill (opens the profile)
	var st := _picture_button(self, "on_status", Rect2(right - 158 * _u, top, 158 * _u, 84 * _u), func():
		Profile.return_to_scene = "online"
		App.go("profile"))
	st.name = "Status"
	st.tooltip_text = I18n.t("Profil")
	var dot2 := Control.new()
	dot2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot2.position = Vector2(18, 36) * _u
	dot2.size = Vector2(12, 12) * _u
	dot2.draw.connect(func(): dot2.draw_circle(dot2.size / 2.0, dot2.size.x * 0.4, UiKit.OK))
	st.add_child(dot2)
	var who := Net.user_name if Net.user_name != "" else I18n.t("Onlayn")
	var wl := Home.outlined(who, 16.0 * _u, GREEN, 92.0 * _u)
	wl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	wl.position = Vector2(34 * _u, 42 * _u - wl.size.y / 2.0)
	st.add_child(wl)
	_u = keep_u


# ---------- the cards ----------


func _cards() -> float:
	var can := Store.can_play_online()
	# the big card: join an open game at once, or create an open game when there is none
	_picture(_content, "on_hero", _c(Rect2(48, 191, 660, 393)))
	_text(I18n.upper(I18n.t("Sürətli oyun")), Vector2(378, 247), 40, LABEL_GOLD, 470)
	var sub := "Açıq oyunlardan birinə dərhal qoşul" if not open_games.is_empty() else "Açıq oyun yoxdur: öz açıq oyununu yarat, başqaları qoşulsun"
	if not can:
		sub = "Onlayn oynamaq üçün ən azı bir hökmdar al"
	_text(I18n.t(sub), Vector2(378, 285), 19, CREAM, 560, 2)
	var find_text := "Oyun axtar" if not open_games.is_empty() else "Açıq oyun yarat"
	if not can:
		find_text = "Hökmdarlara bax"
	var find := _picture_button(_content, "on_find", _c(Rect2(230, 483, 296, 67)), _quick if can else _to_store)
	find.name = "QuickGame"
	find.tooltip_text = I18n.t(find_text)
	_label_on(find, I18n.upper(I18n.t(find_text)), Vector2(176, 33.5), 23, CREAM, 186)

	# create a room: the setup screen
	_picture(_content, "on_card_l", _c(Rect2(52, 599, 318, 338)))
	_text(I18n.upper(I18n.t("Otaq yarat")), Vector2(211, 757), 27, LABEL_GOLD, 270)
	_text(I18n.t("Öz otağını qur və dostlarını dəvət et"), Vector2(211, 809), 19, CREAM, 250, 2)
	var create := _picture_button(_content, "on_gold", _c(Rect2(105, 847, 210, 64)), func(): Setup.mode = "create"; App.go("setup"))
	create.name = "CreateRoom"
	_label_on(create, I18n.upper(I18n.t("Yarat")), Vector2(105, 32), 23, CREAM, 150)
	_lock(create, can)

	# join a room by its 6-digit code
	_picture(_content, "on_card_r", _c(Rect2(387, 599, 319, 338)))
	_text(I18n.upper(I18n.t("Otağa qoşul")), Vector2(546, 757), 27, LABEL_GOLD, 270)
	_code_edit = LineEdit.new()
	_code_edit.name = "CodeEdit"
	_code_edit.placeholder_text = I18n.t("Otaq kodunu daxil et…")
	_code_edit.text = code
	_code_edit.max_length = 6
	_code_edit.virtual_keyboard_enabled = true
	_code_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_code_edit.set("virtual_keyboard_show_on_focus", true)
	_code_edit.add_theme_font_override("font", UiKit.font("Commissioner_700Bold"))
	_code_edit.add_theme_font_size_override("font_size", int(19 * _u))
	_code_edit.add_theme_color_override("font_color", CREAM)
	_code_edit.add_theme_color_override("font_placeholder_color", Color(CREAM, 0.5))
	_code_edit.add_theme_color_override("caret_color", UiKit.GOLD)
	for st in ["normal", "focus", "read_only"]:
		var e := StyleBoxEmpty.new()
		e.content_margin_left = 4 * _u
		_code_edit.add_theme_stylebox_override(st, e)
	_code_edit.set_meta("ts", true)
	var er := _c(Rect2(452, 790, 218, 38))
	_code_edit.position = er.position
	_code_edit.size = er.size
	_code_edit.text_submitted.connect(func(_t): _join())
	_content.add_child(_code_edit)
	var join := _picture_button(_content, "on_gold", _c(Rect2(441, 847, 210, 64)), _join)
	join.name = "JoinRoom"
	_label_on(join, I18n.upper(I18n.t("Qoşul")), Vector2(105, 32), 23, CREAM, 150)
	_lock(join, can)
	return 950.0


## Without a ruler the buttons are dim and do nothing (the big card says why)
func _lock(b: BaseButton, can: bool) -> void:
	if can:
		return
	b.disabled = true
	b.modulate = Color(0.55, 0.53, 0.5)
	for sig in ["mouse_entered", "mouse_exited", "button_down", "button_up"]:
		for c in b.get_signal_connection_list(sig):
			b.disconnect(sig, c.callable)


# ---------- the open games and my games ----------


func _open_list(y: float) -> float:
	var title := I18n.upper(I18n.t("Açıq oyunlar")) + ("  (%d)" % open_games.size() if open_games.size() else "")
	_divider(title, y + 36.0, true)
	y += 68.0
	if open_games.is_empty():
		_picture(_content, "on_row", _c(Rect2(53, y, 650, 92)))
		var none := _text(I18n.t("Hal-hazırda açıq oyun yoxdur.") if not loading else "⟳  " + I18n.t("Yüklənir…"), Vector2(378, y + 46), 19, SOFT, 560)
		none.name = "NoOpenGames"
		return y + ROW_STEP
	var i := 0
	for g in open_games.slice(0, 5):
		var settings: Dictionary = g.get("settings", {})
		var labels := _map_labels(settings)
		var line := " · ".join(PackedStringArray([str(labels[0]), str(labels[1])].filter(func(x): return x != "")))
		var c := str(g.get("code", ""))
		var row := _row(y, str(g.get("host", "?")), line, g, "Qoşul", func(): _join_code(c), false)
		row.name = "OpenRow%d" % i
		y += ROW_STEP
		i += 1
	if open_games.size() > 5:
		_text(I18n.t("və daha {n} oyun…", {"n": open_games.size() - 5}), Vector2(378, y + 6), 16, SOFT, 560)
		y += 34.0
	return y


func _my_games(y: float) -> float:
	_divider(I18n.upper(I18n.t("Oyunlarım")) + "  (%d)" % games.size(), y + 30.0, false)
	y += 62.0
	# quick filters
	var counts := {"all": games.size(), "playing": 0, "lobby": 0, "over": 0}
	for g in games:
		var s := str(g.get("status", ""))
		if counts.has(s):
			counts[s] += 1
	var flow := HFlowContainer.new()
	flow.name = "Filters"
	flow.alignment = FlowContainer.ALIGNMENT_CENTER
	flow.add_theme_constant_override("h_separation", int(8 * _u))
	flow.add_theme_constant_override("v_separation", int(8 * _u))
	var fr := _c(Rect2(53, y, 650, 44))
	flow.position = fr.position
	flow.size = Vector2(fr.size.x, 0)
	for spec in [["all", "Hamısı"], ["playing", "Davam edən"], ["lobby", "Gözləyən"], ["over", "Tamamlanan"]]:
		var key: String = spec[0]
		var t := I18n.t(spec[1]) + ("" if key == "all" else " (%d)" % int(counts[key]))
		flow.add_child(_pill(t, game_filter == key, func(): game_filter = key; _build()))
	_content.add_child(flow)
	# the pills may wrap onto a second line on a narrow screen
	var one_line := 0.0
	for c in flow.get_children():
		one_line += c.get_combined_minimum_size().x + 8 * _u
	y += 56.0 if one_line <= fr.size.x else 108.0

	var filtered: Array = []
	for g in games:
		if game_filter == "all" or str(g.get("status", "")) == game_filter:
			filtered.append(g)
	if filtered.is_empty() and not loading:
		_text(I18n.t("Bu bölmədə hələ oyun yoxdur."), Vector2(378, y + 16), 18, SOFT, 560)
		y += 44.0
	var i := 0
	for g in filtered:
		var settings: Dictionary = g.get("settings", {})
		var labels := _map_labels(settings)
		var head := " · ".join(PackedStringArray([str(labels[0]), str(labels[1])].filter(func(x): return x != "")))
		var status := str(g.get("status", ""))
		var action := "Nəticələr" if status == "over" else ("Davam et" if status != "lobby" else "Otağa daxil ol")
		var row := _row(y, head if head != "" else I18n.t("Adsız oyun"), _status(g), g, action, func(): open_game(g), bool(g.get("yourTurn", false)))
		row.name = "GameRow%d" % i
		y += ROW_STEP
		i += 1
	if loading and games.is_empty():
		_text("⟳  " + I18n.t("Yüklənir…"), Vector2(378, y + 16), 18, SOFT, 560)
		y += 44.0
	if error != "":
		var el := _text(error, Vector2(378, y + 20), 18, Color("ff8a80"), 600, 2)
		el.name = "Error"
		y += 56.0
	return y


## One row in the mock-up's look: a title, a pin and a line, the seats and a button.
## The button is gold when it is the player's turn (the main thing to do), bronze otherwise.
func _row(y: float, title: String, line: String, g: Dictionary, action: String, cb: Callable, main: bool) -> Control:
	var row := _picture(_content, "on_row", _c(Rect2(53, y, 650, 92)))
	var t := Home.outlined(title, 22.0 * _u, LABEL_GOLD if main else CREAM, 320.0 * _u)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	t.add_theme_constant_override("outline_size", maxi(2, roundi(3.0 * _u)))
	t.position = _c(Rect2(80, y + 33, 0, 0)).position - Vector2(0, t.size.y / 2.0)
	_content.add_child(t)
	_picture(_content, "on_pin", _c(Rect2(82, y + 48, 18, 24)))
	var l := Home.outlined(line, 16.0 * _u, SOFT, 300.0 * _u)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.add_theme_constant_override("outline_size", maxi(2, roundi(2.0 * _u)))
	l.position = _c(Rect2(106, y + 60, 0, 0)).position - Vector2(0, l.size.y / 2.0)
	_content.add_child(l)
	var seats := _picture(_content, "on_seats", _c(Rect2(415, y + 23, 114, 46)))
	var settings: Dictionary = g.get("settings", {})
	_label_on(seats, "%d / %d" % [g.get("seats", []).size(), int(settings.get("maxHumans", 0))], Vector2(76, 23), 21, CREAM, 64)
	var b := _picture_button(_content, "on_gold" if main else "on_join", _c(Rect2(544, y + 19, 140, 56)), cb)
	b.name = "Action"
	b.tooltip_text = I18n.t(action)
	# the gold picture is larger than the bronze one: the same text size on the screen
	var tw: float = b.get_meta("tex_w")
	_label_on(b, I18n.upper(I18n.t(action)), Vector2(tw / 2.0, b.get_meta("tex_h") / 2.0), 18.0 * tw / 140.0, CREAM, tw * 0.72)
	# the button belongs to its row (tests and taps find it there)
	b.reparent(row, false)
	b.position -= row.position
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	return row


## "‹X›  TITLE  ⟳  ‹X›": the title in the middle, the ornaments on both sides of it
func _divider(text: String, cy: float, with_refresh: bool) -> void:
	var l := _text(text, Vector2(378, cy), 24, LABEL_GOLD, 420)
	var tw := UiKit.font("Commissioner_700Bold").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x / _u
	var left := 378.0 - tw / 2.0
	var right := 378.0 + tw / 2.0
	if with_refresh:
		# the title moves left a little so title + arrows stay in the middle
		left -= 22.0
		right -= 22.0
		l.position.x -= 22.0 * _u
		var r := _picture_button(_content, "on_refresh", _c(Rect2(right + 10, cy - 17, 36, 34)), func(): refresh(); _build())
		r.name = "Refresh"
		r.tooltip_text = I18n.t("Yenilə")
		right += 46.0
	_picture(_content, "on_orn_l", _c(Rect2(left - 178, cy - 18, 170, 36)))
	_picture(_content, "on_orn_r", _c(Rect2(right + 8, cy - 18, 134, 36)))


func _pill(text: String, on: bool, cb: Callable) -> Button:
	var b := UiKit.button(text, cb, "tab_on" if on else "tab")
	b.set_meta("ts", true)
	b.custom_minimum_size = Vector2(0, 42 * _u)
	b.add_theme_font_size_override("font_size", int(16 * _u))
	for s in ["normal", "hover", "pressed", "disabled"]:
		var sb: StyleBoxFlat = b.get_theme_stylebox(s).duplicate()
		sb.set_corner_radius_all(int(21 * _u))
		sb.content_margin_left = 16 * _u
		sb.content_margin_right = 16 * _u
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		if not on:
			sb.bg_color = Color(0.09, 0.06, 0.04, 0.85)
			sb.border_color = Color(LABEL_GOLD, 0.45)
		b.add_theme_stylebox_override(s, sb)
	return b


func _map_labels(settings: Dictionary) -> Array:
	var size_name := ""
	for m in Data.game.mapSizes:
		if m.id == settings.get("sizeId"):
			size_name = I18n.t(m.name) + " %d×%d" % [m.size, m.size]
	var type_name := ""
	for m in Data.game.mapTypes:
		if m.id == settings.get("mapType"):
			type_name = I18n.t(m.name)
	return [size_name, type_name]


func _status(g: Dictionary) -> String:
	if g.status == "lobby":
		if g.get("closesIn") != null:
			return I18n.t("Oyunçular gözlənilir · {m} dəq sonra bağlanır", {"m": Lobby.minutes_left(g)})
		return I18n.t("Oyunçular gözlənilir")
	if g.status == "over":
		return I18n.t("Tamamlandı")
	if g.yourTurn:
		return I18n.t("Sənin növbən")
	return I18n.t("Tur {n} · rəqiblər oynayır", {"n": g.get("round", 1)})


# ---------- the band and the line under it ----------


func _band(vs: Vector2) -> void:
	var band := NinePatchRect.new()
	band.texture = UiKit.art("hm_band")
	band.patch_margin_left = 110
	band.patch_margin_right = 104
	band.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE_FIT
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	specs.append(["m_home", "Ana menyu", func(): App.go("home"), false, "Home"])
	var gap := 90.0 * _u
	var d := 66.0 * _u
	var cy := band.position.y + 37.0 * _u
	var x0 := _sx + _sw / 2.0 - gap * (specs.size() - 1) / 2.0
	for i in specs.size():
		var s: Array = specs[i]
		var b := _picture_button(self, "hm_round", Rect2(x0 + gap * i - d / 2.0, cy - d / 2.0, d, d), s[2])
		b.tooltip_text = I18n.t(s[1])
		if s[4] != "":
			b.name = s[4]
		_icon_in(b, UiKit.art(s[0]), 0.56)
		if s[3]:
			for c in b.get_children():
				c.modulate = Color(1, 1, 1, 0.4)
			var slash := Control.new()
			slash.set_anchors_preset(Control.PRESET_FULL_RECT)
			slash.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slash.draw.connect(func(): slash.draw_line(slash.size * 0.28, slash.size * 0.72, UiKit.DANGER, maxf(2.0, 3.0 * _u), true))
			b.add_child(slash)
	var note_text := "{n} dövlət · kompüterə qarşı, dostlarla bir kompüterdə və ya onlayn" if Layout.is_pc() else "{n} dövlət · kompüterə qarşı, dostlarla bir telefonda və ya onlayn"
	var note_line := I18n.t(note_text, {"n": Data.civ_ids.size()})
	var boot := get_node_or_null("/root/Boot")
	if boot != null and int(boot.build) > 0:
		note_line = "v1.0.%d · " % int(boot.build) + note_line
	var note := Home.outlined(note_line, 14.0 * _u, Color(CREAM, 0.9), _sw - 24.0 * _u)
	note.add_theme_constant_override("outline_size", maxi(2, roundi(3.0 * _u)))
	note.position = Vector2(_sx + 12.0 * _u, _bottom(1328.0, vs) - note.size.y / 2.0)
	add_child(note)


# ---------- actions ----------


## "Oyun axtar": the open game with the most people already in it (it starts soonest);
## with no open game, the setup screen for a new game (open by default, so others find it)
func _quick() -> void:
	if open_games.is_empty():
		Setup.mode = "create"
		App.go("setup")
		return
	var best: Dictionary = open_games[0]
	for g in open_games:
		if g.get("seats", []).size() > best.get("seats", []).size():
			best = g
	_join_code(str(best.get("code", "")))


func _to_store() -> void:
	StoreScreen.return_to_scene = "online"
	StoreScreen.tab = "kings"
	App.go("store")


func open_game(g: Dictionary) -> void:
	if g.status == "lobby":
		Lobby.game_id = g.id
		App.go("lobby")
	else:
		App.open_online(g.id)


func _join() -> void:
	code = _code_edit.text.strip_edges() if _code_edit != null else code
	if code.length() != 6 or not code.is_valid_int():
		error = I18n.t("Kod 6 rəqəmdir")
		_build()
		return
	_join_code(code)


func _join_code(c: String) -> void:
	if not Store.can_play_online():
		error = I18n.t("Onlayn oynamaq üçün ən azı bir hökmdar al")
		_build()
		return
	Setup.mode = "join"
	Setup.join_code = c
	App.go("setup")


# ---------- helpers ----------


func _bottom(ref_y: float, vs: Vector2) -> float:
	return vs.y - (REF.y - ref_y) * _u


## A rect in the mock-up's pixels → in the scrolling part
func _c(r: Rect2) -> Rect2:
	return Rect2(Vector2(r.position.x, r.position.y - TOP_Y) * _u, r.size * _u)


## A label centred on `at` (the mock-up's pixels) in the scrolling part
func _text(text: String, at: Vector2, size_px: float, color: Color, width: float, lines := 1) -> Label:
	var l := Home.outlined(text, size_px * _u, color, width * _u, lines)
	l.position = _c(Rect2(at, Vector2.ZERO)).position - l.size / 2.0
	_content.add_child(l)
	return l


## A label over a picture, centred on `at` (the picture's own pixels)
func _label_on(host: Control, text: String, at: Vector2, size_px: float, color: Color, width: float) -> void:
	var k := host.size.x / float(host.get_meta("tex_w", host.size.x))
	var l := Home.outlined(text, size_px * k, color, width * k)
	l.position = at * k - l.size / 2.0
	host.add_child(l)


func _picture(parent: Node, pic: String, r: Rect2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = UiKit.art(pic)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if t.texture != null:
		t.set_meta("tex_w", float(t.texture.get_width()))
	t.position = r.position
	t.size = r.size
	parent.add_child(t)
	return t


## A picture that is a button: a little brighter under the mouse, darker while pressed
func _picture_button(parent: Node, pic: String, r: Rect2, cb: Callable) -> TextureButton:
	var b := TextureButton.new()
	b.texture_normal = UiKit.art(pic)
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	if b.texture_normal != null:
		b.set_meta("tex_w", float(b.texture_normal.get_width()))
		b.set_meta("tex_h", float(b.texture_normal.get_height()))
	b.position = r.position
	b.size = r.size
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	Home._press_look(b, b)
	parent.add_child(b)
	return b


func _icon_in(b: Control, tex: Texture2D, part: float, at := Rect2()) -> void:
	if tex == null:
		return
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if at.size != Vector2.ZERO:
		t.position = at.position
		t.size = at.size
	else:
		t.size = b.size * part
		t.position = (b.size - t.size) / 2.0
	b.add_child(t)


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
		r.position = Vector2(_sx + (0.0 if k == 0 else _sw - w), 0)
		r.size = Vector2(w, vs.y)
		add_child(r)
