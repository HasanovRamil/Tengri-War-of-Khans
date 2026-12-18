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
static var games_open := true ## keep the personal game list expanded
static var game_filter := "all"


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_meta("keep_scroll", true)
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
	var parts := UiKit.nav_page(self, "online", I18n.t("Onlayn"), func(): App.go("home"))
	var body: VBoxContainer = parts[0]
	var wide := UiKit.is_wide(self)
	body.add_theme_constant_override("separation", 16)

	# Who is logged in, friends and the bell (invitations + friend requests)
	var profile := PanelContainer.new()
	var pbox := UiKit.box(Color("24180f"), 18, Color("d4af37"))
	pbox.content_margin_top = 12
	pbox.content_margin_bottom = 12
	profile.add_theme_stylebox_override("panel", pbox)
	body.add_child(profile)
	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 16)
	profile.add_child(ph)
	ph.add_child(UiKit.round_face(Profile.face_texture(), 84.0 if wide else 70.0))
	var who := VBoxContainer.new()
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.alignment = BoxContainer.ALIGNMENT_CENTER
	who.add_theme_constant_override("separation", 2)
	var nm := UiKit.title(Net.user_name, 28 if wide else 24, Color("f3dfb5"))
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	who.add_child(nm)
	who.add_child(UiKit.label("● " + I18n.t("Onlayn"), 17, UiKit.OK, true))
	ph.add_child(who)
	ph.add_child(_icon_button("m_people", I18n.t("Dostlar") if wide else "", func(): App.go("friends")))
	ph.add_child(_bell())

	# Main create action
	var create := UiKit.menu_button(UiKit.art("m_swords"), "+ " + I18n.t("Oyun yarat"), func(): Setup.mode = "create"; App.go("setup"), true)
	create.custom_minimum_size.y = 92 if wide else 80
	create.disabled = not Store.can_play_online()
	body.add_child(create)
	if not Store.can_play_online():
		var lock := PanelContainer.new()
		lock.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL2, 14, UiKit.GOLD))
		var lv := VBoxContainer.new()
		lock.add_child(lv)
		lv.add_child(UiKit.label("🔒 " + I18n.t("Onlayn oynamaq üçün ən azı bir hökmdar al"), 18, UiKit.GOLD, true))
		lv.add_child(UiKit.button("🛒 " + I18n.t("Hökmdarlara bax"), func(): StoreScreen.return_to_scene = "online"; App.go("store"), "main"))
		body.add_child(lock)

	# Join by code and the open lobby, side by side in a wide window
	var access: BoxContainer = HBoxContainer.new() if wide else VBoxContainer.new()
	access.add_theme_constant_override("separation", 16)
	body.add_child(access)

	var join_card := _section_card("🔗  " + I18n.t("Otaq kodu ilə qoşul"))
	join_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var jv: VBoxContainer = join_card.get_meta("content")
	var jr := HBoxContainer.new()
	jr.add_theme_constant_override("separation", 10)
	_code_edit = UiKit.input(I18n.t("Otaq kodunu daxil et…"), code)
	_code_edit.max_length = 6
	_code_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_edit.add_theme_font_size_override("font_size", 21)
	jr.add_child(_code_edit)
	var join := UiKit.button("⇥  " + I18n.t("Qoşul"), _join)
	join.custom_minimum_size.x = 150
	jr.add_child(join)
	_code_edit.text_submitted.connect(func(_t): _join())
	jv.add_child(jr)
	access.add_child(join_card)

	var open_card := _section_card("🌍  " + I18n.t("Açıq oyunlar") + ("  (%d)" % open_games.size() if open_games.size() else ""))
	open_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ov: VBoxContainer = open_card.get_meta("content")
	if open_games.is_empty():
		var none := UiKit.label(I18n.t("Hal-hazırda açıq oyun yoxdur."), 17, UiKit.DIM)
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		none.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		none.size_flags_vertical = Control.SIZE_EXPAND_FILL
		ov.add_child(none)
	else:
		for g in open_games.slice(0, 3):
			ov.add_child(_open_row(g))
	if open_games.size() > 3:
		ov.add_child(UiKit.label(I18n.t("və daha {n} oyun…", {"n": open_games.size() - 3}), 14, UiKit.DIM))
	access.add_child(open_card)

	# My games with quick filters (on one row with the title in a wide window)
	var title_row: BoxContainer = HBoxContainer.new() if wide else VBoxContainer.new()
	title_row.add_theme_constant_override("separation", 12)
	body.add_child(title_row)
	var gt := UiKit.title("🎮  " + I18n.t("Oyunlarım") + " (%d)" % games.size(), 28, UiKit.GOLD)
	gt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_row.add_child(gt)
	var filters := HFlowContainer.new()
	filters.add_theme_constant_override("h_separation", 8)
	filters.add_theme_constant_override("v_separation", 8)
	filters.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if wide:
		filters.alignment = FlowContainer.ALIGNMENT_END
	title_row.add_child(filters)
	var counts := {"all": games.size(), "playing": 0, "lobby": 0, "over": 0}
	for g in games:
		var st := str(g.get("status", ""))
		if counts.has(st):
			counts[st] += 1
	for spec in [["all", "Hamısı"], ["playing", "Davam edən"], ["lobby", "Gözləyən"], ["over", "Tamamlanan"]]:
		var key: String = spec[0]
		var label_text := I18n.t(spec[1]) + ("" if key == "all" else " (%d)" % int(counts[key]))
		filters.add_child(_pill(label_text, game_filter == key, func(): game_filter = key; _build()))
	var filtered: Array = []
	for g in games:
		if game_filter == "all" or str(g.get("status", "")) == game_filter:
			filtered.append(g)
	if filtered.is_empty() and not loading:
		body.add_child(UiKit.label(I18n.t("Bu bölmədə hələ oyun yoxdur."), 18, UiKit.DIM))
	for g in filtered:
		body.add_child(_game_row(g, wide))
	if loading and games.is_empty():
		body.add_child(UiKit.label("⟳  " + I18n.t("Yüklənir…"), 18, UiKit.DIM))
	if error != "":
		body.add_child(UiKit.label(error, 18, Color("ff8a80"), true))


## A label that keeps its text on one line (a wrapping label in a row gets no width)
func _nowrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l


## A navy button with a gold menu icon and optional text ("Dostlar")
func _icon_button(icon: String, text: String, cb: Callable) -> Button:
	var b := UiKit.button(text, cb, "second")
	b.icon = UiKit.art(icon)
	b.add_theme_constant_override("icon_max_width", 34)
	b.add_theme_constant_override("h_separation", 10)
	b.custom_minimum_size = Vector2(64 if text == "" else 0, 64)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


## The bell: friend requests and game invitations, with a red count
func _bell() -> Control:
	var b := UiKit.button("🔔", func(): App.go("friends"), "second")
	b.name = "Bell"
	b.custom_minimum_size = Vector2(64, 64)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if alerts > 0:
		var dot := PanelContainer.new()
		var ds := UiKit.box(UiKit.DANGER, 11)
		ds.content_margin_left = 7
		ds.content_margin_right = 7
		ds.content_margin_top = 0
		ds.content_margin_bottom = 0
		dot.add_theme_stylebox_override("panel", ds)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var n := UiKit.label(str(alerts), 14, Color.WHITE, true)
		n.autowrap_mode = TextServer.AUTOWRAP_OFF
		dot.add_child(n)
		dot.position = Vector2(42, -8)
		b.add_child(dot)
	return b


## A rounded filter tab (gold when on)
func _pill(text: String, on: bool, cb: Callable) -> Button:
	var b := UiKit.button(text, cb, "tab_on" if on else "second")
	b.custom_minimum_size = Vector2(0, 48)
	b.add_theme_font_size_override("font_size", 18)
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb: StyleBoxFlat = b.get_theme_stylebox(st).duplicate()
		sb.set_corner_radius_all(24)
		sb.content_margin_left = 20
		sb.content_margin_right = 20
		b.add_theme_stylebox_override(st, sb)
	return b


func _section_card(title_text: String) -> PanelContainer:
	var card := PanelContainer.new()
	var sb := UiKit.box(Color("21170f"), 16, Color("a77a35"))
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 16
	sb.content_margin_bottom = 18
	card.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	card.add_child(v)
	v.add_child(UiKit.title(title_text, 25, UiKit.TEXT))
	card.set_meta("content", v)
	return card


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


## The map of a game as a small rounded picture
func _map_thumb(settings: Dictionary, seed_text: String, size: Vector2) -> Control:
	var n := 16
	for m in Data.game.mapSizes:
		if m.id == settings.get("sizeId"):
			n = int(m.size)
	var holder := Panel.new()
	holder.custom_minimum_size = size
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var bg := UiKit.box(Color("342414"), 12, Color("d4af37"))
	holder.add_theme_stylebox_override("panel", bg)
	var pic := TextureRect.new()
	pic.texture = UiKit.map_preview(str(settings.get("mapType", "pangea")), n, absi(hash(seed_text)) % 100000)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(pic)
	var ring := Panel.new()
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rs := UiKit.box(Color(0, 0, 0, 0), 12, Color("d4af37"))
	rs.set_border_width_all(2)
	ring.add_theme_stylebox_override("panel", rs)
	holder.add_child(ring)
	return holder


func _game_row(g: Dictionary, wide := true) -> Control:
	var settings: Dictionary = g.get("settings", {})
	var labels := _map_labels(settings)
	var is_turn := bool(g.get("yourTurn", false))
	var status := str(g.get("status", ""))
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := UiKit.box(Color("24190f"), 16, Color("e0b84f") if is_turn else Color("8a642f"))
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	card.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18 if wide else 12)
	card.add_child(row)
	row.add_child(_map_thumb(settings, str(g.get("id", "")), Vector2(120, 78) if wide else Vector2(92, 64)))

	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.alignment = BoxContainer.ALIGNMENT_CENTER
	details.add_theme_constant_override("separation", 6)
	row.add_child(details)
	var head := " · ".join(PackedStringArray([str(labels[0]), str(labels[1])].filter(func(x): return x != "")))
	var t := UiKit.title(head if head != "" else I18n.t("Adsız oyun"), 24 if wide else 20, Color("f3dfb5"))
	t.clip_text = true
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	details.add_child(t)
	var status_row := HFlowContainer.new()
	status_row.add_theme_constant_override("h_separation", 24)
	status_row.add_theme_constant_override("v_separation", 3)
	details.add_child(status_row)
	status_row.add_child(_nowrap(UiKit.label("👥  %d / %d" % [g.get("seats", []).size(), int(settings.get("maxHumans", 0))], 17, UiKit.TEXT)))
	var st_col := Color("f0c96a") if is_turn else (Color("9cc58a") if status == "over" else Color("d1b995"))
	var st_icon := "✔" if status == "over" else "⌛"
	status_row.add_child(_nowrap(UiKit.label(st_icon + "  " + _status(g), 17, st_col, is_turn)))

	var action_text := "Nəticələr" if status == "over" else ("Davam et" if status != "lobby" else "Otağa daxil ol")
	var action_icon := "📊" if status == "over" else "▶"
	var action := UiKit.button(action_icon + "  " + I18n.t(action_text), func(): open_game(g), "main" if is_turn else "second")
	action.add_theme_font_size_override("font_size", 21 if wide else 18)
	action.custom_minimum_size = Vector2(220 if wide else 0, 60)
	action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not wide:
		# a phone: the button under the details, full width
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 10)
		card.remove_child(row)
		card.add_child(v)
		v.add_child(row)
		v.add_child(action)
	else:
		row.add_child(action)
	return card


## A public game in the open lobby: the map, its host and seats, then join with one tap.
func _open_row(g: Dictionary) -> Control:
	var settings: Dictionary = g.get("settings", {})
	var labels := _map_labels(settings)
	var card := PanelContainer.new()
	var sb := UiKit.box(Color("302012"), 12, Color("d4af37"))
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	row.add_child(_map_thumb(settings, str(g.get("id", "")), Vector2(66, 44)))
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 0)
	var head := UiKit.label("%s · %s" % [labels[1], str(g.get("host", ""))], 17, UiKit.TEXT, true)
	head.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.clip_text = true
	head.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(head)
	info.add_child(UiKit.label("%s · 👥 %d/%d" % [labels[0], g.get("seats", []).size(), int(settings.get("maxHumans", 0))], 14, UiKit.DIM))
	row.add_child(info)
	var join := UiKit.button(I18n.t("Qoşul"), func(): _join_code(str(g.get("code", ""))), "main")
	join.custom_minimum_size = Vector2(100, 48)
	join.add_theme_font_size_override("font_size", 18)
	join.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(join)
	return card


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
