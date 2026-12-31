class_name Profile
extends Control
## The player's profile, in the look of ui/tg.gd: the card, the record, the collection, the achievements, the account.

const Tg := preload("res://scripts/ui/tg.gd")
const RED := Color("ffa08c")

static var return_to_scene := "home"

## The player's face: the best ruler they own (Göktürk's free khan otherwise)
static func face_texture() -> Texture2D:
	var store = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Store")
	var pick := ["gokturk", 0]
	if store != null:
		var best := -1
		for civ in Data.civ_ids:
			var lvl: int = store.best_ruler(civ)
			if lvl > best:
				best = lvl
				pick = [civ, lvl]
	var p := "res://art/portraits/%s_%d.webp" % pick
	if ResourceLoader.exists(p):
		return load(p)
	return MapArt.portrait(pick[0])


var me := {}
var error := ""
var deleting := false
var del_error := ""
var busy := false
var _pass: LineEdit
## Hesab → change the name or the e-mail: "" / "name" / "email" / "emailCode"
var editing := ""
var edit_error := ""
var edit_info := ""
var new_email := ""
var _edit_inputs := {}
var _body: VBoxContainer
var _wide := false


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_meta("keep_scroll", true)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if not Net.logged_in():
		App.go.call_deferred("account")
		return
	Store.changed.connect(_on_store_changed)
	Awards.changed.connect(_on_store_changed)
	_build()
	var r: Dictionary = await Net.call_api("GET", "/api/me")
	if not is_inside_tree():
		return
	if r.ok:
		me = r.data
		Store.sync_account()
		Awards.refresh()
	else:
		error = r.error
	_build()
	# my finished online games (the online screen lists only the running ones)
	var gr: Dictionary = await Net.call_api("GET", "/api/games")
	if not is_inside_tree():
		return
	if gr.ok and gr.data is Array:
		finished = gr.data.filter(func(g): return g is Dictionary and str(g.get("status", "")) == "over")
		_build()
	resized.connect(_on_resized)


func _on_store_changed() -> void:
	if is_inside_tree():
		_build()


func _on_resized() -> void:
	_build()


func _build() -> void:
	var parts := Tg.page(self, I18n.t("Profil"), func(): App.go(return_to_scene), {"bar": false, "page": "profile"})
	_body = parts.body
	_wide = parts.wide
	_u = parts.u
	_build_content()


var _u := 1.0
## my finished online games (GET /api/games, status over), newest first
var finished: Array = []
var _finished_shown := 5
## «Hesab ayarları» open: the name, e-mail, password and delete buttons
var account_open := false


## The player's card (picture, name, level and XP), the record, the ruler collection, the achievements, the
## finished games, and the account (friends, the Qut history, settings, log out). A PC window shows the card and
## the account at the left. Every number is the account's own (GET /api/me, the wallet, the achievements).
func _build_content() -> void:
	var left: VBoxContainer = _body
	var right: VBoxContainer = _body
	if _wide:
		var cols := _h(16)
		_body.add_child(cols)
		left = _v(8)
		right = _v(8)
		right.size_flags_stretch_ratio = 1.15
		cols.add_child(left)
		cols.add_child(right)
	if error != "":
		left.add_child(_t(error, 17, RED))
	left.add_child(_hero())
	right.add_child(_stats())
	right.add_child(_collection())
	right.add_child(_achievements_panel())
	if not finished.is_empty():
		right.add_child(_finished_panel())
	left.add_child(_actions())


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


## My rulers, the rarest first
func _mine() -> Array:
	Data.ensure()
	var order := {}
	var out := []
	for id in Data.roster:
		order[id] = order.size()
		if Store.owns_ruler(id):
			out.append(Data.roster[id])
	var rank := func(r: Dictionary) -> int: return CollectionScreen.rar_i(r) * 10000 - int(order.get(r.id, 0))
	out.sort_custom(func(a, b): return rank.call(a) > rank.call(b))
	return out


func _face(r: Dictionary) -> Texture2D:
	var card := CollectionScreen.portrait(r)
	return card if card != null else MapArt.portrait(String(r.civId))


## The player's card: the best ruler they have, the name, the level and its XP, the e-mail
func _hero() -> PanelContainer:
	var hero := Tg.plate(Tg.PANEL, Vector2(8, 8) * _u)
	hero.name = "PlayerCard"
	var hr := _h(14)
	hero.add_child(hr)
	var mine := _mine()
	var ground := Tg.plate(Color("1f626a"), Vector2(2, 2) * _u)
	ground.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ground.add_child(Tg.pic(_face(mine[0]) if not mine.is_empty() else face_texture(), Vector2(114, 114) * _u))
	hr.add_child(ground)
	var id := _v(4)
	id.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hr.add_child(id)
	var full := str(me.get("name", Net.user_name))
	var nm := Tg.label(full, 25.0 * _u, Tg.TEXT, (168.0 if not _wide else 188.0) * _u, Tg.TITLE)
	nm.name = "Name"
	nm.custom_minimum_size.y = nm.size.y
	var nr := _h(2)
	nr.add_child(nm)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# a friend is added by this name
	nr.add_child(Tg.copy_sign(full, _u, "", 36.0))
	id.add_child(nr)
	var w: Dictionary = Store.wallet
	if w.has("level"):
		var line := _h(8)
		var lv := _t(I18n.t("Səviyyə {n}", {"n": int(w.level)}), 16, Tg.LIGHT_GOLD, false, Tg.HEAVY)
		lv.name = "Level"
		line.add_child(lv)
		id.add_child(line)
		if w.has("xpNeed"):
			var xin := int(w.get("xpIn", 0))
			var need := maxi(1, int(w.get("xpNeed", 1)))
			line.add_child(Tg.words("%s/%s XP" % [Yurt._thousands(xin), Yurt._thousands(need)], 16 * _u, Tg.TEXT, false, Tg.HEAVY))
			id.add_child(Tg.progress(float(xin) / need, _u))
	if me.get("email", "") != "":
		id.add_child(_t(str(me.email), 15, Tg.MUTED, false, Tg.BODY))
	if bool(me.get("premium", Store.premium)):
		var ph := _h(5)
		ph.add_child(Tg.pic(UiKit.art("tg_i_crown"), Vector2(18, 18) * _u))
		ph.add_child(_t(I18n.t("Premium"), 16, Tg.LIGHT_GOLD, true, Tg.HEAVY))
		id.add_child(ph)
	return hero


func _title(text: String) -> Label:
	return _t(text, 21, Tg.TEXT, true, Tg.TITLE)


## The record: six tiles from the account (games, wins, losses, win rate, playing now, friends)
func _stats() -> Control:
	var v := _v(6)
	v.name = "OnlineStatsSection"
	v.add_child(_title(I18n.t("Statistika")))
	var stats: Dictionary = me.get("stats", {})
	var played := int(stats.get("played", 0))
	var won := int(stats.get("won", 0))
	var rate := ("%.1f%%" % (float(won) * 100.0 / float(played))) if played > 0 else "—"
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", int(5 * _u))
	grid.add_theme_constant_override("v_separation", int(5 * _u))
	v.add_child(grid)
	for it in [["Onlayn oyunlar", str(played)], ["Qələbələr", str(won)], ["Məğlubiyyətlər", str(maxi(0, played - won))],
			["Qələbə faizi", rate], ["Davam edən", str(int(stats.get("playing", 0)))], ["Dostlar", str(int(stats.get("friends", 0)))]]:
		var t := Tg.plate(Tg.PANEL, Vector2(4, 7) * _u)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.custom_minimum_size = Vector2(100, 62) * _u
		var tv := _v(0)
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		t.add_child(tv)
		for x in [_t(it[1], 23, Tg.TEXT, true, Tg.HEAVY), _t(I18n.t(it[0]), 15, Tg.MUTED, true, Tg.BODY)]:
			x.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tv.add_child(x)
		grid.add_child(t)
	return v


## «Bitmiş oyunlarım»: my finished online games, each with «Nəticələr» (the last map and the score)
func _finished_panel() -> Control:
	var v := _v(5)
	v.name = "FinishedGames"
	var head := _h(8)
	head.add_child(_title(I18n.t("Bitmiş oyunlarım")))
	head.add_child(Tg.words(str(finished.size()), 17 * _u, Tg.LIGHT_GOLD, false, Tg.HEAVY))
	v.add_child(head)
	var i := 0
	for g in finished.slice(0, _finished_shown):
		var st: Dictionary = g.get("settings", {})
		var title := str(st.get("name", ""))
		var map_bits: Array = []
		for m in Data.game.mapSizes:
			if m.id == st.get("sizeId"):
				map_bits.append(I18n.t(m.name) + " %d×%d" % [m.size, m.size])
		for m in Data.game.mapTypes:
			if m.id == st.get("mapType"):
				map_bits.append(I18n.t(m.name))
		var map_line := " · ".join(PackedStringArray(map_bits))
		if title == "":
			title = map_line if map_line != "" else I18n.t("Adsız oyun")
			map_line = ""
		var line := I18n.t("Tamamlandı")
		if g.get("round") != null:
			line += " · " + I18n.t("Tur {n}", {"n": int(g.round)})
		if map_line != "":
			line += " · " + map_line
		var row := Tg.plate(Tg.PANEL, Vector2(12, 7) * _u)
		row.name = "FinishedRow%d" % i
		var h := _h(9)
		row.add_child(h)
		var tv := _v(0)
		tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(tv)
		tv.add_child(_t(title, 18, Tg.TEXT, false, Tg.HEAVY))
		tv.add_child(_t(line, 15, Tg.MUTED, true, Tg.BODY))
		var seats = g.get("seats", [])
		h.add_child(Tg.words("%d/%d" % [seats.size() if seats is Array else int(seats), int(st.get("maxHumans", 0))], 17 * _u, Tg.TEXT, false, Tg.HEAVY))
		var gid := str(g.get("id", ""))
		var b := Tg.fit(Tg.button(I18n.t("Nəticələr"), func(): App.open_online(gid), false, _u, 46.0, true, "", 17.0), 76.0, _u)
		b.name = "Results"
		b.custom_minimum_size.x = 106.0 * _u
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(b)
		v.add_child(row)
		i += 1
	if finished.size() > _finished_shown:
		var more := Tg.button(I18n.t("Daha çox göstər ({n})", {"n": finished.size() - _finished_shown}), func():
			_finished_shown += 10
			_build(), false, _u, 46.0, true, "", 17.0)
		more.name = "FinishedMore"
		v.add_child(more)
	return v


## "Title  have / total", a bar, three pictures and the way to the page
func _pack(title: String, have: int, total: int, pics: Array, none: String, go: Button) -> PanelContainer:
	var p := Tg.plate(Tg.PANEL, Vector2(14, 10) * _u)
	var v := _v(8)
	p.add_child(v)
	var head := _h(8)
	head.add_child(_t(title, 20, Tg.TEXT, true, Tg.TITLE))
	head.add_child(Tg.words("%d / %d" % [have, total], 17 * _u, Tg.LIGHT_GOLD, false, Tg.HEAVY))
	v.add_child(head)
	v.add_child(Tg.progress(float(have) / maxi(1, total), _u))
	var row := _h(6)
	v.add_child(row)
	for x in pics:
		row.add_child(x)
	if pics.is_empty():
		row.add_child(_t(none, 16, Tg.MUTED, true, Tg.BODY))
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(go)
	return p


## The ruler collection: how many of the whole roster, the three rarest, the way to the collection
func _collection() -> PanelContainer:
	var mine := _mine()
	var pics := []
	for f in mine.slice(0, 3):
		var ground := Tg.plate(Color("1f626a"), Vector2.ONE * _u)
		ground.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ground.add_child(Tg.pic(_face(f), Vector2(50, 50) * _u))
		pics.append(ground)
	var go := Tg.fit(Tg.button(I18n.t("Kolleksiyaya bax"), func():
		CollectionScreen.return_to_scene = "profile"
		App.go("collection"), false, _u, 48.0, true, "", 17.0), 118.0, _u)
	go.name = "OpenStore"
	var p := _pack(I18n.t("Kolleksiya"), mine.size(), Data.roster.size(), pics, I18n.t("Hələ hökmdar almamısan"), go)
	p.name = "RulerCollectionSection"
	return p


## Achievements: how many are open, the three latest medals, the way to the page
func _achievements_panel() -> PanelContainer:
	var open: Array = Awards.unlocked_ids().filter(func(id): return not Achievements.by_id(id).is_empty())
	open.sort_custom(func(x, y): return Awards.unlocked_at(x) > Awards.unlocked_at(y))
	var go := Tg.fit(Tg.button(I18n.t("Hamısına bax"), _to_achievements, false, _u, 48.0, true, "", 17.0), 118.0, _u)
	go.name = "OpenAchievements"
	var p := _pack(I18n.t("Nailiyyətlər"), open.size(), Achievements.data().achievements.size(),
		open.slice(0, 3).map(func(id): return Awards.medal(Achievements.by_id(id), roundi(56 * _u), true)), I18n.t("Hələ nailiyyət yoxdur"), go)
	p.name = "AchievementsSection"
	return p


func _to_achievements() -> void:
	AchievementsScreen.return_to_scene = "profile"
	App.go("achievements")


## Friends, the Qut history, account settings (name, e-mail, password, delete), log out
func _actions() -> Control:
	var v := _v(5)
	v.name = "AccountSection"
	v.add_child(_title(I18n.t("Hesab və hərəkətlər")))
	v.add_child(_row("Friends", "Dostlar", "tg_i_people", func(): Friends.invite_game = ""; App.go("friends")))
	v.add_child(_row("QutHistory", "Qut tarixçəsi", "tg_i_coin", func(): LedgerScreen.return_to_scene = "profile"; App.go("ledger")))
	var sv := _v(0)
	v.add_child(sv)
	sv.add_child(_row("AccountSettings", "Hesab ayarları", "tg_i_gear", func(): account_open = not account_open; editing = ""; deleting = false; _build(), 2 if account_open else 1))
	if account_open or editing != "" or deleting:
		var box := Tg.plate(Tg.PANEL, Vector2(10, 0) * _u)
		(box.get_theme_stylebox("panel") as StyleBoxFlat).content_margin_bottom = 10.0 * _u
		sv.add_child(box)
		var bv := _v(8)
		box.add_child(bv)
		if account_open:
			var acts := GridContainer.new()
			acts.columns = 2
			acts.add_theme_constant_override("h_separation", int(6 * _u))
			acts.add_theme_constant_override("v_separation", int(6 * _u))
			bv.add_child(acts)
			for x in [["ChangePassword", "Şifrəni dəyiş", func():
						AccountScreen.start_mode = "reset"
						AccountScreen.start_email = str(me.get("email", ""))
						AccountScreen.return_to_scene = "profile"
						App.go("account")],
					["ChangeName", "Adı dəyiş", func(): _edit("name")], ["ChangeEmail", "E-poçtu dəyiş", func(): _edit("email")],
					["DeleteAccount", "Hesabı sil", func(): deleting = true; editing = ""; _build()]]:
				var b := Tg.flat(I18n.t(x[1]), "", x[2], _u, 46.0)
				b.name = x[0]
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				(b.get_theme_stylebox("normal") as StyleBoxFlat).bg_color = Tg.TILE
				if x[0] == "DeleteAccount":
					b.add_theme_color_override("font_color", RED)
				acts.add_child(b)
		if editing != "":
			_build_edit_form(bv)
		if deleting:
			_build_delete_form(bv)
	v.add_child(_row("Logout", "Çıxış", "tg_i_exit", _sign_out, 0))
	return v


func _sign_out() -> void:
	App.push.forget()
	Net.logout()
	App.go("home")


## A row to tap: the icon, the words and an arrow (0 none, 1 right, 2 down)
func _row(id: String, text: String, icon: String, cb: Callable, arrow := 1) -> PanelContainer:
	var p := Tg.plate(Tg.PANEL, Vector2(14, 5) * _u)
	p.custom_minimum_size.y = 54.0 * _u
	var h := _h(13)
	p.add_child(h)
	h.add_child(Tg.pic(UiKit.art(icon), Vector2(26, 26) * _u))
	h.add_child(_t(I18n.t(text), 18, Tg.TEXT, true, Tg.HEAVY))
	if arrow > 0:
		var a := Control.new()
		a.custom_minimum_size = Vector2(18, 18) * _u
		a.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		a.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var u := _u
		a.draw.connect(func():
			var pts := [Vector2(5, 2), Vector2(13, 9), Vector2(5, 16)] if arrow == 1 else [Vector2(2, 5), Vector2(9, 13), Vector2(16, 5)]
			a.draw_polyline(PackedVector2Array(pts.map(func(q): return q * u)), Tg.RIM, 3.0 * u, true))
		h.add_child(a)
	var b := Tg.tap(null, Rect2(), cb)
	b.name = id
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.tooltip_text = I18n.t(text)
	p.add_child(b)
	return p


## The two buttons of a form: "Ləğv et" and the one that does it
func _form_buttons(v: VBoxContainer, cancel: Callable, text: String, go: Callable, gold: bool) -> void:
	var row := _h(8)
	v.add_child(row)
	for b in [Tg.button(I18n.t("Ləğv et"), cancel, false, _u, 50.0, true, "", 18.0),
			Tg.button(I18n.t("Gözlə…") if busy else I18n.t(text), go, gold, _u, 50.0, not busy, "", 18.0)]:
		Tg.fit(b, 124.0, _u)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)


func _build_delete_form(v: VBoxContainer) -> void:
	v.add_child(_t(I18n.t("Hesabı həmişəlik sil"), 20, RED, true, Tg.TITLE))
	v.add_child(_t(I18n.t("İstifadəçi adın, e-poçtun və şifrən serverdən silinəcək. Davam edən onlayn oyunlarda imperiyan kompüterə veriləcək. Bu geri qaytarılmır."), 16, Tg.TEXT, true, Tg.BODY))
	var pf := Tg.named_field(I18n.t("Şifrə"), "", "", _u, true)
	_pass = pf[1]
	v.add_child(pf[0])
	if del_error != "":
		v.add_child(_t(del_error, 16, RED))
	_form_buttons(v, func(): deleting = false; del_error = ""; _build(), "Sil", _delete, false)


func _delete() -> void:
	var pw := _pass.text
	if pw == "":
		del_error = I18n.t("Şifrəni yaz")
		_build()
		return
	busy = true
	_build()
	var r: Dictionary = await Net.call_api("POST", "/api/me/delete", {"password": pw})
	busy = false
	if not r.ok:
		del_error = r.error
		_build()
		return
	Net.logout()
	App.go("home")


func _edit(what: String) -> void:
	editing = what
	_edit_inputs = {}
	deleting = false
	edit_error = ""
	edit_info = ""
	_build()


## Hesab → a new name, or a new e-mail confirmed by a code mailed to it
func _build_edit_form(v: VBoxContainer) -> void:
	# the page rebuilds itself (store, achievements, resize): keep what was typed
	var typed := {}
	for k in _edit_inputs:
		if is_instance_valid(_edit_inputs[k]):
			typed[k] = (_edit_inputs[k] as LineEdit).text
	_edit_inputs = {}
	var add_input := func(key: String, title: String, hint: String, value := "", secret := false) -> LineEdit:
		var f := Tg.named_field(title, hint, typed.get(key, value), _u, secret)
		var e: LineEdit = f[1]
		e.text_submitted.connect(func(_x): _save_edit())
		_edit_inputs[key] = e
		v.add_child(f[0])
		return e
	match editing:
		"name":
			v.add_child(_t(I18n.t("Adı dəyiş"), 20, Tg.TEXT, true, Tg.TITLE))
			v.add_child(_t(I18n.t("3–20 simvol: hərf, rəqəm, _ və ya . Yeni ad dərhal hər yerdə görünür, davam edən oyunlarda da."), 16, Tg.MUTED, true, Tg.BODY))
			add_input.call("username", I18n.t("Yeni istifadəçi adı"), "", str(me.get("name", Net.user_name)))
		"email":
			v.add_child(_t(I18n.t("E-poçtu dəyiş"), 20, Tg.TEXT, true, Tg.TITLE))
			v.add_child(_t(I18n.t("Yeni ünvana 6 rəqəmli kod göndərəcəyik. Kodu yazana qədər köhnə e-poçt qalır."), 16, Tg.MUTED, true, Tg.BODY))
			var e: LineEdit = add_input.call("email", I18n.t("E-poçt"), "ad@gmail.com", new_email)
			e.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
			add_input.call("password", I18n.t("İndiki şifrə"), "", "", true)
		"emailCode":
			v.add_child(_t(I18n.t("E-poçtu təsdiqlə"), 20, Tg.TEXT, true, Tg.TITLE))
			var c: LineEdit = add_input.call("code", I18n.t("6 rəqəmli kod"), "000000", "")
			c.max_length = 6
			Tg.paste_sign(c, _u, "\\d{6}")
			c.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	if edit_info != "":
		v.add_child(_t(edit_info, 16, Tg.LIGHT_GOLD))
	if edit_error != "":
		v.add_child(_t(edit_error, 16, RED))
	_form_buttons(v, func(): editing = ""; edit_error = ""; edit_info = ""; _build(), {"name": "Yadda saxla", "email": "Kodu göndər", "emailCode": "Təsdiqlə"}[editing], _save_edit, true)
	if editing == "emailCode":
		v.add_child(Tg.button(I18n.t("Kod gəlmir? E-poçtu düzəlt"), func(): _edit("email"), false, _u, 46.0, true, "", 16.0))


func _save_edit() -> void:
	if busy:
		return
	var val := {}
	for k in _edit_inputs:
		val[k] = (_edit_inputs[k] as LineEdit).text.strip_edges()
	edit_error = ""
	var r: Dictionary
	match editing:
		"name":
			if val.username == str(me.get("name", "")):
				editing = ""
				_build()
				return
			busy = true
			_build()
			r = await Net.change_username(val.username)
		"email":
			new_email = val.email
			if new_email == "" or val.password == "":
				edit_error = I18n.t("E-poçtu və şifrəni yaz")
				_build()
				return
			busy = true
			_build()
			r = await Net.start_email_change(new_email, val.password)
		"emailCode":
			busy = true
			_build()
			r = await Net.finish_email_change(val.code)
	busy = false
	if not is_inside_tree():
		return
	if not r.ok:
		edit_error = r.error
		# a typo the server recognised: put its guess in the field, one more tap sends it
		var guess := str(r.get("params", {}).get("email", ""))
		if editing == "email" and guess != "":
			new_email = guess
			if is_instance_valid(_edit_inputs.get("email")):
				(_edit_inputs.email as LineEdit).text = guess
		_build()
		return
	match editing:
		"name":
			me.name = Net.user_name
			editing = ""
		"email":
			editing = "emailCode"
			edit_info = I18n.t("{email} ünvanına 6 rəqəmli kod göndərdik. Görmürsənsə, Spam qovluğuna bax.", {"email": new_email})
			if str(r.data.get("devCode", "")) != "":
				_build()
				(_edit_inputs.code as LineEdit).text = str(r.data.devCode)
				return
		"emailCode":
			me.email = new_email
			editing = ""
			edit_info = ""
	_build()
