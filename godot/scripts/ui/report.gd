extends RefCounted
## «Şikayət et»: tell us about another player (an offensive name, cheating, abuse). The server keeps the report,
## mails the admins, and a person looks at it (the rules say usually within 48 hours). Opened from the Friends
## screen (by the player's id) and from the lobby seats (by game and seat).
## Used through `const Report := preload("res://scripts/ui/report.gd")` (no class_name, like privacy.gd).

const REASONS := [["name", "Təhqiramiz və ya yersiz ad"], ["cheat", "Saxtakarlıq, bot və ya xəta istifadəsi"], ["abuse", "Təhqir, təhdid və ya aldatma"], ["other", "Başqa səbəb"]]


## The 🚩 button for a row; target is {"userId": …} or {"gameId": …, "seat": …}
static func button(host: Control, target: Dictionary, name: String) -> Button:
	var b := UiKit.button("🚩", func(): open(host, target, name), "second")
	b.tooltip_text = I18n.t("Şikayət et")
	b.custom_minimum_size = Vector2(56, 52)
	b.set_meta("report_button", true)
	return b


static func open(host: Control, target: Dictionary, name: String) -> Control:
	var cover := ColorRect.new()
	cover.color = Color(0.01, 0.03, 0.07, 0.8)
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_STOP
	cover.set_meta("report", true)
	var close := func():
		if is_instance_valid(cover):
			cover.queue_free()
	cover.gui_input.connect(func(e: InputEvent):
		if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.pressed:
			close.call())
	host.add_child(cover)
	var view := host.get_viewport_rect().size
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(center)
	var panel := PanelContainer.new()
	var ps := UiKit.box(UiKit.PANEL, 24, UiKit.GOLD)
	ps.set_border_width_all(2)
	ps.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", ps)
	panel.custom_minimum_size.x = minf(560.0, view.x - 28.0)
	panel.gui_input.connect(func(_e: InputEvent): panel.accept_event())
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var hr := HBoxContainer.new()
	v.add_child(hr)
	var title := UiKit.title(I18n.t("Şikayət et"), 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hr.add_child(title)
	hr.add_child(UiKit._close_button(close))
	v.add_child(UiKit.label(I18n.t("{name} haqqında. Nə baş verib?", {"name": name}), 19, UiKit.DIM))
	var st := {"reason": ""}
	var send := UiKit.button(I18n.t("Göndər"), func(): pass, "main", false)
	var picks: Array[Button] = []
	for r in REASONS:
		var id: String = r[0]
		var b := Button.new()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.text = I18n.t(r[1])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size.y = 54
		b.add_theme_font_size_override("font_size", 19)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for s in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			var on: bool = s in ["pressed", "hover_pressed"]
			var sb := UiKit.box(Color(UiKit.GOLD, 0.18) if on else UiKit.PANEL2, 12, UiKit.GOLD if on else UiKit.LINE)
			sb.set_border_width_all(2)
			sb.content_margin_left = 14
			sb.content_margin_right = 14
			b.add_theme_stylebox_override(s, sb if s != "focus" else StyleBoxEmpty.new())
		b.set_meta("report_reason", id)
		picks.append(b)
		v.add_child(b)
	for b in picks:
		b.pressed.connect(func():
			st.reason = String(b.get_meta("report_reason"))
			for o in picks:
				o.set_pressed_no_signal(o == b)
			send.disabled = false)
	var note := UiKit.input(I18n.t("Qısa izah (istəyə görə)"))
	note.max_length = 300
	v.add_child(note)
	v.add_child(UiKit.label(I18n.t("Hər şikayətə insan baxır, adətən 48 saat ərzində. Qaydalar pozulubsa, adı dəyişirik və ya hesabı bloklayırıq."), 16, UiKit.DIM))
	var msg := UiKit.label("", 18, Color("ff8a80"), true)
	msg.visible = false
	v.add_child(msg)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var cancel := UiKit.button(I18n.t("Bağla"), close, "second")
	for b in [cancel, send]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 60
		row.add_child(b)
	send.set_meta("report_send", true)
	send.pressed.connect(func():
		if send.disabled or st.reason == "":
			return
		send.disabled = true
		msg.visible = false
		var r: Dictionary = await Net.report(target, st.reason, note.text.strip_edges())
		if not is_instance_valid(cover):
			return
		if not r.ok:
			msg.text = r.error
			msg.visible = true
			send.disabled = false
			return
		# done: the same window says thanks, one button closes it
		for c in v.get_children():
			if c != hr:
				c.queue_free()
		var ok := UiKit.label(I18n.t("Şikayətin göndərildi. Təşəkkür edirik, baxıb lazım olanı edəcəyik."), 20, UiKit.TURQ, true)
		ok.set_meta("report_done", true)
		v.add_child(ok)
		var done := UiKit.button(I18n.t("Bağla"), close, "main")
		done.custom_minimum_size.y = 60
		v.add_child(done))
	return cover
