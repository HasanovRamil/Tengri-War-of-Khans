extends Control
## The online screen, in the look of ui/tg.gd: how many play now, the friends and who is logged in; "Sürətli
## oyun" (join the fullest open game, or create an open one when there is none), "Otaq qur" (the setup screen)
## and "Kodla qoşul" (a 6-digit room code); then one games list: my games and every room others can see (open,
## hidden with a lock and a password, full, being played), a search by the room's or the host's name and the
## filters Hamısı / Açıq / Gizli (finished games are on the profile); the friends who are online (an invitation
## creates a room and invites them to it) and the day's missions from the account.
## A PC window: the three cards side by side, under them the list and, at its right, the friends and the missions.

const Tg := preload("res://scripts/ui/tg.gd")
const RED := Color("ffa08c")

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
static var game_filter := "all" ## all, open, hidden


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
	var parts := Tg.page(self, I18n.t("Onlayn oyun"), func(): App.go("home"), {"bar": false, "page": "online"})
	_built_for = size
	_u = parts.u
	_wide = parts.wide
	var body: VBoxContainer = parts.body
	body.add_child(_status_row())
	var can := Store.can_play_online()
	var cards := _cards(can)
	if _wide:
		var top := _h(8)
		for c in cards:
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			top.add_child(c)
		body.add_child(top)
	else:
		body.add_child(cards[0])
		var two := _h(8)
		for c in [cards[1], cards[2]]:
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			two.add_child(c)
		body.add_child(two)
	if error != "":
		var el := _t(error, 17, RED)
		el.name = "Error"
		el.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(el)
	var main := body
	var side := body
	if _wide:
		var row := _h(16)
		body.add_child(row)
		main = _v(8)
		main.size_flags_stretch_ratio = 1.7
		side = _v(8)
		row.add_child(main)
		row.add_child(side)
	main.add_child(_games_box())
	side.add_child(_friends_box())
	var m := _missions()
	if m != null:
		side.add_child(m)


# ---------- the parts ----------


func _t(text: String, px: float, color := Tg.TEXT, wrap := true, font := Tg.BOLD) -> Label:
	var l := Tg.words(text, px * _u, color, wrap, font)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not wrap:
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return l


func _v(sep := 6.0) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(sep * _u))
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	return v


func _h(sep := 8.0) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(sep * _u))
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	return h


## "● 12 oyunçu onlayn" at the left; the friends (with how many invitations and requests wait) and
## who is logged in (the profile) at the right
func _status_row() -> Control:
	var h := _h(6)
	var dot := Control.new()
	dot.custom_minimum_size = Vector2(10, 10) * _u
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.draw.connect(func(): dot.draw_circle(dot.size / 2.0, dot.size.x / 2.0, Color("8fe05a"), true, -1.0, true))
	h.add_child(dot)
	var n := Home.online_players
	h.add_child(_t(I18n.t("{n} oyunçu onlayn", {"n": n}) if n >= 0 else I18n.t("Onlayn"), 16, Tg.ONLINE))
	var bell := Tg.flat(I18n.t("Dostlar") + (" (%d)" % alerts if alerts > 0 else ""), "", func(): App.go("friends"), _u)
	bell.name = "Bell"
	bell.tooltip_text = I18n.t("Dostlar")
	if alerts > 0:
		for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			bell.add_theme_color_override(st, Tg.LIGHT_GOLD)
	h.add_child(bell)
	var who := Tg.flat(Net.user_name if Net.user_name != "" else I18n.t("Profil"), "tg_i_user", func():
		Profile.return_to_scene = "online"
		App.go("profile"), _u)
	who.name = "Status"
	who.tooltip_text = I18n.t("Profil")
	# a long name ends in "…", so the row stays on the screen
	var most := (200.0 if _wide else 132.0) * _u
	if who.get_combined_minimum_size().x > most:
		who.clip_text = true
		who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		who.custom_minimum_size.x = most
	h.add_child(who)
	return h


## The three cards: Sürətli oyun (its button is the page's gold one), Otaq qur, Kodla qoşul
func _cards(can: bool) -> Array:
	var quick_text := "Oyun axtar" if not open_games.is_empty() else "Açıq oyun yarat"
	var quick_sub := "Açıq oyunlardan birinə dərhal qoşul" if not open_games.is_empty() else "Açıq oyun yoxdur: öz açıq oyununu yarat, başqaları qoşulsun"
	if not can:
		quick_text = "Hökmdarlara bax"
		quick_sub = "Onlayn oynamaq üçün ən azı bir hökmdar al"
	var quick := Tg.fit(Tg.button(I18n.t(quick_text), _quick if can else _to_store, true, _u, 60.0, true, "", 22.0), 138.0, _u)
	quick.name = "QuickGame"
	quick.custom_minimum_size.x = 172.0 * _u
	quick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var create := Tg.button(I18n.t("Qur"), func(): Setup.mode = "create"; App.go("setup"), false, _u, 46.0, can, "", 19.0)
	create.name = "CreateRoom"
	create.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_edit = Tg.field(_u, "000000")
	_code_edit.name = "CodeEdit"
	_code_edit.tooltip_text = I18n.t("Otaq kodunu daxil et…")
	_code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_edit.text = code
	_code_edit.max_length = 6
	_code_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_code_edit.text_submitted.connect(func(_x): _join())
	if not _wide:
		# room for the paste sign in the narrow field
		_code_edit.alignment = HORIZONTAL_ALIGNMENT_LEFT
		for st in ["normal", "focus", "read_only"]:
			_code_edit.get_theme_stylebox(st).content_margin_left = 9.0 * _u
			_code_edit.get_theme_stylebox(st).content_margin_right = 6.0 * _u
	Tg.paste_sign(_code_edit, _u, "\\d{6}", 32.0)
	var join := Tg.metal(null, Rect2(0, 0, 50.0 * _u, 46.0 * _u), false, _u, _join)
	join.name = "JoinRoom"
	join.custom_minimum_size = Vector2(50, 46) * _u
	join.tooltip_text = I18n.t("Qoşul")
	var arrow := Tg.sign_of("arrow", 20.0, Tg.TEXT, _u)
	arrow.position = Vector2(15, 11) * _u
	arrow.size = arrow.custom_minimum_size
	join.add_child(arrow)
	if not can:
		join.disabled = true
		join.modulate = Color(1, 1, 1, 0.5)
	return [_card("Sürətli oyun", quick_sub, [quick], not _wide), _card("Otaq qur", "Öz otağını qur və dostlarını dəvət et", [create]),
		_card("Kodla qoşul", "Dostunun otağına onun kodu ilə qoşul", [_code_edit, join])]


## One card: the title, a line, the controls under them (or, side = true, at their right)
func _card(title: String, sub: String, controls: Array, side := false) -> PanelContainer:
	var p := Tg.plate(Tg.PANEL, Vector2(14, 10) * _u)
	var words := _v(2)
	words.add_child(_t(I18n.t(title), 22 if side else 20, Tg.TEXT, true, Tg.TITLE))
	var l := _t(I18n.t(sub), 15, Tg.MUTED, true, Tg.BODY)
	words.add_child(l)
	if side:
		var h := _h(10)
		words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(words)
		h.add_child(controls[0])
		p.add_child(h)
		return p
	var v := _v(8)
	p.add_child(v)
	l.size_flags_vertical = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	words.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(words)
	var row := _h(6)
	for c in controls:
		row.add_child(c)
		if controls.size() == 1:
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(row)
	return p


## A section: its title, then the rows
func _section(title: String, extra: Control = null) -> VBoxContainer:
	var v := _v(8)
	var head := _h(8)
	head.custom_minimum_size.y = 40.0 * _u
	head.add_child(_t(title, 21, Tg.TEXT, true, Tg.TITLE))
	if extra != null:
		head.add_child(extra)
	v.add_child(head)
	return v


## The games list: the search, the filters, then the rows (mine first, then the rooms of others)
func _games_box() -> Control:
	var again := Tg.tap(null, Rect2(), func(): refresh(); _build())
	again.name = "Refresh"
	again.tooltip_text = I18n.t("Yenilə")
	again.custom_minimum_size = Vector2(44, 44) * _u
	Tg.icon(again, "tg_i_refresh", Rect2(11.0 * _u, 11.0 * _u, 22.0 * _u, 22.0 * _u))
	var v := _section(I18n.t("Oyunlar"), again)
	v.name = "GamesBox"
	_search_edit = Tg.field(_u, I18n.t("Otaq adı və ya oyunçu axtar…"))
	_search_edit.text = search
	_search_edit.name = "SearchEdit"
	_search_edit.max_length = 24
	_search_edit.clear_button_enabled = true
	_search_edit.text_changed.connect(func(t: String):
		search = t
		_shown = PAGE
		_fill_list())
	v.add_child(_search_edit)
	if not game_filter in ["all", "open", "hidden"]:
		game_filter = "all"
	var items: Array = []
	for spec in [["all", "Hamısı"], ["open", "Açıq"], ["hidden", "Gizli"]]:
		var n := _entries(spec[0], "").size()
		items.append([spec[0], I18n.t(spec[1]) + (" %d" % n if n > 0 and spec[0] != "all" else "")])
	var tabs := Tg.pills(items, game_filter, func(id):
		game_filter = id
		_shown = PAGE
		unlock_id = ""
		_build(), _u)
	tabs.name = "Filters"
	v.add_child(tabs)
	_list_box = _v(5)
	_list_box.name = "GameList"
	v.add_child(_list_box)
	_fill_list()
	return v


## The rows of the chosen filter that match the search; a search keeps the keyboard open (only the rows change)
func _fill_list() -> void:
	if _list_box == null or not is_instance_valid(_list_box):
		return
	for c in _list_box.get_children():
		_list_box.remove_child(c)
		c.queue_free()
	var list := _entries(game_filter, search)
	if list.is_empty():
		var msg: String = "Yüklənir…" if loading and games.is_empty() and rooms.is_empty() else ("Bu adla otaq tapılmadı." if search.strip_edges() != "" else {"all": "Hal-hazırda oyun yoxdur: öz otağını qur.", "open": "Hal-hazırda açıq oyun yoxdur.", "hidden": "Gizli otaq yoxdur."}.get(game_filter, "Bu bölmədə hələ oyun yoxdur."))
		var none := _t(I18n.t(msg), 17, Tg.MUTED, true, Tg.BODY)
		none.name = "NoGames"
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
		var more := Tg.button(I18n.t("Daha çox göstər ({n})", {"n": list.size() - _shown}), func():
			_shown += PAGE
			_fill_list(), false, _u, 46.0, true, "", 17.0)
		more.name = "ShowMore"
		_list_box.add_child(more)


## The list for one filter: [{kind, g, mine}], kind = turn (my turn), mine_play, mine_lobby,
## open, locked, full, playing. Mine first (my turn at the top), then the rooms of others as the server sorts them.
func _entries(filter: String, q: String) -> Array:
	var out: Array = []
	var mine_ids := {}
	for g in games:
		mine_ids[str(g.get("id", ""))] = true
		var st := str(g.get("status", ""))
		# finished games are on the profile («Bitmiş oyunlarım»), not here
		if st == "over":
			continue
		var kind := "mine_lobby" if st == "lobby" else ("turn" if bool(g.get("yourTurn", false)) else "mine_play")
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
			"hidden":
				ok = e.kind == "locked" or (e.mine and bool(e.g.get("locked", false)))
			_:
				ok = true
		if not ok:
			return false
		if needle == "":
			return true
		return _room_title(e.g).to_lower().contains(needle) or str(e.g.get("host", "")).to_lower().contains(needle))


static func _mine_rank(kind: String) -> int:
	return {"turn": 0, "mine_play": 1, "mine_lobby": 2}.get(kind, 3)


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
		"turn", "mine_play", "mine_lobby":
			bits = [_status(g), map_line]
			action = "Davam et" if e.kind != "mine_lobby" else "Otağa daxil ol"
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
	return _row(_room_title(g), " · ".join(PackedStringArray(bits.filter(func(x): return str(x) != ""))), g, action, cb, main)


## Under a hidden room: its password and "Aç" (the right password gives the room's code, then the usual join)
func _unlock_row(g: Dictionary) -> Control:
	var p := PanelContainer.new()
	p.name = "UnlockRow"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Tg.TILE
	sb.border_color = Color("2c5e68")
	sb.set_border_width_all(maxi(1, roundi(1.5 * _u)))
	sb.set_content_margin_all(9.0 * _u)
	p.add_theme_stylebox_override("panel", sb)
	var v := _v(6)
	p.add_child(v)
	var h := _h(8)
	v.add_child(h)
	var pf := Tg.named_field("", I18n.t("Otaq şifrəsi"), "", _u, true)
	pf[0].get_child(0).hide()
	_pass_edit = pf[1]
	_pass_edit.name = "RoomPassword"
	_pass_edit.max_length = 32
	var gid := str(g.get("id", ""))
	_pass_edit.text_submitted.connect(func(_x): _unlock(gid))
	h.add_child(pf[0])
	var go := Tg.button(I18n.t("Aç"), func(): _unlock(gid), false, _u, 46.0, true, "", 18.0)
	go.name = "Unlock"
	go.custom_minimum_size.x = 96.0 * _u
	h.add_child(go)
	if unlock_error != "":
		var el := _t(unlock_error, 16, RED)
		el.name = "UnlockError"
		v.add_child(el)
	return p


## One row: the title and a line, the seats and a button; the player's turn is lit, a room nobody can enter dim
func _row(title: String, line: String, g: Dictionary, action: String, cb: Callable, main: bool) -> PanelContainer:
	var p := Tg.plate(Color("1f626a") if main else Tg.PANEL, Vector2(12, 6) * _u)
	p.custom_minimum_size.y = 64.0 * _u
	var h := _h(9)
	p.add_child(h)
	if bool(g.get("locked", false)):
		var lock := Tg.pic(UiKit.art("tg_i_lock"), Vector2(20, 22) * _u)
		lock.name = "Lock"
		lock.tooltip_text = I18n.t("Şifrəli otaq")
		h.add_child(lock)
	var v := _v(0)
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.add_child(_t(title, 18, Tg.LIGHT_GOLD if main else Tg.TEXT, false, Tg.HEAVY))
	v.add_child(_t(line, 15, Tg.TEXT if main else Tg.MUTED, true, Tg.BODY))
	h.add_child(v)
	h.add_child(Tg.words("%d/%d" % [_seat_count(g), int(g.get("settings", {}).get("maxHumans", 0))], 17 * _u, Tg.TEXT, false, Tg.HEAVY))
	var b := Tg.fit(Tg.button(I18n.t(action), cb if cb.is_valid() else func(): pass, false, _u, 46.0, cb.is_valid(), "", 17.0), 76.0, _u)
	b.name = "Action"
	b.tooltip_text = I18n.t(action)
	b.custom_minimum_size.x = 106.0 * _u
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(b)
	return p


## The friends who are online; "Dəvət et" creates a room and invites them to it
func _friends_box() -> Control:
	var v := _section(I18n.t("Onlayn dostlar"))
	var on: Array = friends.filter(func(f): return bool(f.get("online", false)))
	if on.is_empty():
		var none := _t(I18n.t("İndi onlayn dost yoxdur") if not friends.is_empty() else I18n.t("Hələ dostun yoxdur"), 17, Tg.MUTED, true, Tg.BODY)
		none.name = "NoFriendsOnline"
		v.add_child(none)
	for f in on.slice(0, 6):
		var p := Tg.plate(Tg.PANEL, Vector2(8, 7) * _u)
		var h := _h(10)
		p.add_child(h)
		# a friend has no picture of their own
		var face := Tg.plate(Color("1f626a"), Vector2(9, 9) * _u)
		face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		face.add_child(Tg.pic(UiKit.art("tg_i_user"), Vector2(26, 26) * _u))
		h.add_child(face)
		var nv := _v(0)
		nv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		nv.add_child(_t(str(f.get("name", "?")), 18, Tg.TEXT, false, Tg.HEAVY))
		nv.add_child(_t(I18n.t("Onlayn"), 15, Tg.ONLINE, false))
		h.add_child(nv)
		var fid := str(f.get("id", ""))
		var inv := Tg.fit(Tg.button(I18n.t("Dəvət et"), func(): _invite(fid), false, _u, 46.0, Store.can_play_online(), "", 17.0), 84.0, _u)
		inv.name = "Invite"
		inv.custom_minimum_size.x = 112.0 * _u
		inv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(inv)
		v.add_child(p)
	return v


## The day's missions of the account (the server's): the words, how far, the Qut; done ones can be taken
func _missions() -> Control:
	var list: Array = Store.wallet.get("missions", [])
	if list.is_empty():
		return null
	var v := _section(I18n.t("Gündəlik tapşırıqlar"))
	v.name = "Missions"
	for m in list:
		var p := Tg.plate(Tg.PANEL, Vector2(12, 7) * _u)
		p.custom_minimum_size.y = 60.0 * _u
		var h := _h(12)
		p.add_child(h)
		var mv := _v(5)
		mv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(mv)
		var target := maxi(1, int(m.get("target", 1)))
		var prog := mini(target, int(m.get("progress", 0)))
		var line := _h(8)
		line.add_child(_t(I18n.t(str(m.get("text", ""))), 16))
		line.add_child(Tg.words("%d/%d" % [prog, target], 16 * _u, Tg.TEXT, false, Tg.HEAVY))
		mv.add_child(line)
		mv.add_child(Tg.progress(float(prog) / target, _u))
		var claimed := bool(m.get("claimed", false))
		var mid := str(m.get("id", ""))
		if prog >= target and not claimed:
			var take := Tg.button(I18n.t("Götür") + " +%d" % int(m.get("qut", 0)), func(): _claim_mission(mid), false, _u, 46.0, true, "", 17.0)
			take.name = "Mission_" + mid
			take.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(take)
		elif claimed:
			h.add_child(Tg.sign_of("check", 22.0, Tg.ONLINE, _u))
		else:
			h.add_child(Tg.words("+%d Qut" % int(m.get("qut", 0)), 17 * _u, Tg.LIGHT_GOLD, false, Tg.HEAVY))
		v.add_child(p)
	return v


func _claim_mission(id: String) -> void:
	var r: Dictionary = await Store.wallet_act("mission", {"id": id})
	if not r.ok:
		error = r.error
	_build()


func _invite(friend_id: String) -> void:
	Setup.mode = "create"
	Setup.invite_after = [friend_id]
	App.go("setup")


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
