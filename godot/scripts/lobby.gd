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


## The quick messages of the room: no free text (people would swear), only these phrases and emoji.
## The server gets their index (server/index.ts LOBBY_PHRASES / LOBBY_EMOJI), so keep the order.
const PHRASES := ["Hazıra vur", "Salam", "Uğurlar", "Bir dəqiqə", "Yaxşı oyun"]
const EMOJI := ["👋", "👍", "😀", "😂", "😮", "😢", "🔥", "🤝"]

var _u := 1.0
var _wide := false


func _build() -> void:
	var parts := Yurt.frame(self, I18n.t("Gözləmə otağı"), func(): App.go("online"), {"no_panel": true})
	_u = parts.u
	_wide = parts.wide
	var body: VBoxContainer = parts.body
	body.add_theme_constant_override("separation", int(14 * _u))
	var bottom: VBoxContainer = parts.bottom
	if g.is_empty():
		var wait := _text(error if error != "" else I18n.t("Yüklənir…"), 20, Color("ff8a80") if error != "" else Yurt.SOFT)
		wait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(wait)
		if _gone and error != "":
			bottom.add_child(Yurt.gold_button(I18n.upper(I18n.t("Onlayn oyunlar")), func(): App.go("online"), true, 58.0 * _u))
		return
	var st: Dictionary = g.settings
	var code_row := _code_row()
	if _wide:
		# the computer: the room code sits in the header line, in the middle (mock-up 22)
		add_child(code_row)
		code_row.reset_size()
		var cs := code_row.get_combined_minimum_size()
		code_row.position = Vector2((size.x - cs.x) / 2.0, 12.0 * _u)
		code_row.size = cs
	else:
		body.add_child(code_row)
	var players := _players_box(st)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", int(14 * _u))
	side.add_child(_settings_box(st))
	side.add_child(_talk_box())
	if _wide:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", int(16 * _u))
		players.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		players.size_flags_stretch_ratio = 1.6
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(players)
		row.add_child(side)
		body.add_child(row)
	else:
		body.add_child(players)
		body.add_child(side)
	if error != "":
		var el := _text(error, 18, Color("ff8a80"))
		el.name = "Error"
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		el.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(el)
	# a room nobody starts closes by itself after an hour
	if g.get("closesIn") != null:
		var left := _text("⏳ " + I18n.t("Oyun başlamasa, {m} dəqiqə sonra bağlanacaq", {"m": Lobby.minutes_left(g)}), 16, Yurt.SOFT)
		left.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(left)
	bottom.add_child(_actions(st))


# ---------- the parts ----------


## "OTAQ KODU: K7X29Q" on a plate, the copy button and the eye that hides it (•••) for a shared screen
func _code_row() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(6 * _u))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(10 * _u))
	v.add_child(row)
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", Yurt.box_of("lp_wood", 18, 1.0, Vector4(22, 8, 22, 8) * _u))
	row.add_child(plate)
	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", int(10 * _u))
	plate.add_child(ph)
	ph.add_child(_text(I18n.upper(I18n.t("Otaq kodu")) + ":", 20, Yurt.CREAM))
	var code := _text(_code_text(str(g.code)), 26, Yurt.LABEL_GOLD)
	code.name = "RoomCode"
	ph.add_child(code)
	var side := 50.0 * _u
	var copy := _square("📋", func(): pass, side)
	copy.pressed.connect(func():
		DisplayServer.clipboard_set(str(g.code))
		# a tick for a moment says it was copied
		copy.text = "✓"
		# (the button's own tween: it goes with the button when the page is rebuilt or left)
		var tw := copy.create_tween()
		tw.tween_interval(1.2)
		tw.tween_callback(func(): copy.text = "📋"))
	copy.name = "CopyCode"
	copy.tooltip_text = I18n.t("Kodu kopyala")
	row.add_child(copy)
	var eye := _square("", func(): pass, side)
	eye.name = "HideCode"
	eye.toggle_mode = true
	eye.button_pressed = code_hidden
	eye.tooltip_text = I18n.t("Kodu göstər") if code_hidden else I18n.t("Kodu gizlət")
	eye.icon = UiKit.art("yt_i_eye")
	eye.expand_icon = true
	eye.add_theme_constant_override("icon_max_width", int(side * 0.62))
	eye.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eye.modulate = Color(1, 1, 1, 0.6) if code_hidden else Color.WHITE
	eye.toggled.connect(func(on: bool):
		code_hidden = on
		code.text = _code_text(str(g.code))
		eye.modulate = Color(1, 1, 1, 0.6) if on else Color.WHITE
		eye.tooltip_text = I18n.t("Kodu göstər") if on else I18n.t("Kodu gizlət"))
	row.add_child(eye)
	var vis_text := "🌍 " + I18n.t("Açıq oyun — siyahıda görünür, hər kəs qoşula bilər")
	if g.settings.get("visibility") != "public":
		vis_text = "🔒 " + (I18n.t("Gizli otaq — siyahıda kilidlə görünür, şifrə və ya otaq kodu ilə") if bool(g.get("locked", false)) else I18n.t("Gizli oyun — yalnız otaq kodu ilə"))
	if g.settings.get("sameCivs", false) == true:
		vis_text += "  ·  " + I18n.t("Eyni hökmdarlar olar")
	var room_name := str(g.settings.get("name", ""))
	if room_name != "":
		vis_text = "«%s»  ·  %s" % [room_name, vis_text]
	var vis := _text(vis_text, 15, Yurt.SOFT)
	vis.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _wide:
		# no room for the line in the header: its words go to the code's tooltip
		plate.tooltip_text = vis.text
		vis.free()
	else:
		v.add_child(vis)
	return v


## "OYUNÇULAR 3/4": a card for every seat, then the free places with "Dost dəvət et"
func _players_box(st: Dictionary) -> Control:
	var sec := _section("%s %d/%d" % [I18n.t("Oyunçular"), g.seats.size(), int(st.maxHumans)])
	var v: VBoxContainer = sec[1]
	var cols := 2 if _wide else 1
	var teams := int(g.get("teams", 0))
	if teams > 0:
		var ts := int(st.get("teamSize", 2))
		var note := _text(I18n.t("İttifaq modu: {n} nəfərlik ittifaqlar. İstədiyin ittifaqa keç, ya da təsadüfi qal — oyun başlayanda yerləşdiriləcəksən. Sonda qalan ittifaq birlikdə qalib olur.", {"n": ts}), 15, Yurt.SOFT)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(note)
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
			var tl := _text("%s · %d/%d" % [I18n.t("{ord} ittifaq", {"ord": str(team + 1) + ".", "n": team + 1}), members.size(), ts], 19, Color("7fd6c9"))
			tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			head.add_child(tl)
			if my_team != team and members.size() < ts:
				head.add_child(Yurt.plate_button(I18n.t("Bura keç"), func(): _team(team), null, true, 44.0 * _u))
			v.add_child(head)
			v.add_child(_grid(members.map(func(i): return _seat(g.seats[i], g.seats[i].get("host", i == 0), i)), cols))
			if members.is_empty():
				v.add_child(_text(I18n.t("Hələ heç kim yoxdur"), 16, Yurt.SOFT))
		var rh := HBoxContainer.new()
		var rl := _text(I18n.t("Təsadüfi"), 19, Yurt.SOFT)
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rh.add_child(rl)
		if my_team != null:
			rh.add_child(Yurt.plate_button(I18n.t("Təsadüfi qal"), func(): _team(null), null, true, 44.0 * _u))
		v.add_child(rh)
		var rest: Array = []
		for i in g.seats.size():
			if g.seats[i].get("team") == null:
				rest.append(_seat(g.seats[i], g.seats[i].get("host", i == 0), i))
		v.add_child(_grid(rest, cols))
	else:
		var cards: Array = []
		for i in g.seats.size():
			cards.append(_seat(g.seats[i], g.seats[i].get("host", i == 0), i))
		if g.seats.size() < int(st.maxHumans):
			cards.append(_free_seat(int(st.maxHumans) - g.seats.size()))
		v.add_child(_grid(cards, cols))
		return sec[0]
	if g.seats.size() < int(st.maxHumans):
		v.add_child(_free_seat(int(st.maxHumans) - g.seats.size()))
	return sec[0]


func _grid(cards: Array, cols: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = cols
	grid.add_theme_constant_override("h_separation", int(10 * _u))
	grid.add_theme_constant_override("v_separation", int(10 * _u))
	for c in cards:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(c)
	return grid


## The free places: "+" and "Dost dəvət et", with how many are left
func _free_seat(free: int) -> Control:
	var p := PanelContainer.new()
	p.name = "FreeSeat"
	p.add_theme_stylebox_override("panel", Yurt.box_of("yt_plate", 17, 1.0, Vector4(14, 12, 14, 12) * _u))
	p.self_modulate = Color(1, 1, 1, 0.75)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(12 * _u))
	p.add_child(h)
	var plus := _text("+", 40, Yurt.SOFT)
	plus.custom_minimum_size = Vector2(76, 76) * _u
	plus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_child(plus)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", int(6 * _u))
	h.add_child(v)
	var inv := Yurt.plate_button(I18n.t("Dost dəvət et"), func():
		Friends.invite_game = game_id
		_gone = true
		App.go("friends"), UiKit.art("yt_i_user"), true, 46.0 * _u)
	inv.name = "Invite"
	v.add_child(inv)
	var left := _text("%s (%d)" % [I18n.t("Boş yer"), free], 15, Yurt.SOFT)
	left.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(left)
	return p


## The game's settings: map, turn time, computer rivals, victory, diplomacy, difficulty
func _settings_box(st: Dictionary) -> Control:
	var sec := _section(I18n.t("Oyun ayarları"))
	var v: VBoxContainer = sec[1]
	var sz := _size()
	var rows := [
		[I18n.t("Xəritə"), "%s (%d×%d) · %s" % [I18n.t(sz.name), int(sz.size), int(sz.size), _name_of(Data.game.mapTypes, st.get("mapType", "pangea"))]],
		[I18n.t("Tur vaxtı"), Net.turn_time_label(int(st.turnSeconds))],
		[I18n.t("Oyunçular"), "%d + %d 🤖" % [int(st.maxHumans), int(st.aiCount)]],
		[I18n.t("Qələbə"), I18n.t("Fəth") if st.get("winMode") == "conquest" else "🏆 %d" % int(st.get("scoreLimit", 5000))],
	]
	var dm = st.get("diplomacyMode")
	rows.append([I18n.t("Diplomatiya"), I18n.t("İttifaq") if dm == "alliance" else (I18n.t("İttifaqsız") if dm == "noAlliance" else I18n.t("Sadə"))])
	if int(st.aiCount) > 0:
		rows.append([I18n.t("Çətinlik"), _name_of(Data.game.difficulties, st.get("difficulty", "normal"))])
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 0 if _wide else int(4 * _u))
	v.add_child(list)
	for r in rows:
		var h := HBoxContainer.new()
		var k := _text(r[0], 15 if _wide else 16, Yurt.SOFT)
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(k)
		h.add_child(_text(r[1], 15 if _wide else 16, Yurt.CREAM))
		list.add_child(h)
	# change my state / ruler; the host also changes the settings
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", int(8 * _u))
	v.add_child(acts)
	var change := Yurt.plate_button(I18n.t("Dövləti dəyiş"), func(): _open_setup("seat"), null, true, 44.0 * _u)
	change.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	acts.add_child(change)
	if _i_host():
		var room := Yurt.plate_button(I18n.t("Otaq ayarları"), func(): _open_setup("room"), UiKit.art("yt_i_gear"), true, 44.0 * _u)
		room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		acts.add_child(room)
	return sec[0]


## The room's quick messages: the last few, then the phrases and the emoji to send (no typing)
func _talk_box() -> Control:
	var sec := _section(I18n.t("Otaq mesajları"))
	var v: VBoxContainer = sec[1]
	var talk: Array = g.get("talk", []) if g.get("talk") != null else []
	var log := VBoxContainer.new()
	log.name = "TalkLog"
	log.add_theme_constant_override("separation", int(2 * _u))
	v.add_child(log)
	if talk.is_empty():
		log.add_child(_text(I18n.t("Hələ mesaj yoxdur"), 15, Yurt.SOFT))
	for t in talk.slice(maxi(0, talk.size() - (3 if _wide else 5))):
		var what := ""
		var i := int(t.get("i", 0))
		if t.get("kind") == "e":
			what = EMOJI[i] if i >= 0 and i < EMOJI.size() else "?"
		else:
			what = I18n.t(PHRASES[i]) if i >= 0 and i < PHRASES.size() else "?"
		var line := RichTextLabel.new()
		line.bbcode_enabled = true
		line.fit_content = true
		line.scroll_active = false
		line.autowrap_mode = TextServer.AUTOWRAP_OFF
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_theme_font_override("normal_font", UiKit.font("Commissioner_500Medium"))
		line.add_theme_font_override("bold_font", UiKit.font("Commissioner_700Bold"))
		line.add_theme_font_size_override("normal_font_size", int(16 * _u))
		line.add_theme_font_size_override("bold_font_size", int(16 * _u))
		line.add_theme_color_override("default_color", Yurt.CREAM)
		var who := I18n.t("Sən") if t.get("isYou", false) else String(t.get("name", "?"))
		line.text = "[b][color=#%s]%s:[/color][/b] %s" % [Yurt.LABEL_GOLD.to_html(false), _bb(who), _bb(what)]
		log.add_child(line)
	var ph := HFlowContainer.new()
	ph.name = "Phrases"
	ph.add_theme_constant_override("h_separation", int(6 * _u))
	ph.add_theme_constant_override("v_separation", int(6 * _u))
	v.add_child(ph)
	for i in PHRASES.size():
		var b := Yurt.plate_button(I18n.t(PHRASES[i]), func(): _say("p", i), null, true, 40.0 * _u)
		b.autowrap_mode = TextServer.AUTOWRAP_OFF
		ph.add_child(b)
	var em := HFlowContainer.new()
	em.name = "Emoji"
	em.add_theme_constant_override("h_separation", int(6 * _u))
	em.add_theme_constant_override("v_separation", int(6 * _u))
	v.add_child(em)
	for i in EMOJI.size():
		em.add_child(_square(EMOJI[i], func(): _say("e", i), 44.0 * _u))
	return sec[0]


static func _bb(t: String) -> String:
	return t.replace("[", "[lb]")


## Leave (red), Hazıram (on / off) and, for the host, the gold Start
func _actions(st: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(10 * _u))
	var h := 56.0 * _u
	var leave := Yurt.plate_button(I18n.upper(I18n.t("Otaqdan çıx")), _leave, null, true, h)
	leave.name = "Leave"
	leave.autowrap_mode = TextServer.AUTOWRAP_OFF
	leave.custom_minimum_size.x = 190.0 * _u
	for st_name in ["normal", "hover", "pressed", "hover_pressed"]:
		var rb := Yurt.wood_box(16, true)
		rb.modulate_color = {"normal": Color.WHITE, "hover": Color(1.12, 1.08, 1.04), "pressed": Color(0.82, 0.8, 0.78), "hover_pressed": Color(0.82, 0.8, 0.78)}[st_name]
		leave.add_theme_stylebox_override(st_name, rb)
	row.add_child(leave)
	var push := Control.new()
	push.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(push)
	var me := _my_seat()
	var host := _i_host()
	if not host:
		var ready: bool = me.get("ready", false)
		var rb := Yurt.plate_button(("✓ " if ready else "") + I18n.upper(I18n.t("Hazıram")), func(): _ready_toggle(not ready), null, true, h)
		rb.name = "Ready"
		rb.autowrap_mode = TextServer.AUTOWRAP_OFF
		rb.custom_minimum_size.x = 190.0 * _u
		if ready:
			rb.add_theme_color_override("font_color", Color("9be38f"))
		row.add_child(rb)
		var w := _text(I18n.t("Oyunu yaradan başladanda oyun avtomatik açılacaq"), 14, Yurt.SOFT)
		w.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var col := VBoxContainer.new()
		col.add_child(row)
		col.add_child(w)
		w.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		return col
	var ok: bool = g.seats.size() >= 2 or int(st.aiCount) > 0
	var start := Yurt.gold_button(I18n.upper(I18n.t("Başlat")) + " (%d)" % (g.seats.size() + int(st.aiCount)), _start, ok, h)
	start.name = "Start"
	start.tooltip_text = I18n.t("Oyunu başlat ({n} oyunçu)", {"n": g.seats.size()})
	start.custom_minimum_size.x = 220.0 * _u
	row.add_child(start)
	return row


func _my_seat() -> Dictionary:
	for s in g.get("seats", []):
		if s.get("isYou", false):
			return s
	return {}


func _i_host() -> bool:
	return _my_seat().get("host", false) or (g.seats.size() > 0 and g.seats[0].isYou and not g.seats.any(func(s): return s.get("host", false)))


## A section on the yurt: its title between the lines, then the carved box
func _section(title: String) -> Array:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Yurt.box_of("yt_panel_s", 43, 1.0, Vector4(20, 16, 20, 18) * _u))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int((6 if _wide else 10) * _u))
	v.add_child(Yurt.section(title, 21.0 * _u))
	p.add_child(v)
	return [p, v]


func _text(text: String, size_px: float, color: Color) -> Label:
	var l := UiKit.label(text, int(size_px * _u), color, true)
	l.set_meta("ts", true)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.add_theme_color_override("font_outline_color", Yurt.OUTLINE)
	l.add_theme_constant_override("outline_size", maxi(2, roundi(size_px * 0.16 * _u)))
	return l


## A small carved square button with a sign or an emoji on it
func _square(sign: String, cb: Callable, side: float) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(side, side)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st_name in ["normal", "hover", "pressed", "focus"]:
		var sb := Yurt.small_box("lp_wood", 18, side / 42.0, Vector4.ZERO)
		sb.modulate_color = {"normal": Color.WHITE, "hover": Color(1.15, 1.12, 1.06), "pressed": Color(0.82, 0.8, 0.78), "focus": Color.WHITE}[st_name]
		b.add_theme_stylebox_override(st_name, sb)
	b.text = sign
	b.add_theme_font_size_override("font_size", roundi(side * 0.46))
	b.add_theme_color_override("font_color", Yurt.CREAM)
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	return b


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
	p.add_theme_stylebox_override("panel", Yurt.box_of("lp_wood", 18, 1.0, Vector4(12, 10, 12, 10) * _u))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(10 * _u))
	p.add_child(h)
	# the ruler they sit with, in the carved frame ("?" where there is no picture yet)
	var ruler := clampi(int(s.get("ruler", Setup.default_ruler(s.civId))), 0, 2)
	h.add_child(Screens.ruler_face({"civId": s.civId, "ruler": ruler}, 76.0 * _u))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.add_theme_constant_override("separation", int(2 * _u))
	h.add_child(v)
	if host:
		var hl := _text("👑 " + I18n.upper(I18n.t("Ev sahibi")), 12, Yurt.LABEL_GOLD)
		v.add_child(hl)
	var display_name := "%s%s" % [s.name, " (" + I18n.t("sən") + ")" if s.isYou else ""]
	var name_label := _text(I18n.upper(display_name), 19, Yurt.CREAM)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.clip_text = true
	v.add_child(name_label)
	var names: Array = Data.rulers[s.civId].get(I18n.lang, Data.rulers[s.civId].az)
	var rt := I18n.ruler_title(s.civId, ruler)
	var who: String = names[ruler] + (" (" + rt + ")" if rt != "" else "")
	if s.get("rulerId") is String:
		# a roster ruler (the 10+1 army) sits: its own name
		who = I18n.ruler_name({"civId": s.civId, "rulerId": s.rulerId, "ruler": ruler})
	var detail := _text("%s · %s" % [who, I18n.civ_short(s.civId)], 14, Color(Data.civs[s.civId].color).lightened(0.45))
	detail.clip_text = true
	detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(detail)
	# ready or waiting
	var ready: bool = s.get("ready", host)
	var chip := _text(("✓ " + I18n.upper(I18n.t("Hazır"))) if ready else ("⏳ " + I18n.upper(I18n.t("Gözləyir"))), 13, Color("9be38f") if ready else Color("f2c76e"))
	chip.name = "Ready" if ready else "Waiting"
	v.add_child(chip)
	if not s.get("isYou", false):
		var right := VBoxContainer.new()
		right.alignment = BoxContainer.ALIGNMENT_CENTER
		right.add_theme_constant_override("separation", int(4 * _u))
		h.add_child(right)
		var fr := CenterContainer.new()
		fr.custom_minimum_size = Vector2(124, 42)
		right.add_child(fr)
		_friend_control(s, fr)
		if index >= 0:
			var rep := Report.button(self, {"gameId": game_id, "seat": index}, str(s.name))
			rep.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			right.add_child(rep)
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
