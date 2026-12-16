class_name Profile
extends Control
## Player dashboard in the menu frame: face of the best ruler, online record, ruler collection, language, account.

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


func _section_title(text: String, icon: String = "") -> Label:
	var l := UiKit.title((icon + "  " if icon != "" else "") + I18n.t(text), 25, UiKit.TEXT)
	return l


func _stat_card(value: String, caption: String, symbol: String, accent: Color = UiKit.GOLD, gold_rim := false) -> PanelContainer:
	var p := _panel(UiKit.PANEL, UiKit.GOLD if gold_rim else Color(0.4, 0.45, 0.65, 0.45), 15)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	p.add_child(row)
	var ico := UiKit.title(symbol, 36, accent)
	ico.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(ico)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	row.add_child(v)
	# the interface font: Alegreya's old-style figures make "0" look like a small "o"
	var val := UiKit.label(value, 34, UiKit.TEXT, true)
	val.autowrap_mode = TextServer.AUTOWRAP_OFF
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(val)
	var cap := UiKit.label(I18n.t(caption), 16, UiKit.DIM)
	cap.autowrap_mode = TextServer.AUTOWRAP_OFF
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(cap)
	return p


## The record on a phone: one panel, five columns (icon, number, caption) split by thin lines
func _stat_strip(items: Array) -> PanelContainer:
	var p := _panel(UiKit.PANEL, Color(0.4, 0.45, 0.65, 0.45), 15)
	p.name = "OnlineStatsSection"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	p.add_child(row)
	for i in items.size():
		if i > 0:
			var line := ColorRect.new()
			line.color = Color(UiKit.LINE, 0.25)
			line.custom_minimum_size = Vector2(1, 0)
			row.add_child(line)
		var it: Array = items[i]
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 2)
		row.add_child(v)
		var ico := UiKit.title(it[2], 24, it[3])
		ico.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(ico)
		var val := UiKit.label(it[0], 28, UiKit.TEXT, true)
		val.autowrap_mode = TextServer.AUTOWRAP_OFF
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(val)
		var cap := UiKit.label(I18n.t(it[1]), 13, UiKit.DIM)
		cap.autowrap_mode = TextServer.AUTOWRAP_OFF
		cap.clip_text = true
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(cap)
	return p


func _build() -> void:
	var parts := UiKit.nav_page(self, "profile", I18n.t("Profil"), func(): App.go(return_to_scene))
	_body = parts[0]
	_wide = UiKit.is_wide(self)
	_build_content()


func _build_content() -> void:
	var name: String = str(me.get("name", Net.user_name))
	var stats: Dictionary = me.get("stats", {})
	var played := int(stats.get("played", 0))
	var won := int(stats.get("won", 0))
	var playing := int(stats.get("playing", 0))
	var friends := int(stats.get("friends", 0))
	var win_rate := roundi(float(won) * 100.0 / float(played)) if played > 0 else 0
	var premium := bool(me.get("premium", Store.premium))

	# Who: the face of the best ruler, name, e-mail, joined; "Premium" on the right for premium accounts
	var hero := _panel(Color("151d3a"), UiKit.GOLD, 18)
	_body.add_child(hero)
	var hm := MarginContainer.new()
	for edge in ["left", "right", "top", "bottom"]:
		hm.add_theme_constant_override("margin_" + edge, 14)
	hero.add_child(hm)
	var hr := HBoxContainer.new()
	hr.add_theme_constant_override("separation", 22 if _wide else 14)
	hm.add_child(hr)
	hr.add_child(UiKit.round_face(face_texture(), 150.0 if _wide else 96.0))
	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.alignment = BoxContainer.ALIGNMENT_CENTER
	identity.add_theme_constant_override("separation", 6)
	hr.add_child(identity)
	var nm := UiKit.title(name, 36 if _wide else 28, UiKit.TEXT)
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	identity.add_child(nm)
	if me.get("email", "") != "":
		identity.add_child(UiKit.label("✉  " + str(me.email), 17, UiKit.DIM))
	if me.get("createdAt", 0):
		var d := Time.get_date_dict_from_unix_time(int(float(me.createdAt) / 1000.0))
		identity.add_child(UiKit.label("📅  " + I18n.t("Qeydiyyat: {date}", {"date": "%02d.%02d.%d" % [d.day, d.month, d.year]}), 17, UiKit.DIM))
	# Only a premium account says so; a standard account shows nothing here (no badge, no upsell)
	if premium:
		var tier := VBoxContainer.new()
		tier.alignment = BoxContainer.ALIGNMENT_CENTER
		var badge := PanelContainer.new()
		badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		badge.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL2, 12, UiKit.GOLD))
		var bl := UiKit.label("♛  " + I18n.t("Premium"), 19, UiKit.GOLD, true)
		bl.autowrap_mode = TextServer.AUTOWRAP_OFF
		badge.add_child(bl)
		tier.add_child(badge)
		if _wide:
			hr.add_child(tier)
		else:
			identity.add_child(tier)
			tier.alignment = BoxContainer.ALIGNMENT_BEGIN
			badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

	# The record
	var stats_grid := GridContainer.new()
	stats_grid.name = "OnlineStatsSection"
	stats_grid.columns = 5 if _wide else 2
	stats_grid.add_theme_constant_override("h_separation", 12)
	stats_grid.add_theme_constant_override("v_separation", 12)
	stats_grid.add_child(_stat_card(str(played), "Bitən oyun", "⚔"))
	stats_grid.add_child(_stat_card(str(won), "Qələbə", "🏆"))
	stats_grid.add_child(_stat_card(str(playing), "Davam edən", "⌛", UiKit.TURQ))
	stats_grid.add_child(_stat_card(str(friends), "Dost", "👥"))
	stats_grid.add_child(_stat_card("%d%%" % win_rate, "Qələbə faizi", "❦", UiKit.GOLD, true))
	if _wide:
		_body.add_child(stats_grid)
	else:
		# a phone: the five numbers in one strip (a 2-column grid left the fifth card on its own)
		stats_grid.free()
		_body.add_child(_stat_strip([[str(played), "Bitən oyun", "⚔", UiKit.GOLD], [str(won), "Qələbə", "🏆", UiKit.GOLD], [str(playing), "Davam edən", "⌛", UiKit.TURQ], [str(friends), "Dost", "👥", UiKit.GOLD], ["%d%%" % win_rate, "Qələbə faizi", "❦", UiKit.GOLD]]))

	_body.add_child(_achievements_panel())

	# The ruler collection (opens the store)
	var collection := _panel(Color("151d35"), UiKit.LINE, 17)
	collection.name = "RulerCollectionSection"
	_body.add_child(collection)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 10)
	collection.add_child(cv)
	var ch := HBoxContainer.new()
	cv.add_child(ch)
	var ct := _section_title("Hökmdar kolleksiyası", "♛")
	ct.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch.add_child(ct)
	var go := UiKit.back_button(func(): StoreScreen.return_to_scene = "profile"; App.go("store"), 52.0)
	go.name = "OpenStore"
	go.text = "→"
	ch.add_child(go)
	var owned := 0
	var total := 0
	var faces: Array = []
	for civ in Data.civ_ids:
		for lvl in 3:
			total += 1
			if Store.owns(civ, lvl + 1):
				owned += 1
				faces.append([civ, lvl])
	cv.add_child(UiKit.label("%d / %d" % [owned, total], 16, UiKit.DIM))
	var bar := ProgressBar.new()
	bar.max_value = maxi(total, 1)
	bar.value = owned
	bar.show_percentage = false
	bar.custom_minimum_size.y = 8
	bar.add_theme_stylebox_override("background", UiKit.box(Color("0f1530"), 4))
	var fill := UiKit.box(UiKit.GOLD, 4)
	fill.content_margin_top = 0
	fill.content_margin_bottom = 0
	bar.add_theme_stylebox_override("fill", fill)
	cv.add_child(bar)
	# tiles about as wide as they are tall, so the faces are not cut in half
	var shown := 9 if _wide else 6
	var portraits := HBoxContainer.new()
	portraits.add_theme_constant_override("separation", 10)
	cv.add_child(portraits)
	for f in faces.slice(0, shown):
		portraits.add_child(_ruler_tile(f[0], f[1]))
	for _i in range(maxi(0, shown - faces.size())):
		portraits.add_child(_ruler_tile("", 0))
	if faces.is_empty():
		cv.add_child(UiKit.label(I18n.t("Hələ hökmdar almamısan"), 15, UiKit.DIM))

	# Language and account
	var bottom_cols: BoxContainer = HBoxContainer.new() if _wide else VBoxContainer.new()
	bottom_cols.add_theme_constant_override("separation", 14)
	_body.add_child(bottom_cols)
	var language_panel := _panel(Color("151d35"), UiKit.LINE, 17)
	language_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_cols.add_child(language_panel)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 10)
	language_panel.add_child(lv)
	lv.add_child(_section_title("Dil", "🌐"))
	# two columns also on a PC: the panel is half the width there and 4 columns cut the names
	lv.add_child(UiKit.lang_grid(2, _build, 52.0))

	var account_panel := _panel(Color("151d35"), UiKit.LINE, 17)
	account_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_cols.add_child(account_panel)
	var ac := VBoxContainer.new()
	ac.add_theme_constant_override("separation", 10)
	account_panel.add_child(ac)
	ac.add_child(_section_title("Hesab", "👤"))
	var actions := GridContainer.new()
	actions.columns = 3 if _wide else 1
	actions.add_theme_constant_override("h_separation", 8)
	actions.add_theme_constant_override("v_separation", 8)
	ac.add_child(actions)
	var out := UiKit.button("⇥  " + I18n.t("Çıxış"), func(): Net.logout(); App.go("home"))
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(out)
	var pw := UiKit.button("🔑  " + I18n.t("Şifrəni dəyiş"), func():
		AccountScreen.start_mode = "reset"
		AccountScreen.start_email = str(me.get("email", ""))
		AccountScreen.return_to_scene = "profile"
		App.go("account"))
	pw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(pw)
	var ren := UiKit.button("✎  " + I18n.t("Adı dəyiş"), func(): _edit("name"))
	ren.name = "ChangeName"
	ren.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(ren)
	var mail := UiKit.button("✉  " + I18n.t("E-poçtu dəyiş"), func(): _edit("email"))
	mail.name = "ChangeEmail"
	mail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(mail)
	# deleting the account comes last, away from the everyday buttons
	if not deleting:
		var del := UiKit.button("🗑  " + I18n.t("Hesabı sil"), func(): deleting = true; editing = ""; _build(), "danger")
		del.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(del)
	for b in actions.get_children():
		b.custom_minimum_size.y = 54
		b.add_theme_font_size_override("font_size", 19)
	if editing != "":
		_build_edit_form(ac)
	if deleting:
		_build_delete_form(ac)
	if error != "":
		_body.add_child(UiKit.label(error, 16, Color("ff8a80"), true))


## Achievements: how many are open, the latest medals, the way to the page
func _achievements_panel() -> PanelContainer:
	var all: Array = Achievements.data().achievements
	var open: Array = Awards.unlocked_ids().filter(func(id): return not Achievements.by_id(id).is_empty())
	var p := _panel(Color("0e0d11"), Awards.GOLD, 17)
	p.name = "AchievementsSection"
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 10)
	p.add_child(cv)
	var ch := HBoxContainer.new()
	cv.add_child(ch)
	var ct := _section_title("Nailiyyətlər", "🏆")
	ct.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch.add_child(ct)
	var go := UiKit.back_button(func(): AchievementsScreen.return_to_scene = "profile"; App.go("achievements"), 52.0)
	go.name = "OpenAchievements"
	go.text = "→"
	ch.add_child(go)
	var prof: Dictionary = Awards.data.get("profile", {}) if Awards.mine() else {}
	if str(prof.get("title", "")) != "" and not Achievements.by_id(str(prof.title)).is_empty():
		cv.add_child(UiKit.label("❖  " + Achievements.text(Achievements.by_id(str(prof.title)).name, I18n.lang), 17, Awards.GOLD, true))
	cv.add_child(UiKit.label("%d / %d" % [open.size(), all.size()], 16, UiKit.DIM))
	var bar := ProgressBar.new()
	bar.max_value = maxi(all.size(), 1)
	bar.value = open.size()
	bar.show_percentage = false
	bar.custom_minimum_size.y = 8
	bar.add_theme_stylebox_override("background", UiKit.box(Color("1c1b22"), 4))
	var fill := UiKit.box(Awards.GOLD, 4)
	fill.content_margin_top = 0
	fill.content_margin_bottom = 0
	bar.add_theme_stylebox_override("fill", fill)
	cv.add_child(bar)
	open.sort_custom(func(x, y): return Awards.unlocked_at(x) > Awards.unlocked_at(y))
	if open.size():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		cv.add_child(row)
		for id in open.slice(0, 8 if _wide else 5):
			row.add_child(Awards.medal(Achievements.by_id(id), 46, true))
	return p


## A ruler's face in the collection; "" = a locked slot
func _ruler_tile(civ: String, level: int) -> Control:
	var p := Panel.new()
	p.custom_minimum_size = Vector2(72, 112) if _wide else Vector2(56, 96)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	p.add_theme_stylebox_override("panel", UiKit.box(Color("10172b"), 12))
	var ring := Panel.new()
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rs := UiKit.box(Color(0, 0, 0, 0), 12, UiKit.GOLD if civ != "" else Color(0.5, 0.52, 0.62, 0.35))
	rs.set_border_width_all(2)
	ring.add_theme_stylebox_override("panel", rs)
	if civ != "":
		var t := TextureRect.new()
		var ppath := "res://art/portraits/%s_%d.webp" % [civ, level]
		t.texture = load(ppath) if ResourceLoader.exists(ppath) else MapArt.portrait(civ)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.set_anchors_preset(Control.PRESET_FULL_RECT)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(t)
	else:
		var lock := UiKit.title("🔒", 26, UiKit.DIM)
		lock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lock.set_anchors_preset(Control.PRESET_FULL_RECT)
		p.add_child(lock)
	p.add_child(ring)
	return p


func _build_delete_form(parent: VBoxContainer) -> void:
	var box := _panel(UiKit.PANEL, UiKit.DANGER, 14)
	parent.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	box.add_child(v)
	v.add_child(UiKit.title(I18n.t("Hesabı həmişəlik sil"), 22, Color("ff8a80")))
	v.add_child(UiKit.label(I18n.t("İstifadəçi adın, e-poçtun və şifrən serverdən silinəcək. Davam edən online oyunlarda imperiyan kompüterə veriləcək. Bu geri qaytarılmır."), 15, UiKit.TEXT))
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
