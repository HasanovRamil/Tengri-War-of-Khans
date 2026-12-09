class_name TilePanel
extends RefCounted
## The bottom sheet for a tapped tile: what is there (land, unit, town, building) and every order
## that can be given on it. g = the game screen (scripts/game.gd): g.plan, g.ME, g.order(o).

const RES := ["food", "wood", "stone", "gold"]


static func _icon(name: String, sz := 20.0) -> TextureRect:
	var r := TextureRect.new()
	r.texture = MapArt.icon(name)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(sz, sz)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func _unit_icon_name(ut: String) -> String:
	if ut in ["boat", "ship", "bigShip"] or (Data.units.base.has(ut) and Rules.is_naval(ut)):
		return "ship"
	# the rulers' own soldiers: by the picture they borrow (shared/units.json "looks")
	var look = Data.units.get("looks", {}).get(ut)
	if look != null:
		ut = String(look)
	if ut in ["archer", "longbowman", "chukonu", "sakaArcher", "janissary", "teppo"]:
		return "bow"
	if ut in ["rider", "horseArcher", "keshik", "cossack", "conquistador", "kipchak", "elephant", "qizilbash", "bargir"]:
		return "horse"
	if ut in ["catapult", "grenadier", "zamburak"]:
		return "fire"
	if ut in ["militia", "spearman", "phalanx", "spartan", "guard", "legionary", "immortal"]:
		return "shield"
	if ut == "commander":
		return "medal"
	if ut == "king":
		return "crown"
	return "swords"


static func _building_icon_name(bt: String) -> String:
	match bt:
		"walls": return "wall"
		"barracks": return "swords"
		"farm", "gatherer": return "wheat"
		"lumber", "hunter": return "tree"
		"quarry", "goldmine": return "pickaxe"
		"port", "fishery": return "anchor"
		"market": return "trade"
		"road": return "move"
	return "hammer"


## Crisp button with full-color PNG action icon + text + full-color PNG resource cost chips
static func _action_btn(icon_name: String, label_text: String, cost: Dictionary, cb: Callable, kind := "second", enabled := true) -> Button:
	var b := UiKit.button("", cb, kind, enabled)
	b.custom_minimum_size = Vector2(0, 48)
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", 10)
	m.add_theme_constant_override("margin_right", 10)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_bottom", 6)
	b.add_child(m)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(h)
	if icon_name != "":
		h.add_child(_icon(icon_name, 22))
	var fg := UiKit.ON_GOLD if kind == "main" else UiKit.TEXT
	if not enabled:
		fg = fg.darkened(0.35)
	var lbl := UiKit.label(label_text, 16, fg, true)
	lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(lbl)
	if not cost.is_empty():
		var sep := UiKit.label("·", 15, UiKit.DIM if kind != "main" else fg)
		sep.autowrap_mode = TextServer.AUTOWRAP_OFF
		sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(sep)
		var any_cost := false
		for k in RES:
			var v := int(cost.get(k, 0))
			if v > 0:
				any_cost = true
				h.add_child(_icon(k, 17))
				var cv := UiKit.label(str(v), 15, fg, true)
				cv.autowrap_mode = TextServer.AUTOWRAP_OFF
				cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
				h.add_child(cv)
		if not any_cost:
			var fr := UiKit.label(I18n.t("pulsuz"), 14, UiKit.TURQ, true)
			fr.autowrap_mode = TextServer.AUTOWRAP_OFF
			fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(fr)
	m.resized.connect(func(): b.custom_minimum_size = Vector2(m.get_combined_minimum_size().x + 4, 48))
	b.custom_minimum_size = Vector2(m.get_combined_minimum_size().x + 28, 48)
	return b


## The order of the "build in the city's land" cards
const LAND_ORDER := ["farm", "gatherer", "hunter", "lumber", "quarry", "goldmine", "fishery", "port", "market", "barracks"]
## which spot the "build in the land" card jumps to next (a second tap goes to the next one)
static var _spot_turn := {}

const SHORT := Color("ff8a80")


## How many columns the cards get: two on a phone, three in a wide window
static func _cols(g) -> int:
	var vp: Vector2 = g.get_viewport().get_visible_rect().size
	return 3 if vp.x > vp.y else 2


## A titled block of cards
static func _section(g, box: VBoxContainer, text: String) -> GridContainer:
	var l := UiKit.title(text, 19, UiKit.GOLD)
	l.name = "Section"
	box.add_child(l)
	var grid := GridContainer.new()
	grid.columns = _cols(g)
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	return grid


## "Resurs çatmır" and friends: why a card cannot be used, or ""
static func _short_of(have: Dictionary, cost: Dictionary) -> bool:
	for k in RES:
		if int(cost.get(k, 0)) > int(have.get(k, 0)):
			return true
	return false


## One order as a card: icon, name, the cost (what you lack in red) and, when it cannot be used, why.
## `note` is a turquoise line for usable cards ("3 uyğun yer").
static func _card_btn(icon_name: String, title_text: String, cost: Dictionary, have: Dictionary, cb: Callable, enabled := true, reason := "", note := "") -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# room for three lines (name, cost, why / note): the content is anchored, so it cannot grow the card
	b.custom_minimum_size = Vector2(0, 98 if (reason != "" and not enabled) or (note != "" and enabled) else 70)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var on := UiKit.box(UiKit.PANEL2, 14, UiKit.LINE)
	var off := UiKit.box(Color(UiKit.PANEL, 0.7), 14, Color(1, 1, 1, 0.06))
	b.add_theme_stylebox_override("normal", on if enabled else off)
	b.add_theme_stylebox_override("hover", UiKit.box(UiKit.PANEL2.lightened(0.07), 14, UiKit.GOLD) if enabled else off)
	b.add_theme_stylebox_override("pressed", UiKit.box(UiKit.PANEL2.darkened(0.15), 14, UiKit.GOLD))
	b.add_theme_stylebox_override("disabled", off)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.disabled = not enabled
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in ["left", "right"]:
		m.add_theme_constant_override("margin_" + k, 10)
	for k in ["top", "bottom"]:
		m.add_theme_constant_override("margin_" + k, 6)
	b.add_child(m)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(h)
	var ic := _icon(icon_name, 34)
	ic.modulate = Color.WHITE if enabled else Color(1, 1, 1, 0.45)
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var nl := UiKit.label(title_text, 17, UiKit.TEXT if enabled else UiKit.DIM, true)
	nl.autowrap_mode = TextServer.AUTOWRAP_OFF
	nl.clip_text = true
	nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(nl)
	var cr := HBoxContainer.new()
	cr.add_theme_constant_override("separation", 4)
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(cr)
	var any := false
	for k in RES:
		var need := int(cost.get(k, 0))
		if need > 0:
			any = true
			var ri := _icon(k, 16)
			cr.add_child(ri)
			var lack := need > int(have.get(k, 0))
			var cl := UiKit.label(str(need), 15, SHORT if lack else (UiKit.TEXT if enabled else UiKit.DIM), true)
			cl.autowrap_mode = TextServer.AUTOWRAP_OFF
			cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cr.add_child(cl)
	if not any:
		var fr := UiKit.label(I18n.t("pulsuz"), 14, UiKit.TURQ, true)
		fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cr.add_child(fr)
	var extra := reason if not enabled else note
	if extra != "":
		var el := UiKit.label(extra, 13, SHORT if not enabled else UiKit.TURQ)
		el.autowrap_mode = TextServer.AUTOWRAP_OFF
		el.clip_text = true
		el.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		el.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(el)
		b.tooltip_text = extra
	return b


## Select a tile and bring it to the middle of the screen
static func _go_to(g, c: Vector2i) -> void:
	if g.rig != null:
		g.rig.focus_on(g.map.to_px(c))
	g.select_tile(c)


static func build(g, c: Vector2i) -> Control:
	var s: Dictionary = g.plan
	var me: Dictionary = Rules.player(s, g.ME)
	var t: Dictionary = Rules.tile_at(s, c.x, c.y)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	var known: bool = g.explored(c)
	if not known:
		box.add_child(UiKit.title(I18n.terrain("fog"), 24))
		box.add_child(UiKit.label(I18n.t("Bu torpağı hələ heç kim görməyib."), 18, UiKit.DIM))
		return box

	var u = Rules.unit_at(s, c.x, c.y) if g.sees(c) else null
	if u != null:
		_unit(g, box, u)
	var city = Rules.city_at(s, c.x, c.y)
	var head: String
	if city != null:
		head = String(city.name)
		if city.get("owner") != null:
			head += "  ·  " + I18n.t("səviyyə {n}", {"n": city.level})
	else:
		var b_head = t.get("building")
		if b_head != null and String(b_head.get("type", "")) != "":
			head = I18n.building_name(b_head.type)
		else:
			head = I18n.terrain(t.terrain)
		var res = t.get("resource")
		if res != null:
			head += "  ·  " + I18n.t({"fruit": "meyvə", "animal": "heyvan", "fish": "balıq", "gold": "qızıl", "pearl": "mirvari"}.get(res, res))
	box.add_child(UiKit.title(head, 26 if u == null else 20, UiKit.GOLD if u == null else UiKit.TEXT))
	if g.spied(c):
		box.add_child(UiKit.label(I18n.t("Bunu casusların vasitəsilə görürsən."), 17, Color("c9a8e0")))
	var owner = t.get("owner")
	if city != null and city.get("owner") == null:
		box.add_child(UiKit.label(I18n.t("Neytral kənd – bir tur orada dayanıb tut"), 18, UiKit.DIM))
	elif owner != null and not (city != null and city.get("owner") == g.ME):
		var op: Dictionary = Rules.player(s, owner)
		var rel := "" if owner == g.ME else "  ·  " + I18n.t({"war": "müharibə", "peace": "sülh", "alliance": "ittifaq"}[Diplomacy.relation(s, g.ME, owner)])
		box.add_child(UiKit.label(I18n.t("Sahibi: {p}", {"p": I18n.player_name(op)}) + rel, 18, Color(op.color).lightened(0.3)))
	elif t.terrain != "water" and t.terrain != "ocean" and owner == null:
		box.add_child(UiKit.label(I18n.t("Bu torpaq sənin deyil."), 18, UiKit.DIM))

	var sel = s.units.get(g.selected_id)
	if sel != null and sel.owner == g.ME and (u == null or u.id != sel.id):
		var flow := _flow(box)
		for target in Rules.raid_targets(s, sel, c.x, c.y):
			var label := I18n.t("Kəndlini vur") if target == "villager" else (I18n.t("Yandır") if Rules.is_flammable(t.building.type) else I18n.t("Dağıt"))
			flow.add_child(_action_btn("fire", label, {}, func(): g.order({"kind": "raid", "unitId": sel.id, "x": c.x, "y": c.y, "target": target}), "danger"))
		if Rules.is_naval(sel.type) and sel.get("cargo", []).size() and Rules.idist(sel.x, sel.y, c.x, c.y) == 1 and (Rules.is_land(t) or t.get("road", false)) and u == null:
			for cu in sel.cargo:
				flow.add_child(_action_btn("down", I18n.t("Düş: {u}", {"u": I18n.unit_name(cu.type, me.civId)}), {}, func(): g.order({"kind": "disembark", "shipId": sel.id, "unitId": cu.id, "x": c.x, "y": c.y}), "main"))

	if city != null and city.get("owner") == g.ME:
		_city(g, box, city)
	elif owner == g.ME:
		_land(g, box, t)
	return box


static func _flow(parent: Control) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 8)
	parent.add_child(f)
	return f


static func _last(box: VBoxContainer, f: HFlowContainer) -> void:
	box.move_child(f, box.get_child_count() - 1)


static func _unit(g, box: VBoxContainer, u: Dictionary) -> void:
	var s: Dictionary = g.plan
	var p: Dictionary = Rules.player(s, u.owner)
	var st: Dictionary = Rules.unit_stats(s, u)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	if u.type == "king":
		row.add_child(_portrait(p))
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 5)
	row.add_child(col)
	var name := I18n.t(String(Data.civs[p.civId].get("title", ""))) if u.type == "king" else I18n.unit_name(u.type, p.civId)
	if u.type == "king":
		name = I18n.ruler_name(p) + " · " + name
	elif u.get("name"):
		name = "%s · %s" % [u.name, name]
	var title := RichTextLabel.new()
	title.bbcode_enabled = true
	title.fit_content = true
	title.scroll_active = false
	title.add_theme_font_override("normal_font", UiKit.font("Alegreya_800ExtraBold"))
	title.add_theme_font_size_override("normal_font_size", 23)
	title.add_theme_color_override("default_color", UiKit.GOLD)
	title.text = "%s [color=#%s](%s)[/color]" % [name, Color(p.color).lightened(0.25).to_html(false), I18n.player_name(p)]
	col.add_child(title)

	var stats_h := HBoxContainer.new()
	stats_h.add_theme_constant_override("separation", 10)
	col.add_child(stats_h)
	for pair in [
		["heart", "%d/%d" % [u.hp, st.hp]],
		["swords", str(st.attack)],
		["shield", str(st.defense)],
		["move", str(st.move)],
		["bow", str(st.range)],
	]:
		var sh := HBoxContainer.new()
		sh.add_theme_constant_override("separation", 3)
		sh.add_child(_icon(pair[0], 17))
		var sl := UiKit.label(pair[1], 16, UiKit.TEXT, true)
		sl.autowrap_mode = TextServer.AUTOWRAP_OFF
		sh.add_child(sl)
		stats_h.add_child(sh)
	if u.owner == g.ME:
		var st_lbl := UiKit.label("· " + (I18n.t("yeni hazırlanıb") if u.fresh else (I18n.t("hərəkət edib") if u.moved else I18n.t("hazırdır"))), 15, UiKit.TURQ if not u.moved and not u.fresh else UiKit.DIM)
		st_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		stats_h.add_child(st_lbl)

	box = col
	if u.owner != g.ME:
		var sel = s.units.get(g.selected_id)
		if sel != null and sel.owner == g.ME and Diplomacy.hostile(s, g.ME, u.owner):
			var pc: Dictionary = Rules.preview_combat(s, sel, u)
			box.add_child(UiKit.label(I18n.t("Hücum etsən: {d} zərər vurarsan, {r} zərər alarsan", {"d": pc.damage, "r": pc.retaliation}), 18, UiKit.GOLD))
		return

	var flow := _flow(box)
	var here: Dictionary = Rules.tile_at(s, u.x, u.y)
	var city = Rules.city_at(s, u.x, u.y)
	if city != null and city.get("owner") != g.ME and not Rules.is_naval(u.type) and Diplomacy.hostile(s, g.ME, city.get("owner")):
		var stayed: bool = u.startX == u.x and u.startY == u.y and not u.fresh
		if stayed and not u.attacked:
			flow.add_child(_action_btn("castle", I18n.t("Tut"), {}, func(): g.order({"kind": "capture", "unitId": u.id}), "main"))
		else:
			box.add_child(UiKit.label(I18n.t("Kəndi tutmaq üçün bir tur orada qalmaq lazımdır"), 17, UiKit.GOLD))
	for target in Rules.raid_targets(s, u, u.x, u.y):
		var label := I18n.t("Kəndlini vur") if target == "villager" else (I18n.t("Yandır") if Rules.is_flammable(here.building.type) else I18n.t("Dağıt"))
		flow.add_child(_action_btn("fire", label, {}, func(): g.order({"kind": "raid", "unitId": u.id, "x": u.x, "y": u.y, "target": target}), "danger"))
	if not Rules.is_naval(u.type) and not u.moved and not u.fresh:
		for sh in Rules.units_of(s, g.ME):
			if Rules.is_naval(sh.type) and Rules.cargo_room(sh) > 0 and Rules.idist(sh.x, sh.y, u.x, u.y) == 1:
				flow.add_child(_action_btn("ship", I18n.t("Gəmiyə min"), {}, func(): g.order({"kind": "embark", "unitId": u.id, "shipId": sh.id}), "main"))
				break
	if Rules.is_naval(u.type):
		for cu in u.get("cargo", []):
			flow.add_child(_action_btn("down", I18n.t("{u} endir", {"u": I18n.unit_name(cu.type, p.civId)}) + " (%d)" % int(cu.hp), {}, func(): g.start_unload(u.id, cu.id), "main"))
		var info: Dictionary = Rules.ship_upgrade_info(s, u)
		if not info.has("text"):
			flow.add_child(_action_btn("up", I18n.t("Gəmini böyüt"), info.cost, func(): g.order({"kind": "upgradeShip", "unitId": u.id}), "second", Rules.can_afford(Rules.player(s, g.ME).resources, info.cost)))
	if flow.get_child_count() == 0:
		flow.visible = false



static func _city(g, box: VBoxContainer, city: Dictionary) -> void:
	var s: Dictionary = g.plan
	var me: Dictionary = Rules.player(s, g.ME)
	var need: int = city.level + 1 + (1 if me.civId == "prussia" else 0)
	var b_lvl: int = Rules.city_barracks_level(s, city.id)
	# one line: what the city is, and how far it is from the next level (the counters are in the dock)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var tags := PackedStringArray()
	if city.isCapital:
		tags.append(I18n.t("Paytaxt"))
	if city.walls:
		tags.append(I18n.t("divar"))
	if b_lvl > 0:
		tags.append(I18n.t("Qışla {n}", {"n": b_lvl}))
	if tags.size():
		var tl := UiKit.label(" · ".join(tags), 15, UiKit.DIM, true)
		tl.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(tl)
	var gl := UiKit.label(I18n.t("İnkişaf {a}/{b}", {"a": city.pop, "b": need}), 15, UiKit.TURQ, true)
	gl.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(gl)
	var bar := Panel.new()
	bar.custom_minimum_size = Vector2(90, 8)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL2, 4))
	var fill := Panel.new()
	fill.add_theme_stylebox_override("panel", UiKit.box(UiKit.TURQ, 4))
	fill.anchor_bottom = 1.0
	fill.anchor_right = clampf(float(city.pop) / maxf(1.0, float(need)), 0.0, 1.0)
	bar.add_child(fill)
	row.add_child(bar)

	var have: Dictionary = me.resources
	var lack := I18n.t("Resurs çatmır")

	# ---- train: villagers, soldiers, ships ----
	var train := _section(g, box, I18n.t("Hazırla"))
	var vc: Dictionary = Data.units.villagerCost
	var v_room: bool = Rules.can_train_villager(s, g.ME)
	var v_ok: bool = v_room and Rules.can_afford(have, vc)
	train.add_child(_card_btn("villager", I18n.t("Kəndli"), vc, have, func(): g.train_villager(city.id), v_ok, I18n.t("Kəndli yeri dolub – şəhəri böyüt") if not v_room else lack))
	var free_tile: bool = Rules.unit_at(s, city.x, city.y) == null
	for ut in Rules.trainable_units(s, me, city):
		var cost: Dictionary = Rules.unit_cost(me, ut)
		var naval := Rules.is_naval(ut)
		var why := ""
		if String(ut) == "militia" and not free_tile:
			why = I18n.t("Şəhər xanası doludur")
		elif naval and not Rules.can_train_ship(s, g.ME):
			why = I18n.t("Gəmi yeri yoxdur – liman tik")
		elif not naval and not Rules.can_train_soldier(s, g.ME):
			why = I18n.t("Ordu limiti dolub")
		elif not naval and String(ut) != "militia" and Rules.free_barracks(s, city, Rules.unit_barracks_level(String(ut), String(me.civId))) == null:
			why = I18n.t("Boş qışla yoxdur") if b_lvl > 0 else I18n.t("Əvvəlcə Qışla tik")
		elif not Rules.can_afford(have, cost):
			why = lack
		train.add_child(_card_btn(_unit_icon_name(String(ut)), I18n.unit_name(ut, me.civId), cost, have, func(): g.order({"kind": "train", "cityId": city.id, "unitType": ut}), why == "", why))

	# ---- build on the city tile (walls) ----
	var t: Dictionary = Rules.tile_at(s, city.x, city.y)
	var here: Array = Rules.buildable_here(s, me, t)
	# ---- build in the city's land: every kind with a free spot; a tap goes to the spot ----
	var spots := {}
	for tt in s.tiles:
		if tt.get("ownerCity") == city.id and tt.get("owner") == g.ME and not tt.get("cityId"):
			for k in Rules.buildable_here(s, me, tt):
				if String(k) == "road":
					continue
				if not spots.has(k):
					spots[k] = []
				spots[k].append(Vector2i(tt.x, tt.y))
	if here.size() or spots.size():
		var grid := _section(g, box, I18n.t("Tik"))
		for bk in here:
			var cost: Dictionary = Rules.building_cost(me, bk)
			var ok: bool = Rules.can_afford(have, cost)
			grid.add_child(_card_btn(_building_icon_name(String(bk)), I18n.building_name(bk), cost, have, func(): g.order({"kind": "build", "x": city.x, "y": city.y, "building": bk}), ok, lack, I18n.t("şəhərin özündə")))
		for k in LAND_ORDER:
			if not spots.has(k):
				continue
			var at: Array = spots[k]
			var cost: Dictionary = Rules.building_cost(me, k)
			var key := "%s:%s" % [city.id, k]
			grid.add_child(_card_btn(_building_icon_name(k), I18n.building_name(k), cost, have, func():
				var i: int = int(_spot_turn.get(key, 0)) % at.size()
				_spot_turn[key] = i + 1
				_go_to(g, at[i]), true, "", I18n.t("{n} yer · toxun, yerini seç", {"n": at.size()})))

	# at most one short hint, the most useful one
	var hint := ""
	var hint_col := UiKit.GOLD
	if b_lvl > 0 and Rules.free_barracks(s, city, 1) == null:
		hint = I18n.t("Bütün qışlalar doludur – əsgəri qışladan çək və ya yeni qışla tik.")
	elif Rules.free_villagers(s, g.ME) > 0 and Rules.city_buildings(s, city).any(func(bt): return not bt.building.worked):
		hint = I18n.t("Boş binalar var: binaya toxunub kəndli göndər.")
		hint_col = UiKit.TURQ
	if hint != "":
		box.add_child(UiKit.label(hint, 14, hint_col))


## Count cities and other markets connected to this market tile via roads/cities/markets
static func _market_links(s: Dictionary, start_tile: Dictionary) -> Dictionary:
	var start := Vector2i(int(start_tile.x), int(start_tile.y))
	var seen := {start: true}
	var q: Array[Vector2i] = [start]
	var qi := 0
	var linked_cities := {}
	var linked_markets := 0
	while qi < q.size():
		var cur := q[qi]
		qi += 1
		for n in Rules.neighbors(s, cur.x, cur.y):
			var pos := Vector2i(int(n.x), int(n.y))
			if seen.has(pos):
				continue
			var nb = n.get("building")
			var is_mkt: bool = nb != null and nb.type == "market"
			var is_city: bool = n.get("cityId") != null
			var is_road: bool = n.get("road", false)
			if not (is_road or is_city or is_mkt):
				continue
			seen[pos] = true
			q.append(pos)
			if is_city:
				var c = s.cities.get(n.cityId)
				if c != null and c.get("owner") != null:
					linked_cities[n.cityId] = String(c.name)
			if is_mkt and pos != start:
				linked_markets += 1
	return {"cities": linked_cities.size(), "city_names": linked_cities.values(), "markets": linked_markets}


## Full any-to-any resource exchange inside the Market building panel
static func _market_panel(g, box: VBoxContainer, me: Dictionary, t: Dictionary) -> void:
	var s: Dictionary = g.plan
	var links := _market_links(s, t)
	var info := I18n.t("Bağlı şəhərlər: {c}  ·  Bağlı bazarlar: {m}", {"c": links.cities, "m": links.markets})
	box.add_child(UiKit.label(info, 16, UiKit.GOLD, true))
	if links.cities > 0 and links.city_names.size() <= 4:
		box.add_child(UiKit.label(I18n.t("Şəhərlər: {list}", {"list": ", ".join(links.city_names)}), 14, UiKit.DIM))

	var rate := Rules.exchange_rate(me)
	box.add_child(UiKit.label(I18n.t("Takas ({n} ver → 1 al)", {"n": rate}), 16, UiKit.TEXT, true))
	# Row 1: what to give (one is picked); row 2: what to take for it
	var give_k: String = String(g.get_meta("market_give", ""))
	if not RES.has(give_k):
		give_k = RES[0]
		for k in RES:
			if int(me.resources.get(k, 0)) >= rate:
				give_k = k
				break
	box.add_child(UiKit.label(I18n.t("Ver:"), 14, UiKit.DIM))
	var give_row := _flow(box)
	for k in RES:
		var gk: String = k
		var have_enough: bool = int(me.resources.get(k, 0)) >= rate
		give_row.add_child(_action_btn(gk, "%d" % rate, {}, func():
			g.set_meta("market_give", gk)
			g._refresh_sheet(), "main" if gk == give_k else "second", have_enough or gk == give_k))
	var can_give: bool = int(me.resources.get(give_k, 0)) >= rate
	box.add_child(UiKit.label(I18n.t("Al:"), 14, UiKit.DIM))
	var get_row := _flow(box)
	for get_k in RES:
		if get_k == give_k:
			continue
		var gk2: String = give_k
		var tk: String = get_k
		get_row.add_child(_action_btn(tk, "+1", {}, func(): g.order({"kind": "exchange", "give": gk2, "get": tk}), "second", can_give))


static func _land(g, box: VBoxContainer, t: Dictionary) -> void:
	var s: Dictionary = g.plan
	var me: Dictionary = Rules.player(s, g.ME)
	var flow := _flow(box)
	var b = t.get("building")
	if b != null:
		var lvl := int(b.get("level", 1))
		var max_hp: int = Rules.building_max_hp(b)
		var cur_hp: int = int(b.get("hp", max_hp)) if b.get("hp") != null else max_hp
		var line := "%s · %s · Can %d/%d" % [I18n.building_name(b.type), I18n.t("səviyyə {n}", {"n": lvl}), cur_hp, max_hp]
		if Rules.is_workplace(b.type):
			line += " · " + (I18n.t("kəndli işləyir") if b.worked else I18n.t("boşdur"))
			if b.growIn > 0:
				line += " · " + I18n.t("{n} tura yetişir", {"n": b.growIn})
			var y: Dictionary = Rules.building_yield(me, b.type, lvl)
			box.add_child(UiKit.label(line + "  (+" + UiKit.cost_text(y) + ")", 17, UiKit.TURQ))
			if b.worked:
				flow.add_child(_action_btn("villager", I18n.t("Kəndlini çağır"), {}, func(): g.order({"kind": "assign", "x": t.x, "y": t.y, "on": false}), "second"))
			else:
				var idle: bool = Rules.free_villagers(s, g.ME) > 0
				flow.add_child(_action_btn("villager", I18n.t("Kəndli göndər"), {}, func(): g.order({"kind": "assign", "x": t.x, "y": t.y, "on": true}), "main", idle))
				if not idle:
					box.add_child(UiKit.label(I18n.t("Boş kəndli yoxdur – şəhərə toxunub Kəndli hazırla."), 14, UiKit.GOLD))
		elif b.type == "barracks":
			var desc := I18n.t("Əsas ordu açıqdır") if lvl == 1 else (I18n.t("Elit və xüsusi ordu açıqdır") if lvl == 2 else I18n.t("Mühasirə və ağır ordu açıqdır (+1 əsgər yeri)"))
			box.add_child(UiKit.label(line + " · " + desc, 17, UiKit.TURQ))
		else:
			box.add_child(UiKit.label(line, 17, UiKit.TURQ))
		if b.type == "market":
			_market_panel(g, box, me, t)
		if b.get("hp") != null:
			var rc: Dictionary = Rules.repair_cost(b)
			box.add_child(UiKit.label(I18n.t("Zədələnib: {a}/{b}", {"a": b.hp, "b": Rules.building_max_hp(b)}), 16, UiKit.DANGER))
			flow.add_child(_action_btn("hammer", I18n.t("Təmir et"), rc, func(): g.order({"kind": "repair", "x": t.x, "y": t.y}), "second", Rules.can_afford(me.resources, rc)))
		if Rules.is_workplace(b.type) or b.type == "port" or b.type == "barracks":
			var why = Rules.upgrade_blocker_info(me, t)
			if why == null:
				var cost: Dictionary = Rules.upgrade_cost(me, t)
				flow.add_child(_action_btn("up", I18n.t("Yüksəlt"), cost, func(): g.order({"kind": "upgrade", "x": t.x, "y": t.y}), "second", Rules.can_afford(me.resources, cost)))
			elif lvl < Rules.max_level():
				box.add_child(UiKit.label(_clear_upgrade_hint(b, lvl, why), 15, UiKit.GOLD))
		if t.get("owner") == g.ME:
			flow.add_child(_action_btn("trash", I18n.t("Dağıt"), {}, func(): g.ask_demolish(t), "danger"))
	if flow.get_child_count() == 0:
		flow.visible = false
	var kinds: Array = Rules.buildable_here(s, me, t)
	if kinds.size():
		var grid := _section(g, box, I18n.t("Burada tik"))
		for kind in kinds:
			var cost: Dictionary = Rules.building_cost(me, kind)
			var bridge: bool = kind == "road" and t.terrain == "water"
			var y: Dictionary = Rules.building_yield(me, kind, 1) if Rules.is_workplace(kind) else {}
			var note := ("+" + UiKit.cost_text(y) + " " + I18n.t("hər tur")) if not y.is_empty() else ""
			grid.add_child(_card_btn("anchor" if bridge else _building_icon_name(String(kind)), I18n.t("Körpü") if bridge else I18n.building_name(kind), cost, me.resources, func(): g.order({"kind": "build", "x": t.x, "y": t.y, "building": kind}), Rules.can_afford(me.resources, cost), I18n.t("Resurs çatmır"), note))


static func _portrait(p: Dictionary) -> Control:
	var ridx: int = int(p.get("ruler", 2))
	var rpath := "res://art/portraits/%s_%d.webp" % [p.civId, ridx]
	var pic: Texture2D = load(rpath) if ResourceLoader.exists(rpath) else MapArt.portrait(p.civId)
	var c := Control.new()
	c.custom_minimum_size = Vector2(88, 88)
	c.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var col := Color(p.color)
	c.draw.connect(func():
		var mid := Vector2(44.0, 44.0)
		c.draw_circle(mid, 44.0, col)
		c.draw_circle(mid, 40.5, Color("fdf6e3"))
		if pic != null:
			MapArt.disc(c, pic, mid, 40.5, Rect2(0.04, 0.0, 0.92, 0.92)))
	return c


static func _branch_label(branch: String) -> String:
	match branch.to_lower():
		"war", "military", "army", "combat": return I18n.t("Hərbi qol")
		"economy", "econ", "farm", "food", "trade": return I18n.t("İqtisadiyyat qolu")
		"sea", "naval", "water": return I18n.t("Dənizçilik qolu")
		"craft", "industry", "build", "stone": return I18n.t("Sənətkarlıq qolu")
		"science", "knowledge", "civic", "state": return I18n.t("Dövlət və Elm qolu")
		_: return I18n.t("Araşdırma ağacı")


static func _clear_upgrade_hint(b: Dictionary, lvl: int, why: Dictionary) -> String:
	var next_lv := lvl + 1
	var btype := str(b.get("type", ""))
	var tech_id := ""
	if btype == "port":
		var arr: Array = Data.buildings.get("portLevelTech", [])
		if lvl - 1 >= 0 and lvl - 1 < arr.size():
			tech_id = str(arr[lvl - 1])
	elif btype == "barracks":
		var extra_b := " · " + (I18n.t("Elit ordu və yüksək bina canı açılır") if next_lv == 2 else I18n.t("Ağır/mühasirə ordusu, +1 əsgər limiti və maksimum can açılır"))
		return I18n.t(why.text, why.get("params", {})) + extra_b
	else:
		var lt: Dictionary = Data.buildings.get("levelTech", {})
		var arr3: Array = lt.get(btype, [])
		if lvl - 1 >= 0 and lvl - 1 < arr3.size():
			tech_id = str(arr3[lvl - 1])
	if tech_id != "" and Data.all_techs.has(tech_id):
		var td: Dictionary = Data.all_techs[tech_id]
		var tname := str(td.get("name", tech_id))
		var bname := _branch_label(str(td.get("branch", "")))
		var extra := ""
		if btype == "barracks":
			extra = " · " + (I18n.t("Elit ordu və yüksək bina canı açılır") if next_lv == 2 else I18n.t("Ağır/mühasirə ordusu, +1 əsgər limiti və maksimum can açılır"))
		return I18n.t("Sv {n} üçün Araşdırma → «{t}» ({b}) açılmalıdır{e}", {"n": next_lv, "t": tname, "b": bname, "e": extra})
	return I18n.t(why.text, why.get("params", {}))
