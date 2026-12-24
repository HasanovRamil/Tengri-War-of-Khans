class_name Friends
extends Control
## Friends: add by username, answer requests, see who's online, accept game invitations.
## From the waiting room (invite_game set) the same list invites friends to that game.

const Report := preload("res://scripts/ui/report.gd")

static var invite_game := "" ## a game id: the screen invites friends to it

var data := {}
var error := ""
var info := ""
var busy := false
var invited: Array = []
var tab := "friends" ## "friends" or "requests" (incoming and sent)
var _name_edit: LineEdit
var _name := ""


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_meta("keep_scroll", true)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if not Net.logged_in():
		App.go.call_deferred("account")
		return
	Net.friends_changed.connect(refresh)
	_build()
	refresh()


func _back() -> void:
	if invite_game != "":
		Lobby.game_id = invite_game
		invite_game = ""
		App.go("lobby")
	else:
		App.go("online")


func refresh() -> void:
	var r: Dictionary = await Net.call_api("GET", "/api/friends")
	if not is_inside_tree():
		return
	if r.ok:
		data = r.data
		error = ""
	else:
		error = r.error
	# a rebuild while a name is being typed would close the phone's keyboard
	if not data.is_empty() and error == "" and _name_edit != null and is_instance_valid(_name_edit) and _name_edit.has_focus():
		return
	_build()


## A call, then the list again; done = the line to show after it worked
func act(method: String, path: String, body, done := "") -> bool:
	busy = true
	error = ""
	info = ""
	_build()
	var r: Dictionary = await Net.call_api(method, path, body)
	busy = false
	if r.ok:
		info = done
	else:
		error = r.error
	await refresh()
	return r.ok


static func seen(f: Dictionary) -> String:
	if f.get("online", false):
		return "🟢 " + I18n.t("onlayn")
	if f.get("lastSeen") == null:
		return "⚪ " + I18n.t("oflayn")
	var minutes := roundi((Time.get_unix_time_from_system() * 1000.0 - float(f.lastSeen)) / 60000.0)
	if minutes < 60:
		return "⚪ " + I18n.t("{n} dəq əvvəl", {"n": minutes})
	var h := roundi(minutes / 60.0)
	if h < 48:
		return "⚪ " + I18n.t("{n} saat əvvəl", {"n": h})
	return "⚪ " + I18n.t("{n} gün əvvəl", {"n": roundi(h / 24.0)})


var _u := 1.0
var _wide := false


func _build() -> void:
	if _name_edit != null and is_instance_valid(_name_edit):
		_name = _name_edit.text
	_name_edit = null
	var parts := Yurt.frame(self, I18n.t("Dost dəvət et") if invite_game != "" else I18n.t("Dostlar"), _back, {"no_panel": true})
	_u = parts.u
	_wide = parts.wide
	var body: VBoxContainer = parts.body
	body.add_theme_constant_override("separation", int(14 * _u))
	if invite_game == "":
		# adding a friend by name: the field and the gold button (mock-up 23)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", int(10 * _u))
		var f := Yurt.field("", I18n.t("İstifadəçi adı"), _name, "user", false, 54.0 * _u)
		f[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_name_edit = f[1]
		_name_edit.text_submitted.connect(func(_t): _add())
		row.add_child(f[0])
		var add := Yurt.gold_button(I18n.upper(I18n.t("Əlavə et")), _add, not busy, 54.0 * _u)
		add.name = "Add"
		row.add_child(add)
		body.add_child(row)
		# my invite code and link; a gift for both after the friend's first online game (ui/invite_sheet.gd)
		var inv := Yurt.gold_button(I18n.upper(I18n.t("Dostunu dəvət et")), func(): InviteSheet.open(self, refresh), true, 54.0 * _u)
		inv.name = "InviteFriend"
		body.add_child(inv)
	else:
		var l := _text(I18n.t("Dəvət dostunun \"Dostlar\" səhifəsində görünəcək, o bir toxunuşla oyuna qoşula bilər."), 17, Yurt.SOFT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(l)
	if info != "":
		var il := _text(info, 18, Color("7fd6c9"))
		il.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(il)
	if error != "":
		var el := _text(error, 18, Color("ff8a80"))
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(el)
	if data.is_empty():
		if error == "":
			body.add_child(_text(I18n.t("Yüklənir…"), 18, Yurt.SOFT))
		return

	if invite_game == "" and data.invites.size():
		var sec := _section(I18n.t("Oyun dəvətləri"))
		body.add_child(sec[0])
		for iv in data.invites:
			sec[1].add_child(_item(I18n.t("{name} səni oyuna çağırır", {"name": iv.from}), "#%s · %s" % [iv.code, I18n.t("{a}/{b} oyunçu", {"a": iv.seats, "b": iv.maxHumans})], [
				[I18n.t("Qoşul"), func(): _join(str(iv.code)), "main"],
				["✕", func(): act("POST", "/api/invites/dismiss", {"gameId": iv.gameId}), "second"],
				Report.button(self, {"userId": str(iv.get("fromId", ""))}, str(iv.from)),
			], true))
	# my friends, or the requests (to me and from me), one tab each
	var req_n: int = data.incoming.size() + data.outgoing.size()
	var show := tab if invite_game == "" else "friends"
	if invite_game == "":
		body.add_child(Yurt.tabs([["friends", "%s (%d)" % [I18n.t("Dostlar"), data.friends.size()]], ["requests", "%s (%d)" % [I18n.t("İstəklər"), req_n]]], show, func(id: String): tab = id; _build(), 52.0 * _u))
	if show == "requests":
		if data.incoming.size():
			var sec := _section(I18n.t("Dostluq istəkləri"))
			body.add_child(sec[0])
			for f in data.incoming:
				sec[1].add_child(_item(f.name, "", [
					[I18n.t("Qəbul et"), func(): act("POST", "/api/friends/accept", {"id": f.id}), "main"],
					["✕", func(): act("POST", "/api/friends/remove", {"id": f.id}), "second"],
					Report.button(self, {"userId": f.id}, f.name),
				], false, true))
		if data.outgoing.size():
			var sec := _section(I18n.t("Gözləyən istəklər"))
			body.add_child(sec[0])
			for f in data.outgoing:
				sec[1].add_child(_item(f.name, "", [[I18n.t("Ləğv et"), func(): act("POST", "/api/friends/remove", {"id": f.id}), "second"], Report.button(self, {"userId": f.id}, f.name)], false, true))
		if req_n == 0:
			var none := _text(I18n.t("Hələ istək yoxdur"), 17, Yurt.SOFT)
			none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			body.add_child(none)
		return
	if data.friends.is_empty():
		var empty := _text(I18n.t("Hələ dostun yoxdur. Yuxarıda istifadəçi adını yazıb əlavə et."), 17, Yurt.SOFT)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(empty)
		return
	var box := _section("")
	body.add_child(box[0])
	var grid := GridContainer.new()
	grid.columns = 2 if _wide else 1
	grid.add_theme_constant_override("h_separation", int(10 * _u))
	grid.add_theme_constant_override("v_separation", int(10 * _u))
	box[1].add_child(grid)
	# online friends first
	var list: Array = data.friends.duplicate()
	list.sort_custom(func(a, b): return a.get("online", false) and not b.get("online", false))
	for f in list:
		var row: Array = []
		if invite_game != "":
			var done: bool = invited.has(f.id)
			row.append(["✓" if done else I18n.t("Dəvət et"), func(): _invite(f), "main" if not done else "second"])
		else:
			# invite: a new room with them invited as soon as it is made
			row.append([I18n.t("Dəvət et"), func(): _invite_new(f), "main" if f.get("online", false) else "second"])
			row.append(["✕", func(): act("POST", "/api/friends/remove", {"id": f.id}), "second"])
			row.append(Report.button(self, {"userId": f.id}, f.name))
		var it := _item(f.name, seen(f), row, false, true, f.get("online", false))
		it.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(it)


## A section on the yurt: its title between the lines (when there is one), then the carved box
func _section(title: String) -> Array:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Yurt.box_of("yt_panel_s", 43, 1.0, Vector4(18, 16, 18, 18) * _u))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(10 * _u))
	if title != "":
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


## One card: [face] name / line (/ online chip), then buttons [[text, callback, kind], ...]
func _item(name: String, line: String, buttons: Array, gold := false, avatar := false, online = null) -> Control:
	var p := PanelContainer.new()
	# the wooden card; a game invite glows gold
	var sb := Yurt.box_of("lp_wood", 18, 1.0, Vector4(12, 10, 12, 10) * _u)
	if gold:
		sb.modulate_color = Color(1.25, 1.12, 0.85)
	p.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(10 * _u))
	p.add_child(h)
	if avatar:
		# a player has no ruler picture of their own: "?" in the carved square
		h.add_child(_unknown_face(64.0 * _u))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", int(2 * _u))
	h.add_child(v)
	var nl := _text(I18n.upper(name) if avatar else name, 19, Yurt.CREAM)
	nl.clip_text = true
	nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(nl)
	if line != "":
		# "● onlayn" in green, or when they were last seen
		var ll := _text(line, 14, Color("9be38f") if online == true else Yurt.SOFT)
		ll.clip_text = true
		v.add_child(ll)
	var bx := HBoxContainer.new()
	bx.add_theme_constant_override("separation", int(6 * _u))
	bx.alignment = BoxContainer.ALIGNMENT_END
	h.add_child(bx)
	for b in buttons:
		if b is Control:
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			bx.add_child(b)
			continue
		var x: Button
		if b[0].length() <= 2:
			x = Yurt.plate_button(b[0], b[1], null, not busy, 44.0 * _u)
			x.custom_minimum_size.x = 44.0 * _u
		elif b[2] == "main":
			x = Yurt.gold_button(I18n.upper(b[0]), b[1], not busy, 44.0 * _u)
		else:
			x = Yurt.plate_button(b[0], b[1], null, not busy, 44.0 * _u)
		x.autowrap_mode = TextServer.AUTOWRAP_OFF
		x.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bx.add_child(x)
	return p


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
	var q := Home.outlined("?", d * 0.6, Yurt.LABEL_GOLD, d)
	c.add_child(q)
	q.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


## "Dəvət et" outside a room: make a new room, and the friend is invited as soon as it is made
func _invite_new(f: Dictionary) -> void:
	Setup.mode = "create"
	Setup.invite_after = [f.id]
	App.go("setup")


func _add() -> void:
	var n := _name_edit.text.strip_edges() if _name_edit != null else ""
	if n == "" or busy:
		return
	if await act("POST", "/api/friends/request", {"name": n}, I18n.t("İstək göndərildi")):
		_name = ""
		if _name_edit != null:
			_name_edit.text = ""


func _invite(f: Dictionary) -> void:
	if invited.has(f.id):
		return
	if await act("POST", "/api/games/%s/invite" % invite_game, {"friendId": f.id}, I18n.t("{name} dəvət olundu", {"name": f.name})):
		invited.append(f.id)
		_build()


func _join(code: String) -> void:
	Setup.mode = "join"
	Setup.join_code = code
	App.go("setup")
