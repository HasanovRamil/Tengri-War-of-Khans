class_name SettingsSheet
## The settings of the home screen: a panel that rises from the bottom. Sound and music, the coupon, the
## achievements, the guide and complaints; the language, the text size, the notifications and the privacy
## rules are in the full window (UiKit.open_settings), opened from the line under the tiles.


static func open(host: Control, u: float) -> void:
	var vs := host.get_viewport_rect().size
	var cover := ColorRect.new()
	cover.name = "SettingsSheet"
	cover.color = Tg.VEIL
	cover.size = vs
	cover.set_meta("settings", true)
	cover.gui_input.connect(func(e: InputEvent):
		if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.pressed:
			cover.queue_free())
	host.add_child(cover)
	_fill(host, cover, u)


static func _fill(host: Control, cover: ColorRect, u: float) -> void:
	for c in cover.get_children():
		cover.remove_child(c)
		c.queue_free()
	var close := func(): cover.queue_free()
	var tiles: Array = [
		["Coupon", "Kupon", "Kupon kodu", "tg_i_coupon", func(): cover.queue_free(); UiKit.open_coupon(host)],
		["Achievements", "Nailiyyət", "Nailiyyətlər", "tg_i_star", func(): AchievementsScreen.return_to_scene = "home"; App.go("achievements")],
		["Guide", "Bələdçi", "Oyun bələdçisi", "tg_i_info", func(): AcademyScreen.open_guide = true; App.go("academy")],
		["Complaints", "Şikayət", "Şikayət yaz", "tg_i_complaint", UiKit.open_complaints],
	]
	if Layout.is_pc():
		var fs := Layout.is_fullscreen()
		tiles.append(["Fullscreen", "Pəncərə" if fs else "Tam ekran", "Pəncərə rejimi (Esc)" if fs else "Tam ekran (F11)", "tg_i_full", Layout.toggle_fullscreen])
		tiles.append(["Quit", "Oyundan çıx", "Oyundan çıx", "tg_i_exit", Layout.quit_game])
	var rows := (tiles.size() + 1) / 2
	var vs := cover.size
	var w := minf(vs.x, 390.0 * u if vs.x < vs.y else 420.0 * u)
	var h := (286.0 + 70.0 * rows) * u
	var p := Control.new()
	p.name = "Panel"
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	# a tap on the panel itself does not close it
	p.gui_input.connect(func(_e: InputEvent): p.accept_event())
	p.size = Vector2(w, h)
	p.position = Vector2((vs.x - w) / 2.0, vs.y - h)
	cover.add_child(p)
	Tg.canvas(p, Rect2(Vector2.ZERO, p.size), func(c: Control):
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Tg.PANEL)
		Tg.gold_line(c, c.size.x, 0.0, u, c.size.x / 2.0)
		c.draw_rect(Rect2(20.0 * u, 132.0 * u, c.size.x - 40.0 * u, maxf(1.0, u)), Tg.LINE))
	var pad := 20.0 * u
	var inner := w - pad * 2.0
	var t := Tg.label(I18n.t("Ayarlar"), 29.0 * u, Tg.TEXT, inner - 50.0 * u, Tg.TITLE_BOLD)
	t.position = Vector2(pad, 48.0 * u - t.size.y / 2.0)
	p.add_child(t)
	var x := Tg.tap(p, Rect2(w - 54.0 * u, 26.0 * u, 44.0 * u, 44.0 * u), close)
	x.name = "Close"
	x.add_to_group(UiKit.BACK_CLOSES) # Android's Back closes the panel, not the game
	x.tooltip_text = I18n.t("Bağla")
	Tg.canvas(x, Rect2(Vector2.ZERO, x.size), func(c: Control):
		var a := Vector2(14.0, 14.0) * u
		var b := Vector2(30.0, 30.0) * u
		c.draw_line(a, b, Tg.TEXT, 3.2 * u, true)
		c.draw_line(Vector2(b.x, a.y), Vector2(a.x, b.y), Tg.TEXT, 3.2 * u, true))
	for i in 2:
		var o: Array = [["sfx", "Səs", "Sound"], ["music", "Musiqi", "Music"]][i]
		var cy := (104.0 + 57.0 * i) * u
		var l := Tg.label(I18n.t(o[1]), 19.0 * u, Tg.TEXT, inner - 70.0 * u)
		l.position = Vector2(pad, cy - l.size.y / 2.0)
		p.add_child(l)
		var sw := Tg.switch(p, Rect2(w - pad - 58.0 * u, cy - 22.0 * u, 58.0 * u, 44.0 * u), Sfx.get(o[0]), u, func():
			Sfx.set_option(o[0], not Sfx.get(o[0]))
			_fill(host, cover, u))
		sw.name = o[2]
		sw.tooltip_text = I18n.t(o[1])
	var tw := (inner - 10.0 * u) / 2.0
	var y0 := 194.0 * u
	for i in tiles.size():
		var s: Array = tiles[i]
		var b := Tg.tap(p, Rect2(pad + (tw + 10.0 * u) * (i % 2), y0 + 70.0 * u * (i / 2), tw, 60.0 * u), s[4])
		b.name = s[0]
		b.tooltip_text = I18n.t(s[2])
		Tg.canvas(b, Rect2(Vector2.ZERO, b.size), func(c: Control): c.draw_rect(Rect2(Vector2.ZERO, c.size), Tg.TILE))
		Tg.icon(b, s[3], Rect2(Vector2(15.0, 15.0) * u, Vector2(30.0, 30.0) * u))
		var l := Tg.label(I18n.t(s[1]), 18.0 * u, Tg.TEXT, tw - 64.0 * u)
		l.position = Vector2(56.0 * u, 30.0 * u - l.size.y / 2.0)
		b.add_child(l)
	# what is used once: in the full window
	var y := y0 + 70.0 * u * rows - 4.0 * u
	var more := Tg.tap(p, Rect2(pad, y, inner, 44.0 * u), func():
		cover.queue_free()
		UiKit.open_settings(host, func(): App.go("home")))
	more.name = "MoreSettings"
	var ml := Tg.label("%s · %s · %s" % [I18n.t("Dil"), I18n.t("Yazı ölçüsü"), I18n.t("Məxfilik siyasəti")], 16.0 * u, Tg.LIGHT_GOLD, inner, Tg.BOLD, HORIZONTAL_ALIGNMENT_CENTER)
	ml.position.y = 22.0 * u - ml.size.y / 2.0
	more.add_child(ml)
	var boot := host.get_node_or_null("/root/Boot")
	var ver := "v1.0.%d" % int(boot.build) if boot != null and int(boot.build) > 0 else "Tengri: War of Khans"
	var vl := Tg.label(ver, 14.0 * u, Tg.MUTED, inner, Tg.BODY, HORIZONTAL_ALIGNMENT_CENTER)
	vl.position = Vector2(pad, h - 30.0 * u - vl.size.y / 2.0)
	p.add_child(vl)
