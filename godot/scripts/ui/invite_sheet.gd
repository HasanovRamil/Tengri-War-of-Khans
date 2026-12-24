class_name InviteSheet
extends RefCounted
## Dostlar → «Dostunu dəvət et»: my invite code in large letters and its link, shared by copying or through
## WhatsApp / Telegram (a web link, so nothing extra is needed on any platform); how many friends I invited;
## and, while my account is new (shared/store.json qut.invite.days), a box for a friend's code.
## The reward: qut.invite.qut Qut for both once the new player finishes their first online game that counts.
## The server decides everything (server/invites.ts: GET /api/invite, POST /api/invite/redeem).

## A code as typed: spaces and dashes out, capitals (a Turkish "i" reads as I)
static func norm(s: String) -> String:
	return s.strip_edges().replace(" ", "").replace("-", "").replace("İ", "I").replace("ı", "I").to_upper()


## What is shared: one line in my language with the code and the link
static func share_text(d: Dictionary) -> String:
	return I18n.t("Tengri: War of Khans-da mənimlə oyna! Qeydiyyatda dəvət kodumu yaz: {code}", {"code": d.get("code", "")}) + " " + String(d.get("link", ""))


static func open(host: Control, on_friend := Callable()) -> Control:
	var cover := ColorRect.new()
	cover.name = "InviteSheet"
	cover.color = Color(0.04, 0.03, 0.02, 0.72)
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.gui_input.connect(func(e: InputEvent):
		if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.pressed:
			cover.queue_free())
	host.add_child(cover)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Yurt.small_box("yt_panel", int(Yurt.PANEL_CORNER), 0.62, Vector4(26, 22, 26, 24)))
	panel.custom_minimum_size.x = minf(560.0, host.get_viewport_rect().size.x - 28.0)
	panel.gui_input.connect(func(_e: InputEvent): panel.accept_event())
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	var hr := HBoxContainer.new()
	hr.add_theme_constant_override("separation", 12)
	v.add_child(hr)
	var t := UiKit.title(I18n.upper(I18n.t("Dostunu dəvət et")), 26, Yurt.LABEL_GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hr.add_child(t)
	hr.add_child(Screens.close_btn(func(): cover.queue_free()))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	v.add_child(body)
	body.add_child(UiKit.label(I18n.t("Yüklənir…"), 18, UiKit.DIM))
	_load(body, on_friend)
	return cover


static func _load(body: VBoxContainer, on_friend: Callable) -> void:
	var r: Dictionary = await Net.call_api("GET", "/api/invite", null, Net.invite_device())
	if not is_instance_valid(body):
		return
	for c in body.get_children():
		c.queue_free()
	if not r.ok:
		body.add_child(UiKit.label(r.error, 18, UiKit.DANGER, true))
		return
	_fill(body, r.data, on_friend)


static func _fill(body: VBoxContainer, d: Dictionary, on_friend: Callable) -> void:
	var qut := int(d.get("qut", 500))
	var lead := UiKit.label(I18n.t("Dostun qeydiyyatda sənin kodunu yazsın. O, ilk onlayn oyununu bitirəndə ikiniz də {qut} Qut alacaqsınız.", {"qut": qut}), 17, UiKit.TEXT, true)
	lead.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(lead)
	# the code, large, and the link under it
	var code_box := PanelContainer.new()
	code_box.add_theme_stylebox_override("panel", UiKit.box(Color(UiKit.BG, 0.85), 14, UiKit.GOLD))
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 2)
	code_box.add_child(cv)
	var cap := UiKit.label(I18n.t("Sənin dəvət kodun"), 15, UiKit.DIM)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(cap)
	var code := UiKit.title(String(d.get("code", "")), 40, Yurt.LABEL_GOLD)
	code.name = "InviteCode"
	code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(code)
	var link := UiKit.label(String(d.get("link", "")), 14, UiKit.DIM)
	link.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	link.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	cv.add_child(link)
	body.add_child(code_box)
	var said := UiKit.label("", 16, Color("7fd6c9"))
	said.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var msg := share_text(d)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var copy := Yurt.gold_button(I18n.upper(I18n.t("Kopyala")), func():
		DisplayServer.clipboard_set(msg)
		said.text = I18n.t("Kopyalandı: dostuna göndər"), true, 50.0)
	copy.name = "CopyInvite"
	row.add_child(copy)
	var wa := Yurt.plate_button("WhatsApp", func(): OS.shell_open("https://wa.me/?text=" + msg.uri_encode()), null, true, 50.0)
	wa.name = "ShareWhatsApp"
	row.add_child(wa)
	var tg := Yurt.plate_button("Telegram", func(): OS.shell_open("https://t.me/share/url?url=%s&text=%s" % [String(d.get("link", "")).uri_encode(), msg.uri_encode()]), null, true, 50.0)
	tg.name = "ShareTelegram"
	row.add_child(tg)
	# three equal buttons on one row: a word each, never broken over two lines
	for b in [copy, wa, tg]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.x = 0
		b.autowrap_mode = TextServer.AUTOWRAP_OFF
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 16)
	copy.size_flags_stretch_ratio = 1.4
	body.add_child(row)
	body.add_child(said)
	var stats := UiKit.label(I18n.t("Dəvət etdiklərin: {n} · Hədiyyə: {m} / {max}", {"n": int(d.get("invited", 0)), "m": int(d.get("rewarded", 0)), "max": int(d.get("maxRewards", 10))}), 16, UiKit.DIM)
	stats.name = "InviteStats"
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(stats)
	var by = d.get("invitedBy")
	if by is Dictionary:
		var who := UiKit.label(I18n.t("Səni {name} dəvət edib.", {"name": by.get("name", "")}), 16, UiKit.DIM)
		who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(who)
	if d.get("canEnter", false):
		_enter_box(body, d, on_friend)


## A friend's code, while my account is new
static func _enter_box(body: VBoxContainer, d: Dictionary, on_friend: Callable) -> void:
	body.add_child(HSeparator.new())
	var head := UiKit.label(I18n.t("Dostunun kodu var?"), 18, UiKit.TEXT, true)
	body.add_child(head)
	var when := UiKit.label(I18n.t("Hesab açılandan sonra {days} gün ərzində yaza bilərsən. Qalıb: {n} gün.", {"days": int(d.get("days", 7)), "n": int(d.get("daysLeft", 0))}), 15, UiKit.DIM)
	when.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(when)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	body.add_child(h)
	var e := LineEdit.new()
	e.name = "FriendCode"
	e.placeholder_text = I18n.t("Dəvət kodu")
	e.custom_minimum_size = Vector2(0, 54)
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.max_length = 9
	e.add_theme_font_override("font", UiKit.font("Commissioner_700Bold"))
	e.add_theme_font_size_override("font_size", 22)
	e.alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_child(e)
	var say := UiKit.label("", 16, UiKit.DIM, true)
	say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var busy := [false]
	var send := func():
		var c := norm(e.text)
		if c == "" or busy[0]:
			return
		busy[0] = true
		say.text = I18n.t("Yoxlanılır…")
		say.add_theme_color_override("font_color", UiKit.DIM)
		var r: Dictionary = await Net.call_api("POST", "/api/invite/redeem", {"code": c}, Net.invite_device())
		busy[0] = false
		if not is_instance_valid(say):
			return
		if r.ok:
			say.text = I18n.t("{name} ilə dost oldunuz. İlk onlayn oyunundan sonra ikiniz də {qut} Qut alacaqsınız.", {"name": r.data.get("friend", ""), "qut": int(r.data.get("qut", 500))})
			say.add_theme_color_override("font_color", Color("7fd6c9"))
			e.editable = false
			if on_friend.is_valid():
				on_friend.call()
		else:
			say.text = r.error
			say.add_theme_color_override("font_color", UiKit.DANGER)
	e.text_submitted.connect(func(_t): send.call())
	var go := Yurt.gold_button(I18n.upper(I18n.t("Yaz")), send, true, 54.0)
	go.name = "SendFriendCode"
	h.add_child(go)
	body.add_child(say)
