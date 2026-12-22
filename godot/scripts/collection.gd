class_name CollectionScreen
extends Control
## The collection (mock-up 13): every ruler of the roster (shared/roster.json), the owned ones with their
## portrait (a "?" where there is no picture yet), the others dark with a lock; how many of each rarity the
## player has; filters by rarity, owned, state and name. A card opens the ruler's page (mock-up 12): the
## portrait, the state, the rarity, the 11th soldier and its real numbers, "Bu hökmdarla oyna" for an owned
## ruler, else "Mağazada bax".

static var return_to_scene := "home"
static var detail_id := "" ## a roster ruler id: its page instead of the grid
static var filter := "all" ## all, standard, rare, epic, legendary, mine
static var civ := "" ## "" = every state
static var page := 0

const RARITIES := ["standard", "rare", "epic", "legendary"]
const RARITY_NAMES := ["Standart", "Nadir", "Epik", "Əfsanəvi"]
const RARITY_COLORS := [Color("e2b48a"), Color("9fd0ff"), Color("e3b3ff"), Color("ffb347")]
const TINT := [Color(0.82, 0.82, 0.82), Color(0.72, 0.88, 1.25), Color(1.15, 0.9, 1.3), Color(1.45, 1.05, 0.55)]
const CREAM := Yurt.CREAM
const SOFT := Yurt.SOFT
const LABEL_GOLD := Yurt.LABEL_GOLD

var _u := 1.0
var _wide := false
var _search := ""
var _grid_box: VBoxContainer
var _built_for := Vector2.ZERO


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Store.changed.connect(func():
		if is_inside_tree():
			_build())
	Store.wallet_changed.connect(func():
		if is_inside_tree():
			_build())
	Store.sync_account()
	_build()
	resized.connect(func():
		if absf(size.x - _built_for.x) > 1.0 or absf(size.y - _built_for.y) > 1.0:
			_build())


func _back() -> void:
	if detail_id != "" and _from_grid:
		detail_id = ""
		_from_grid = false
		_build()
		return
	detail_id = ""
	var to := return_to_scene
	return_to_scene = "home"
	App.go(to)


var _from_grid := false


# ---------- shared bits ----------


static func rar_i(r: Dictionary) -> int:
	return maxi(0, RARITIES.find(String(r.get("rarity", "standard"))))


## Each rarity's own card frame, drawn in Gemini (art/ui/lp_card_<rarity>.webp, made by
## scripts/make-card-frames.py): grey stone Standart, blue-silver Nadir, purple crystal Epik, winged gold
## Əfsanəvi. The art is CARD_ART_W px wide; the corners (CARD_ART_CORNER) hold the ornament and stay whole,
## the straight sides and the dark inside stretch. CARD_ART_INSET: where the inside window starts in each
## art. The richer frames are wider, so half of the extra width spills outside the card and half eats into
## it: every card keeps nearly the same room for its portrait, and the neighbours in a grid do not overlap.
const CARD_ART_W := 512
const CARD_ART_CORNER := 200
const CARD_ART_INSET := [56, 79, 92, 115]


static func has_frame_art(k: int) -> bool:
	return ResourceLoader.exists("res://art/ui/lp_card_%s.webp" % RARITIES[clampi(k, 0, 3)])


## The art's scale for a card w x h px (h <= 0: as tall as wide), and how far the frame spills outside it
static func _frame_fit(k: int, w: float, h: float) -> Vector2:
	var sc := clampf(minf(w, h if h > 0.0 else w) / CARD_ART_W, 0.05, 2.0)
	var extra: float = CARD_ART_INSET[k] - CARD_ART_INSET[0]
	return Vector2(sc, extra * 0.5 * sc)


## The card's frame by rarity for a card w px wide (after the scale): its own frame art when there is one,
## else the low-poly tile tinted by rarity (TINT, or tint) as before; dim: a card the player does not have yet
static func rarity_box(k: int, w: float, pad: float, dim := false, tint := Color(-1, 0, 0), h := -1.0) -> StyleBoxTexture:
	k = clampi(k, 0, 3)
	var sb: StyleBoxTexture
	if has_frame_art(k):
		var f := _frame_fit(k, w, h)
		var p := maxf(pad, CARD_ART_INSET[k] * f.x - f.y)
		sb = Yurt.small_box("lp_card_" + RARITIES[k], CARD_ART_CORNER, f.x, Vector4(p, p, p, p))
		sb.expand_margin_left = f.y
		sb.expand_margin_right = f.y
		sb.expand_margin_top = f.y
		sb.expand_margin_bottom = f.y
		sb.modulate_color = Color(0.55, 0.55, 0.55) if dim else Color.WHITE
	else:
		sb = Yurt.small_box("lp_tile", 17, clampf(w / 110.0, 0.4, 1.0), Vector4(pad, pad, pad, pad))
		var t: Color = TINT[k] if tint.r < 0.0 else tint
		sb.modulate_color = t * Color(0.55, 0.55, 0.55) if dim else t
	return sb


## The frame art as the back of a card that draws its content itself (the setup screen's ruler cards,
## which still glow around it when chosen): the first child, so the content stays on top. null when that
## rarity has no art yet.
static func frame_overlay(parent: Control, k: int) -> Control:
	k = clampi(k, 0, 3)
	if not has_frame_art(k):
		return null
	var holder := Control.new()
	holder.name = "RarityFrame"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	var tex := UiKit.art("lp_card_" + RARITIES[k])
	holder.draw.connect(func():
		# a little finer than on a portrait card: these cards hold a name and a state row near the edge
		var f := _frame_fit(k, parent.size.x * 0.8, parent.size.y * 0.8)
		var sb := StyleBoxTexture.new()
		sb.texture = tex
		var m := CARD_ART_CORNER
		sb.texture_margin_left = m
		sb.texture_margin_right = m
		sb.texture_margin_top = m
		sb.texture_margin_bottom = m
		# drawn at the art's own size, then scaled down, so the corners keep their detail
		var r := Rect2(-holder.position, parent.size).grow(f.y)
		holder.draw_set_transform(r.position, 0.0, Vector2(f.x, f.x))
		holder.draw_style_box(sb, Rect2(Vector2.ZERO, r.size / f.x))
		holder.draw_set_transform(Vector2.ZERO))
	parent.resized.connect(holder.queue_redraw)
	parent.add_child(holder)
	parent.move_child(holder, 0)
	return holder


## The Legendary edge, on top of a card's own rarity frame: a soft orange glow outside, a thick gold
## rim, a thin light line just inside it and a gold gem on each corner, so the top rarity stands out
## from Epik at a glance. It draws over its parent's whole rect (a PanelContainer or a Button alike);
## inset pulls it in by that many px (before the scale u), radius rounds its corners, dim fades it for a
## card the player does not have yet.
static func legend_edge(parent: Control, u := 1.0, inset := 0.0, radius := 14.0, dim := false) -> Control:
	var e := Control.new()
	e.name = "LegendEdge"
	e.mouse_filter = Control.MOUSE_FILTER_IGNORE
	e.set_anchors_preset(Control.PRESET_FULL_RECT)
	if dim:
		e.modulate = Color(1, 1, 1, 0.6)
	var flat := func(col: Color, w: float, rad: float) -> StyleBoxFlat:
		var sb := StyleBoxFlat.new()
		sb.draw_center = false
		sb.border_color = col
		sb.set_border_width_all(maxi(1, roundi(w)))
		sb.set_corner_radius_all(maxi(0, roundi(rad)))
		sb.anti_aliasing = true
		return sb
	e.draw.connect(func():
		# the parent's rect in this node's space, whatever box the parent gave it
		var r := Rect2(-e.position, parent.size).grow(-inset * u)
		var rad := radius * u
		# the glow: rings fading outward
		for i in 4:
			var g: float = (i + 1) * 2.5 * u
			e.draw_style_box(flat.call(Color(1.0, 0.55, 0.1, 0.30 * (1.0 - i / 4.0)), 2.5 * u, rad + g), r.grow(g))
		# the gold rim and the light line inside it
		e.draw_style_box(flat.call(Color("ffb21f"), 4.0 * u, rad), r)
		e.draw_style_box(flat.call(Color(1.0, 0.95, 0.72, 0.9), 1.0 * u, maxf(0.0, rad - 6.0 * u)), r.grow(-6.0 * u))
		# a gem on each corner
		var s := 7.0 * u
		var c0 := r.grow(-3.0 * u)
		for p in [c0.position, Vector2(c0.end.x, c0.position.y), c0.end, Vector2(c0.position.x, c0.end.y)]:
			var gem := PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0)])
			e.draw_colored_polygon(gem, Color("ffe08a"))
			gem.append(gem[0])
			e.draw_polyline(gem, Color("7a3d00"), maxf(1.0, 1.5 * u), true)
			e.draw_circle(p, s * 0.28, Color("fff8dc")))
	parent.resized.connect(e.queue_redraw)
	parent.add_child(e)
	return e


static func portrait(r: Dictionary) -> Texture2D:
	var p = r.get("portrait")
	if p is String:
		var kp := "res://art/kings/%s.webp" % p
		if ResourceLoader.exists(kp):
			return load(kp)
	return null


## The ruler's name in the player's language (the old rulers by the translated list)
static func rname(r: Dictionary) -> String:
	var leg = r.get("legacy")
	if leg is String and Data.rulers.has(String(r.civId)):
		var names: Array = Data.rulers[r.civId].get(I18n.lang, Data.rulers[r.civId].az)
		var lvl := int(String(leg).split(":")[1])
		if lvl >= 1 and lvl <= names.size():
			return String(names[lvl - 1])
	return I18n.roster_name(String(r.get("id", "")), String(r.get("name", "")))


static func civ_name(c: String) -> String:
	return I18n.civ_short(c) if Data.civs.has(c) else I18n.t("Qüds")


func _t(text: String, px: float, color: Color, wrap := false) -> Label:
	var l := UiKit.label(text, int(px * _u), color, true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	l.add_theme_color_override("font_outline_color", Yurt.OUTLINE)
	l.add_theme_constant_override("outline_size", maxi(2, roundi(px * 0.16 * _u)))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _tc(text: String, px: float, color: Color, wrap := false) -> Label:
	var l := _t(text, px, color, wrap)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _box(pic: String, m: int, k: float, tint: Color, pad: float) -> StyleBoxTexture:
	var sb := Yurt.small_box(pic, m, k, Vector4(pad, pad, pad, pad) * _u)
	sb.modulate_color = tint
	return sb


func _panel(tint := Color.WHITE, pad := 18.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box("yt_panel_s", 43, 0.6, tint, pad))
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	return p


func _plate(tint := Color.WHITE, pad := 12.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box("yt_plate", 17, 0.7, tint, pad))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _v(sep := 8.0) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(sep * _u))
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


func _h(sep := 10.0) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(sep * _u))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


## A gold bar in a dark groove
func _bar(frac: float, h := 14.0, segments := 0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h * _u)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		var r := Rect2(Vector2.ZERO, c.size)
		c.draw_rect(r, Color("2a1a0e"))
		c.draw_rect(r, Color("8a6a3c"), false, maxf(1.0, 2.0 * _u))
		var inner := r.grow(-3.0 * _u)
		if segments > 0:
			var gap := 3.0 * _u
			var w := (inner.size.x - gap * (segments - 1)) / segments
			for i in segments:
				if float(i) < frac * segments - 0.001:
					c.draw_rect(Rect2(inner.position + Vector2((w + gap) * i, 0), Vector2(w, inner.size.y)), Color("e8b64c"))
		else:
			c.draw_rect(Rect2(inner.position, Vector2(inner.size.x * clampf(frac, 0.0, 1.0), inner.size.y)), Color("e8b64c")))
	return c


# ---------- the page ----------


func _build() -> void:
	_built_for = size
	if detail_id != "" and Data.roster.has(detail_id):
		_build_detail()
		return
	detail_id = ""
	var parts := Yurt.frame(self, I18n.t("Kolleksiya"), _back, {"no_panel": true})
	_u = parts.u
	_wide = parts.wide
	var body: VBoxContainer = parts.body
	body.add_theme_constant_override("separation", int(14 * _u))
	# how many of each rarity, and of all
	var have := [0, 0, 0, 0]
	var total := [0, 0, 0, 0]
	for id in Data.roster:
		var k := rar_i(Data.roster[id])
		total[k] += 1
		if Store.owns_ruler(id):
			have[k] += 1
	var all_have: int = have[0] + have[1] + have[2] + have[3]
	var all_total: int = total[0] + total[1] + total[2] + total[3]
	var head := _h(14)
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	for k in RARITIES.size():
		var p := _plate(TINT[k], 14.0)
		p.name = "Count_" + RARITIES[k]
		p.custom_minimum_size.x = (140.0 if _wide else 150.0) * _u
		var v := _v(0)
		v.add_child(_tc(I18n.t(RARITY_NAMES[k]), 16.0, RARITY_COLORS[k]))
		v.add_child(_tc("%d / %d" % [have[k], total[k]], 21.0, CREAM))
		p.add_child(v)
		head.add_child(p)
	var tot := _v(4)
	tot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tl := _t(I18n.upper(I18n.t("Kolleksiya")) + ": %d / %d" % [all_have, all_total], 18.0, CREAM)
	tl.name = "Total"
	tot.add_child(tl)
	tot.add_child(_bar(float(all_have) / maxf(1.0, float(all_total)), 14.0))
	if _wide:
		tot.custom_minimum_size.x = 320.0 * _u
		head.add_child(tot)
		body.add_child(head)
	else:
		body.add_child(tot)
		body.add_child(head)
	# the filters, the state, the search
	var fr := HFlowContainer.new()
	fr.alignment = FlowContainer.ALIGNMENT_CENTER
	fr.add_theme_constant_override("h_separation", int(8 * _u))
	fr.add_theme_constant_override("v_separation", int(8 * _u))
	var t := Yurt.tabs([["all", I18n.t("Hamısı")], ["standard", I18n.t("Standart")], ["rare", I18n.t("Nadir")], ["epic", I18n.t("Epik")], ["legendary", I18n.t("Əfsanəvi")], ["mine", I18n.t("Səndə olanlar")]], filter, func(id: String):
		filter = id
		page = 0
		_fill(), 44.0 * _u)
	for b in t.get_children():
		(b as Button).name = "Filter_" + String(b.name).trim_prefix("Tab_")
		(b as Button).clip_text = false
		(b as Button).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		(b as Button).add_theme_font_size_override("font_size", roundi(15.0 * _u))
		for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			var e: StyleBoxEmpty = (b as Button).get_theme_stylebox(st)
			e.content_margin_left = 20.0 * _u
			e.content_margin_right = 20.0 * _u
	fr.add_child(t)
	var states := OptionButton.new()
	states.name = "State"
	states.focus_mode = Control.FOCUS_NONE
	states.add_theme_font_size_override("font_size", roundi(15.0 * _u))
	states.custom_minimum_size = Vector2(200, 44) * _u
	Yurt.style_option(states, _u)
	states.add_item(I18n.t("Dövlət") + ": " + I18n.t("Hamısı"))
	var civs := []
	for id in Data.roster:
		var c := String(Data.roster[id].civId)
		if not civs.has(c):
			civs.append(c)
	civs.sort_custom(func(a, b): return civ_name(a) < civ_name(b))
	for c in civs:
		states.add_item(civ_name(c))
		if c == civ:
			states.select(states.item_count - 1)
	states.item_selected.connect(func(i: int):
		civ = "" if i == 0 else String(civs[i - 1])
		page = 0
		_fill())
	fr.add_child(states)
	body.add_child(fr)
	var f := Yurt.field("", I18n.t("Hökmdar axtar…"), _search, "", false, 50.0 * _u)
	var edit: LineEdit = f[1]
	edit.name = "Search"
	edit.text_changed.connect(func(s: String):
		_search = s
		page = 0
		_fill())
	body.add_child(f[0])
	_grid_box = _v(12)
	_grid_box.name = "Grid"
	body.add_child(_grid_box)
	_fill()


func _ids() -> Array:
	var q := _search.strip_edges().to_lower()
	var out := []
	for id in Data.roster:
		var r: Dictionary = Data.roster[id]
		var mine := Store.owns_ruler(id)
		if filter == "mine" and not mine:
			continue
		if filter in RARITIES and String(r.rarity) != filter:
			continue
		if civ != "" and String(r.civId) != civ:
			continue
		if q != "" and not rname(r).to_lower().contains(q) and not String(r.name).to_lower().contains(q):
			continue
		out.append(id)
	# owned first, then Epic, Rare, Standard
	out.sort_custom(func(a, b):
		var ma := Store.owns_ruler(a)
		var mb := Store.owns_ruler(b)
		if ma != mb:
			return ma
		var ra := rar_i(Data.roster[a])
		var rb := rar_i(Data.roster[b])
		if ra != rb:
			return ra > rb
		return String(a) < String(b))
	return out


## The cards of this page, and the page buttons
func _fill() -> void:
	if _grid_box == null or not is_instance_valid(_grid_box):
		return
	for c in _grid_box.get_children():
		c.queue_free()
	var ids := _ids()
	var cols := 8 if _wide else 4
	var per := cols * (4 if _wide else 6)
	var pages := maxi(1, ceili(float(ids.size()) / per))
	page = clampi(page, 0, pages - 1)
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", int(10 * _u))
	g.add_theme_constant_override("v_separation", int(10 * _u))
	g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var w := (112.0 if _wide else 160.0)
	for k in range(page * per, mini(ids.size(), (page + 1) * per)):
		g.add_child(_card(String(ids[k]), w))
	_grid_box.add_child(g)
	if ids.is_empty():
		_grid_box.add_child(_tc(I18n.t("Belə hökmdar tapılmadı"), 18.0, SOFT))
	if pages > 1:
		var nav := _h(14)
		nav.alignment = BoxContainer.ALIGNMENT_CENTER
		var prev := Yurt.plate_button("‹ " + I18n.upper(I18n.t("Geri")), func():
			page -= 1
			_fill(), null, page > 0, 46.0 * _u)
		prev.name = "PrevPage"
		prev.autowrap_mode = TextServer.AUTOWRAP_OFF
		nav.add_child(prev)
		nav.add_child(_t("%d / %d" % [page + 1, pages], 17.0, CREAM))
		var next := Yurt.plate_button(I18n.upper(I18n.t("İrəli")) + " ›", func():
			page += 1
			_fill(), null, page < pages - 1, 46.0 * _u)
		next.name = "NextPage"
		next.autowrap_mode = TextServer.AUTOWRAP_OFF
		nav.add_child(next)
		_grid_box.add_child(nav)


## One card: the portrait and the name (owned), or a dark "?" with a lock; the frame by rarity
func _card(id: String, w: float) -> Control:
	var r: Dictionary = Data.roster[id]
	var k := rar_i(r)
	var mine := Store.owns_ruler(id)
	var b := Button.new()
	b.name = "Card_" + id.replace(".", "_")
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(w, w * 1.32) * _u
	b.tooltip_text = rname(r) if mine else I18n.t(RARITY_NAMES[k])
	# small cards (the wide screen) get a finer frame, so the name still fits
	var fw := w * _u * (0.75 if w < 130.0 else 1.0)
	var sb := rarity_box(k, fw, 5.0 * _u, not mine, Color(-1, 0, 0), fw * 1.32)
	for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(func():
		detail_id = id
		_from_grid = true
		_build())
	var v := _v(2)
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	# inside the frame: a Button does not place its children by the style's margins
	var inn := maxf(6 * _u, sb.content_margin_left)
	v.offset_left = inn
	v.offset_right = -inn
	v.offset_top = inn
	v.offset_bottom = -maxf(4 * _u, sb.content_margin_bottom - 2 * _u)
	b.add_child(v)
	var tex := portrait(r) if mine else null
	if tex != null:
		var t := TextureRect.new()
		t.texture = tex
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.clip_contents = true
		t.size_flags_vertical = Control.SIZE_EXPAND_FILL
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(t)
	else:
		var q := _tc("?", w * 0.42, LABEL_GOLD if mine else Color(SOFT, 0.75))
		q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		q.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(q)
		if not mine:
			var lock := TextureRect.new()
			lock.texture = UiKit.art("yt_i_lock")
			lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			lock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			lock.custom_minimum_size = Vector2(0, w * 0.22) * _u
			lock.modulate = Color(1, 1, 1, 0.7)
			lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
			v.add_child(lock)
	if mine:
		var name_text := I18n.upper(rname(r))
		var px := 12.0 if w < 130.0 else 13.0
		var long_name := name_text.length() > 12
		# "ALEXANDER THE GREAT" was cut to "ALEXANDER T…": a long name gets two smaller lines
		var nm := _tc(name_text, px * (0.85 if long_name else 1.0), CREAM, long_name)
		if long_name:
			nm.max_lines_visible = 2
		else:
			nm.clip_text = true
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		v.add_child(nm)
	if k == 3 and not has_frame_art(3):
		legend_edge(b, _u, 1.0, 10.0, not mine)
	return b


# ---------- a ruler (mock-up 12) ----------


func _build_detail() -> void:
	var id := detail_id
	var r: Dictionary = Data.roster[id]
	var k := rar_i(r)
	var mine := Store.owns_ruler(id)
	var parts := Yurt.frame(self, I18n.t("Hökmdar detalları"), _back, {"no_panel": true, "qut_pill": true})
	_u = parts.u
	_wide = parts.wide
	var body: VBoxContainer = parts.body
	body.add_theme_constant_override("separation", int(16 * _u))
	var top: BoxContainer = _h(24) if _wide else _v(16)
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(top)
	# the portrait
	var face := PanelContainer.new()
	face.name = "Portrait"
	face.add_theme_stylebox_override("panel", rarity_box(k, (290.0 if _wide else 330.0) * _u, 8.0 * _u, false, Color(-1, 0, 0), (290.0 if _wide else 330.0) * _u))
	face.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sz := 290.0 if _wide else 330.0
	var tex := portrait(r)
	if tex != null:
		var t := TextureRect.new()
		t.texture = tex
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.custom_minimum_size = Vector2(sz, sz) * _u
		t.clip_contents = true
		face.add_child(t)
	else:
		var q := _tc("?", sz * 0.45, LABEL_GOLD)
		q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		q.custom_minimum_size = Vector2(sz, sz) * _u
		face.add_child(q)
	if k == 3 and not has_frame_art(3):
		legend_edge(face, _u, 1.0, 12.0)
	top.add_child(face)
	# the name, the rarity, the state, the soldier
	var card := _panel(Color.WHITE, 24.0)
	card.name = "Info"
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if _wide else Control.SIZE_FILL
	if _wide:
		card.custom_minimum_size.x = 560.0 * _u
	var v := _v(10)
	card.add_child(v)
	var nm := _tc(I18n.upper(rname(r)), 30.0, LABEL_GOLD, true)
	nm.name = "Name"
	v.add_child(nm)
	var chip := _plate(TINT[k], 16.0)
	chip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	chip.add_child(_tc(I18n.upper(I18n.t(RARITY_NAMES[k])), 16.0, RARITY_COLORS[k]))
	v.add_child(chip)
	var cr := _h(8)
	cr.alignment = BoxContainer.ALIGNMENT_CENTER
	var fp := "res://art/flags/%s.webp" % String(r.civId)
	var flag: Texture2D = load(fp) if ResourceLoader.exists(fp) else null
	if flag != null:
		var fl := TextureRect.new()
		fl.texture = flag
		fl.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fl.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		fl.custom_minimum_size = Vector2(30, 22) * _u
		cr.add_child(fl)
	cr.add_child(_t(civ_name(String(r.civId)), 19.0, CREAM))
	v.add_child(cr)
	# the 11th soldier: its picture, name and real numbers
	var u: Dictionary = r.get("unique", {})
	var ut := String(r.get("unitType", ""))
	var base: Dictionary = Data.units.base.get(ut, {})
	var st := {"attack": int(base.get("attack", u.get("attack", 0))), "defense": int(base.get("defense", u.get("defense", 0))), "move": int(base.get("move", u.get("move", 0))), "hp": int(base.get("hp", u.get("hp", 0)))}
	var mx := {"attack": 1, "defense": 1, "move": 1, "hp": 1}
	for b in Data.units.base.values():
		if b is Dictionary:
			for s in mx:
				mx[s] = maxi(int(mx[s]), int(b.get(s, 0)))
	var sec := _panel(Color(0.9, 0.85, 0.8), 18.0)
	sec.name = "Soldier"
	var sv := _v(8)
	sv.add_child(_tc(I18n.upper(I18n.t("Xüsusi əsgər")), 19.0, LABEL_GOLD))
	var sh := _h(16)
	var who := _v(4)
	who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var leg = r.get("legacy")
	var lvl: int = int(String(leg).split(":")[1]) - 1 if leg is String else 2
	var pic: Control = ArmyView.unit_picture(String(r.civId), ut, clampi(lvl, 0, 2), Color(Data.civs.get(String(r.civId), {}).get("color", "#c8a060")), 110.0 * _u) if Data.civs.has(String(r.civId)) else Control.new()
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	who.add_child(pic)
	var un := _tc(I18n.unit_name(ut) if ut != "" else String(u.get("name", "")), 16.0, CREAM, true)
	un.custom_minimum_size.x = 150.0 * _u
	who.add_child(un)
	if String(u.get("role", "")) != "" and I18n.lang == "az":
		who.add_child(_tc(String(u.role), 13.0, SOFT))
	sh.add_child(who)
	var bars := _v(6)
	bars.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bars.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for s in [["attack", "Hücum"], ["defense", "Müdafiə"], ["move", "Hərəkət"], ["hp", "Can"]]:
		var row := _v(0)
		row.add_child(_t(I18n.t(s[1]), 14.0, SOFT))
		var br := _h(8)
		br.add_child(_bar(float(st[s[0]]) / float(mx[s[0]]), 14.0, 10))
		var n := _t(str(st[s[0]]), 17.0, CREAM)
		n.custom_minimum_size.x = 30.0 * _u
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		br.add_child(n)
		row.add_child(br)
		bars.add_child(row)
	sh.add_child(bars)
	sv.add_child(sh)
	sec.add_child(sv)
	v.add_child(sec)
	# owned or not, and what to do
	var note := _plate(Color.WHITE, 16.0)
	note.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var nl := _tc(I18n.t("Bu hökmdar səndədir") if mine else I18n.t("Bu hökmdara sahib deyilsən"), 16.0, Color("7fd6c9") if mine else SOFT)
	nl.name = "Owned"
	note.add_child(nl)
	v.add_child(note)
	var btns := _h(14)
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	var play := Yurt.plate_button(I18n.upper(I18n.t("Bu hökmdarla oyna")) + ("" if mine else "  🔒"), func():
		Setup.preselect = id
		Setup.mode = "ai"
		App.go("setup"), null, mine, 54.0 * _u)
	play.name = "Play"
	play.autowrap_mode = TextServer.AUTOWRAP_OFF
	btns.add_child(play)
	if not mine:
		var shop := Yurt.gold_button(I18n.upper(I18n.t("Mağazada bax")), func():
			StoreScreen.return_to_scene = "collection"
			StoreScreen.tab = "kings" if k == 2 else "chests"
			App.go("store"), true, 54.0 * _u)
		shop.name = "ToStore"
		shop.autowrap_mode = TextServer.AUTOWRAP_OFF
		btns.add_child(shop)
	var army := Yurt.plate_button(I18n.upper(I18n.t("Ordu")), func(): _army(id), null, Data.civs.has(String(r.civId)), 54.0 * _u)
	army.name = "Army"
	army.autowrap_mode = TextServer.AUTOWRAP_OFF
	btns.add_child(army)
	v.add_child(btns)
	top.add_child(card)


## The ruler's army: the ten shared soldiers and its own 11th (mock-up 27)
func _army(id: String) -> void:
	var r: Dictionary = Data.roster[id]
	var leg = r.get("legacy")
	var lvl: int = int(String(leg).split(":")[1]) if leg is String else 3
	RulerSheet.open(self, String(r.civId), clampi(lvl - 1, 0, 2), String(r.get("unitType", "")), id)
