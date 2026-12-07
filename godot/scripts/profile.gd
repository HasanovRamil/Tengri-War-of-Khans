class_name Profile
extends Control
## Player dashboard: responsive Tengri profile, online record, achievements and ruler collection.

static var return_to_scene := "home"

## Compact avatar used by friends and other social lists.
static func avatar(player_name: String, size: int = 52) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(size, size)
	panel.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL2, maxi(8, floori(float(size) / 2.0)), UiKit.GOLD))
	var initial := UiKit.title(player_name.substr(0, 1).to_upper() if player_name != "" else "?", maxi(18, roundi(float(size) * 0.48)), UiKit.GOLD)
	initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel.add_child(initial)
	return panel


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
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if not Net.logged_in():
		App.go.call_deferred("account")
		return
	_wide = get_viewport_rect().size.x >= 1050.0
	Store.changed.connect(_on_store_changed)
	_build()
	var r: Dictionary = await Net.call_api("GET", "/api/me")
	if not is_inside_tree():
		return
	if r.ok:
		me = r.data
		Store.sync_account()
	else:
		error = r.error
	_build()
	resized.connect(_on_resized)


func _on_store_changed() -> void:
	if is_inside_tree():
		_build()


func _on_resized() -> void:
	var next_wide := get_viewport_rect().size.x >= 1050.0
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


func _stat_card(value: String, caption: String, symbol: String, accent: Color = UiKit.GOLD) -> PanelContainer:
	var p := _panel(UiKit.PANEL, Color(0.4, 0.45, 0.65, 0.45), 15)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	p.add_child(row)
	var ico := UiKit.title(symbol, 34, accent)
	ico.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(ico)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(v)
	v.add_child(UiKit.title(value, 30, UiKit.TEXT))
	v.add_child(UiKit.label(I18n.t(caption), 15, UiKit.DIM))
	return p


func _milestone(title_text: String, detail: String, unlocked: bool, symbol: String) -> PanelContainer:
	var p := _panel(UiKit.PANEL2 if unlocked else UiKit.PANEL, UiKit.GOLD if unlocked else Color(0.35, 0.38, 0.52, 0.55), 13)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 5)
	p.add_child(v)
	var ico := UiKit.title(symbol, 29, UiKit.GOLD if unlocked else UiKit.DIM)
	ico.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(ico)
	var t := UiKit.label(I18n.t(title_text), 17, UiKit.TEXT, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var d := UiKit.label(detail, 14, UiKit.DIM)
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(d)
	if unlocked:
		var ok := UiKit.label("✓", 17, UiKit.GOLD, true)
		ok.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v.add_child(ok)
	return p


func _nav_button(symbol: String, caption: String, cb: Callable, active := false) -> Button:
	var b := UiKit.button(symbol + "   " + I18n.t(caption), cb, "main" if active else "second")
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 54
	return b


func _build() -> void:
	UiKit.clear(self)
	var root := HBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	if _wide:
		_build_sidebar(root)

	var main := VBoxContainer.new()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation", 0)
	root.add_child(main)

	# Header
	var header_margin := MarginContainer.new()
	header_margin.add_theme_constant_override("margin_left", 22 if _wide else 16)
	header_margin.add_theme_constant_override("margin_right", 22 if _wide else 16)
	header_margin.add_theme_constant_override("margin_top", 12)
	header_margin.add_theme_constant_override("margin_bottom", 10)
	main.add_child(header_margin)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	header_margin.add_child(header)
	var back := UiKit.button("‹", func(): App.go(return_to_scene))
	back.custom_minimum_size = Vector2(58, 54)
	header.add_child(back)
	var heading := UiKit.title(I18n.t("Profil"), 34)
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(heading)

	var scroll := ScrollContainer.new()
	scroll.name = "ProfileScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main.add_child(scroll)
	var outer := MarginContainer.new()
	outer.add_theme_constant_override("margin_left", 22 if _wide else 14)
	outer.add_theme_constant_override("margin_right", 22 if _wide else 14)
	outer.add_theme_constant_override("margin_top", 8)
	outer.add_theme_constant_override("margin_bottom", 22)
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(outer)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 14)
	outer.add_child(_body)
	_build_content()


func _build_sidebar(root: HBoxContainer) -> void:
	var side := PanelContainer.new()
	side.custom_minimum_size.x = 218
	side.add_theme_stylebox_override("panel", UiKit.box(Color("10172f"), 0, Color(0.75, 0.58, 0.22, 0.4)))
	root.add_child(side)
	var pad := MarginContainer.new()
	for edge in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + edge, 12)
	side.add_child(pad)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pad.add_child(v)
	var brand := UiKit.title("☼ TENGRI", 30, UiKit.GOLD)
	brand.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(brand)
	var sub := UiKit.label("WAR OF KHANS", 13, UiKit.TEXT, true)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size.y = 22
	v.add_child(gap)
	v.add_child(_nav_button("♟", "Profil", func(): _scroll_to_top(), true))
	v.add_child(_nav_button("🏆", "Nailiyyətlər", func(): _scroll_to_section("AchievementsSection")))
	v.add_child(_nav_button("♛", "Kolleksiya", func(): _scroll_to_section("RulerCollectionSection")))
	v.add_child(_nav_button("▥", "Statistika", func(): _scroll_to_section("OnlineStatsSection")))
	v.add_child(_nav_button("⚙", "Parametrlər", func(): UiKit.open_settings(self, func(): App.go("profile"))))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(spacer)
	v.add_child(UiKit.label("✦  TENGRI", 15, UiKit.GOLD, true))


func _scroll_to_top() -> void:
	var sc := find_child("ProfileScroll", true, false) as ScrollContainer
	if sc != null:
		sc.scroll_vertical = 0


func _scroll_to_section(section_name: String) -> void:
	var sc := find_child("ProfileScroll", true, false) as ScrollContainer
	var target := find_child(section_name, true, false) as Control
	if sc != null and target != null:
		sc.scroll_vertical = maxi(0, int(target.position.y))


func _build_content() -> void:
	var name: String = str(me.get("name", Net.user_name))
	var stats: Dictionary = me.get("stats", {})
	var played := int(stats.get("played", 0))
	var won := int(stats.get("won", 0))
	var playing := int(stats.get("playing", 0))
	var friends := int(stats.get("friends", 0))
	var win_rate := roundi(float(won) * 100.0 / float(played)) if played > 0 else 0
	var premium := bool(me.get("premium", Store.premium))

	# Hero identity card
	var hero := _panel(Color("151d3a"), UiKit.GOLD, 18)
	_body.add_child(hero)
	var hm := MarginContainer.new()
	for edge in ["left", "right", "top", "bottom"]:
		hm.add_theme_constant_override("margin_" + edge, 14)
	hero.add_child(hm)
	var hr := HBoxContainer.new()
	hr.add_theme_constant_override("separation", 14)
	hm.add_child(hr)
	var avatar := PanelContainer.new()
	avatar.custom_minimum_size = Vector2(92, 92)
	avatar.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL2, 46, UiKit.GOLD))
	var initial := UiKit.title(name.substr(0, 1).to_upper() if name != "" else "?", 48, UiKit.GOLD)
	initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avatar.add_child(initial)
	hr.add_child(avatar)
	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.alignment = BoxContainer.ALIGNMENT_CENTER
	identity.add_theme_constant_override("separation", 4)
	hr.add_child(identity)
	identity.add_child(UiKit.title(name, 28, UiKit.TEXT))
	if me.get("email", "") != "":
		identity.add_child(UiKit.label("✉  " + str(me.email), 15, UiKit.DIM))
	if me.get("createdAt", 0):
		var d := Time.get_date_dict_from_unix_time(int(float(me.createdAt) / 1000.0))
		identity.add_child(UiKit.label("▦  " + I18n.t("Qeydiyyat: {date}", {"date": "%02d.%02d.%d" % [d.day, d.month, d.year]}), 15, UiKit.DIM))
	var status := UiKit.label("♛  " + (I18n.t("Premium oyunçu") if premium else I18n.t("Standart oyunçu")), 15, UiKit.GOLD, true)
	identity.add_child(status)
	var premium_box := VBoxContainer.new()
	premium_box.alignment = BoxContainer.ALIGNMENT_CENTER
	hr.add_child(premium_box)
	premium_box.add_child(UiKit.button("♛  " + I18n.t("Premium") if premium else "♛  " + I18n.t("Premium üçün yüksəlt"), func(): App.go("store"), "main" if not premium else "second"))

	# Main stats row
	var stats_grid := GridContainer.new()
	stats_grid.name = "OnlineStatsSection"
	stats_grid.columns = 5 if _wide else 2
	stats_grid.add_theme_constant_override("h_separation", 9)
	stats_grid.add_theme_constant_override("v_separation", 9)
	stats_grid.add_child(_stat_card(str(played), "Bitən oyun", "⚔"))
	stats_grid.add_child(_stat_card(str(won), "Qələbə", "🏆", UiKit.GOLD))
	stats_grid.add_child(_stat_card(str(playing), "Davam edən", "⌛", UiKit.TURQ))
	stats_grid.add_child(_stat_card(str(friends), "Dost", "♟"))
	stats_grid.add_child(_stat_card("%d%%" % win_rate, "Qələbə faizi", "❖"))
	_body.add_child(stats_grid)

	# Achievements and ruler collection, side by side on desktop
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 14)
	_body.add_child(columns)
	var achievements := _panel(Color("151d35"), UiKit.LINE, 17)
	achievements.name = "AchievementsSection"
	achievements.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(achievements)
	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 9)
	achievements.add_child(av)
	av.add_child(_section_title("Nailiyyətlər", "🏆"))
	av.add_child(UiKit.label(I18n.t("{n} / 3 açılıb", {"n": int(won >= 1) + int(played >= 10) + int(friends >= 5)}), 14, UiKit.DIM))
	var ach_grid := GridContainer.new()
	ach_grid.columns = 3 if _wide else 1
	ach_grid.add_theme_constant_override("h_separation", 7)
	ach_grid.add_theme_constant_override("v_separation", 7)
	ach_grid.add_child(_milestone("İlk qələbə", I18n.t("Qələbə qazan"), won >= 1, "🏆"))
	ach_grid.add_child(_milestone("Təcrübəli xaqan", "%d/10" % mini(played, 10), played >= 10, "⚔"))
	ach_grid.add_child(_milestone("Dostluq elçisi", "%d/5" % mini(friends, 5), friends >= 5, "♟"))
	av.add_child(ach_grid)

	var collection := _panel(Color("151d35"), UiKit.LINE, 17)
	collection.name = "RulerCollectionSection"
	collection.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(collection)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 9)
	collection.add_child(cv)
	var ch := HBoxContainer.new()
	cv.add_child(ch)
	var ct := _section_title("Hökmdar kolleksiyası", "♛")
	ct.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch.add_child(ct)
	ch.add_child(UiKit.button("›", func(): StoreScreen.return_to_scene = "profile"; App.go("store")))
	var owned_civs: Array[String] = []
	for civ in Data.civ_ids:
		if Store.best_ruler(civ) >= 0:
			owned_civs.append(civ)
	var count_label := UiKit.label("%d / %d" % [owned_civs.size(), Data.civ_ids.size()], 14, UiKit.DIM)
	cv.add_child(count_label)
	var portraits := HFlowContainer.new()
	portraits.add_theme_constant_override("h_separation", 8)
	portraits.add_theme_constant_override("v_separation", 8)
	cv.add_child(portraits)
	for civ in owned_civs.slice(0, 6):
		var portrait := TextureRect.new()
		portrait.custom_minimum_size = Vector2(66, 76)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		var level := Store.best_ruler(civ)
		var ppath := "res://art/portraits/%s_%d.webp" % [civ, maxi(level, 0) + 1]
		if ResourceLoader.exists(ppath):
			portrait.texture = load(ppath)
		else:
			portrait.texture = MapArt.portrait(civ)
		portraits.add_child(portrait)
	for _i in range(mini(6 - mini(owned_civs.size(), 6), 6)):
		var locked := PanelContainer.new()
		locked.custom_minimum_size = Vector2(66, 76)
		locked.add_theme_stylebox_override("panel", UiKit.box(Color("10172b"), 10, Color(0.5, 0.52, 0.62, 0.35)))
		var lock := UiKit.title("🔒", 23, UiKit.DIM)
		lock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		locked.add_child(lock)
		portraits.add_child(locked)
	if owned_civs.is_empty():
		cv.add_child(UiKit.label(I18n.t("Hələ hökmdar almamısan"), 14, UiKit.DIM))

	# Language and account controls
	var bottom_cols := HBoxContainer.new()
	bottom_cols.add_theme_constant_override("separation", 14)
	_body.add_child(bottom_cols)
	var language_panel := _panel(Color("151d35"), UiKit.LINE, 17)
	language_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_cols.add_child(language_panel)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	language_panel.add_child(lv)
	lv.add_child(_section_title("Dil", "◎"))
	var langs := GridContainer.new()
	langs.columns = 2 if not _wide else 4
	langs.add_theme_constant_override("h_separation", 7)
	lv.add_child(langs)
	for lang in App.LANGS:
		var b := UiKit.button(lang[1], func(): App.set_lang(lang[0]); _build(), "main" if I18n.lang == lang[0] else "second")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 48
		langs.add_child(b)

	var account_panel := _panel(Color("151d35"), UiKit.LINE, 17)
	account_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_cols.add_child(account_panel)
	var ac := VBoxContainer.new()
	ac.add_theme_constant_override("separation", 8)
	account_panel.add_child(ac)
	ac.add_child(_section_title("Hesab", "♟"))
	var actions := GridContainer.new()
	actions.columns = 2 if _wide else 1
	actions.add_theme_constant_override("h_separation", 7)
	actions.add_theme_constant_override("v_separation", 7)
	ac.add_child(actions)
	actions.add_child(UiKit.button("⇥  " + I18n.t("Çıxış"), func(): Net.logout(); App.go("home")))
	if not deleting:
		actions.add_child(UiKit.button("▤  " + I18n.t("Hesabı sil"), func(): deleting = true; _build(), "danger"))
	else:
		_build_delete_form(ac)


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
