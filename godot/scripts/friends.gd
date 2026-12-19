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


func _build() -> void:
	if _name_edit != null and is_instance_valid(_name_edit):
		_name = _name_edit.text
	_name_edit = null
	var parts := UiKit.nav_page(self, "online", I18n.t("Dost dəvət et") if invite_game != "" else I18n.t("Dostlar"), _back)
	var body: VBoxContainer = parts[0]
	if invite_game == "":
		# adding a friend by name, in a yurt box at the top
		var add_box := PanelContainer.new()
		add_box.add_theme_stylebox_override("panel", Yurt.section_box(18))
		body.add_child(add_box)
		var av := VBoxContainer.new()
		av.add_theme_constant_override("separation", 8)
		add_box.add_child(av)
		av.add_child(Yurt.section(I18n.t("Dost əlavə et"), 20))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_name_edit = UiKit.input(I18n.t("İstifadəçi adı"), _name)
		_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_name_edit.text_submitted.connect(func(_t): _add())
		row.add_child(_name_edit)
		var add := UiKit.button(I18n.t("Əlavə et"), _add, "main", not busy)
		add.custom_minimum_size.x = 150
		row.add_child(add)
		av.add_child(row)
	else:
		body.add_child(UiKit.label(I18n.t("Dəvət dostunun \"Dostlar\" səhifəsində görünəcək, o bir toxunuşla oyuna qoşula bilər."), 19, UiKit.DIM))
	if info != "":
		body.add_child(UiKit.label(info, 20, UiKit.TURQ, true))
	if error != "":
		body.add_child(UiKit.label(error, 20, Color("ff8a80"), true))
	if data.is_empty():
		if error == "":
			body.add_child(UiKit.label(I18n.t("Yüklənir…"), 20, UiKit.DIM))
		return

	if invite_game == "" and data.invites.size():
		body.add_child(Yurt.section(I18n.t("Oyun dəvətləri"), 20))
		for iv in data.invites:
			body.add_child(_item(I18n.t("{name} səni oyuna çağırır", {"name": iv.from}), "#%s · %s" % [iv.code, I18n.t("{a}/{b} oyunçu", {"a": iv.seats, "b": iv.maxHumans})], [
				[I18n.t("Qoşul"), func(): _join(str(iv.code)), "main"],
				["✕", func(): act("POST", "/api/invites/dismiss", {"gameId": iv.gameId}), "second"],
				Report.button(self, {"userId": str(iv.get("fromId", ""))}, str(iv.from)),
			], true))
	# my friends, or the requests (to me and from me), one tab each
	var req_n: int = data.incoming.size() + data.outgoing.size()
	var show := tab if invite_game == "" else "friends"
	if invite_game == "":
		body.add_child(Yurt.tabs([["friends", "%s (%d)" % [I18n.t("Dostlar"), data.friends.size()]], ["requests", "%s (%d)" % [I18n.t("İstəklər"), req_n]]], show, func(id: String): tab = id; _build(), 52))
	if show == "requests":
		if data.incoming.size():
			body.add_child(Yurt.section(I18n.t("Dostluq istəkləri"), 20))
		for f in data.incoming:
			body.add_child(_item(f.name, "", [
				[I18n.t("Qəbul et"), func(): act("POST", "/api/friends/accept", {"id": f.id}), "main"],
				["✕", func(): act("POST", "/api/friends/remove", {"id": f.id}), "second"],
				Report.button(self, {"userId": f.id}, f.name),
			], false, true))
		if data.outgoing.size():
			body.add_child(Yurt.section(I18n.t("Gözləyən istəklər"), 20))
		for f in data.outgoing:
			body.add_child(_item(f.name, "", [[I18n.t("Ləğv et"), func(): act("POST", "/api/friends/remove", {"id": f.id}), "second"], Report.button(self, {"userId": f.id}, f.name)], false, true))
		if req_n == 0:
			var none := UiKit.label(I18n.t("Hələ istək yoxdur"), 19, UiKit.DIM)
			none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			body.add_child(none)
		return
	if data.friends.is_empty():
		var empty := UiKit.label(I18n.t("Hələ dostun yoxdur. Yuxarıda istifadəçi adını yazıb əlavə et."), 19, UiKit.DIM)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(empty)
	for f in data.friends:
		var btn: Array
		if invite_game != "":
			var done: bool = invited.has(f.id)
			btn = ["✓" if done else I18n.t("Dəvət et"), func(): _invite(f), "main" if not done else "second"]
		else:
			btn = [I18n.t("Sil"), func(): act("POST", "/api/friends/remove", {"id": f.id}), "second"]
		var row: Array = [btn]
		if invite_game == "":
			row.append(Report.button(self, {"userId": f.id}, f.name))
		body.add_child(_item(f.name, seen(f), row, false, true))


## One row: [letter] name / line, then buttons [[text, callback, kind], ...]
func _item(name: String, line: String, buttons: Array, gold := false, avatar := false) -> Control:
	var p := PanelContainer.new()
	# the carved yurt box, drawn small; a game invite glows gold
	var sb := Yurt.box_of("yt_panel_s", 43, 0.42, Vector4(14, 10, 14, 10))
	if gold:
		sb.modulate_color = Color(1.25, 1.12, 0.85)
	p.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)
	if avatar:
		h.add_child(Profile.avatar(name, 52))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(UiKit.label(name, 21, UiKit.TEXT, true))
	if line != "":
		v.add_child(UiKit.label(line, 17, UiKit.DIM))
	for b in buttons:
		if b is Control:
			h.add_child(b)
			continue
		var x := UiKit.button(b[0], b[1], b[2], not busy)
		x.custom_minimum_size = Vector2(56 if b[0].length() <= 2 else 120, 52)
		h.add_child(x)
	return p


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
