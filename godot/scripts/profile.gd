class_name Profile
extends Control
## Player dashboard: identity, online record, milestones, language and account actions.

static var return_to_scene := "home"

var me := {}
var error := ""
var deleting := false
var del_error := ""
var busy := false
var _pass: LineEdit


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if not Net.logged_in():
		App.go.call_deferred("account")
		return
	_build()
	var r: Dictionary = await Net.call_api("GET", "/api/me")
	if not is_inside_tree():
		return
	if r.ok:
		me = r.data
	else:
		error = r.error
	_build()


## A round badge with the first letter of a name
static func avatar(name: String, size: int) -> Control:
	var p := PanelContainer.new()
	var sb := UiKit.box(UiKit.PANEL2, size / 2, UiKit.GOLD)
	sb.set_border_width_all(2)
	sb.content_margin_left = 0
	sb.content_margin_right = 0
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(size, size)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := UiKit.title(name.substr(0, 1).to_upper() if name != "" else "?", int(size * 0.5))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	p.add_child(l)
	return p


func _stat_card(value: String, caption: String, accent: Color = UiKit.GOLD) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 14, UiKit.LINE))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	p.add_child(v)
	var n := UiKit.title(value, 30, accent)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	var l := UiKit.label(I18n.t(caption), 15, UiKit.DIM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	return p


func _milestone(title_text: String, detail: String, unlocked: bool) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL2 if unlocked else UiKit.PANEL, 12, UiKit.GOLD if unlocked else UiKit.LINE))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	var mark := UiKit.title("✦ " + I18n.t(title_text) if unlocked else "◇ " + I18n.t(title_text), 18, UiKit.GOLD if unlocked else UiKit.DIM)
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(mark)
	var d := UiKit.label(I18n.t(detail), 14, UiKit.DIM)
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(d)
	return p


func _build() -> void:
	var parts := UiKit.page(self, I18n.t("Profil"), func(): App.go(return_to_scene))
	var body: VBoxContainer = parts[0]
	var name: String = str(me.get("name", Net.user_name))
	var stats: Dictionary = me.get("stats", {})
	var played := int(stats.get("played", 0))
	var won := int(stats.get("won", 0))
	var playing := int(stats.get("playing", 0))
	var friends := int(stats.get("friends", 0))
	var win_rate := roundi(float(won) * 100.0 / float(played)) if played > 0 else 0
	var owned: Array = me.get("owned", [])
	var compact := get_viewport_rect().size.x < 720.0

	# Identity card
	var hero := PanelContainer.new()
	hero.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL2, 18, UiKit.GOLD))
	var hero_row := HBoxContainer.new()
	hero_row.add_theme_constant_override("separation", 14)
	hero.add_child(hero_row)
	hero_row.add_child(avatar(name, 76))
	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.add_theme_constant_override("separation", 3)
	hero_row.add_child(identity)
	identity.add_child(UiKit.title(name, 27, UiKit.TEXT))
	if me.get("email", "") != "":
		identity.add_child(UiKit.label(str(me.email), 16, UiKit.DIM))
	if me.get("createdAt", 0):
		var d := Time.get_date_dict_from_unix_time(int(float(me.createdAt) / 1000.0))
		identity.add_child(UiKit.label(I18n.t("Qeydiyyat: {date}", {"date": "%02d.%02d.%d" % [d.day, d.month, d.year]}), 15, UiKit.DIM))
	var status_text := I18n.t("Premium oyunçu") if bool(me.get("premium", false)) else I18n.t("Tengri oyunçusu")
	identity.add_child(UiKit.label("✦ " + status_text, 15, UiKit.GOLD if bool(me.get("premium", false)) else UiKit.TURQ, true))
	body.add_child(hero)

	# A quick performance summary
	var summary := PanelContainer.new()
	summary.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 14, UiKit.LINE))
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 5)
	summary.add_child(sv)
	var sr := HBoxContainer.new()
	sv.add_child(sr)
	var stitle := UiKit.label(I18n.t("Xaqan göstəriciləri"), 18, UiKit.TEXT, true)
	stitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sr.add_child(stitle)
	sr.add_child(UiKit.title("%d%%" % win_rate, 23, UiKit.GOLD))
	sv.add_child(UiKit.label(I18n.t("Qələbə faizi · bitmiş online oyunlara əsasən"), 14, UiKit.DIM))
	var progress := ProgressBar.new()
	progress.custom_minimum_size.y = 10
	progress.show_percentage = false
	progress.max_value = 100
	progress.value = win_rate
	progress.add_theme_stylebox_override("background", UiKit.box(UiKit.PANEL2, 6))
	progress.add_theme_stylebox_override("fill", UiKit.box(UiKit.GOLD, 6))
	sv.add_child(progress)
	body.add_child(summary)

	body.add_child(UiKit.title(I18n.t("Online statistika"), 23, UiKit.TEXT))
	if not stats.is_empty():
		var grid := GridContainer.new()
		grid.columns = 2 if compact else 4
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		grid.add_child(_stat_card(str(played), "Bitən oyun"))
		grid.add_child(_stat_card(str(won), "Qələbə", UiKit.OK))
		grid.add_child(_stat_card(str(playing), "Davam edən", UiKit.TURQ))
		grid.add_child(_stat_card(str(friends), "Dost"))
		body.add_child(grid)
	elif error != "":
		body.add_child(UiKit.label(error, 17, Color("ff8a80")))
	else:
		body.add_child(UiKit.label(I18n.t("Statistika yüklənir…"), 17, UiKit.DIM))

	# Achievements are calculated from the existing server statistics; no extra server data is assumed.
	body.add_child(UiKit.title(I18n.t("Nailiyyətlər"), 23, UiKit.TEXT))
	var milestones := GridContainer.new()
	milestones.columns = 1 if compact else 3
	milestones.add_theme_constant_override("h_separation", 8)
	milestones.add_theme_constant_override("v_separation", 8)
	milestones.add_child(_milestone("İlk qələbə", "Bir online oyunda qalib gəl", won >= 1))
	milestones.add_child(_milestone("Təcrübəli xaqan", "10 online oyunu tamamla · %d/10" % mini(played, 10), played >= 10))
	milestones.add_child(_milestone("Dostluq elçisi", "5 dost qazan · %d/5" % mini(friends, 5), friends >= 5))
	body.add_child(milestones)

	# Collection and social shortcuts
	var extras := GridContainer.new()
	extras.columns = 2
	extras.add_theme_constant_override("h_separation", 8)
	extras.add_child(_stat_card(str(owned.size()), "Hökmdar kolleksiyası", UiKit.GOLD))
	var friends_button := UiKit.button("👥 " + I18n.t("Dostlar") + " · %d" % friends, func(): App.go("friends"))
	friends_button.custom_minimum_size.y = 76
	extras.add_child(friends_button)
	body.add_child(extras)

	body.add_child(UiKit.title("🌐 " + I18n.t("Dil"), 23, UiKit.TEXT))
	var langs := GridContainer.new()
	langs.columns = 2 if compact else 4
	langs.add_theme_constant_override("h_separation", 8)
	langs.add_theme_constant_override("v_separation", 8)
	for lang in App.LANGS:
		var b := UiKit.button(lang[1], func(): App.set_lang(lang[0]); _build(), "main" if I18n.lang == lang[0] else "second")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 54
		b.clip_text = true
		langs.add_child(b)
	body.add_child(langs)

	body.add_child(UiKit.title(I18n.t("Hesab"), 23, UiKit.TEXT))
	body.add_child(UiKit.button("🚪 " + I18n.t("Çıxış"), func(): Net.logout(); App.go("home")))
	if not deleting:
		body.add_child(UiKit.button("🗑 " + I18n.t("Hesabı sil"), func(): deleting = true; _build(), "danger"))
		return

	# Deleting requires the password again.
	var delete_box := PanelContainer.new()
	delete_box.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 16, UiKit.DANGER))
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 10)
	delete_box.add_child(bv)
	bv.add_child(UiKit.title(I18n.t("Hesabı həmişəlik sil"), 24, Color("ff8a80")))
	bv.add_child(UiKit.label(I18n.t("İstifadəçi adın, e-poçtun və şifrən serverdən silinəcək. Davam edən online oyunlarda imperiyan kompüterə veriləcək. Bu geri qaytarılmır."), 16, UiKit.TEXT))
	_pass = UiKit.input(I18n.t("Şifrə"), "", true)
	bv.add_child(_pass)
	if del_error != "":
		bv.add_child(UiKit.label(del_error, 17, Color("ff8a80"), true))
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	var cancel := UiKit.button(I18n.t("Ləğv et"), func(): deleting = false; del_error = ""; _build())
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(cancel)
	var confirm := UiKit.button(I18n.t("Gözlə…") if busy else I18n.t("Sil"), _delete, "danger", not busy)
	confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(confirm)
	bv.add_child(actions)
	body.add_child(delete_box)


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
