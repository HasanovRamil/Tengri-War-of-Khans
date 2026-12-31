extends RefCounted
## The settings of the home screen: a panel that rises from the bottom. Sound and music, the coupon, the
## achievements, the guide and complaints; the language, the text size, the notifications and the privacy
## rules are in the second panel (open_more), opened from the line under the tiles and by the gear of the other pages.

## Used through `const SettingsSheet := preload(…)`: no class_name, so a Windows pack update is enough (see ui/privacy.gd).

const Tg := preload("res://scripts/ui/tg.gd")
const Privacy := preload("res://scripts/ui/privacy.gd")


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
		["Coupon", "Kupon", "Kupon kodu", "tg_i_coupon", func(): cover.queue_free(); open_coupon(host, u)],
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
	var x := Tg.close_x(p, Vector2(w - 54.0 * u, 26.0 * u), u, close)
	x.name = "Close"
	x.add_to_group(UiKit.BACK_CLOSES) # Android's Back closes the panel, not the game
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
		open_more(host, u, func(): App.go("home")))
	more.name = "MoreSettings"
	var ml := Tg.label("%s · %s · %s" % [I18n.t("Dil"), I18n.t("Yazı ölçüsü"), I18n.t("Məxfilik siyasəti")], 16.0 * u, Tg.LIGHT_GOLD, inner, Tg.BOLD, HORIZONTAL_ALIGNMENT_CENTER)
	ml.position.y = 22.0 * u - ml.size.y / 2.0
	more.add_child(ml)
	var boot := host.get_node_or_null("/root/Boot")
	var ver := "v1.0.%d" % int(boot.build) if boot != null and int(boot.build) > 0 else "Tengri: War of Khans"
	var vl := Tg.label(ver, 14.0 * u, Tg.MUTED, inner, Tg.BODY, HORIZONTAL_ALIGNMENT_CENTER)
	vl.position = Vector2(pad, h - 30.0 * u - vl.size.y / 2.0)
	p.add_child(vl)


## The coupon: type a code from a post, the server gives its Qut once per account
static func open_coupon(host: Control, u: float) -> void:
	if not Net.logged_in():
		App.go("account")
		return
	var cover := Tg.veil(host)
	cover.name = "CouponSheet"
	cover.set_meta("settings", true)
	var v := Tg.window(cover, u)
	v.add_child(Tg.words(I18n.t("Kupon kodu"), 25.0 * u, Tg.TEXT, false, Tg.TITLE, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(Tg.words(I18n.t("Instagram və başqa yerlərdə paylaşdığımız kodu yaz, Qut qazan. Hər kod bir hesaba bir dəfə keçir."), 16.0 * u, Tg.MUTED, true, Tg.BODY, HORIZONTAL_ALIGNMENT_CENTER))
	var e := Tg.field(u, I18n.t("Kupon kodu"))
	e.name = "CouponEdit"
	e.max_length = 32
	Tg.paste_sign(e, u)
	e.alignment = HORIZONTAL_ALIGNMENT_CENTER
	e.text_changed.connect(func(x: String):
		var up := x.replace("İ", "I").replace("ı", "I").to_upper()
		if up != x:
			var col := e.caret_column
			e.text = up
			e.caret_column = col)
	v.add_child(e)
	var say := Tg.words(" ", 16.0 * u, Tg.MUTED, true, Tg.BOLD, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(say)
	var tell := func(text: String, color: Color):
		say.text = text
		say.add_theme_color_override("font_color", color)
	var busy := [false]
	var go := func():
		var code := e.text.strip_edges().replace("İ", "I").replace("ı", "I").to_upper()
		if code == "":
			tell.call(I18n.t("Kupon kodunu yaz"), Color("ffa08c"))
			return
		if busy[0]:
			return
		busy[0] = true
		tell.call(I18n.t("Yoxlanılır…"), Tg.MUTED)
		var r: Dictionary = await Store.wallet_act("promo", {"code": code})
		busy[0] = false
		if not is_instance_valid(say):
			return
		if not r.ok:
			tell.call(String(r.get("error", "")), Color("ffa08c"))
			return
		e.text = ""
		tell.call(I18n.t("Kupon qəbul olundu: +{q} Qut", {"q": int(r.result.get("qut", 0))}), Tg.ONLINE)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(10.0 * u))
	v.add_child(row)
	var no := Tg.button(I18n.t("Bağla"), func(): cover.queue_free(), false, u, 54.0)
	no.name = "Close"
	no.add_to_group(UiKit.BACK_CLOSES)
	var ok := Tg.button(I18n.t("Təsdiqlə"), go, true, u, 54.0)
	ok.name = "CouponGo"
	for b in [no, ok]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	e.text_submitted.connect(func(_x): go.call())
	e.grab_focus.call_deferred()


## The second panel: how loud each sound is, the reminders, the text size, the language, the privacy rules
## `actions`: in a game its own lines come first ([text, icon, callable]: the menu, surrender), `on_complain` saves
## the game before the complaint page, and a gold button goes back to the game
static func open_more(host: Control, u: float, on_text: Callable, actions := [], on_complain := Callable()) -> void:
	var cover := Tg.veil(host)
	cover.name = "SettingsMore"
	cover.set_meta("settings", true)
	_fill_more(host, cover, u, on_text, actions, on_complain)


static func _fill_more(host: Control, cover: ColorRect, u: float, on_text: Callable, actions := [], on_complain := Callable()) -> void:
	for c in cover.get_children():
		cover.remove_child(c)
		c.queue_free()
	var v := Tg.sheet(cover, I18n.t("Ayarlar"), u, 390.0 if cover.size.x < cover.size.y else 420.0)
	var again := func(): _fill_more(host, cover, u, on_text, actions, on_complain)
	var complain: Callable = func(): cover.queue_free(); on_complain.call()
	if not on_complain.is_valid():
		complain = UiKit.open_complaints
	if not actions.is_empty():
		var go := HBoxContainer.new()
		go.name = "GameActions"
		go.add_theme_constant_override("separation", roundi(8.0 * u))
		v.add_child(go)
		for a in actions:
			var b := Tg.button(a[0], a[2], false, u, 50.0, true, a[1], 18.0)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			go.add_child(b)
	# the sounds, each with its switch and its slider
	var opts := [["sfx", "Effektlər"], ["music", "Musiqi"], ["voice", "Səs cavabı"]]
	if not Sfx.has_voice():
		opts.pop_back()
	# one switch for all the sound, then each part
	v.add_child(_line(I18n.t("Səs"), Sfx.all_on(), u, "Switch_all", func():
		Sfx.set_all(not Sfx.all_on())
		again.call()))
	for o in opts:
		var key: String = o[0]
		v.add_child(_line(I18n.t(o[1]), Sfx.get(key), u, "Switch_" + key, func():
			Sfx.set_option(key, not Sfx.get(key))
			again.call()))
		v.add_child(_slider(key, I18n.t(o[1]), u, again))
	# phone notifications (Android): the day's reward, a game left halfway; at most one a day
	if Reminders.shows_switch() and App.reminders != null:
		v.add_child(_line(I18n.t("Bildirişlər"), App.reminders.is_on(), u, "NotifSwitch", func():
			App.reminders.set_enabled(not App.reminders.is_on())
			App.push.sync()
			again.call()))
		v.add_child(Tg.words(I18n.t("Gündəlik mükafat və yarımçıq oyun, gündə ən çox bir dəfə."), 15.0 * u, Tg.MUTED, true, Tg.BODY))
		# what the server may send (scripts/push.gd): shown while the notifications are on
		if App.reminders.is_on():
			for k in [["turn", "Onlayn oyunda növbəm çatanda", "PushTurn"], ["news", "Kupon və xəbərlər", "PushNews"]]:
				var kind: String = k[0]
				v.add_child(_line(I18n.t(k[1]), PushDevice.wants(kind), u, k[2], func():
					PushDevice.set_wants(kind, not PushDevice.wants(kind))
					App.push.sync()
					again.call()))
	# the text size: five "A"s
	var names := ["Çox kiçik", "Kiçik", "Orta", "Böyük", "Çox böyük"]
	v.add_child(_head(I18n.t("Yazı ölçüsü"), I18n.t(names[App.text_size + 2]), u))
	var sizes := HBoxContainer.new()
	sizes.add_theme_constant_override("separation", roundi(5.0 * u))
	v.add_child(sizes)
	for i in 5:
		var n := i - 2
		var b := _choice("A", n == App.text_size, u, func():
			if n == App.text_size:
				return
			App.set_text_size(n)
			cover.queue_free()
			on_text.call())
		b.name = "Text_%d" % i
		b.tooltip_text = I18n.t(names[i])
		b.add_theme_font_override("font", UiKit.font(Tg.TITLE))
		b.add_theme_font_size_override("font_size", roundi((14.0 + i * 4.0) * u))
		sizes.add_child(b)
	# the language
	v.add_child(_head(I18n.t("Dil"), "", u))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", roundi(5.0 * u))
	g.add_theme_constant_override("v_separation", roundi(5.0 * u))
	v.add_child(g)
	for l in App.LANGS:
		var code: String = l[0]
		var b := _choice(l[1], I18n.lang == code, u, func():
			App.set_lang(code)
			cover.queue_free()
			UiKit.retheme()
			on_text.call())
		b.name = "Lang_" + code
		g.add_child(b)
	# the privacy rules (scripts/ui/privacy.gd); the contact page and «download my data» are web pages of the server
	v.add_child(_head(I18n.t("Məxfilik siyasəti"), "", u))
	var links := GridContainer.new()
	links.columns = 2
	links.add_theme_constant_override("h_separation", roundi(5.0 * u))
	links.add_theme_constant_override("v_separation", roundi(5.0 * u))
	v.add_child(links)
	for x in [["Qaydaları oxu", "privacy_open", func(): Privacy.open(host, "read")],
			["Əlaqə", "privacy_contact", func(): OS.shell_open(Net.base_url() + "/contact")],
			["Məlumatlarımı yüklə", "privacy_my_data", func(): OS.shell_open(Net.base_url() + "/my-data")],
			["Kupon", "coupon_open", func(): cover.queue_free(); open_coupon(host, u)],
			["Şikayət", "complaints_open", complain]]:
		var b := _choice(I18n.t(x[0]), false, u, x[2])
		b.set_meta(x[1], true)
		links.add_child(b)
	if not actions.is_empty():
		v.add_child(Tg.button(I18n.t("Davam et"), func(): cover.queue_free(), true, u, 58.0))


static func _head(text: String, right: String, u: float) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.custom_minimum_size.y = 34.0 * u
	var l := Tg.words(text, 20.0 * u, Tg.TEXT, false, Tg.TITLE)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_END
	h.add_child(l)
	if right != "":
		var r := Tg.words(right, 16.0 * u, Tg.LIGHT_GOLD)
		r.size_flags_vertical = Control.SIZE_SHRINK_END
		h.add_child(r)
	return h


## One on/off line: the name and the switch
static func _line(text: String, on: bool, u: float, id: String, cb: Callable) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = 44.0 * u
	var l := Tg.label(text, 19.0 * u, Tg.TEXT, 270.0 * u)
	l.position.y = 22.0 * u - l.size.y / 2.0
	c.add_child(l)
	var sw := Tg.switch(c, Rect2(0, 0, 58.0 * u, 44.0 * u), on, u, cb)
	sw.name = id
	sw.tooltip_text = text
	c.resized.connect(func(): sw.position.x = c.size.x - sw.size.x)
	return c


## How loud: letting go saves it; a level of 0 switches the part off
static func _slider(key: String, what: String, u: float, done: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(10.0 * u))
	var sl := HSlider.new()
	sl.name = "Volume_" + key
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = Sfx.level(key) if Sfx.get(key) else 0.0
	sl.custom_minimum_size.y = 44.0 * u
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.focus_mode = Control.FOCUS_NONE
	sl.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	sl.tooltip_text = I18n.t("{what}: səs səviyyəsi", {"what": what})
	for st in [["slider", Tg.TILE], ["grabber_area", Tg.GOLD_LOW], ["grabber_area_highlight", Tg.GOLD]]:
		var sb := UiKit.pill(st[1], roundi(4.0 * u))
		sb.content_margin_top = 4.0 * u
		sb.content_margin_bottom = 4.0 * u
		sl.add_theme_stylebox_override(st[0], sb)
	for st in ["grabber", "grabber_highlight", "grabber_disabled"]:
		sl.add_theme_icon_override(st, _knob(roundi(22.0 * u)))
	row.add_child(sl)
	var pc := Tg.words("%d%%" % roundi(sl.value * 100.0), 16.0 * u, Tg.MUTED, false, Tg.HEAVY, HORIZONTAL_ALIGNMENT_RIGHT)
	pc.custom_minimum_size.x = 46.0 * u
	row.add_child(pc)
	sl.value_changed.connect(func(x: float):
		pc.text = "%d%%" % roundi(x * 100.0)
		Sfx.set_level(key, x, false))
	var finish := func():
		Sfx.set_level(key, sl.value, true)
		if key == "sfx":
			Sfx.click()
		done.call_deferred()
	sl.drag_ended.connect(func(_changed: bool): finish.call())
	sl.drag_started.connect(func(): sl.set_meta("dragging", true))
	sl.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT and not sl.has_meta("dragging"):
			finish.call())
	return row


static var _knobs := {}


## The slider's round cream knob
static func _knob(d: int) -> Texture2D:
	if not _knobs.has(d):
		var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
		for y in d:
			for x in d:
				img.set_pixel(x, y, Color(Tg.TEXT, clampf(d / 2.0 - Vector2(x + 0.5 - d / 2.0, y + 0.5 - d / 2.0).length(), 0.0, 1.0)))
		_knobs[d] = ImageTexture.create_from_image(img)
	return _knobs[d]


## A dark tile with words; the chosen one turquoise with a gold line under it
static func _choice(text: String, on: bool, u: float, cb: Callable) -> Button:
	var b := Button.new()
	b.set_meta("ts", true)
	b.text = text
	b.clip_text = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size.y = 46.0 * u
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_override("font", UiKit.font(Tg.HEAVY if on else Tg.BOLD))
	b.add_theme_font_size_override("font_size", roundi(16.0 * u))
	b.add_theme_constant_override("outline_size", 0)
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(st, Tg.TEXT)
	for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("1f626a") if on else Tg.TILE
		sb.content_margin_left = 4.0 * u
		sb.content_margin_right = 4.0 * u
		sb.content_margin_top = 0.0
		sb.content_margin_bottom = 0.0
		if on:
			sb.border_width_bottom = roundi(4.0 * u)
			sb.border_color = Tg.RIM
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	return b
