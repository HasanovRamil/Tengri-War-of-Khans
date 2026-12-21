class_name MailScreen
extends Control
## "Mesajlar" (mock-up 17): the account's letters from the server (server/mail.ts). Rewards are
## taken with "Götür" (or all at once), a letter without a reward to take can be deleted. Players
## never write letters: they come from the game (by an i18n key) or from an admin (as written).

## what the server sent: {mail: [...], unread, rewards}
var data := {}
var error := ""
var busy := false
## "all" / "reward" / "system"
var tab := "all"
## the open letter's id ("" = none)
var open_id := ""

var _u := 1.0
var _wide := false


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_meta("keep_scroll", true)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if not Net.logged_in():
		App.go.call_deferred("account")
		return
	Net.mail_changed.connect(refresh)
	_build()
	refresh()


func refresh() -> void:
	var r: Dictionary = await Net.call_api("GET", "/api/mail")
	if not is_inside_tree():
		return
	_take(r)


func _take(r: Dictionary) -> void:
	if r.ok:
		data = r.data
		error = ""
		if r.data.has("wallet"):
			Store._take_wallet(r.data.wallet)
	else:
		error = I18n.t(str(r.error))
	busy = false
	_build()


func _act(path: String, body := {}) -> void:
	if busy:
		return
	busy = true
	_take(await Net.call_api("POST", path, body))


func _open(m: Dictionary) -> void:
	open_id = String(m.id)
	if not m.get("read", false):
		m.read = true
		Net.call_api("POST", "/api/mail/read", {"id": open_id})
	_build()


# ---------- the words of a letter ----------


static func title_of(m: Dictionary) -> String:
	if m.get("title") != null:
		return String(m.title)
	return I18n.t(String(m.get("key", "")), _params(m))


static func body_of(m: Dictionary) -> String:
	if m.get("body") != null:
		return String(m.body)
	return I18n.t(String(m.get("bodyKey", "")), _params(m)) if m.get("bodyKey") != null else ""


static func _params(m: Dictionary) -> Dictionary:
	return m.get("params", {}) if m.get("params") is Dictionary else {}


static func when(ms: float) -> String:
	var now := Time.get_unix_time_from_system()
	var at := int(ms / 1000.0)
	var d := Time.get_datetime_dict_from_unix_time(at + Time.get_time_zone_from_system().bias * 60)
	var today := Time.get_date_dict_from_unix_time(int(now) + Time.get_time_zone_from_system().bias * 60)
	var hm := "%02d:%02d" % [d.hour, d.minute]
	if d.year == today.year and d.month == today.month and d.day == today.day:
		return I18n.t("Bu gün") + " " + hm
	var y := Time.get_date_dict_from_unix_time(int(now) - 86400 + Time.get_time_zone_from_system().bias * 60)
	if d.year == y.year and d.month == y.month and d.day == y.day:
		return I18n.t("Dünən") + " " + hm
	return "%02d.%02d.%d" % [d.day, d.month, d.year]


static func waiting(m: Dictionary) -> bool:
	return m.get("kind") == "reward" and not m.get("claimed", false) and int(m.get("qut", 0)) > 0


# ---------- the page ----------


func _build() -> void:
	var parts := Yurt.frame(self, I18n.t("Mesajlar"), func(): App.go("home"), {"no_panel": true, "qut_pill": true})
	_u = parts.u
	_wide = parts.wide
	var body: VBoxContainer = parts.body
	body.add_theme_constant_override("separation", int(14 * _u))
	if data.is_empty():
		var l := _text(error if error != "" else I18n.t("Yüklənir…"), 18, Color("ff8a80") if error != "" else Yurt.SOFT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(l)
		return
	var list: Array = data.get("mail", [])
	# the tabs, and "Hamısını götür" while any reward waits
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", int(10 * _u))
	body.add_child(top)
	var tabs := Yurt.tabs([["all", I18n.t("Hamısı")], ["reward", I18n.t("Mükafatlar")], ["system", I18n.t("Sistem")]], tab, func(id: String): tab = id; _build(), 50.0 * _u)
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(tabs)
	var write := Yurt.plate_button(I18n.upper(I18n.t("Şikayətlər")), func():
		load("res://scripts/complaints.gd").return_to = "mail"
		App.go("complaints"), null, true, 50.0 * _u)
	write.name = "Complaints"
	write.autowrap_mode = TextServer.AUTOWRAP_OFF
	write.custom_minimum_size.x = 190.0 * _u
	if _wide:
		top.add_child(write)
	if int(data.get("rewards", 0)) > 0:
		var all := Yurt.gold_button(I18n.upper(I18n.t("Hamısını götür")), func(): _act("/api/mail/claim-all"), not busy, 50.0 * _u)
		all.name = "ClaimAll"
		if _wide:
			top.add_child(all)
		else:
			body.add_child(all)
	if not _wide:
		body.add_child(write)
	if error != "":
		var el := _text(error, 17, Color("ff8a80"))
		el.name = "Error"
		body.add_child(el)
	var shown := list.filter(func(m): return tab == "all" or m.get("kind") == tab)
	var opened := {}
	for m in list:
		if String(m.id) == open_id:
			opened = m
	var letters := _section()
	var lv: VBoxContainer = letters[1]
	lv.name = "Letters"
	if shown.is_empty():
		var none := _text(I18n.t("Hələ məktub yoxdur"), 17, Yurt.SOFT)
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lv.add_child(none)
	for m in shown:
		lv.add_child(_row(m, String(m.id) == open_id))
	var detail: Control = _detail(opened) if not opened.is_empty() else null
	if _wide:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", int(16 * _u))
		letters[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(letters[0])
		if detail == null:
			detail = _text(I18n.t("Oxumaq üçün məktub seç"), 17, Yurt.SOFT)
			detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(detail)
		body.add_child(row)
	else:
		body.add_child(letters[0])
		if detail != null:
			body.add_child(detail)


## One letter in the list: the scroll with its seal, the title, when; a red dot while unread
func _row(m: Dictionary, on: bool) -> Control:
	var b := Button.new()
	b.name = "Mail_" + String(m.id)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size.y = 76.0 * _u
	var sb := Yurt.box_of("lp_wood", 18, 1.0, Vector4.ZERO)
	if on:
		sb.modulate_color = Color(1.3, 1.15, 0.85)
	var hv: StyleBoxTexture = sb.duplicate()
	hv.modulate_color = sb.modulate_color * Color(1.1, 1.08, 1.04)
	for st in ["normal", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("hover", hv)
	b.pressed.connect(UiKit._click)
	b.pressed.connect(func(): _open(m))
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 14 * _u
	h.offset_right = -14 * _u
	h.add_theme_constant_override("separation", int(12 * _u))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var ic := TextureRect.new()
	ic.texture = UiKit.art("lp_i_chest" if m.get("kind") == "reward" else "yt_i_mail")
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(48, 48) * _u
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var t := _text(title_of(m) + ("  +%d QUT" % int(m.qut) if waiting(m) else ""), 18, Yurt.CREAM)
	t.clip_text = true
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(t)
	var w := _text(when(float(m.get("at", 0))), 14, Yurt.SOFT)
	w.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(w)
	if not m.get("read", false):
		var dot := ColorRect.new()
		dot.name = "Unread"
		dot.color = Color("e04a3a")
		dot.custom_minimum_size = Vector2(12, 12) * _u
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(dot)
	return b


## The open letter on parchment: the title, when, the words, the reward, Götür / Sil
func _detail(m: Dictionary) -> Control:
	var p := PanelContainer.new()
	p.name = "Letter"
	var sb := UiKit.box(Color("e9d8b4"), 6, Color("6b4526"))
	sb.set_border_width_all(3)
	sb.content_margin_left = 22 * _u
	sb.content_margin_right = 22 * _u
	sb.content_margin_top = 18 * _u
	sb.content_margin_bottom = 18 * _u
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 6
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(8 * _u))
	p.add_child(v)
	var ink := Color("3a2410")
	var t := UiKit.title(I18n.upper(title_of(m)), int(22 * _u), ink)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	v.add_child(UiKit.label(when(float(m.get("at", 0))), int(14 * _u), Color("7a5a3a")))
	var words := body_of(m)
	if words != "":
		var bl := UiKit.label(words, int(17 * _u), ink)
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(bl)
	if m.get("kind") == "reward" and int(m.get("qut", 0)) > 0:
		var gift := PanelContainer.new()
		var gb := UiKit.box(Color(0, 0, 0, 0.08), 6, Color("b89a6a"))
		gb.set_border_width_all(1)
		gb.set_content_margin_all(10 * _u)
		gift.add_theme_stylebox_override("panel", gb)
		v.add_child(gift)
		var gh := HBoxContainer.new()
		gh.add_theme_constant_override("separation", int(10 * _u))
		gift.add_child(gh)
		var coin := TextureRect.new()
		coin.texture = UiKit.art("lp_i_chest")
		coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		coin.custom_minimum_size = Vector2(40, 40) * _u
		gh.add_child(coin)
		var amount := UiKit.title("+%d QUT" % int(m.qut), int(22 * _u), ink)
		amount.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gh.add_child(amount)
		if m.get("claimed", false):
			gh.add_child(UiKit.label("✓ " + I18n.t("Götürüldü"), int(15 * _u), Color("3f7a2c"), true))
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", int(10 * _u))
	v.add_child(acts)
	var id := String(m.id)
	if waiting(m):
		var take := Yurt.gold_button(I18n.upper(I18n.t("Götür")), func(): _act("/api/mail/claim", {"id": id}), not busy, 54.0 * _u)
		take.name = "Claim"
		take.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		acts.add_child(take)
	else:
		var del := Yurt.plate_button(I18n.upper(I18n.t("Sil")), func():
			open_id = ""
			_act("/api/mail/delete", {"id": id}), null, not busy, 54.0 * _u)
		del.name = "Delete"
		del.autowrap_mode = TextServer.AUTOWRAP_OFF
		del.custom_minimum_size.x = 150.0 * _u
		for st in ["normal", "hover", "pressed", "hover_pressed"]:
			var rb := Yurt.wood_box(16, true)
			rb.modulate_color = {"normal": Color.WHITE, "hover": Color(1.12, 1.08, 1.04), "pressed": Color(0.82, 0.8, 0.78), "hover_pressed": Color(0.82, 0.8, 0.78)}[st]
			del.add_theme_stylebox_override(st, rb)
		acts.add_child(del)
	return p


func _section() -> Array:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Yurt.box_of("yt_panel_s", 43, 1.0, Vector4(18, 16, 18, 18) * _u))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(8 * _u))
	p.add_child(v)
	return [p, v]


func _text(text: String, size_px: float, color: Color) -> Label:
	var l := UiKit.label(text, int(size_px * _u), color, true)
	l.set_meta("ts", true)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.add_theme_color_override("font_outline_color", Yurt.OUTLINE)
	l.add_theme_constant_override("outline_size", maxi(2, roundi(size_px * 0.16 * _u)))
	return l
