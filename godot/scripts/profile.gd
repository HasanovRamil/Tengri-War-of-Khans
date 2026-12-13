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
	var shown := 8 if _wide else 4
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
	var langs := GridContainer.new()
	langs.columns = 4 if _wide else 2
	langs.add_theme_constant_override("h_separation", 8)
	langs.add_theme_constant_override("v_separation", 8)
	lv.add_child(langs)
	for lang in App.LANGS:
		var b := UiKit.button(lang[1], func(): App.set_lang(lang[0]); _build(), "tab_on" if I18n.lang == lang[0] else "second")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 52
		b.add_theme_font_size_override("font_size", 19)
		langs.add_child(b)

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
	if not deleting:
		var del := UiKit.button("🗑  " + I18n.t("Hesabı sil"), func(): deleting = true; _build(), "danger")
		del.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(del)
	var pw := UiKit.button("🔑  " + I18n.t("Şifrəni dəyiş"), func():
		AccountScreen.start_mode = "reset"
		AccountScreen.start_email = str(me.get("email", ""))
		AccountScreen.return_to_scene = "profile"
		App.go("account"))
	pw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(pw)
	for b in actions.get_children():
		b.custom_minimum_size.y = 54
		b.add_theme_font_size_override("font_size", 19)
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
	p.custom_minimum_size = Vector2(96, 104) if _wide else Vector2(70, 78)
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
