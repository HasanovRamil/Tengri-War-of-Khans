class_name RulerSheet
extends RefCounted
## A ruler on one full screen: his own trait, the state's strengths, every soldier he leads with its
## picture, the city guard (mühafizəçi) and his commanders (1st ruler 1, 2nd 2, 3rd 3 different ones).
## A soldier without a painted picture shows "?". Opened by the "Hamısına bax" button that stands
## beside every short ruler description (store, game setup, in the game).


## The short-form button: put it beside a ruler's short description
static func more_button(host: Control, civ: String, level: int) -> Button:
	var b := UiKit.button(I18n.t("Hamısına bax"), func(): open(host, civ, level), "second")
	b.icon = MapArt.icon("question")
	b.add_theme_constant_override("icon_max_width", 22)
	b.add_theme_font_size_override("font_size", 16)
	b.custom_minimum_size = Vector2(0, 44)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


## A painted picture of a soldier of this state (null = none yet). `level` is 1…3. Soldiers and the
## city guard take a neighbouring ruler's picture when theirs is missing, as on the map; commanders
## (`variant` 1…level) only their own.
static func art(civ: String, type: String, level: int, variant := 0) -> Texture2D:
	if not UnitView2D.SOLDIER_ART_FOLDER.has(civ):
		return null
	var folder: String = UnitView2D.SOLDIER_ART_FOLDER[civ]
	if type == "commander":
		var p := "res://art/units/%s/T%d/%s_commander_L%d_%d.webp" % [folder, level, civ, level, variant]
		return load(p) if ResourceLoader.exists(p) else null
	return UnitView2D.soldier_art(civ, type, level)


## A square picture, or a big "?" where there is none yet
static func picture(tex: Texture2D, size := 112.0) -> Control:
	var frame := PanelContainer.new()
	var fs := UiKit.box(Color("0a1426"), 12, UiKit.LINE)
	fs.content_margin_left = 4
	fs.content_margin_right = 4
	fs.content_margin_top = 4
	fs.content_margin_bottom = 4
	frame.add_theme_stylebox_override("panel", fs)
	frame.custom_minimum_size = Vector2(size, size)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		frame.add_child(tr)
	else:
		var q := UiKit.title("?", int(size * 0.5), UiKit.DIM)
		q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		frame.add_child(q)
	return frame


static func open(host: Control, civ: String, level: int) -> void:
	var vp := host.get_viewport().get_visible_rect().size
	var wide := vp.x > vp.y
	var overlay := ColorRect.new()
	overlay.color = Color(0.02, 0.03, 0.08, 0.92)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	host.add_child(overlay)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24 if wide else 8)
	overlay.add_child(margin)
	var panel := PanelContainer.new()
	var ps := UiKit.box(UiKit.BG, 18, UiKit.GOLD)
	ps.set_border_width_all(2)
	ps.content_margin_left = 14
	ps.content_margin_right = 14
	ps.content_margin_top = 12
	ps.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", ps)
	margin.add_child(panel)
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 10)
	panel.add_child(wrap)

	# top bar: the ruler's name and the close button
	var names: Array = Data.rulers[civ].get(I18n.lang, Data.rulers[civ].az)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	wrap.add_child(bar)
	var head := UiKit.title(String(names[level]), 28, UiKit.GOLD)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.clip_text = true
	head.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bar.add_child(head)
	var close := UiKit.button("✕", func(): overlay.queue_free(), "second")
	close.custom_minimum_size = Vector2(56, 52)
	bar.add_child(close)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.scroll_deadzone = 12
	wrap.add_child(sc)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	sc.add_child(body)
	var cols := 4 if vp.x >= 1200 else (3 if wide else 2)
	_header(body, civ, level)
	_traits(body, civ, level)
	_soldiers(body, civ, level, cols)
	_guard(body, civ, level)
	_commanders(body, civ, level, cols)


static func _section(body: VBoxContainer, text: String) -> void:
	var t := UiKit.title(text, 22, UiKit.GOLD)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(t)


static func _header(body: VBoxContainer, civ: String, level: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	body.add_child(row)
	var portrait: Texture2D = null
	for p in ["res://art/portraits/%s_%d.webp" % [civ, level], "res://art/portraits/%s.webp" % civ]:
		if ResourceLoader.exists(p):
			portrait = load(p)
			break
	if portrait != null:
		row.add_child(UiKit.round_face(portrait, 104.0))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	row.add_child(v)
	v.add_child(UiKit.label(I18n.civ_name(civ), 20, Color(Data.civs[civ].color).lightened(0.35), true))
	var sub := I18n.t("Səviyyə {n}", {"n": level + 1})
	var rt := I18n.ruler_title(civ, level)
	if rt != "":
		sub += " · " + rt
	v.add_child(UiKit.label(sub, 16, UiKit.DIM))
	v.add_child(UiKit.label("⚔ " + ArmyView.count_text(civ, level), 16, UiKit.TURQ, true))


static func _traits(body: VBoxContainer, civ: String, level: int) -> void:
	var c: Dictionary = Data.civs[civ]
	_section(body, I18n.t("Hökmdarın özəlliyi"))
	var levels: Array = I18n.civ_levels(civ)
	if level < levels.size():
		var ld: Dictionary = levels[level]
		body.add_child(UiKit.label(String(ld.get("title", "")), 18, UiKit.TEXT, true))
		body.add_child(UiKit.label(String(ld.get("text", "")), 16, UiKit.DIM))
	_section(body, I18n.t("Dövlət üstünlükləri"))
	for s in I18n.civ_strengths(civ):
		body.add_child(UiKit.label("• " + String(s), 16, UiKit.TEXT))
	var weak := I18n.civ_weakness(civ)
	if weak != "":
		body.add_child(UiKit.label("• " + weak, 16, Color("ff8a80")))
	var doc = c.get("doctrine")
	if doc is Array and doc.size() >= 2:
		body.add_child(UiKit.label("+ " + I18n.t(String(doc[0])), 16, Color("7ddc7d")))
		body.add_child(UiKit.label("− " + I18n.t(String(doc[1])), 16, Color("ff8a80")))


## The state's own techs count, so the cards show the real numbers (as ArmyView does)
static func _card_state(civ: String, level: int) -> Dictionary:
	var own_ids := []
	for x in Data.tree_for(civ):
		if x.get("unique", false):
			own_ids.append(x.id)
	return {"players": [{"id": "_card", "civId": civ, "techs": own_ids, "ruler": level}]}


## One picture card: picture, name, numbers, trait
static func _card(tex: Texture2D, name: String, type: String, st_s: Dictionary, own := false, badge := "") -> Control:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := UiKit.box(Color("1e2447") if own else UiKit.PANEL, 12, UiKit.GOLD if own else UiKit.LINE)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	card.add_child(v)
	v.add_child(picture(tex, 120.0))
	var nm := UiKit.label((badge + " " if badge != "" else "") + name, 15, UiKit.GOLD if own else UiKit.TEXT, true)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(nm)
	var st: Dictionary = Rules.unit_stats(st_s, {"type": type, "owner": "_card"})
	var line := UiKit.label("❤ %d  ⚔ %d  🛡 %d  ➜ %d  🏹 %d" % [int(st.hp), int(st.attack), int(st.defense), int(st.move), int(st.range)], 13, UiKit.TEXT)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(line)
	var tt := ArmyView.trait_text(type)
	if tt != "":
		var tl := UiKit.label("✦ " + tt, 13, UiKit.TURQ)
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(tl)
	return card


static func _grid(body: VBoxContainer, cols: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	body.add_child(g)
	return g


static func _soldiers(body: VBoxContainer, civ: String, level: int, cols: int) -> void:
	var units := ArmyView.units_of(civ, level)
	_section(body, I18n.t("Əsgərlər ({n})", {"n": units.size()}))
	var army: Array = Rules.army_of(civ)
	var st_s := _card_state(civ, level)
	var g := _grid(body, cols)
	# the ruler's own soldiers first, then the 9 common ones
	var ordered := []
	for i in range(army.size() - 1, -1, -1):
		if units.has(army[i]):
			ordered.append(army[i])
	for ut in ArmyView.COMMON:
		ordered.append(ut)
	for ut in ordered:
		var own := army.has(ut)
		g.add_child(_card(art(civ, ut, level + 1), I18n.unit_name(ut, civ), ut, st_s, own, str(10 + army.find(ut)) if own else ""))


static func _guard(body: VBoxContainer, civ: String, level: int) -> void:
	_section(body, I18n.unit_name("militia", civ))
	body.add_child(UiKit.label(I18n.t("Şəhərdə çıxır və onu qoruyur."), 15, UiKit.DIM))
	var g := _grid(body, 1)
	g.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var c := _card(art(civ, "militia", level + 1), I18n.unit_name("militia", civ), "militia", _card_state(civ, level))
	c.custom_minimum_size = Vector2(220, 0)
	g.add_child(c)


static func _commanders(body: VBoxContainer, civ: String, level: int, cols: int) -> void:
	var rank := I18n.unit_name("commander", civ)
	_section(body, I18n.t("Sərkərdələr: {rank} ({n})", {"rank": rank, "n": level + 1}))
	body.add_child(UiKit.label(I18n.t("Bu hökmdarın {n} fərqli sərkərdəsi var.", {"n": level + 1}), 15, UiKit.DIM))
	var st_s := _card_state(civ, level)
	var g := _grid(body, cols)
	for k in range(1, level + 2):
		g.add_child(_card(art(civ, "commander", level + 1, k), "%s %d" % [rank, k], "commander", st_s))
