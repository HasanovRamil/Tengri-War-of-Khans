extends RefCounted
## «Şikayət et»: tell us about another player (an offensive name, cheating, abuse). The server keeps the report,
## mails the admins, and a person looks at it (the rules say usually within 48 hours). Opened from the Friends
## screen (by the player's id) and from the lobby seats (by game and seat).
## Used through `const Report := preload("res://scripts/ui/report.gd")` (no class_name, like privacy.gd).

const REASONS := [["name", "Təhqiramiz və ya yersiz ad"], ["cheat", "Saxtakarlıq, bot və ya xəta istifadəsi"], ["abuse", "Təhqir, təhdid və ya aldatma"], ["other", "Başqa səbəb"]]


const Tg := preload("res://scripts/ui/tg.gd")


## The flag for a row; target is {"userId": …} or {"gameId": …, "seat": …}; u = the page's unit
static func button(host: Control, target: Dictionary, name: String, u := 0.0) -> Button:
	if u <= 0.0:
		u = Tg.unit(host.get_viewport_rect().size)
	var b := Tg.tap(null, Rect2(), func(): open(host, target, name))
	b.tooltip_text = I18n.t("Şikayət et")
	b.custom_minimum_size = Vector2(44, 46) * u
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	Tg.icon(b, "tg_i_flag", Rect2(12.0 * u, 13.0 * u, 20.0 * u, 20.0 * u))
	b.set_meta("report_button", true)
	return b


static func open(host: Control, target: Dictionary, name: String) -> Control:
	var u := Tg.unit(host.get_viewport_rect().size)
	var cover := Tg.veil(host)
	cover.set_meta("report", true)
	var close := func():
		if is_instance_valid(cover):
			cover.queue_free()
	var v := Tg.window(cover, u, 358.0)
	var title := Tg.words(I18n.t("Şikayət et"), 26 * u, Tg.TEXT, true, Tg.TITLE)
	v.add_child(title)
	v.add_child(Tg.words(I18n.t("{name} haqqında. Nə baş verib?", {"name": name}), 17 * u, Tg.MUTED, true))
	var st := {"reason": ""}
	var send := Tg.button(I18n.t("Göndər"), func(): pass, true, u, 56.0, true, "", 20.0)
	var arm := func(on: bool):
		send.disabled = not on
		send.modulate = Color.WHITE if on else Color(1, 1, 1, 0.5)
	arm.call(false)
	var picks: Array[Button] = []
	for r in REASONS:
		var id: String = r[0]
		var b := Button.new()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.text = I18n.t(r[1])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size.y = 46.0 * u
		b.add_theme_font_override("font", UiKit.font(Tg.BOLD))
		b.add_theme_font_size_override("font_size", roundi(17 * u))
		b.add_theme_constant_override("outline_size", 0)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(c, Tg.TEXT)
		for s in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			var on: bool = s in ["pressed", "hover_pressed"]
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color("1f626a") if on else Tg.TILE
			sb.border_color = Tg.RIM
			sb.border_width_left = roundi(4.0 * u) if on else 0
			sb.content_margin_left = 14.0 * u
			sb.content_margin_right = 14.0 * u
			sb.content_margin_top = 6.0 * u
			sb.content_margin_bottom = 6.0 * u
			b.add_theme_stylebox_override(s, sb if s != "focus" else StyleBoxEmpty.new())
		b.set_meta("report_reason", id)
		picks.append(b)
		v.add_child(b)
	for b in picks:
		b.pressed.connect(func():
			st.reason = String(b.get_meta("report_reason"))
			for o in picks:
				o.set_pressed_no_signal(o == b)
			arm.call(true))
	var note := Tg.field(u, I18n.t("Qısa izah (istəyə görə)"))
	note.max_length = 300
	v.add_child(note)
	v.add_child(Tg.words(I18n.t("Hər şikayətə insan baxır, adətən 48 saat ərzində. Qaydalar pozulubsa, adı dəyişirik və ya hesabı bloklayırıq."), 15 * u, Tg.MUTED, true, Tg.BODY))
	var msg := Tg.words("", 16 * u, Color("ffa08c"), true)
	msg.visible = false
	v.add_child(msg)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(8 * u))
	v.add_child(row)
	var cancel := Tg.button(I18n.t("Bağla"), close, false, u, 56.0, true, "", 20.0)
	cancel.add_to_group(UiKit.BACK_CLOSES)
	for b in [cancel, send]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	send.set_meta("report_send", true)
	send.pressed.connect(func():
		if send.disabled or st.reason == "":
			return
		arm.call(false)
		msg.visible = false
		var r: Dictionary = await Net.report(target, st.reason, note.text.strip_edges())
		if not is_instance_valid(cover):
			return
		if not r.ok:
			msg.text = r.error
			msg.visible = true
			arm.call(true)
			return
		# done: the same window says thanks, one button closes it
		for c in v.get_children():
			if c != title:
				c.queue_free()
		var ok := Tg.words(I18n.t("Şikayətin göndərildi. Təşəkkür edirik, baxıb lazım olanı edəcəyik."), 18 * u, Tg.ONLINE, true)
		ok.set_meta("report_done", true)
		v.add_child(ok)
		var done := Tg.button(I18n.t("Bağla"), close, true, u, 56.0, true, "", 20.0)
		done.add_to_group(UiKit.BACK_CLOSES)
		v.add_child(done))
	return cover
