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
	if _code_edit != null and is_instance_valid(_code_edit):
		code = _code_edit.text
	var parts := UiKit.page(self, I18n.t("Online"), func(): App.go("home"))
	var body: VBoxContainer = parts[0]
	var wide := get_viewport_rect().size.x >= 900.0
	body.add_theme_constant_override("separation", 14)

	# Player identity and social shortcuts
	var profile := PanelContainer.new()
	profile.add_theme_stylebox_override("panel", UiKit.box(Color("151d3a"), 18, UiKit.GOLD))
	body.add_child(profile)
	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 12)
	profile.add_child(ph)
	var portrait := UiKit.art("m_profile")
	if portrait != null:
		var face := TextureRect.new()
		face.texture = portrait
		face.custom_minimum_size = Vector2(58, 58)
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ph.add_child(face)
	var who := VBoxContainer.new()
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.alignment = BoxContainer.ALIGNMENT_CENTER
	who.add_child(UiKit.title(Net.user_name, 23, UiKit.TEXT))
	who.add_child(UiKit.label("● " + I18n.t("Onlayn"), 15, UiKit.OK, true))
	ph.add_child(who)
	var fr := UiKit.button("♟  " + I18n.t("Dostlar") + (" · %d" % alerts if alerts else ""), func(): App.go("friends"), "second")
	fr.custom_minimum_size = Vector2(0, 52)
	ph.add_child(fr)
	var pr := UiKit.button("👤", func(): Profile.return_to_scene = "online"; App.go("profile"), "second")
	pr.custom_minimum_size = Vector2(58, 52)
	ph.add_child(pr)

	# Main create action
	var create := UiKit.menu_button(UiKit.art("m_swords"), I18n.t("Oyun yarat"), func(): Setup.mode = "create"; App.go("setup"), true)
	create.custom_minimum_size.y = 82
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

	# Open lobby and private room join
	var access: BoxContainer = HBoxContainer.new() if wide else VBoxContainer.new()
	access.add_theme_constant_override("separation", 12)
	body.add_child(access)
	var open_card := _section_card("🌍  " + I18n.t("Açıq oyunlar"))
	open_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ov: VBoxContainer = open_card.get_meta("content")
	ov.add_child(UiKit.label(I18n.t("Açıq oyun sayı: {n}", {"n": open_games.size()}), 15, UiKit.DIM))
	if open_games.is_empty():
		ov.add_child(UiKit.label(I18n.t("İndi açıq oyun yoxdur — öz oyununu yarat və dostlarını dəvət et."), 16, UiKit.DIM))
	else:
		for g in open_games.slice(0, 3):
			ov.add_child(_open_row(g))
	if open_games.size() > 3:
		ov.add_child(UiKit.label(I18n.t("və daha {n} oyun…", {"n": open_games.size() - 3}), 14, UiKit.DIM))
	access.add_child(open_card)

	var join_card := _section_card("🔗  " + I18n.t("Otaq kodu ilə qoşul"))
	join_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var jv: VBoxContainer = join_card.get_meta("content")
	jv.add_child(UiKit.label(I18n.t("Dostunun göndərdiyi 6 rəqəmli kodu daxil et."), 15, UiKit.DIM))
	var jr := HBoxContainer.new()
	jr.add_theme_constant_override("separation", 8)
	_code_edit = UiKit.input("123456", code)
	_code_edit.max_length = 6
	_code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	jr.add_child(_code_edit)
	var join := UiKit.button(I18n.t("Qoşul"), _join, "main")
	join.custom_minimum_size.x = 112
	jr.add_child(join)
	_code_edit.text_submitted.connect(func(_t): _join())
	jv.add_child(jr)
	access.add_child(join_card)

	# Personal matches with quick filters
	var title_row := HBoxContainer.new()
	title_row.add_child(UiKit.title("⚔  " + I18n.t("Oyunlarım") + " (%d)" % games.size(), 26, UiKit.TEXT))
	body.add_child(title_row)
	var filters := HFlowContainer.new()
	filters.add_theme_constant_override("h_separation", 7)
	filters.add_theme_constant_override("v_separation", 7)
	body.add_child(filters)
	var counts := {"all": games.size(), "playing": 0, "lobby": 0, "over": 0}
	for g in games:
		var st := str(g.get("status", ""))
		if counts.has(st):
			counts[st] += 1
	for spec in [["all", "Hamısı"], ["playing", "Davam edən"], ["lobby", "Gözləyən"], ["over", "Tamamlanan"]]:
		var key: String = spec[0]
		var label_text := I18n.t(spec[1]) + " (%d)" % int(counts[key])
		var fb := UiKit.button(label_text, func(): game_filter = key; _build(), "main" if game_filter == key else "second")
		fb.custom_minimum_size = Vector2(0, 46)
		filters.add_child(fb)
	var filtered: Array = []
	for g in games:
		if game_filter == "all" or str(g.get("status", "")) == game_filter:
			filtered.append(g)
	if filtered.is_empty() and not loading:
		body.add_child(UiKit.label(I18n.t("Bu bölmədə hələ oyun yoxdur."), 18, UiKit.DIM))
	for g in filtered:
		body.add_child(_game_row(g))
	if loading:
		body.add_child(UiKit.label("⟳  " + I18n.t("Yüklənir…"), 18, UiKit.DIM))
	if error != "":
		body.add_child(UiKit.label(error, 18, Color("ff8a80"), true))


func _section_card(title_text: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 16, UiKit.LINE))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	v.add_child(UiKit.title(title_text, 21, UiKit.TEXT))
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
		return I18n.t("Oyunçular gözlənilir")
	if g.status == "over":
		return I18n.t("Bitib")
	if g.yourTurn:
		return "⚔️ " + I18n.t("Sənin növbən!")
	return I18n.t("Tur {n} · rəqiblər oynayır", {"n": g.get("round", 1)})


func _game_row(g: Dictionary) -> Control:
	var settings: Dictionary = g.get("settings", {})
	var labels := _map_labels(settings)
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var is_turn := bool(g.get("yourTurn", false))
	card.add_theme_stylebox_override("panel", UiKit.box(Color("18213f"), 15, UiKit.GOLD if is_turn else UiKit.LINE))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)

	# State badge
	var badge: Control = null
	for seat in g.get("seats", []):
		if seat.get("isYou", false):
			badge = Home._flag(str(seat.get("civId", "gokturk")), 58)
			break
	if badge == null:
		badge = TextureRect.new()
		badge.custom_minimum_size = Vector2(58, 58)
		badge.texture = UiKit.art("m_swords")
	row.add_child(badge)

	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 3)
	row.add_child(details)
	var names := PackedStringArray()
	for seat in g.get("seats", []):
		names.append(str(seat.get("name", "")))
	var game_title := ", ".join(names) if not names.is_empty() else I18n.t("Adsız oyun")
	details.add_child(UiKit.label(game_title, 19, UiKit.TEXT, true))
	var map_line := " · ".join(PackedStringArray([str(labels[0]), str(labels[1])].filter(func(x): return x != "")))
	details.add_child(UiKit.label(map_line, 14, UiKit.DIM))
	var status_row := HFlowContainer.new()
	status_row.add_theme_constant_override("h_separation", 10)
	status_row.add_theme_constant_override("v_separation", 3)
	details.add_child(status_row)
	status_row.add_child(UiKit.label("♟ %d/%d" % [g.get("seats", []).size(), int(settings.get("maxHumans", 0))], 14, UiKit.TEXT))
	status_row.add_child(UiKit.label("⌛ " + _status(g), 14, UiKit.GOLD if is_turn else UiKit.DIM, is_turn))

	var action_text := "Nəticələr" if g.get("status") == "over" else ("Davam et" if g.get("status") != "lobby" else "Otağa daxil ol")
	var action := UiKit.button("▶  " + I18n.t(action_text), func(): open_game(g), "main" if is_turn or g.get("status") == "lobby" else "second")
	action.custom_minimum_size = Vector2(138, 52)
	row.add_child(action)
	return card


## A public game in the open lobby: show the map setup and occupancy, then join with one tap.
func _open_row(g: Dictionary) -> Control:
	var settings: Dictionary = g.get("settings", {})
	var labels := _map_labels(settings)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL2, 12, UiKit.LINE))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	var icon := TextureRect.new()
	icon.texture = UiKit.art("m_globe")
	icon.custom_minimum_size = Vector2(36, 36)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(icon)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(UiKit.label(str(g.get("host", "")), 16, UiKit.TEXT, true))
	info.add_child(UiKit.label("%s · %s · %d/%d" % [labels[0], labels[1], g.get("seats", []).size(), int(settings.get("maxHumans", 0))], 13, UiKit.DIM))
	row.add_child(info)
	var join := UiKit.button(I18n.t("Qoşul"), func(): _join_code(str(g.get("code", ""))), "main")
	join.custom_minimum_size = Vector2(90, 46)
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
