extends Control
## The online screen of the low-poly mock-ups (tengri-yurd/lowpoly/02_online): inside the yurt.
## The header ("‹", the title on its plank, the Qut pill, the gear), how many play now and who is
## logged in; three wooden cards: "Sürətli oyun" (join the fullest open game, or create an open one
## when there is none), "Otaq yarat" (the setup screen) and "Kodla qoşul" (a 6-digit room code);
## then one games list: my games and every room others can see (open, hidden with a lock and a
## password, full, being played), a search by the room's or the host's name and the filters
## Hamısı / Açıq / Davam edən / Gizli / Bitmiş; the friends who are online (an invitation creates a
## room and invites them to it) and the day's missions from the account.
## A PC window: the three cards side by side with the friends at the right, the list under them.

const CREAM := Color("f6ead0")
const LABEL_GOLD := Color("f7d78b")
const SOFT := Color("cfc3a6")
const GREEN := Color("5fd35f")

var games: Array = [] ## my games (/api/games)
var rooms: Array = [] ## the rooms others can see (/api/rooms): open, hidden (locked), full, being played
var open_games: Array = [] ## the open rooms with a free seat and their code (Sürətli oyun joins one)
var friends: Array = [] ## the account's friends: {id, name, online}
var alerts := 0 ## game invitations + friend requests waiting
var error := ""
var loading := true
var code := ""
var _code_edit: LineEdit
var _search_edit: LineEdit
var _pass_edit: LineEdit
var _list_box: VBoxContainer
var search := "" ## the games list: only rooms whose name or host has this
var unlock_id := "" ## the hidden room whose password row is open
var unlock_error := ""
var _shown := 12 ## rows shown before "Daha çox"
const PAGE := 12
var _poll := 0.0
var _built_for := Vector2.ZERO
var _u := 1.0
var _wide := false
static var game_filter := "all" ## all, open, playing, hidden, over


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
	for e in [_code_edit, _search_edit, _pass_edit]:
		if e != null and is_instance_valid(e) and e.has_focus():
			return true
	return false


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
	var o: Dictionary = await Net.call_api("GET", "/api/rooms")
	if not is_inside_tree():
		return
	if o.status == 404:
		# a server from before the games list: its open lobby only
		o = await Net.call_api("GET", "/api/lobby")
		if not is_inside_tree():
			return
	if o.ok:
		rooms = o.data
		open_games = rooms.filter(func(g): return str(g.get("status", "")) == "lobby" and str(g.get("code", "")) != "" and not bool(g.get("full", false)) and not bool(g.get("locked", false)))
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
	_search_edit = null
	_pass_edit = null
	_list_box = null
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
		body.add_child(_games_box())
	else:
		for c in _cards(can):
			body.add_child(c)
		body.add_child(_games_box())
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


## The games list: the search, the filters, then the rows (mine first, then the rooms of others)
func _games_box() -> Control:
	var refresh_b := Yurt.plate_button("", func(): refresh(); _build(), UiKit.art("on_refresh"), true, 40.0 * _u)
	refresh_b.custom_minimum_size.x = 48.0 * _u
	refresh_b.name = "Refresh"
	refresh_b.tooltip_text = I18n.t("Yenilə")
	var s := _section(I18n.t("Oyunlar"), refresh_b)
	s[0].name = "GamesBox"
	var v: VBoxContainer = s[1]
	var sf := Yurt.field("", I18n.t("Otaq adı və ya oyunçu axtar…"), search, "", false, 50.0 * _u)
	_search_edit = sf[1]
	_search_edit.name = "SearchEdit"
	_search_edit.max_length = 24
	_search_edit.clear_button_enabled = true
	_search_edit.text_changed.connect(func(t: String):
		search = t
		_shown = PAGE
		_fill_list())
	v.add_child(sf[0])
	var counts := {}
	for f in ["all", "open", "playing", "hidden", "over"]:
		counts[f] = _entries(f, "").size()
	var items: Array = []
	for spec in [["all", "Hamısı"], ["open", "Açıq"], ["playing", "Davam edən"], ["hidden", "Gizli"], ["over", "Bitmiş"]]:
		var n := int(counts[spec[0]])
		items.append([spec[0], I18n.t(spec[1]) + (" %d" % n if n > 0 and spec[0] != "all" else "")])
	var tabs := Yurt.tabs(items, game_filter, func(id):
		game_filter = id
		_shown = PAGE
		unlock_id = ""
		_build(), 44.0 * _u)
	tabs.name = "Filters"
	tabs.add_theme_constant_override("separation", int(4 * _u))
	for b in tabs.get_children():
		b.add_theme_font_size_override("font_size", int((13 if not _wide else 15) * _u))
		b.clip_text = false
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			var e: StyleBox = b.get_theme_stylebox(st)
			e.content_margin_left = 8.0 * _u
			e.content_margin_right = 8.0 * _u
	v.add_child(tabs)
	_list_box = VBoxContainer.new()
	_list_box.name = "GameList"
	_list_box.add_theme_constant_override("separation", int(10 * _u))
	v.add_child(_list_box)
	_fill_list()
	return s[0]


## The rows of the chosen filter that match the search; a search keeps the keyboard open (only the rows change)
func _fill_list() -> void:
	if _list_box == null or not is_instance_valid(_list_box):
		return
	for c in _list_box.get_children():
		_list_box.remove_child(c)
		c.queue_free()
	var list := _entries(game_filter, search)
	if list.is_empty():
		var msg: String = "Yüklənir…" if loading and games.is_empty() and rooms.is_empty() else ("Bu adla otaq tapılmadı." if search.strip_edges() != "" else {"all": "Hal-hazırda oyun yoxdur: öz otağını yarat.", "open": "Hal-hazırda açıq oyun yoxdur.", "playing": "Davam edən oyun yoxdur.", "hidden": "Gizli otaq yoxdur.", "over": "Bitmiş oyun yoxdur."}.get(game_filter, "Bu bölmədə hələ oyun yoxdur."))
		var none := _text(I18n.t(msg), 17, SOFT)
		none.name = "NoGames"
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list_box.add_child(none)
		return
	var i := 0
	for e in list.slice(0, _shown):
		var row := _entry_row(e)
		row.name = "GameRow%d" % i
		_list_box.add_child(row)
		if str(e.g.get("id", "")) == unlock_id and e.kind == "locked":
			_list_box.add_child(_unlock_row(e.g))
		i += 1
	if list.size() > _shown:
		var more := Yurt.plate_button(I18n.t("Daha çox göstər ({n})", {"n": list.size() - _shown}), func():
			_shown += PAGE
			_fill_list(), null, true, 46.0 * _u)
		more.name = "ShowMore"
		more.add_theme_font_size_override("font_size", int(16 * _u))
		_list_box.add_child(more)


## The list for one filter: [{kind, g, mine}], kind = turn (my turn), mine_play, mine_lobby, over,
## open, locked, full, playing. Mine first (my turn at the top), then the rooms of others as the server sorts them.
func _entries(filter: String, q: String) -> Array:
	var out: Array = []
	var mine_ids := {}
	for g in games:
		mine_ids[str(g.get("id", ""))] = true
		var st := str(g.get("status", ""))
		var kind := "over" if st == "over" else ("mine_lobby" if st == "lobby" else ("turn" if bool(g.get("yourTurn", false)) else "mine_play"))
		out.append({"kind": kind, "g": g, "mine": true})
	out.sort_custom(func(a, b): return _mine_rank(a.kind) < _mine_rank(b.kind))
	for g in rooms:
		if mine_ids.has(str(g.get("id", ""))):
			continue
		var kind := "playing"
		if str(g.get("status", "")) == "lobby":
			kind = "full" if bool(g.get("full", false)) or _seat_count(g) >= int(g.get("settings", {}).get("maxHumans", 0)) else ("locked" if bool(g.get("locked", false)) else "open")
		out.append({"kind": kind, "g": g, "mine": false})
	var needle := q.strip_edges().to_lower()
	return out.filter(func(e):
		var ok: bool
		match filter:
			"open":
				ok = e.kind == "open"
			"playing":
				ok = e.kind in ["turn", "mine_play", "playing"]
			"hidden":
				ok = e.kind == "locked" or (e.mine and e.kind != "over" and bool(e.g.get("locked", false)))
			"over":
				ok = e.kind == "over"
			_:
				ok = e.kind != "over"
		if not ok:
			return false
		if needle == "":
			return true
		return _room_title(e.g).to_lower().contains(needle) or str(e.g.get("host", "")).to_lower().contains(needle))


static func _mine_rank(kind: String) -> int:
	return {"turn": 0, "mine_play": 1, "mine_lobby": 2, "over": 3}.get(kind, 4)


## /api/games gives the seats, /api/rooms only how many
static func _seat_count(g: Dictionary) -> int:
	var s = g.get("seats", [])
	return s.size() if s is Array else int(s)


## The room's name, else its host's name (my games from an older server: the map)
func _room_title(g: Dictionary) -> String:
	var n := str(g.get("settings", {}).get("name", ""))
	if n == "" and g.get("name") is String:
		n = str(g.get("name"))
	if n != "":
		return n
	var host := str(g.get("host", ""))
	if host != "" and host != "?":
		return I18n.t("{name} otağı", {"name": host})
	var labels := _map_labels(g.get("settings", {}))
	var head := " · ".join(PackedStringArray([str(labels[0]), str(labels[1])].filter(func(x): return x != "")))
	return head if head != "" else I18n.t("Adsız oyun")


func _entry_row(e: Dictionary) -> PanelContainer:
	var g: Dictionary = e.g
	var labels := _map_labels(g.get("settings", {}))
	var map_line := " · ".join(PackedStringArray([str(labels[0]), str(labels[1])].filter(func(x): return x != "")))
	var bits: Array = []
	var action := ""
	var cb := Callable()
	var main := false
	match e.kind:
		"turn", "mine_play", "mine_lobby", "over":
			bits = [_status(g), map_line]
			action = "Nəticələr" if e.kind == "over" else ("Davam et" if e.kind != "mine_lobby" else "Otağa daxil ol")
			cb = func(): open_game(g)
			main = e.kind == "turn"
		"open":
			bits = [I18n.t("Oyunçular gözlənilir"), map_line]
			action = "Qoşul"
			cb = func(): _join_code(str(g.get("code", "")))
		"locked":
			bits = [I18n.t("Şifrəli otaq"), map_line]
			action = "Qoşul"
			var gid := str(g.get("id", ""))
			cb = func():
				unlock_id = "" if unlock_id == gid else gid
				unlock_error = ""
				_fill_list()
				if unlock_id != "" and _pass_edit != null:
					_pass_edit.grab_focus.call_deferred()
		"full":
			bits = [I18n.t("Otaq doludur"), map_line]
			action = "Dolu"
		"playing":
			bits = [I18n.t("Tur {n} · davam edir", {"n": g.get("round", 1)}), map_line]
			action = "Başlayıb"
	var active := cb.is_valid()
	if not active:
		cb = func(): pass
	var row := _row(_room_title(g), " · ".join(PackedStringArray(bits.filter(func(x): return str(x) != ""))), g, action, cb, main)
	if not active:
		var b := row.find_child("Action", true, false) as Button
		if b != null:
			b.disabled = true
			b.modulate = Color(1, 1, 1, 0.55)
	if bool(g.get("locked", false)) and e.kind != "over":
		var h := row.get_child(0) as HBoxContainer
		var lock := TextureRect.new()
		lock.name = "Lock"
		lock.texture = UiKit.art("yt_i_lock")
		lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lock.custom_minimum_size = Vector2(22, 28) * _u
		lock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lock.tooltip_text = I18n.t("Şifrəli otaq")
		h.add_child(lock)
		h.move_child(lock, 0)
	return row


## Under a hidden room: its password and "Aç" (the right password gives the room's code, then the usual join)
func _unlock_row(g: Dictionary) -> Control:
	var p := PanelContainer.new()
	p.name = "UnlockRow"
	p.add_theme_stylebox_override("panel", Yurt.plate_box(12.0 * _u))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(6 * _u))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(10 * _u))
	var pf := Yurt.field("", I18n.t("Otaq şifrəsi"), "", "lock", true, 50.0 * _u)
	pf[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pass_edit = pf[1]
	_pass_edit.name = "RoomPassword"
	_pass_edit.max_length = 32
	var gid := str(g.get("id", ""))
	_pass_edit.text_submitted.connect(func(_t): _unlock(gid))
	h.add_child(pf[0])
	var go := Yurt.gold_button(I18n.upper(I18n.t("Aç")), func(): _unlock(gid), true, 50.0 * _u)
	go.name = "Unlock"
	go.custom_minimum_size.x = 120.0 * _u
	h.add_child(go)
	v.add_child(h)
	if unlock_error != "":
		var el := _text(unlock_error, 16, Color("ff8a80"))
		el.name = "UnlockError"
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(el)
	p.add_child(v)
	return p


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
	var seats := _text("%d / %d" % [_seat_count(g), int(settings.get("maxHumans", 0))], 17, CREAM)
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
		if _seat_count(g) > _seat_count(best):
			best = g
	_join_code(str(best.get("code", "")))


func _unlock(gid: String) -> void:
	if _pass_edit == null or not is_instance_valid(_pass_edit):
		return
	var pw := _pass_edit.text
	if pw == "":
		unlock_error = I18n.t("Otaq şifrəsini yaz")
		_fill_list()
		return
	var r: Dictionary = await Net.call_api("POST", "/api/rooms/%s/unlock" % gid, {"password": pw})
	if not is_inside_tree():
		return
	if not r.ok:
		unlock_error = r.error
		_fill_list()
		if _pass_edit != null:
			_pass_edit.grab_focus.call_deferred()
		return
	unlock_id = ""
	unlock_error = ""
	_join_code(str(r.data.get("code", "")))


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
