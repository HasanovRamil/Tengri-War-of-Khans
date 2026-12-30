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


## Wide screens: one part of the bottom band, a dark panel with its name in a small gold tab on the
## top edge ("QOŞUN", "ŞƏHƏR"...). The panel is drawn below the tab, so nothing clips the tab.
static func module(caption: String) -> PanelContainer:
	var caption_shown := UiKit.small_k < 1.3 # wide screens only
	var p := PanelContainer.new()
	var e := StyleBoxEmpty.new()
	e.content_margin_left = 10
	e.content_margin_right = 10
	e.content_margin_top = 18 if caption_shown else 2
	e.content_margin_bottom = 6
	p.add_theme_stylebox_override("panel", e)
	p.set_meta("caption", caption)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.draw.connect(func(): _draw_module(p))
	return p


static func _draw_module(p: Control) -> void:
	# a plain part of the panel; on a wide screen it stands on its own ground with its caption over it
	if not UiKit.is_wide(p):
		return
	p.draw_rect(Rect2(Vector2.ZERO, p.size), UiKit.PANEL)
	var cap := String(p.get_meta("caption", ""))
	if cap == "":
		return
	var f := UiKit.font("Commissioner_700Bold")
	p.draw_string(f, Vector2(10, 14), cap, HORIZONTAL_ALIGNMENT_LEFT, p.size.x - 20.0, 13, UiKit.DIM)


## The caption of the unit's part of the band: the ruler, a commander, a ship, else a soldier
static func unit_caption(u: Dictionary) -> String:
	if u.type == "king":
		return I18n.upper(I18n.t("Hökmdar"))
	if u.type == "commander":
		return I18n.upper(I18n.t("Sərkərdə"))
	if Rules.is_naval(String(u.type)):
		return I18n.upper(I18n.t("Gəmi"))
	return I18n.upper(I18n.t("Əsgər"))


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
## `have`: the player's resources – a cost they cannot pay is shown in red
## the height of an order button; lower on wide screens, where the bottom band is one low strip
static var btn_h := 52


## Phones: a soldier (villager, ship) to train as a card, his picture over his name and price
static func _train_card(pic: Texture2D, icon_name: String, label_text: String, cost: Dictionary, cb: Callable, enabled := true, have := {}) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(140, 184)
	b.mouse_filter = Control.MOUSE_FILTER_PASS # a finger on a card drags the row
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(st, UiKit.box(UiKit.PANEL2 if st in ["hover", "pressed"] else UiKit.BG, 0))
	b.disabled = not enabled
	b.modulate.a = 1.0 if enabled else 0.55
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	var tex: Texture2D = pic if pic != null else MapArt.icon(icon_name)
	b.draw.connect(func():
		b.draw_rect(Rect2(0, 0, b.size.x, 108), UiKit.PANEL2)
		if tex != null:
			var side := 104.0 if pic != null else 74.0
			b.draw_texture_rect(tex, Rect2((b.size.x - side) / 2.0, (108.0 - side) / 2.0, side, side), false))
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_top = 108
	v.offset_left = 4
	v.offset_right = -4
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -9)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var l := UiKit.label(label_text, 25, UiKit.TEXT, true)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# a long name shrinks to the card
	var f := l.get_theme_font("font")
	var fs := 24
	while fs > 14 and f.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > 130.0:
		fs -= 1
	l.add_theme_font_size_override("font_size", fs)
	v.add_child(l)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 3)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(h)
	for k in RES:
		var n := int(cost.get(k, 0))
		if n > 0:
			h.add_child(_icon(k, 25))
			var cv := UiKit.label(str(n), 25, UiKit.DANGER if not have.is_empty() and n > int(have.get(k, 0)) else UiKit.TEXT, true)
			cv.autowrap_mode = TextServer.AUTOWRAP_OFF
			cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(cv)
	return b


## Phones: the cards in one row that slides left and right. That there are more is told three ways: the row
## cuts the last card in half, a gold arrow stands over the edge where more wait (a tap slides there), and a
## thin bar under the row shows the place. Returns the row; `key` keeps its place when the panel is rebuilt.
static var _strip_at := {}


static func _card_row(parent: Control, key: String) -> HBoxContainer:
	var box := VBoxContainer.new()
	box.name = "Cards"
	box.add_theme_constant_override("separation", 8)
	parent.add_child(box)
	var view := Control.new()
	view.custom_minimum_size.y = 184
	view.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(view)
	var sc := ScrollContainer.new()
	sc.name = "CardScroll"
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	sc.scroll_deadzone = 12
	view.add_child(sc)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_theme_constant_override("separation", 8)
	sc.add_child(row)
	var bar := sc.get_h_scroll_bar()
	var place := Control.new()
	place.custom_minimum_size.y = 6
	place.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place.draw.connect(func():
		if bar.max_value <= bar.page + 1.0:
			return
		place.draw_rect(Rect2(Vector2.ZERO, place.size), UiKit.BG)
		place.draw_rect(Rect2(place.size.x * bar.value / bar.max_value, 0, place.size.x * bar.page / bar.max_value, place.size.y), UiKit.Tg.RIM))
	box.add_child(place)
	var arrows := []
	for dir in [-1, 1]:
		var a := Button.new()
		a.name = "CardsLeft" if dir < 0 else "CardsRight"
		a.flat = true
		a.focus_mode = Control.FOCUS_NONE
		a.mouse_filter = Control.MOUSE_FILTER_PASS
		a.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for st in ["normal", "hover", "pressed", "focus"]:
			a.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		a.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE if dir < 0 else Control.PRESET_RIGHT_WIDE)
		if dir < 0:
			a.offset_right = 84
		else:
			a.offset_left = -84
		a.draw.connect(func():
			var dark := Color(UiKit.PANEL, 0.96)
			var clear := Color(UiKit.PANEL, 0.0)
			var l := dark if dir < 0 else clear
			var rr := clear if dir < 0 else dark
			a.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(a.size.x, 0), a.size, Vector2(0, a.size.y)]), PackedColorArray([l, rr, rr, l]))
			var m := Vector2(28 if dir < 0 else a.size.x - 28, a.size.y / 2.0)
			UiKit.Tg.poly(a, UiKit.Tg.diamond(m, 27), UiKit.Tg.GOLD_LOW)
			UiKit.Tg.poly(a, UiKit.Tg.diamond(m, 23), UiKit.Tg.GOLD_HI)
			a.draw_polyline(PackedVector2Array([m + Vector2(-4 * dir, -9), m + Vector2(5 * dir, 0), m + Vector2(-4 * dir, 9)]), UiKit.ON_GOLD, 5.0, true))
		a.pressed.connect(UiKit._click)
		a.pressed.connect(func():
			var tw := sc.create_tween()
			tw.tween_property(sc, "scroll_horizontal", sc.scroll_horizontal + int(dir * sc.size.x * 0.75), 0.3).set_trans(Tween.TRANS_SINE))
		view.add_child(a)
		arrows.append(a)
	var update := func(_x = 0.0):
		if not is_instance_valid(place) or not is_instance_valid(arrows[0]):
			return
		arrows[0].visible = bar.value > 6.0
		arrows[1].visible = bar.max_value - bar.page - bar.value > 6.0
		place.queue_redraw()
	bar.changed.connect(update)
	bar.value_changed.connect(func(x: float):
		update.call()
		if sc.has_meta("placed"):
			_strip_at = {key: int(x)}) # only the row being looked at
	update.call()
	sc.ready.connect(func():
		var tree := sc.get_tree()
		await tree.process_frame
		await tree.process_frame
		if is_instance_valid(sc):
			sc.scroll_horizontal = int(_strip_at.get(key, 0))
			sc.set_meta("placed", true))
	return row


## The button that trains `ut`: a card on a phone, a low button on a wide screen
static func _train_btn(g, me: Dictionary, ut: String, cost: Dictionary, cb: Callable, enabled := true, warn := false) -> Button:
	var rid := SoldierArt.ruler_of(me)
	var name := I18n.t("Kəndli") if ut == "villager" else I18n.unit_name(ut, me.civId, rid)
	if g._wide:
		return _action_btn("villager" if ut == "villager" else _unit_icon_name(ut), ("⚠ " if warn else "") + name, cost, cb, "second", enabled, me.resources)
	var pic: Texture2D = null if ut == "villager" else UnitView2D.soldier_art(String(me.civId), ut, int(me.get("ruler", 2)) + 1, rid)
	return _train_card(pic, "villager" if ut == "villager" else _unit_icon_name(ut), name, cost, cb, enabled, me.resources)


static func _action_btn(icon_name: String, label_text: String, cost: Dictionary, cb: Callable, kind := "second", enabled := true, have := {}) -> Button:
	var b := UiKit.button("", cb, kind, enabled)
	var bh := btn_h
	b.custom_minimum_size = Vector2(0, bh)
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 14 if bh < 60 else 24)
	m.add_theme_constant_override("margin_right", 14 if bh < 60 else 24)
	m.add_theme_constant_override("margin_top", 4 if bh < 52 else 6)
	m.add_theme_constant_override("margin_bottom", 8 if bh < 60 else 14)
	b.add_child(m)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(h)
	if icon_name != "":
		h.add_child(_icon(icon_name, 24 if btn_h < 60 else 36))
	var fg := UiKit.ON_GOLD if kind == "main" else UiKit.TEXT
	if not enabled:
		fg = fg.darkened(0.35)
	var lbl := UiKit.label(label_text, 17, fg, true)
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
				h.add_child(_icon(k, 18 if btn_h < 60 else 28))
				var short: bool = not have.is_empty() and v > int(have.get(k, 0))
				var cv := UiKit.label(str(v), 16, Color("ff8a80") if short else fg, true)
				cv.autowrap_mode = TextServer.AUTOWRAP_OFF
				cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
				h.add_child(cv)
		if not any_cost:
			var fr := UiKit.label(I18n.t("pulsuz"), 14, UiKit.TURQ, true)
			fr.autowrap_mode = TextServer.AUTOWRAP_OFF
			fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(fr)
	m.resized.connect(func(): b.custom_minimum_size = Vector2(m.get_combined_minimum_size().x + 4, bh))
	b.custom_minimum_size = Vector2(m.get_combined_minimum_size().x + 28, bh)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER # beside the taller cards
	return b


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
	var unit_here = u
	var city = Rules.city_at(s, c.x, c.y)
	var outer: Control = box
	btn_h = 44 if g._wide else 84
	if true:
		# each thing in its own captioned part: the unit standing here (its health and strength) and
		# the city, building or land under it; side by side on a wide screen, one over the other on
		# a phone
		var row: BoxContainer = HBoxContainer.new() if g._wide else VBoxContainer.new()
		row.add_theme_constant_override("separation", 8 if g._wide else 14)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		outer = row
		var under = t.get("building")
		var has_place: bool = city != null or (under != null and String(under.get("type", "")) != "") or t.get("owner") == g.ME
		if u != null:
			var um := module(unit_caption(u))
			um.custom_minimum_size.x = 390 if has_place and g._wide else 0
			um.size_flags_horizontal = Control.SIZE_FILL if has_place and g._wide else Control.SIZE_EXPAND_FILL
			row.add_child(um)
			var ucol := VBoxContainer.new()
			ucol.add_theme_constant_override("separation", 2)
			ucol.name = "UnitSide" if g._wide else "UnitCol"
			um.add_child(ucol)
			_unit(g, ucol, u)
			if not has_place:
				return row
		var cap := I18n.t("Torpaq")
		if city != null:
			cap = I18n.t("Şəhər") if city.get("owner") != null else I18n.t("Kənd")
		elif under != null and String(under.get("type", "")) != "":
			cap = I18n.t("Bina")
		var tm := module(I18n.upper(cap))
		tm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(tm)
		var tcol := VBoxContainer.new()
		tcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tcol.add_theme_constant_override("separation", 4 if g._wide else 6)
		tcol.name = "Side" if g._wide else "TileCol"
		tm.add_child(tcol)
		box = tcol
		u = null
	var head: String
	if city != null:
		head = I18n.city_name(String(city.name))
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
	if city != null and city.get("owner") != null:
		# "Edirnə – Səviyyə 2", as one name
		head = I18n.city_name(String(city.name)) + " – " + I18n.t("Səviyyə {n}", {"n": city.level})
	var head_lbl := UiKit.title(head, 38 if not g._wide else 23, UiKit.TEXT)
	# wide screen: the name and its short notes share one line, so the buttons fit the bottom band
	var sub: Container = box
	if g._wide and u == null:
		var hdr := HBoxContainer.new()
		hdr.name = "HeadRow"
		hdr.add_theme_constant_override("separation", 12)
		box.add_child(hdr)
		head_lbl.add_theme_font_size_override("font_size", 20)
		head_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hdr.add_child(head_lbl)
		sub = hdr
	else:
		box.add_child(head_lbl)
	if g.spied(c):
		sub.add_child(_note(I18n.t("Bunu casusların vasitəsilə görürsən."), 17, Color("c9a8e0"), sub != box))
	var owner = t.get("owner")
	if city != null and city.get("owner") == null and box.name == "Side":
		# wide: a short tag by the name; how to take the village gets its own row under it
		var tag := _note(I18n.t("Neytral kənd"), 18, UiKit.DIM, true)
		sub.add_child(tag)
		_capture_row(g, s, box, city, unit_here)
	elif city != null and city.get("owner") == null:
		sub.add_child(_note(I18n.t("Neytral kənd – əsgərin turu burada başlasın, sonra «Kəndi tut» düyməsini bas"), 18, UiKit.DIM, sub != box))
	elif owner != null and not (city != null and city.get("owner") == g.ME) and owner != g.ME:
		var op: Dictionary = Rules.player(s, owner)
		var rel := "" if owner == g.ME else "  ·  " + I18n.t({"war": "müharibə", "peace": "sülh", "alliance": "ittifaq"}[Diplomacy.relation(s, g.ME, owner)])
		sub.add_child(_note(I18n.t("Sahibi: {p}", {"p": I18n.player_name(op)}) + rel, 18, Color(op.color).lightened(0.3), sub != box))
	elif t.terrain != "water" and t.terrain != "ocean" and owner == null:
		# say where building is possible: "not yours" alone left the player guessing which tiles are
		sub.add_child(_note(I18n.t("Bu torpaq heç kimin deyil: burada tikmək olmur. Tikmək üçün ağ sərhədinin içindəki xananı seç."), 18, UiKit.DIM, sub != box))

	var sel = s.units.get(g.selected_id)
	if sel != null and sel.owner == g.ME and (unit_here == null or unit_here.id != sel.id):
		var flow := _flow(box)
		for target in Rules.raid_targets(s, sel, c.x, c.y):
			var label := _raid_label(target, t)
			flow.add_child(_action_btn("fire", label, {}, func(): g.order({"kind": "raid", "unitId": sel.id, "x": c.x, "y": c.y, "target": target}), "danger"))
		if Rules.is_naval(sel.type) and sel.get("cargo", []).size() and Rules.idist(sel.x, sel.y, c.x, c.y) == 1 and (Rules.is_land(t) or t.get("road", false)) and unit_here == null:
			for cu in sel.cargo:
				flow.add_child(_action_btn("down", I18n.t("Düş: {u}", {"u": I18n.unit_name(cu.type, me.civId, SoldierArt.ruler_of(me))}), {}, func(): g.order({"kind": "disembark", "shipId": sel.id, "unitId": cu.id, "x": c.x, "y": c.y}), "main"))

	var first_own := box.get_child_count()
	if city != null and city.get("owner") == g.ME:
		_city(g, box, city)
	elif owner == g.ME:
		_land(g, box, t)
	_leaderless(g, box, first_own)
	if box.name == "Side":
		# the side column has no room for a line of notes under its buttons: they join the name's
		# line, smaller and cut short if long (the whole text on hover)
		var head_row = box.get_node_or_null("HeadRow")
		for ch in box.get_children():
			if ch is Label:
				if head_row != null:
					box.remove_child(ch)
					head_row.add_child(ch)
					ch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					ch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				ch.add_theme_font_size_override("font_size", 14)
				ch.autowrap_mode = TextServer.AUTOWRAP_OFF
				ch.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				ch.clip_text = true
				ch.tooltip_text = ch.text
				ch.mouse_filter = Control.MOUSE_FILTER_PASS
	return outer


## Wide screens, a neutral village: one clear row on how to take it. With my soldier standing
## there: the "Kəndi tut" button, or how long is left; with none: what to do.
static func _capture_row(g, s: Dictionary, box: Control, city: Dictionary, unit_here) -> void:
	var row := HBoxContainer.new()
	row.name = "CaptureRow"
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var mine = unit_here if unit_here != null and unit_here.owner == g.ME and not Rules.is_naval(unit_here.type) else null
	if mine != null and mine.startX == mine.x and mine.startY == mine.y and not mine.fresh and not mine.attacked:
		row.add_child(_action_btn("castle", I18n.t("Kəndi tut"), {}, func(): g.order({"kind": "capture", "unitId": mine.id}), "main"))
		return
	var ic := _icon("castle", 26)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)
	var txt := I18n.t("Tutmaq üçün əsgər bir tur orada dayanmalıdır (gəldiyi tur tuta bilməz)") if mine != null else I18n.t("Əsgərin bir tur burada dayansa, kənd sənin olar")
	var l := UiKit.label(txt, 17, UiKit.GOLD if mine != null else UiKit.TEXT)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(l)


## a short note under (or, on a wide screen, beside) the tile's name
static func _note(text: String, size: int, color: Color, inline: bool) -> Label:
	var l := UiKit.label(text, size - 2 if inline else size, color)
	if inline:
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


## While the ruler is dead only the army obeys (move, attack): the city's and the land's buttons are
## greyed at once and one line says why, so no tap ends in a refusal
static func _leaderless(g, box: VBoxContainer, from: int) -> void:
	var left := int(Rules.player(g.plan, g.ME).get("rebellion", 0))
	if left <= 0 or box.get_child_count() <= from:
		return
	var found := false
	var stack: Array = []
	for i in range(from, box.get_child_count()):
		stack.append(box.get_child(i))
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Button:
			(n as Button).disabled = true
			found = true
		stack.append_array(n.get_children())
	if found:
		box.add_child(_note("☠ " + I18n.t("Hökmdarın ölüb: {n} tur sonra qayıdır. O vaxta qədər yalnız hərəkət və hücum.", {"n": left}), 15, Color("ff9a7a"), false))


static func _flow(parent: Control) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 10 if btn_h < 60 else 8)
	f.add_theme_constant_override("v_separation", 10)
	parent.add_child(f)
	return f


static func _last(box: VBoxContainer, f: HFlowContainer) -> void:
	box.move_child(f, box.get_child_count() - 1)


## Why this unit moves more or less this round (Rus qışı, Fit oxu, doctrines), "" when nothing applies
static func _move_note(s: Dictionary, u: Dictionary, st: Dictionary) -> String:
	if st.get("naval", false):
		return ""
	var notes: Array = []
	var here = Rules.tile_at(s, u.x, u.y)
	var land = here.get("owner") if here != null else null
	if land and land != u.owner and Diplomacy.hostile(s, u.owner, land):
		var civ: String = Rules.player(s, u.owner).civId
		var cav: bool = Rules.cavalry().has(u.type)
		if Rules.player(s, land).civId == "russia":
			notes.append(I18n.t("Rus qışı: hərəkət −1"))
		if cav and civ == "china":
			notes.append(I18n.t("Düşmən torpağında: hərəkət −1"))
		if cav and civ == "seljuk":
			notes.append(I18n.t("Düşmən torpağında: hərəkət +1"))
	if u.get("slowedRound") == s.round:
		notes.append(I18n.t("Fit oxu: hərəkət −1"))
	if notes.is_empty():
		return ""
	var left := int(st.move) - (1 if u.get("slowedRound") == s.round else 0) - Rules.doctrine_move(s, u, st)
	if left <= 0 and not u.get("moved", false) and not u.get("fresh", false):
		notes.append(I18n.t("bu tur yerindən tərpənə bilmir"))
	return " · ".join(notes)


static func _unit(g, box: VBoxContainer, u: Dictionary) -> void:
	var s: Dictionary = g.plan
	var p: Dictionary = Rules.player(s, u.owner)
	var st: Dictionary = Rules.unit_stats(s, u)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	# in its part of the wide band the unit is short: a smaller picture, the name alone on one line
	var narrow: bool = box.name == "UnitSide"
	if u.type == "king":
		row.add_child(_portrait(p, 64.0 if narrow else 132.0))
	else:
		row.add_child(_unit_face(p, u, 60.0 if narrow else 132.0))
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 3 if narrow else 5)
	row.add_child(col)
	var name := I18n.t(String(Data.civs[p.civId].get("title", ""))) if u.type == "king" else I18n.unit_name(u.type, p.civId, SoldierArt.ruler_of(p))
	if u.type == "king":
		name = I18n.ruler_name(p) if narrow else I18n.ruler_name(p) + " · " + name
	elif u.get("name"):
		name = "%s · %s" % [u.name, name]
	var title := RichTextLabel.new()
	title.bbcode_enabled = true
	title.fit_content = true
	title.scroll_active = false
	title.add_theme_font_override("normal_font", UiKit.font("Alegreya_800ExtraBold"))
	title.add_theme_font_size_override("normal_font_size", 20 if narrow else 36)
	title.add_theme_color_override("default_color", UiKit.TEXT)
	title.text = "%s [color=#%s](%s)[/color]" % [name, Color(p.color).lightened(0.25).to_html(false), I18n.player_name(p)]
	if narrow and u.owner == g.ME:
		# ready or not, small beside the name, so the band keeps to one line of numbers
		var ready_txt := I18n.t("yeni hazırlanıb") if u.fresh else (I18n.t("hərəkət edib") if u.moved else I18n.t("hazırdır"))
		var ready_col := UiKit.TURQ if not u.moved and not u.fresh else UiKit.DIM
		title.text = "%s  [font_size=13][color=#%s]%s[/color][/font_size]" % [name, ready_col.to_html(false), ready_txt]
		var note_n := _move_note(s, u, st)
		if note_n != "":
			title.text += "  [font_size=13][color=#ff9a7a]%s[/color][/font_size]" % note_n
	col.add_child(title)

	# health as a bar, green to red, so a wounded unit shows at a glance
	var hp_bar := UiKit.thin_bar(maxf(1.0, float(st.hp)))
	hp_bar.custom_minimum_size = Vector2(0, 7 if narrow else 10)
	hp_bar.value = float(u.hp)
	var frac := clampf(float(u.hp) / maxf(1.0, float(st.hp)), 0.0, 1.0)
	var hp_fill := UiKit.box(UiKit.DANGER.lerp(UiKit.OK, frac), 3)
	hp_fill.set_content_margin_all(0)
	hp_bar.add_theme_stylebox_override("fill", hp_fill)
	col.add_child(hp_bar)
	# wraps onto a second line in the narrow side column of wide screens
	var stats_h := HFlowContainer.new()
	stats_h.add_theme_constant_override("h_separation", 10 if narrow else 20)
	stats_h.add_theme_constant_override("v_separation", 2)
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
		sh.add_child(_icon(pair[0], 17 if narrow else 28))
		var sl := UiKit.label(pair[1], 16, UiKit.TEXT, true)
		sl.autowrap_mode = TextServer.AUTOWRAP_OFF
		sh.add_child(sl)
		stats_h.add_child(sh)
	# Effective values compared with the shared standard unit baseline.
	var base: Dictionary = Data.units.base.get(String(u.type), {})
	var compare := RichTextLabel.new()
	compare.bbcode_enabled = true
	compare.fit_content = true
	compare.scroll_active = false
	compare.add_theme_font_size_override("normal_font_size", 12 if narrow else 22)
	if narrow:
		compare.autowrap_mode = TextServer.AUTOWRAP_OFF
	var parts := PackedStringArray()
	for pair in [["HP", "hp"], ["ATK", "attack"], ["DEF", "defense"], ["HƏR", "move"], ["MƏS", "range"]]:
		var key: String = pair[1]
		var baseline := int(base.get(key, st.get(key, 0)))
		var actual := int(st.get(key, baseline))
		var delta := actual - baseline
		var delta_color := "#65d69a" if delta > 0 else ("#ff7777" if delta < 0 else "#aab2bd")
		var delta_text := "+" + str(delta) if delta > 0 else str(delta)
		# only what differs from the standard soldier: a row of "(0)" told nothing the icons above did not
		if delta != 0:
			parts.append("%s %d [color=%s](%s)[/color]" % [I18n.t(pair[0]), actual, delta_color, delta_text])
	compare.text = " · ".join(parts)
	col.add_child(compare)
	# the band keeps it short: the comparison with the standard soldier is in the tip
	compare.visible = not narrow and not parts.is_empty()
	if narrow:
		stats_h.tooltip_text = " · ".join(parts).replace("[color=#65d69a]", "").replace("[color=#ff7777]", "").replace("[color=#aab2bd]", "").replace("[/color]", "")
		stats_h.mouse_filter = Control.MOUSE_FILTER_PASS
	if u.owner == g.ME and not narrow:
		var st_lbl := UiKit.label("· " + (I18n.t("yeni hazırlanıb") if u.fresh else (I18n.t("hücum edib") if u.get("attacked", false) else (I18n.t("hərəkət edib") if u.moved else I18n.t("hazırdır")))), 15, UiKit.TURQ if not u.moved and not u.fresh else UiKit.DIM)
		st_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		stats_h.add_child(st_lbl)
		var note_w := _move_note(s, u, st)
		if note_w != "":
			var note_lbl := UiKit.label("· " + note_w, 15, Color("ff9a7a"))
			note_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
			stats_h.add_child(note_lbl)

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
	if city != null and city.get("owner") != g.ME and not Rules.is_naval(u.type) and Diplomacy.hostile(s, g.ME, city.get("owner")) and not (narrow and city.get("owner") == null):
		var stayed: bool = u.startX == u.x and u.startY == u.y and not u.fresh
		if stayed and not u.attacked:
			var take := I18n.t("Kəndi tut") if city.get("owner") == null else I18n.t("Şəhəri tut")
			flow.add_child(_action_btn("castle", take, {}, func(): g.order({"kind": "capture", "unitId": u.id}), "main"))
		else:
			box.add_child(UiKit.label(I18n.t("Tutmaq üçün əsgər bir tur orada dayanmalıdır (gəldiyi tur tuta bilməz)"), 17, UiKit.GOLD))
	for target in Rules.raid_targets(s, u, u.x, u.y):
		var label := _raid_label(target, here)
		flow.add_child(_action_btn("fire", label, {}, func(): g.order({"kind": "raid", "unitId": u.id, "x": u.x, "y": u.y, "target": target}), "danger"))
	if not Rules.is_naval(u.type) and not u.moved and not u.fresh:
		# One button per ship beside the soldier: with a single "Gəmiyə min" the soldier boarded
		# whichever adjacent ship came first in the unit list, not the one the player meant.
		var ships := []
		for sh in Rules.units_of(s, g.ME):
			if Rules.is_naval(sh.type) and Rules.cargo_room(sh) > 0 and Rules.idist(sh.x, sh.y, u.x, u.y) == 1:
				ships.append(sh)
		for sh in ships:
			var label := I18n.t("Gəmiyə min")
			if ships.size() > 1:
				label += " %s %s (%d/%d)" % [_dir_arrow(g.map.to_px(Vector2i(sh.x, sh.y)) - g.map.to_px(Vector2i(u.x, u.y))), I18n.unit_name(sh.type, p.civId, SoldierArt.ruler_of(p)), sh.get("cargo", []).size(), sh.get("cargo", []).size() + Rules.cargo_room(sh)]
			var ship_id: String = sh.id
			flow.add_child(_action_btn("ship", label, {}, func(): g.order({"kind": "embark", "unitId": u.id, "shipId": ship_id}), "main"))
	if Rules.is_naval(u.type):
		for cu in u.get("cargo", []):
			flow.add_child(_action_btn("down", I18n.t("{u} endir", {"u": I18n.unit_name(cu.type, p.civId, SoldierArt.ruler_of(p))}) + " (%d)" % int(cu.hp), {}, func(): g.start_unload(u.id, cu.id), "main"))
		var info: Dictionary = Rules.ship_upgrade_info(s, u)
		if not info.has("text"):
			flow.add_child(_action_btn("up", I18n.t("Gəmini böyüt"), info.cost, func(): g.order({"kind": "upgradeShip", "unitId": u.id}), "second", Rules.can_afford(Rules.player(s, g.ME).resources, info.cost)))
	if flow.get_child_count() == 0:
		flow.visible = false



## Which way a neighbouring tile lies on screen (the map is drawn as diamonds), so two ships
## beside one soldier can be told apart on their buttons
static func _dir_arrow(d: Vector2) -> String:
	if d == Vector2.ZERO:
		return "·"
	var arrows := ["→", "↘", "↓", "↙", "←", "↖", "↑", "↗"]
	return arrows[posmod(roundi(d.angle() / (PI / 4.0)), 8)]


static func _city(g, box: VBoxContainer, city: Dictionary) -> void:
	var s: Dictionary = g.plan
	var me: Dictionary = Rules.player(s, g.ME)
	var need: int = city.level + 1 + (1 if me.civId == "prussia" else 0)
	var b_lvl: int = Rules.city_barracks_level(s, city.id)
	# one line: what the city is, and how far it is from the next level (the counters are in the dock)
	var row = box.get_node_or_null("HeadRow")
	if row == null:
		row = HBoxContainer.new()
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
	bar.custom_minimum_size = Vector2(120 if g._wide else 90, 8)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if g._wide else Control.SIZE_EXPAND_FILL
	bar.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL2, 4))
	var fill := Panel.new()
	fill.add_theme_stylebox_override("panel", UiKit.box(UiKit.TURQ, 4))
	fill.anchor_bottom = 1.0
	fill.anchor_right = clampf(float(city.pop) / maxf(1.0, float(need)), 0.0, 1.0)
	bar.add_child(fill)
	row.add_child(bar)

	var flow := _flow(box)
	# phones: villagers and soldiers slide in one row, over the city's other buttons
	var units: Container = flow
	if not g._wide:
		units = _card_row(box, String(city.id))
		box.move_child(units.get_parent().get_parent().get_parent(), flow.get_index())
	# beside a soldier (wide screen) the city keeps only its own buildings: villagers and soldiers
	# are trained from the bottom bar, so the column stays short
	var side: bool = box.name == "Side"
	var vc: Dictionary = Data.units.villagerCost
	if true:
		var vb := _train_btn(g, me, "villager", vc, func(): g.train_villager(city.id), Rules.can_train_villager(s, g.ME) and Rules.can_afford(me.resources, vc))
		g.explain_when_disabled(vb, {"kind": "trainVillager", "cityId": city.id})
		units.add_child(vb)
	var free_tile: bool = Rules.unit_at(s, city.x, city.y) == null
	for ut in Rules.trainable_units(s, me, city):
		# the militia appears on the city tile: while someone stands there its button chooses that
		# soldier and says to walk him off (it used to vanish, and nothing said how to get it back)
		if String(ut) == "militia" and not free_tile:
			var gb := _train_btn(g, me, "militia", Rules.unit_cost(me, "militia"), func(): g.guard_blocked(city), true, true)
			gb.tooltip_text = I18n.t("Mühafizəçi şəhərin öz torpağında çıxır: əvvəlcə oradakı əsgəri çək")
			units.add_child(gb)
			continue
		# wide screens train the other soldiers from the band's QOŞUN part, at the left
		if side and String(ut) != "militia":
			continue
		var cost: Dictionary = Rules.unit_cost(me, ut)
		var naval := Rules.is_naval(ut)
		var has_spot: bool = free_tile if String(ut) == "militia" else (Rules.free_barracks(s, city, Rules.unit_barracks_level(String(ut), String(me.civId), me.get("ruler"))) != null)
		var ok: bool = Rules.can_afford(me.resources, cost) and (Rules.can_train_ship(s, g.ME) if naval else (Rules.can_train_soldier(s, g.ME) and has_spot))
		var train_btn: Control = _train_btn(g, me, String(ut), cost, func(): g.order({"kind": "train", "cityId": city.id, "unitType": ut}), ok)
		g.explain_when_disabled(train_btn, {"kind": "train", "cityId": city.id, "unitType": ut})
		# why the price differs from the usual one (the full list is on the soldier cards: Ordu)
		var reasons := ArmyView.price_reasons(me, String(ut), Rules.unit_cost_parts(me, String(ut)).parts)
		if not reasons.is_empty():
			train_btn.tooltip_text = "\n".join(PackedStringArray(reasons.map(func(r): return String(r[0]))))
		units.add_child(train_btn)
	var t: Dictionary = Rules.tile_at(s, city.x, city.y)
	for b in Rules.buildable_here(s, me, t):
		var cost: Dictionary = Rules.building_cost(me, b)
		var bb := _action_btn(_building_icon_name(String(b)), I18n.building_name(b), cost, func(): g.order({"kind": "build", "x": city.x, "y": city.y, "building": b}), "second", Rules.can_afford(me.resources, cost), me.resources)
		g.explain_when_disabled(bb, {"kind": "build", "x": city.x, "y": city.y, "building": b})
		flow.add_child(bb)
	flow.visible = flow.get_child_count() > 0
	# at most one short hint, the most useful one
	var hint := ""
	var hint_col := UiKit.GOLD
	var locked := _barracks_locked(s, me, city)
	if not free_tile and Rules.trainable_units(s, me, city).has("militia"):
		# phones show no tooltips: say it under the buttons
		hint = I18n.t("Şəhər xanası doludur – mühafizəçi üçün oranı boşalt")
	elif b_lvl == 0:
		hint = I18n.t("Ordu üçün şəhər torpağında Qışla tik")
	elif Rules.free_barracks(s, city, 1) == null:
		hint = I18n.t("Bütün qışlalar doludur – əsgəri qışladan çək və ya yeni qışla tik.")
	elif Rules.free_villagers(s, g.ME) > 0 and Rules.city_buildings(s, city).any(func(bt): return not bt.building.worked):
		hint = I18n.t("Boş binalar var: binaya toxunub kəndli göndər.")
		hint_col = UiKit.TURQ
	if hint != "" and not side:
		box.add_child(UiKit.label(hint, 14, hint_col))
	# soldiers the research opened that this city can't train yet: say what the barracks lacks
	# (they used to be missing from the list with no word why)
	if locked != "" and not side and b_lvl > 0:
		box.add_child(UiKit.label(locked, 14, UiKit.DIM))


## "Nizəçi: Qışla 2 lazımdır" for researched soldiers missing from the city's list ("" = none)
static func _barracks_locked(s: Dictionary, me: Dictionary, city: Dictionary) -> String:
	var can: Array = Rules.trainable_units(s, me, city)
	var b_lvl: int = Rules.city_barracks_level(s, city.id)
	var royal := Rules.royal_unit_of(me)
	var army: Array = Rules.army_of(String(me.civId))
	var want := []
	for id in me.techs:
		var tech = Data.all_techs.get(id)
		if tech != null:
			for ut in tech.get("unlocksUnits", []):
				if not want.has(ut):
					want.append(ut)
	if royal != "" and not want.has(royal):
		want.append(royal)
	var need_lvl := {}
	var busy := []
	for ut in want:
		if can.has(ut) or Rules.is_naval(ut) or (royal != "" and army.has(ut) and ut != royal):
			continue
		if String(me.civId) == "persia" and ut == "horseArcher":
			continue
		var lvl: int = Rules.unit_barracks_level(String(ut), String(me.civId), me.get("ruler"))
		if lvl > b_lvl:
			if not need_lvl.has(lvl):
				need_lvl[lvl] = []
			need_lvl[lvl].append(I18n.unit_name(ut, me.civId))
		else:
			busy.append(I18n.unit_name(ut, me.civId))
	var lines := PackedStringArray()
	for need in need_lvl:
		lines.append(I18n.t("{units}: Qışla {n} lazımdır", {"units": ", ".join(PackedStringArray(need_lvl[need])), "n": need}))
	if not busy.is_empty():
		lines.append(I18n.t("{units}: həmin səviyyəli qışla boş olmalıdır", {"units": ", ".join(PackedStringArray(busy))}))
	return "\n".join(lines)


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
					linked_cities[n.cityId] = I18n.city_name(String(c.name))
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
	box.add_child(UiKit.label(I18n.t("Mübadilə: {n} ver, 1 al", {"n": rate}), 16, UiKit.TEXT, true))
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


## The button on an enemy tile: kill the villager, burn / tear down the building, burn the bridge, tear up the road
static func _raid_label(target: String, t: Dictionary) -> String:
	if target == "villager":
		return I18n.t("Kəndlini vur")
	if target == "road":
		return I18n.t("Körpünü yandır") if Rules.is_bridge(t) else I18n.t("Yolu dağıt")
	return I18n.t("Yandır") if Rules.is_flammable(t.building.type) else I18n.t("Dağıt")


static func _land(g, box: VBoxContainer, t: Dictionary) -> void:
	var s: Dictionary = g.plan
	var me: Dictionary = Rules.player(s, g.ME)
	var flow := _flow(box)
	var b = t.get("building")
	if b != null:
		var lvl := int(b.get("level", 1))
		var max_hp: int = Rules.building_max_hp(b)
		var cur_hp: int = int(b.get("hp", max_hp)) if b.get("hp") != null else max_hp
		var line := "%s · %s · %s %d/%d" % [I18n.building_name(b.type), I18n.t("səviyyə {n}", {"n": lvl}), I18n.t("Can"), cur_hp, max_hp]
		# what it gives now and what the next level gives: on a wide screen beside the name
		var lv := _level_row(me, b, lvl)
		var head_row = box.get_node_or_null("HeadRow")
		if lv != null:
			if g._wide and head_row != null:
				head_row.add_child(lv)
			else:
				box.add_child(lv)
		if Rules.is_workplace(b.type):
			line += " · " + (I18n.t("kəndli işləyir") if b.worked else I18n.t("boşdur"))
			if b.growIn > 0:
				line += " · " + I18n.t("{n} tura yetişir", {"n": b.growIn})
			if not g._wide:
				var y: Dictionary = Rules.building_yield(me, b.type, lvl)
				box.add_child(UiKit.label(line + "  (+" + UiKit.cost_text(y) + ")", 17, UiKit.TURQ))
			if b.worked:
				flow.add_child(_action_btn("villager", I18n.t("Kəndlini qov"), {}, func(): g.order({"kind": "assign", "x": t.x, "y": t.y, "on": false}), "second"))
			else:
				flow.add_child(_action_btn("villager", I18n.t("Kəndli göndər"), {}, func(): g.order({"kind": "assign", "x": t.x, "y": t.y, "on": true}), "main", Rules.free_villagers(s, g.ME) > 0))
		elif not g._wide:
			box.add_child(UiKit.label(line, 17, UiKit.TURQ))
		if g._wide and head_row != null:
			head_row.tooltip_text = line
			head_row.mouse_filter = Control.MOUSE_FILTER_PASS
		if b.type == "market":
			_market_panel(g, box, me, t)
		if b.get("hp") != null:
			box.add_child(UiKit.label(I18n.t("Zədələnib: {a}/{b}", {"a": b.hp, "b": Rules.building_max_hp(b)}), 16, UiKit.DANGER))
		if Rules.is_workplace(b.type) or b.type == "port" or b.type == "barracks":
			var why = Rules.upgrade_blocker_info(me, t)
			if why == null:
				var cost: Dictionary = Rules.upgrade_cost(me, t)
				flow.add_child(_action_btn("up", I18n.t("Yüksəlt"), cost, func(): g.order({"kind": "upgrade", "x": t.x, "y": t.y}), "second", Rules.can_afford(me.resources, cost), me.resources))
			elif lvl < Rules.max_level():
				box.add_child(UiKit.label(_clear_upgrade_hint(b, lvl, why), 15, UiKit.GOLD))
		if b.type == "barracks" or b.type == "port":
			_train_here(g, box, flow, t)
		if t.get("owner") == g.ME:
			var dcost: Dictionary = Rules.demolish_cost(b)
			flow.add_child(_action_btn("trash", I18n.t("Dağıt"), dcost, func(): g.ask_demolish(t), "danger", Rules.can_afford(me.resources, dcost), me.resources))
	if t.get("road", false) and t.get("roadHp") != null:
		var hp_par := {"a": int(t.roadHp), "b": Rules.road_max_hp(t)}
		var road_line := I18n.t("Körpü zədələnib: {a}/{b}", hp_par) if Rules.is_bridge(t) else I18n.t("Yol zədələnib: {a}/{b}", hp_par)
		box.add_child(UiKit.label(road_line, 16, UiKit.DANGER))
	# one button mends everything damaged here: the building and the road / bridge
	var rc = Rules.tile_repair_cost(t)
	if rc != null:
		flow.add_child(_action_btn("hammer", I18n.t("Təmir et"), rc, func(): g.order({"kind": "repair", "x": t.x, "y": t.y}), "second", Rules.can_afford(me.resources, rc), me.resources))
	for kind in Rules.buildable_here(s, me, t):
		if kind == "road" and t.terrain == "water":
			var bcost: Dictionary = Rules.building_cost(me, kind)
			flow.add_child(_action_btn("anchor", I18n.t("Körpü"), bcost, func(): g.order({"kind": "build", "x": t.x, "y": t.y, "building": kind}), "second", Rules.can_afford(me.resources, bcost), me.resources))
			continue
		var cost: Dictionary = Rules.building_cost(me, kind)
		flow.add_child(_action_btn(_building_icon_name(String(kind)), I18n.building_name(kind), cost, func(): g.order({"kind": "build", "x": t.x, "y": t.y, "building": kind}), "second", Rules.can_afford(me.resources, cost), me.resources))
	# a forest of ours with nothing on it can be cut down to open field (it costs food)
	if Rules.can_clear_forest(me, t):
		var fcost := Rules.clear_forest_cost()
		flow.add_child(_action_btn(_building_icon_name("lumber"), I18n.t("Meşəni qır"), fcost, func(): g.ask_clear_forest(t), "danger", Rules.can_afford(me.resources, fcost), me.resources))


## The soldiers this barracks (or the ships this port) can bring out on its own tile
static func trainable_here(s: Dictionary, me: Dictionary, t: Dictionary) -> Array:
	var b = t.get("building")
	var city = s.cities.get(t.ownerCity) if t.get("ownerCity") else null
	if b == null or city == null or city.get("owner") != me.id or not (b.type == "barracks" or b.type == "port"):
		return []
	var out := []
	for ut in Rules.trainable_units(s, me, city):
		if String(ut) == "militia" or Rules.is_naval(ut) != (b.type == "port"):
			continue
		var at := [t.x, t.y]
		var spot = Rules.free_port(s, city, int(Data.units.shipPortLevel.get(ut, 1)), at) if b.type == "port" else Rules.free_barracks(s, city, Rules.unit_barracks_level(String(ut), String(me.civId), me.get("ruler")), at)
		if spot != null:
			out.append(String(ut))
	return out


## Buttons that train right here: the soldier comes out of the barracks (the ship out of the port) the
## player tapped, not out of whichever one of the city was built first
static func _train_here(g, box: VBoxContainer, flow: HFlowContainer, t: Dictionary) -> void:
	var s: Dictionary = g.plan
	var me: Dictionary = Rules.player(s, g.ME)
	var port: bool = t.building.type == "port"
	if Rules.unit_at(s, t.x, t.y) != null:
		box.add_child(UiKit.label(I18n.t("Liman doludur: oradakı gəmini çək, sonra burada yeni gəmi çıxar") if port else I18n.t("Qışla doludur: oradakı əsgəri çək, sonra burada yeni əsgər çıxar"), 15, UiKit.GOLD))
		return
	var can := trainable_here(s, me, t)
	if can.is_empty():
		return
	box.add_child(UiKit.label(I18n.t("Gəmi bu limanda çıxacaq") if port else I18n.t("Əsgər bu qışlada çıxacaq"), 15, UiKit.TURQ))
	if g._wide:
		return # the band's QOŞUN part holds the buttons
	# the cards slide in their own row over the building's other buttons
	var cards := _card_row(box, "%d,%d" % [t.x, t.y])
	box.move_child(cards.get_parent().get_parent().get_parent(), flow.get_index())
	for ut in can:
		var cost: Dictionary = Rules.unit_cost(me, ut)
		var ok: bool = Rules.can_afford(me.resources, cost) and (Rules.can_train_ship(s, g.ME) if port else Rules.can_train_soldier(s, g.ME))
		var o := {"kind": "train", "cityId": t.ownerCity, "unitType": ut, "x": int(t.x), "y": int(t.y)}
		var tb := _train_btn(g, me, ut, cost, func(): g.order(o), ok)
		tb.name = "Train_" + ut
		g.explain_when_disabled(tb, o)
		var reasons := ArmyView.price_reasons(me, ut, Rules.unit_cost_parts(me, ut).parts)
		if not reasons.is_empty():
			tb.tooltip_text = "\n".join(PackedStringArray(reasons.map(func(r): return String(r[0]))))
		cards.add_child(tb)


## One short line: what the building gives at its level now and what the next level gives
## ("İndi +2 🍖  →  2-ci səviyyə: +3 🍖"); for a barracks the soldiers it opens, for a port its ships
static func _level_row(me: Dictionary, b: Dictionary, lvl: int) -> Control:
	var bt := String(b.get("type", ""))
	if not (Rules.is_workplace(bt) or bt == "barracks" or bt == "port"):
		return null
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top: bool = lvl >= Rules.max_level()
	var add_text := func(text: String, col: Color, bold := true):
		var l := UiKit.label(text, 15, col, bold)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(l)
	var add_yield := func(y: Dictionary, col: Color):
		for k in RES:
			var v := int(y.get(k, 0))
			if v > 0:
				var l := UiKit.label("+%d" % v, 15, col, true)
				l.autowrap_mode = TextServer.AUTOWRAP_OFF
				l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				h.add_child(l)
				h.add_child(_icon(k, 17))
	var next_name := I18n.t("Səviyyə {n}", {"n": lvl + 1})
	if Rules.is_workplace(bt):
		add_text.call(I18n.t("İndi"), UiKit.DIM, false)
		add_yield.call(Rules.building_yield(me, bt, lvl), UiKit.TURQ)
		if not b.get("worked", false):
			add_text.call("(" + I18n.t("kəndli ilə") + ")", UiKit.DIM, false)
		if not top:
			add_text.call("→  " + next_name + ":", UiKit.DIM, false)
			add_yield.call(Rules.building_yield(me, bt, lvl + 1), UiKit.GOLD)
	elif bt == "barracks":
		add_text.call(I18n.t("İndi") + ":", UiKit.DIM, false)
		add_text.call(_barracks_text(lvl), UiKit.TURQ)
		if not top:
			add_text.call("→  " + next_name + ":", UiKit.DIM, false)
			add_text.call(_barracks_text(lvl + 1), UiKit.GOLD)
	else:
		add_text.call(I18n.t("İndi") + ":", UiKit.DIM, false)
		add_text.call(_port_text(me, lvl), UiKit.TURQ)
		if not top:
			add_text.call("→  " + next_name + ":", UiKit.DIM, false)
			add_text.call(_port_text(me, lvl + 1), UiKit.GOLD)
	if top:
		add_text.call("· " + I18n.t("Ən yüksək səviyyə"), UiKit.DIM, false)
	return h


static func _barracks_text(lvl: int) -> String:
	return I18n.t("Əsas ordu") if lvl <= 1 else (I18n.t("Elit ordu") if lvl == 2 else I18n.t("Ağır ordu, +1 əsgər yeri"))


## The biggest ship a port of this level builds
static func _port_text(me: Dictionary, lvl: int) -> String:
	var best := ""
	var best_lv := 0
	for ut in ["boat", "ship", "bigShip"]:
		var need := int(Data.units.shipPortLevel.get(ut, 1))
		if need <= lvl and need > best_lv:
			best_lv = need
			best = I18n.unit_name(ut, String(me.civId), SoldierArt.ruler_of(me))
	return best


static func _portrait(p: Dictionary, sz := 88.0) -> Control:
	var ridx: int = int(p.get("ruler", 2))
	var rpath := "res://art/portraits/%s_%d.webp" % [p.civId, ridx]
	var pic: Texture2D = load(rpath) if ResourceLoader.exists(rpath) else MapArt.portrait(p.civId)
	var c := Control.new()
	c.custom_minimum_size = Vector2(sz, sz)
	c.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var col := Color(p.color)
	var rr := sz / 2.0
	c.draw.connect(func():
		var mid := Vector2(rr, rr)
		c.draw_circle(mid, rr, col)
		c.draw_circle(mid, rr - 3.5, UiKit.Tg.TURQ_LOW)
		if pic != null:
			MapArt.disc(c, pic, mid, rr - 3.5, Rect2(0.04, 0.0, 0.92, 0.92)))
	return c


## A soldier's or ship's picture in a frame of its owner's colour, next to its name (as the king has
## his portrait); nations without painted soldiers get the icon of the unit's kind
static func _unit_face(p: Dictionary, u: Dictionary, sz := 76.0) -> Control:
	var pic: Texture2D = UnitView2D.soldier_art(String(p.civId), String(u.type), int(p.get("ruler", 2)) + 1, SoldierArt.ruler_of(p))
	var icon: Texture2D = null if pic != null else MapArt.icon(_unit_icon_name(String(u.type)))
	var c := Control.new()
	c.custom_minimum_size = Vector2(sz, sz)
	c.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := Color(p.color)
	c.draw.connect(func():
		var r := Rect2(Vector2.ZERO, c.size)
		var sb := UiKit.box(UiKit.PANEL2, 14, col)
		sb.set_border_width_all(3)
		c.draw_style_box(sb, r)
		if pic != null:
			c.draw_texture_rect(pic, r.grow(-5), false)
		elif icon != null:
			c.draw_texture_rect(icon, r.grow(-sz * 0.24), false))
	return c


static func _clear_upgrade_hint(b: Dictionary, lvl: int, why: Dictionary) -> String:
	var next_lv := lvl + 1
	var btype := str(b.get("type", ""))
	var tech_id := ""
	if btype == "port":
		var arr: Array = Data.buildings.get("portLevelTech", [])
		if lvl - 1 >= 0 and lvl - 1 < arr.size():
			tech_id = str(arr[lvl - 1])
	elif btype == "barracks":
		var extra_b := " · " + (I18n.t("Nizəçi, oxçu və atlılar açılır, qışlanın canı artır") if next_lv == 2 else I18n.t("Mancanaq və ağır əsgərlər açılır, şəhər +1 əsgər yeri alır, qışlanın canı ən yüksək olur"))
		return I18n.t(why.text, why.get("params", {})) + extra_b
	else:
		var lt: Dictionary = Data.buildings.get("levelTech", {})
		var arr3: Array = lt.get(btype, [])
		if lvl - 1 >= 0 and lvl - 1 < arr3.size():
			tech_id = str(arr3[lvl - 1])
	if tech_id != "" and Data.all_techs.has(tech_id):
		var td: Dictionary = Data.all_techs[tech_id]
		# the research and its branch by the names the research tree shows, in the player's language
		var tname := I18n.tech_name(tech_id)
		var bname := I18n.branch_name(str(td.get("branch", "")))
		var extra := ""
		if btype == "barracks":
			extra = " · " + (I18n.t("Nizəçi, oxçu və atlılar açılır, qışlanın canı artır") if next_lv == 2 else I18n.t("Mancanaq və ağır əsgərlər açılır, şəhər +1 əsgər yeri alır, qışlanın canı ən yüksək olur"))
		return I18n.t("Səviyyə {n} üçün «{t}» araşdırması lazımdır ({b} budağı){e}", {"n": next_lv, "t": tname, "b": bname, "e": extra})
	return I18n.t(why.text, why.get("params", {}))
