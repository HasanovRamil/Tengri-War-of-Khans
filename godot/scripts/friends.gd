class_name Friends
extends Control
## Friends: add by username, answer requests, see who's online, accept game invitations.
## From the waiting room (invite_game set) the same list invites friends to that game.

const Report := preload("res://scripts/ui/report.gd")
const Tg := preload("res://scripts/ui/tg.gd")
const RED := Color("ffa08c")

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
		return I18n.t("onlayn")
	if f.get("lastSeen") == null:
		return I18n.t("oflayn")
	var minutes := roundi((Time.get_unix_time_from_system() * 1000.0 - float(f.lastSeen)) / 60000.0)
	if minutes < 60:
		return I18n.t("{n} dəq əvvəl", {"n": minutes})
	var h := roundi(minutes / 60.0)
	if h < 48:
		return I18n.t("{n} saat əvvəl", {"n": h})
	return I18n.t("{n} gün əvvəl", {"n": roundi(h / 24.0)})


var _u := 1.0
var _wide := false


func _build() -> void:
	if _name_edit != null and is_instance_valid(_name_edit):
		_name = _name_edit.text
	_name_edit = null
	var plain := invite_game == ""
	var parts := Tg.page(self, I18n.t("Dostlar") if plain else I18n.t("Dost dəvət et"), _back, {"bar": false, "qut": false, "page": "friends"})
	_u = parts.u
	_wide = parts.wide
	var u := _u
	var body: VBoxContainer = parts.body
	if plain:
		# adding a friend by name
		var row := Tg.row(u, 8.0)
		_name_edit = Tg.field(u, I18n.t("İstifadəçi adı"))
		_name_edit.text = _name
		_name_edit.text_submitted.connect(func(_t): _add())
		row.add_child(_name_edit)
		var add := Tg.button(I18n.t("Əlavə et"), _add, false, u, 46.0, not busy, "", 18.0)
		add.name = "Add"
		add.custom_minimum_size.x = 112.0 * u
		row.add_child(add)
		body.add_child(row)
		# my invite code and link; a gift for both after the friend's first online game (ui/invite_sheet.gd)
		var inv := Tg.button(I18n.t("Dostunu dəvət et"), func(): InviteSheet.open(self, refresh), true, u, 56.0, true, "", 21.0)
		inv.name = "InviteFriend"
		inv.custom_minimum_size.x = 340.0 * u
		inv.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if _wide else Control.SIZE_FILL
		body.add_child(inv)
	else:
		body.add_child(Tg.para(I18n.t("Dəvət dostunun \"Dostlar\" səhifəsində görünəcək, o bir toxunuşla oyuna qoşula bilər."), 16.0, u, Tg.MUTED, true, Tg.BODY))
	if info != "":
		body.add_child(Tg.para(info, 17.0, u, Tg.ONLINE))
	if error != "":
		body.add_child(Tg.para(error, 17.0, u, RED))
	if data.is_empty():
		if error == "":
			body.add_child(Tg.mid(I18n.t("Yüklənir…"), 17.0, u, Tg.MUTED))
		return

	if plain and data.invites.size():
		var sec := _section(body, I18n.t("Oyun dəvətləri"))
		for iv in data.invites:
			sec.add_child(_item(I18n.t("{name} səni oyuna çağırır", {"name": iv.from}), "#%s · %s" % [iv.code, I18n.t("{a}/{b} oyunçu", {"a": iv.seats, "b": iv.maxHumans})], [
				[I18n.t("Qoşul"), func(): _join(str(iv.code))],
				["✕", func(): act("POST", "/api/invites/dismiss", {"gameId": iv.gameId})],
				Report.button(self, {"userId": str(iv.get("fromId", ""))}, str(iv.from), u),
			], true))
	# my friends, or the requests (to me and from me), one tab each
	var req_n: int = data.incoming.size() + data.outgoing.size()
	var show := tab if plain else "friends"
	if plain:
		body.add_child(Tg.pills([["friends", "%s (%d)" % [I18n.t("Dostlar"), data.friends.size()]], ["requests", "%s (%d)" % [I18n.t("İstəklər"), req_n]]], show, func(id: String): tab = id; _build(), u))
	if show == "requests":
		if data.incoming.size():
			var sec := _section(body, I18n.t("Dostluq istəkləri"))
			for f in data.incoming:
				sec.add_child(_item(f.name, "", [
					[I18n.t("Qəbul et"), func(): act("POST", "/api/friends/accept", {"id": f.id})],
					["✕", func(): act("POST", "/api/friends/remove", {"id": f.id})],
					Report.button(self, {"userId": f.id}, f.name, u),
				]))
		if data.outgoing.size():
			var sec := _section(body, I18n.t("Gözləyən istəklər"))
			for f in data.outgoing:
				sec.add_child(_item(f.name, "", [[I18n.t("Ləğv et"), func(): act("POST", "/api/friends/remove", {"id": f.id})], Report.button(self, {"userId": f.id}, f.name, u)]))
		if req_n == 0:
			body.add_child(Tg.mid(I18n.t("Hələ istək yoxdur"), 17.0, u, Tg.MUTED, Tg.BODY))
		return
	if data.friends.is_empty():
		body.add_child(Tg.mid(I18n.t("Hələ dostun yoxdur. Yuxarıda istifadəçi adını yazıb əlavə et."), 17.0, u, Tg.MUTED, Tg.BODY))
		return
	var grid := GridContainer.new()
	grid.columns = 2 if _wide else 1
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", int(8 * u))
	grid.add_theme_constant_override("v_separation", int(5 * u))
	body.add_child(grid)
	# online friends first
	var list: Array = data.friends.duplicate()
	list.sort_custom(func(a, b): return a.get("online", false) and not b.get("online", false))
	for f in list:
		var row: Array = []
		if not plain:
			row.append(["" if invited.has(f.id) else I18n.t("Dəvət et"), func(): _invite(f)])
		else:
			# invite: a new room with them invited as soon as it is made
			row.append([I18n.t("Dəvət et"), func(): _invite_new(f)])
			row.append(["✕", func(): act("POST", "/api/friends/remove", {"id": f.id})])
			row.append(Report.button(self, {"userId": f.id}, f.name, u))
		grid.add_child(_item(f.name, seen(f), row, false, f.get("online", false)))


func _section(body: Control, title: String) -> VBoxContainer:
	var v := Tg.col(_u, 5.0)
	v.add_child(Tg.para(title, 20.0, _u, Tg.TEXT, true, Tg.TITLE))
	body.add_child(v)
	return v


## One row: name / line (green while online), then buttons [[text, callback], ...]; "" = done, "✕" = take away
func _item(name: String, line: String, buttons: Array, lit := false, online := false) -> Control:
	var u := _u
	var p := Tg.plate(Color("1f626a") if lit else Tg.PANEL, Vector2(12, 6) * u)
	(p.get_theme_stylebox("panel") as StyleBoxFlat).content_margin_right = 5.0 * u
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.custom_minimum_size.y = 60.0 * u
	var h := Tg.row(u, 3.0)
	p.add_child(h)
	var v := Tg.col(u, 0.0)
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	v.add_child(Tg.para(name, 18.0 if not lit else 17.0, u, Tg.TEXT, lit, Tg.HEAVY))
	if line != "":
		v.add_child(Tg.para(line, 15.0, u, Tg.ONLINE if online else Tg.TEXT if lit else Tg.MUTED, false, Tg.BOLD if online else Tg.BODY))
	for b in buttons:
		if b is Control:
			h.add_child(b)
		elif b[0] == "":
			h.add_child(Tg.sign_of("check", 24.0, Tg.ONLINE, u))
		elif b[0] == "✕":
			var x := Tg.cross(u, b[1], I18n.t("Sil"))
			x.disabled = busy
			h.add_child(x)
		else:
			var x := Tg.fit(Tg.button(b[0], b[1], false, u, 46.0, not busy, "", 17.0), 84.0, u)
			x.custom_minimum_size.x = 112.0 * u
			x.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(x)
	return p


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
