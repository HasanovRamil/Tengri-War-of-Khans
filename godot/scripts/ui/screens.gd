class_name Screens
extends RefCounted
## Full-screen overlays over the map: the research tree and diplomacy.


## A full-screen sheet with a title, a close button and a scrolling body; returns [sheet, body]
static func sheet(g, title: String) -> Array:
	var bg := PanelContainer.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel", UiKit.box(UiKit.BG, 0))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	bg.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	v.add_child(head)
	var close := UiKit.button("✕", func(): g.close_screen())
	close.custom_minimum_size = Vector2(64, 64)
	head.add_child(close)
	var tl := UiKit.title(title, 34)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(tl)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	sc.add_child(body)
	return [bg, body]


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
	var bg := PanelContainer.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel", UiKit.box(UiKit.BG, 0))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	bg.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	v.add_child(head)
	var close := UiKit.button("✕", func(): g.close_screen())
	close.custom_minimum_size = Vector2(64, 64)
	head.add_child(close)
	var tl := UiKit.title(I18n.t("Araşdırma ağacı"), 34)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(tl)
	var gold := UiKit.label("🪙 %d" % me.resources.gold, 26, UiKit.GOLD, true)
	gold.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	gold.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(gold)

	var mode = s.get("diplomacyMode", "")
	var tech_cost := func(t: Dictionary) -> int: return Data.tech_cost(t, cities, me.civId, me.techs, mode)
	var holder := Control.new()
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.clip_contents = true
	v.add_child(holder)
	var tree := TechTree.new()
	tree.set_anchors_preset(Control.PRESET_FULL_RECT)
	tree.setup(Data.tree_for(me.civId, mode), me.techs, Rules.available_techs(me, mode), me.civId, tech_cost, "%s:%s" % [g.ME, str(s.get("seed", ""))])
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
	info.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 16, UiKit.LINE))
	info.custom_minimum_size.y = 150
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
			var learn := UiKit.button("%s · 🪙%d" % [I18n.t("Öyrən"), c], func(): g.order({"kind": "research", "techId": id}), "main", me.resources.gold >= c)
			learn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			learn.custom_minimum_size.x = 240
			box.add_child(learn)
		else:
			var miss = tech.get("requires")
			var r2 = tech.get("requires2")
			if r2 != null and not Data.has_tech(me.techs, me.civId, r2) and (miss == null or Data.has_tech(me.techs, me.civId, miss)):
				miss = r2
			box.add_child(UiKit.label("🔒 " + I18n.t('Əvvəl "{tech}" öyrənilməlidir', {"tech": "@tech:" + str(miss)}), 18, UiKit.DIM))
	tree.picked_changed.connect(fill)
	fill.call("")
	return bg


static func diplomacy(g) -> Control:
	var s: Dictionary = g.plan
	var me := Rules.player(s, g.ME)
	var parts := sheet(g, I18n.t("Diplomatiya"))
	# The tabs take the sheet's own scroll area: inside a ScrollContainer they only got their
	# minimum height, so the first tab (a ScrollContainer itself) was 0 px tall and looked empty.
	var sheet_box := unscroll(parts[1])
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_box.add_child(tabs)
	var actions := ScrollContainer.new()
	actions.name = I18n.t("Diplomatiya")
	actions.size_flags_vertical = Control.SIZE_EXPAND_FILL
	actions.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(actions)
	var action_body := VBoxContainer.new()
	action_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_body.add_theme_constant_override("separation", 10)
	actions.add_child(action_body)
	# İttifaqsız mode: no offers of any kind, war only
	var no_ally: bool = s.get("diplomacyMode") == "noAlliance"
	var can_talk := Data.has_tech(me.techs, me.civId, "embassy") and not no_ally
	var can_ally := Data.has_tech(me.techs, me.civId, "covenant")
	if no_ally:
		action_body.add_child(UiKit.label(I18n.t("İttifaqsız mod: təklif göndərmək olmur, yalnız müharibə."), 20, UiKit.GOLD))
	elif not can_talk:
		action_body.add_child(UiKit.label(I18n.t('Təklif göndərmək üçün "Elçilik" araşdırması lazımdır'), 20, UiKit.GOLD))
	# offers waiting for my answer
	var d = s.get("diplomacy")
	if d != null:
		for o in d.offers:
			if o.to != g.ME:
				continue
			var from := Rules.player(s, o.from)
			var box := PanelContainer.new()
			box.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL2, 14, UiKit.GOLD))
			var v := VBoxContainer.new()
			box.add_child(v)
			var is_demand: bool = o.get("demand", false)
			var what: String = I18n.t("Tələb (ultimatum)") if is_demand else {"peace": I18n.t("Sülh"), "alliance": I18n.t("İttifaq")}.get(o.get("treaty"), I18n.t("Ticarət"))
			v.add_child(UiKit.label("%s: %s" % [I18n.player_name(from), what], 22, UiKit.DANGER if is_demand else UiKit.TEXT, true))
			v.add_child(UiKit.label("%s ⇄ %s" % [Diplomacy.deal_text(s, o.give), Diplomacy.deal_text(s, o.want)], 20, UiKit.TURQ))
			if is_demand:
				v.add_child(UiKit.label(I18n.t("Rədd etsən, müharibə başlayır."), 17, UiKit.GOLD))
			# what they ask of me: can I hand it over now?
			var why = Diplomacy.deal_blocker(s, g.ME, o.want)
			if why != null:
				v.add_child(UiKit.label("🔒 " + I18n.t(why.text, why.get("params", {})), 17, UiKit.DIM))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			v.add_child(row)
			row.add_child(UiKit.button(I18n.t("Qəbul et"), func(): g.order({"kind": "respond", "offerId": o.id, "accept": true}); g.open_screen("diplomacy"), "main", why == null))
			row.add_child(UiKit.button(I18n.t("Rədd et"), func(): g.order({"kind": "respond", "offerId": o.id, "accept": false}); g.open_screen("diplomacy")))
			action_body.add_child(box)
	# Outgoing offers are visible with their complete contents and can be withdrawn.
	if d != null:
		var outgoing := []
		for offer in d.offers:
			if offer.from == g.ME:
				outgoing.append(offer)
		if not outgoing.is_empty():
			action_body.add_child(UiKit.label(I18n.t("Göndərdiyim gözləyən təkliflər"), 21, UiKit.GOLD, true))
			for offer in outgoing:
				var recipient := Rules.player(s, offer.to)
				var offer_box := PanelContainer.new()
				offer_box.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL2, 12, UiKit.GOLD))
				var offer_col := VBoxContainer.new()
				offer_box.add_child(offer_col)
				offer_col.add_child(UiKit.label(I18n.player_name(recipient), 18, UiKit.TEXT, true))
				offer_col.add_child(UiKit.label(I18n.t("Verilən") + ": " + Diplomacy.deal_text(s, offer.give), 16, UiKit.TURQ))
				offer_col.add_child(UiKit.label(I18n.t("İstənilən") + ": " + Diplomacy.deal_text(s, offer.want), 16, UiKit.TEXT))
				offer_col.add_child(UiKit.button(I18n.t("Təklifi geri götür"), func(): g.withdraw_trade_offer(String(offer.id)), "danger"))
				action_body.add_child(offer_box)
	var met: Array = me.get("met", [])
	if met.is_empty():
		action_body.add_child(UiKit.label(I18n.t("Hələ heç bir xalqla qarşılaşmamısan. Kəşfə çıx!"), 20, UiKit.DIM))
	for p in s.players:
		if p.id == g.ME or not met.has(p.id):
			continue
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 14))
		var v := VBoxContainer.new()
		box.add_child(v)
		var rel := Diplomacy.relation(s, g.ME, p.id)
		var rel_col: Color = {"war": UiKit.DANGER, "peace": UiKit.TURQ, "alliance": UiKit.OK}[rel]
		var name_l := UiKit.label("%s · %s" % [I18n.player_name(p), I18n.ruler_name(p)], 24, Color(p.color).lightened(0.25), true)
		v.add_child(name_l)
		var status := I18n.t({"war": "müharibə", "peace": "sülh", "alliance": "ittifaq"}[rel])
		var grace_left := Diplomacy.war_grace_remaining(s, g.ME, p.id)
		if grace_left > 0:
			status = I18n.t("Müharibəyə {n} tur qalıb", {"n": grace_left})
		if not p.alive:
			status = I18n.t("məğlub olub")
		v.add_child(UiKit.label("%s   ·   %s %d   ·   %s %d" % [status, I18n.t("Xal"), Rules.score(s, p.id), I18n.t("Güc"), Diplomacy.power(s, p.id)], 20, rel_col))
		if p.alive and not no_ally:
			var row := HFlowContainer.new()
			row.add_theme_constant_override("h_separation", 8)
			v.add_child(row)
			var room := Diplomacy.has_offer_room(s, g.ME, p.id)
			if rel == "war":
				row.add_child(UiKit.button("🕊 " + I18n.t("Sülh təklif et"), func(): g.order({"kind": "offer", "to": p.id, "give": {}, "want": {}, "treaty": "peace"}), "main", can_talk and room))
				row.add_child(UiKit.button("🪙5 + 🕊", func(): g.order({"kind": "offer", "to": p.id, "give": {"gold": 5}, "want": {}, "treaty": "peace"}), "second", can_talk and room and me.resources.gold >= 5))
			else:
				if rel == "peace":
					row.add_child(UiKit.button("🤝 " + I18n.t("İttifaq təklif et"), func(): g.order({"kind": "offer", "to": p.id, "give": {}, "want": {}, "treaty": "alliance"}), "second", can_ally and room and not s.get("teamMode", false)))
				if rel == "alliance":
					row.add_child(UiKit.button("🎁 " + I18n.t("Hədiyyə göndər"), func(): composer(g, p, "gift"), "main"))
				row.add_child(UiKit.button("⚔ " + I18n.t("Müharibə elan et"), func(): g.order({"kind": "declareWar", "target": p.id}), "danger"))
			# trade / ultimatum: pick resources and towns on both sides
			row.add_child(UiKit.button("📜 " + I18n.t("Təklif hazırla"), func(): composer(g, p, "trade"), "second", can_talk and room))
			if rel != "alliance":
				var strong: bool = Diplomacy.power(s, g.ME) >= Diplomacy.power(s, p.id) * Diplomacy.DEMAND_RATIO
				row.add_child(UiKit.button("✊ " + I18n.t("Tələb et"), func(): composer(g, p, "demand"), "danger", can_talk and room and strong))
				if not strong:
					v.add_child(UiKit.label(I18n.t("Tələb etmək üçün ordun ondan ən azı 1,5 qat güclü olmalıdır"), 15, UiKit.DIM))
		action_body.add_child(box)
	var world := ScrollContainer.new()
	world.name = I18n.t("Ölkələrin münasibətləri")
	world.size_flags_vertical = Control.SIZE_EXPAND_FILL
	world.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(world)
	var relation_body := VBoxContainer.new()
	relation_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	relation_body.add_theme_constant_override("separation", 10)
	world.add_child(relation_body)
	_world_relations_list(g, relation_body)
	return parts[0]




static func _world_relations_list(g, body: VBoxContainer) -> void:
	var s: Dictionary = g.plan
	var me: Dictionary = Rules.player(s, g.ME)
	var met: Array = me.get("met", [])
	var groups := [
		{"key": "alliance", "title": "İttifaqlar", "icon": "🤝", "color": UiKit.OK},
		{"key": "war", "title": "Müharibələr", "icon": "⚔", "color": UiKit.DANGER},
		{"key": "trade", "title": "Ticarətə açıq ölkələr", "icon": "🪙", "color": UiKit.TURQ},
		{"key": "peace", "title": "Sülh münasibətləri", "icon": "🕊", "color": UiKit.DIM},
	]
	for group in groups:
		var found := 0
		body.add_child(UiKit.label(group.icon + " " + I18n.t(group.title), 20, group.color, true))
		for p in s.players:
			if p.id == g.ME or not met.has(p.id):
				continue
			var treaty := Diplomacy.relation(s, g.ME, p.id)
			var world_rel := _world_relation(s, g.ME, p.id)
			var category := treaty
			# A peaceful state is listed as a trade partner only when both sides have Embassy.
			# This is trade access, not a claim that a permanent trade agreement exists.
			if treaty == "peace" and bool(world_rel.get("embassy", false)):
				category = "trade"
			if category != group.key:
				continue
			found += 1
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 12, group.color))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			card.add_child(row)
			row.add_child(Home._flag(p.civId, 38))
			var info := VBoxContainer.new()
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var name := UiKit.label(I18n.player_name(p), 19, UiKit.TEXT, true)
			name.tooltip_text = I18n.player_name(p) + " · " + I18n.ruler_name(p)
			info.add_child(name)
			info.add_child(UiKit.label(I18n.ruler_name(p) + " · " + I18n.t("Güc") + " " + str(Diplomacy.power(s, p.id)), 14, UiKit.DIM))
			row.add_child(info)
			body.add_child(card)
		if found == 0:
			body.add_child(UiKit.label(I18n.t("Bu kateqoriyada ölkə yoxdur"), 15, UiKit.DIM))


static func _world_relations(g, body: VBoxContainer) -> void:
	var s: Dictionary = g.plan
	var me := Rules.player(s, g.ME)
	var met: Array = me.get("met", [])
	var peoples: Array = [me]
	for p in s.players:
		if p.id != g.ME and met.has(p.id):
			peoples.append(p)
	var legend := HFlowContainer.new()
	legend.add_theme_constant_override("h_separation", 10)
	legend.add_theme_constant_override("v_separation", 4)
	body.add_child(legend)
	for item in [["⚔", "Müharibə", UiKit.DANGER], ["🕊", "Sülh", UiKit.TURQ], ["🤝", "İttifaq", UiKit.GOLD], ["⏳", "Müharibə möhləti", Color("ff9b42")], ["●", "Elçilik açıqdır", Color("b77aff")]]:
		var key := UiKit.label(item[0] + " " + I18n.t(item[1]), 16, item[2])
		# a wrapping label in a flow row has no width of its own: it fell to one letter per line
		key.autowrap_mode = TextServer.AUTOWRAP_OFF
		legend.add_child(key)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	body.add_child(sc)
	var grid := GridContainer.new()
	grid.columns = peoples.size() + 1
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	grid.custom_minimum_size.x = (peoples.size() + 1) * 76.0
	sc.add_child(grid)
	var blank := Control.new()
	blank.custom_minimum_size = Vector2(72, 56)
	grid.add_child(blank)
	for p in peoples:
		var head := VBoxContainer.new()
		head.custom_minimum_size = Vector2(72, 56)
		head.add_child(Home._flag(p.civId, 30))
		var nm := UiKit.label(I18n.civ_short(p.civId), 13, UiKit.TEXT, true)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm.autowrap_mode = TextServer.AUTOWRAP_OFF
		nm.clip_text = true
		nm.custom_minimum_size.x = 72
		head.add_child(nm)
		grid.add_child(head)
	var selected := UiKit.label(I18n.t("Cədvəldə iki xalq seç"), 17, UiKit.GOLD, true)
	selected.custom_minimum_size.y = 32
	body.add_child(selected)
	for a in peoples:
		var row_head := HBoxContainer.new()
		row_head.custom_minimum_size = Vector2(72, 56)
		row_head.add_child(Home._flag(a.civId, 30))
		var row_pick := Button.new()
		row_pick.text = I18n.civ_short(a.civId)
		row_pick.custom_minimum_size.x = 40
		row_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_pick.add_theme_font_size_override("font_size", 13)
		row_pick.add_theme_color_override("font_color", UiKit.TEXT)
		row_pick.pressed.connect(func(): selected.text = I18n.player_name(a))
		row_head.add_child(row_pick)
		grid.add_child(row_head)
		for b in peoples:
			if a.id == b.id:
				var dash := UiKit.label("—", 22, UiKit.DIM, true)
				dash.custom_minimum_size = Vector2(72, 56)
				dash.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				dash.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				grid.add_child(dash)
				continue
			var relation: Dictionary = _world_relation(s, a.id, b.id)
			var treaty := String(relation.get("treaty", Diplomacy.relation(s, a.id, b.id)))
			var grace := int(relation.get("warGrace", Diplomacy.war_grace_remaining(s, a.id, b.id)))
			var embassy := bool(relation.get("embassy", false))
			var color: Color = UiKit.DANGER if treaty == "war" else (UiKit.GOLD if treaty == "alliance" else UiKit.TURQ)
			var glyph := "⚔" if treaty == "war" else ("🤝" if treaty == "alliance" else "🕊")
			if grace > 0:
				color = Color("ff9b42")
				glyph = "⏳%d" % grace
			if embassy:
				glyph += " ●"
			var cell := Button.new()
			cell.custom_minimum_size = Vector2(72, 56)
			cell.text = glyph
			cell.tooltip_text = I18n.player_name(a) + " ↔ " + I18n.player_name(b)
			cell.add_theme_color_override("font_color", color)
			cell.add_theme_color_override("font_hover_color", Color.WHITE)
			cell.add_theme_stylebox_override("normal", UiKit.box(UiKit.PANEL2, 8, color))
			cell.add_theme_stylebox_override("hover", UiKit.box(UiKit.PANEL, 8, Color.WHITE))
			if embassy:
				var embassy_mark := Label.new()
				embassy_mark.text = "●"
				embassy_mark.add_theme_color_override("font_color", Color("b77aff"))
				embassy_mark.add_theme_font_size_override("font_size", 12)
				embassy_mark.set_anchors_preset(Control.PRESET_TOP_RIGHT)
				embassy_mark.position = Vector2(-17, 2)
				cell.add_child(embassy_mark)
			cell.pressed.connect(func():
				var treaty_name := I18n.t({"war": "Müharibə", "peace": "Sülh", "alliance": "İttifaq"}.get(treaty, treaty))
				var detail := "%s ↔ %s: %s" % [I18n.player_name(a), I18n.player_name(b), treaty_name]
				if grace > 0:
					detail += " · " + I18n.t("Möhlət: {n} tur", {"n": grace})
				if embassy:
					detail += " · " + I18n.t("Elçilik açıqdır")
				selected.text = detail
			)
			grid.add_child(cell)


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
	var title: String = {"trade": I18n.t("Təklif"), "demand": I18n.t("Tələb (ultimatum)"), "gift": I18n.t("Hədiyyə")}[mode]
	var heading := UiKit.label("%s → %s" % [title, I18n.player_name(p)], 21, UiKit.GOLD, true)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(heading)
	var close_btn := UiKit.button("× " + I18n.t("Bağla"), func(): overlay.queue_free(), "second")
	close_btn.custom_minimum_size = Vector2(104, 44)
	head.add_child(close_btn)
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
	var rebuild: Callable
	rebuild = func():
		UiKit.clear(body)
		if mode == "demand":
			body.add_child(UiKit.label(I18n.t("Rədd etsə, müharibə başlayır."), 16, UiKit.GOLD))
		if mode == "gift":
			body.add_child(UiKit.label(I18n.t("Hədiyyə dərhal çatır, əvəzində heç nə istənmir."), 16, UiKit.DIM))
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
						rebuild.call(), "second", ok))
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
						rebuild.call(), "main" if on else "second"))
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
	rebuild.call()
	g._ui.add_child(overlay)


## Army intelligence: own units, allied forces and rival units currently visible to this player.
## Wide screens' "?" over the soldier types: every soldier of my state with health, attack,
## defence, move, range, price and trait
static func soldiers(g) -> Control:
	var parts := sheet(g, I18n.t("Əsgərlərin canı, qiyməti və özəllikləri"))
	var me: Dictionary = Rules.player(g.plan, g.ME)
	parts[1].add_child(ArmyView.build(String(me.civId), Rules.ruler_level(me), 3, false, g.plan, g.ME))
	return parts[0]


static func army(g) -> Control:
	var parts := sheet(g, I18n.t("Ordu və kəşfiyyat"))
	var column := unscroll(parts[1])
	var tabs := TabContainer.new()
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(tabs)
	_army_add_tab(g, tabs, "own", I18n.t("Öz ordun"))
	_army_add_tab(g, tabs, "allies", I18n.t("Müttəfiq orduları"))
	_army_add_tab(g, tabs, "rivals", I18n.t("Rəqib orduları"))
	return parts[0]


static func _army_add_tab(g, tabs: TabContainer, mode: String, title: String) -> void:
	var s: Dictionary = g.plan
	var page := ScrollContainer.new()
	page.name = title
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(page)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	page.add_child(list)
	var groups := 0
	for p in s.players:
		var rel := Diplomacy.relation(s, g.ME, p.id)
		if mode == "own" and p.id != g.ME:
			continue
		if mode == "allies" and (p.id == g.ME or rel != "alliance"):
			continue
		if mode == "rivals" and (p.id == g.ME or rel == "alliance"):
			continue
		var known_units: Array = []
		for unit in s.units.values():
			if String(unit.get("owner", "")) != String(p.id):
				continue
			var pos := Vector2i(int(unit.get("x", 0)), int(unit.get("y", 0)))
			# Never reveal a rival unit hidden by fog. Spy-only sightings are included,
			# because the server's view has already authorized that intelligence.
			if p.id != g.ME and not g.sees(pos) and not g.spied(pos):
				continue
			known_units.append(unit)
		if known_units.is_empty():
			continue
		groups += 1
		var heading := PanelContainer.new()
		heading.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 12, Color(p.color).lightened(0.15)))
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 10)
		heading.add_child(head)
		head.add_child(Home._flag(p.civId, 34))
		var names := VBoxContainer.new()
		names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		names.add_child(UiKit.label(I18n.player_name(p), 19, UiKit.TEXT, true))
		names.add_child(UiKit.label(I18n.civ_short(p.civId) + " · " + I18n.t("Əsgər sayı: {n}", {"n": known_units.size()}), 14, UiKit.DIM))
		head.add_child(names)
		if mode != "own":
			var rel_text := I18n.t({"war": "Müharibə", "peace": "Sülh", "alliance": "İttifaq"}.get(rel, rel))
			head.add_child(UiKit.label(rel_text, 14, UiKit.DIM, true))
		list.add_child(heading)
		for unit in known_units:
			_army_unit_card(g, list, p, unit)
			for cargo in unit.get("cargo", []):
				_army_unit_card(g, list, p, cargo, I18n.unit_name(String(unit.get("type", "")), p.civId))
	if groups == 0:
		var empty_text := "Bu orduda hələ vahid yoxdur." if mode == "own" else ("Hazırda görünən müttəfiq ordusu yoxdur." if mode == "allies" else "Hazırda kəşf edilmiş rəqib ordusu yoxdur.")
		list.add_child(UiKit.label(I18n.t(empty_text), 18, UiKit.DIM))


static func _army_unit_card(g, parent: VBoxContainer, p: Dictionary, unit: Dictionary, carrier_name := "") -> void:
	var st: Dictionary = Rules.unit_stats(g.plan, unit)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL2, 10, UiKit.LINE))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 4)
	card.add_child(body)
	var unit_type := String(unit.get("type", ""))
	var unit_name := I18n.unit_name(unit_type, p.civId)
	if unit.get("name", "") != "":
		unit_name = String(unit.name) + " · " + unit_name
	if carrier_name != "":
		unit_name = "↳ " + unit_name + " · " + I18n.t("Gəmidə: {name}", {"name": carrier_name})
	body.add_child(UiKit.label(unit_name, 17, UiKit.GOLD, true))
	var hp := int(unit.get("hp", st.get("hp", 0)))
	var max_hp := int(st.get("hp", hp))
	var loc := I18n.t("X: {x} · Y: {y}", {"x": int(unit.get("x", 0)) + 1, "y": int(unit.get("y", 0)) + 1})
	body.add_child(UiKit.label("%s · %s" % [loc, I18n.t("Can: {hp}/{max}", {"hp": hp, "max": max_hp})], 14, UiKit.DIM))
	var stats := "⚔ %d   🛡 %d   ↗ %d   ◎ %d" % [int(st.get("attack", 0)), int(st.get("defense", 0)), int(st.get("move", 0)), int(st.get("range", 0))]
	body.add_child(UiKit.label(stats, 15, UiKit.TEXT))
	var unit_trait_id := Rules.unit_trait(unit_type)
	var trait_text := String({
		"enemyLand": "Düşmən ərazisində +1 hücum",
		"openField": "Açıq sahədə +1 hücum",
		"forest": "Meşədə +1 hücum",
		"vsCity": "Şəhərə hücumda +1",
		"vsCav": "Süvarilərə qarşı +1 hücum",
		"vsElephant": "Fillərə qarşı 2x zərər",
		"vsFoot": "Piyada qoşuna qarşı +1 hücum",
		"cityDef": "Öz şəhərində +1 müdafiə",
		"mountainDef": "Dağda +1 müdafiə",
		"pierce": "Rəqib müdafiəsini 1 azaldır"
	}.get(unit_trait_id, ""))
	if not trait_text.is_empty():
		body.add_child(UiKit.label("✦ " + I18n.t(trait_text), 14, UiKit.TURQ))
	parent.add_child(card)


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
					breakdown.append("%s %d" % [I18n.unit_name(String(unit_type), p.civId), int(types[unit_type])])
				var detail := UiKit.label(" · ".join(breakdown) if not breakdown.is_empty() else I18n.t("Hələ əsgər çıxarılmayıb"), 14, UiKit.DIM)
				detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				v.add_child(detail)
			list.add_child(card)
	return tabs
