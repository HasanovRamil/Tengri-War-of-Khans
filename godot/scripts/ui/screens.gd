class_name Screens
extends RefCounted
## Full-screen overlays over the map: the research tree and diplomacy.


## A full-screen sheet with a title, a close button and a scrolling body; returns [sheet, body]
static func sheet(g, title: String) -> Array:
	var w := window(g, title)
	var v: VBoxContainer = w[1]
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	sc.add_child(body)
	return [w[0], body]


## The low-poly window of the game's screens (mock-ups 19-20): the map dimmed behind, the carved
## frame, the title on a plank across its top edge and a square close button at its top right.
## Returns [root, column, head]: the column takes the content, `head` (an HBox right of the title)
## takes extra controls such as the gold count.
static func window(g, title: String) -> Array:
	var bg := PanelContainer.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := StyleBoxFlat.new()
	dim.bg_color = Color(0.05, 0.035, 0.02, 0.72)
	bg.add_theme_stylebox_override("panel", dim)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	var vs: Vector2 = g.get_viewport().get_visible_rect().size if g != null and g.is_inside_tree() else Vector2(1280, 800)
	var wide := vs.x > vs.y
	var outer := MarginContainer.new()
	var mx := 16 if not wide else int(clampf(vs.x * 0.03, 16, 60))
	outer.add_theme_constant_override("margin_left", mx)
	outer.add_theme_constant_override("margin_right", mx)
	outer.add_theme_constant_override("margin_top", 12)
	outer.add_theme_constant_override("margin_bottom", 12)
	bg.add_child(outer)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", Yurt.small_box("yt_panel", int(Yurt.PANEL_CORNER), 0.62 if wide else 0.55, Vector4(22, 16, 22, 20)))
	outer.add_child(frame)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	frame.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	var extra := HBoxContainer.new()
	extra.add_theme_constant_override("separation", 8)
	extra.custom_minimum_size.x = 56
	head.add_child(extra)
	var plank := _plank_title(title, 26 if wide else 22)
	plank.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(plank)
	var right := HBoxContainer.new()
	right.custom_minimum_size.x = 56
	right.alignment = BoxContainer.ALIGNMENT_END
	head.add_child(right)
	right.add_child(close_btn(func(): g.close_screen()))
	# the two sides weigh the same, so the title stays in the middle
	var even := func():
		var w := maxf(extra.get_combined_minimum_size().x, 56.0)
		extra.custom_minimum_size.x = w
		right.custom_minimum_size.x = w
	extra.resized.connect(even)
	return [bg, v, extra]


## The title on the plank of the menus (three pictures), shrunk to its words
static func _plank_title(text: String, size: int) -> Control:
	var c := CenterContainer.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Yurt.outlined(I18n.upper(text), size, Yurt.LABEL_GOLD, 560.0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var host := MarginContainer.new()
	host.add_theme_constant_override("margin_left", size * 2)
	host.add_theme_constant_override("margin_right", size * 2)
	host.add_theme_constant_override("margin_top", 6)
	host.add_theme_constant_override("margin_bottom", 8)
	host.custom_minimum_size.y = size * 2.3
	host.draw.connect(func(): Yurt.draw_plate(host, "lp_plank", Rect2(Vector2.ZERO, host.size)))
	host.add_child(l)
	c.add_child(host)
	return c


## The square carved close button (✕) of the screens
static func close_btn(cb: Callable, side := 52.0) -> Button:
	var b := Button.new()
	b.name = "Close"
	b.set_meta("back", true)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(side, side)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.tooltip_text = I18n.t("Bağla")
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := Yurt.small_box("lp_wood", 18, side / 42.0, Vector4.ZERO)
		sb.modulate_color = {"normal": Color.WHITE, "hover": Color(1.15, 1.12, 1.06), "pressed": Color(0.82, 0.8, 0.78), "focus": Color.WHITE}[st]
		b.add_theme_stylebox_override(st, sb)
	b.text = "✕"
	b.add_theme_font_override("font", UiKit.font("Commissioner_700Bold"))
	b.add_theme_font_size_override("font_size", roundi(side * 0.5))
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(st, Yurt.CREAM)
	b.add_theme_color_override("font_outline_color", Yurt.OUTLINE)
	b.add_theme_constant_override("outline_size", 4)
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	return b


## The yurt's inside, dark and soft, behind a full-screen sheet (it ignores the pointer)
static func _yurt_backdrop(bg: Control) -> void:
	var t := TextureRect.new()
	t.texture = UiKit.art("hm_bg_blur")
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.modulate = Color(0.32, 0.29, 0.26)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_child(t)


## Takes the scroll area out of a sheet (its content scrolls by itself); returns the sheet's column
static func unscroll(body: Control) -> Control:
	var sc: ScrollContainer = body.get_parent()
	var column: Control = sc.get_parent()
	column.remove_child(sc)
	sc.queue_free()
	return column


## The research tree (as in the app): the ruler in the centre, a ring per tier; tap a research,
## the panel below says what it gives and learns it.
static func research(g) -> Control:
	var s: Dictionary = g.plan
	var me := Rules.player(s, g.ME)
	var cities := Rules.cities_of(s, g.ME).size()
	var w := window(g, I18n.t("Araşdırma ağacı"))
	var bg: Control = w[0]
	var col: VBoxContainer = w[1]
	var gold := UiKit.label("🪙 %d" % me.resources.gold, 22, UiKit.GOLD, true)
	gold.name = "Gold"
	gold.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	gold.autowrap_mode = TextServer.AUTOWRAP_OFF
	w[2].add_child(gold)
	# wide screens: the tree on the left, what is picked in a column on its right (mock-up 19)
	var wide_screen: bool = g.get_viewport().get_visible_rect().size.x > g.get_viewport().get_visible_rect().size.y
	var v: BoxContainer = HBoxContainer.new() if wide_screen else VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(v)

	var mode = s.get("diplomacyMode", "")
	# priced as the round prices it (turn.gd: the tech's own entry): a state's own research (★) keeps its own
	# tier there, while the tree copy takes the tier of the slot it fills, so the tree used to show a wrong price
	var tech_cost := func(t: Dictionary) -> int: return Data.tech_cost(Data.all_techs.get(t.id, t), cities, me.civId, me.techs, mode)
	var holder := Control.new()
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.clip_contents = true
	v.add_child(holder)
	var tree := TechTree.new()
	tree.set_anchors_preset(Control.PRESET_FULL_RECT)
	tree.setup(Data.tree_for(me.civId, mode), me.techs, Rules.available_techs(me, mode), me.civId, tech_cost, "%s:%s" % [g.ME, str(s.get("seed", ""))], Rules.ruler_level(me))
	holder.add_child(tree)
	# zoom buttons over the tree
	var cam := VBoxContainer.new()
	cam.add_theme_constant_override("separation", 8)
	cam.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	cam.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	holder.add_child(cam)
	for b in [["+", func(): tree.zoom_by(1.25)], ["−", func(): tree.zoom_by(0.8)], ["◎", func(): tree.center(clampf(tree._zoom, tree._min_zoom(), 1.0))]]:
		var btn := UiKit.button(b[0], b[1])
		btn.custom_minimum_size = Vector2(56, 56)
		cam.add_child(btn)

	var info := PanelContainer.new()
	info.add_theme_stylebox_override("panel", Yurt.section_box(20))
	info.custom_minimum_size.y = 150
	if wide_screen:
		info.custom_minimum_size = Vector2(360, 0)
	v.add_child(info)
	var fill := func(id: String) -> void:
		UiKit.clear(info)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 6)
		info.add_child(box)
		if id == "":
			var hint := "Ağac hökmdardan altı tərəfə budaqlanır: bir araşdırma açılanda onun budaqları açılır. Siçanla sürüşdür, təkərlə böyüt-kiçilt, üstünə bas, öyrən." if Layout.is_pc() else "Ağac hökmdardan altı tərəfə budaqlanır: bir araşdırma açılanda onun budaqları açılır. Sürüşdür, iki barmaqla böyüt-kiçilt, toxun, öyrən."
			box.add_child(UiKit.label(I18n.t(hint), 20, UiKit.DIM))
			box.add_child(UiKit.label(I18n.t("Qiymət şəhər sayı və araşdırmalarla artır"), 18, UiKit.DIM))
			return
		var tech: Dictionary = {}
		for t in Data.tree_for(me.civId, mode):
			if t.id == id:
				tech = t
		var title := UiKit.title(("★ " if tech.get("unique", false) else "") + I18n.tech_name(id), 28)
		box.add_child(title)
		box.add_child(UiKit.label(I18n.branch_name(tech.branch), 18, UiKit.TURQ))
		box.add_child(UiKit.label(I18n.tech_text(id), 20, UiKit.TEXT))
		# the price side of a research on a line of its own, so it is not missed inside the text
		for cost_line in tech_drawbacks(me.civId, id):
			box.add_child(UiKit.label("⚠ " + I18n.t("Bədəli") + ": " + cost_line, 18, Color("ff8a80")))
		var ex = tech.get("excludes")
		var done: bool = me.techs.has(id)
		if ex != null and not done and not me.techs.has(ex):
			box.add_child(UiKit.label("⚖ " + I18n.t('Seçim: bunu öyrənsən "{tech}" oyunun sonuna qədər bağlanır', {"tech": "@tech:" + ex}), 18, UiKit.GOLD))
		if ex != null and me.techs.has(ex) and not done:
			box.add_child(UiKit.label("🔒 " + I18n.t('Bu yol bağlanıb — seçimin: "{tech}"', {"tech": "@tech:" + ex}), 18, UiKit.DANGER))
		elif done:
			box.add_child(UiKit.label("✅ " + I18n.t("Öyrənilib"), 20, UiKit.OK))
		elif Rules.available_techs(me, mode).has(id):
			var c: int = tech_cost.call(tech)
			# while the ruler is dead nothing is learnt: the refusal would show behind this screen
			var left := int(me.get("rebellion", 0))
			var learn := UiKit.button("%s · 🪙%d" % [I18n.t("Öyrən"), c], func(): g.order({"kind": "research", "techId": id}), "main", me.resources.gold >= c and left <= 0)
			learn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			learn.custom_minimum_size.x = 240
			box.add_child(learn)
			if left > 0:
				box.add_child(UiKit.label("☠ " + I18n.t("Hökmdarın ölüb: {n} tur sonra qayıdır. O vaxta qədər yalnız hərəkət və hücum.", {"n": left}), 18, Color("ff9a7a")))
			elif me.resources.gold < c:
				box.add_child(UiKit.label("%s: 🪙%d / %d" % [I18n.t("Qızıl çatmır"), int(me.resources.gold), c], 18, UiKit.DIM))
		else:
			var miss = tech.get("requires")
			var r2 = tech.get("requires2")
			if r2 != null and not Data.has_tech(me.techs, me.civId, r2) and (miss == null or Data.has_tech(me.techs, me.civId, miss)):
				miss = r2
			box.add_child(UiKit.label("🔒 " + I18n.t('Əvvəl "{tech}" öyrənilməlidir', {"tech": "@tech:" + str(miss)}), 18, UiKit.DIM))
	tree.picked_changed.connect(fill)
	fill.call("")
	return bg


## What a research makes dearer (the engine's own rules: Rules.unit_cost_parts, Rules.upgrade_cost)
static func tech_drawbacks(civ: String, id: String) -> Array:
	var out := []
	var own_armor = Data.civs[civ].get("uniqueTechs", {}).get("armor")
	if id == "armor" or (id == own_armor and not Data.all_techs.get(id, {}).get("noArmor", false)):
		out.append(I18n.t("piyada və atlı hazırlamaq 1 daş baha olur"))
	if id == "granary":
		out.append(I18n.t("tarlanı yüksəltmək 1 taxta baha olur"))
	return out


static func diplomacy(g) -> Control:
	var s: Dictionary = g.plan
	var me := Rules.player(s, g.ME)
	var wide: bool = g._wide
	var parts := sheet(g, I18n.t("Diplomatiya"))
	# The tabs take the sheet's own scroll area: inside a ScrollContainer they only got their
	# minimum height, so the first tab (a ScrollContainer itself) was 0 px tall and looked empty.
	var sheet_box := unscroll(parts[1])
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_box.add_child(tabs)
	var action_body := _dip_tab(tabs, I18n.t("Mənim əlaqələrim"))
	# İttifaqsız mode: no offers of any kind, war only
	var no_ally: bool = s.get("diplomacyMode") == "noAlliance"
	var can_talk := Data.has_tech(me.techs, me.civId, "embassy") and not no_ally
	var can_ally := Data.has_tech(me.techs, me.civId, "covenant")
	var met: Array = me.get("met", [])
	action_body.add_child(_dip_me_row(s, me, met))
	if no_ally:
		action_body.add_child(_dip_note(I18n.t("İttifaqsız mod: təklif göndərmək olmur, yalnız müharibə."), UiKit.GOLD))
	elif not can_talk:
		action_body.add_child(_dip_note(I18n.t('Təklif göndərmək üçün "Elçilik" araşdırması lazımdır'), UiKit.GOLD))
	# offers waiting for my answer, then the ones I sent
	var d = s.get("diplomacy")
	var incoming := []
	var outgoing := []
	if d != null:
		for o in d.offers:
			if o.to == g.ME:
				incoming.append(o)
			elif o.from == g.ME:
				outgoing.append(o)
	if not incoming.is_empty():
		action_body.add_child(_dip_head("📨", I18n.t("Gələn təkliflər"), UiKit.GOLD))
		var grid := _dip_grid(wide)
		action_body.add_child(grid)
		for o in incoming:
			grid.add_child(_dip_incoming(g, s, o))
	if not outgoing.is_empty():
		action_body.add_child(_dip_head("📤", I18n.t("Göndərdiklərim"), UiKit.DIM))
		var grid := _dip_grid(wide)
		action_body.add_child(grid)
		for o in outgoing:
			grid.add_child(_dip_outgoing(g, s, o))
	# Gifts are not offers: they go out with the round. Show the ones I queued this round
	# (still in my orders), and the ones the last round really delivered, sent and received
	# (lastEvents holds only gifts that went through; a failed one never appears here).
	var gift_lines := _gift_history(g, s)
	if not gift_lines.is_empty():
		action_body.add_child(_dip_head("🎁", I18n.t("Hədiyyələr"), UiKit.DIM))
		for line in gift_lines:
			action_body.add_child(_dip_note(line[0], line[1]))
	if met.is_empty():
		action_body.add_child(_dip_note(I18n.t("Hələ heç bir dövlətlə qarşılaşmamısan. Kəşfə çıx!"), UiKit.DIM))
	else:
		action_body.add_child(_dip_head("🏳", I18n.t("Tanıdığın dövlətlər"), UiKit.GOLD))
		var grid := _dip_grid(wide)
		action_body.add_child(grid)
		for p in s.players:
			if p.id == g.ME or not met.has(p.id):
				continue
			grid.add_child(_dip_people_card(g, s, me, p, no_ally, can_talk, can_ally))
	_world_relations_list(g, _dip_tab(tabs, I18n.t("Dövlətlər arası")))
	return parts[0]


## Gift lines for the diplomacy sheet: [text, colour]. Queued this round (my orders), then
## the last round's delivered gifts I sent and the ones I received.
static func _gift_history(g, s: Dictionary) -> Array:
	var out := []
	var name_of := func(pid: String) -> String:
		var who := Rules.player(s, pid)
		return I18n.player_name(who) if not who.is_empty() else "—"
	for o in g.orders:
		if o.get("kind") == "gift":
			out.append([I18n.t("Bu tur gedir → {p}: {t}", {"p": name_of.call(String(o.get("to", ""))), "t": Diplomacy.deal_text(s, o.get("give", {}))}), UiKit.GOLD])
	for e in s.get("lastEvents", []):
		if e.get("kind") != "gift":
			continue
		if e.get("playerId") == g.ME:
			out.append([I18n.t("Göndərdin → {p}: {t}", {"p": name_of.call(String(e.get("to", ""))), "t": String(e.get("text", ""))}), UiKit.TURQ])
		elif e.get("to") == g.ME:
			out.append([I18n.t("Aldın ← {p}: {t}", {"p": name_of.call(String(e.get("playerId", ""))), "t": String(e.get("text", ""))}), UiKit.OK])
	return out


## a scrolling tab of the diplomacy sheet; returns its column
static func _dip_tab(tabs: TabContainer, name: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.name = name
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(sc)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	sc.add_child(body)
	return body


## cards side by side on a wide screen, one under the other on a phone
static func _dip_grid(wide: bool) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2 if wide else 1
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	return grid


static func _dip_head(icon: String, text: String, color: Color) -> Control:
	# a winged heading in the middle, as the menus' sections
	return Yurt.section(text, 20)


static func _dip_note(text: String, color: Color) -> Control:
	var l := UiKit.label(text, 16, color)
	return l


static func _dip_card(border: Color, bg := UiKit.PANEL) -> Array:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# the carved low-poly box; the relation's colour stays as a thin line along its left side
	var st := Yurt.small_box("yt_panel_s", 43, 0.5, Vector4(20, 14, 18, 14))
	card.add_theme_stylebox_override("panel", st)
	if border != UiKit.LINE and bg == UiKit.PANEL:
		card.draw.connect(func(): card.draw_rect(Rect2(Vector2(7, 14), Vector2(4, card.size.y - 28)), Color(border, 0.85)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	return [card, v]


## a small rounded tag: the treaty, a grace period, an open embassy
static func _dip_chip(text: String, color: Color) -> PanelContainer:
	var chip := PanelContainer.new()
	var st := UiKit.box(Color(color, 0.16), 10, Color(color, 0.7))
	st.content_margin_left = 10
	st.content_margin_right = 10
	st.content_margin_top = 2
	st.content_margin_bottom = 2
	chip.add_theme_stylebox_override("panel", st)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := UiKit.label(text, 14, color, true)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	chip.add_child(l)
	return chip


## the treaty between two peoples as a word and a colour (a grace period before war counts down)
static func _dip_treaty(s: Dictionary, a: String, b: String) -> Array:
	var rel := Diplomacy.relation(s, a, b)
	var grace := Diplomacy.war_grace_remaining(s, a, b)
	if grace > 0:
		return [I18n.t("Müharibəyə {n} tur qalıb", {"n": grace}), Color("ff9b42"), "⏳"]
	return {
		"war": [I18n.t("Müharibə"), UiKit.DANGER, "⚔"],
		"peace": [I18n.t("Sülh"), UiKit.TURQ, "🕊"],
		"alliance": [I18n.t("İttifaq"), UiKit.OK, "🤝"],
	}[rel]


static func _embassy(p: Dictionary) -> bool:
	return Data.has_tech(p.techs, p.civId, "embassy")


## my own standing at the top: flag, name, score, power and how many friends and foes
static func _dip_me_row(s: Dictionary, me: Dictionary, met: Array) -> Control:
	var parts := _dip_card(UiKit.LINE, UiKit.PANEL2)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	parts[1].add_child(row)
	row.add_child(Home._flag(me.civId, 44))
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	col.add_child(UiKit.title("%s · %s" % [I18n.player_name(me), I18n.ruler_name(me)], 22, UiKit.GOLD))
	col.add_child(UiKit.label("%s %d   ·   %s %d" % [I18n.t("Xal"), Rules.score(s, me.id), I18n.t("Güc"), Diplomacy.power(s, me.id)], 15, UiKit.DIM))
	var counts := {"alliance": 0, "war": 0, "peace": 0}
	for id in met:
		var p := Rules.player(s, id)
		if not p.is_empty() and p.alive:
			counts[Diplomacy.relation(s, me.id, id)] += 1
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 6)
	chips.add_theme_constant_override("v_separation", 6)
	chips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chips.alignment = FlowContainer.ALIGNMENT_END
	chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(chips)
	chips.add_child(_dip_chip("🤝 %d %s" % [counts.alliance, I18n.t("müttəfiq")], UiKit.OK))
	chips.add_child(_dip_chip("🕊 %d %s" % [counts.peace, I18n.t("sülh")], UiKit.TURQ))
	chips.add_child(_dip_chip("⚔ %d %s" % [counts.war, I18n.t("müharibə")], UiKit.DANGER))
	return parts[0]


## flag, name and ruler in one row, with the treaty as a tag at the right
static func _dip_people_head(s: Dictionary, me_id: String, p: Dictionary, flag := 40) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	# the ruler's face in a carved frame (mock-up 20), "?" where there is no picture yet
	row.add_child(ruler_face(p, flag * 1.5))
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	col.add_child(line)
	line.add_child(Home._flag(p.civId, 26))
	var name := UiKit.label(I18n.player_name(p), 20, Color(p.color).lightened(0.35), true)
	name.autowrap_mode = TextServer.AUTOWRAP_OFF
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(name)
	col.add_child(UiKit.label(I18n.ruler_name(p), 14, UiKit.DIM))
	return row


## A ruler's painted face in the carved square frame; "?" when the ruler has no picture yet
static func ruler_face(p: Dictionary, sz := 60.0) -> Control:
	var frame := PanelContainer.new()
	frame.name = "Face"
	frame.add_theme_stylebox_override("panel", Yurt.small_box("lp_tile", 17, clampf(sz / 90.0, 0.4, 1.0), Vector4(4, 4, 4, 4)))
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var path := "res://art/portraits/%s_%d.webp" % [p.get("civId", ""), int(p.get("ruler", 2))]
	var pic: Texture2D = load(path) if ResourceLoader.exists(path) else MapArt.portrait(String(p.get("civId", "")))
	if pic != null:
		var r := TextureRect.new()
		r.texture = pic
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		r.custom_minimum_size = Vector2(sz - 8, sz - 8)
		r.clip_contents = true
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(r)
	else:
		var q := Yurt.outlined("?", sz * 0.5, Yurt.LABEL_GOLD, sz)
		q.custom_minimum_size = Vector2(sz - 8, sz - 8)
		frame.add_child(q)
	return frame


static func _dip_people_card(g, s: Dictionary, me: Dictionary, p: Dictionary, no_ally: bool, can_talk: bool, can_ally: bool) -> Control:
	var rel := Diplomacy.relation(s, g.ME, p.id)
	var t := _dip_treaty(s, g.ME, p.id)
	if not p.alive:
		t = [I18n.t("məğlub olub"), UiKit.DIM, "✝"]
	var parts := _dip_card(Color(t[1], 0.55))
	var v: VBoxContainer = parts[1]
	var head := _dip_people_head(s, g.ME, p)
	head.add_child(_dip_chip(t[2] + " " + t[0], t[1]))
	v.add_child(head)
	# score and power, with my power beside theirs: a demand needs one and a half times theirs
	var mine := Diplomacy.power(s, g.ME)
	var theirs := Diplomacy.power(s, p.id)
	var stats := UiKit.label("%s %d   ·   %s %d   ·   %s %d" % [I18n.t("Xal"), Rules.score(s, p.id), I18n.t("Güc"), theirs, I18n.t("sənin gücün"), mine], 15, UiKit.DIM)
	v.add_child(stats)
	if rel != "war" and _embassy(me) and _embassy(p):
		v.add_child(UiKit.label("● " + I18n.t("Hər ikinizdə elçilik var: ticarət açıqdır"), 14, Color("b77aff")))
	if not p.alive or no_ally:
		return parts[0]
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	v.add_child(row)
	var room := Diplomacy.has_offer_room(s, g.ME, p.id)
	# the friendly step first, then a trade, the hostile ones last
	# without Embassy the offers can't be sent (the note at the top says so): no buttons that do nothing
	if rel == "war":
		if can_talk:
			row.add_child(UiKit.button("🕊 " + I18n.t("Sülh təklif et"), func(): g.order({"kind": "offer", "to": p.id, "give": {}, "want": {}, "treaty": "peace"}), "main", room))
			row.add_child(UiKit.button("🪙5 + 🕊", func(): g.order({"kind": "offer", "to": p.id, "give": {"gold": 5}, "want": {}, "treaty": "peace"}), "second", room and me.resources.gold >= 5))
	elif rel == "peace":
		row.add_child(UiKit.button("🤝 " + I18n.t("İttifaq təklif et"), func(): g.order({"kind": "offer", "to": p.id, "give": {}, "want": {}, "treaty": "alliance"}), "second", can_ally and room and not s.get("teamMode", false)))
	else:
		row.add_child(UiKit.button("🎁 " + I18n.t("Hədiyyə göndər"), func(): composer(g, p, "gift"), "main"))
	if can_talk:
		row.add_child(UiKit.button("📜 " + I18n.t("Təklif hazırla"), func(): composer(g, p, "trade"), "second", room))
	var strong: bool = mine >= theirs * Diplomacy.DEMAND_RATIO
	if rel != "alliance" and can_talk:
		row.add_child(UiKit.button("✊ " + I18n.t("Tələb et"), func(): composer(g, p, "demand"), "danger", room and strong))
	if rel != "war":
		row.add_child(UiKit.button("⚔ " + I18n.t("Müharibə elan et"), func(): g.order({"kind": "declareWar", "target": p.id}), "danger"))
	if rel != "alliance" and not strong and can_talk:
		v.add_child(UiKit.label(I18n.t("Tələb etmək üçün ordun ondan ən azı 1,5 qat güclü olmalıdır"), 13, UiKit.DIM))
	return parts[0]


## what an offer gives and asks for, one line each, so it is clear who hands over what
static func _dip_deal(v: VBoxContainer, s: Dictionary, give_label: String, give: Dictionary, want_label: String, want: Dictionary) -> void:
	for pair in [[give_label, give, UiKit.TURQ], [want_label, want, UiKit.TEXT]]:
		var txt := Diplomacy.deal_text(s, pair[1])
		if txt == "":
			txt = "—"
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var k := UiKit.label(pair[0], 15, UiKit.DIM)
		k.autowrap_mode = TextServer.AUTOWRAP_OFF
		k.custom_minimum_size.x = 110
		row.add_child(k)
		var val := UiKit.label(txt, 17, pair[2], true)
		val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(val)
		v.add_child(row)


static func _dip_incoming(g, s: Dictionary, o: Dictionary) -> Control:
	var from := Rules.player(s, o.from)
	var is_demand: bool = o.get("demand", false)
	var what: String = I18n.t("Tələb") if is_demand else {"peace": I18n.t("Sülh"), "alliance": I18n.t("İttifaq")}.get(o.get("treaty"), I18n.t("Ticarət"))
	var parts := _dip_card(UiKit.DANGER if is_demand else UiKit.GOLD, UiKit.PANEL2)
	var v: VBoxContainer = parts[1]
	var head := _dip_people_head(s, g.ME, from, 36)
	head.add_child(_dip_chip(what, UiKit.DANGER if is_demand else UiKit.GOLD))
	v.add_child(head)
	_dip_deal(v, s, I18n.t("Sənə verir"), o.give, I18n.t("Səndən istəyir"), o.want)
	if is_demand:
		v.add_child(UiKit.label(I18n.t("Rədd etsən, müharibə başlayır."), 15, UiKit.GOLD))
	# what they ask of me: can I hand it over now?
	var why = Diplomacy.deal_blocker(s, g.ME, o.want)
	if why != null:
		v.add_child(UiKit.label("🔒 " + I18n.t(why.text, why.get("params", {})), 15, UiKit.DIM))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	row.add_child(UiKit.button(I18n.t("Qəbul et"), func(): g.order({"kind": "respond", "offerId": o.id, "accept": true}); g.open_screen("diplomacy"), "main", why == null))
	row.add_child(UiKit.button(I18n.t("Rədd et"), func(): g.order({"kind": "respond", "offerId": o.id, "accept": false}); g.open_screen("diplomacy")))
	return parts[0]


static func _dip_outgoing(g, s: Dictionary, o: Dictionary) -> Control:
	var parts := _dip_card(UiKit.LINE)
	var v: VBoxContainer = parts[1]
	var head := _dip_people_head(s, g.ME, Rules.player(s, o.to), 36)
	head.add_child(_dip_chip("⏳ " + I18n.t("cavab gözlənilir"), UiKit.DIM))
	v.add_child(head)
	_dip_deal(v, s, I18n.t("Verilən"), o.give, I18n.t("İstənilən"), o.want)
	v.add_child(UiKit.button(I18n.t("Geri götür"), func(): g.withdraw_trade_offer(String(o.id)), "danger"))
	return parts[0]


## How each rival I know stands with the others: one card a rival, with three plain lines
## (fighting with, at peace with, allied with) that list the peoples by flag and name, me as "Sən".
static func _world_relations_list(g, body: VBoxContainer) -> void:
	var s: Dictionary = g.plan
	var me: Dictionary = Rules.player(s, g.ME)
	var met: Array = me.get("met", [])
	var peoples: Array = [me]
	for p in s.players:
		if p.id != g.ME and met.has(p.id) and p.alive:
			peoples.append(p)
	if peoples.size() < 2:
		body.add_child(_dip_note(I18n.t("Hələ heç bir dövlətlə qarşılaşmamısan. Kəşfə çıx!"), UiKit.DIM))
		return
	body.add_child(_dip_note(I18n.t("Hər rəqibin kimlə döyüşdüyü, kimlə sülhdə və kimlə ittifaqda olduğu. ⏳ döyüşə neçə tur qaldığını göstərir."), UiKit.DIM))
	var grid := _dip_grid(g._wide)
	body.add_child(grid)
	for p in peoples:
		if p.id != g.ME:
			grid.add_child(_world_card(s, g.ME, p, peoples))


static func _world_card(s: Dictionary, me_id: String, p: Dictionary, peoples: Array) -> Control:
	var parts := _dip_card(UiKit.LINE)
	var v: VBoxContainer = parts[1]
	v.add_theme_constant_override("separation", 10)
	var head := _dip_people_head(s, me_id, p, 40)
	# its treaty with me, at the right of its name
	var t := _dip_treaty(s, me_id, p.id)
	head.add_child(_dip_chip(I18n.t("Səninlə") + ": " + t[0], t[1]))
	v.add_child(head)
	var lists := {"war": [], "peace": [], "alliance": []}
	for o in peoples:
		if o.id != p.id:
			lists[Diplomacy.relation(s, p.id, o.id)].append(o)
	for row_def in [
		["war", "⚔", "Döyüşür", UiKit.DANGER],
		["peace", "🕊", "Sülhdə", UiKit.TURQ],
		["alliance", "🤝", "İttifaqda", UiKit.OK],
	]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		v.add_child(row)
		var key := UiKit.label(row_def[1] + " " + I18n.t(row_def[2]), 16, row_def[3], true)
		key.autowrap_mode = TextServer.AUTOWRAP_OFF
		key.custom_minimum_size.x = 130
		key.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(key)
		var flow := HFlowContainer.new()
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		flow.add_theme_constant_override("h_separation", 6)
		flow.add_theme_constant_override("v_separation", 6)
		row.add_child(flow)
		var who: Array = lists[row_def[0]]
		if who.is_empty():
			var none := UiKit.label(I18n.t("heç kim"), 15, UiKit.DIM)
			# a wrapping label in a flow row has no width of its own: one letter per line
			none.autowrap_mode = TextServer.AUTOWRAP_OFF
			flow.add_child(none)
		for o in who:
			flow.add_child(_world_tag(s, me_id, p, o, row_def[3]))
	return parts[0]


## one people in a line of a rival's card: flag and short name, me in gold, a grace period beside it
static func _world_tag(s: Dictionary, me_id: String, p: Dictionary, o: Dictionary, color: Color) -> Control:
	var is_me: bool = o.id == me_id
	var tag := PanelContainer.new()
	var st := UiKit.box(Color(UiKit.GOLD, 0.18) if is_me else UiKit.PANEL2, 10, UiKit.GOLD if is_me else Color(color, 0.35))
	st.content_margin_left = 6
	st.content_margin_right = 10
	st.content_margin_top = 3
	st.content_margin_bottom = 3
	tag.add_theme_stylebox_override("panel", st)
	tag.tooltip_text = I18n.player_name(o) + " · " + I18n.ruler_name(o)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_child(h)
	h.add_child(Home._flag(o.civId, 24))
	var text := I18n.t("Sən") if is_me else I18n.civ_short(o.civId)
	var grace := Diplomacy.war_grace_remaining(s, p.id, o.id)
	if grace > 0:
		text += "  ⏳" + str(grace)
	var nm := UiKit.label(text, 15, UiKit.GOLD if is_me else UiKit.TEXT, true)
	nm.autowrap_mode = TextServer.AUTOWRAP_OFF
	nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(nm)
	return tag


static func _world_relation(s: Dictionary, a: String, b: String) -> Dictionary:
	for item in s.get("worldRelations", []):
		if (item.a == a and item.b == b) or (item.a == b and item.b == a):
			return item
	return {"treaty": Diplomacy.relation(s, a, b), "warGrace": Diplomacy.war_grace_remaining(s, a, b), "embassy": false}


## Offer builder: "trade" (give ⇄ want), "demand" (want only — a refusal is war), "gift" (to an ally, at once)
static func composer(g, p: Dictionary, mode: String) -> void:
	var s: Dictionary = g.plan
	var me := Rules.player(s, g.ME)
	var st := {"give": {}, "want": {}, "giveCities": [], "wantCities": []}
	var viewport_size: Vector2 = g.get_viewport_rect().size
	var panel_w := minf(620.0, maxf(300.0, viewport_size.x - 24.0))
	var panel_h := minf(700.0, maxf(280.0, viewport_size.y - 32.0))
	var overlay := ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.68)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.z_index = 100
	# A real full-screen centering container keeps the dialog inside short phone,
	# tablet, desktop and browser viewports instead of relying on center anchors.
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 18, UiKit.GOLD))
	panel.custom_minimum_size = Vector2(panel_w, panel_h)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	center.add_child(panel)
	var shell := VBoxContainer.new()
	shell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_theme_constant_override("separation", 8)
	panel.add_child(shell)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	shell.add_child(head)
	var title: String = {"trade": I18n.t("Təklif"), "demand": I18n.t("Tələb"), "gift": I18n.t("Hədiyyə")}[mode]
	var heading := UiKit.label("%s → %s" % [title, I18n.player_name(p)], 21, UiKit.GOLD, true)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(heading)
	var close_btn := UiKit.button("× " + I18n.t("Bağla"), func(): overlay.queue_free(), "second")
	close_btn.set_meta("back", true)
	close_btn.custom_minimum_size = Vector2(104, 44)
	head.add_child(close_btn)
	# The main diplomacy close button sits behind this modal. Tapping outside
	# the dialog closes the composer so the diplomacy page can be closed normally.
	overlay.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if not panel.get_global_rect().has_point(event.position):
				overlay.queue_free()
	)
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	sc.mouse_filter = Control.MOUSE_FILTER_PASS
	shell.add_child(sc)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	sc.add_child(body)
	# GDScript lambdas capture locals by value when they are created: a button made inside
	# `rebuild` saw `rebuild` still empty, so +1/+5 changed the amount but never redrew it
	# (the count stayed 0 and the gift looked unselectable). Keep the callable in a Dictionary.
	var ui := {}
	var rebuild := func():
		UiKit.clear(body)
		if mode == "demand":
			body.add_child(UiKit.label(I18n.t("Rədd etsə, müharibə başlayır."), 16, UiKit.GOLD))
		if mode == "gift":
			body.add_child(UiKit.label(I18n.t("Hədiyyə tur bitəndə çatır, əvəzində heç nə istənmir."), 16, UiKit.DIM))
		for side in ["give", "want"]:
			if (side == "give" and mode == "demand") or (side == "want" and mode == "gift"):
				continue
			var owner_res: Dictionary = me.resources if side == "give" else p.resources
			body.add_child(UiKit.label(I18n.t("Verirəm") if side == "give" else I18n.t("İstəyirəm"), 20, UiKit.TURQ, true))
			for k in Diplomacy.RES:
				var h := HBoxContainer.new()
				h.add_theme_constant_override("separation", 6)
				body.add_child(h)
				var n: int = int(st[side].get(k, 0))
				var cap: int = int(owner_res[k])
				var lbl := UiKit.label("%s %d / %d" % [Diplomacy.RES_ICON[k], n, cap], 18)
				lbl.custom_minimum_size.x = 150
				h.add_child(lbl)
				for step in [-5, -1, 1, 5]:
					var kk: String = k
					var sd: String = side
					var stp: int = step
					var ok: bool = (n + step >= 0) and (n + step <= cap)
					h.add_child(UiKit.button(("%+d" % step), func():
						st[sd][kk] = clampi(int(st[sd].get(kk, 0)) + stp, 0, cap)
						ui.rebuild.call(), "second", ok))
			# towns (never a capital)
			var towns := []
			for c in Rules.cities_of(s, g.ME if side == "give" else p.id):
				if not c.get("isCapital", false):
					towns.append(c)
			if not towns.is_empty():
				var flow := HFlowContainer.new()
				flow.add_theme_constant_override("h_separation", 6)
				body.add_child(flow)
				var key: String = "giveCities" if side == "give" else "wantCities"
				for c in towns:
					var cid: String = c.id
					var on: bool = st[key].has(cid)
					flow.add_child(UiKit.button(("✔ " if on else "") + "🏠 " + String(c.name), func():
						if st[key].has(cid):
							st[key].erase(cid)
						else:
							st[key].append(cid)
						ui.rebuild.call(), "main" if on else "second"))
		# Live confirmation: make the exact exchange visible before the player sends it.
		var preview_give: Dictionary = st.give.duplicate()
		var preview_want: Dictionary = st.want.duplicate()
		if not st.giveCities.is_empty():
			preview_give.cities = st.giveCities.duplicate()
		if not st.wantCities.is_empty():
			preview_want.cities = st.wantCities.duplicate()
		var preview := PanelContainer.new()
		preview.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL2, 12, UiKit.GOLD))
		var preview_col := VBoxContainer.new()
		preview_col.add_theme_constant_override("separation", 4)
		preview.add_child(preview_col)
		preview_col.add_child(UiKit.label(I18n.t("Təklifin xülasəsi"), 18, UiKit.GOLD, true))
		preview_col.add_child(UiKit.label(I18n.t("Veriləcək") + ": " + Diplomacy.deal_text(s, preview_give), 16, UiKit.TURQ))
		preview_col.add_child(UiKit.label(I18n.t("İstəniləcək") + ": " + Diplomacy.deal_text(s, preview_want), 16, UiKit.TEXT))
		body.add_child(preview)
		var btns := HBoxContainer.new()
		btns.add_theme_constant_override("separation", 10)
		body.add_child(btns)
		btns.add_child(UiKit.button(I18n.t("Bağla"), func(): overlay.queue_free(), "second"))
		btns.add_child(UiKit.button(I18n.t("Göndər"), func():
			var give: Dictionary = st.give.duplicate()
			var want: Dictionary = st.want.duplicate()
			if not st.giveCities.is_empty():
				give.cities = st.giveCities.duplicate()
			if not st.wantCities.is_empty():
				want.cities = st.wantCities.duplicate()
			var o := {}
			if mode == "gift":
				o = {"kind": "gift", "to": p.id, "give": give}
			elif mode == "demand":
				o = {"kind": "offer", "to": p.id, "give": {}, "want": want, "demand": true}
			else:
				o = {"kind": "offer", "to": p.id, "give": give, "want": want}
			if g.order(o):
				overlay.queue_free()
		, "main"))
	ui.rebuild = rebuild
	rebuild.call()
	g._ui.add_child(overlay)


## Wide screens' "?" over the soldier types: every soldier of my state with health, attack,
## defence, move, range, price and trait
static func soldiers(g) -> Control:
	var parts := sheet(g, I18n.t("Əsgərlərin canı, qiyməti və özəllikləri"))
	var me: Dictionary = Rules.player(g.plan, g.ME)
	var more := RulerSheet.more_button(g._ui, String(me.civId), Rules.ruler_level(me), Rules.royal_unit_of(me), String(me.get("rulerId", "")) if me.get("rulerId") is String else "")
	more.size_flags_horizontal = Control.SIZE_SHRINK_END
	parts[1].add_child(more)
	parts[1].add_child(ArmyView.build(String(me.civId), Rules.ruler_level(me), 3 if g._wide else 1, false, g.plan, g.ME, Rules.royal_unit_of(me)))
	return parts[0]


## "Öz ordun": my ruler and his traits, then what the barracks can train (with the real
## numbers of this game). The soldiers I already have are not listed (Ramil, 16 Dec: the map shows them).
static func army(g) -> Control:
	var parts := sheet(g, I18n.t("Öz ordun"))
	var s: Dictionary = g.plan
	var me: Dictionary = Rules.player(s, g.ME)
	var list: VBoxContainer = parts[1]
	list.add_child(_ruler_card(g, me))
	list.add_child(UiKit.title(I18n.t("Çıxara biləcəyin əsgərlər"), 18, UiKit.GOLD))
	list.add_child(ArmyView.build(String(me.civId), Rules.ruler_level(me), 1 if not g._wide else 2, false, s, g.ME, Rules.royal_unit_of(me)))
	return parts[0]


## My ruler: portrait, name and title, his strength now, the tech he starts with, the state's
## strengths and weakness
static func _ruler_card(g, me: Dictionary) -> Control:
	var s: Dictionary = g.plan
	var civ_id := String(me.civId)
	var lvl := Rules.ruler_level(me)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 12, Color(me.color).lightened(0.15)))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	card.add_child(body)
	# head: portrait, name, title / era, army count
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	body.add_child(head)
	var tex: Texture2D = Home._portrait(me)
	if tex != null:
		var pr := TextureRect.new()
		pr.texture = tex
		pr.custom_minimum_size = Vector2(84, 84)
		pr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		head.add_child(pr)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_theme_constant_override("separation", 2)
	head.add_child(names)
	var title := I18n.ruler_title(civ_id, lvl)
	var rs: Dictionary = Data.rulers.get(civ_id, {})
	var rname := String(rs.get(I18n.lang, rs.get("az", []))[lvl]) if rs.has("az") else I18n.ruler_name(me)
	names.add_child(UiKit.label(rname + ((" · " + title) if title != "" else ""), 19, UiKit.GOLD, true))
	var levels := I18n.civ_levels(civ_id)
	if lvl < levels.size():
		var era := UiKit.label(String(levels[lvl].get("text", "")), 14, UiKit.DIM)
		era.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		names.add_child(era)
	names.add_child(UiKit.label(I18n.t("Ordu: {n} / {c}", {"n": Rules.army_count(s, g.ME), "c": Rules.army_cap(s, g.ME)}), 14, UiKit.DIM))
	# beside the head: the full-screen sheet (every soldier, the city guard, the commanders with pictures)
	head.add_child(RulerSheet.more_button(g._ui, civ_id, lvl, Rules.royal_unit_of(me), String(me.get("rulerId", "")) if me.get("rulerId") is String else ""))
	# his strength now (techs and state bonuses counted); the king on the map, else a fresh one
	var king := {}
	for unit in s.units.values():
		if String(unit.get("owner", "")) != String(g.ME):
			continue
		for x in [unit] + Array(unit.get("cargo", [])):
			if String(x.get("type", "")) == "king":
				king = x
	var alive := not king.is_empty()
	if not alive:
		king = {"owner": g.ME, "type": "king"}
	var st: Dictionary = Rules.unit_stats(s, king)
	var hp_text := "%d/%d" % [int(king.get("hp", st.hp)), int(st.hp)] if alive else str(int(st.hp))
	body.add_child(UiKit.label("❤ %s   ⚔ %d   🛡 %d   ➜ %d   🏹 %d" % [hp_text, int(st.get("attack", 0)), int(st.get("defense", 0)), int(st.get("move", 0)), int(st.get("range", 0))], 15, UiKit.TEXT))
	if Data.civs[civ_id].has("startTech"):
		var tech := Data.civ_tech_id(civ_id, Data.civ_start_tech(civ_id, lvl))
		body.add_child(UiKit.label(I18n.t("Başlanğıc: {tech}", {"tech": I18n.tech_name(tech)}), 15, UiKit.TURQ))
	for line in I18n.civ_strengths(civ_id):
		var l := UiKit.label("✔ " + String(line), 15, UiKit.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(l)
	var weak := I18n.civ_weakness(civ_id)
	if weak != "":
		var w := UiKit.label("✖ " + weak, 15, Color("ff8a80"))
		w.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(w)
	# the battle style: its strong side and its price (shared/doctrines.json)
	var doc := I18n.civ_doctrine(civ_id)
	if doc.size() >= 2:
		body.add_child(UiKit.label(I18n.t("Döyüş üslubu"), 15, UiKit.GOLD, true))
		for pair in [["✔ ", doc[0], UiKit.TEXT], ["✖ ", doc[1], Color("ff8a80")]]:
			var dl := UiKit.label(pair[0] + String(pair[1]), 15, pair[2])
			dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			body.add_child(dl)
	return card


static func game_statistics(state: Dictionary) -> Control:
	var tabs := TabContainer.new()
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var players: Array = state.players.duplicate()
	players.sort_custom(func(a, b): return Rules.score(state, b.id) > Rules.score(state, a.id))
	var winners: Array = state.get("winners", [])
	var max_values := {"score": 0, "techs": 0, "cities": 0, "peakCities": 0, "buildings": 0, "trained": 0, "killed": 0, "lost": 0}
	var max_earned := {"food": 0, "wood": 0, "stone": 0, "gold": 0}
	var max_spent := {"food": 0, "wood": 0, "stone": 0, "gold": 0}
	for p in players:
		var st: Dictionary = p.get("stats", {})
		max_values.score = maxi(max_values.score, Rules.score(state, p.id))
		max_values.techs = maxi(max_values.techs, int(st.get("techsCount", p.get("techs", []).size())))
		max_values.cities = maxi(max_values.cities, int(st.get("citiesCaptured", 0)))
		max_values.peakCities = maxi(max_values.peakCities, int(st.get("peakCities", 0)))
		max_values.buildings = maxi(max_values.buildings, int(st.get("buildingsBuilt", 0)))
		max_values.trained = maxi(max_values.trained, int(st.get("unitsTrained", 0)))
		max_values.killed = maxi(max_values.killed, int(st.get("unitsKilled", 0)))
		max_values.lost = maxi(max_values.lost, int(st.get("unitsLost", 0)))
		for key in ["food", "wood", "stone", "gold"]:
			max_earned[key] = maxi(max_earned[key], int(st.get("earned", {}).get(key, 0)))
			max_spent[key] = maxi(max_spent[key], int(st.get("spent", {}).get(key, 0)))
	for section in ["Ümumi", "Ordu", "İqtisadiyyat"]:
		var sc := ScrollContainer.new()
		sc.name = I18n.t(section)
		sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		tabs.add_child(sc)
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("separation", 10)
		sc.add_child(list)
		for p in players:
			var st: Dictionary = p.get("stats", {})
			var card := PanelContainer.new()
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			card.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 12, UiKit.LINE))
			var v := VBoxContainer.new()
			v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			v.add_theme_constant_override("separation", 7)
			card.add_child(v)
			var head := HBoxContainer.new()
			head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			head.add_theme_constant_override("separation", 10)
			head.add_child(Home._flag(p.civId, 38))
			var who := VBoxContainer.new()
			who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var result := I18n.t("Qalib") if winners.has(p.id) else I18n.t("Məğlub")
			who.add_child(UiKit.label(I18n.player_name(p) + " · " + result, 19, UiKit.TEXT, true))
			who.add_child(UiKit.label(I18n.civ_short(p.civId) + " · " + str(Rules.score(state, p.id)) + " " + I18n.t("Xal"), 15, UiKit.DIM))
			head.add_child(who)
			v.add_child(head)

			var rows: Array = []
			if section == "Ümumi":
				rows = [
					[I18n.t("Xal"), str(Rules.score(state, p.id)), max_values.score],
					[I18n.t("Araşdırma"), "%d / %d" % [int(st.get("techsCount", p.get("techs", []).size())), Data.tree_for(p.civId).size()], max_values.techs],
					[I18n.t("Tutulan şəhər"), str(int(st.get("citiesCaptured", 0))), max_values.cities],
					[I18n.t("Ən çox şəhər"), str(int(st.get("peakCities", 0))), max_values.peakCities],
					[I18n.t("Tikilən bina"), str(int(st.get("buildingsBuilt", 0))), max_values.buildings],
				]
			elif section == "Ordu":
				rows = [
					[I18n.t("Çıxarılan əsgər"), str(int(st.get("unitsTrained", 0))), max_values.trained],
					[I18n.t("Öldürülən"), str(int(st.get("unitsKilled", 0))), max_values.killed],
					[I18n.t("İtirilən"), str(int(st.get("unitsLost", 0))), max_values.lost],
				]
			else:
				for key in ["food", "wood", "stone", "gold"]:
					var earned := int(st.get("earned", {}).get(key, 0))
					var spent := int(st.get("spent", {}).get(key, 0))
					var label: String = {"food": I18n.t("Ət"), "wood": I18n.t("Taxta"), "stone": I18n.t("Daş"), "gold": I18n.t("Qızıl")}[key]
					rows.append([label, "+%d / -%d" % [earned, spent], max(max_earned[key], max_spent[key])])

			for item in rows:
				var row := HBoxContainer.new()
				row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				row.add_theme_constant_override("separation", 8)
				var label := UiKit.label(String(item[0]), 15, UiKit.DIM)
				label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				var value := UiKit.label(String(item[1]), 16, UiKit.GOLD if String(item[1]).is_valid_int() and int(item[1]) == int(item[2]) and int(item[2]) > 0 else UiKit.TEXT, true)
				value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				value.custom_minimum_size.x = 74
				row.add_child(label)
				row.add_child(value)
				v.add_child(row)

			if section == "Ordu":
				var types: Dictionary = st.get("trainedByType", {})
				var breakdown := PackedStringArray()
				for unit_type in types:
					breakdown.append("%s %d" % [I18n.unit_name(String(unit_type), p.civId, SoldierArt.ruler_of(p)), int(types[unit_type])])
				var detail := UiKit.label(" · ".join(breakdown) if not breakdown.is_empty() else I18n.t("Hələ əsgər çıxarılmayıb"), 14, UiKit.DIM)
				detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				v.add_child(detail)
			list.add_child(card)
	return tabs
