class_name Lobby
extends Control
## Waiting room: the invite code, the game's settings and who has joined. In alliance mode
## everyone picks an alliance (or stays random). The host starts; the others' screens open the
## game by themselves when it starts.

const Report := preload("res://scripts/ui/report.gd")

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


func _build() -> void:
	var parts := UiKit.page(self, I18n.t("Gözləmə otağı"), func(): App.go("online"))
	var body: VBoxContainer = parts[0]
	var bottom: VBoxContainer = parts[1]
	if g.is_empty():
		body.add_child(UiKit.label(error if error != "" else I18n.t("Yüklənir…"), 20, Color("ff8a80") if error != "" else UiKit.DIM))
		if _gone and error != "":
			bottom.add_child(UiKit.button(I18n.t("Onlayn oyunlar"), func(): App.go("online"), "main"))
		return
	var st: Dictionary = g.settings
	var vis := UiKit.label("🌍 " + I18n.t("Açıq oyun — siyahıda görünür, hər kəs qoşula bilər") if st.get("visibility") == "public" else "🔒 " + I18n.t("Gizli oyun — yalnız otaq kodu ilə"), 20, UiKit.GOLD, true)
	vis.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(vis)
	# the room code in its own yurt box; the eye hides it (•••) when the screen is shared or streamed
	var code_box := PanelContainer.new()
	code_box.add_theme_stylebox_override("panel", Yurt.section_box(18))
	body.add_child(code_box)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	code_box.add_child(cv)
	cv.add_child(Yurt.section(I18n.t("Otaq kodu"), 20))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	cv.add_child(row)
	var code := UiKit.title(_code_text(str(g.code)), 56)
	code.name = "RoomCode"
	code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	code.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(code)
	var eye := Button.new()
	eye.name = "HideCode"
	eye.focus_mode = Control.FOCUS_NONE
	eye.flat = true
	eye.toggle_mode = true
	eye.button_pressed = code_hidden
	eye.custom_minimum_size = Vector2(56, 56)
	eye.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	eye.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	eye.tooltip_text = I18n.t("Kodu göstər") if code_hidden else I18n.t("Kodu gizlət")
	eye.icon = UiKit.art("yt_i_eye")
	eye.expand_icon = true
	eye.modulate = Color(1, 1, 1, 0.55) if code_hidden else Color.WHITE
	eye.toggled.connect(func(on: bool):
		code_hidden = on
		code.text = _code_text(str(g.code))
		eye.modulate = Color(1, 1, 1, 0.55) if on else Color.WHITE
		eye.tooltip_text = I18n.t("Kodu göstər") if on else I18n.t("Kodu gizlət"))
	row.add_child(eye)
	var l := UiKit.label(I18n.t("Otaq kodu — dostlarına göndər"), 18, UiKit.DIM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(l)
	var copy := UiKit.button("📋 " + I18n.t("Kodu kopyala"), func(): DisplayServer.clipboard_set(str(g.code)))
	cv.add_child(copy)
	# in the room: change my state / ruler; the host also changes the settings; anyone can leave
	var acts := HFlowContainer.new()
	acts.add_theme_constant_override("h_separation", 8)
	acts.add_theme_constant_override("v_separation", 8)
	body.add_child(acts)
	acts.add_child(UiKit.button("🏳 " + I18n.t("Dövləti dəyiş"), func(): _open_setup("seat"), "main"))
	var i_host := false
	for s0 in g.seats:
		if s0.get("isYou", false) and s0.get("host", false):
			i_host = true
	if i_host:
		acts.add_child(UiKit.button("⚙ " + I18n.t("Otaq ayarları"), func(): _open_setup("room")))
	acts.add_child(UiKit.button("🚪 " + I18n.t("Otaqdan çıx"), _leave, "danger"))
	var sz := _size()
	var lines := [
		I18n.t("{size} xəritə ({n}×{n}) · tur vaxtı: {time} · {ai} kompüter rəqib", {"size": I18n.t(sz.name), "n": sz.size, "time": Net.turn_time_label(int(st.turnSeconds)), "ai": st.aiCount}),
		_name_of(Data.game.mapTypes, st.get("mapType", "pangea")) + " · " + (I18n.t("Qələbə: fəth") if st.get("winMode") == "conquest" else I18n.t("Qələbə: 🏆 {n} xal", {"n": st.get("scoreLimit", 5000)})),
	]
	var dm = st.get("diplomacyMode")
	lines.append(I18n.t("Diplomatiya: {name}", {"name": I18n.t("İttifaq") if dm == "alliance" else (I18n.t("İttifaqsız") if dm == "noAlliance" else I18n.t("Sadə"))}))
	if int(st.aiCount) > 0:
		lines.append(I18n.t("Çətinlik: {name}", {"name": _name_of(Data.game.difficulties, st.get("difficulty", "normal"))}))
	# the game's settings in a yurt box of their own
	var set_box := PanelContainer.new()
	set_box.add_theme_stylebox_override("panel", Yurt.section_box(18))
	body.add_child(set_box)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 4)
	set_box.add_child(sv)
	sv.add_child(Yurt.section(I18n.t("Oyun ayarları"), 20))
	for t in lines:
		var x := UiKit.label(t, 18, UiKit.DIM)
		x.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sv.add_child(x)

	body.add_child(Yurt.section("%s %d/%d" % [I18n.t("Oyunçular"), g.seats.size(), st.maxHumans], 22))
	if g.seats.size() < int(st.maxHumans):
		body.add_child(UiKit.button("👥 " + I18n.t("Dost dəvət et"), func():
			Friends.invite_game = game_id
			_gone = true
			App.go("friends")))
	var teams := int(g.get("teams", 0))
	if teams > 0:
		var ts := int(st.get("teamSize", 2))
		body.add_child(UiKit.label(I18n.t("İttifaq modu: {n} nəfərlik ittifaqlar. İstədiyin ittifaqa keç, ya da təsadüfi qal — oyun başlayanda yerləşdiriləcəksən. Sonda qalan ittifaq birlikdə qalib olur.", {"n": ts}), 17, UiKit.DIM))
		var my_team = null
		for s in g.seats:
			if s.isYou:
				my_team = s.get("team")
		for team in teams:
			var members: Array = []
			for i in g.seats.size():
				if g.seats[i].get("team") == team:
					members.append(i)
			var head := HBoxContainer.new()
			var tl := UiKit.title("%s · %d/%d" % [I18n.t("{ord} ittifaq", {"ord": str(team + 1) + ".", "n": team + 1}), members.size(), ts], 22, UiKit.TURQ)
			tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			head.add_child(tl)
			if my_team != team and members.size() < ts:
				var jb := UiKit.button(I18n.t("Bura keç"), func(): _team(team), "main")
				jb.custom_minimum_size = Vector2(0, 48)
				head.add_child(jb)
			body.add_child(head)
			for i in members:
				body.add_child(_seat(g.seats[i], i == 0, i))
			if members.is_empty():
				body.add_child(UiKit.label(I18n.t("Hələ heç kim yoxdur"), 18, UiKit.DIM))
		var rh := HBoxContainer.new()
		var rl := UiKit.title(I18n.t("Təsadüfi"), 22, UiKit.DIM)
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rh.add_child(rl)
		if my_team != null:
			var rb := UiKit.button(I18n.t("Təsadüfi qal"), func(): _team(null))
			rb.custom_minimum_size = Vector2(0, 48)
			rh.add_child(rb)
		body.add_child(rh)
		for i in g.seats.size():
			if g.seats[i].get("team") == null:
				body.add_child(_seat(g.seats[i], i == 0, i))
	else:
		for i in g.seats.size():
			body.add_child(_seat(g.seats[i], i == 0, i))
	for i in int(st.maxHumans) - g.seats.size():
		body.add_child(UiKit.label(I18n.t("Boş yer — kodla qoşulmağı gözləyir…"), 18, UiKit.DIM.darkened(0.2)))
	if error != "":
		body.add_child(UiKit.label(error, 20, Color("ff8a80"), true))
	# a room nobody starts closes by itself after an hour
	if g.get("closesIn") != null:
		var left := UiKit.label("⏳ " + I18n.t("Oyun başlamasa, {m} dəqiqə sonra bağlanacaq", {"m": Lobby.minutes_left(g)}), 18, UiKit.DIM)
		left.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(left)

	var host: bool = g.seats.size() > 0 and g.seats[0].isYou
	if host:
		var ok: bool = g.seats.size() >= 2 or int(st.aiCount) > 0
		bottom.add_child(UiKit.button(I18n.t("Oyunu başlat ({n} oyunçu)", {"n": g.seats.size()}), _start, "main", ok))
	else:
		var w := UiKit.label(I18n.t("Oyunu yaradan başladanda oyun avtomatik açılacaq"), 18, UiKit.DIM)
		w.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bottom.add_child(w)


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
	if fr == "yes":
		var pill := UiKit.label("✓ " + I18n.t("Dost"), 16, UiKit.OK, true)
		pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pill.custom_minimum_size = Vector2(124, 42)
		right.add_child(pill)
	elif fr == "sent":
		var pill := UiKit.label(I18n.t("Gözləyir"), 15, UiKit.DIM, true)
		pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pill.custom_minimum_size = Vector2(124, 42)
		right.add_child(pill)
	elif fr == "in":
		var actions := HBoxContainer.new()
		actions.add_theme_constant_override("separation", 4)
		actions.custom_minimum_size = Vector2(124, 42)
		right.add_child(actions)
		var accept := UiKit.button(I18n.t("Qəbul"), func(): _friend_action(s, "accept", right), "main")
		accept.custom_minimum_size = Vector2(82, 42)
		actions.add_child(accept)
		var decline := UiKit.button("✕", func(): _friend_action(s, "decline", right), "danger")
		decline.custom_minimum_size = Vector2(38, 42)
		actions.add_child(decline)
	else:
		var add := UiKit.button("+ " + I18n.t("Dost"), func(): _friend_action(s, "request", right), "second")
		add.custom_minimum_size = Vector2(124, 42)
		right.add_child(add)


func _seat(s: Dictionary, host: bool, index := -1) -> Control:
	var p := PanelContainer.new()
	p.custom_minimum_size.y = 78
	p.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 12))
	var h := HBoxContainer.new()
	h.custom_minimum_size = Vector2(0, 74)
	h.add_theme_constant_override("separation", 8)
	p.add_child(h)
	var flag := Home._flag(s.civId, 44)
	flag.custom_minimum_size = Vector2(44, 44)
	h.add_child(flag)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	var display_name := "%s%s%s" % [s.name, " (" + I18n.t("sən") + ")" if s.isYou else "", " 👑" if host else ""]
	var name_label := UiKit.label(display_name, 18, UiKit.TEXT, true)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.clip_text = true
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	v.add_child(name_label)
	var names: Array = Data.rulers[s.civId].get(I18n.lang, Data.rulers[s.civId].az)
	var ruler := int(s.get("ruler", Setup.default_ruler(s.civId)))
	var rt := I18n.ruler_title(s.civId, clampi(ruler, 0, 2))
	var detail := UiKit.label("%s%s · %s" % [names[clampi(ruler, 0, 2)], " (" + rt + ")" if rt != "" else "", I18n.civ_short(s.civId)], 14, Color(Data.civs[s.civId].color).lightened(0.35))
	detail.autowrap_mode = TextServer.AUTOWRAP_OFF
	detail.clip_text = true
	v.add_child(detail)
	if not s.get("isYou", false):
		var right := CenterContainer.new()
		right.custom_minimum_size = Vector2(124, 46)
		right.size_flags_horizontal = Control.SIZE_SHRINK_END
		h.add_child(right)
		_friend_control(s, right)
		if index >= 0:
			var rep := Report.button(self, {"gameId": game_id, "seat": index}, str(s.name))
			rep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(rep)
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
