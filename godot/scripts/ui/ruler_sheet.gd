class_name RulerSheet
extends RefCounted
## A ruler on one full screen: his own trait, the state's strengths, every soldier he leads with its
## picture, the city guard (mühafizəçi) and his commanders (1st ruler 1, 2nd 2, 3rd 3 different ones).
## A soldier without a painted picture shows "?". Opened by the "Hamısına bax" button that stands
## beside every short ruler description (store, game setup, in the game).

const Tg := preload("res://scripts/ui/tg.gd")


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
	var fs := UiKit.box(UiKit.PANEL2, 0)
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


## "Hökmdar məlumatı", a sheet in the look of ui/tg.gd: the ruler's portrait, the name, the state, the fame (a
## roster ruler), the trait, the ten shared soldiers (the nine common ones and the city guard) and the ruler's own
## 11th soldier with its real numbers. royal: the roster ruler's soldier (its unitType); "" = the state's own
## soldier of this ruler. roster_id: the roster ruler (its name, portrait and rarity).
static func open(host: Control, civ: String, level: int, royal := "", roster_id := "") -> void:
	level = clampi(level, 0, 2)
	var vp := host.get_viewport().get_visible_rect().size
	var u := Tg.unit(vp)
	var wide := Tg.is_wide(vp)
	var bg := Tg.veil(host)
	bg.name = "RulerSheet"
	var main := Tg.sheet(bg, I18n.t("Hökmdar məlumatı"), u, 760.0 if wide else 390.0)
	var r: Dictionary = Data.roster.get(roster_id, {}) if roster_id != "" else {}
	if royal == "" and not r.is_empty():
		royal = String(r.get("unitType", ""))
	# the portrait beside the name, the state, the fame
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", roundi(14.0 * u))
	main.add_child(top)
	var tex: Texture2D = CollectionScreen.portrait(r) if not r.is_empty() else null
	if tex == null:
		for p in ["res://art/kings/%s_%d.webp" % [civ, level], "res://art/portraits/%s_%d.webp" % [civ, level], "res://art/portraits/%s_2.webp" % civ]:
			if ResourceLoader.exists(p):
				tex = load(p)
				break
	var ground := Tg.plate(Color("1f626a"), Vector2(3, 3) * u)
	ground.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var face: Control = Tg.pic(tex, Vector2(150, 150) * u) if tex != null else Tg.words("?", 70.0 * u, Tg.LIGHT_GOLD, false, Tg.TITLE, HORIZONTAL_ALIGNMENT_CENTER)
	face.name = "Portrait"
	face.custom_minimum_size = Vector2(150, 150) * u
	ground.add_child(face)
	if not r.is_empty():
		Tg.fame_plate(ground, CollectionScreen.rar_i(r), u)
	top.add_child(ground)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", roundi(4.0 * u))
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(hv)
	var names: Array = Data.rulers[civ].get(I18n.lang, Data.rulers[civ].az)
	var name := CollectionScreen.rname(r) if not r.is_empty() else String(names[level])
	var nl := Tg.words(name, 24.0 * u, Tg.TEXT, true, Tg.TITLE)
	nl.name = "Name"
	hv.add_child(nl)
	var cr := HBoxContainer.new()
	cr.add_theme_constant_override("separation", roundi(7.0 * u))
	var fp := "res://art/flags/%s.webp" % civ
	if ResourceLoader.exists(fp):
		var fl := Tg.pic(load(fp), Vector2(27, 18) * u)
		fl.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		cr.add_child(fl)
	var rt := I18n.ruler_title(civ, level)
	var cl := Tg.words(I18n.civ_name(civ) + (" · " + rt if rt != "" and r.is_empty() else ""), 16.0 * u, Tg.MUTED, true)
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cr.add_child(cl)
	hv.add_child(cr)
	if not r.is_empty():
		var k := CollectionScreen.rar_i(r)
		var fame := HBoxContainer.new()
		fame.add_theme_constant_override("separation", roundi(6.0 * u))
		fame.add_child(Tg.flames(k + 1, u, 19.0))
		fame.add_child(Tg.words(I18n.t(CollectionScreen.RARITY_NAMES[k]), 16.0 * u, Tg.LIGHT_GOLD, false, Tg.HEAVY))
		hv.add_child(fame)
	var levels: Array = I18n.civ_levels(civ)
	if level < levels.size():
		var ld: Dictionary = levels[level]
		var tl := Tg.words(String(ld.get("title", "")) + (": " + String(ld.get("text", "")) if String(ld.get("text", "")) != "" else ""), 16.0 * u, Tg.TEXT, true)
		tl.name = "Trait"
		main.add_child(tl)
	# the army: the ruler's own soldier, then the ten shared ones
	var st_s := _card_state(civ, level)
	var own := royal
	if own == "":
		var al: Array = Rules.army_of(civ)
		own = String(al[mini(level, al.size() - 1)]) if not al.is_empty() else ""
	if own != "":
		main.add_child(_special(civ, own, level, u, st_s))
	main.add_child(Tg.words(I18n.t("Ordu və qoşun birlikləri"), 20.0 * u, Tg.TEXT, true, Tg.TITLE))
	var g := GridContainer.new()
	g.name = "Army"
	g.columns = 5 if wide else 3
	g.add_theme_constant_override("h_separation", roundi(6.0 * u))
	g.add_theme_constant_override("v_separation", roundi(6.0 * u))
	for ut in ArmyView.COMMON + ["militia"]:
		g.add_child(_unit(civ, ut, level, u, st_s, SoldierArt.ruler_of_royal(royal)))
	main.add_child(g)


static func _numbers(st: Dictionary) -> Array:
	var out := [["tg_i_heart", int(st.hp)], ["tg_i_swords", int(st.attack)], ["tg_i_shield", int(st.defense)], ["tg_i_move", int(st.move)]]
	if int(st.get("range", 1)) > 1:
		out.append(["tg_i_range", int(st.range)])
	return out


static func _unit(civ: String, ut: String, level: int, u: float, st_s: Dictionary, rid := "") -> Control:
	var p := Tg.plate(Tg.TILE, Vector2(4, 6) * u)
	p.name = "Unit_" + ut
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st: Dictionary = Rules.unit_stats(st_s, {"type": ut, "owner": "_card"})
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", roundi(3.0 * u))
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var tex := art(civ, ut, level + 1, 0, rid)
	if tex != null:
		v.add_child(Tg.pic(tex, Vector2(80, 74) * u))
	else:
		var q := Tg.words("?", 38.0 * u, Tg.LIGHT_GOLD, false, Tg.TITLE, HORIZONTAL_ALIGNMENT_CENTER)
		q.custom_minimum_size = Vector2(80, 74) * u
		v.add_child(q)
	var nm := Tg.words(I18n.unit_name(ut, civ, rid), 15.0 * u, Tg.TEXT, true, Tg.HEAVY, HORIZONTAL_ALIGNMENT_CENTER)
	nm.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(nm)
	# two by two, so the four numbers stand the same on every card
	var list := _numbers(st)
	for k in [0, 2]:
		v.add_child(Tg.stats(list.slice(k, k + 2), u, 15.0))
	return p


static func _special(civ: String, ut: String, level: int, u: float, st_s: Dictionary) -> Control:
	var p := Tg.plate(Tg.TILE, Vector2(12, 10) * u)
	p.name = "Special"
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", roundi(12.0 * u))
	p.add_child(h)
	var tex := art(civ, ut, level + 1)
	h.add_child(Tg.pic(tex, Vector2(110, 110) * u) if tex != null else ArmyView.unit_picture(civ, ut, level, Color(Data.civs[civ].color), 110.0 * u))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", roundi(4.0 * u))
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(Tg.words(I18n.t("Xüsusi birlik"), 15.0 * u, Tg.LIGHT_GOLD, false, Tg.HEAVY))
	var nm := Tg.words(I18n.unit_name(ut, civ), 19.0 * u, Tg.TEXT, true, Tg.TITLE)
	nm.name = "SpecialName"
	v.add_child(nm)
	var nums := Tg.stats(_numbers(Rules.unit_stats(st_s, {"type": ut, "owner": "_card"})), u, 17.0)
	nums.alignment = FlowContainer.ALIGNMENT_BEGIN
	v.add_child(nums)
	var tt := ArmyView.trait_text(ut)
	if tt != "":
		v.add_child(Tg.words(tt, 15.0 * u, Tg.MUTED, true, Tg.BODY))
	return p


## A soldier on the state's page ("Özəlliklər"): the picture, the numbers, the price and why it differs from the
## usual one, the trait and what history says
static func detail_card(civ: String, ut: String, level: int, u: float, own: bool, rid := "") -> Control:
	var p := Tg.plate(Tg.TILE, Vector2(10, 8) * u)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", roundi(10.0 * u))
	p.add_child(h)
	var tex := art(civ, ut, level + 1, 0, rid)
	var face: Control = Tg.pic(tex, Vector2(78, 78) * u) if tex != null else ArmyView.unit_picture(civ, ut, level, Color(String(Data.civ(civ).get("color", "#e9b949"))), 78.0 * u, rid)
	face.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(face)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", roundi(3.0 * u))
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	v.add_child(Tg.words(I18n.unit_name(ut, civ, rid), 17.0 * u, Tg.LIGHT_GOLD if own else Tg.TEXT, true, Tg.HEAVY))
	var card_s := {"players": [{"id": "_card", "civId": civ, "techs": Data.starting_techs(civ, "", level), "ruler": level}]}
	var nums := Tg.stats(_numbers(Rules.unit_stats(card_s, {"type": ut, "owner": "_card"})), u, 15.0)
	nums.alignment = FlowContainer.ALIGNMENT_BEGIN
	nums.add_theme_constant_override("h_separation", roundi(8.0 * u))
	v.add_child(nums)
	if Data.units.cost.has(ut):
		var buyer := {"id": "_card", "civId": civ, "techs": []}
		var info: Dictionary = Rules.unit_cost_parts(buyer, ut)
		v.add_child(_price(I18n.t("Qiymət"), info.cost, u, Tg.TEXT))
		if not info.parts.is_empty():
			v.add_child(_price(I18n.t("Adi qiymət"), info.base, u, Tg.MUTED))
			var why := ArmyView.price_reasons(buyer, ut, info.parts)
			for i in why.size():
				var line := HBoxContainer.new()
				line.add_theme_constant_override("separation", roundi(6.0 * u))
				var c := Tg.cost(info.parts[i].delta, u, 14.0, true)
				c.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
				line.add_child(c)
				var t := Tg.words(String(why[i][0]).split(" · ", true, 1)[1], 14.0 * u, Tg.MUTED, true)
				t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				line.add_child(t)
				v.add_child(line)
	var tt := ArmyView.trait_text(ut)
	if tt != "":
		v.add_child(Tg.words(tt, 15.0 * u, Tg.TEXT, true, Tg.BODY))
	var note := ArmyView.side_note(civ, ut, rid)
	if note != "":
		v.add_child(Tg.words(note, 14.0 * u, Tg.MUTED, true, Tg.BODY))
	return p


static func _price(name: String, price: Dictionary, u: float, color: Color) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", roundi(6.0 * u))
	h.add_child(Tg.words(name + ":", 15.0 * u, color, false, Tg.BODY))
	h.add_child(Tg.cost(price, u, 15.0))
	return h
