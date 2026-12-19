class_name Home
extends Control
## The home screen: continue the saved game, a new game against the computer or on one phone,
## online (account → my games), the language and the sound switches.


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	# the PC layout may give the screen a centred column: lay out again once the real size is known
	resized.connect(func():
		if absf(size.x - _built_for.x) > 1.0 or absf(size.y - _built_for.y) > 1.0:
			_build())
	Layout.fullscreen_changed.connect(_on_fullscreen_changed)


var _built_for := Vector2.ZERO


func _on_fullscreen_changed() -> void:
	if is_inside_tree():
		_build()


func _build() -> void:
	UiKit.clear(self)
	var vs := size if size.x > 0.0 and size.y > 0.0 else get_viewport_rect().size
	_built_for = size
	# a PC window (wide, or the centred column of the PC layout) is short: smaller logo, no extra air
	var short := vs.x > vs.y or vs.y < 1100.0
	var bg := ColorRect.new()
	bg.color = Color8(2, 14, 35)  # the top of the night sky in the picture
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	# the steppe at night: stars, the sun rising over the mountains, the yurts, the meadow under the buttons
	var pic := TextureRect.new()
	pic.texture = UiKit.art("menu_bg")
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_SCALE
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(pic)
	var pic_w := maxf(vs.x, 560.0)
	var pic_h := pic_w * 1844.0 / 853.0
	pic.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	pic.offset_left = -pic_w / 2.0
	pic.offset_right = pic_w / 2.0
	pic.offset_bottom = pic_h

	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_top", 14 if short else 40)
	m.add_theme_constant_override("margin_bottom", 10 if short else 26)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10 if short else 16)
	m.add_child(v)

	# Imperial top bar: player identity opens Profile; Qut opens the redesigned store.
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var profile_btn := UiKit.button("", func():
		Profile.return_to_scene = "home"
		App.go("profile" if Net.logged_in() else "account"), "second")
	profile_btn.name = "HomeProfile"
	profile_btn.custom_minimum_size = Vector2(0, 58)
	profile_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var profile_row := HBoxContainer.new()
	profile_row.add_theme_constant_override("separation", 10)
	profile_btn.add_child(profile_row)
	profile_row.add_child(UiKit.round_face(Profile.face_texture(), 42.0))
	var player_name := Net.user_name if Net.logged_in() else I18n.t("Qonaq")
	var player_label := UiKit.label(player_name, 18, UiKit.TEXT, true)
	player_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	player_label.clip_text = true
	player_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	profile_row.add_child(player_label)
	top.add_child(profile_btn)
	var qut_btn := UiKit.button("◉  QUT  +", func():
		StoreScreen.return_to_scene = "home"
		App.go("store"), "main")
	qut_btn.name = "HomeQutShop"
	qut_btn.custom_minimum_size = Vector2(clampf(vs.x * 0.23, 112.0, 150.0), 58)
	top.add_child(qut_btn)
	v.add_child(top)

	# the logo fills the room the buttons leave (the real logo, godot/icon.png without its square)
	var logo := TextureRect.new()
	logo.texture = UiKit.art("logo")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size.y = 130 if short else 250
	logo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(logo)
	# the sun and the yurts stay in view between the logo and the buttons
	var air := Control.new()
	air.custom_minimum_size.y = 40.0 if short else vs.x * 0.36
	air.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(air)

	# the buttons: a centred column, about three quarters of the width (the meadow shows at the sides)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10 if short else 16)
	col.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.custom_minimum_size.x = minf(vs.x * 0.76, 560.0)
	v.add_child(col)
	# one gold button for the main thing to do (go on with the saved game, or a new one), the other
	# ways to play as navy plates, and the rest as three small tiles in a row
	var saved = App.load_save()
	var first: Button
	if saved != null:
		var st: Dictionary = saved.state
		var human = null
		for p in st.players:
			if not p.isAI:
				human = p
				break
		var face: Texture2D = UiKit.art("phone") if saved.get("mode") == "hotseat" or human == null else _portrait(human)
		first = UiKit.menu_button(face, I18n.t("Davam et"), App.continue_game, true, I18n.t("Tur {n}", {"n": st.round}))
		first.name = "HomeContinue"
		col.add_child(first)
		var ai_btn := UiKit.menu_button(UiKit.art("l_swords"), I18n.t("Kompüterə qarşı"), func(): _setup("ai"))
		ai_btn.name = "HomeNewGame"
		col.add_child(ai_btn)
	else:
		first = UiKit.menu_button(UiKit.art("m_swords"), I18n.t("Kompüterə qarşı"), func(): _setup("ai"), true)
		first.name = "HomeNewGame"
		col.add_child(first)
	var online_btn := UiKit.menu_button(UiKit.art("m_people"), I18n.t("Onlayn"), func(): App.go("online" if Net.logged_in() else "account"))
	online_btn.name = "HomeOnline"
	col.add_child(online_btn)
	var local_btn := UiKit.menu_button(UiKit.art("phone"), I18n.t(Layout.one_device()), func(): _setup("hotseat"))
	local_btn.name = "HomeOneDevice"
	col.add_child(local_btn)
	if short:
		for c in col.get_children():
			c.custom_minimum_size.y = 54
	var tiles := HBoxContainer.new()
	tiles.add_theme_constant_override("separation", 10 if short else 12)
	col.add_child(tiles)
	var academy_btn := UiKit.tile_button(UiKit.art("m_compass"), I18n.t("Təlim"), func(): App.go("academy"))
	academy_btn.name = "HomeAcademy"
	tiles.add_child(academy_btn)
	var store_btn := UiKit.tile_button(UiKit.art("m_crown"), I18n.t("Mağaza"), func(): StoreScreen.return_to_scene = "home"; App.go("store"))
	store_btn.name = "HomeStore"
	tiles.add_child(store_btn)
	var profile_tile := UiKit.tile_button(UiKit.art("m_profile"), I18n.t("Profil"), func(): Profile.return_to_scene = "home"; App.go("profile" if Net.logged_in() else "account"))
	profile_tile.name = "HomeProfileTile"
	tiles.add_child(profile_tile)
	if short:
		for c in tiles.get_children():
			c.custom_minimum_size.y = 84
	# the yurts stand just above the first button whatever the screen's height
	var fit := func():
		var top_y := first.global_position.y - global_position.y - 8.0 - pic_h * 885.0 / 1844.0
		pic.offset_top = top_y
		pic.offset_bottom = top_y + pic_h
	first.item_rect_changed.connect(fit)
	# the column moves without the button moving inside it: follow the column too
	col.item_rect_changed.connect(fit)
	m.item_rect_changed.connect(func(): fit.call_deferred())

	# the footer: a gold rule with a diamond, the three sound switches as small round icons, one line
	v.add_child(_rule())
	var snd := HBoxContainer.new()
	snd.alignment = BoxContainer.ALIGNMENT_CENTER
	snd.add_theme_constant_override("separation", 22)
	for o in [["sfx", "speaker", "Effektlər"], ["music", "note", "Musiqi"], ["voice", "speech", "Səs cavabı"]]:
		var on: bool = Sfx.get(o[0])
		var b := UiKit.round_icon_button(UiKit.art(o[1]), func(): Sfx.set_option(o[0], not Sfx.get(o[0])); _build(), 48.0)
		b.tooltip_text = I18n.t(o[2])
		if not on:
			b.modulate = Color(1, 1, 1, 0.4)
			var slash := Control.new()
			slash.set_anchors_preset(Control.PRESET_FULL_RECT)
			slash.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slash.draw.connect(func(): slash.draw_line(Vector2(10, 10), slash.size - Vector2(10, 10), UiKit.DANGER, 3.0, true))
			b.add_child(slash)
		snd.add_child(b)
	if Layout.is_pc():
		var fs := Layout.is_fullscreen()
		var fs_btn := UiKit.round_icon_button(UiKit.art("windowed" if fs else "fullscreen"), Layout.toggle_fullscreen, 48.0)
		fs_btn.tooltip_text = I18n.t("Pəncərə rejimi (Esc)") if fs else I18n.t("Tam ekran (F11)")
		snd.add_child(fs_btn)
	var gear := UiKit.picture_button("gear", func(): UiKit.open_settings(self, func(): App.go("home")), Vector2(52, 52))
	gear.tooltip_text = I18n.t("Ayarlar")
	snd.add_child(gear)
	if Layout.is_pc():
		var quit := UiKit.round_icon_button(UiKit.art("m_exit"), Layout.quit_game, 48.0)
		quit.name = "Quit"
		quit.tooltip_text = I18n.t("Oyundan çıx")
		snd.add_child(quit)
	v.add_child(snd)
	var note_text := "{n} dövlət · kompüterə qarşı, dostlarla bir kompüterdə və ya onlayn" if Layout.is_pc() else "{n} dövlət · kompüterə qarşı, dostlarla bir telefonda və ya onlayn"
	var note_line := I18n.t(note_text, {"n": Data.civ_ids.size()})
	# the version the player runs (the build number, also after a background update); 0 = editor
	var boot := get_node_or_null("/root/Boot")
	if boot != null and int(boot.build) > 0:
		note_line += "  ·  v1.0.%d" % int(boot.build)
	var note := UiKit.label(note_line, 15, Color(UiKit.GOLD, 0.85))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(note)



static func _rule() -> Control:
	var rule := Control.new()
	rule.custom_minimum_size.y = 14
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.draw.connect(func():
		var w := rule.size.x
		var y := rule.size.y / 2.0
		rule.draw_line(Vector2(w * 0.06, y), Vector2(w * 0.94, y), Color(UiKit.GOLD, 0.55), 1.5)
		var c := Vector2(w / 2.0, y)
		rule.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(10, 0), c + Vector2(0, 6), c + Vector2(-10, 0)]), UiKit.GOLD)
		for k in [-1.0, 1.0]:
			var d := c + Vector2(k * 22.0, 0)
			rule.draw_colored_polygon(PackedVector2Array([d + Vector2(0, -3), d + Vector2(5, 0), d + Vector2(0, 3), d + Vector2(-5, 0)]), Color(UiKit.GOLD, 0.8)))
	return rule


## The ruler of the saved game, for the "Davam et" button
static func _portrait(p: Dictionary) -> Texture2D:
	var path := "res://art/portraits/%s_%d.webp" % [p.civId, int(p.get("ruler", 2))]
	return load(path) if ResourceLoader.exists(path) else MapArt.portrait(p.civId)


## The language list: a dim cover with a window of the languages; tapping outside or ✕ closes it
func _open_langs() -> void:
	var cover := ColorRect.new()
	cover.color = Color(0, 0, 0, 0.62)
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.gui_input.connect(func(e: InputEvent):
		if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.pressed:
			cover.queue_free())
	add_child(cover)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(center)
	var panel := PanelContainer.new()
	var ps := UiKit.box(UiKit.PANEL, 18, UiKit.GOLD)
	ps.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel", ps)
	panel.custom_minimum_size.x = minf(420.0, get_viewport_rect().size.x - 40.0)
	panel.gui_input.connect(func(_e: InputEvent): panel.accept_event())
	center.add_child(panel)
	var m := MarginContainer.new()
	for k in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + k, 14)
	panel.add_child(m)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 12)
	m.add_child(list)
	var head := HBoxContainer.new()
	list.add_child(head)
	var globe := TextureRect.new()
	globe.texture = UiKit.art("m_globe")
	globe.custom_minimum_size = Vector2(34, 34)
	globe.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	globe.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	globe.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(globe)
	var t := UiKit.title(I18n.t("Dil"), 28)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(t)
	var close := UiKit.button("✕", func(): cover.queue_free(), "tab")
	close.custom_minimum_size = Vector2(48, 48)
	close.tooltip_text = I18n.t("Bağla")
	head.add_child(close)
	list.add_child(UiKit.lang_grid(1, func(): cover.queue_free(); _build(), 60.0))


func _setup(mode: String) -> void:
	Setup.mode = mode
	App.go("setup")


static func _flag(id: String, size: int) -> TextureRect:
	var r := TextureRect.new()
	var path := "res://art/flags/%s.webp" % id
	r.texture = load(path) if ResourceLoader.exists(path) else null
	r.custom_minimum_size = Vector2(size, size)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return r