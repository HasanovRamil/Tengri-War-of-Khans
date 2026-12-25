class_name Profile
extends Control
## The player's profile in the yurt look of the mock-ups: the card, the record, the collection, the achievements, the account.

static var return_to_scene := "home"

## Compact avatar used by friends and other social lists.
static func avatar(player_name: String, size: int = 52) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(size, size)
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", UiKit.disc(UiKit.PANEL2, size, UiKit.GOLD))
	var initial := UiKit.title(I18n.upper(player_name.substr(0, 1)) if player_name != "" else "?", maxi(18, roundi(float(size) * 0.48)), UiKit.GOLD)
	initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel.add_child(initial)
	return panel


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
	_wide = UiKit.is_wide(self)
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
	var next_wide := UiKit.is_wide(self)
	if next_wide != _wide:
		_wide = next_wide
		_build()


func _panel(color: Color = UiKit.PANEL, border: Color = UiKit.LINE, radius: int = 16) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.box(color, radius, border))
	return p


func _build() -> void:
	var fr := Yurt.frame(self, I18n.t("Profil"), func(): App.go(return_to_scene), {"no_panel": true, "qut_pill": true})
	_body = fr.body
	_wide = fr.wide
	_k = clampf(fr.u * (1.0 if _wide else 1.12), 0.75, 1.6)
	_body.add_theme_constant_override("separation", int(12 * _k))
	_build_content()


## the text and picture scale of the last build
var _k := 1.0
## my finished online games (GET /api/games, status over), newest first
var finished: Array = []
var _finished_shown := 5
## «Hesab ayarları» open: the name, e-mail, password and delete buttons
var account_open := false


## The profile drawn like the mock-ups: the player's card (face, name, level and XP), the record, the
## ruler collection, the achievements, and the buttons (friends, account settings, log out). A PC shows
## the card and the buttons at the left, the record, collection and achievements at the right.
## Every number is the account's own (GET /api/me, the wallet, the achievements).
func _build_content() -> void:
	var left: VBoxContainer = _body
	var right: VBoxContainer = _body
	if _wide:
		var cols := HBoxContainer.new()
		cols.add_theme_constant_override("separation", int(18 * _k))
		_body.add_child(cols)
		left = VBoxContainer.new()
		right = VBoxContainer.new()
		for c in [left, right]:
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			c.add_theme_constant_override("separation", int(12 * _k))
			cols.add_child(c)
		left.size_flags_stretch_ratio = 0.92
	left.add_child(_hero())
	right.add_child(_stats())
	if not finished.is_empty():
		right.add_child(_finished_panel())
	right.add_child(_collection())
	right.add_child(_achievements_panel())
	left.add_child(_actions())
	if error != "":
		_body.add_child(UiKit.label(error, 16, Color("ff8a80"), true))


func _section() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Yurt.section_box(20.0 * _k))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return p


## A gold progress bar in a dark groove
func _bar(part: float, h := 12.0) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = 1.0
	bar.step = 0.0
	bar.value = clampf(part, 0.0, 1.0)
	bar.show_percentage = false
	bar.custom_minimum_size.y = h * _k
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg := UiKit.box(Color("15100b"), int(h * _k / 2.0), Color("8a6a3a"))
	bg.set_content_margin_all(0)
	bg.shadow_size = 0
	bar.add_theme_stylebox_override("background", bg)
	var fill := UiKit.box(Color("e9b949"), int(h * _k / 2.0))
	fill.set_content_margin_all(0)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


## Capitals (a section's heading in the mock-ups)
func _caps(text: String, size := 20.0, color := Yurt.CREAM, clip := true) -> Label:
	var l := UiKit.label(I18n.upper(text), roundi(size * _k), color, true)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = clip
	if clip:
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


## The player's card: the face in the gold ring (green dot: online), the level under it, the name, XP
func _hero() -> PanelContainer:
	var hero := _section()
	hero.name = "PlayerCard"
	var hr: BoxContainer = HBoxContainer.new() if _wide else VBoxContainer.new()
	hr.add_theme_constant_override("separation", int((20 if _wide else 8) * _k))
	if not _wide:
		hr.alignment = BoxContainer.ALIGNMENT_CENTER
	hero.add_child(hr)
	var w: Dictionary = Store.wallet
	var d := (150.0 if _wide else 170.0) * _k
	var face_box := Control.new()
	face_box.custom_minimum_size = Vector2(d, d + 12.0 * _k)
	face_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	hr.add_child(face_box)
	# the face in the carved square frame, the online dot at its corner
	var frame := NinePatchRect.new()
	frame.texture = UiKit.art("lp_tile")
	for side in ["left", "right", "top", "bottom"]:
		frame.set("patch_margin_" + side, 17)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fk := maxf(0.5, _k * 1.4)
	frame.size = Vector2(d, d) / fk
	frame.scale = Vector2(fk, fk)
	face_box.add_child(frame)
	var face := UiKit.round_face(face_texture(), d * 0.84)
	face.position = Vector2(d, d) * 0.08
	face.size = Vector2(d, d) * 0.84
	face_box.add_child(face)
	var dot := Control.new()
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.position = Vector2(d * 0.82, d * 0.04)
	dot.size = Vector2(20, 20) * _k
	dot.draw.connect(func():
		var c := dot.size / 2.0
		dot.draw_circle(c, c.x, Color("1d5a24"))
		dot.draw_circle(c, c.x * 0.78, Color("47d65a")))
	face_box.add_child(dot)
	if w.has("level"):
		var lv := PanelContainer.new()
		lv.add_theme_stylebox_override("panel", Yurt.plate_box(12.0 * _k))
		lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lt := UiKit.label(I18n.t("Səviyyə {n}", {"n": int(w.level)}), roundi(16 * _k), Yurt.CREAM, true)
		lt.autowrap_mode = TextServer.AUTOWRAP_OFF
		lv.add_child(lt)
		lv.name = "Level"
		face_box.add_child(lv)
		var lw := lv.get_combined_minimum_size()
		lv.size = lw
		lv.position = Vector2(d / 2.0 - lw.x / 2.0, d - lw.y * 0.55)
	var id := VBoxContainer.new()
	id.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id.alignment = BoxContainer.ALIGNMENT_CENTER
	id.add_theme_constant_override("separation", int(8 * _k))
	hr.add_child(id)
	var nm := _caps(str(me.get("name", Net.user_name)), 32.0, Yurt.CREAM)
	nm.name = "Name"
	id.add_child(nm)
	var xp_line: Label = null
	if w.has("xpNeed"):
		var xin := int(w.get("xpIn", 0))
		var need := maxi(1, int(w.get("xpNeed", 1)))
		id.add_child(_bar(float(xin) / float(need), 14.0))
		xp_line = UiKit.label("%s / %s XP (%d%%)" % [Yurt._thousands(xin), Yurt._thousands(need), floori(100.0 * xin / need)], roundi(16 * _k), Yurt.SOFT)
		id.add_child(xp_line)
	var em: Label = null
	if me.get("email", "") != "":
		em = UiKit.label(str(me.email), roundi(15 * _k), Color(Yurt.SOFT, 0.8))
		em.clip_text = true
		em.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		em.autowrap_mode = TextServer.AUTOWRAP_OFF
		id.add_child(em)
	if bool(me.get("premium", Store.premium)):
		id.add_child(UiKit.label("♛  " + I18n.t("Premium"), roundi(17 * _k), Yurt.LABEL_GOLD, true))
	if not _wide:
		for c in id.get_children():
			if c is Label:
				c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return hero


## The record: six tiles from the account (games, wins, losses, win rate, playing now, friends)
func _stats() -> PanelContainer:
	var p := _section()
	p.name = "OnlineStatsSection"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(10 * _k))
	p.add_child(v)
	v.add_child(Yurt.section(I18n.t("Statistika"), 20.0 * _k))
	var stats: Dictionary = me.get("stats", {})
	var played := int(stats.get("played", 0))
	var won := int(stats.get("won", 0))
	var rate := ("%.1f%%" % (float(won) * 100.0 / float(played))) if played > 0 else "—"
	var grid := GridContainer.new()
	grid.columns = 3 if _wide else 2
	grid.add_theme_constant_override("h_separation", int(10 * _k))
	grid.add_theme_constant_override("v_separation", int(10 * _k))
	v.add_child(grid)
	for it in [["⚔", "Onlayn oyunlar", str(played)], ["🏆", "Qələbələr", str(won)], ["✖", "Məğlubiyyətlər", str(maxi(0, played - won))],
			["%", "Qələbə faizi", rate], ["⌛", "Davam edən", str(int(stats.get("playing", 0)))], ["👥", "Dostlar", str(int(stats.get("friends", 0)))]]:
		var t := PanelContainer.new()
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.add_theme_stylebox_override("panel", Yurt.field_box(10.0 * _k))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", int(8 * _k))
		t.add_child(h)
		if not _wide:
			var ic := UiKit.label(it[0], roundi(20 * _k), Yurt.LABEL_GOLD, true)
			ic.autowrap_mode = TextServer.AUTOWRAP_OFF
			ic.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			h.add_child(ic)
		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_theme_constant_override("separation", 0)
		h.add_child(tv)
		var cap := UiKit.label(I18n.t(it[1]), roundi(14 * _k), Yurt.SOFT)
		cap.autowrap_mode = TextServer.AUTOWRAP_OFF
		cap.clip_text = true
		cap.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var val := UiKit.label(it[2], roundi(21 * _k), Yurt.CREAM, true)
		val.autowrap_mode = TextServer.AUTOWRAP_OFF
		if _wide:
			cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tv.add_child(cap)
		tv.add_child(val)
		grid.add_child(t)
	return p


## «Bitmiş oyunlarım»: my finished online games, each with «Nəticələr» (the last map and the score)
func _finished_panel() -> PanelContainer:
	var p := _section()
	p.name = "FinishedGames"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(8 * _k))
	p.add_child(v)
	v.add_child(Yurt.section(I18n.t("Bitmiş oyunlarım") + "  (%d)" % finished.size(), 20.0 * _k))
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
		var row := PanelContainer.new()
		row.name = "FinishedRow%d" % i
		row.add_theme_stylebox_override("panel", Yurt.plate_box(12.0 * _k))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", int(10 * _k))
		row.add_child(h)
		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_theme_constant_override("separation", 0)
		h.add_child(tv)
		var t := UiKit.label(title, roundi(18 * _k), Yurt.CREAM, true)
		t.autowrap_mode = TextServer.AUTOWRAP_OFF
		t.clip_text = true
		t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tv.add_child(t)
		var l := UiKit.label(line, roundi(14 * _k), Yurt.SOFT)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tv.add_child(l)
		var seats = g.get("seats", [])
		var n_seats: int = seats.size() if seats is Array else int(seats)
		var sl := UiKit.label("%d / %d" % [n_seats, int(st.get("maxHumans", 0))], roundi(16 * _k), Yurt.CREAM, true)
		sl.autowrap_mode = TextServer.AUTOWRAP_OFF
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(sl)
		var gid := str(g.get("id", ""))
		var b := Yurt.plate_button(I18n.t("Nəticələr"), func(): App.open_online(gid), null, true, 44.0 * _k)
		b.name = "Results"
		b.autowrap_mode = TextServer.AUTOWRAP_OFF
		b.add_theme_font_size_override("font_size", roundi(15 * _k))
		b.custom_minimum_size.x = 130.0 * _k
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(b)
		v.add_child(row)
		i += 1
	if finished.size() > _finished_shown:
		var more := Yurt.plate_button(I18n.t("Daha çox göstər ({n})", {"n": finished.size() - _finished_shown}), func():
			_finished_shown += 10
			_build(), null, true, 44.0 * _k)
		more.name = "FinishedMore"
		more.add_theme_font_size_override("font_size", roundi(15 * _k))
		v.add_child(more)
	return p


## The ruler collection: how many of all, three faces, the way to the collection
func _collection() -> PanelContainer:
	var p := _section()
	p.name = "RulerCollectionSection"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(10 * _k))
	p.add_child(v)
	var owned := 0
	var total := 0
	var faces: Array = []
	# the whole roster, as on the collection page: rulers from chests count too; the rarest faces first
	Data.ensure()
	var order := {}
	for id in Data.roster:
		order[id] = total
		total += 1
		if Store.owns_ruler(id):
			owned += 1
			faces.append(Data.roster[id])
	var rank := func(r: Dictionary) -> int: return CollectionScreen.rar_i(r) * 10000 - int(order.get(r.id, 0))
	faces.sort_custom(func(a, b): return rank.call(a) > rank.call(b))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", int(12 * _k))
	v.add_child(head)
	head.add_child(_caps("%s: %s %d / %d" % [I18n.t("Kolleksiya"), I18n.t("Hökmdarlar"), owned, total], 19.0, Yurt.CREAM, false))
	head.add_child(_bar(float(owned) / float(maxi(1, total)), 12.0))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(10 * _k))
	v.add_child(row)
	for f in faces.slice(0, 3):
		row.add_child(UiKit.round_face(_face(f), 64.0 * _k))
	if faces.is_empty():
		var none := UiKit.label(I18n.t("Hələ hökmdar almamısan"), roundi(15 * _k), Yurt.SOFT)
		none.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(none)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	var go := Yurt.gold_button(I18n.upper(I18n.t("Kolleksiyaya bax")), func():
		CollectionScreen.return_to_scene = "profile"
		App.go("collection"), true, 50.0 * _k)
	go.name = "OpenStore"
	go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(go)
	return p


## A roster ruler's round face: the old rulers have a head picture, the others their card
func _face(r: Dictionary) -> Texture2D:
	var leg = r.get("legacy")
	if leg is String:
		var parts := String(leg).split(":")
		var head := "res://art/portraits/%s_%d.webp" % [parts[0], int(parts[1]) - 1]
		if ResourceLoader.exists(head):
			return load(head)
	var card := CollectionScreen.portrait(r)
	return card if card != null else MapArt.portrait(String(r.civId))


## Friends, achievements, account settings (name, e-mail, password, delete), log out
func _actions() -> PanelContainer:
	var p := _section()
	p.name = "AccountSection"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(10 * _k))
	p.add_child(v)
	if _wide:
		v.add_child(Yurt.section(I18n.t("Hesab və hərəkətlər"), 20.0 * _k))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", int(12 * _k))
	grid.add_theme_constant_override("v_separation", int(10 * _k))
	v.add_child(grid)
	var friends := Yurt.plate_button(I18n.upper(I18n.t("Dostlar")), func(): Friends.invite_game = ""; App.go("friends"), UiKit.art("m_people"), true, 56.0 * _k)
	friends.name = "Friends"
	var ach := Yurt.plate_button(I18n.upper(I18n.t("Nailiyyətlər")), func(): AchievementsScreen.return_to_scene = "profile"; App.go("achievements"), UiKit.art("crown"), true, 56.0 * _k)
	ach.name = "Achievements"
	var settings := Yurt.plate_button(I18n.upper(I18n.t("Hesab ayarları")), func(): account_open = not account_open; editing = ""; deleting = false; _build(), UiKit.art("gear"), true, 56.0 * _k)
	settings.name = "AccountSettings"
	var out := Yurt.plate_button(I18n.upper(I18n.t("Çıxış")), func(): Net.logout(); App.go("home"), UiKit.art("m_exit"), true, 56.0 * _k)
	out.name = "Logout"
	out.add_theme_stylebox_override("normal", Yurt.wood_box(16, true))
	var red_hover := Yurt.wood_box(16, true)
	red_hover.modulate_color = Color(1.12, 1.08, 1.04)
	out.add_theme_stylebox_override("hover", red_hover)
	var hist := Yurt.plate_button(I18n.upper(I18n.t("Qut tarixçəsi")), func(): LedgerScreen.return_to_scene = "profile"; App.go("ledger"), UiKit.art("st_coin"), true, 56.0 * _k)
	hist.name = "QutHistory"
	for b in [friends, ach, hist, settings, out]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_constant_override("icon_max_width", roundi(30 * _k))
		b.add_theme_font_size_override("font_size", roundi(17 * _k))
		grid.add_child(b)
	if account_open:
		var acts := GridContainer.new()
		acts.columns = 2
		acts.add_theme_constant_override("h_separation", int(10 * _k))
		acts.add_theme_constant_override("v_separation", int(8 * _k))
		v.add_child(acts)
		var pw := UiKit.button("🔑  " + I18n.t("Şifrəni dəyiş"), func():
			AccountScreen.start_mode = "reset"
			AccountScreen.start_email = str(me.get("email", ""))
			AccountScreen.return_to_scene = "profile"
			App.go("account"))
		var ren := UiKit.button("✎  " + I18n.t("Adı dəyiş"), func(): _edit("name"))
		ren.name = "ChangeName"
		var mail := UiKit.button("✉  " + I18n.t("E-poçtu dəyiş"), func(): _edit("email"))
		mail.name = "ChangeEmail"
		var del := UiKit.button("🗑  " + I18n.t("Hesabı sil"), func(): deleting = true; editing = ""; _build(), "danger")
		for b in [pw, ren, mail, del]:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size.y = 50 * _k
			b.add_theme_font_size_override("font_size", roundi(16 * _k))
			acts.add_child(b)
	if editing != "":
		_build_edit_form(v)
	if deleting:
		_build_delete_form(v)
	return p


## Achievements: how many are open, the three latest medals, the way to the page
func _achievements_panel() -> PanelContainer:
	var all: Array = Achievements.data().achievements
	var open: Array = Awards.unlocked_ids().filter(func(id): return not Achievements.by_id(id).is_empty())
	var p := _section()
	p.name = "AchievementsSection"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(10 * _k))
	p.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", int(12 * _k))
	v.add_child(head)
	head.add_child(_caps("%s: %d / %d" % [I18n.t("Nailiyyətlər"), open.size(), all.size()], 19.0, Yurt.CREAM, false))
	head.add_child(_bar(float(open.size()) / float(maxi(1, all.size())), 12.0))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(10 * _k))
	v.add_child(row)
	open.sort_custom(func(x, y): return Awards.unlocked_at(x) > Awards.unlocked_at(y))
	for id in open.slice(0, 3):
		row.add_child(Awards.medal(Achievements.by_id(id), roundi(56 * _k), true))
	if open.is_empty():
		var none := UiKit.label(I18n.t("Hələ nailiyyət yoxdur"), roundi(15 * _k), Yurt.SOFT)
		none.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(none)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	var go := Yurt.gold_button(I18n.upper(I18n.t("Hamısına bax")), func(): AchievementsScreen.return_to_scene = "profile"; App.go("achievements"), true, 50.0 * _k)
	go.name = "OpenAchievements"
	go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(go)
	return p


func _build_delete_form(parent: VBoxContainer) -> void:
	var box := _panel(UiKit.PANEL, UiKit.DANGER, 14)
	parent.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	box.add_child(v)
	v.add_child(UiKit.title(I18n.t("Hesabı həmişəlik sil"), 22, Color("ff8a80")))
	v.add_child(UiKit.label(I18n.t("İstifadəçi adın, e-poçtun və şifrən serverdən silinəcək. Davam edən onlayn oyunlarda imperiyan kompüterə veriləcək. Bu geri qaytarılmır."), 15, UiKit.TEXT))
	_pass = UiKit.input(I18n.t("Şifrə"), "", true)
	v.add_child(_pass)
	if del_error != "":
		v.add_child(UiKit.label(del_error, 16, Color("ff8a80"), true))
	var row := HBoxContainer.new()
	v.add_child(row)
	row.add_child(UiKit.button(I18n.t("Ləğv et"), func(): deleting = false; del_error = ""; _build()))
	row.add_child(UiKit.button(I18n.t("Gözlə…") if busy else I18n.t("Sil"), _delete, "danger", not busy))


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
func _build_edit_form(parent: VBoxContainer) -> void:
	# the page rebuilds itself (store, achievements, resize): keep what was typed
	var typed := {}
	for k in _edit_inputs:
		if is_instance_valid(_edit_inputs[k]):
			typed[k] = (_edit_inputs[k] as LineEdit).text
	_edit_inputs = {}
	var box := _panel(UiKit.PANEL, UiKit.GOLD, 14)
	box.name = "EditAccountForm"
	parent.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	box.add_child(v)
	var add_input := func(key: String, placeholder: String, value := "", secret := false) -> LineEdit:
		var e := UiKit.input(placeholder, typed.get(key, value), secret)
		e.text_submitted.connect(func(_t): _save_edit())
		_edit_inputs[key] = e
		v.add_child(e)
		return e
	match editing:
		"name":
			v.add_child(UiKit.title(I18n.t("Adı dəyiş"), 22, UiKit.GOLD))
			v.add_child(UiKit.label(I18n.t("3–20 simvol: hərf, rəqəm, _ və ya . Yeni ad dərhal hər yerdə görünür, davam edən oyunlarda da."), 15, UiKit.DIM))
			add_input.call("username", I18n.t("Yeni istifadəçi adı"), str(me.get("name", Net.user_name)))
		"email":
			v.add_child(UiKit.title(I18n.t("E-poçtu dəyiş"), 22, UiKit.GOLD))
			v.add_child(UiKit.label(I18n.t("Yeni ünvana 6 rəqəmli kod göndərəcəyik. Kodu yazana qədər köhnə e-poçt qalır."), 15, UiKit.DIM))
			var e: LineEdit = add_input.call("email", "ad@gmail.com", new_email)
			e.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
			add_input.call("password", I18n.t("İndiki şifrə"), "", true)
		"emailCode":
			v.add_child(UiKit.title(I18n.t("E-poçtu təsdiqlə"), 22, UiKit.GOLD))
			var c: LineEdit = add_input.call("code", I18n.t("6 rəqəmli kod"), "")
			c.max_length = 6
			c.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	if edit_info != "":
		v.add_child(UiKit.label(edit_info, 16, UiKit.GOLD, true))
	if edit_error != "":
		v.add_child(UiKit.label(edit_error, 16, Color("ff8a80"), true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	row.add_child(UiKit.button(I18n.t("Ləğv et"), func(): editing = ""; edit_error = ""; edit_info = ""; _build()))
	var texts := {"name": "Yadda saxla", "email": "Kodu göndər", "emailCode": "Təsdiqlə"}
	row.add_child(UiKit.button(I18n.t("Gözlə…") if busy else I18n.t(texts[editing]), _save_edit, "main", not busy))
	if editing == "emailCode":
		v.add_child(UiKit.button(I18n.t("Kod gəlmir? E-poçtu düzəlt"), func(): _edit("email"), "link"))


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
