class_name RulerSheet
extends RefCounted
## A ruler on one full screen: his own trait, the state's strengths, every soldier he leads with its
## picture, the city guard (mühafizəçi) and his commanders (1st ruler 1, 2nd 2, 3rd 3 different ones).
## A soldier without a painted picture shows "?". Opened by the "Hamısına bax" button that stands
## beside every short ruler description (store, game setup, in the game).


## The short-form button: put it beside a ruler's short description. royal / roster_id: the roster ruler's
## own 11th soldier and id, so the sheet shows the same soldier as the short form ("" = the state's old army)
static func more_button(host: Control, civ: String, level: int, royal := "", roster_id := "") -> Button:
	var b := UiKit.button(I18n.t("Hamısına bax"), func(): open(host, civ, level, royal, roster_id), "second")
	b.icon = MapArt.icon("question")
	b.add_theme_constant_override("icon_max_width", 22)
	b.add_theme_font_size_override("font_size", 16)
	b.custom_minimum_size = Vector2(0, 44)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


## A painted picture of a soldier of this state (null = none yet). `level` is 1…3. Soldiers and the
## city guard take a neighbouring ruler's picture when theirs is missing, as on the map; commanders
## (`variant` 1…level) only their own.
static func art(civ: String, type: String, level: int, variant := 0, rid := "") -> Texture2D:
	if type != "commander":
		return UnitView2D.soldier_art(civ, type, level, rid)
	if not UnitView2D.SOLDIER_ART_FOLDER.has(civ):
		return null
	var folder: String = UnitView2D.SOLDIER_ART_FOLDER[civ]
	if type == "commander":
		var p := "res://art/units/%s/T%d/%s_commander_L%d_%d.webp" % [folder, level, civ, level, variant]
		return load(p) if ResourceLoader.exists(p) else null
	return null


## A square picture, or a big "?" where there is none yet
static func picture(tex: Texture2D, size := 112.0) -> Control:
	var frame := PanelContainer.new()
	var fs := UiKit.box(Color("201913"), 12, UiKit.LINE)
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


## The state's own techs count, so the cards show the real numbers (as ArmyView does)
static func _card_state(civ: String, level: int) -> Dictionary:
	var own_ids := []
	for x in Data.tree_for(civ):
		if x.get("unique", false):
			own_ids.append(x.id)
	return {"players": [{"id": "_card", "civId": civ, "techs": own_ids, "ruler": level}]}


## "Hökmdar məlumatı": the ruler's portrait on parchment, the name, the state, the rarity (a roster ruler),
## the ruler's trait, the ten shared soldiers (the nine common ones and the city guard) and the ruler's own
## 11th soldier with its real numbers. royal: the roster ruler's soldier (its unitType); "" = the state's own
## soldier of this ruler. roster_id: the roster ruler (its name, portrait and rarity).
static func open(host: Control, civ: String, level: int, royal := "", roster_id := "") -> void:
	level = clampi(level, 0, 2)
	var vp := host.get_viewport().get_visible_rect().size
	var wide := vp.x > vp.y
	var u := clampf(vp.y / 756.0 if wide else vp.x / 600.0, 0.5, 1.6)
	var parts := Screens.window(host, I18n.t("Hökmdar məlumatı"))
	var bg: Control = parts[0]
	bg.name = "RulerSheet"
	var col: VBoxContainer = parts[1]
	# the window's ✕ closes this sheet (whatever screen it stands on)
	var close: Button = bg.find_child("Close", true, false)
	for c in close.pressed.get_connections():
		close.pressed.disconnect(c.callable)
	close.pressed.connect(UiKit._click)
	close.pressed.connect(bg.queue_free)
	host.add_child(bg)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.scroll_deadzone = 12
	col.add_child(sc)
	var main: BoxContainer = HBoxContainer.new() if wide else VBoxContainer.new()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation", int(16 * u))
	sc.add_child(main)
	var r: Dictionary = Data.roster.get(roster_id, {}) if roster_id != "" else {}
	if royal == "" and not r.is_empty():
		royal = String(r.get("unitType", ""))
	# the portrait on parchment
	var left := PanelContainer.new()
	var parch := UiKit.box(Color("e9d8b4"), 10, Color("6b4526"))
	parch.set_border_width_all(4)
	for side in ["left", "right", "top", "bottom"]:
		parch.set("content_margin_" + side, 12.0 * u)
	left.add_theme_stylebox_override("panel", parch)
	left.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var lv := Lp.v(u, 8)
	left.add_child(lv)
	var tex: Texture2D = CollectionScreen.portrait(r) if not r.is_empty() else null
	if tex == null:
		for p in ["res://art/portraits/%s_%d.webp" % [civ, level], "res://art/portraits/%s_2.webp" % civ]:
			if ResourceLoader.exists(p):
				tex = load(p)
				break
	var face := TextureRect.new()
	face.name = "Portrait"
	face.texture = tex
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.custom_minimum_size = Vector2(330, 360) * u if wide else Vector2(300, 300) * u
	if tex == null:
		var q := Lp.tc("?", 120.0, Color("6b4526"), u)
		q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		q.set_anchors_preset(Control.PRESET_FULL_RECT)
		face.add_child(q)
	lv.add_child(face)
	var cap := Lp.plate(u, Color.WHITE, 16.0)
	cap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cap.add_child(Lp.tc(I18n.unit_name("commander", civ), 17.0, Lp.CREAM, u))
	lv.add_child(cap)
	main.add_child(left)
	# the name, the state, the rarity, the trait
	var right := Lp.v(u, 12)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.add_child(right)
	var head := Lp.panel(u, Color.WHITE, 18.0)
	var hv := Lp.v(u, 6)
	head.add_child(hv)
	var names: Array = Data.rulers[civ].get(I18n.lang, Data.rulers[civ].az)
	var name := CollectionScreen.rname(r) if not r.is_empty() else String(names[level])
	var nl := Lp.tc(I18n.upper(name), 30.0, Lp.GOLD, u, true)
	nl.name = "Name"
	hv.add_child(nl)
	var cr := Lp.h(u, 8)
	cr.alignment = BoxContainer.ALIGNMENT_CENTER
	var fp := "res://art/flags/%s.webp" % civ
	if ResourceLoader.exists(fp):
		var fl := TextureRect.new()
		fl.texture = load(fp)
		fl.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fl.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		fl.custom_minimum_size = Vector2(30, 22) * u
		cr.add_child(fl)
	cr.add_child(Lp.t(I18n.civ_name(civ), 19.0, Lp.CREAM, u))
	var rt := I18n.ruler_title(civ, level)
	if rt != "" and r.is_empty():
		cr.add_child(Lp.t("·  " + rt, 17.0, Lp.SOFT, u))
	hv.add_child(cr)
	if not r.is_empty():
		var k := CollectionScreen.rar_i(r)
		var chip := Lp.plate(u, CollectionScreen.TINT[k], 16.0)
		chip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		chip.add_child(Lp.tc(I18n.upper(I18n.t(CollectionScreen.RARITY_NAMES[k])), 15.0, CollectionScreen.RARITY_COLORS[k], u))
		hv.add_child(chip)
	var levels: Array = I18n.civ_levels(civ)
	if level < levels.size():
		var ld: Dictionary = levels[level]
		var tl := Lp.tc(String(ld.get("title", "")) + (": " + String(ld.get("text", "")) if String(ld.get("text", "")) != "" else ""), 16.0, Lp.CREAM, u, true)
		tl.name = "Trait"
		hv.add_child(tl)
	right.add_child(head)
	# the army: ten shared soldiers and the 11th
	var army := Lp.panel(u, Color.WHITE, 18.0)
	army.name = "Army"
	var av := Lp.v(u, 10)
	army.add_child(av)
	av.add_child(Lp.plank(I18n.t("Ordu və qoşun birlikləri"), u, 19.0))
	var ah: BoxContainer = Lp.h(u, 14) if wide else Lp.v(u, 14)
	av.add_child(ah)
	var g := GridContainer.new()
	g.columns = 5
	g.add_theme_constant_override("h_separation", int(8 * u))
	g.add_theme_constant_override("v_separation", int(8 * u))
	g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var st_s := _card_state(civ, level)
	for ut in ArmyView.COMMON + ["militia"]:
		g.add_child(_lp_unit(civ, ut, level, u, st_s, SoldierArt.ruler_of_royal(royal)))
	ah.add_child(g)
	var own := royal
	if own == "":
		var al: Array = Rules.army_of(civ)
		own = String(al[mini(level, al.size() - 1)]) if not al.is_empty() else ""
	if own != "":
		ah.add_child(_lp_special(civ, own, level, u, st_s))
	right.add_child(army)


static func _lp_unit(civ: String, ut: String, level: int, u: float, st_s: Dictionary, rid := "") -> Control:
	var p := Lp.tile(u, Color.WHITE, 5.0)
	p.name = "Unit_" + ut
	p.custom_minimum_size = Vector2(92, 112) * u
	var st: Dictionary = Rules.unit_stats(st_s, {"type": ut, "owner": "_card"})
	p.tooltip_text = "%s\n❤ %d  ⚔ %d  🛡 %d  ➜ %d" % [I18n.unit_name(ut, civ, rid), int(st.hp), int(st.attack), int(st.defense), int(st.move)]
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	var v := Lp.v(u, 2)
	var tex := art(civ, ut, level + 1, 0, rid)
	if tex != null:
		var t := TextureRect.new()
		t.texture = tex
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.custom_minimum_size = Vector2(70, 64) * u
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(t)
	else:
		var q := Lp.tc("?", 34.0, Lp.GOLD, u)
		q.custom_minimum_size = Vector2(70, 64) * u
		q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		v.add_child(q)
	var nm := Lp.tc(I18n.unit_name(ut, civ, rid), 12.0, Lp.CREAM, u, true)
	nm.custom_minimum_size.x = 80.0 * u
	v.add_child(nm)
	p.add_child(v)
	return p


static func _lp_special(civ: String, ut: String, level: int, u: float, st_s: Dictionary) -> Control:
	var p := Lp.panel(u, Color(1.25, 1.05, 0.8), 14.0)
	p.name = "Special"
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var v := Lp.v(u, 6)
	p.add_child(v)
	v.add_child(Lp.tc(I18n.upper(I18n.t("Xüsusi birlik")) + ":", 15.0, Lp.SOFT, u))
	var tex := art(civ, ut, level + 1)
	if tex != null:
		var t := TextureRect.new()
		t.texture = tex
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.custom_minimum_size = Vector2(160, 130) * u
		v.add_child(t)
	else:
		v.add_child(ArmyView.unit_picture(civ, ut, level, Color(Data.civs[civ].color), 130.0 * u))
	var nm := Lp.tc(I18n.unit_name(ut, civ), 19.0, Lp.CREAM, u, true)
	nm.name = "SpecialName"
	nm.custom_minimum_size.x = 200.0 * u
	v.add_child(nm)
	var st: Dictionary = Rules.unit_stats(st_s, {"type": ut, "owner": "_card"})
	for s in [["⚔", "Hücum", int(st.attack)], ["🛡", "Müdafiə", int(st.defense)], ["➜", "Hərəkət", int(st.move)], ["❤", "Can", int(st.hp)]]:
		var row := Lp.h(u, 8)
		var a := Lp.t(s[0] + "  " + I18n.t(s[1]) + ":", 16.0, Lp.SOFT, u)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(a)
		row.add_child(Lp.t(str(s[2]), 17.0, Lp.CREAM, u))
		v.add_child(row)
	if int(st.get("range", 1)) > 1:
		var row := Lp.h(u, 8)
		var a := Lp.t("🏹  " + I18n.t("Məsafə") + ":", 16.0, Lp.SOFT, u)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(a)
		row.add_child(Lp.t(str(int(st.range)), 17.0, Lp.CREAM, u))
		v.add_child(row)
	var tt := ArmyView.trait_text(ut)
	if tt != "":
		v.add_child(Lp.tc("✦ " + tt, 14.0, Color("7fd6c9"), u, true))
	return p
