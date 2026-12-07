extends Control
## Online home: who is logged in, "create a game", the open lobby (public games), join a private game by its 6-digit code,
## and my games (lobby → waiting room, playing → the map). Refreshes on the server's pings.

var games: Array = []
var open_games: Array = [] ## public games waiting for players (the open lobby)
var alerts := 0 ## game invitations + friend requests waiting
var error := ""
var loading := true
var code := ""
var _code_edit: LineEdit
var _poll := 0.0
static var games_open := false ## "my games" list unfolded (kept while the app runs)


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if not Net.logged_in():
		App.go.call_deferred("account")
		return
	Net.game_changed.connect(func(_id): refresh())
	Net.friends_changed.connect(refresh)
	_build()
	refresh()


func _process(delta: float) -> void:
	_poll -= delta
	if _poll <= 0.0:
		_poll = 20.0
		if not loading:
			refresh()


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
		games = r.data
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
	_build()


func _build() -> void:
	if _code_edit != null:
		code = _code_edit.text
	var parts := UiKit.page(self, I18n.t("Online"), func(): App.go("home"))
	var body: VBoxContainer = parts[0]
	var row := HBoxContainer.new()
	var hello := UiKit.label("👋 " + Net.user_name, 24, UiKit.TEXT, true)
	hello.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(hello)
	var fr := UiKit.button("👥 " + I18n.t("Dostlar") + (" (%d)" % alerts if alerts else ""), func(): App.go("friends"), "main" if alerts else "second")
	fr.custom_minimum_size = Vector2(0, 52)
	row.add_child(fr)
	var pr := UiKit.button("👤", func(): Profile.return_to_scene = "online"; App.go("profile"))
	pr.custom_minimum_size = Vector2(60, 52)
	row.add_child(pr)
	body.add_child(row)
	# online play opens after one ruler is bought (or gifted); the free level-1 rulers don't count
	if not Store.can_play_online():
		var lock := PanelContainer.new()
		lock.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL2, 14, UiKit.GOLD))
		var lv := VBoxContainer.new()
		lv.add_theme_constant_override("separation", 8)
		lock.add_child(lv)
		lv.add_child(UiKit.label("🔒 " + I18n.t("Onlayn oynamaq üçün ən azı bir hökmdar al"), 22, UiKit.GOLD, true))
		lv.add_child(UiKit.label(I18n.t("Bir dəfə istənilən hökmdarı alandan sonra onlayn rejim həmişəlik açılır — istədiyin qədər oynaya bilərsən."), 18, UiKit.TEXT))
		lv.add_child(UiKit.button("🛒 " + I18n.t("Hökmdarlara bax"), func(): StoreScreen.return_to_scene = "online"; App.go("store"), "main"))
		body.add_child(lock)
	body.add_child(UiKit.button("➕ " + I18n.t("Oyun yarat"), func(): Setup.mode = "create"; App.go("setup"), "main", Store.can_play_online()))

	body.add_child(UiKit.title("🌍 " + I18n.t("Açıq oyunlar"), 26, UiKit.TEXT))
	if open_games.is_empty() and not loading:
		body.add_child(UiKit.label(I18n.t("İndi açıq oyun yoxdur — özün yarat."), 20, UiKit.DIM))
	for g in open_games:
		body.add_child(_open_row(g))

	body.add_child(UiKit.title("🔒 " + I18n.t("Otaq kodu ilə qoşul"), 26, UiKit.TEXT))
	var jr := HBoxContainer.new()
	jr.add_theme_constant_override("separation", 8)
	_code_edit = UiKit.input("123456", code)
	_code_edit.max_length = 6
	_code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	jr.add_child(_code_edit)
	var join := UiKit.button(I18n.t("Qoşul"), _join, "main")
	join.custom_minimum_size.x = 140
	jr.add_child(join)
	_code_edit.text_submitted.connect(func(_t): _join())
	body.add_child(jr)

	# my games: one folded row; tap to show the list
	var turns := 0
	for g in games:
		if g.yourTurn:
			turns += 1
	var head := "%s  %s (%d)" % ["▾" if games_open else "▸", I18n.t("Oyunlarım"), games.size()]
	if turns:
		head += "   ⚔️ %d" % turns
	var hb := UiKit.button(head, func(): games_open = not games_open; _build(), "main" if turns and not games_open else "second")
	hb.alignment = HORIZONTAL_ALIGNMENT_LEFT
	hb.custom_minimum_size = Vector2(0, 60)
	body.add_child(hb)
	if games_open:
		if games.is_empty() and not loading:
			body.add_child(UiKit.label(I18n.t("Hələ oyun yoxdur."), 20, UiKit.DIM))
		for g in games:
			body.add_child(_game_row(g))
	if loading:
		body.add_child(UiKit.label(I18n.t("Yüklənir…"), 20, UiKit.DIM))
	if error != "":
		body.add_child(UiKit.label(error, 20, Color("ff8a80"), true))


func _status(g: Dictionary) -> String:
	if g.status == "lobby":
		return I18n.t("Oyunçular gözlənilir")
	if g.status == "over":
		return I18n.t("Bitib")
	if g.yourTurn:
		return "⚔️ " + I18n.t("Sənin növbən!")
	return I18n.t("Tur {n} · rəqiblər oynayır", {"n": g.get("round", 1)})


func _game_row(g: Dictionary) -> Control:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 92)
	var sb := UiKit.box(UiKit.PANEL, 16, UiKit.GOLD if g.yourTurn else Color(0, 0, 0, 0))
	if g.yourTurn:
		sb.set_border_width_all(2)
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, sb)
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 12
	h.offset_right = -12
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 12)
	b.add_child(h)
	for s in g.seats:
		if s.isYou:
			var fl := Home._flag(s.civId, 64)
			fl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(fl)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var names := PackedStringArray()
	for s in g.seats:
		names.append(s.name)
	for l in [UiKit.label(", ".join(names), 21, UiKit.TEXT, true), UiKit.label(_status(g), 18, UiKit.GOLD if g.yourTurn else UiKit.DIM, g.yourTurn)]:
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.clip_text = true
		v.add_child(l)
	var c := UiKit.label("#" + str(g.code), 18, UiKit.DIM)
	c.autowrap_mode = TextServer.AUTOWRAP_OFF
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(c)
	b.pressed.connect(func(): open_game(g))
	return b


## A public game in the open lobby: host, seats, map; tapping it goes to choosing a state, then joins
func _open_row(g: Dictionary) -> Control:
	var st: Dictionary = g.settings
	var sz := ""
	for m in Data.game.mapSizes:
		if m.id == st.sizeId:
			sz = I18n.t(m.name)
	var line := "%s · %d/%d · %s" % [str(g.host), g.seats.size(), int(st.maxHumans), sz]
	var sub := Net.turn_time_label(int(st.turnSeconds))
	if int(st.aiCount) > 0:
		sub += " · " + I18n.t("{n} kompüter", {"n": st.aiCount})
	var b := UiKit.button("%s\\n%s" % [line, sub], func(): _join_code(str(g.code)))
	b.custom_minimum_size = Vector2(0, 80)
	b.clip_text = true
	return b


func open_game(g: Dictionary) -> void:
	if g.status == "lobby":
		Lobby.game_id = g.id
		App.go("lobby")
	else:
		App.open_online(g.id)


func _join() -> void:
	code = _code_edit.text.strip_edges()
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
