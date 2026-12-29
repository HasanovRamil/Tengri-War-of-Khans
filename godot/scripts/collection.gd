class_name CollectionScreen
extends Control
## The collection, in the look of ui/tg.gd: every ruler of the roster (shared/roster.json), the owned ones in
## colour, the others dark with a lock. On top how many of each fame the player has (a tap shows only those);
## under it all / owned, the state and the search. A card opens the ruler's page: the portrait, the state, the
## fame, the 11th soldier and its real numbers, "Bu hökmdarla oyna" for an owned ruler, else "Mağazada bax".
## The fame is shown in flames for now (Ramil will choose another sign): only Tg.flames draws it.

static var return_to_scene := "home"
static var detail_id := "" ## a roster ruler id: its page instead of the grid
static var filter := "all" ## all, standard, rare, epic, legendary, mine
static var civ := "" ## "" = every state
static var page := 0

const RARITIES := ["standard", "rare", "epic", "legendary"]
const RARITY_NAMES := ["Standart", "Nadir", "Epik", "Əfsanəvi"]
const RARITY_COLORS := [Color("e2b48a"), Color("9fd0ff"), Color("e3b3ff"), Color("ffb347")]
const TINT := [Color(0.82, 0.82, 0.82), Color(0.72, 0.88, 1.25), Color(1.15, 0.9, 1.3), Color(1.45, 1.05, 0.55)]
const Tg := preload("res://scripts/ui/tg.gd")
const CREAM := Tg.TEXT
const SOFT := Tg.MUTED
const LABEL_GOLD := Tg.LIGHT_GOLD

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


func _t(text: String, px: float, color: Color, wrap := false, font := Tg.BOLD) -> Label:
	return Tg.words(text, px * _u, color, wrap, font)


func _tc(text: String, px: float, color: Color, wrap := false, font := Tg.BOLD) -> Label:
	return Tg.words(text, px * _u, color, wrap, font, HORIZONTAL_ALIGNMENT_CENTER)


func _v(sep := 6.0) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(sep * _u))
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


func _h(sep := 8.0) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(sep * _u))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


# ---------- the page ----------


func _build() -> void:
	_built_for = size
	if detail_id != "" and Data.roster.has(detail_id):
		_build_detail()
		return
	detail_id = ""
	var parts := Tg.page(self, I18n.t("Kolleksiya"), _back, {"section": 1, "page": "collection",
		"tabs": [["all", "Hamısı"], ["mine", "Səndə olanlar"]], "tab": "mine" if filter == "mine" else "all", "on_tab": func(id: String):
			filter = id
			page = 0
			_build()})
	_u = parts.u
	_wide = parts.wide
	for b in find_child("Tabs", true, false).get_children():
		b.name = "Filter_" + String(b.name).trim_prefix("Tab_")
	var body: VBoxContainer = parts.body
	# how many of each fame, and of all; a tap on one shows only those
	var have := [0, 0, 0, 0]
	var total := [0, 0, 0, 0]
	for id in Data.roster:
		var k := rar_i(Data.roster[id])
		total[k] += 1
		if Store.owns_ruler(id):
			have[k] += 1
	var all_have: int = have[0] + have[1] + have[2] + have[3]
	var all_total: int = total[0] + total[1] + total[2] + total[3]
	var head := _h(8)
	var tl := _t(I18n.t("Hökmdarlar"), 20.0, CREAM, false, Tg.TITLE)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tl)
	var tn := _t("%d / %d" % [all_have, all_total], 18.0, LABEL_GOLD, false, Tg.HEAVY)
	tn.name = "Total"
	head.add_child(tn)
	body.add_child(head)
	var counts := _h(5)
	body.add_child(counts)
	for k in RARITIES.size():
		counts.add_child(_count(k, have[k], total[k]))
	# the state and the search
	var fr := _h(8)
	body.add_child(fr)
	var states := OptionButton.new()
	states.name = "State"
	states.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	Tg.option(states, _u)
	var edit := Tg.field(_u, I18n.t("Hökmdar axtar…"))
	edit.name = "Search"
	edit.text = _search
	edit.text_changed.connect(func(s: String):
		_search = s
		page = 0
		_fill())
	fr.add_child(edit)
	_grid_box = _v(12)
	_grid_box.name = "Grid"
	body.add_child(_grid_box)
	_fill()


## One fame of the summary: its flames, how many of how many, its name; the chosen one lit, a second tap frees it
func _count(k: int, have: int, total: int) -> Button:
	var on: bool = filter == RARITIES[k]
	var b := Button.new()
	b.name = "Filter_" + RARITIES[k]
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(0, 76.0 * _u)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.tooltip_text = I18n.t(RARITY_NAMES[k])
	for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("1f626a") if on else Tg.PANEL
		if on:
			sb.border_width_bottom = roundi(4.0 * _u)
			sb.border_color = Tg.RIM
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(UiKit._click)
	b.pressed.connect(func():
		filter = "all" if filter == RARITIES[k] else RARITIES[k]
		page = 0
		_build())
	var v := _v(0)
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(Tg.flames(k + 1, _u, 19.0))
	v.add_child(_tc("%d/%d" % [have, total], 17.0, CREAM, false, Tg.HEAVY))
	var rn := Tg.label(I18n.t(RARITY_NAMES[k]), 15.0 * _u, CREAM if on else SOFT, 82.0 * _u, Tg.BOLD, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(rn)
	b.add_child(v)
	return b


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
	var cols := 7 if _wide else 3
	var per := cols * (4 if _wide else 8)
	var pages := maxi(1, ceili(float(ids.size()) / per))
	page = clampi(page, 0, pages - 1)
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", int(5 * _u))
	g.add_theme_constant_override("v_separation", int(8 * _u))
	g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in range(page * per, mini(ids.size(), (page + 1) * per)):
		g.add_child(_card(String(ids[k])))
	_grid_box.add_child(g)
	if ids.is_empty():
		_grid_box.add_child(_tc(I18n.t("Belə hökmdar tapılmadı"), 18.0, SOFT))
	if pages > 1:
		var nav := _h(14)
		nav.alignment = BoxContainer.ALIGNMENT_CENTER
		var turn := func(by: int):
			page += by
			_fill()
			var sc := find_child("PageScroll", true, false) as ScrollContainer
			if sc != null:
				sc.scroll_vertical = 0
		var prev := Tg.button("‹ " + I18n.t("Geri"), func(): turn.call(-1), false, _u, 48.0, page > 0)
		prev.name = "PrevPage"
		nav.add_child(prev)
		nav.add_child(_t("%d / %d" % [page + 1, pages], 18.0, CREAM, false, Tg.HEAVY))
		var next := Tg.button(I18n.t("İrəli") + " ›", func(): turn.call(1), false, _u, 48.0, page < pages - 1)
		next.name = "NextPage"
		nav.add_child(next)
		_grid_box.add_child(nav)


func _card(id: String) -> Control:
	var b := king_card(id, _u, Store.owns_ruler(id), func():
		detail_id = id
		_from_grid = true
		_build())
	b.name = "Card_" + id.replace(".", "_")
	return b


## One card: the picture, the name and the flames; an Əfsanəvi one has the red carpet under its name; a ruler the
## player does not have is dark with a lock
static func king_card(id: String, _u: float, mine: bool, cb: Callable) -> Button:
	var r: Dictionary = Data.roster[id]
	var k := rar_i(r)
	var sz := Vector2(116, 155) * _u
	var ph := 92.0 * _u
	var b := Tg.tap(null, Rect2(Vector2.ZERO, sz), cb)
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.custom_minimum_size = sz
	b.tooltip_text = rname(r) + " · " + I18n.t(RARITY_NAMES[k])
	Tg.canvas(b, Rect2(Vector2.ZERO, sz), func(c: Control):
		c.draw_rect(Rect2(0, 0, sz.x, ph), Color("1f626a") if mine else Color("12222a"))
		c.draw_rect(Rect2(0, ph, sz.x, sz.y - ph), Tg.CARPET if k == 3 else Tg.PANEL)
		if k == 3:
			c.draw_rect(Rect2(3.0 * _u, ph + 3.0 * _u, sz.x - 6.0 * _u, sz.y - ph - 6.0 * _u), Color("e0ae58"), false, 1.6 * _u))
	var tex := portrait(r)
	if tex != null:
		var t := Tg.pic(tex, Vector2.ZERO)
		t.position = Vector2(13, 1) * _u
		t.size = Vector2(90, 90) * _u
		if not mine:
			t.modulate = Color(0.42, 0.44, 0.47)
		b.add_child(t)
	else:
		var q := Tg.label("?", 48.0 * _u, LABEL_GOLD if mine else SOFT, sz.x, Tg.TITLE, HORIZONTAL_ALIGNMENT_CENTER)
		q.position.y = (ph - q.size.y) / 2.0
		b.add_child(q)
	if not mine:
		Tg.icon(b, "tg_i_lock", Rect2((sz.x - 28.0 * _u) / 2.0, (ph - 28.0 * _u) / 2.0, 28.0 * _u, 28.0 * _u))
	# one line, or two when a long name would get too small to read
	var full := rname(r)
	var wd := sz.x - 10.0 * _u
	var nm := Tg.label(full, 16.0 * _u, CREAM if mine else SOFT, wd, Tg.HEAVY, HORIZONTAL_ALIGNMENT_CENTER)
	if nm.get_theme_font_size("font_size") < 14.0 * _u and full.contains(" "):
		nm = Tg.words(full, 13.5 * _u, CREAM if mine else SOFT, true, Tg.HEAVY, HORIZONTAL_ALIGNMENT_CENTER)
		nm.set_meta("ts", true)
		nm.size = Vector2(wd, 32.0 * _u)
	nm.position = Vector2(5.0 * _u, ph + 20.0 * _u - nm.size.y / 2.0)
	b.add_child(nm)
	var fl := Tg.flames(k + 1, _u, 19.0)
	fl.position = Vector2(0, ph + 37.0 * _u)
	fl.size = Vector2(sz.x, 21.0 * _u)
	if not mine:
		fl.modulate.a = 0.5
	b.add_child(fl)
	return b


# ---------- a ruler ----------


func _build_detail() -> void:
	var id := detail_id
	var r: Dictionary = Data.roster[id]
	var k := rar_i(r)
	var mine := Store.owns_ruler(id)
	var parts := Tg.page(self, I18n.t("Hökmdar detalları"), _back, {"section": 1, "page": "ruler:" + id})
	_u = parts.u
	_wide = parts.wide
	var body: VBoxContainer = parts.body
	var top: BoxContainer = _h(14) if _wide else _v(10)
	body.add_child(top)
	# the portrait with the name, the state and the fame
	var face := Tg.plate(Color("1f626a"), Vector2(8, 8) * _u)
	face.name = "Portrait"
	face.size_flags_horizontal = Control.SIZE_FILL if not _wide else Control.SIZE_SHRINK_BEGIN
	var sz := 230.0 if _wide else 166.0
	var tex := portrait(r)
	if tex != null:
		face.add_child(Tg.pic(tex, Vector2(300.0 if _wide else sz, sz) * _u))
	else:
		var q := _tc("?", sz * 0.45, LABEL_GOLD, false, Tg.TITLE)
		q.custom_minimum_size = Vector2(sz, sz) * _u
		face.add_child(q)
	var fv := _v(0)
	fv.add_child(face)
	var cap := Tg.plate(Tg.CARPET if k == 3 else Tg.PANEL, Vector2(12, 10) * _u)
	if k == 3:
		cap.draw.connect(func(): cap.draw_rect(Rect2(Vector2(4, 4) * _u, cap.size - Vector2(8, 8) * _u), Color("e0ae58"), false, 1.6 * _u))
	var v := _v(3)
	cap.add_child(v)
	var nm := _tc(rname(r), 26.0, CREAM, true, Tg.TITLE)
	nm.name = "Name"
	v.add_child(nm)
	var cr := _h(8)
	cr.alignment = BoxContainer.ALIGNMENT_CENTER
	var fp := "res://art/flags/%s.webp" % String(r.civId)
	if ResourceLoader.exists(fp):
		cr.add_child(Tg.pic(load(fp), Vector2(30, 20) * _u))
	cr.add_child(_t(civ_name(String(r.civId)), 18.0, CREAM))
	v.add_child(cr)
	var fame := _h(8)
	fame.alignment = BoxContainer.ALIGNMENT_CENTER
	fame.add_child(Tg.flames(k + 1, _u, 22.0))
	fame.add_child(_t(I18n.t(RARITY_NAMES[k]), 18.0, LABEL_GOLD, false, Tg.HEAVY))
	v.add_child(fame)
	fv.add_child(cap)
	top.add_child(fv)
	var right := _v(10)
	right.name = "Info"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(right)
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
	var sec := Tg.plate(Tg.PANEL, Vector2(14, 12) * _u)
	sec.name = "Soldier"
	var sv := _v(6)
	sv.add_child(_t(I18n.t("Xüsusi əsgər"), 20.0, CREAM, false, Tg.TITLE))
	var sh := _h(14)
	var who := _v(2)
	who.custom_minimum_size.x = 118.0 * _u
	who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var leg = r.get("legacy")
	var lvl: int = int(String(leg).split(":")[1]) - 1 if leg is String else 2
	var known := Data.civs.has(String(r.civId))
	var own: Texture2D = RulerSheet.art(String(r.civId), ut, clampi(lvl, 0, 2) + 1) if known else null
	var pic: Control = Control.new()
	if own != null:
		pic = Tg.pic(own, Vector2(92, 92) * _u)
	elif known:
		pic = ArmyView.unit_picture(String(r.civId), ut, clampi(lvl, 0, 2), Color(Data.civs[String(r.civId)].get("color", "#c8a060")), 92.0 * _u)
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	who.add_child(pic)
	who.add_child(_tc(I18n.unit_name(ut) if ut != "" else String(u.get("name", "")), 16.0, CREAM, true, Tg.HEAVY))
	if String(u.get("role", "")) != "" and I18n.lang == "az":
		who.add_child(_tc(String(u.role), 15.0, SOFT, true, Tg.BODY))
	sh.add_child(who)
	var bars := _v(6)
	bars.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bars.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for s in [["attack", "Hücum", "tg_i_swords"], ["defense", "Müdafiə", "tg_i_shield"], ["move", "Hərəkət", "tg_i_move"], ["hp", "Can", "tg_i_heart"]]:
		var row := _h(8)
		row.add_child(Tg.pic(UiKit.art(s[2]), Vector2(22, 22) * _u))
		var col := _v(2)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var line := _h(4)
		var a := _t(I18n.t(s[1]), 15.0, SOFT)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(a)
		line.add_child(_t(str(st[s[0]]), 17.0, CREAM, false, Tg.HEAVY))
		col.add_child(line)
		var part := float(st[s[0]]) / float(mx[s[0]])
		var bar := Control.new()
		bar.custom_minimum_size.y = 6.0 * _u
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.draw.connect(func():
			bar.draw_rect(Rect2(Vector2.ZERO, bar.size), Tg.TILE)
			bar.draw_rect(Rect2(0, 0, bar.size.x * clampf(part, 0.0, 1.0), bar.size.y), Tg.RIM))
		col.add_child(bar)
		row.add_child(col)
		bars.add_child(row)
	sh.add_child(bars)
	sv.add_child(sh)
	sec.add_child(sv)
	right.add_child(sec)
	# owned or not, and what to do: the main button is gold
	var nl := _tc(I18n.t("Bu hökmdar səndədir") if mine else I18n.t("Bu hökmdara sahib deyilsən"), 17.0, Tg.ONLINE if mine else SOFT, true)
	nl.name = "Owned"
	right.add_child(nl)
	var play := Tg.button(I18n.t("Bu hökmdarla oyna"), func():
		Setup.preselect = id
		Setup.mode = "ai"
		App.go("setup"), mine, _u, 60.0 if mine else 52.0, mine)
	play.name = "Play"
	if not mine:
		var shop := Tg.button(I18n.t("Mağazada bax"), func():
			StoreScreen.return_to_scene = "collection"
			StoreScreen.tab = "kings" if k == 2 else "chests"
			App.go("store"), true, _u, 60.0)
		shop.name = "ToStore"
		right.add_child(shop)
	right.add_child(play)
	var army := Tg.button(I18n.t("Ordu"), func(): _army(id), false, _u, 52.0, known)
	army.name = "Army"
	right.add_child(army)


## The ruler's army: the ten shared soldiers and its own 11th (mock-up 27)
func _army(id: String) -> void:
	var r: Dictionary = Data.roster[id]
	var leg = r.get("legacy")
	var lvl: int = int(String(leg).split(":")[1]) if leg is String else 3
	RulerSheet.open(self, String(r.civId), clampi(lvl - 1, 0, 2), String(r.get("unitType", "")), id)
