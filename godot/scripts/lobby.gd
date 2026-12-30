class_name Lobby
extends Control
## Waiting room, in the look of ui/tg.gd: the invite code, the game's settings and who has joined. In alliance mode
## everyone picks an alliance (or stays random). The host starts; the others' screens open the
## game by themselves when it starts.

const Report := preload("res://scripts/ui/report.gd")
const Tg := preload("res://scripts/ui/tg.gd")
const RED := Color("ffa08c")
const LIT := Color("1f626a")

static var game_id := ""

## the eye beside the room code hides it (dots) for a shared or streamed screen; kept until the app closes
static var code_hidden := false
var g := {}
var error := ""
var _poll := 0.0
var _gone := false
var _req := 0


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_meta("keep_scroll", true)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Net.game_changed.connect(func(id): if id == game_id: refresh())
	_build()
	refresh()


func _process(delta: float) -> void:
	_poll -= delta
	if _poll <= 0.0:
		_poll = 5.0
		refresh()


func refresh() -> void:
	if _gone:
		return
	_poll = 5.0
	_req += 1
	var my_req := _req
	var r: Dictionary = await Net.call_api("GET", "/api/games/" + game_id)
	if not is_inside_tree() or _gone or my_req != _req:
		return
	if not r.ok:
		error = r.error
		# the room is gone (closed after an hour without a start, or removed): stop asking, offer the way back
		if int(r.get("status", 0)) in [404, 410]:
			g = {}
			_gone = true
	else:
		g = r.data
		error = ""
		if g.status != "lobby":
			_gone = true
			App.open_online(game_id)
			return
	_build()

## whole minutes (at least 1) before a waiting room closes by itself, from the server's closesIn
static func minutes_left(room: Dictionary) -> int:
	return maxi(1, ceili(float(room.get("closesIn", 0)) / 60000.0))


func _size() -> Dictionary:
	for m in Data.game.mapSizes:
		if m.id == g.settings.sizeId:
			return m
	return Data.game.mapSizes[1]


func _name_of(list: Array, id) -> String:
	for x in list:
		if x.id == id:
			return I18n.t(x.name)
	return ""


## The room code as shown: spaced out, or dots while it is hidden
func _code_text(c: String) -> String:
	if code_hidden:
		return " ".join(PackedStringArray(Array("•".repeat(c.length()).split(""))))
	return " ".join(PackedStringArray(Array(c.split(""))))


## The quick messages of the room: no free text (people would swear), only these phrases and emoji.
## The server gets their index (server/index.ts LOBBY_PHRASES / LOBBY_EMOJI), so keep the order.
const PHRASES := ["Hazıra vur", "Salam", "Uğurlar", "Bir dəqiqə", "Yaxşı oyun"]
const EMOJI := ["👋", "👍", "😀", "😂", "😮", "😢", "🔥", "🤝"]
## the same signs in the game's own gold, in the same order
const EMOJI_ART := ["tg_e_wave", "tg_e_thumb", "tg_e_smile", "tg_e_laugh", "tg_e_wow", "tg_e_sad", "tg_i_flame", "tg_e_shake"]

var _u := 1.0
var _wide := false


func _build() -> void:
	var parts := Tg.page(self, I18n.t("Gözləmə otağı"), func(): App.go("online"), {"bar": false, "qut": false, "page": "lobby"})
	_u = parts.u
	_wide = parts.wide
	var body: VBoxContainer = parts.body
	if g.is_empty():
		var wait := _t(error if error != "" else I18n.t("Yüklənir…"), 18, RED if error != "" else Tg.MUTED)
		wait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(wait)
		if _gone and error != "":
			var foot := Tg.footer(self, Tg.MENU, _u, _wide, false)
			var back := Tg.button(I18n.t("Onlayn oyunlar"), func(): App.go("online"), true, _u, 60.0)
			back.custom_minimum_size.x = 340.0 * _u
			back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			foot.add_child(back)
		return
	var st: Dictionary = g.settings
	var left := body
	var side := body
	if _wide:
		var row := _h(16)
		body.add_child(row)
		left = _v(8)
		left.size_flags_stretch_ratio = 1.35
		side = _v(8)
		row.add_child(left)
		row.add_child(side)
	left.add_child(_code_row())
	left.add_child(_players_box(st))
	side.add_child(_settings_box(st))
	side.add_child(_talk_box())
	# a room nobody starts closes by itself after an hour
	if g.get("closesIn") != null:
		var note := _t(I18n.t("Oyun başlamasa, {m} dəqiqə sonra bağlanacaq", {"m": Lobby.minutes_left(g)}), 16, Tg.MUTED, true, Tg.BODY)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		side.add_child(note)
	_actions(st)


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


## A dark square to tap; the caller puts its sign in it
func _square(cb: Callable, tip: String) -> Button:
	var b := Tg.flat("", "", cb, _u, 46.0)
	b.tooltip_text = tip
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_stylebox_override("normal", UiKit.box(Tg.TILE, 0))
	return b


## The room code, large, with the copy button and the eye that hides it (•••) for a shared screen; under it who
## can see the room
func _code_row() -> Control:
	var p := Tg.plate(Tg.PANEL, Vector2(14, 9) * _u)
	var v := _v(5)
	p.add_child(v)
	var row := _h(6)
	v.add_child(row)
	var words := _v(0)
	row.add_child(words)
	words.add_child(_t(I18n.t("Otaq kodu"), 15, Tg.MUTED))
	var code := _t(_code_text(str(g.code)), 28, Tg.LIGHT_GOLD, false, Tg.HEAVY)
	code.name = "RoomCode"
	words.add_child(code)
	var copy := _square(func(): pass, I18n.t("Kodu kopyala"))
	copy.name = "CopyCode"
	var sheet := Tg.icon(copy, "tg_i_copy", Rect2(12.0 * _u, 12.0 * _u, 22.0 * _u, 22.0 * _u))
	var tick := Tg.sign_of("check", 22.0, Tg.ONLINE, _u)
	tick.position = Vector2(12, 12) * _u
	tick.size = tick.custom_minimum_size
	tick.hide()
	copy.add_child(tick)
	copy.pressed.connect(func():
		DisplayServer.clipboard_set(str(g.code))
		# a tick for a moment says it was copied
		tick.show()
		sheet.hide()
		# (the button's own tween: it goes with the button when the page is rebuilt or left)
		var tw := copy.create_tween()
		tw.tween_interval(1.2)
		tw.tween_callback(func():
			tick.hide()
			sheet.show()))
	row.add_child(copy)
	var eye := _square(func(): pass, I18n.t("Kodu göstər") if code_hidden else I18n.t("Kodu gizlət"))
	eye.name = "HideCode"
	eye.toggle_mode = true
	eye.button_pressed = code_hidden
	eye.draw.connect(func(): Tg.eye(eye, eye.size / 2.0, Tg.MUTED if code_hidden else Tg.LIGHT_GOLD, _u, code_hidden))
	eye.toggled.connect(func(on: bool):
		code_hidden = on
		code.text = _code_text(str(g.code))
		eye.queue_redraw()
		eye.tooltip_text = I18n.t("Kodu göstər") if on else I18n.t("Kodu gizlət"))
	row.add_child(eye)
	var vis_text := I18n.t("Açıq oyun — siyahıda görünür, hər kəs qoşula bilər")
	if g.settings.get("visibility") != "public":
		vis_text = I18n.t("Gizli otaq — siyahıda kilidlə görünür, şifrə və ya otaq kodu ilə") if bool(g.get("locked", false)) else I18n.t("Gizli oyun — yalnız otaq kodu ilə")
	if g.settings.get("sameCivs", false) == true:
		vis_text += "  ·  " + I18n.t("Eyni hökmdarlar olar")
	var room_name := str(g.settings.get("name", ""))
	if room_name != "":
		vis_text = "«%s»  ·  %s" % [room_name, vis_text]
	v.add_child(_t(vis_text, 15, Tg.MUTED, true, Tg.BODY))
	return p


func _head(title: String, right := "") -> Control:
	var h := _h(8)
	h.add_child(_t(title, 21, Tg.TEXT, true, Tg.TITLE))
	if right != "":
		h.add_child(Tg.words(right, 17 * _u, Tg.LIGHT_GOLD, false, Tg.HEAVY))
	return h


## The players: a card for every seat, then the free places with "Dost dəvət et"
func _players_box(st: Dictionary) -> Control:
	var v := _v(5)
	v.add_child(_head(I18n.t("Oyunçular"), "%d/%d" % [g.seats.size(), int(st.maxHumans)]))
	var teams := int(g.get("teams", 0))
	if teams > 0:
		var ts := int(st.get("teamSize", 2))
		v.add_child(_t(I18n.t("İttifaq modu: {n} nəfərlik ittifaqlar. İstədiyin ittifaqa keç, ya da təsadüfi qal — oyun başlayanda yerləşdiriləcəksən. Sonda qalan ittifaq birlikdə qalib olur.", {"n": ts}), 15, Tg.MUTED, true, Tg.BODY))
		var my_team = null
		for s in g.seats:
			if s.isYou:
				my_team = s.get("team")
		for team in teams:
			var members: Array = []
			for i in g.seats.size():
				if g.seats[i].get("team") == team:
					members.append(i)
			v.add_child(_team_head("%s · %d/%d" % [I18n.t("{ord} ittifaq", {"ord": str(team + 1) + ".", "n": team + 1}), members.size(), ts], "Bura keç" if my_team != team and members.size() < ts else "", team))
			for i in members:
				v.add_child(_seat(g.seats[i], g.seats[i].get("host", i == 0), i))
			if members.is_empty():
				v.add_child(_t(I18n.t("Hələ heç kim yoxdur"), 16, Tg.MUTED, true, Tg.BODY))
		v.add_child(_team_head(I18n.t("Təsadüfi"), "Təsadüfi qal" if my_team != null else "", null))
	for i in g.seats.size():
		if teams == 0 or g.seats[i].get("team") == null:
			v.add_child(_seat(g.seats[i], g.seats[i].get("host", i == 0), i))
	if g.seats.size() < int(st.maxHumans):
		v.add_child(_free_seat(int(st.maxHumans) - g.seats.size()))
	return v


## An alliance's name with the button that moves me into it
func _team_head(title: String, action: String, team) -> Control:
	var h := _h(8)
	h.custom_minimum_size.y = 46.0 * _u
	h.add_child(_t(title, 18, Tg.LIGHT_GOLD, true, Tg.HEAVY))
	if action != "":
		h.add_child(Tg.button(I18n.t(action), func(): _team(team), false, _u, 46.0, true, "", 17.0))
	return h


## The free places: how many, and "Dost dəvət et"
func _free_seat(free: int) -> Control:
	var p := Tg.plate(Tg.TILE, Vector2(14, 7) * _u)
	p.name = "FreeSeat"
	p.draw.connect(func():
		var e := p.size
		for q in [[Vector2.ZERO, Vector2(e.x, 0)], [Vector2(e.x, 0), e], [e, Vector2(0, e.y)], [Vector2(0, e.y), Vector2.ZERO]]:
			p.draw_dashed_line(q[0], q[1], Color("3b7680"), 1.5 * _u, 6.0 * _u))
	var h := _h(8)
	p.add_child(h)
	h.add_child(_t("%s (%d)" % [I18n.t("Boş yer"), free], 17, Tg.MUTED))
	var inv := Tg.button(I18n.t("Dost dəvət et"), func():
		Friends.invite_game = game_id
		_gone = true
		App.go("friends"), false, _u, 46.0, true, "", 17.0)
	inv.name = "Invite"
	h.add_child(inv)
	return p


## The game's settings: map, turn time, computer rivals, victory, diplomacy, difficulty
func _settings_box(st: Dictionary) -> Control:
	var p := Tg.plate(Tg.PANEL, Vector2(14, 10) * _u)
	var v := _v(3)
	p.add_child(v)
	v.add_child(_t(I18n.t("Oyun ayarları"), 20, Tg.TEXT, true, Tg.TITLE))
	var sz := _size()
	var bots := int(st.aiCount)
	var rows := [
		[I18n.t("Xəritə"), "%s (%d×%d) · %s" % [I18n.t(sz.name), int(sz.size), int(sz.size), _name_of(Data.game.mapTypes, st.get("mapType", "pangea"))]],
		[I18n.t("Tur vaxtı"), Net.turn_time_label(int(st.turnSeconds))],
		[I18n.t("Oyunçular"), str(int(st.maxHumans)) + (" + " + I18n.t("{n} kompüter", {"n": bots}) if bots > 0 else "")],
		[I18n.t("Qələbə"), I18n.t("Fəth") if st.get("winMode") == "conquest" else I18n.t("{p} xal", {"p": int(st.get("scoreLimit", 5000))})],
	]
	var dm = st.get("diplomacyMode")
	rows.append([I18n.t("Diplomatiya"), I18n.t("İttifaq") if dm == "alliance" else (I18n.t("İttifaqsız") if dm == "noAlliance" else I18n.t("Sadə"))])
	if bots > 0:
		rows.append([I18n.t("Çətinlik"), _name_of(Data.game.difficulties, st.get("difficulty", "normal"))])
	for r in rows:
		var h := _h(10)
		h.add_child(_t(r[0], 16, Tg.MUTED))
		h.add_child(Tg.words(r[1], 16 * _u, Tg.TEXT, false, Tg.BOLD))
		v.add_child(h)
	# change my state / ruler; the host also changes the settings
	var acts := _h(8)
	v.add_child(acts)
	var list := [["Dövləti dəyiş", "seat"]]
	if _i_host():
		list.append(["Otaq ayarları", "room"])
	for x in list:
		var b := Tg.fit(Tg.button(I18n.t(x[0]), func(): _open_setup(x[1]), false, _u, 46.0, true, "", 17.0), 130.0, _u)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		acts.add_child(b)
	return p


## The room's quick messages: the last few, then the phrases and the signs to send (no typing)
func _talk_box() -> Control:
	var p := Tg.plate(Tg.PANEL, Vector2(14, 10) * _u)
	var v := _v(7)
	p.add_child(v)
	v.add_child(_t(I18n.t("Otaq mesajları"), 20, Tg.TEXT, true, Tg.TITLE))
	var talk: Array = g.get("talk", []) if g.get("talk") != null else []
	var log := _v(2)
	log.name = "TalkLog"
	v.add_child(log)
	if talk.is_empty():
		log.add_child(_t(I18n.t("Hələ mesaj yoxdur"), 16, Tg.MUTED, true, Tg.BODY))
	for t in talk.slice(maxi(0, talk.size() - (3 if _wide else 5))):
		var i := int(t.get("i", 0))
		var line := _h(6)
		log.add_child(line)
		line.add_child(Tg.words((I18n.t("Sən") if t.get("isYou", false) else String(t.get("name", "?"))) + ":", 16 * _u, Tg.LIGHT_GOLD, false, Tg.HEAVY))
		if t.get("kind") == "e" and i >= 0 and i < EMOJI_ART.size():
			line.add_child(Tg.pic(UiKit.art(EMOJI_ART[i]), Vector2(24, 24) * _u))
		else:
			line.add_child(_t(I18n.t(PHRASES[i]) if t.get("kind") != "e" and i >= 0 and i < PHRASES.size() else "?", 16))
	var ph := HFlowContainer.new()
	ph.name = "Phrases"
	ph.add_theme_constant_override("h_separation", int(5 * _u))
	ph.add_theme_constant_override("v_separation", int(5 * _u))
	v.add_child(ph)
	for i in PHRASES.size():
		var b := Tg.flat(I18n.t(PHRASES[i]), "", func(): _say("p", i), _u)
		(b.get_theme_stylebox("normal") as StyleBoxFlat).bg_color = Tg.TILE
		ph.add_child(b)
	var em := GridContainer.new()
	em.name = "Emoji"
	em.columns = 4
	em.add_theme_constant_override("h_separation", int(5 * _u))
	em.add_theme_constant_override("v_separation", int(5 * _u))
	v.add_child(em)
	for i in EMOJI_ART.size():
		var b := Tg.flat("", EMOJI_ART[i], func(): _say("e", i), _u)
		b.add_theme_constant_override("icon_max_width", roundi(30.0 * _u))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		(b.get_theme_stylebox("normal") as StyleBoxFlat).bg_color = Tg.TILE
		em.add_child(b)
	return p


## The foot of the page: leave, and the gold one: the host starts, the others say they are ready
func _actions(st: Dictionary) -> void:
	var foot := Tg.footer(self, Tg.MENU, _u, _wide, false)
	if error != "":
		var el := _t(error, 17, RED)
		el.name = "Error"
		el.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		foot.add_child(el)
	var row := _h(8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_child(row)
	var leave := Tg.fit(Tg.button(I18n.t("Otaqdan çıx"), _leave, false, _u, 56.0, true, "", 19.0), 112.0, _u)
	leave.name = "Leave"
	leave.custom_minimum_size.x = 148.0 * _u
	leave.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(leave)
	var main: Button
	if _i_host():
		var ok: bool = g.seats.size() >= 2 or int(st.aiCount) > 0
		main = Tg.button(I18n.t("Başlat") + " (%d)" % (g.seats.size() + int(st.aiCount)), _start, true, _u, 60.0, ok, "", 24.0)
		main.name = "Start"
		main.tooltip_text = I18n.t("Oyunu başlat ({n} oyunçu)", {"n": g.seats.size()})
	else:
		var ready: bool = _my_seat().get("ready", false)
		# said already: turquoise with a tick, a tap takes it back
		main = Tg.button(I18n.t("Hazıram"), func(): _ready_toggle(not ready), not ready, _u, 60.0, true, "", 24.0)
		main.name = "Ready"
		if ready:
			var tick := Tg.sign_of("check", 20.0, Tg.ONLINE, _u)
			tick.position = Vector2(26, 17) * _u
			tick.size = tick.custom_minimum_size
			main.add_child(tick)
		var w := _t(I18n.t("Oyunu yaradan başladanda oyun avtomatik açılacaq"), 15, Tg.MUTED, true, Tg.BODY)
		w.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		foot.add_child(w)
	Tg.fit(main, 152.0, _u)
	main.custom_minimum_size.x = 202.0 * _u
	row.add_child(main)


func _my_seat() -> Dictionary:
	for s in g.get("seats", []):
		if s.get("isYou", false):
			return s
	return {}


func _i_host() -> bool:
	return _my_seat().get("host", false) or (g.seats.size() > 0 and g.seats[0].isYou and not g.seats.any(func(s): return s.get("host", false)))


func _say(kind: String, i: int) -> void:
	if _gone:
		return
	var r: Dictionary = await Net.call_api("POST", "/api/games/%s/say" % game_id, {"kind": kind, "i": i})
	if not is_inside_tree() or _gone:
		return
	if r.ok:
		g = r.data
		error = ""
	elif int(r.get("status", 0)) != 429:
		error = r.error
	_build()


func _ready_toggle(on: bool) -> void:
	if _gone:
		return
	var r: Dictionary = await Net.call_api("POST", "/api/games/%s/ready" % game_id, {"ready": on})
	if not is_inside_tree() or _gone:
		return
	if r.ok:
		g = r.data
		error = ""
	else:
		error = r.error
	_build()


func _open_setup(m: String) -> void:
	Setup.mode = m
	Setup.room = g
	_gone = true
	App.go("setup")


func _leave() -> void:
	if _gone:
		return
	var r: Dictionary = await Net.call_api("POST", "/api/games/%s/leave" % game_id)
	if not is_inside_tree():
		return
	if not r.ok:
		error = r.error
		_build()
		return
	_gone = true
	App.go("online")


## add another player in the room as a friend (a request; if they asked first, you are friends at once)
func _friend_action(s: Dictionary, action: String, right: Control) -> void:
	var endpoint := "/api/friends/request"
	var payload: Dictionary = {"name": String(s.name)}
	if action == "accept":
		endpoint = "/api/friends/accept"
		payload = {"id": String(s.get("friendId", ""))}
	elif action == "decline":
		endpoint = "/api/friends/remove"
		payload = {"id": String(s.get("friendId", ""))}
	var r: Dictionary = await Net.call_api("POST", endpoint, payload)
	if not is_inside_tree() or _gone or not is_instance_valid(right) or not right.is_inside_tree(): return
	if not r.ok:
		error = r.error
		return
	error = ""
	s.friend = "yes" if action == "accept" or (action == "request" and s.get("friend") == "in") else ("sent" if action == "request" else "none")
	UiKit.clear(right)
	_friend_control(s, right)


func _friend_control(s: Dictionary, right: Control) -> void:
	var fr: String = String(s.get("friend", "none"))
	if fr == "yes" or fr == "sent":
		var l := Tg.words(I18n.t("Dost") if fr == "yes" else I18n.t("Gözləyir"), 16 * _u, Tg.ONLINE if fr == "yes" else Tg.MUTED, false, Tg.HEAVY, HORIZONTAL_ALIGNMENT_CENTER)
		l.custom_minimum_size.x = 74.0 * _u
		right.add_child(l)
	elif fr == "in":
		var two := _v(2)
		right.add_child(two)
		for x in [["Qəbul", "accept"], ["Rədd et", "decline"]]:
			two.add_child(_small(I18n.t(x[0]), func(): _friend_action(s, x[1], right)))
	else:
		right.add_child(_small("+ " + I18n.t("Dost"), func(): _friend_action(s, "request", right)))


func _small(text: String, cb: Callable) -> Button:
	var b := Tg.fit(Tg.button(text, cb, false, _u, 46.0, true, "", 16.0), 62.0, _u)
	b.custom_minimum_size.x = 92.0 * _u
	return b


## The picture of the ruler somebody sits with
static func _portrait(s: Dictionary, ruler: int) -> Texture2D:
	var rid = s.get("rulerId")
	if not (rid is String and Data.roster.has(rid)):
		rid = null
		for id in Data.roster:
			if Data.roster[id].get("legacy") == "%s:%d" % [s.civId, ruler + 1]:
				rid = id
	var tex: Texture2D = CollectionScreen.portrait(Data.roster[rid]) if rid != null else null
	if tex == null:
		var path := "res://art/portraits/%s_%d.webp" % [s.civId, ruler]
		tex = load(path) if ResourceLoader.exists(path) else null
	return tex


func _seat(s: Dictionary, host: bool, index := -1) -> Control:
	var me: bool = s.get("isYou", false)
	var p := Tg.plate(LIT if me else Tg.PANEL, Vector2(6, 6) * _u)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := _h(10)
	p.add_child(h)
	# the ruler they sit with ("?" where there is no picture yet)
	var ruler := clampi(int(s.get("ruler", Setup.default_ruler(s.civId))), 0, 2)
	var face := Tg.plate(Tg.TILE if me else LIT, Vector2.ONE * _u)
	face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var tex := _portrait(s, ruler)
	var pic: Control = Tg.pic(tex, Vector2(72, 72) * _u) if tex != null else Tg.words("?", 38 * _u, Tg.LIGHT_GOLD, false, Tg.TITLE, HORIZONTAL_ALIGNMENT_CENTER)
	pic.custom_minimum_size = Vector2(72, 72) * _u
	face.add_child(pic)
	h.add_child(face)
	var v := _v(0)
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	if host:
		var hl := _h(5)
		hl.add_child(Tg.pic(UiKit.art("tg_i_crown"), Vector2(17, 17) * _u))
		hl.add_child(_t(I18n.t("Ev sahibi"), 15, Tg.LIGHT_GOLD))
		v.add_child(hl)
	v.add_child(_t("%s%s" % [s.name, " (" + I18n.t("sən") + ")" if me else ""], 18, Tg.TEXT, false, Tg.HEAVY))
	var names: Array = Data.rulers[s.civId].get(I18n.lang, Data.rulers[s.civId].az)
	var rt := I18n.ruler_title(s.civId, ruler)
	var who: String = names[ruler] + (" (" + rt + ")" if rt != "" else "")
	if s.get("rulerId") is String:
		# a roster ruler (the 10+1 army) sits: its own name
		who = I18n.ruler_name({"civId": s.civId, "rulerId": s.rulerId, "ruler": ruler})
	v.add_child(_t("%s · %s" % [who, I18n.civ_short(s.civId)], 15, Tg.TEXT if me else Tg.MUTED, true, Tg.BODY))
	# ready or waiting
	var ready: bool = s.get("ready", host)
	var chip := _t(I18n.t("Hazır") if ready else I18n.t("Gözləyir"), 15, Tg.ONLINE if ready else Tg.LIGHT_GOLD, true, Tg.HEAVY)
	chip.name = "Ready" if ready else "Waiting"
	v.add_child(chip)
	if not me:
		var fr := CenterContainer.new()
		fr.mouse_filter = Control.MOUSE_FILTER_PASS
		h.add_child(fr)
		_friend_control(s, fr)
		if index >= 0:
			h.add_child(Report.button(self, {"gameId": game_id, "seat": index}, str(s.name), _u))
	return p


func _team(team) -> void:
	if _gone:
		return
	var r: Dictionary = await Net.call_api("POST", "/api/games/%s/team" % game_id, {"team": team})
	if not is_inside_tree() or _gone:
		return
	if r.ok:
		g = r.data
		error = ""
	else:
		error = r.error
	_build()


func _start() -> void:
	if _gone:
		return
	var r: Dictionary = await Net.call_api("POST", "/api/games/%s/start" % game_id)
	if not is_inside_tree() or _gone:
		return
	if not r.ok:
		error = r.error
		_build()
		return
	_gone = true
	App.open_online(game_id)
