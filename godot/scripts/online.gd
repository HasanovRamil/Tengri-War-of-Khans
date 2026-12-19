extends Control
## The online screen of the low-poly mock-ups (tengri-yurd/lowpoly/02_online): inside the yurt.
## The header ("‹", the title on its plank, the Qut pill, the gear), how many play now and who is
## logged in; three wooden cards: "Sürətli oyun" (join the fullest open game, or create an open one
## when there is none), "Otaq yarat" (the setup screen) and "Kodla qoşul" (a 6-digit room code);
## my games (waiting room → lobby, playing → the map), the open games, the friends who are online
## (an invitation creates a room and invites them to it) and the day's missions from the account.
## A PC window: the three cards side by side with the friends at the right, the lists under them.

const CREAM := Color("f6ead0")
const LABEL_GOLD := Color("f7d78b")
const SOFT := Color("cfc3a6")
const GREEN := Color("5fd35f")

var games: Array = []
var open_games: Array = [] ## public games waiting for players (the open lobby)
var friends: Array = [] ## the account's friends: {id, name, online}
var alerts := 0 ## game invitations + friend requests waiting
var error := ""
var loading := true
var code := ""
var _code_edit: LineEdit
var _poll := 0.0
var _built_for := Vector2.ZERO
var _u := 1.0
var _wide := false
static var game_filter := "all"


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_meta("keep_scroll", true)
	set_meta("full_width", true)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if not Net.logged_in():
		App.go.call_deferred("account")
		return
	Net.game_changed.connect(func(_id): refresh())
	Net.friends_changed.connect(refresh)
	Store.wallet_changed.connect(func():
		if is_inside_tree() and not _typing():
			_build())
	_build()
	resized.connect(func():
		if absf(size.x - _built_for.x) > 1.0 or absf(size.y - _built_for.y) > 1.0:
			_build())
	Layout.fullscreen_changed.connect(func():
		if is_inside_tree():
			_build())
	if Store.wallet.is_empty():
		Store.load_wallet()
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
		friends = f.data.get("friends", [])
	# a rebuild while a room code is being typed would close the phone's keyboard
	if not _typing():
		_build()


func _build() -> void:
	if _code_edit != null and is_instance_valid(_code_edit):
		code = _code_edit.text
	_code_edit = null
	var parts := Yurt.frame(self, I18n.t("Onlayn oyun"), func(): App.go("home"), {"no_panel": true, "qut_pill": true})
	_built_for = size
	_u = parts.u
	_wide = parts.wide
	var body: VBoxContainer = parts.body
	body.add_theme_constant_override("separation", int(16 * _u))
	body.add_child(_status_row())
	var can := Store.can_play_online()
	if _wide:
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", int(16 * _u))
		for c in _cards(can):
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			top.add_child(c)
		var fb := _friends_box()
		fb.custom_minimum_size.x = 330.0 * _u
		top.add_child(fb)
		body.add_child(top)
		var lists := HBoxContainer.new()
		lists.add_theme_constant_override("separation", int(16 * _u))
		var mine := _my_games()
		var open := _open_list()
		mine.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lists.add_child(mine)
		lists.add_child(open)
		body.add_child(lists)
	else:
		for c in _cards(can):
			body.add_child(c)
		body.add_child(_my_games())
		body.add_child(_open_list())
		body.add_child(_friends_box())
	var m := _missions()
	if m != null:
		body.add_child(m)
	if error != "":
		var el := _text(error, 18, Color("ff8a80"))
		el.name = "Error"
		el.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(el)


# ---------- the parts ----------


## "● 12 oyunçu onlayn" at the left; the friends (with how many invitations and requests wait) and
## who is logged in (the profile) at the right
func _status_row() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(10 * _u))
	var dot := Control.new()
	dot.custom_minimum_size = Vector2(14, 14) * _u
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.draw.connect(func(): dot.draw_circle(dot.size / 2.0, dot.size.x / 2.0, GREEN))
	h.add_child(dot)
	var n := Home.online_players
	var count := _text(I18n.t("{n} oyunçu onlayn", {"n": n}) if n >= 0 else I18n.t("Onlayn"), 19, CREAM)
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(count)
	var bell := Yurt.plate_button(I18n.t("Dostlar") + (" (%d)" % alerts if alerts > 0 else ""), func(): App.go("friends"), null, true, 48.0 * _u)
	bell.name = "Bell"
	bell.tooltip_text = I18n.t("Dostlar")
	bell.autowrap_mode = TextServer.AUTOWRAP_OFF
	bell.add_theme_font_size_override("font_size", int(18 * _u))
	if alerts > 0:
		for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			bell.add_theme_color_override(st, LABEL_GOLD)
	h.add_child(bell)
	var st := Yurt.plate_button(Net.user_name if Net.user_name != "" else I18n.t("Profil"), func():
		Profile.return_to_scene = "online"
		App.go("profile"), Profile.face_texture(), true, 48.0 * _u)
	st.name = "Status"
	st.tooltip_text = I18n.t("Profil")
	st.autowrap_mode = TextServer.AUTOWRAP_OFF
	st.add_theme_font_size_override("font_size", int(18 * _u))
	h.add_child(st)
	return h


## The three cards: Sürətli oyun, Otaq yarat, Kodla qoşul
func _cards(can: bool) -> Array:
	var quick_text := "Oyun axtar" if not open_games.is_empty() else "Açıq oyun yarat"
	var quick_sub := "Açıq oyunlardan birinə dərhal qoşul" if not open_games.is_empty() else "Açıq oyun yoxdur: öz açıq oyununu yarat, başqaları qoşulsun"
	if not can:
		quick_text = "Hökmdarlara bax"
		quick_sub = "Onlayn oynamaq üçün ən azı bir hökmdar al"
	var quick := Yurt.gold_button(I18n.upper(I18n.t(quick_text)), _quick if can else _to_store, true, 58.0 * _u)
	quick.name = "QuickGame"
	var create := Yurt.gold_button(I18n.upper(I18n.t("Yarat")), func(): Setup.mode = "create"; App.go("setup"), can, 58.0 * _u)
	create.name = "CreateRoom"
	var join := Yurt.gold_button(I18n.upper(I18n.t("Qoşul")), _join, can, 58.0 * _u)
	join.name = "JoinRoom"
	_code_edit = LineEdit.new()
	_code_edit.name = "CodeEdit"
	_code_edit.placeholder_text = I18n.t("Otaq kodunu daxil et…")
	_code_edit.text = code
	_code_edit.max_length = 6
	_code_edit.custom_minimum_size = Vector2(0, 52.0 * _u)
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_edit.virtual_keyboard_enabled = true
	_code_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_code_edit.set("virtual_keyboard_show_on_focus", true)
	_code_edit.add_theme_font_size_override("font_size", int(17 * _u))
	_code_edit.add_theme_color_override("font_color", CREAM)
	_code_edit.add_theme_color_override("font_placeholder_color", Color(SOFT, 0.6))
	for st in ["normal", "focus", "read_only"]:
		_code_edit.add_theme_stylebox_override(st, Yurt.field_box(14))
	_code_edit.text_submitted.connect(func(_t): _join())
	return [
		_card("Sürətli oyun", "lp_i_swords", quick_sub, [quick]),
		_card("Otaq yarat", "lp_i_yurt", "Öz otağını qur və dostlarını dəvət et", [create]),
		_card("Kodla qoşul", "lp_i_key", "Dostunun otağına onun kodu ilə qoşul", [_code_edit, join]),
	]


## One card: a phone has the icon at the left and the words and the controls at the right; a PC
## stands it up (the title, the icon, the line, the controls)
func _card(title: String, icon: String, sub: String, controls: Array) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Yurt.box_of("yt_panel_s", 43, 1.0, Vector4(22, 18, 22, 20) * _u))
	var ic := TextureRect.new()
	ic.texture = UiKit.art(icon)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := _text(I18n.upper(I18n.t(title)), 27, LABEL_GOLD)
	var l := _text(I18n.t(sub), 16, SOFT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _wide:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", int(10 * _u))
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ic.custom_minimum_size = Vector2(0, 120) * _u
		v.add_child(t)
		v.add_child(ic)
		l.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(l)
		for c in controls:
			v.add_child(c)
		p.add_child(v)
		return p
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(16 * _u))
	ic.custom_minimum_size = Vector2(130, 110) * _u
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", int(8 * _u))
	v.add_child(t)
	if controls.size() > 1:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", int(10 * _u))
		for c in controls:
			row.add_child(c)
		controls[controls.size() - 1].custom_minimum_size.x = 150.0 * _u
		v.add_child(row)
	else:
		v.add_child(controls[0])
	v.add_child(l)
	h.add_child(v)
	p.add_child(h)
	return p


## A section: its title between the lines, then the rows in the carved box
func _section(title: String, extra: Control = null) -> Array:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Yurt.box_of("yt_panel_s", 43, 1.0, Vector4(20, 16, 20, 18) * _u))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(10 * _u))
	var head := Yurt.section(title, 21.0 * _u)
	if extra != null:
		head.add_child(extra)
	v.add_child(head)
	p.add_child(v)
	return [p, v]


func _my_games() -> Control:
	var s := _section(I18n.t("Oyunlarım") + "  (%d)" % games.size())
	var v: VBoxContainer = s[1]
	var counts := {"all": games.size(), "playing": 0, "lobby": 0, "over": 0}
	for g in games:
		var st := str(g.get("status", ""))
		if counts.has(st):
			counts[st] += 1
	var items: Array = []
	for spec in [["all", "Hamısı"], ["playing", "Davam edən"], ["lobby", "Gözləyən"], ["over", "Tamamlanan"]]:
		items.append([spec[0], I18n.t(spec[1]) + ("" if spec[0] == "all" else " (%d)" % int(counts[spec[0]]))])
	var tabs := Yurt.tabs(items, game_filter, func(id): game_filter = id; _build(), 44.0 * _u)
	tabs.name = "Filters"
	for b in tabs.get_children():
		b.add_theme_font_size_override("font_size", int(14 * _u))
		b.clip_text = false
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			var e: StyleBox = b.get_theme_stylebox(st)
			e.content_margin_left = 10.0 * _u
			e.content_margin_right = 10.0 * _u
	v.add_child(tabs)
	var filtered: Array = []
	for g in games:
		if game_filter == "all" or str(g.get("status", "")) == game_filter:
			filtered.append(g)
	if filtered.is_empty() and not loading:
		v.add_child(_text(I18n.t("Bu bölmədə hələ oyun yoxdur."), 17, SOFT))
	var i := 0
	for g in filtered:
		var labels := _map_labels(g.get("settings", {}))
		var head := " · ".join(PackedStringArray([str(labels[0]), str(labels[1])].filter(func(x): return x != "")))
		var status := str(g.get("status", ""))
		var action := "Nəticələr" if status == "over" else ("Davam et" if status != "lobby" else "Otağa daxil ol")
		var row := _row(head if head != "" else I18n.t("Adsız oyun"), _status(g), g, action, func(): open_game(g), bool(g.get("yourTurn", false)))
		row.name = "GameRow%d" % i
		v.add_child(row)
		i += 1
	if loading and games.is_empty():
		v.add_child(_text(I18n.t("Yüklənir…"), 17, SOFT))
	return s[0]


func _open_list() -> Control:
	var refresh_b := Yurt.plate_button("", func(): refresh(); _build(), UiKit.art("on_refresh"), true, 40.0 * _u)
	refresh_b.custom_minimum_size.x = 48.0 * _u
	refresh_b.name = "Refresh"
	refresh_b.tooltip_text = I18n.t("Yenilə")
	var s := _section(I18n.t("Açıq oyunlar") + ("  (%d)" % open_games.size() if open_games.size() else ""), refresh_b)
	var v: VBoxContainer = s[1]
	if open_games.is_empty():
		var none := _text(I18n.t("Hal-hazırda açıq oyun yoxdur.") if not loading else I18n.t("Yüklənir…"), 17, SOFT)
		none.name = "NoOpenGames"
		v.add_child(none)
		return s[0]
	var i := 0
	for g in open_games.slice(0, 5):
		var labels := _map_labels(g.get("settings", {}))
		var line := " · ".join(PackedStringArray([str(labels[0]), str(labels[1])].filter(func(x): return x != "")))
		var c := str(g.get("code", ""))
		var row := _row(str(g.get("host", "?")), line, g, "Qoşul", func(): _join_code(c), false)
		row.name = "OpenRow%d" % i
		v.add_child(row)
		i += 1
	if open_games.size() > 5:
		v.add_child(_text(I18n.t("və daha {n} oyun…", {"n": open_games.size() - 5}), 16, SOFT))
	return s[0]


## One row on the dark plate: the title and a line, the seats and a button (gold on the player's turn)
func _row(title: String, line: String, g: Dictionary, action: String, cb: Callable, main: bool) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Yurt.plate_box(14.0 * _u))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(10 * _u))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	var t := _text(title, 19, LABEL_GOLD if main else CREAM)
	t.clip_text = true
	v.add_child(t)
	var l := _text(line, 15, SOFT)
	l.clip_text = true
	v.add_child(l)
	h.add_child(v)
	var settings: Dictionary = g.get("settings", {})
	var seats := _text("%d / %d" % [g.get("seats", []).size(), int(settings.get("maxHumans", 0))], 17, CREAM)
	seats.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(seats)
	var b: Button
	if main:
		b = Yurt.gold_button(I18n.upper(I18n.t(action)), cb, true, 46.0 * _u)
	else:
		b = Yurt.plate_button(I18n.t(action), cb, null, true, 46.0 * _u)
		b.autowrap_mode = TextServer.AUTOWRAP_OFF
		b.add_theme_font_size_override("font_size", int(16 * _u))
	b.name = "Action"
	b.tooltip_text = I18n.t(action)
	b.custom_minimum_size.x = 140.0 * _u
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(b)
	p.add_child(h)
	return p


## The friends who are online; "Dəvət et" creates a room and invites them to it
func _friends_box() -> Control:
	var s := _section(I18n.t("Onlayn dostlar"))
	var v: VBoxContainer = s[1]
	var on: Array = friends.filter(func(f): return bool(f.get("online", false)))
	if on.is_empty():
		var none := _text(I18n.t("İndi onlayn dost yoxdur") if not friends.is_empty() else I18n.t("Hələ dostun yoxdur"), 16, SOFT)
		none.name = "NoFriendsOnline"
		v.add_child(none)
	for f in on.slice(0, 6):
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Yurt.plate_box(12.0 * _u))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", int(10 * _u))
		h.add_child(_unknown_face(44.0 * _u))
		var nv := VBoxContainer.new()
		nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nv.add_theme_constant_override("separation", 0)
		var nl := _text(str(f.get("name", "?")), 18, CREAM)
		nl.clip_text = true
		nv.add_child(nl)
		nv.add_child(_text("● " + I18n.t("Onlayn"), 14, GREEN))
		h.add_child(nv)
		var fid := str(f.get("id", ""))
		var inv := Yurt.plate_button(I18n.t("Dəvət et"), func(): _invite(fid), null, Store.can_play_online(), 42.0 * _u)
		inv.name = "Invite"
		inv.autowrap_mode = TextServer.AUTOWRAP_OFF
		inv.add_theme_font_size_override("font_size", int(15 * _u))
		inv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(inv)
		p.add_child(h)
		v.add_child(p)
	return s[0]


## A friend has no picture of their own: the "?" in the small frame
func _unknown_face(d: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(d, d)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var n := NinePatchRect.new()
	n.texture = UiKit.art("lp_sq_dark")
	for side in ["left", "right", "top", "bottom"]:
		n.set("patch_margin_" + side, 12)
	n.set_anchors_preset(Control.PRESET_FULL_RECT)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(n)
	var q := Home.outlined("?", d * 0.6, LABEL_GOLD, d)
	c.add_child(q)
	q.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


## The day's missions of the account (the server's): the words, how far, the Qut; done ones can be taken
func _missions() -> Control:
	var list: Array = Store.wallet.get("missions", [])
	if list.is_empty():
		return null
	var s := _section(I18n.t("Gündəlik tapşırıqlar"))
	s[0].name = "Missions"
	var v: VBoxContainer = s[1]
	for m in list:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", int(12 * _u))
		var mv := VBoxContainer.new()
		mv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var target := maxi(1, int(m.get("target", 1)))
		var prog := mini(target, int(m.get("progress", 0)))
		mv.add_child(_text("%s  %d / %d" % [I18n.t(str(m.get("text", ""))), prog, target], 17, CREAM))
		var bar := UiKit.thin_bar(float(target))
		bar.value = prog
		bar.custom_minimum_size.y = 10.0 * _u
		mv.add_child(bar)
		h.add_child(mv)
		var claimed := bool(m.get("claimed", false))
		var mid := str(m.get("id", ""))
		if prog >= target and not claimed:
			var take := Yurt.gold_button(I18n.upper(I18n.t("Götür")) + "  +%d" % int(m.get("qut", 0)), func(): _claim_mission(mid), true, 44.0 * _u)
			take.name = "Mission_" + mid
			h.add_child(take)
		else:
			h.add_child(_text("✓" if claimed else "+%d QUT" % int(m.get("qut", 0)), 17, LABEL_GOLD))
		v.add_child(h)
	return s[0]


func _claim_mission(id: String) -> void:
	var r: Dictionary = await Store.wallet_act("mission", {"id": id})
	if not r.ok:
		error = r.error
	_build()


func _invite(friend_id: String) -> void:
	Setup.mode = "create"
	Setup.invite_after = [friend_id]
	App.go("setup")


func _text(text: String, size_px: float, color: Color) -> Label:
	var l := UiKit.label(text, int(size_px * _u), color, true)
	l.set_meta("ts", true)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.add_theme_color_override("font_outline_color", Yurt.OUTLINE)
	l.add_theme_constant_override("outline_size", maxi(2, roundi(size_px * 0.16 * _u)))
	return l


# ---------- the lists' words ----------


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
